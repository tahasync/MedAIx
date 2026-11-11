@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title MedAIx App

set "DEFINE_FILE=%TEMP%\medaix-dart-defines-%RANDOM%-%RANDOM%.json"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\write_app_defines.ps1" -EnvFile "%~dp0api\.env" -OutputPath "%DEFINE_FILE%"
if errorlevel 1 (
  echo Could not prepare local app configuration. No key was printed.
  echo Check that api\.env contains SUPABASE_URL and SUPABASE_ANON_KEY.
  echo.
  pause
  exit /b 1
)

echo Starting MedAIx on the Android emulator.
echo API: http://10.0.2.2:8000
echo Start backend.bat and emulator.bat first.
echo The temporary define file is removed when Flutter exits.
echo.

pushd "%~dp0app"
flutter run --dart-define-from-file="%DEFINE_FILE%"
set "APP_EXIT=%ERRORLEVEL%"
popd

del /f /q "%DEFINE_FILE%" >nul 2>&1
if not "%APP_EXIT%"=="0" (
  echo.
  echo The app exited with an error.
  pause
)
exit /b %APP_EXIT%
