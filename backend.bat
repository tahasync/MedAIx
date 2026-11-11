@echo off
setlocal EnableExtensions
cd /d "%~dp0api"
title MedAIx API - Neon Postgres

set "PYTHON=%~dp0api\.venv\Scripts\python.exe"
if not exist "%PYTHON%" (
  echo The API virtual environment was not found:
  echo %PYTHON%
  echo Run "uv sync --locked --dev" in the api folder first.
  echo.
  pause
  exit /b 1
)

REM Read the configured URL without printing it, and refuse SQLite before the
REM server starts. database.py loads api\.env and repo-root .env.local.
"%PYTHON%" -c "from database import SQLALCHEMY_DATABASE_URL as u; raise SystemExit(0 if u.startswith(('postgres://','postgresql://')) else 1)"
if errorlevel 1 (
  echo A PostgreSQL Neon DATABASE_URL or NEON_DATABASE_URL is required.
  echo Add the pooled URL to api\.env or the repo-root .env.local.
  echo No database URL or SQLite URL was accepted; no server was started.
  echo.
  pause
  exit /b 1
)

echo Starting MedAIx API with PostgreSQL at http://127.0.0.1:8000
echo From the Pixel 4 emulator, the PC is http://10.0.2.2:8000
echo The database URL is not printed.
echo.

"%PYTHON%" -m uvicorn main:app --reload --host 0.0.0.0 --port 8000
if errorlevel 1 (
  echo.
  echo The API exited with an error.
  pause
  exit /b 1
)
