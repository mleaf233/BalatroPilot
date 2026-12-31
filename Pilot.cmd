@echo off
setlocal
set "PYTHONPATH=%~dp0src"
set "PY=%~dp0.venv\Scripts\python.exe"
if exist "%~dp0.tools\player\Scripts\python.exe" set "PY=%~dp0.tools\player\Scripts\python.exe"
if not exist "%PY%" (
    pushd "%~dp0" || exit /b 1
    powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\bootstrap.ps1" || goto setup_failed
    popd
    set "PY=%~dp0.tools\player\Scripts\python.exe"
)
"%PY%" -B -X utf8 -u -m balatropilot %*
exit /b %errorlevel%
:setup_failed
popd
exit /b 1
