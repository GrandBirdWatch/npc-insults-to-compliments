@echo off
setlocal
echo Extract the ZIP first. Keep VODKA running for hot reload.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\Install.ps1"
set "result=%errorlevel%"
pause
exit /b %result%
