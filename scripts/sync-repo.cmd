@echo off
rem ACC核查 代码同步入口（Windows）：直连不通自动走反代，反代不通再走整包兜底
rem 用法：双击本文件，或在 cmd / PowerShell 里执行 scripts\sync-repo.cmd
rem 参数会透传给 sync-repo.ps1，例如：sync-repo.cmd -CheckOnly
setlocal
cd /d "%~dp0.."

set "PS_EXE="
where pwsh >nul 2>&1 && set "PS_EXE=pwsh"
if not defined PS_EXE if exist "%ProgramFiles%\PowerShell\7\pwsh.exe" set "PS_EXE=%ProgramFiles%\PowerShell\7\pwsh.exe"
if not defined PS_EXE set "PS_EXE=powershell"

rem 双击时 cmd 会带一个空参数，直接透传给 .ps1 会让 PowerShell 报"找不到位置参数"并退出
if "%~1"=="" (
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0sync-repo.ps1"
) else (
    "%PS_EXE%" -NoProfile -ExecutionPolicy Bypass -File "%~dp0sync-repo.ps1" %*
)

set RC=%errorlevel%
if %RC% neq 0 (
    echo.
    echo [失败] 退出码 %RC%
)
rem 只有双击运行时才暂停等你看结果：
rem 双击时 %cmdcmdline% 里带脚本的完整路径，命令行调用（cmd /c scripts\sync-repo.cmd）只有相对路径
rem 需要强制不暂停时，先 set ACC_NO_PAUSE=1
echo %cmdcmdline% | find /i "%~f0" >nul
if not errorlevel 1 if not defined ACC_NO_PAUSE pause
exit /b %RC%
