@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0" || exit /b 1
title BalatroPilot JimboMind v2
call Pilot.cmd serve --model jimbomind-v2
if errorlevel 1 pause
