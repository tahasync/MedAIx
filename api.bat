@echo off
setlocal EnableExtensions
pushd "%~dp0api"
title MedAIx API

REM Keep uv's interpreter cache inside the ignored workspace cache when the
REM default user cache is unavailable (for example, in a restricted shell).
if not defined UV_CACHE_DIR set "UV_CACHE_DIR=%CD%\.uv-cache"

set "UV=uv"
where uv >nul 2>&1
if errorlevel 1 if exist "%USERPROFILE%\.local\bin\uv.exe" set "UV=%USERPROFILE%\.local\bin\uv.exe"

where uv >nul 2>&1
if errorlevel 1 if not exist "%UV%" (
  echo uv was not found on PATH or at:
  echo %USERPROFILE%\.local\bin\uv.exe
  echo.
  echo Open PowerShell at the repository root and install uv with:
  echo   winget install --id astral-sh.uv -e
  echo.
  pause
  popd
  exit /b 1
)

REM Local emulator smoke mode uses an isolated throwaway database and never
REM reads api\.env or the repo-root Neon credentials.
if /i not "%MEDAIX_LOCAL_TEST%"=="1" goto after_local_test_setup
if not defined TEMP set "TEMP=%LOCALAPPDATA%\Temp"
set "API_TEST_DB=%TEMP%\MedAIx-api-%RANDOM%-%RANDOM%.db"
set "DATABASE_URL=sqlite:///%API_TEST_DB:\=/%"
set "ENV=test"
set "FIREBASE_PROJECT_ID=tahasyncmedaix"
title MedAIx API - Isolated local test
:after_local_test_setup

"%UV%" run --locked --no-sync python -c "import sys; raise SystemExit(0 if sys.version_info[:2] == (3, 12) else 1)" >nul 2>&1
if errorlevel 1 (
  echo The locked API environment is missing or does not use Python 3.12.
  echo Prepare it from PowerShell at the repository root with:
  echo   .\api\setup_windows.ps1
  echo.
  pause
  popd
  exit /b 1
)

"%UV%" run --locked --no-sync python -c "import uvicorn, sqlalchemy, psycopg" >nul 2>&1
if errorlevel 1 (
  echo The API Python environment is missing required packages.
  echo From PowerShell at the repository root, run:
  echo   .\api\setup_windows.ps1
  echo.
  pause
  popd
  exit /b 1
)

if /i "%MEDAIX_LOCAL_TEST%"=="1" goto start_api

REM database.py loads api\.env and repo-root .env.local. Never echo the URL.
"%UV%" run --locked --no-sync python -c "from database import SQLALCHEMY_DATABASE_URL as u; raise SystemExit(0 if u.startswith(('postgres://','postgresql://')) else 1)" >nul 2>&1
if errorlevel 1 (
  echo A PostgreSQL Neon DATABASE_URL or NEON_DATABASE_URL is required.
  echo Add the pooled Neon URL to api\.env or the repo-root .env.local.
  echo SQLite is not accepted by this launcher.
  echo.
  pause
  popd
  exit /b 1
)

"%UV%" run --locked --no-sync python -c "import os; import database; raise SystemExit(0 if os.getenv('FIREBASE_PROJECT_ID','').strip() else 1)" >nul 2>&1
if errorlevel 1 (
  echo FIREBASE_PROJECT_ID is missing.
  echo Set it in api\.env or the repo-root .env.local.
  echo For this Firebase project, use: tahasyncmedaix
  echo.
  pause
  popd
  exit /b 1
)

REM Check DNS, credentials, and database reachability without exposing URL details.
"%UV%" run --locked --no-sync python -c "from sqlalchemy import create_engine, text; from database import SQLALCHEMY_DATABASE_URL as u; c=create_engine(u, connect_args={'connect_timeout':8}).connect(); c.execute(text('SELECT 1')); c.close()" >nul 2>&1
if errorlevel 1 (
  echo Could not connect to the configured PostgreSQL database.
  echo Check internet/DNS and the pooled Neon URL in api\.env or .env.local.
  echo The URL is not printed.
  echo.
  pause
  popd
  exit /b 1
)

:start_api
set "PYTHONUNBUFFERED=1"
set "API_PORT=8000"
if defined MEDAIX_API_PORT set "API_PORT=%MEDAIX_API_PORT%"
echo Starting MedAIx API at http://127.0.0.1:%API_PORT%
echo From the Android emulator, use http://10.0.2.2:%API_PORT%
if /i "%MEDAIX_LOCAL_TEST%"=="1" (
  echo Using an isolated temporary SQLite database. No Neon credentials are read.
) else (
  echo The configured database URL is not printed.
)
echo Press Ctrl+C to stop the API.
echo.

"%UV%" run --locked --no-sync python -m uvicorn main:app --host 0.0.0.0 --port %API_PORT%
set "API_EXIT_CODE=%ERRORLEVEL%"
if not "%API_EXIT_CODE%"=="0" (
  echo.
  echo The API exited with code %API_EXIT_CODE%.
  pause
)
if /i "%MEDAIX_LOCAL_TEST%"=="1" (
  del /q "%API_TEST_DB%" "%API_TEST_DB%-shm" "%API_TEST_DB%-wal" >nul 2>&1
)
popd
exit /b %API_EXIT_CODE%
