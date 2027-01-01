@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0.." || exit /b 1
call launchers\Python.cmd "%~1" || exit /b 1
if defined BP_MODEL_READY goto ready
if defined BP_DEV goto prepare
if not exist "%PY%" goto prepare
if not exist "runtime\installed\%~1\.ready" goto prepare
if not exist ".tools\player\Lib\site-packages\ifaddr" goto prepare
if not exist ".tools\player\Lib\site-packages\cryptography" goto prepare
goto ready
:prepare
call Setup.cmd host "%~1" || exit /b 1
:ready
set "PYTHONPATH=%CD%\src"
"%PY%" -B -X utf8 -u -m balatropilot start %*
if not errorlevel 1 exit /b 0
if "%~2"=="" pause
exit /b 1
