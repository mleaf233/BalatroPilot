@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0" || exit /b 1
title BalatroPilot U33550
call launchers\Start.cmd u33550
