@echo off
setlocal EnableExtensions
cd /d "%~dp0api"
title MedAIx API - Neon Postgres

set "PYTHON=%~dp0api\.venv\Scripts\python.exe"

if not exist "%PYTHON%" (
  echo The API Python environment was not found:
  echo %PYTHON%
  echo.
  echo Open PowerShell at the repository root and run:
  echo   .\api\setup_windows.ps1
  echo.
  pause
  exit /b 1
)

"%PYTHON%" -c "import sys; raise SystemExit(0 if sys.version_info[:2] == (3, 12) else 1)" >nul 2>&1
if errorlevel 1 (
  echo The API environment must use Python 3.12.
  echo Recreate it from PowerShell at the repository root with:
  echo   .\api\setup_windows.ps1
  echo.
  pause
  exit /b 1
)

"%PYTHON%" -c "import uvicorn, sqlalchemy, psycopg" >nul 2>&1
if errorlevel 1 (
  echo The API Python environment is missing required packages.
  echo From PowerShell at the repository root, run:
  echo   .\api\setup_windows.ps1
  echo.
  pause
  exit /b 1
)

REM database.py loads api\.env and repo-root .env.local. Never echo the URL.
"%PYTHON%" -c "import os; from database import SQLALCHEMY_DATABASE_URL as u; raise SystemExit(0 if u.startswith(('postgres://','postgresql://')) else 1)" >nul 2>&1
if errorlevel 1 (
  echo A PostgreSQL Neon DATABASE_URL or NEON_DATABASE_URL is required.
  echo Add the pooled Neon URL to api\.env or the repo-root .env.local.
  echo SQLite is not accepted by this launcher.
  echo.
  pause
  exit /b 1
)

"%PYTHON%" -c "import os; import database; raise SystemExit(0 if os.getenv('FIREBASE_PROJECT_ID','').strip() else 1)" >nul 2>&1
if errorlevel 1 (
  echo FIREBASE_PROJECT_ID is missing.
  echo Set it in api\.env or the repo-root .env.local.
  echo For this Firebase project, use: tahasyncmedaix
  echo.
  pause
  exit /b 1
)

REM Check DNS, credentials, and database reachability without exposing URL details.
"%PYTHON%" -c "from sqlalchemy import create_engine, text; from database import SQLALCHEMY_DATABASE_URL as u; c=create_engine(u, connect_args={'connect_timeout':8}).connect(); c.execute(text('SELECT 1')); c.close()" >nul 2>&1
if errorlevel 1 (
  echo Could not connect to the configured PostgreSQL database.
  echo Check internet/DNS and the pooled Neon URL in api\.env or .env.local.
  echo The URL is not printed.
  echo.
  pause
  exit /b 1
)

set "PYTHONUNBUFFERED=1"
echo Starting MedAIx API at http://127.0.0.1:8000
echo From the Android emulator, use http://10.0.2.2:8000
echo The configured database URL is not printed.
echo Press Ctrl+C to stop the API.
echo.

"%PYTHON%" -m uvicorn main:app --host 0.0.0.0 --port 8000
set "API_EXIT_CODE=%ERRORLEVEL%"
if not "%API_EXIT_CODE%"=="0" (
  echo.
  echo The API exited with code %API_EXIT_CODE%.
  pause
)
exit /b %API_EXIT_CODE%
