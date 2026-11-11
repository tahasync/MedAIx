@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title MedAIx Pixel 4 Emulator

if not defined ANDROID_SDK_ROOT if exist "%USERPROFILE%\AppData\Local\Android\Sdk\emulator\emulator.exe" set "ANDROID_SDK_ROOT=%USERPROFILE%\AppData\Local\Android\Sdk"
if not defined ANDROID_SDK_ROOT set "ANDROID_SDK_ROOT=%LOCALAPPDATA%\Android\Sdk"
if not defined ANDROID_HOME set "ANDROID_HOME=%ANDROID_SDK_ROOT%"

set "EMULATOR=%ANDROID_SDK_ROOT%\emulator\emulator.exe"
set "ADB=%ANDROID_SDK_ROOT%\platform-tools\adb.exe"
if not exist "%EMULATOR%" (
  echo Android emulator not found:
  echo %EMULATOR%
  echo.
  pause
  exit /b 1
)
if not exist "%ADB%" (
  echo Android Debug Bridge not found:
  echo %ADB%
  echo.
  pause
  exit /b 1
)

"%EMULATOR%" -list-avds | findstr /x /c:"Pixel_4" >nul
if errorlevel 1 (
  echo AVD Pixel_4 was not found. Available AVDs:
  "%EMULATOR%" -list-avds
  echo.
  pause
  exit /b 1
)

"%ADB%" devices | findstr /b /c:"emulator-" >nul
if not errorlevel 1 (
  echo An Android emulator is already running. Reusing it.
  "%ADB%" devices -l
  exit /b 0
)

echo Starting Pixel_4 with host GPU acceleration and a cold boot.
echo Emulator data is preserved; no wipe option is used.
echo.

"%EMULATOR%" -avd Pixel_4 -gpu host -accel on -no-snapshot-load
if errorlevel 1 (
  echo.
  echo The emulator exited with an error.
  pause
  exit /b 1
)
