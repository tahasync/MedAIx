# syntax=docker/dockerfile:1
#
# MedAIx API image (Sprint 2: OCR upload + plain-language simplification +
# profile storage + Firebase-verified sign-in).
#
# Why Docker instead of a native Render build command: the API shells out to the
# Tesseract binary (via pytesseract), and Tesseract is NOT part of Render's
# native Python runtime. apt-get packages installed during a native build
# command do not persist to the runtime container, so `tesseract` is missing at
# request time and every upload returns 503 "Tesseract is not installed".
# Baking Tesseract (plus the eng/urd traineddata) and installing PyMuPDF for
# text-aware PDF extraction and scanned-page rendering keeps uploads available
# in the Render runtime image.
#
# Runtime configuration (all read from the environment, none baked in):
#   DATABASE_URL / NEON_DATABASE_URL  required pooled Neon Postgres URL
#   FIREBASE_PROJECT_ID               public Firebase project ID used to
#                                     validate Firebase ID tokens.
#   PORT                              injected by Render; 8000 for local runs

FROM python:3.12-slim

# System dependencies, installed in a single cleaned layer to stay lean on
# Render's free tier:
#   tesseract-ocr        the OCR engine the API shells out to
#   tesseract-ocr-eng    English traineddata (english + roman_urdu modes)
#   tesseract-ocr-urd    Urdu traineddata (urdu mode uses urd+eng)
RUN apt-get update \
    && apt-get install -y --no-install-recommends \
        tesseract-ocr \
        tesseract-ocr-eng \
        tesseract-ocr-urd \
    && rm -rf /var/lib/apt/lists/*

# uv — the project's package manager (see pyproject.toml / uv.lock). Pinned so
# the image builds the same way next month; bump deliberately.
COPY --from=ghcr.io/astral-sh/uv:0.9 /uv /uvx /usr/local/bin/

WORKDIR /app

# uv settings:
#   UV_PYTHON_DOWNLOADS=never  use the image's own Python 3.12, never fetch one
#   UV_LINK_MODE=copy          make the virtualenv self-contained (real files,
#                              not hardlinks into a build cache absent from the
#                              image) so the runtime venv survives on its own
#   UV_PROJECT_ENVIRONMENT     fixed, known venv path referenced by the CMD
#   PYTHONPATH=/app            make `main` (and auth/database/models/ocr/
#                              profiles/simplify) importable without installing
#                              the flat-layout project wheel
#   PYTHONUNBUFFERED=1         log lines reach Render's log stream immediately
#   PORT                       Render injects the port; 8000 for local runs
ENV UV_PYTHON_DOWNLOADS=never \
    UV_LINK_MODE=copy \
    UV_PROJECT_ENVIRONMENT=/app/.venv \
    PYTHONPATH=/app \
    PYTHONUNBUFFERED=1 \
    PORT=8000

# Install dependencies first (without the project) so this layer is cached and
# only invalidated when pyproject.toml / uv.lock change. --no-dev leaves pytest
# and httpx out of the runtime image. Trim the uv cache so it is not baked in.
COPY pyproject.toml uv.lock ./
RUN uv sync --frozen --no-dev --no-install-project \
    && uv cache clean

# Application code. .dockerignore keeps .env, databases, tests, samples and
# caches out of the context. The small, reviewed classifier JSON artifacts are
# committed explicitly and copied with the API for the opt-in endpoints.
COPY . .

# Fail during image build if the pinned SciSpaCy model or one of the small
# MedAIx research models is missing. The classifiers remain disabled by
# default and are not used to explain patient reports.
RUN .venv/bin/python -c "import spacy; spacy.load('en_core_sci_sm')" \
    && test -s local_models/anemia_screening.json \
    && test -s local_models/dengue_screening.json

# Run as an unprivileged user. Production requires Neon/PostgreSQL and writes no
# report data to the container filesystem.
RUN useradd --system --no-create-home --uid 10001 medaix \
    && chown -R medaix:medaix /app
USER medaix

EXPOSE 8000

# Run the venv's uvicorn directly — no uv, no re-sync, fastest cold start.
# $PORT is expanded by sh when the container starts.
CMD ["sh", "-c", "exec /app/.venv/bin/uvicorn main:app --host 0.0.0.0 --port $PORT"]
