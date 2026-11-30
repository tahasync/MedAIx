@echo off
setlocal EnableExtensions
cd /d "%~dp0"
title MedAIx Android Emulator

REM Keep ADB logs outside the repository in a dedicated system temp folder.
if not defined TEMP set "TEMP=%LOCALAPPDATA%\Temp"
set "ADB_TEMP=%TEMP%\MedAIx-adb"
if not exist "%ADB_TEMP%" mkdir "%ADB_TEMP%" >nul 2>&1
if not exist "%ADB_TEMP%" (
  echo Could not create the ADB temp directory:
  echo %ADB_TEMP%
  echo.
  pause
  exit /b 1
)
set "TEMP=%ADB_TEMP%"
set "TMP=%ADB_TEMP%"
REM Share the standard ADB server port so Flutter, Android Studio and this
REM launcher all see the same emulator.
set "ANDROID_ADB_SERVER_PORT=5037"

if not defined ANDROID_SDK_ROOT if exist "%USERPROFILE%\AppData\Local\Android\Sdk\emulator\emulator.exe" set "ANDROID_SDK_ROOT=%USERPROFILE%\AppData\Local\Android\Sdk"
if not defined ANDROID_SDK_ROOT set "ANDROID_SDK_ROOT=%LOCALAPPDATA%\Android\Sdk"
if not defined ANDROID_HOME set "ANDROID_HOME=%ANDROID_SDK_ROOT%"

set "EMULATOR=%ANDROID_SDK_ROOT%\emulator\emulator.exe"
set "ADB=%ANDROID_SDK_ROOT%\platform-tools\adb.exe"
REM Use the short Program Files (x86) path because CMD misparses its parens in IF.
set "MINIMAL_ADB=%SystemDrive%\PROGRA~2\Minimal ADB and Fastboot\adb.exe"
if defined MEDAIX_ADB set "ADB=%MEDAIX_ADB%"
if not defined MEDAIX_ADB if exist "%MINIMAL_ADB%" set "ADB=%MINIMAL_ADB%"
set "AVD_NAME=%MEDAIX_AVD_NAME%"
set "QEMU_DIR=%ANDROID_SDK_ROOT%\emulator\qemu\windows-x86_64"
set "PATH=%QEMU_DIR%;%ANDROID_SDK_ROOT%\emulator;%ANDROID_SDK_ROOT%\emulator\lib64;%ANDROID_SDK_ROOT%\emulator\lib64\qt\lib;%PATH%"
if not exist "%EMULATOR%" (
  echo Android emulator not found:
  echo %EMULATOR%
  echo.
  pause
  exit /b 1
)
if not exist "%ANDROID_SDK_ROOT%\emulator\libglib2_windows_msvc-x86_64.dll" (
  echo Android emulator runtime DLL is missing:
  echo %ANDROID_SDK_ROOT%\emulator\libglib2_windows_msvc-x86_64.dll
  echo Repair the Android Emulator package in Android Studio SDK Manager.
  echo.
  pause
  exit /b 1
)
REM QEMU resolves this imported DLL beside its executable on some Windows
REM installs, even when the SDK's lib64 folder is on PATH.
if not exist "%QEMU_DIR%\qemu-system-x86_64.exe" (
  echo Android Emulator QEMU executable is missing:
  echo %QEMU_DIR%\qemu-system-x86_64.exe
  echo Repair the Android Emulator package in Android Studio SDK Manager.
  echo.
  pause
  exit /b 1
)
if not exist "%QEMU_DIR%\libglib2_windows_msvc-x86_64.dll" (
  copy /Y "%ANDROID_SDK_ROOT%\emulator\lib64\libglib2_windows_msvc-x86_64.dll" "%QEMU_DIR%" >nul
  if errorlevel 1 (
    echo Could not stage the QEMU runtime DLL in:
    echo %QEMU_DIR%
    echo Grant write access to the Android Emulator SDK folder or repair the package.
    echo.
    pause
    exit /b 1
  )
)
if not exist "%ADB%" (
  echo Android Debug Bridge not found:
  echo %ADB%
  echo.
  pause
  exit /b 1
)

if not defined AVD_NAME (
  "%EMULATOR%" -list-avds | findstr /x /c:"Pixel_9" >nul
  if not errorlevel 1 set "AVD_NAME=Pixel_9"
)
if not defined AVD_NAME (
  for /f "usebackq delims=" %%A in (`"%EMULATOR%" -list-avds`) do if not defined AVD_NAME set "AVD_NAME=%%A"
)
if not defined AVD_NAME (
  echo No Android virtual devices were found. Create one in Android Studio Device Manager.
  echo.
  pause
  exit /b 1
)
"%EMULATOR%" -list-avds | findstr /x /c:"%AVD_NAME%" >nul
if errorlevel 1 (
  echo Android virtual device "%AVD_NAME%" was not found. Available AVDs:
  "%EMULATOR%" -list-avds
  echo.
  echo Set MEDAIX_AVD_NAME to an available AVD name, or leave it unset to use the first AVD.
  pause
  exit /b 1
)

"%ADB%" start-server >nul 2>&1
if errorlevel 1 (
  echo Android Debug Bridge could not start its server:
  echo %ADB%
  echo Close conflicting ADB servers, then run this launcher again.
  echo.
  pause
  exit /b 1
)

"%ADB%" devices | findstr /r /c:"emulator-[0-9][0-9]*[ ]*device" >nul
if not errorlevel 1 (
  echo An Android emulator is already connected. Reusing it.
  "%ADB%" devices -l
  exit /b 0
)

echo Starting %AVD_NAME% with host GPU acceleration and a cold boot.
echo Emulator data is preserved; no wipe option is used.
echo.

"%EMULATOR%" -avd "%AVD_NAME%" -gpu host -accel on -no-snapshot-load -no-boot-anim
if errorlevel 1 (
  echo.
  echo The emulator exited with an error.
  pause
  exit /b 1
)
