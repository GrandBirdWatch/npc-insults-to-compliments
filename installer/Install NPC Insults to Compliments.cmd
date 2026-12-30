@echo off
setlocal
echo Extract the ZIP first. Use the external VISE root for VODKA, native LMB or Tequila.
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0installer\Install.ps1"
set "result=%errorlevel%"
pause
exit /b %result%
