"""MedAIx API entrypoint.

`/health` is the route the keep-alive ping hits, so it must stay cheap and
dependency-free. Feature endpoints land in their own sprint: Sprint 1 added
`/upload-report`; Sprint 2 added `/simplify-report`, `/reports`, and
`/profile`; Sprint 3 added `/risk-trends` and the questionnaire profile.
"""

import io
import hashlib
import logging
import os
import re
import threading
import time as monotonic_time
import unicodedata
import warnings
from collections.abc import Iterator
from datetime import date, datetime, time, timedelta, timezone
from typing import Annotated, Literal

from fastapi import (
    Depends,
    FastAPI,
    File,
    Form,
    HTTPException,
    Query,
    Request,
    UploadFile,
)
from fastapi.concurrency import run_in_threadpool
from fastapi.middleware.cors import CORSMiddleware
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
try:
    import pymupdf as fitz
except ImportError:  # PDF text and legacy image extraction remain available.
    fitz = None
from PIL import Image, UnidentifiedImageError
from pypdf import PdfReader
from sqlalchemy import case, func, text
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from auth import get_current_user, is_neon_claims, require_recent_authentication
from anemia_model import (
    AnemiaModelUnavailable,
    load_model as load_anemia_model,
    out_of_training_range as anemia_out_of_range,
    predict_probability as predict_anemia_score,
    screening_enabled as anemia_screening_enabled,
)
from database import (
    SQLALCHEMY_DATABASE_URL,
    Base,
    add_missing_wellness_columns,
    add_missing_user_columns,
    engine,
    get_db,
    migrate_auth_uid,
    warn_if_ephemeral,
)
from dengue_model import (
    DengueModelUnavailable,
    load_model as load_dengue_model,
    out_of_training_range as dengue_out_of_range,
    predict_probability as predict_dengue_score,
    screening_enabled as dengue_screening_enabled,
)
from models import (  # noqa: F401
    Medicine,
    QRSession,
    Report,
    User,
    WellnessLog,
    utc_now,
)
from ocr import OcrLanguage, OcrResult, OcrTimeoutError, OcrUnavailableError, extract_text
from profiles import (
    ProfileUpdate,
    apply_profile_update,
    clear_health_data,
    profile_error_message,
    profile_payload,
)
from pydantic import BaseModel, ConfigDict, Field, StrictInt, ValidationError, model_validator
from simplify import SimplifyResult, matched_term_details, simplify_text
from trends import PARSER_VERSION, build_risk_trends, extract_report_date, summarise_report
from trend_parsing import parse_lab_values

logger = logging.getLogger(__name__)


class _InProcessRateLimiter:
    """Small per-process token buckets; use a shared store when scaling out."""

    def __init__(self) -> None:
        self._lock = threading.Lock()
        self._buckets: dict[tuple[str, str], tuple[float, float]] = {}

    def check(self, scope: str, key: str, capacity: int, period: float) -> int | None:
        now = monotonic_time.monotonic()
        bucket_key = (scope, key)
        with self._lock:
            tokens, last = self._buckets.get(bucket_key, (float(capacity), now))
            tokens = min(float(capacity), tokens + (now - last) * capacity / period)
            if tokens < 1:
                self._buckets[bucket_key] = (tokens, now)
                return max(1, int((1 - tokens) * period / capacity + 0.999))
            self._buckets[bucket_key] = (tokens - 1, now)
            if len(self._buckets) > 10000:
                cutoff = now - max(period, 86400)
                self._buckets = {
                    item: state for item, state in self._buckets.items() if state[1] >= cutoff
                }
            return None


_RATE_LIMITER = _InProcessRateLimiter()
_OCR_SLOTS = threading.BoundedSemaphore(2)
_FAILED_AUTH_LOCK = threading.Lock()
_FAILED_AUTH: dict[str, list[float]] = {}
MAX_REPORTS_PER_USER = 200


def _client_ip(request: Request) -> str:
    # Trust the direct peer address; do not accept spoofable X-Forwarded-For
    # unless Render's trusted proxy configuration is explicitly established.
    return request.client.host if request.client else "unknown"


def _check_rate_limit(
    request: Request,
    user: User,
    *,
    scope: str,
    capacity: int,
    period: float,
    per_ip: bool = True,
) -> None:
    retry_values = [
        retry
        for key in ([f"user:{user.id}", f"ip:{_client_ip(request)}"] if per_ip else [f"user:{user.id}"])
        if (retry := _RATE_LIMITER.check(scope, key, capacity, period)) is not None
    ]
    if retry_values:
        raise HTTPException(
            status_code=429,
            detail="Too many requests. Please try again shortly.",
            headers={"Retry-After": str(max(retry_values))},
        )

CurrentUser = Annotated[User, Depends(get_current_user)]
# The same session the auth dependency used: one connection per request.
DbSession = Annotated[Session, Depends(get_db)]


def validate_database_configuration(environment: str, database_url: str) -> None:
    """Prevent a production instance from silently persisting to ephemeral SQLite."""
    if environment.strip().lower() == "production" and not database_url.startswith(
        ("postgres://", "postgresql://")
    ):
        raise RuntimeError(
            "Production requires a PostgreSQL DATABASE_URL (use the Neon pooler)."
        )


validate_database_configuration(os.getenv("ENV", ""), SQLALCHEMY_DATABASE_URL)
Base.metadata.create_all(bind=engine)
# create_all never alters an existing table, so columns added since the
# database was created (the Sprint 3 questionnaire) are bolted on here.
add_missing_user_columns()
migrate_auth_uid()
add_missing_wellness_columns()
warn_if_ephemeral()

# 12 MB. A 12MP phone photo is ~4 MB as JPEG; PDFs of lab reports sit well under
# this. The cap exists so one upload cannot exhaust the free tier's memory —
# Render gives a free instance roughly 512 MB.
MAX_UPLOAD_BYTES = 12 * 1024 * 1024
MAX_PDF_PAGES = 20
MAX_IMAGE_PIXELS = 40_000_000
MAX_DAILY_UPLOAD_BYTES = 48 * 1024 * 1024
MAX_EXTRACTED_TEXT_BYTES = 256 * 1024

# Below this, Tesseract finds nothing worth storing. Surfacing it as a 422 lets
# the client show "we couldn't read that" instead of saving an empty report the
# user then has to recognise as useless.
MIN_CONFIDENCE = 30.0


def report_status(values_read: int | None, attention: int | None, parse_note: str | None, has_simplified: bool) -> tuple[str, str]:
    if not has_simplified:
        return "not_explained", "Not explained yet"
    if not values_read:
        return "no_values", "No values checked"
    if attention:
        return "attention", f"{attention} need attention"
    if parse_note:
        match = re.search(r"We read (\d+) of (\d+) values", parse_note)
        if match:
            return "partial", f"Checked {match.group(1)} of {match.group(2)} values"
        return "partial", parse_note
    return "in_range", "All read values in range"


def _report_status_fields(report: Report) -> dict[str, object]:
    code, label = report_status(report.values_read, report.attention_count, report.parse_note, bool(report.simplified_text))
    return {"status_code": code, "status_text": label}


def ensure_stamped(report: Report, user: User, db: Session) -> bool:
    if (report.parser_version or 0) >= PARSER_VERSION:
        return False
    _stamp_report(report, user)
    db.add(report)
    return True

def api_docs_options(environment: str) -> dict[str, str | None]:
    """Keep interactive API schemas out of production deployments."""
    if environment.strip().lower() == "production":
        return {"docs_url": None, "redoc_url": None, "openapi_url": None}
    return {"docs_url": "/docs", "redoc_url": "/redoc", "openapi_url": "/openapi.json"}


app = FastAPI(
    title="MedAIx API",
    version="0.1.7",
    description="Clinical decision-support API for MedAIx.",
    **api_docs_options(os.getenv("ENV", "")),
)


@app.middleware("http")
async def limit_repeated_auth_failures(request: Request, call_next):
    if request.url.path != "/health" and request.headers.get("authorization"):
        ip = _client_ip(request)
        now = monotonic_time.monotonic()
        with _FAILED_AUTH_LOCK:
            attempts = [stamp for stamp in _FAILED_AUTH.get(ip, []) if now - stamp < 60]
            _FAILED_AUTH[ip] = attempts
            blocked = len(attempts) >= 20
        if blocked:
            return JSONResponse(
                status_code=429,
                content={"detail": "Too many requests. Please try again shortly."},
                headers={"Retry-After": "60"},
            )
        response = await call_next(request)
        if response.status_code == 401:
            with _FAILED_AUTH_LOCK:
                attempts = [stamp for stamp in _FAILED_AUTH.get(ip, []) if now - stamp < 60]
                attempts.append(now)
                _FAILED_AUTH[ip] = attempts
        return response
    return await call_next(request)


@app.exception_handler(RequestValidationError)
async def handle_request_validation(
    request: Request,
    exc: RequestValidationError,
) -> JSONResponse:
    """Keep endpoint validation errors plain and avoid echoing submitted data."""
    if request.method == "PUT" and request.url.path == "/profile":
        try:
            ProfileUpdate.model_validate(exc.body)
        except ValidationError as error:
            detail = profile_error_message(error)
        else:
            detail = "Check the profile details and try again."
        return JSONResponse(status_code=422, content={"detail": detail})
    if request.method == "POST" and request.url.path == "/wellness/log":
        return JSONResponse(
            status_code=422,
            content={"detail": "Check the habit entry and try again."},
        )
    return JSONResponse(
        status_code=422,
        content={"detail": "Check the submitted data and try again."},
    )

def parse_cors_origins(value: str | None = None) -> list[str]:
    return [origin.strip() for origin in (value or "").split(",") if origin.strip()]


app.add_middleware(
    CORSMiddleware,
    allow_origins=parse_cors_origins(os.getenv("CORS_ORIGINS", "")),
    allow_credentials=False,
    allow_methods=["*"],
    allow_headers=["*"],
)


@app.middleware("http")
async def add_security_headers(request: Request, call_next):
    response = await call_next(request)
    response.headers["Cache-Control"] = "no-store"
    response.headers["X-Content-Type-Options"] = "nosniff"
    response.headers["Referrer-Policy"] = "no-referrer"
    response.headers["X-Frame-Options"] = "DENY"
    response.headers["Content-Security-Policy"] = "default-src 'none'; frame-ancestors 'none'"
    response.headers["Permissions-Policy"] = "camera=(), microphone=(), geolocation=()"
    forwarded_proto = request.headers.get("x-forwarded-proto", "").split(",", 1)[0].strip()
    if request.url.scheme == "https" or forwarded_proto == "https":
        response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
    return response


@app.get("/health")
def health() -> dict[str, str]:
    """Liveness, plus which database backend is actually serving requests.

    ``database`` exists so "is production on Postgres or throwaway SQLite?" is
    answerable with a single curl against the public URL. That question was
    previously unanswerable from outside, which is how a deploy sat on ephemeral
    SQLite for weeks unnoticed — the service returned 200 the whole time.

    Kept cheap and dependency-free on purpose: this is the route the keep-alive
    ping hits, so it must not open a database connection. The value is derived
    from the configured URL, not from a live query. The Flutter client matches on
    ``"ok"`` via a substring check, so adding this key does not break it.
    """
    result = {"status": "ok"}
    if os.getenv("ENV", "").strip().lower() != "production":
        result["database"] = (
            "sqlite" if SQLALCHEMY_DATABASE_URL.startswith("sqlite") else "postgres"
        )
    return result


def _report_pages(payload: bytes) -> Iterator[tuple[Image.Image | None, str]]:
    """Yield report pages one at a time to cap memory during OCR."""
    if payload[:5] == b"%PDF-":
        try:
            if fitz is None:
                reader = PdfReader(io.BytesIO(payload))
                if reader.is_encrypted:
                    raise HTTPException(status_code=422, detail="That PDF is password-protected.")
                if len(reader.pages) > MAX_PDF_PAGES:
                    raise HTTPException(
                        status_code=413,
                        detail=f"That PDF has more than {MAX_PDF_PAGES} pages. "
                        "Split it into smaller reports and try again.",
                    )
                for page in reader.pages:
                    text = (page.extract_text() or "").strip()
                    yield None, text
                return
            document = fitz.open(stream=payload, filetype="pdf")
            if document.is_encrypted:
                document.close()
                raise HTTPException(status_code=422, detail="That PDF is password-protected.")
            if not document.page_count:
                document.close()
                raise HTTPException(
                    status_code=422,
                    detail="That PDF has no pages to read.",
                )
            if document.page_count > MAX_PDF_PAGES:
                document.close()
                raise HTTPException(
                    status_code=413,
                    detail=f"That PDF has more than {MAX_PDF_PAGES} pages. "
                    "Split it into smaller reports and try again.",
                )
            try:
                for page in document:
                    # Coordinate sorting keeps table headings and results on
                    # the same row for columnar lab PDFs (including Trust Med Lab).
                    text = page.get_text("text", sort=True).strip()
                    if len(re.sub(r"\s+", "", text)) >= 30:
                        yield None, text
                    else:
                        page_rect = page.rect
                        if page_rect.width * 2 * page_rect.height * 2 > MAX_IMAGE_PIXELS:
                            raise HTTPException(
                                status_code=413,
                                detail="That PDF page is too large to process.",
                            )
                        pixmap = page.get_pixmap(matrix=fitz.Matrix(2, 2), alpha=False)
                        png = pixmap.tobytes("png")
                        with Image.open(io.BytesIO(png)) as rendered:
                            _check_safe_image(rendered)
                            rendered.load()
                            yield rendered.convert("RGB"), ""
            finally:
                document.close()
        except HTTPException:
            raise
        except Exception as exc:  # noqa: BLE001 - never leak parser internals
            logger.warning("PDF decode failed; parser_error=%s", type(exc).__name__)
            raise HTTPException(
                status_code=422,
                detail="That PDF could not be read. "
                "Try uploading a photo of the report instead.",
            ) from exc
        return

    try:
        with warnings.catch_warnings():
            warnings.simplefilter("error", Image.DecompressionBombWarning)
            image_context = Image.open(io.BytesIO(payload))
        with image_context as image:
            _check_safe_image(image)
            image.load()
            yield image.convert("RGB"), ""
    except (Image.DecompressionBombError, Image.DecompressionBombWarning) as exc:
        raise HTTPException(
            status_code=413,
            detail="That image is too large to process. Resize it and try again.",
        ) from exc
    except (UnidentifiedImageError, OSError, ValueError) as exc:
        raise HTTPException(
            status_code=415,
            detail="That file is not a readable image. "
            "Upload a JPEG, PNG, or PDF of your report.",
        ) from exc


def _check_safe_image(image: Image.Image) -> None:
    if image.format not in {"JPEG", "PNG", "WEBP"} or getattr(image, "n_frames", 1) != 1:
        raise HTTPException(
            status_code=415,
            detail="Upload a single-frame JPEG, PNG, WebP, or PDF report.",
        )
    if image.width * image.height > MAX_IMAGE_PIXELS:
        raise HTTPException(
            status_code=413,
            detail="That image is too large to process. Resize it and try again.",
        )


def _legacy_pdf_image(payload: bytes) -> Image.Image | None:
    """Keep the original embedded-image PDF OCR route as a fallback candidate."""
    try:
        reader = PdfReader(io.BytesIO(payload))
        if reader.is_encrypted:
            raise HTTPException(status_code=422, detail="That PDF is password-protected.")
        if reader.pages:
            images = getattr(reader.pages[0], "images", None)
            if images:
                with Image.open(io.BytesIO(images[0].data)) as image:
                    _check_safe_image(image)
                    return image.convert("RGB")
    except HTTPException:
        raise
    except Exception as exc:  # noqa: BLE001 - the full-page path may still work
        logger.info("Legacy PDF image extraction unavailable; error=%s", type(exc).__name__)
    return None


def _extract_report(payload: bytes, language: OcrLanguage) -> OcrResult:
    """Run CPU- and subprocess-bound decode/OCR work outside the event loop."""
    extracted: list[OcrResult] = []
    text_pages: list[str] = []
    text_bytes = 0

    def append_page_text(page_text: str) -> None:
        nonlocal text_bytes
        next_size = text_bytes + len(page_text.encode("utf-8"))
        if next_size > MAX_EXTRACTED_TEXT_BYTES:
            raise HTTPException(
                status_code=413,
                detail=(
                    "This report contains too much readable text to process. "
                    "Split the PDF into smaller reports and try again."
                ),
            )
        text_pages.append(page_text)
        text_bytes = next_size

    for page_number, (image, embedded_text) in enumerate(
        _report_pages(payload), start=1
    ):
        if embedded_text:
            append_page_text(f"[Page {page_number}]\n{embedded_text}")
        elif image is not None:
            try:
                page_result = extract_text(image, language=language)
            finally:
                image.close()
            extracted.append(page_result)
            append_page_text(f"[Page {page_number}]\n{page_result.text}")

    result = OcrResult(
        text="\n\n".join(text_pages).strip(),
        confidence=(
            round(sum(page.confidence for page in extracted) / len(extracted), 2)
            if extracted
            else 100.0
        ),
        width=max((page.width for page in extracted), default=0),
        height=max((page.height for page in extracted), default=0),
        skew_degrees=(
            round(sum(page.skew_degrees for page in extracted) / len(extracted), 2)
            if extracted
            else 0.0
        ),
    )

    # Keep the previous embedded-image OCR route as a fallback candidate for
    # legacy PDFs. It only replaces the all-pages pass when it finds more rows
    # (confidence breaks ties).
    if payload[:5] == b"%PDF-":
        legacy_image = _legacy_pdf_image(payload)
        if legacy_image is not None:
            try:
                legacy = extract_text(legacy_image, language=language)
            finally:
                legacy_image.close()
            from trends import parse_lab_values, parse_qualitative_lab_values

            def extraction_score(candidate: OcrResult) -> tuple[int, float]:
                rows = len(parse_lab_values(candidate.text)) + len(
                    parse_qualitative_lab_values(candidate.text)
                )
                return rows, candidate.confidence

            if extraction_score(legacy) > extraction_score(result):
                combined_text = (
                    f"[Page 1 - legacy OCR]\n{legacy.text}\n\n{result.text}"
                ).strip()
                if len(combined_text.encode("utf-8")) > MAX_EXTRACTED_TEXT_BYTES:
                    raise HTTPException(
                        status_code=413,
                        detail=(
                            "This report contains too much readable text to "
                            "process. Split the PDF into smaller reports and "
                            "try again."
                        ),
                    )
                result = OcrResult(
                    text=combined_text,
                    confidence=max(legacy.confidence, result.confidence),
                    width=max(legacy.width, result.width),
                    height=max(legacy.height, result.height),
                    skew_degrees=legacy.skew_degrees,
                )
    return result


@app.post("/upload-report")
async def upload_report(
    request: Request,
    user: CurrentUser,
    db: DbSession,
    file: Annotated[UploadFile, File(description="Lab report image or PDF")],
    language: Annotated[
        OcrLanguage,
        Form(description="OCR language; English only"),
    ] = OcrLanguage.ENGLISH,
    upload_id: Annotated[
        str | None,
        Form(max_length=80, description="Client id used to safely retry an upload"),
    ] = None,
) -> dict[str, object]:
    """Accept a lab report, extract its text, and store the raw OCR result.

    Returns the stored report id and a confidence figure. Simplification into
    plain language is Sprint 2 (`/simplify-report`); Sprint 1 deliberately stops
    at raw extraction so the two can be measured separately.
    """
    upload_id = upload_id.strip() if upload_id else None
    if upload_id == "":
        raise HTTPException(status_code=422, detail="Choose a report to upload.")

    _check_rate_limit(
        request, user, scope="upload-minute", capacity=6, period=60
    )
    _check_rate_limit(
        request, user, scope="upload-day", capacity=40, period=86400
    )

    # A phone may lose the response after the report was committed. Reusing
    # its client id returns that stored row and makes retries safe.
    if upload_id is not None:
        existing = (
            db.query(Report)
            .filter(
                Report.user_id == user.id,
                Report.client_upload_id == upload_id,
            )
            .one_or_none()
        )
        if existing is not None:
            return {
                "id": existing.id,
                "text": existing.original_text or "",
                "language": language.value,
                "confidence": existing.ocr_confidence or 0,
                "width": None,
                "height": None,
                "skew_corrected_degrees": 0,
                "title": existing.title or existing.derived_title,
                "attention_count": existing.attention_count or 0,
                "values_read": existing.values_read,
                "values_expected": existing.values_expected,
                "parse_note": existing.parse_note,
                **_report_status_fields(existing),
                "duplicate": False,
            }

    payload = await file.read(MAX_UPLOAD_BYTES + 1)
    if not payload:
        raise HTTPException(
            status_code=422,
            detail="That file was empty. Please choose a report to upload.",
        )
    if len(payload) > MAX_UPLOAD_BYTES:
        raise HTTPException(
            status_code=413,
            detail="That file is larger than 12 MB. "
            "Try a photo instead of a high-resolution scan.",
        )

    day_start = utc_now().replace(hour=0, minute=0, second=0, microsecond=0)
    # One aggregate round trip replaces separate report-count and daily-byte
    # queries. This runs before the CPU-bound OCR path, where a Neon round trip
    # would otherwise add directly to upload latency.
    report_count, daily_bytes = (
        db.query(
            func.count(Report.id),
            func.coalesce(
                func.sum(
                    case(
                        (Report.uploaded_at >= day_start, Report.upload_bytes),
                        else_=0,
                    )
                ),
                0,
            ),
        )
        .filter(Report.user_id == user.id)
        .one()
    )
    if int(report_count or 0) >= MAX_REPORTS_PER_USER:
        raise HTTPException(
            status_code=429,
            detail="This account has reached its report storage limit. Delete older reports to continue.",
        )
    if int(daily_bytes or 0) + len(payload) > MAX_DAILY_UPLOAD_BYTES:
        raise HTTPException(
            status_code=429,
            detail="Daily upload storage limit reached. Please try again tomorrow.",
            headers={"Retry-After": "3600"},
        )

    if not _OCR_SLOTS.acquire(blocking=False):
        raise HTTPException(
            status_code=503,
            detail="Report scanning is busy. Please try again shortly.",
            headers={"Retry-After": "5"},
        )
    try:
        result = await run_in_threadpool(_extract_report, payload, language)
    except OcrTimeoutError as exc:
        raise HTTPException(
            status_code=504,
            detail="Report scanning took too long. Try a smaller or clearer file.",
        ) from exc
    except OcrUnavailableError as exc:
        # 503, not 500: the request was fine, the server is not ready.
        logger.error("OCR unavailable; failure_type=%s", type(exc).__name__)
        raise HTTPException(
            status_code=503,
            detail="Report scanning is temporarily unavailable. "
            "Your file has not been lost.",
        ) from exc
    finally:
        _OCR_SLOTS.release()

    if not result.text or result.confidence < MIN_CONFIDENCE:
        raise HTTPException(
            status_code=422,
            detail="We could not read any text from that report. "
            "Try a clearer photo, with the whole page visible and good lighting.",
        )

    content_hash = hashlib.sha256(" ".join(result.text.split()).encode("utf-8")).hexdigest()
    same_content = (
        db.query(Report)
        .filter(Report.user_id == user.id, Report.content_hash == content_hash)
        .one_or_none()
    )
    if same_content is not None:
        return {
            "id": same_content.id,
            "text": same_content.original_text or "",
            "language": language.value,
            "confidence": same_content.ocr_confidence or 0,
            "width": None,
            "height": None,
            "skew_corrected_degrees": 0,
            "title": same_content.title or same_content.derived_title,
            "attention_count": same_content.attention_count or 0,
            "values_read": same_content.values_read,
            "values_expected": same_content.values_expected,
            "parse_note": same_content.parse_note,
            **_report_status_fields(same_content),
            "duplicate": True,
        }

    report = Report(
        user_id=user.id,
        original_text=result.text,
        ocr_confidence=result.confidence,
        # Upload names are untrusted and can contain personal data. Files stay
        # in memory, so no client-controlled path is needed or stored.
        image_path=None,
        client_upload_id=upload_id,
        content_hash=content_hash,
        upload_bytes=len(payload),
    )
    db.add(report)
    try:
        db.flush()
        _stamp_report(report, user)
        db.commit()
    except IntegrityError:
        # Two retries can race past the initial lookup. The unique key keeps
        # one row; resolve the losing request to the winner's stored report.
        db.rollback()
        existing = (
            db.query(Report)
            .filter(
                Report.user_id == user.id,
                Report.content_hash == content_hash,
            )
            .one_or_none()
        )
        if existing is None and upload_id is not None:
            existing = (
                db.query(Report)
                .filter(Report.user_id == user.id, Report.client_upload_id == upload_id)
                .one_or_none()
            )
        if existing is None:
            raise
        return {
            "id": existing.id,
            "text": existing.original_text or "",
            "language": language.value,
            "confidence": existing.ocr_confidence or 0,
            "width": None,
            "height": None,
            "skew_corrected_degrees": 0,
            "title": existing.title or existing.derived_title,
            "attention_count": existing.attention_count or 0,
            "values_read": existing.values_read,
            "values_expected": existing.values_expected,
            "parse_note": existing.parse_note,
            **_report_status_fields(existing),
            "duplicate": existing.content_hash == content_hash,
        }

    return {
        "id": report.id,
        "text": result.text,
        "language": language.value,
        "confidence": result.confidence,
        "width": result.width,
        "height": result.height,
        "skew_corrected_degrees": result.skew_degrees,
        "title": report.title or report.derived_title,
        "attention_count": report.attention_count,
        "values_read": report.values_read,
        "values_expected": report.values_expected,
        "parse_note": report.parse_note,
        **_report_status_fields(report),
        "duplicate": False,
    }


class SimplifyReportInput(BaseModel):
    model_config = ConfigDict(extra="forbid")

    report_id: int


@app.post("/simplify-report")
def simplify_report(
    request: Request,
    user: CurrentUser,
    db: DbSession,
    payload: SimplifyReportInput,
) -> dict[str, object]:
    """Simplify a stored report's OCR text into plain language.

    Body: ``{"report_id": <int>}``.

    Idempotent: if the report was already simplified, the stored
    ``simplified_text`` is returned without re-running the pipeline, so the
    client uses this same call to *view* a previous simplification. The
    simplification rewrites medical jargon only -- numbers, units, and
    reference ranges are left verbatim so a result cannot be misread.
    """
    _check_rate_limit(
        request, user, scope="simplify-minute", capacity=30, period=60
    )
    report_id = payload.report_id

    report = db.get(Report, report_id)
    if report is None or report.user_id != user.id:
        raise HTTPException(
            status_code=404,
            detail="I can't find that report. Please upload it again first.",
        )
    if not report.original_text:
        raise HTTPException(
            status_code=422,
            detail="That report has no readable text to simplify.",
        )

    stamped = ensure_stamped(report, user, db)

    # Re-run the deterministic pipeline on detail reads. Besides keeping the
    # result current when the NLP rules improve, this also upgrades old stored
    # OCR rewrites that exposed the whole noisy page as a "summary".
    was_simplified = bool(report.simplified_text)
    result: SimplifyResult = simplify_text(report.original_text)

    if report.simplified_text != result.simplified_text:
        report.simplified_text = result.simplified_text
        report.processed_at = utc_now()
        stamped = True
    if stamped:
        db.commit()

    return {
        "id": report.id,
        "original_text": report.original_text,
        "simplified_text": result.simplified_text,
        "terms_simplified": result.terms_simplified,
        "sentence_count": result.sentence_count,
        "matched_terms": matched_term_details(report.original_text),
        "reasoning_factors": _report_reasoning_factors(report),
        "data_provenance": {
            "source": "Uploaded lab report",
            "report_title": report.title or report.derived_title,
            "report_date": report.report_date.isoformat() if report.report_date else None,
            "date_source": report.report_date_source or "upload",
            "ocr_confidence": report.ocr_confidence,
            "clinical_boundary": "Informational explanation only; not a diagnosis or treatment recommendation.",
        },
        "note": "Previously simplified." if was_simplified else result.note,
        **_report_status_fields(report),
    }


def _report_reasoning_factors(report: Report) -> list[str]:
    factors: list[str] = []
    for parsed in parse_lab_values(report.original_text or ""):
        value = f"{parsed.raw_value} {parsed.unit or ''}".strip()
        if parsed.high is not None and parsed.value > parsed.high:
            bound = f"{parsed.raw_high} {parsed.unit or ''}".strip()
            delta = parsed.value - parsed.high
            factors.append(f"{parsed.marker}: value {value} is {delta:g} {parsed.unit or ''} above the reference upper bound of {bound}.")
        elif parsed.low is not None and parsed.value < parsed.low:
            bound = f"{parsed.raw_low} {parsed.unit or ''}".strip()
            delta = parsed.low - parsed.value
            factors.append(f"{parsed.marker}: value {value} is {delta:g} {parsed.unit or ''} below the reference lower bound of {bound}.")
    if not factors:
        factors.append(f"{report.values_read or 0} readable values were extracted; {report.attention_count or 0} were flagged against available ranges.")
    if report.ocr_confidence is not None:
        factors.append(f"OCR confidence score: {report.ocr_confidence:g}%.")
    factors.append("Printed reference ranges are used where available; a default range may be used otherwise.")
    return factors


@app.get("/reports")
def list_reports(user: CurrentUser, db: DbSession) -> list[dict[str, object]]:
    """List stored summary fields; fetch OCR text only to repair stale parsers."""
    rows = (
        db.query(
            Report.id,
            Report.uploaded_at,
            Report.ocr_confidence,
            Report.image_path,
            func.coalesce(func.length(Report.simplified_text), 0),
            Report.title,
            Report.derived_title,
            Report.report_date,
            Report.report_date_source,
            Report.attention_count,
            Report.values_read,
            Report.values_expected,
            Report.parse_note,
            Report.parser_version,
        )
        .filter(Report.user_id == user.id)
        .order_by(Report.uploaded_at.desc())
        .all()
    )
    listed: list[dict[str, object]] = []
    stale_ids: list[int] = []
    for (
        report_id,
        uploaded_at,
        confidence,
        image_path,
        simplified_length,
        title,
        derived_title,
        report_date,
        report_date_source,
        attention_count,
        values_read,
        values_expected,
        parse_note,
        parser_version,
    ) in rows:
        panel = derived_title
        if (parser_version or 0) < PARSER_VERSION:
            stale_ids.append(report_id)
        has_report_date = report_date_source == "report" and report_date is not None
        day = report_date if has_report_date else (uploaded_at.date() if uploaded_at else None)
        status_code, status_text = report_status(values_read, attention_count, parse_note, simplified_length > 0)
        listed.append(
            {
                "id": report_id,
                "title": title or panel,
                "derived_title": panel,
                "report_date": day.isoformat() if day else None,
                "report_date_source": "report" if has_report_date else "upload",
                "uploaded_at": uploaded_at.isoformat(),
                "confidence": confidence,
                "has_simplified": simplified_length > 0,
                "image_path": image_path,
                "attention_count": attention_count,
                "values_read": values_read,
                "values_expected": values_expected,
                "parse_note": parse_note,
                "status_code": status_code,
                "status_text": status_text,
            }
        )
    if stale_ids:
        stale = db.query(Report).filter(Report.id.in_(stale_ids), Report.user_id == user.id).all()
        changed = False
        for report in stale:
            changed = ensure_stamped(report, user, db) or changed
        if changed:
            db.commit()
        by_id = {report.id: report for report in stale}
        for item in listed:
            report = by_id.get(item["id"])
            if report is not None:
                item.update({
                    "title": report.title or report.derived_title,
                    "derived_title": report.derived_title,
                    "attention_count": report.attention_count,
                    "values_read": report.values_read,
                    "values_expected": report.values_expected,
                    "parse_note": report.parse_note,
                    **_report_status_fields(report),
                })
    return listed


class ReportTitleUpdate(BaseModel):
    model_config = ConfigDict(extra="forbid")

    title: str = Field(min_length=1, max_length=80)


@app.patch("/reports/{report_id}")
def rename_report(
    report_id: int,
    body: ReportTitleUpdate,
    user: CurrentUser,
    db: DbSession,
) -> dict[str, object]:
    """Let the patient rename a report. The derived panel title is kept."""
    report = (
        db.query(Report)
        .filter(Report.id == report_id, Report.user_id == user.id)
        .one_or_none()
    )
    if report is None:
        raise HTTPException(status_code=404, detail="That report is no longer available.")
    cleaned = body.title.strip()
    if not cleaned:
        raise HTTPException(status_code=422, detail="Give this report a name.")
    report.title = cleaned
    db.commit()
    return {
        "id": report.id,
        "title": report.title,
        "derived_title": report.derived_title,
    }


def _stamp_report(report: Report, user: User) -> None:
    """Fill list-facing fields from the OCR text. Never uses the first line."""
    summary = summarise_report(
        report.original_text or "",
        getattr(user, "sex_at_birth", None) or getattr(user, "sex", None),
    )
    report.derived_title = str(summary["title"])
    report.report_date = extract_report_date(report.original_text)
    report.report_date_source = "report" if report.report_date else None
    report.attention_count = int(summary["attention_count"])
    report.values_read = int(summary["values_read"])
    report.values_expected = int(summary["values_expected"])
    report.parse_note = summary["parse_note"]  # type: ignore[assignment]
    report.parser_version = PARSER_VERSION


@app.get("/profile")
def read_profile(user: CurrentUser) -> dict[str, object]:
    """Return the signed-in patient's profile, including whether onboarding is done."""
    return profile_payload(user)


@app.put("/profile")
def update_profile(
    user: CurrentUser,
    db: DbSession,
    payload: ProfileUpdate,
) -> dict[str, object]:
    """Save the questionnaire answers that were sent; other fields are kept.

    Every key is optional, so the three onboarding screens can each save as
    the user finishes them. A failed validation stores nothing.
    """
    # ``user`` is attached to this request's session, so write to it directly.
    apply_profile_update(user, payload)
    db.commit()
    return profile_payload(user)


@app.delete("/profile")
def delete_profile(user: CurrentUser, db: DbSession) -> dict[str, bool]:
    """Delete this patient's health data: answers, consent and stored reports.

    The account (sign-in id, name, email) stays, so the user is not locked
    out; onboarding simply runs again because consent is gone.
    """
    db.query(Report).filter(Report.user_id == user.id).delete()
    db.query(Medicine).filter(Medicine.user_id == user.id).delete()
    db.query(WellnessLog).filter(WellnessLog.user_id == user.id).delete()
    db.query(QRSession).filter(QRSession.user_id == user.id).delete()
    clear_health_data(user)
    db.commit()
    return {"deleted": True}


@app.delete("/account")
def delete_account(
    user: CurrentUser,
    db: DbSession,
    _recent_auth: Annotated[dict[str, object], Depends(require_recent_authentication)],
) -> dict[str, bool]:
    """Delete API data and the verified Neon identity after recent sign-in.

    Google/Firebase identity deletion remains client-side. Neon Managed Auth
    does not expose Better Auth's self-service delete-user endpoint, so the
    same Neon transaction removes that subject's managed session, credentials,
    verification rows, and identity after validating its fresh JWT.
    """
    db.query(Report).filter(Report.user_id == user.id).delete(
        synchronize_session=False
    )
    db.query(Medicine).filter(Medicine.user_id == user.id).delete(
        synchronize_session=False
    )
    db.query(WellnessLog).filter(WellnessLog.user_id == user.id).delete(
        synchronize_session=False
    )
    db.query(QRSession).filter(QRSession.user_id == user.id).delete(
        synchronize_session=False
    )
    neon_subject = (
        _recent_auth.get("sub")
        if is_neon_claims(_recent_auth)
        else user.neon_uid
    )
    if neon_subject is not None:
        email = _recent_auth.get("email") or user.email
        db.execute(
            text('DELETE FROM neon_auth.session WHERE "userId" = :subject'),
            {"subject": neon_subject},
        )
        db.execute(
            text('DELETE FROM neon_auth.account WHERE "userId" = :subject'),
            {"subject": neon_subject},
        )
        if isinstance(email, str):
            db.execute(
                text("DELETE FROM neon_auth.verification WHERE identifier = :email"),
                {"email": email},
            )
        db.execute(
            text('DELETE FROM neon_auth."user" WHERE id = :subject'),
            {"subject": neon_subject},
        )
    db.delete(user)
    db.commit()
    return {"deleted": True}


class WellnessLogInput(BaseModel):
    """One offline-safe, idempotent wellness entry from the signed-in user."""

    model_config = ConfigDict(extra="forbid")

    client_id: str = Field(min_length=1, max_length=80)
    type: str = Field(pattern=r"^(water|steps|exercise|checkin|sleep)$")
    value: StrictInt = Field(gt=0)
    label: str | None = Field(default=None, max_length=40)
    note: str | None = Field(default=None, max_length=200)
    occurred_at: datetime | None = None
    timezone_offset_minutes: StrictInt = Field(default=0, ge=-840, le=840)

    @model_validator(mode="after")
    def validate_entry(self) -> "WellnessLogInput":
        self.client_id = self.client_id.strip()
        if not self.client_id:
            raise ValueError("Missing entry id.")
        maximum = {"water": 2000, "steps": 50000, "exercise": 480,
                   "checkin": 5, "sleep": 1440}[self.type]
        if self.value > maximum:
            raise ValueError("Entry is above the allowed amount.")
        if self.type == "checkin" and self.value < 1:
            raise ValueError("Check-in score is outside the allowed range.")
        if self.type == "sleep" and self.value < 1:
            raise ValueError("Sleep duration is outside the allowed range.")
        if self.type == "checkin" and self.note is not None:
            self.note = "".join(
                character for character in self.note
                if not unicodedata.category(character).startswith("C")
            ).strip()
        elif self.note is not None:
            raise ValueError("Notes are only used for check-ins.")
        if self.type == "exercise":
            self.label = (self.label or "Exercise").strip() or "Exercise"
        elif self.label is not None:
            raise ValueError("Labels are only used for exercise entries.")
        if self.occurred_at is not None and self.occurred_at.tzinfo is None:
            raise ValueError("Entry time must include a timezone.")
        if self.occurred_at is not None:
            now = utc_now().replace(tzinfo=timezone.utc)
            happened = self.occurred_at.astimezone(timezone.utc)
            if happened > now + timedelta(days=1) or happened < now - timedelta(days=90):
                raise ValueError("Entry time is outside the allowed date range.")
        return self


class ImportedStepsInput(BaseModel):
    """One replaceable daily step total imported from Health Connect."""

    model_config = ConfigDict(extra="forbid")

    steps: StrictInt = Field(ge=0, le=100_000)
    timezone_offset_minutes: StrictInt = Field(ge=-840, le=840)


class ImportedSleepInput(BaseModel):
    """One replaceable sleep total imported from Health Connect."""

    model_config = ConfigDict(extra="forbid")

    minutes: StrictInt = Field(ge=0, le=1440)
    source: str | None = Field(default=None, max_length=80)
    timezone_offset_minutes: StrictInt = Field(default=0, ge=-840, le=840)


_FLUID_RESTRICTION_TERMS = (
    "kidney disease",
    "chronic kidney",
    "renal disease",
    "dialysis",
    "heart failure",
    "cirrhosis",
    "liver failure",
    "hyponatremia",
    "fluid restriction",
)


def _wellness_goals(user: User) -> tuple[int | None, str, int, str]:
    """Return cautious starting estimates, never individualized prescriptions."""
    conditions = (user.conditions or "").lower()
    fluid_limited = any(term in conditions for term in _FLUID_RESTRICTION_TERMS)
    if fluid_limited:
        water_goal = None
        water_note = "Follow your clinician’s fluid limit; no estimate is shown."
    elif user.weight is not None and user.weight > 0:
        # A capped tracking estimate from the saved profile weight. It is not a
        # clinical fluid prescription; people with fluid restrictions are
        # excluded above and shown their clinician's plan instead.
        water_goal = round(user.weight * 30 / 50) * 50
        water_goal = int(max(1200, min(3600, water_goal)))
        water_note = "A starting estimate based on your saved weight."
    else:
        water_goal = 2100
        water_note = "A general starting estimate; add your weight for a tailored estimate."

    mobility_limited_terms = (
        "arthritis",
        "chronic pain",
        "mobility",
        "copd",
        "heart failure",
    )
    if any(term in conditions for term in mobility_limited_terms):
        step_goal = 4000
        step_note = "A lower starting goal based on your saved condition."
    elif conditions.strip():
        step_goal = 5000
        step_note = "A starting goal based on your saved condition."
    else:
        step_goal = 6000
        step_note = "A general starting goal."
    return water_goal, water_note, step_goal, step_note


def _wellness_tip(
    *,
    water_ml: int,
    water_goal_ml: int | None,
    steps: int,
    step_goal: int,
    exercise_label: str | None,
) -> str:
    """Local retrieval stub for short, non-diagnostic habit suggestions."""
    # Sprint 4 keeps the tip corpus on-device with the API: deterministic
    # retrieval, no external model call and no diagnosis or treatment advice.
    if water_goal_ml is None:
        return "Follow the fluid guidance your clinician or care team gave you."
    if water_ml < water_goal_ml:
        return "Log drinks as you have them to keep today’s estimate up to date."
    if exercise_label is None:
        return "A short, comfortable walk can count as movement; follow your care plan."
    if steps < step_goal:
        return "A few short walks can add steps through the day if that feels comfortable."
    return "You’ve logged today’s habits. Keep choosing what feels comfortable for you."


def _wellness_day(
    db: Session,
    user: User,
    *,
    day: date,
    timezone_offset_minutes: int,
) -> dict[str, object]:
    local_start = datetime.combine(day, time.min) - timedelta(
        minutes=timezone_offset_minutes
    )
    local_end = local_start + timedelta(days=1)
    logs = (
        db.query(WellnessLog)
        .filter(
            WellnessLog.user_id == user.id,
            WellnessLog.logged_at >= local_start,
            WellnessLog.logged_at < local_end,
        )
        .order_by(WellnessLog.logged_at, WellnessLog.id)
        .all()
    )
    water_ml = int(sum(log.value for log in logs if log.log_type == "water"))
    steps = int(sum(log.value for log in logs if log.log_type == "steps"))
    exercises = [log for log in logs if log.log_type == "exercise"]
    exercise_minutes = int(sum(log.value for log in exercises))
    exercise_label = exercises[-1].label if exercises else None
    checkins = [log for log in logs if log.log_type == "checkin"]
    sleeps = [log for log in logs if log.log_type == "sleep"]
    latest_checkin = checkins[-1] if checkins else None
    latest_sleep = sleeps[-1] if sleeps else None
    water_goal, water_note, step_goal, step_note = _wellness_goals(user)
    return {
        "date": day.isoformat(),
        "water_ml": water_ml,
        "water_goal_ml": water_goal,
        "water_goal_note": water_note,
        "steps": steps,
        "step_goal": step_goal,
        "step_goal_note": step_note,
        "exercise_label": exercise_label,
        "exercise_minutes": exercise_minutes,
        "checkin": None if latest_checkin is None else {
            "score": int(latest_checkin.value), "note": latest_checkin.note,
        },
        "sleep_minutes": int(latest_sleep.value) if latest_sleep else None,
        "daily_tip": _wellness_tip(
            water_ml=water_ml,
            water_goal_ml=water_goal,
            steps=steps,
            step_goal=step_goal,
            exercise_label=exercise_label,
        ),
    }


@app.get("/wellness/log")
def read_wellness_log(
    user: CurrentUser,
    db: DbSession,
    day: date | None = None,
    timezone_offset_minutes: Annotated[int, Query(ge=-840, le=840)] = 0,
) -> dict[str, object]:
    """Return this user's daily totals, profile-based starting goals and tip."""
    selected_day = day or utc_now().date()
    if selected_day > utc_now().date() + timedelta(days=1):
        raise HTTPException(status_code=422, detail="Choose today or an earlier day.")
    if selected_day < utc_now().date() - timedelta(days=90):
        raise HTTPException(status_code=422, detail="That day is too far in the past.")
    return _wellness_day(
        db,
        user,
        day=selected_day,
        timezone_offset_minutes=timezone_offset_minutes,
    )


@app.get("/wellness/week")
def read_wellness_week(
    request: Request,
    user: CurrentUser,
    db: DbSession,
    end: date | None = None,
    timezone_offset_minutes: int = 0,
) -> dict[str, object]:
    """Return seven account-scoped daily summaries ending on the selected day."""
    _check_rate_limit(
        request, user, scope="wellness-minute", capacity=60, period=60
    )
    today = utc_now().date()
    selected_end = end or today
    selected_start = selected_end - timedelta(days=6)
    if (
        timezone_offset_minutes < -840
        or timezone_offset_minutes > 840
        or selected_end > today + timedelta(days=1)
        or selected_start < today - timedelta(days=90)
    ):
        raise HTTPException(
            status_code=422,
            detail="Choose a valid week in the allowed window.",
        )
    return {
        "days": [
            _wellness_day(
                db,
                user,
                day=selected_start + timedelta(days=index),
                timezone_offset_minutes=timezone_offset_minutes,
            )
            for index in range(7)
        ]
    }


@app.post("/wellness/log")
def create_wellness_log(
    request: Request,
    payload: WellnessLogInput,
    user: CurrentUser,
    db: DbSession,
) -> dict[str, object]:
    """Save one water, step or exercise entry and return refreshed daily totals."""
    now = utc_now()
    _check_rate_limit(
        request, user, scope="wellness-minute", capacity=60, period=60
    )
    happened = (
        payload.occurred_at.astimezone(timezone.utc).replace(tzinfo=None)
        if payload.occurred_at is not None
        else now
    )
    if happened > now + timedelta(minutes=5) or happened < now - timedelta(days=90):
        raise HTTPException(
            status_code=422,
            detail="Log an entry from the last 90 days.",
        )

    existing = (
        db.query(WellnessLog)
        .filter(
            WellnessLog.user_id == user.id,
            WellnessLog.client_id == payload.client_id,
        )
        .one_or_none()
    )
    if existing is None:
        local_start = datetime.combine(
            (happened + timedelta(minutes=payload.timezone_offset_minutes)).date(),
            time.min,
        ) - timedelta(minutes=payload.timezone_offset_minutes)
        local_end = local_start + timedelta(days=1)
        daily_cap = {"water": 6000, "steps": 100000, "exercise": 480,
                     "checkin": 5, "sleep": 1440}[payload.type]
        current_total = (
            db.query(func.coalesce(func.sum(WellnessLog.value), 0))
            .filter(
                WellnessLog.user_id == user.id,
                WellnessLog.log_type == payload.type,
                WellnessLog.logged_at >= local_start,
                WellnessLog.logged_at < local_end,
            )
            .scalar()
        )
        if payload.type in {"water", "steps", "exercise"} and int(current_total or 0) + payload.value > daily_cap:
            raise HTTPException(
                status_code=422,
                detail="That entry would exceed the daily tracking limit.",
            )
        water_goal, _, step_goal, _ = _wellness_goals(user)
        target = (
            water_goal
            if payload.type == "water"
            else step_goal
            if payload.type == "steps"
            else None
        )
        log = WellnessLog(
            user_id=user.id,
            log_type=payload.type,
            value=payload.value,
            target=target,
            label=payload.label,
            note=payload.note,
            client_id=payload.client_id,
            logged_at=happened,
        )
        db.add(log)
        db.commit()

    local_day = (
        happened + timedelta(minutes=payload.timezone_offset_minutes)
    ).date()
    return _wellness_day(
        db,
        user,
        day=local_day,
        timezone_offset_minutes=payload.timezone_offset_minutes,
    )


@app.put("/wellness/imported-steps/{day}")
def replace_imported_steps(
    request: Request,
    day: date,
    payload: ImportedStepsInput,
    user: CurrentUser,
    db: DbSession,
) -> dict[str, object]:
    """Replace the caller's imported daily total without accumulating it."""
    _check_rate_limit(
        request, user, scope="wellness-minute", capacity=60, period=60
    )
    today = utc_now().date()
    if day > today + timedelta(days=1) or day < today - timedelta(days=90):
        raise HTTPException(status_code=422, detail="Choose a valid wellness day.")

    client_id = f"hc-steps-{day.isoformat()}"
    local_start = datetime.combine(day, time.min) - timedelta(
        minutes=payload.timezone_offset_minutes
    )
    local_end = local_start + timedelta(days=1)
    existing = (
        db.query(WellnessLog)
        .filter(
            WellnessLog.user_id == user.id,
            WellnessLog.client_id == client_id,
        )
        .one_or_none()
    )
    if existing is not None and existing.log_type != "steps":
        raise HTTPException(status_code=409, detail="Imported steps could not be updated.")

    if payload.steps == 0:
        if existing is not None:
            db.delete(existing)
            db.commit()
    else:
        current_total = int(
            db.query(func.coalesce(func.sum(WellnessLog.value), 0))
            .filter(
                WellnessLog.user_id == user.id,
                WellnessLog.log_type == "steps",
                WellnessLog.logged_at >= local_start,
                WellnessLog.logged_at < local_end,
            )
            .scalar()
        )
        existing_value = (
            existing.value
            if existing is not None
            and local_start <= existing.logged_at < local_end
            else 0
        )
        if current_total - existing_value + payload.steps > 100_000:
            raise HTTPException(
                status_code=422,
                detail="That total would exceed the daily tracking limit.",
            )
        water_goal, _, step_goal, _ = _wellness_goals(user)
        logged_at = local_start + timedelta(hours=12)
        if existing is None:
            existing = WellnessLog(
                user_id=user.id,
                log_type="steps",
                value=payload.steps,
                target=step_goal,
                label=None,
                note=None,
                client_id=client_id,
                logged_at=logged_at,
            )
            db.add(existing)
        else:
            existing.value = payload.steps
            existing.target = step_goal
            existing.logged_at = logged_at
        db.commit()

    return _wellness_day(
        db,
        user,
        day=day,
        timezone_offset_minutes=payload.timezone_offset_minutes,
    )


@app.put("/wellness/imported-sleep/{day}")
def replace_imported_sleep(
    request: Request,
    day: date,
    payload: ImportedSleepInput,
    user: CurrentUser,
    db: DbSession,
) -> dict[str, object]:
    """Replace the caller's imported overnight sleep total for one day."""
    _check_rate_limit(
        request, user, scope="wellness-minute", capacity=60, period=60
    )
    today = utc_now().date()
    if day > today + timedelta(days=1) or day < today - timedelta(days=90):
        raise HTTPException(status_code=422, detail="Choose a valid wellness day.")

    client_id = f"hc-sleep-{day.isoformat()}"
    local_start = datetime.combine(day, time.min) - timedelta(
        minutes=payload.timezone_offset_minutes
    )
    local_end = local_start + timedelta(days=1)
    existing = (
        db.query(WellnessLog)
        .filter(
            WellnessLog.user_id == user.id,
            WellnessLog.client_id == client_id,
        )
        .one_or_none()
    )
    if existing is not None and existing.log_type != "sleep":
        raise HTTPException(status_code=409, detail="Imported sleep could not be updated.")

    if payload.minutes == 0:
        if existing is not None:
            db.delete(existing)
            db.commit()
    else:
        current_total = int(
            db.query(func.coalesce(func.sum(WellnessLog.value), 0))
            .filter(
                WellnessLog.user_id == user.id,
                WellnessLog.log_type == "sleep",
                WellnessLog.logged_at >= local_start,
                WellnessLog.logged_at < local_end,
            )
            .scalar()
        )
        existing_value = (
            existing.value
            if existing is not None and local_start <= existing.logged_at < local_end
            else 0
        )
        if current_total - existing_value + payload.minutes > 1440:
            raise HTTPException(
                status_code=422,
                detail="That total would exceed the daily tracking limit.",
            )
        logged_at = local_start + timedelta(hours=12)
        if existing is None:
            db.add(
                WellnessLog(
                    user_id=user.id,
                    log_type="sleep",
                    value=payload.minutes,
                    target=None,
                    label=payload.source,
                    note=None,
                    client_id=client_id,
                    logged_at=logged_at,
                )
            )
        else:
            existing.value = payload.minutes
            existing.label = payload.source
            existing.logged_at = logged_at
        db.commit()

    return _wellness_day(
        db,
        user,
        day=day,
        timezone_offset_minutes=payload.timezone_offset_minutes,
    )


@app.delete("/wellness/imported-health")
@app.delete("/wellness/imported-steps")
def delete_imported_steps(
    request: Request,
    user: CurrentUser,
    db: DbSession,
) -> dict[str, object]:
    """Delete all caller-owned Health Connect imported wellness entries."""
    _check_rate_limit(
        request, user, scope="wellness-minute", capacity=60, period=60
    )
    count = (
        db.query(WellnessLog)
        .filter(
            WellnessLog.user_id == user.id,
            WellnessLog.client_id.like("hc-%"),
        )
        .delete(synchronize_session=False)
    )
    db.commit()
    return {"deleted": True, "count": count}


@app.delete("/wellness/log/{client_id}")
def delete_wellness_log(
    request: Request,
    client_id: str,
    user: CurrentUser,
    db: DbSession,
    timezone_offset_minutes: int = 0,
) -> dict[str, object]:
    """Remove one of the caller's entries and return that local day's totals."""
    _check_rate_limit(
        request, user, scope="wellness-minute", capacity=60, period=60
    )
    if (
        not client_id
        or len(client_id) > 80
        or timezone_offset_minutes < -840
        or timezone_offset_minutes > 840
    ):
        raise HTTPException(
            status_code=422,
            detail="Check the wellness entry and try again.",
        )
    entry = (
        db.query(WellnessLog)
        .filter(
            WellnessLog.user_id == user.id,
            WellnessLog.client_id == client_id,
        )
        .one_or_none()
    )
    if entry is None:
        raise HTTPException(
            status_code=404,
            detail="That wellness entry could not be found.",
        )
    local_day = (
        entry.logged_at + timedelta(minutes=timezone_offset_minutes)
    ).date()
    db.delete(entry)
    db.commit()
    return _wellness_day(
        db,
        user,
        day=local_day,
        timezone_offset_minutes=timezone_offset_minutes,
    )


@app.get("/risk-trends")
def risk_trends(user: CurrentUser, db: DbSession) -> dict[str, object]:
    """Rule-based trends and alerts across the signed-in user's reports.

    Parses lab values out of each report's OCR text, groups them per marker
    and applies the Sprint 3 rules (``trends.py``). ``needs_reports`` is true
    until two reports exist; single-point markers are still listed so the app
    can show "1 report so far", but never raise an alert.
    """
    rows = (
        db.query(
            Report.id,
            Report.uploaded_at,
            Report.original_text,
            Report.report_date,
            Report.report_date_source,
        )
        .filter(Report.user_id == user.id)
        .order_by(Report.uploaded_at, Report.id)
        .all()
    )
    return build_risk_trends(user, rows)


class ExperimentalDengueScreeningInput(BaseModel):
    """Values in the same fields and scales used by the local training CSV."""

    model_config = ConfigDict(extra="forbid")

    age: float = Field(gt=0, le=120)
    gender: Literal["Female", "Male", "Child"]
    hemoglobin_g_dl: float | None = Field(default=None, gt=0)
    wbc_count: float | None = Field(default=None, gt=0)
    platelet_count: float | None = Field(default=None, gt=0)
    platelet_distribution_width: float | None = Field(default=None, gt=0)

    @model_validator(mode="after")
    def require_measured_values(self) -> "ExperimentalDengueScreeningInput":
        supplied = sum(
            value is not None
            for value in (
                self.hemoglobin_g_dl,
                self.wbc_count,
                self.platelet_count,
                self.platelet_distribution_width,
            )
        )
        if supplied < 3:
            raise ValueError("Provide at least three measured blood-count values.")
        return self


@app.post("/experimental/dengue-screening")
def experimental_dengue_screening(
    payload: ExperimentalDengueScreeningInput, user: CurrentUser
) -> dict[str, object]:
    """Run the local dataset classifier only after explicit server opt-in.

    This endpoint is isolated from report uploads and existing alerts. It
    returns no diagnosis, risk tier, or treatment recommendation.
    """
    del user  # Authentication is required; patient data is never logged/stored.
    if not dengue_screening_enabled():
        raise HTTPException(
            status_code=404,
            detail="Experimental dengue screening is not enabled on this server.",
        )
    try:
        model = load_dengue_model()
    except DengueModelUnavailable as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc

    values = payload.model_dump()
    score = predict_dengue_score(values, model)
    outside = dengue_out_of_range(values, model)
    return {
        "status": "experimental_dataset_model",
        "model_version": model["model_version"],
        "positive_label_score": round(score, 4),
        "outside_training_range": outside,
        "notice": (
            "Research/demo output only. This dataset has no verified external "
            "clinical validation. This score is not a diagnosis, calibrated "
            "patient risk, or treatment recommendation."
        ),
    }


class ExperimentalAnemiaScreeningInput(BaseModel):
    """CBC features used by the local experimental training dataset."""

    model_config = ConfigDict(extra="forbid")

    hemoglobin: float = Field(gt=0, le=40)
    mch: float = Field(gt=0, le=100)
    mchc: float = Field(gt=0, le=100)
    mcv: float = Field(gt=0, le=200)


@app.post("/experimental/anemia-screening")
def experimental_anemia_screening(
    payload: ExperimentalAnemiaScreeningInput, user: CurrentUser
) -> dict[str, object]:
    """Return a local dataset score after explicit server opt-in only."""
    del user  # Authentication is required; patient values are not logged/stored.
    if not anemia_screening_enabled():
        raise HTTPException(
            status_code=404,
            detail="Experimental anemia screening is not enabled on this server.",
        )
    try:
        model = load_anemia_model()
    except AnemiaModelUnavailable as exc:
        raise HTTPException(status_code=503, detail=str(exc)) from exc

    values = payload.model_dump()
    return {
        "status": "experimental_dataset_model",
        "model_version": model["model_version"],
        "positive_label_score": round(predict_anemia_score(values, model), 4),
        "outside_training_range": anemia_out_of_range(values, model),
        "notice": (
            "Research/demo output only. The supplied dataset has no verified "
            "external clinical validation. This score is not a diagnosis, "
            "calibrated patient risk, or treatment recommendation."
        ),
    }

