@echo off
setlocal
echo Extract the ZIP and close GTA VI and VODKA before continuing.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\Install.ps1"
set "result=%errorlevel%"
pause
exit /b %result%
