@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0.." || exit /b 1
set "MODEL=%~1"
if not defined MODEL set "MODEL=jimbomind-v2"
title BalatroPilot
if not exist ".tools\player\Scripts\python.exe" if not exist ".venv\Scripts\python.exe" goto prepare
call Pilot.cmd install || goto failed
goto ready
:prepare
call Setup.cmd || exit /b 1
if not exist ".tools\player\Scripts\python.exe" exit /b 1
:ready
echo 请自行启动 Balatro，并保持此顾问窗口打开。
call Pilot.cmd serve --model "%MODEL%" || goto failed
exit /b 0
:failed
pause
exit /b 1
