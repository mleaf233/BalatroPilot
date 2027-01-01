@echo off
setlocal DisableDelayedExpansion
chcp 65001 >nul
cd /d "%~dp0" || exit /b 1
if exist "resources\launchers\Start.cmd" cd resources
title BalatroPilot JimboMind v2
launchers\Start.cmd jimbomind-v2 %*
