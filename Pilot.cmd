@echo off
setlocal DisableDelayedExpansion
set "PYTHONPATH=%~dp0src"
call "%~dp0launchers\Python.cmd" || exit /b 1
if not exist "%PY%" (
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\bootstrap.ps1" || exit /b 1
)
"%PY%" -B -X utf8 -u -m balatropilot %*
exit /b %errorlevel%
