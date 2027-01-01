@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0.." || exit /b 1
if not exist ".tools\player\Scripts\python.exe" (
    if exist ".venv\Scripts\python.exe" goto ready
    goto prepare
)
if not exist "runtime\installed\%~1\.ready" goto prepare
if not exist ".tools\player\Lib\site-packages\ifaddr" goto prepare
if not exist ".tools\player\Lib\site-packages\cryptography" goto prepare
goto ready
:prepare
call Setup.cmd host "%~1" || exit /b 1
if not exist ".tools\player\Scripts\python.exe" exit /b 1
:ready
if not "%~2"=="" goto direct
call Pilot.cmd start "%~1"
if not errorlevel 1 exit /b 0
pause
exit /b 1
:direct
Pilot.cmd start %*
