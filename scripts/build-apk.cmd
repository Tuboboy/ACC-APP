@echo off
rem ACC核查 Android 本地打包入口（Windows）
rem 用法：双击本文件，或在 cmd / PowerShell 里执行 scripts\build-apk.cmd
rem 参数会透传给 build-apk.ps1，例如：build-apk.cmd -CheckOnly
setlocal
cd /d "%~dp0.."

set "PS_EXE="
where pwsh >nul 2>&1 && set "PS_EXE=pwsh"
if not defined PS_EXE if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "PS_EXE=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not defined PS_EXE set "PS_EXE=powershell"

"%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0build-apk.ps1" %*

set RC=%errorlevel%
if %RC% neq 0 (
    echo.
    echo [失败] 退出码 %RC%
)
rem 只有双击运行时才暂停等你看结果；被脚本或计划任务调用时直接返回
echo %cmdcmdline% | find /i "%~nx0" >nul
if not errorlevel 1 pause
exit /b %RC%
