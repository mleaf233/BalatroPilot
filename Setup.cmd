@echo off
setlocal
chcp 65001 >nul
cd /d "%~dp0" || exit /b 1
echo BalatroPilot Windows x64 - 需要先安装 Lovely
echo 1. JimboMind v2
echo 2. U33550
echo 3. 安装两者
echo 0. 退出
choice /c 1230 /n /m "请选择模型 [1/2/3/0] "
if errorlevel 4 exit /b 0
set "MODEL=%errorlevel%"
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\vcredist.ps1" -CheckOnly
if not errorlevel 1 goto network
choice /c YN /n /m "AI 需要微软 VC++ x64 运行库。是否从微软下载、验证并打开安装程序？[Y/N] "
if errorlevel 2 exit /b 1
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\vcredist.ps1"
if "%errorlevel%"=="3010" goto restart
if errorlevel 1 goto failed
:network
choice /c YN /n /m "是否启用国内镜像加速（阿里云和 gh-proxy.com）？[Y/N] "
set "BP_MIRROR=cn"
if errorlevel 2 set "BP_MIRROR=off"
echo 正在准备 Python 和推理环境，首次下载可能需要几分钟...
powershell.exe -NoProfile -ExecutionPolicy Bypass -File "%~dp0scripts\bootstrap.ps1"
if errorlevel 1 goto failed
".tools\player\Scripts\python.exe" -B -X utf8 scripts\setup_models.py %MODEL%
if errorlevel 1 goto failed
pause
exit /b 0
:restart
echo 请重启 Windows 后重新打开 Setup.cmd。
pause
exit /b 1
:failed
echo 安装未完成。请检查上方提示，关闭顾问服务后重试。
pause
exit /b 1
