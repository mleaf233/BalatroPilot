@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0.." || exit /b 1
set "PYTHONPATH=%CD%\src"
uv run --no-project --python 3.12 python -B -X utf8 -m balatropilot install
if errorlevel 1 goto failed
pause
exit /b 0
:failed
pause
exit /b 1
