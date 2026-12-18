<#
  ACC核查 Windows 桌面壳（Electron）本地打包（Windows / PowerShell）
  用法：
    powershell -ExecutionPolicy Bypass -File scripts\build-win-electron.ps1
    加 -SkipInstall 跳过 npm install，仅重新打包
#>
[CmdletBinding()]
param(
    [switch]$SkipInstall,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)

$ErrorActionPreference = 'Continue'
$AppName = 'ACC核查'

if ($PSScriptRoot) { $Root = Split-Path -Parent $PSScriptRoot } else { $Root = (Get-Location).Path }
Set-Location $Root
$Electron = Join-Path $Root 'desktop-electron'
if (-not (Test-Path (Join-Path $Electron 'main.js'))) {
    Write-Host "`n找不到 desktop-electron 工程：$Electron" -ForegroundColor Red; exit 1
}

# ---------- 1. Node >= 24（优先工程自带 .tools/node-v*）----------
function Get-NodeMajor {
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) { return 0 }
    $v = (& node -p "process.versions.node" 2>$null)
    if (-not $v) { return 0 }
    return [int]($v.TrimStart('v').Split('.')[0])
}

if ((Get-NodeMajor) -lt 24) {
    $toolsDir = Join-Path $Root '.tools'
    $bundled = Get-ChildItem $toolsDir -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'node-v*' } | Sort-Object Name -Descending | Select-Object -First 1
    if ($bundled) {
        foreach ($cand in @((Join-Path $bundled.FullName 'bin'), $bundled.FullName)) {
            if (Test-Path (Join-Path $cand 'node.exe')) { $env:Path = "$cand;$env:Path"; break }
        }
    }
}
if ((Get-NodeMajor) -lt 24) {
    $cur = Get-Command node -ErrorAction SilentlyContinue
    $curv = if ($cur) { (& node -v) } else { '无' }
    Write-Host "`n没找到 Node 24+（当前：$curv）。请装 LTS 或解压到 .tools/node-v24*" -ForegroundColor Red; exit 1
}

# ---------- 2. 镜像兜底：npm / Electron 二进制 / builder 二进制 ----------
$env:npm_config_registry = 'https://registry.npmmirror.com'
$env:ELECTRON_MIRROR = 'https://cdn.npmmirror.com/binaries/electron/'
$env:ELECTRON_BUILDER_BINARIES_MIRROR = 'https://cdn.npmmirror.com/binaries/electron-builder-binaries/'

Write-Host ("`n== 环境  Node: {0}" -f (& node -v)) -ForegroundColor Cyan

# ---------- 3. 安装依赖 ----------
Push-Location $Electron
try {
    if (-not $SkipInstall) {
        Write-Host "`== npm install" -ForegroundColor Cyan
        & npm install --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { Write-Host "`nnpm install 失败" -ForegroundColor Red; exit 1 }
    }
    Write-Host "`== 打包 Windows（NSIS + 便携 exe）" -ForegroundColor Cyan
    & npm run dist
    if ($LASTEXITCODE -ne 0) { Write-Host "`nelectron-builder 打包失败" -ForegroundColor Red; exit 1 }
} finally { Pop-Location }

# ---------- 4. 归集产物到 build/ ----------
$dist = Join-Path $Electron 'dist'
$out = Join-Path $Root 'build'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$exes = Get-ChildItem $dist -Filter '*.exe' -ErrorAction SilentlyContinue
foreach ($e in $exes) {
    Copy-Item $e.FullName (Join-Path $out $e.Name) -Force
    $sizeMb = [math]::Round($e.Length / 1MB, 1)
    Write-Host ("完成：{0}（{1} MB）" -f $e.Name, $sizeMb) -ForegroundColor Green
}
if (-not $exes) { Write-Host "`n没找到产物 exe" -ForegroundColor Red; exit 1 }
