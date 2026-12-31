@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0" || exit /b 1
title BalatroPilot JimboMind v2
call launchers\Start.cmd jimbomind-v2
