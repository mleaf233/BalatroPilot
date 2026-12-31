@echo off
setlocal
set "PYTHONPATH=%~dp0src"
set "PY=%~dp0.venv\Scripts\python.exe"
if not exist "%PY%" (
    pushd "%~dp0" || exit /b 1
    uv sync --locked --extra jimbomind --no-dev || goto setup_failed
    popd
)
"%PY%" -B -X utf8 -u -m balatropilot %*
exit /b %errorlevel%
:setup_failed
popd
exit /b 1
