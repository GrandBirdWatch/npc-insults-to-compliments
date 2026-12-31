@echo off
setlocal DisableDelayedExpansion
title NPC Insults to Compliments - Uninstall
for %%F in (setup\python\python.exe setup\launcher.py setup\easy.py installer\Install.ps1 installer\Session.ps1 installer\Console.ps1 installer\payload.json installer\Deactivate.asi plugins\NPCInsultsToCompliments.asi VERSION) do if not exist "%~dp0%%F" goto incomplete
set "PSModulePath=%SystemRoot%\System32\WindowsPowerShell\v1.0\Modules"
"%~dp0setup\python\python.exe" -I -B -X utf8 "%~dp0setup\easy.py" uninstall %*
set "rc=%ERRORLEVEL%"
if not "%rc%"=="0" goto failed
if "%~1"=="" timeout /t 5 /nobreak >nul 2>&1
exit /b 0
:incomplete
echo Incomplete player package. Choose Extract All on the Windows-x64 ZIP.
echo Then open Uninstall.bat inside the new folder.
set "rc=1"
:failed
if "%~1"=="" pause
exit /b %rc%
