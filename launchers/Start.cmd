@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0.." || exit /b 1
set "MODEL=%~1"
if not defined MODEL set "MODEL=jimbomind-v2"
title BalatroPilot
if /i not "%MODEL%"=="jimbomind-v2" (
    uv sync --locked --all-extras --inexact --no-dev || goto failed
)
call Pilot.cmd install || goto failed
echo 请自行启动 Balatro，并保持此顾问窗口打开。
call Pilot.cmd serve --model "%MODEL%" || goto failed
exit /b 0
:failed
pause
exit /b 1
