@echo off
rem ACC核查 Windows 桌面壳（Electron）本地打包入口（Windows）
rem 用法：双击本文件，或在 cmd / PowerShell 里执行 scripts\build-win-electron.cmd
setlocal
cd /d "%~dp0.."

set "PS_EXE="
where pwsh >nul 2>&1 && set "PS_EXE=pwsh"
if not defined PS_EXE if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "PS_EXE=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not defined PS_EXE set "PS_EXE=powershell"

if "%~1"=="" (
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-win-electron.ps1"
) else (
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-win-electron.ps1" %*
)

set RC=%errorlevel%
if %RC% neq 0 (
    echo.
    echo [失败] 退出码 %RC%
)
echo %cmdcmdline% | find /i "%~f0" >nul
if not errorlevel 1 if not defined ACC_NO_PAUSE pause
exit /b %RC%
