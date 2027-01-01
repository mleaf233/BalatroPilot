@echo off
rem Shared by Pilot.cmd, Setup.cmd and the model shortcuts. Never sync into .venv.
set "PY=%~dp0..\.tools\player\Scripts\python.exe"
set "BP_DEV="
set "BP_MODEL_READY="
if not exist "%~dp0..\scripts\check_dev.py" exit /b 0
if not exist "%~dp0..\.venv\Scripts\python.exe" exit /b 0
"%~dp0..\.venv\Scripts\python.exe" -I -B -X utf8 "%~dp0..\scripts\check_dev.py" %* 2>nul
if "%errorlevel%"=="10" goto dev
if not "%errorlevel%"=="0" exit /b 0
if not "%~1"=="" set "BP_MODEL_READY=1"
:dev
set "PY=%~dp0..\.venv\Scripts\python.exe"
set "BP_DEV=1"
exit /b 0
