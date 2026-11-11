@echo off
call "%~dp0backend.bat" %*
exit /b %errorlevel%
