@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title MedAIx Android Emulator

set "NO_INSTALL=0"
set "BUILD_APP=1"
goto parse_args

:parse_args
if "%~1"=="" goto args_done
if /i "%~1"=="--help" goto usage
if /i "%~1"=="--no-install" (
  set "NO_INSTALL=1"
  shift
  goto parse_args
)
if /i "%~1"=="--build" (
  set "BUILD_APP=1"
  shift
  goto parse_args
)
if /i "%~1"=="--no-build" (
  set "BUILD_APP=0"
  shift
  goto parse_args
)
if /i "%~1"=="--api-port" (
  if "%~2"=="" goto usage_error
  set "MEDAIX_API_PORT=%~2"
  shift
  shift
  goto parse_args
)
echo Unknown argument: %~1
goto usage_error

:args_done
if not defined MEDAIX_API_PORT set "MEDAIX_API_PORT=8000"
powershell.exe -NoProfile -Command "$p=0; if (-not [int]::TryParse('%MEDAIX_API_PORT%', [ref]$p) -or $p -lt 1 -or $p -gt 65535) { exit 1 }" >nul 2>&1
if errorlevel 1 (
  echo Invalid API port "%MEDAIX_API_PORT%". Use a number from 1 to 65535.
  exit /b 2
)
if not defined TEMP set "TEMP=%LOCALAPPDATA%\Temp"
set "ADB_TEMP=%TEMP%\MedAIx-adb"
if not exist "%ADB_TEMP%" mkdir "%ADB_TEMP%" >nul 2>&1
if not exist "%ADB_TEMP%" (
  echo Could not create the ADB temp directory: %ADB_TEMP%
  exit /b 1
)
set "TEMP=%ADB_TEMP%"
set "TMP=%ADB_TEMP%"
set "ANDROID_ADB_SERVER_PORT=5037"

if not defined ANDROID_SDK_ROOT if exist "%USERPROFILE%\AppData\Local\Android\Sdk\emulator\emulator.exe" set "ANDROID_SDK_ROOT=%USERPROFILE%\AppData\Local\Android\Sdk"
if not defined ANDROID_SDK_ROOT set "ANDROID_SDK_ROOT=%LOCALAPPDATA%\Android\Sdk"
if not defined ANDROID_HOME set "ANDROID_HOME=%ANDROID_SDK_ROOT%"
set "EMULATOR=%ANDROID_SDK_ROOT%\emulator\emulator.exe"
set "ADB=%ANDROID_SDK_ROOT%\platform-tools\adb.exe"
set "AVD_NAME=%MEDAIX_AVD_NAME%"
set "QEMU_DIR=%ANDROID_SDK_ROOT%\emulator\qemu\windows-x86_64"
set "PATH=%QEMU_DIR%;%ANDROID_SDK_ROOT%\emulator;%ANDROID_SDK_ROOT%\emulator\lib64;%ANDROID_SDK_ROOT%\emulator\lib64\qt\lib;%PATH%"

if not exist "%EMULATOR%" (
  echo Android emulator not found: %EMULATOR%
  exit /b 1
)
if not exist "%ADB%" (
  echo Android Debug Bridge not found: %ADB%
  exit /b 1
)
if not defined AVD_NAME (
  "%EMULATOR%" -list-avds | findstr /x /c:"Medium_Phone_API_37.0" >nul
  if not errorlevel 1 set "AVD_NAME=Medium_Phone_API_37.0"
)
if not defined AVD_NAME (
  echo No default AVD "Medium_Phone_API_37.0" was found. Available AVDs:
  "%EMULATOR%" -list-avds
  echo Set MEDAIX_AVD_NAME to an installed AVD name.
  exit /b 1
)
"%EMULATOR%" -list-avds | findstr /x /c:"%AVD_NAME%" >nul
if errorlevel 1 (
  echo Android virtual device "%AVD_NAME%" was not found. Available AVDs:
  "%EMULATOR%" -list-avds
  exit /b 1
)

"%ADB%" start-server >nul 2>&1
"%ADB%" devices >"%ADB_TEMP%\adb-check.txt" 2>&1
if errorlevel 1 (
  echo Android Debug Bridge could not start. Close conflicting ADB servers and retry.
  type "%ADB_TEMP%\adb-check.txt"
  exit /b 1
)
findstr /i /c:"could not read" /c:"failed to start daemon" /c:"cannot connect to daemon" "%ADB_TEMP%\adb-check.txt" >nul
if not errorlevel 1 (
  echo Android Debug Bridge is not responding. Close conflicting ADB servers and retry.
  type "%ADB_TEMP%\adb-check.txt"
  exit /b 1
)

set "DEVICE="
call :find_device
if not defined DEVICE (
  echo Starting %AVD_NAME% in a separate window.
  start "MedAIx Android Emulator" "%EMULATOR%" -avd "%AVD_NAME%" -gpu host -accel on -no-snapshot-load -no-boot-anim
 ) else (
  echo Reusing Android emulator %DEVICE%.
)

echo Waiting for Android to boot (up to 4 minutes)...
set "DEVICE_WAIT=0"
:wait_for_device
if not defined DEVICE call :find_device
if defined DEVICE goto device_found
set /a DEVICE_WAIT+=1
if %DEVICE_WAIT% GEQ 120 goto device_timeout
powershell.exe -NoProfile -Command "Start-Sleep -Seconds 2" >nul 2>&1
goto wait_for_device

:device_found
set "BOOT_WAIT=0"
:wait_for_boot
"%ADB%" -s %DEVICE% get-state >nul 2>&1
if errorlevel 1 (
  echo Emulator connection %DEVICE% was lost; waiting for a live device...
  set "DEVICE="
  goto wait_for_device
)
"%ADB%" -s %DEVICE% shell getprop sys.boot_completed 2>nul | findstr /x "1" >nul
if not errorlevel 1 goto booted
set /a BOOT_WAIT+=1
if %BOOT_WAIT% GEQ 120 goto boot_timeout
powershell.exe -NoProfile -Command "Start-Sleep -Seconds 2" >nul 2>&1
goto wait_for_boot

:booted
echo Android is ready on %DEVICE%.
echo Checking the local API at http://127.0.0.1:%MEDAIX_API_PORT%/health ...
powershell.exe -NoProfile -Command "try { Invoke-RestMethod -Uri 'http://127.0.0.1:%MEDAIX_API_PORT%/health' -TimeoutSec 5 | Out-Null; exit 0 } catch { exit 1 }" >nul 2>&1
if errorlevel 1 (
  echo The API is not responding on port %MEDAIX_API_PORT%.
  echo Start api.bat --port %MEDAIX_API_PORT% in a separate terminal.
  echo The emulator can continue; API features will work when the service is ready.
)
if "%NO_INSTALL%"=="1" goto done
set "APK=%~dp0app\build\app\outputs\flutter-apk\app-debug.apk"
if "%BUILD_APP%"=="1" (
  echo Building the debug APK...
  pushd "%~dp0app"
  call flutter build apk --debug --dart-define=API_BASE_URL=http://10.0.2.2:%MEDAIX_API_PORT%
  if errorlevel 1 goto build_failed
  popd
)
if not exist "%APK%" (
  echo Debug APK not found: %APK%
  echo Build it with "emulator.bat --build" or run flutter build apk --debug in app\.
  exit /b 1
)
echo Installing the MedAIx debug APK...
"%ADB%" -s %DEVICE% install -r "%APK%"
if errorlevel 1 (
  echo APK installation failed.
  exit /b 1
)
echo Launching MedAIx...
"%ADB%" -s %DEVICE% shell monkey -p com.tahasync.medaix 1
if errorlevel 1 (
  echo MedAIx could not be launched.
  exit /b 1
)
:done
echo Emulator is ready. API emulator URL: http://10.0.2.2:%MEDAIX_API_PORT%
exit /b 0

:build_failed
popd
echo Flutter APK build failed. Check the Flutter output above.
exit /b 1

:find_device
"%ADB%" devices >"%ADB_TEMP%\devices.txt" 2>&1
findstr /b /c:"emulator-" "%ADB_TEMP%\devices.txt" >"%ADB_TEMP%\ready-devices.txt"
for /f "usebackq tokens=1,2" %%D in ("%ADB_TEMP%\ready-devices.txt") do if /i "%%E"=="device" if not defined DEVICE set "DEVICE=%%D"
exit /b 0

:device_timeout
echo No ready Android emulator appeared within 4 minutes.
exit /b 1

:boot_timeout
echo Android did not finish booting within 4 minutes on %DEVICE%.
exit /b 1

:usage
echo Usage: emulator.bat [--build ^| --no-build] [--no-install] [--api-port PORT]
echo.
echo Starts or reuses the configured AVD, builds and installs the debug APK, and launches MedAIx.
echo --build       Build the APK with the selected API URL (default).
echo --no-build    Install the existing APK. Its embedded API URL must match the port.
echo --no-install  Start and wait for the emulator without installing or launching the app.
echo --api-port    API port to embed in the APK (default: MEDAIX_API_PORT or 8000).
exit /b 0

:usage_error
echo Usage: emulator.bat [--build ^| --no-build] [--no-install] [--api-port PORT]
exit /b 2
