<#
  ACC核查 Android 本地打包（Windows / PowerShell 版）
  与 Mac 上的 scripts/build-apk.sh 行为一致：同步 Web 资源 → Gradle 编译 → 产出 build\ACC核查-debug.apk

  用法：
    scripts\build-apk.cmd                     # 双击或命令行，最省事
    powershell -ExecutionPolicy Bypass -File scripts\build-apk.ps1
    pwsh -File scripts\build-apk.ps1
    加 -CheckOnly 只体检环境不编译，加 -SkipSync 跳过 npm install / cap sync

  兼容 Windows PowerShell 5.1 和 PowerShell 7。
#>
[CmdletBinding()]
param(
    [switch]$CheckOnly,
    [switch]$SkipSync,
    # 双击 .cmd 时 cmd 会混进来一个空参数，这里兜住，否则 PowerShell 会以"找不到位置参数"直接退出
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)

# 调用外部命令时不要因 stderr 输出而中断（npm / java / gradle 都很吵），改用 $LASTEXITCODE 判断
$ErrorActionPreference = 'Continue'
$AppName = 'ACC核查'

# ---------- 定位工程根目录（本脚本在 scripts\ 下）----------
if ($PSScriptRoot) { $Root = Split-Path -Parent $PSScriptRoot } else { $Root = (Get-Location).Path }
Set-Location $Root
if (-not (Test-Path (Join-Path $Root 'capacitor.config.json'))) {
    Write-Host "`n这不是 Capacitor 工程根目录：$Root" -ForegroundColor Red
    exit 1
}

function Say($msg) { Write-Host "`n== $msg" -ForegroundColor Cyan }
function Die($msg) { Write-Host "`n$msg" -ForegroundColor Red; exit 1 }

# ---------- 1. Node >= 24（Capacitor CLI 9 要求）----------
function Get-NodeMajor {
    if (-not (Get-Command node -ErrorAction SilentlyContinue)) { return 0 }
    $v = (& node -p "process.versions.node" 2>$null)
    if (-not $v) { return 0 }
    return [int]($v.TrimStart('v').Split('.')[0])
}

if ((Get-NodeMajor) -lt 24) {
    # 工程自带 / 之前下载过的 Node 优先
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
    if ($cur) { $curv = (& node -v) } else { $curv = '无' }
    Die "没找到 Node 24+（当前：$curv）。
  装一个 LTS 即可：winget install OpenJS.NodeJS.LTS
  （Capacitor CLI 9 硬性要求 Node >= 24，Node 22 会直接报错）"
}

# ---------- 2. JDK 21 ----------
$javaOk = $false
if ($env:JAVA_HOME -and (Test-Path (Join-Path $env:JAVA_HOME 'bin\java.exe'))) { $javaOk = $true }
if (-not $javaOk -and (Get-Command java -ErrorAction SilentlyContinue)) { $javaOk = $true }

if (-not $javaOk) {
    $candidates = @(
        'F:\Dev\jdk21',
        'C:\Program Files\Java\jdk-21',
        'C:\Program Files\Android\Android Studio\jbr'
    )
    $adopt = Get-ChildItem 'C:\Program Files\Eclipse Adoptium' -Directory -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -like 'jdk-21*' } | Sort-Object Name -Descending | Select-Object -First 1
    if ($adopt) { $candidates += $adopt.FullName }
    foreach ($c in $candidates) {
        if (Test-Path (Join-Path $c 'bin\java.exe')) {
            $env:JAVA_HOME = $c
            $env:Path = "$(Join-Path $c 'bin');$env:Path"
            $javaOk = $true
            break
        }
    }
}
if (-not $javaOk) {
    Die "没找到 JDK 21。
  推荐：winget install EclipseAdoptium.Temurin.21.JDK
  或解压到 F:\Dev\jdk21 并把 JAVA_HOME 指过去"
}

$javaRaw = (& java -version 2>&1 | Out-String)
# PowerShell 5.1 会给 stderr 每行加 "java.exe : " 前缀，这里统一洗掉再取版本号那一段
if ($javaRaw -match 'openjdk version "([^"]+)"[^\r\n]*') {
    $javaVersion = "OpenJDK $($Matches[1])"
} else {
    $javaVersion = (($javaRaw -split "`r?`n" | Where-Object { $_ -match 'version' } | Select-Object -First 1) -replace '^\s*\S+\.exe\s*:\s*', '').Trim()
}
$javaMajor = 0
if ($javaRaw -match 'version "(\d+)') { $javaMajor = [int]$Matches[1] }
if ($javaMajor -lt 17) { Die "JDK 版本太低（$javaVersion）。Gradle 9 需要 JDK 17+，本工程按 21 配。" }

# ---------- 3. Android SDK ----------
$sdk = $env:ANDROID_HOME
if (-not $sdk) { $sdk = $env:ANDROID_SDK_ROOT }
if (-not $sdk) { $sdk = 'F:\Dev\Android\sdk' }
if (-not (Test-Path $sdk)) { $sdk = Join-Path $env:LOCALAPPDATA 'Android\Sdk' }
if (-not (Test-Path $sdk)) {
    Die "没找到 Android SDK。
  默认会找：ANDROID_HOME → F:\Dev\Android\sdk → %LOCALAPPDATA%\Android\Sdk
  装法：命令行工具解压到 SDK 目录后执行
    sdkmanager --install 'platform-tools' 'platforms;android-37.0' 'build-tools;37.0.0'"
}

$platforms = Get-ChildItem (Join-Path $sdk 'platforms') -Directory -ErrorAction SilentlyContinue
$buildTools = Get-ChildItem (Join-Path $sdk 'build-tools') -Directory -ErrorAction SilentlyContinue
if (-not $platforms -or -not $buildTools) {
    Die "Android SDK 不完整（缺 platforms 或 build-tools）：$sdk
  执行：sdkmanager --install 'platform-tools' 'platforms;android-37.0' 'build-tools;37.0.0'"
}

$env:ANDROID_HOME = $sdk
$env:ANDROID_SDK_ROOT = $sdk
if (-not $env:GRADLE_USER_HOME -and (Test-Path 'F:\Dev\gradle')) { $env:GRADLE_USER_HOME = 'F:\Dev\gradle' }

# local.properties 里的反斜杠必须转义，否则 Gradle 解析错
$sdkEscaped = $sdk.TrimEnd('\').Replace('\', '\\')
Set-Content -Path (Join-Path $Root 'android\local.properties') -Value "sdk.dir=$sdkEscaped" -Encoding ascii

# ---------- 环境汇总 ----------
Say "环境"
Write-Host ("  Node      : {0}" -f (& node -v))
Write-Host ("  JDK       : {0}  ({1})" -f $env:JAVA_HOME, $javaVersion)
Write-Host ("  SDK       : {0}" -f $sdk)
Write-Host ("  Platform  : {0}" -f (($platforms.Name) -join ', '))
Write-Host ("  BuildTools: {0}" -f (($buildTools.Name) -join ', '))
if ($env:GRADLE_USER_HOME) { Write-Host ("  Gradle缓存: {0}" -f $env:GRADLE_USER_HOME) }

if ($CheckOnly) { Say "只体检，不编译"; exit 0 }

# ---------- 4. 同步 Web 资源 ----------
if (-not $SkipSync) {
    Say "同步 Web 资源（npm install + cap sync android）"
    & npm install --no-audit --no-fund
    if ($LASTEXITCODE -ne 0) { Die "npm install 失败" }
    & npx cap sync android
    if ($LASTEXITCODE -ne 0) { Die "cap sync android 失败" }
} else {
    Say "跳过同步（-SkipSync）"
}

# ---------- 5. 编译 debug APK ----------
Say "编译 debug APK"
$androidDir = Join-Path $Root 'android'
$gradlew = Join-Path $androidDir 'gradlew.bat'
Push-Location $androidDir
try {
    if (Test-Path $gradlew) {
        & $gradlew assembleDebug --no-daemon
    } else {
        if (-not (Get-Command gradle -ErrorAction SilentlyContinue)) {
            Die "既没有 android\gradlew.bat，也没有全局 gradle"
        }
        & gradle assembleDebug --no-daemon
    }
    $code = $LASTEXITCODE
} finally { Pop-Location }
if ($code -ne 0) { Die "gradle 编译失败，看上面的报错" }

$apk = Get-ChildItem (Join-Path $androidDir 'app\build\outputs\apk\debug') -Filter '*.apk' -ErrorAction SilentlyContinue |
    Select-Object -First 1
if (-not $apk) { Die "没找到产物 apk" }

New-Item -ItemType Directory -Force -Path (Join-Path $Root 'build') | Out-Null
$target = Join-Path $Root "build\$AppName-debug.apk"
Copy-Item $apk.FullName $target -Force

$sizeMb = [math]::Round((Get-Item $target).Length / 1MB, 1)
Say "完成：$target（$sizeMb MB）"
Write-Host "装到手机：adb install -r `"$target`""
Write-Host "或把 apk 发到手机点安装，需允许「安装未知来源应用」"
