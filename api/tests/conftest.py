"""Shared pytest fixtures for the MedAIx API tests."""

import atexit
import os
import tempfile
from pathlib import Path
from uuid import uuid4

# Tests always use a fresh throwaway database, even when the invoking shell has
# production Neon credentials exported. Set this before any test imports the
# API modules; never let a test create or mutate real health records.
_TEST_DATABASE_PATH = Path(tempfile.gettempdir()) / f"medaix-test-{uuid4().hex}.db"
os.environ["DATABASE_URL"] = f"sqlite:///{_TEST_DATABASE_PATH.as_posix()}"
os.environ["ENV"] = "test"
os.environ["FIREBASE_PROJECT_ID"] = "tahasyncmedaix"

import database as database_module  # noqa: E402
import pytest

import ocr as ocr_module
import main as main_module


def _remove_test_database() -> None:
    database_module.engine.dispose()
    for suffix in ("", "-shm", "-wal"):
        Path(f"{_TEST_DATABASE_PATH}{suffix}").unlink(missing_ok=True)


atexit.register(_remove_test_database)


@pytest.fixture(autouse=True)
def _reset_ocr_caches() -> None:
    """Clear OCR process-lifetime caches before every test.

    ``ocr`` caches two facts that are stable in production but must not leak
    between tests: that the Tesseract binary is present (``_TESSERACT_READY``)
    and the set of installed traineddata languages (``_installed_languages``).
    ``test_urdu_upload_explains_when_language_data_is_missing`` fakes a missing
    ``urd`` model by monkeypatching ``pytesseract.get_languages``; a cache
    populated by an earlier test would hide that patch. Resetting both here
    restores per-test isolation without every test having to remember to.
    """
    ocr_module._TESSERACT_READY = False
    ocr_module._installed_languages.cache_clear()


@pytest.fixture(autouse=True)
def _reset_process_local_rate_limits() -> None:
    """Keep rate-limit state isolated between tests."""
    with main_module._RATE_LIMITER._lock:
        main_module._RATE_LIMITER._buckets.clear()
    with main_module._FAILED_AUTH_LOCK:
        main_module._FAILED_AUTH.clear()
