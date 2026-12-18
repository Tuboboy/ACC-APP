<#
  ACC Windows desktop shell (Electron) local build (Windows / PowerShell)
  Usage:
    powershell -ExecutionPolicy Bypass -File scripts\build-win-electron.ps1
    -SkipInstall  skip npm install, repackage only
#>
[CmdletBinding()]
param(
    [switch]$SkipInstall,
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)

$ErrorActionPreference = 'Continue'
$AppName = 'ACC'

if ($PSScriptRoot) { $Root = Split-Path -Parent $PSScriptRoot } else { $Root = (Get-Location).Path }
Set-Location $Root
$Electron = Join-Path $Root 'desktop-electron'
if (-not (Test-Path (Join-Path $Electron 'main.js'))) {
    Write-Host "`nCannot find desktop-electron project: $Electron" -ForegroundColor Red; exit 1
}

# ---------- 1. Node >= 24 (prefer bundled .tools/node-v*) ----------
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
    $curv = if ($cur) { (& node -v) } else { 'none' }
    Write-Host "`nNode 24+ required (current: $curv). Install LTS or unpack to .tools/node-v24*" -ForegroundColor Red; exit 1
}

# ---------- 2. Mirrors: npm / Electron binary / builder binary ----------
$env:npm_config_registry = 'https://registry.npmmirror.com'
$env:ELECTRON_MIRROR = 'https://cdn.npmmirror.com/binaries/electron/'
$env:ELECTRON_BUILDER_BINARIES_MIRROR = 'https://cdn.npmmirror.com/binaries/electron-builder-binaries/'

Write-Host ("`n== env  Node: {0}" -f (& node -v)) -ForegroundColor Cyan

# ---------- 3. Install ----------
Push-Location $Electron
try {
    if (-not $SkipInstall) {
        Write-Host "`n== npm install" -ForegroundColor Cyan
        & npm install --no-audit --no-fund
        if ($LASTEXITCODE -ne 0) { Write-Host "`nnpm install failed" -ForegroundColor Red; exit 1 }
    }
    Write-Host "`n== build Windows (NSIS + portable exe)" -ForegroundColor Cyan
    & npm run dist
    if ($LASTEXITCODE -ne 0) { Write-Host "`nelectron-builder failed" -ForegroundColor Red; exit 1 }
} finally { Pop-Location }

# ---------- 4. Collect artifacts to build/ ----------
$dist = Join-Path $Electron 'dist'
$out = Join-Path $Root 'build'
New-Item -ItemType Directory -Force -Path $out | Out-Null
$exes = Get-ChildItem $dist -Filter '*.exe' -ErrorAction SilentlyContinue
foreach ($e in $exes) {
    Copy-Item $e.FullName (Join-Path $out $e.Name) -Force
    $sizeMb = [math]::Round($e.Length / 1MB, 1)
    Write-Host ("Done: {0} ({1} MB)" -f $e.Name, $sizeMb) -ForegroundColor Green
}
if (-not $exes) { Write-Host "`nNo exe artifact found" -ForegroundColor Red; exit 1 }
