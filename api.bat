@echo off
setlocal EnableExtensions
set "API_PORT=8000"
if defined MEDAIX_API_PORT set "API_PORT=%MEDAIX_API_PORT%"
goto parse_args

:parse_args
if "%~1"=="" goto args_done
if /i "%~1"=="--help" goto usage
if /i "%~1"=="--local-test" (
  set "MEDAIX_LOCAL_TEST=1"
  shift
  goto parse_args
)
if /i "%~1"=="--port" (
  if "%~2"=="" goto usage_error
  set "API_PORT=%~2"
  shift
  shift
  goto parse_args
)
echo Unknown argument: %~1
goto usage_error

:args_done
powershell.exe -NoProfile -Command "$p=0; if (-not [int]::TryParse('%API_PORT%', [ref]$p) -or $p -lt 1 -or $p -gt 65535) { exit 1 }" >nul 2>&1
if errorlevel 1 (
  echo Invalid API port "%API_PORT%". Use a number from 1 to 65535.
  exit /b 2
)
REM Use the same port setting as emulator.bat. Command-line --port takes priority.
set "MEDAIX_API_PORT=%API_PORT%"
pushd "%~dp0api"
if errorlevel 1 (
  echo Could not open the API directory.
  exit /b 1
)

REM The local-test mode is intended for emulator smoke tests. It uses a
REM throwaway SQLite database and the same locked API dependencies.
title MedAIx API
if /i "%MEDAIX_LOCAL_TEST%"=="1" goto local_test_setup

REM Keep uv's interpreter cache inside the ignored workspace cache when the
REM default user cache is unavailable (for example, in a restricted shell).
if not defined UV_CACHE_DIR set "UV_CACHE_DIR=%CD%\.uv-cache"

call :find_uv
if defined UV goto uv_ready
where winget >nul 2>&1
if errorlevel 1 (
  echo uv and winget are both missing. Install uv, then run api.bat again.
  echo Download: https://docs.astral.sh/uv/getting-started/installation/
  goto setup_failed
)
echo Installing uv, the API's Python environment manager...
winget install --exact --id astral-sh.uv --source winget --accept-source-agreements --accept-package-agreements
if errorlevel 1 (
  echo uv installation failed. Check the installer output and try api.bat again.
  goto setup_failed
)
set "PATH=%LOCALAPPDATA%\Microsoft\WinGet\Links;%USERPROFILE%\.local\bin;%PATH%"
call :find_uv
if not defined UV (
  echo uv was installed but could not be found. Open a new terminal and retry.
  goto setup_failed
)

:uv_ready

REM Tesseract is a required system dependency for report OCR; pytesseract alone
REM only provides the Python wrapper.
call :find_tesseract
if defined TESSERACT_EXE goto tesseract_ready
where winget >nul 2>&1
if errorlevel 1 (
  echo Tesseract OCR and winget are both missing. Install Tesseract, then retry.
  echo Download: https://github.com/UB-Mannheim/tesseract/wiki
  goto setup_failed
)
echo Installing Tesseract OCR and its English language data...
winget install --exact --id UB-Mannheim.TesseractOCR --source winget --accept-source-agreements --accept-package-agreements
if errorlevel 1 (
  echo Tesseract installation failed. Check the installer output and try again.
  goto setup_failed
)
set "PATH=%ProgramFiles%\Tesseract-OCR;%ProgramFiles(x86)%\Tesseract-OCR;%PATH%"
call :find_tesseract
if not defined TESSERACT_EXE (
  echo Tesseract was installed but could not be found. Open a new terminal and retry.
  goto setup_failed
)

:tesseract_ready
for %%T in ("%TESSERACT_EXE%") do set "PATH=%%~dpT;%PATH%"
set "TESSDATA_PREFIX=%CD%\.tessdata"
if exist "%TESSDATA_PREFIX%\eng.traineddata" goto ocr_ready
echo Preparing the English OCR language data...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%CD%\setup_ocr_languages.ps1"
if errorlevel 1 (
  echo Could not prepare Tesseract's English language data.
  goto setup_failed
)

:ocr_ready

REM Local emulator smoke mode uses an isolated throwaway database and never
REM reads api\.env or the repo-root Neon credentials.
if /i "%MEDAIX_LOCAL_TEST%"=="1" goto local_test_setup
if /i not "%MEDAIX_LOCAL_TEST%"=="1" goto after_local_test_setup

:local_test_setup
if not defined TEMP set "TEMP=%LOCALAPPDATA%\Temp"
set "API_TEST_DB=%TEMP%\MedAIx-api-%RANDOM%-%RANDOM%.db"
set "DATABASE_URL=sqlite:///%API_TEST_DB:\=/%"
set "ENV=test"
set "FIREBASE_PROJECT_ID=tahasyncmedaix"
title MedAIx API - Isolated local test
set "API_PYTHON=%CD%\.venv\Scripts\python.exe"
if not exist "%API_PYTHON%" (
  echo The local API virtual environment was not found at api\.venv.
  echo Run api.bat without --local-test once to prepare the locked environment.
  goto setup_failed
)
"%API_PYTHON%" -c "import fastapi, sqlalchemy, uvicorn" >nul 2>&1
if errorlevel 1 (
  echo The local API virtual environment is missing required packages.
  echo Run api.bat without --local-test once to prepare the locked environment.
  goto setup_failed
)
goto start_api

:after_local_test_setup

echo Checking the API's Python 3.12 runtime and locked packages...
"%UV%" python install 3.12
if errorlevel 1 (
  echo Could not install Python 3.12. Check your internet connection and retry.
  goto setup_failed
)
"%UV%" sync --locked --no-dev --python 3.12
if errorlevel 1 (
  echo Could not install the locked API dependencies. Check the output and retry.
  goto setup_failed
)

if /i "%MEDAIX_LOCAL_TEST%"=="1" goto start_api

REM database.py loads api\.env and repo-root .env.local. Never echo the URL.
"%UV%" run --locked --no-sync python -c "from database import SQLALCHEMY_DATABASE_URL as u; raise SystemExit(0 if u.startswith(('postgres://','postgresql://')) else 1)" >nul 2>&1
if errorlevel 1 (
  echo A PostgreSQL Neon DATABASE_URL or NEON_DATABASE_URL is required.
  echo Add the pooled Neon URL to api\.env or the repo-root .env.local.
  echo SQLite is not accepted by this launcher.
  popd
  exit /b 1
)

"%UV%" run --locked --no-sync python -c "import os; import database; raise SystemExit(0 if os.getenv('FIREBASE_PROJECT_ID','').strip() else 1)" >nul 2>&1
if errorlevel 1 (
  echo FIREBASE_PROJECT_ID is missing.
  echo Set it in api\.env or the repo-root .env.local.
  echo For this Firebase project, use: tahasyncmedaix
  popd
  exit /b 1
)

REM Check DNS, credentials, and database reachability without exposing URL details.
"%UV%" run --locked --no-sync python -c "from sqlalchemy import create_engine, text; from database import SQLALCHEMY_DATABASE_URL as u; c=create_engine(u, connect_args={'connect_timeout':8}).connect(); c.execute(text('SELECT 1')); c.close()" >nul 2>&1
if errorlevel 1 (
  echo Could not connect to the configured PostgreSQL database.
  echo Check internet/DNS and the pooled Neon URL in api\.env or .env.local.
  echo The URL is not printed.
  popd
  exit /b 1
)

:start_api
set "PYTHONUNBUFFERED=1"
echo Starting MedAIx API at http://127.0.0.1:%API_PORT%
echo Health endpoint: http://127.0.0.1:%API_PORT%/health
echo From the Android emulator, use http://10.0.2.2:%API_PORT%
echo In another terminal, run emulator.bat --api-port %API_PORT%
if /i "%MEDAIX_LOCAL_TEST%"=="1" (
  echo Using an isolated temporary SQLite database. No Neon credentials are read.
) else (
  echo The configured database URL is not printed.
)
echo Press Ctrl+C to stop the API.
echo.

if defined API_PYTHON goto start_api_with_python
"%UV%" run --locked --no-sync python -m uvicorn main:app --host 0.0.0.0 --port %API_PORT%
goto api_process_finished

:start_api_with_python
"%API_PYTHON%" -m uvicorn main:app --host 0.0.0.0 --port %API_PORT%

:api_process_finished
set "API_EXIT_CODE=%ERRORLEVEL%"
if not "%API_EXIT_CODE%"=="0" (
  echo.
  echo The API exited with code %API_EXIT_CODE%.
)
if /i "%MEDAIX_LOCAL_TEST%"=="1" (
  del /q "%API_TEST_DB%" "%API_TEST_DB%-shm" "%API_TEST_DB%-wal" >nul 2>&1
)
popd
exit /b %API_EXIT_CODE%

:find_uv
set "UV="
for /f "delims=" %%U in ('where uv 2^>nul') do if not defined UV set "UV=%%U"
if not defined UV if exist "%USERPROFILE%\.local\bin\uv.exe" set "UV=%USERPROFILE%\.local\bin\uv.exe"
if not defined UV if exist "%LOCALAPPDATA%\Microsoft\WinGet\Links\uv.exe" set "UV=%LOCALAPPDATA%\Microsoft\WinGet\Links\uv.exe"
exit /b 0

:find_tesseract
set "TESSERACT_EXE="
for /f "delims=" %%T in ('where tesseract 2^>nul') do if not defined TESSERACT_EXE set "TESSERACT_EXE=%%T"
if not defined TESSERACT_EXE if exist "%ProgramFiles%\Tesseract-OCR\tesseract.exe" set "TESSERACT_EXE=%ProgramFiles%\Tesseract-OCR\tesseract.exe"
if not defined TESSERACT_EXE if exist "%ProgramFiles(x86)%\Tesseract-OCR\tesseract.exe" set "TESSERACT_EXE=%ProgramFiles(x86)%\Tesseract-OCR\tesseract.exe"
exit /b 0

:setup_failed
echo.
popd
exit /b 1

:usage
echo Usage: api.bat [--local-test] [--port PORT]
echo.
echo --local-test  Use an isolated temporary SQLite database and avoid Neon credentials.
echo --port PORT   Override the listening port (default: 8000).
exit /b 0

:usage_error
echo Usage: api.bat [--local-test] [--port PORT]
exit /b 2
