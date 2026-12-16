<#
  ACC核查 代码同步（Windows / PowerShell 版）

  GitHub 直连正常就走直连；直连不通自动降级到反代；反代也不通再用整包 zip 兜底。
  每次都会先测通行性再决定走哪条，不会把 origin 改死，网络恢复后自动回到直连。

  用法：
    scripts\sync-repo.cmd                        # 同步当前工程到最新
    scripts\sync-repo.cmd -CheckOnly             # 只探测各通道通不通，不改任何东西
    scripts\sync-repo.cmd -Channel gh-proxy      # 强制走某个通道：direct / gh-proxy / ghproxy-net / zip
    scripts\sync-repo.cmd -Path D:\work\ACC-iOS  # 指定目录；目录里还没有仓库就先克隆进去
    scripts\sync-repo.cmd -Recover               # zip 兜底后，网络恢复时把 git 记录对齐到远端

  兼容 Windows PowerShell 5.1 和 PowerShell 7。
#>
[CmdletBinding()]
param(
    [string]$Path = '',
    [string]$Branch = 'main',
    [ValidateSet('auto', 'direct', 'gh-proxy', 'ghproxy-net', 'zip')]
    [string]$Channel = 'auto',
    [switch]$CheckOnly,
    [switch]$Recover,
    # 双击 .cmd 时 cmd 会混进来一个空参数，这里兜住
    [Parameter(ValueFromRemainingArguments = $true)][string[]]$Rest
)

$ErrorActionPreference = 'Continue'
$RepoSlug = 'Tuboboy/ACC-APP'
$DirectUrl = "https://github.com/$RepoSlug.git"
$Proxies = [ordered]@{
    'gh-proxy'    = "https://gh-proxy.com/https://github.com/$RepoSlug.git"
    'ghproxy-net' = "https://ghproxy.net/https://github.com/$RepoSlug.git"
}
$ZipUrls = @(
    "https://gh-proxy.com/https://github.com/$RepoSlug/archive/refs/heads/$Branch.zip",
    "https://ghproxy.net/https://github.com/$RepoSlug/archive/refs/heads/$Branch.zip"
)

# 网络卡死时不要干等：低于 1KB/s 持续 30 秒就主动断
$env:GIT_TERMINAL_PROMPT = '0'
$env:GIT_HTTP_LOW_SPEED_LIMIT = '1000'
$env:GIT_HTTP_LOW_SPEED_TIME = '30'

function Say($m) { Write-Host "`n== $m" -ForegroundColor Cyan }
function Info($m) { Write-Host "   $m" }
function Warn($m) { Write-Host "   $m" -ForegroundColor Yellow }
function Die($m) { Write-Host "`n$m" -ForegroundColor Red; exit 1 }

function Call-Git { param([string[]]$GitArgs)
    $out = (& $GitBin @GitArgs 2>&1 | Out-String)
    [pscustomobject]@{ Code = $LASTEXITCODE; Out = $out }
}

function Get-ChannelUrl([string]$name) {
    if ($name -eq 'direct') { return $DirectUrl }
    return $Proxies[$name]
}

# 探测一条通道：ls-remote 只握手不传数据，几秒内就能判定通不通
function Test-Channel([string]$name) {
    $url = Get-ChannelUrl $name
    $sw = [Diagnostics.Stopwatch]::StartNew()
    $r = Call-Git @('ls-remote', '--heads', $url, $Branch)
    $sw.Stop()
    $head = '-'
    if ($r.Out -match '(?m)^([0-9a-f]{40})\s+refs/heads/') { $head = $Matches[1].Substring(0, 7) }
    $err = ''
    if ($r.Code -ne 0) {
        $line = ($r.Out -split "`n" | Where-Object { $_ -match '\S' } | Select-Object -First 1)
        if ($line) { $err = ($line -replace '\s+', ' ').Trim() }
    }
    [pscustomobject]@{
        Name = $name; Url = $url; Ok = ($r.Code -eq 0)
        Seconds = [math]::Round($sw.Elapsed.TotalSeconds, 1); Head = $head; Err = $err
    }
}

if (-not (Get-Command git -ErrorAction SilentlyContinue)) {
    Die "没找到 git。装一个：winget install --source winget Git.Git"
}
# 固定 git 的绝对路径：PowerShell 里同名函数会遮蔽外部命令，这里彻底避开这个坑
$GitBin = (Get-Command -Name git -CommandType Application | Select-Object -First 1).Source

# ---------- 目标目录 ----------
if (-not $Path) { $Path = Split-Path -Parent $PSScriptRoot }
$Path = [IO.Path]::GetFullPath($Path)
$isRepo = Test-Path (Join-Path $Path '.git')

# ---------- 只探测通道 ----------
if ($Channel -eq 'auto') { $chain = @('direct') + @($Proxies.Keys) + @('zip') }
else { $chain = @($Channel) }

if ($CheckOnly) {
    Say "通道探测（$RepoSlug，分支 $Branch）"
    foreach ($n in (@('direct') + @($Proxies.Keys))) {
        $t = Test-Channel $n
        if ($t.Ok) {
            Write-Host ("   {0,-12} 可用  {1,5:N1}s  远端 {2}" -f $t.Name, $t.Seconds, $t.Head) -ForegroundColor Green
        } else {
            Write-Host ("   {0,-12} 不通  {1,5:N1}s  {2}" -f $t.Name, $t.Seconds, $t.Err) -ForegroundColor DarkGray
        }
    }
    foreach ($u in $ZipUrls) { Write-Host ("   {0,-12} 兜底        {1}" -f 'zip', $u) -ForegroundColor DarkGray }
    Say "只探测，未改动任何东西"
    exit 0
}

# ---------- 对齐 git 记录（zip 兜底之后用）----------
if ($Recover) {
    if (-not $isRepo) { Die "$Path 不是 git 仓库，没有可对齐的记录" }
    Warn "会把 $Path 的 HEAD 强制对齐到远端，未提交的本地改动会丢"
    foreach ($n in (@('direct') + @($Proxies.Keys))) {
        $t = Test-Channel $n
        if (-not $t.Ok) { Info "$($t.Name) 不通，试下一条"; continue }
        $f = Call-Git @('-C', $Path, 'fetch', '--no-tags', $t.Url, "${Branch}:refs/remotes/origin/$Branch")
        if ($f.Code -ne 0) { Info "$($t.Name) fetch 失败，试下一条"; continue }
        & $GitBin -C $Path reset --hard "origin/$Branch" | Out-Null
        if ($LASTEXITCODE -eq 0) {
            Say "已通过 $($t.Name) 对齐到 origin/$Branch（$(& $GitBin -C $Path rev-parse --short HEAD)）"
            exit 0
        }
    }
    Die "所有通道都拿不到远端提交，暂时没法对齐"
}

# ---------- 同步 ----------
Say "仓库：$Path"
if ($isRepo) {
    $before = (& $GitBin -C $Path rev-parse --short HEAD 2>$null)
    Info "当前版本：$before"
} else {
    $before = '（无仓库）'
    Info "目录里还没有仓库，将克隆一份"
}

function Invoke-GitSync([string]$url) {
    $f = Call-Git @('-C', $Path, 'fetch', '--no-tags', $url, "${Branch}:refs/remotes/origin/$Branch")
    if ($f.Code -ne 0) { return $false }
    $m = Call-Git @('-C', $Path, 'merge', '--ff-only', "origin/$Branch")
    if ($m.Code -ne 0) {
        # 不是网络问题，是本地有提交/分叉，换通道也没用
        $script:StopReason = "本地有未推送的提交或与远端分叉，没有自动合并。先自己处理：`n  git -C `"$Path`" log --oneline origin/$Branch..HEAD"
        return $false
    }
    return $true
}

function Invoke-Clone([string]$url) {
    $c = Call-Git @('clone', '--branch', $Branch, '--single-branch', $url, $Path)
    if ($c.Code -ne 0) { return $false }
    # 克隆出来的仓库把 origin 指回官方地址，下次网络好了直接直连
    & $GitBin -C $Path remote set-url origin $DirectUrl 2>$null
    return $true
}

function Invoke-ZipSync {
    $tmp = Join-Path $env:TEMP ("acc-zip-" + [Guid]::NewGuid().ToString('N').Substring(0, 8))
    New-Item -ItemType Directory -Force -Path $tmp | Out-Null
    $zip = Join-Path $tmp 'src.zip'
    $got = $false
    foreach ($u in $ZipUrls) {
        Info "下载 $u"
        if (Get-Command curl.exe -ErrorAction SilentlyContinue) {
            & curl.exe -L --fail --max-time 300 --silent -o $zip $u
            if ($LASTEXITCODE -eq 0 -and (Test-Path $zip) -and ((Get-Item $zip).Length -gt 100000)) { $got = $true; break }
        } else {
            try { Invoke-WebRequest -Uri $u -OutFile $zip -UseBasicParsing; $got = $true; break } catch { }
        }
    }
    if (-not $got) { Warn 'zip 也没下下来'; Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue; return $false }

    $ex = Join-Path $tmp 'x'
    try { Expand-Archive -Path $zip -DestinationPath $ex -Force } catch { Warn "解压失败：$_"; return $false }
    $src = Get-ChildItem $ex -Directory | Select-Object -First 1
    if (-not $src) { Warn '解压后没找到工程目录'; return $false }

    if (-not (Test-Path $Path)) { New-Item -ItemType Directory -Force -Path $Path | Out-Null }
    $hadGit = Test-Path (Join-Path $Path '.git')
    Copy-Item -Path (Join-Path $src.FullName '*') -Destination $Path -Recurse -Force

    # zip 里的换行符是 LF，绕过了 .gitattributes；让 git 按属性重写一遍工作区（.cmd/.bat/.ps1 要 CRLF）
    if (-not $hadGit) {
        & $GitBin -C $Path init -q 2>$null
        & $GitBin -C $Path remote add origin $DirectUrl 2>$null
    }
    & $GitBin -C $Path add -A 2>$null | Out-Null
    & $GitBin -C $Path checkout-index -a -f 2>$null | Out-Null
    if ($hadGit) {
        & $GitBin -C $Path reset -q 2>$null | Out-Null
    } else {
        & $GitBin -C $Path -c user.name=ACC-local -c user.email=acc@local commit -q -m "从 GitHub 快照导入" 2>$null
        Info '已建成本地仓库（历史从这份快照开始）'
    }
    Remove-Item $tmp -Recurse -Force -ErrorAction SilentlyContinue
    return $true
}

$used = $null
$script:StopReason = $null
foreach ($n in $chain) {
    if ($n -eq 'zip') {
        Say "整包兜底（反代 zip）"
        if (Invoke-ZipSync) { $used = 'zip'; break }
        continue
    }

    $t = Test-Channel $n
    if (-not $t.Ok) {
        Warn "$($t.Name) 不通：$($t.Err)"
        continue
    }
    Info "$($t.Name) 可用（$($t.Seconds)s，远端 $($t.Head)）"

    if ($isRepo) {
        if (Invoke-GitSync $t.Url) { $used = $t.Name; break }
        if ($script:StopReason) { break }
        Warn "$($t.Name) 拉取失败，换下一条"
    } else {
        if (Invoke-Clone $t.Url) { $used = $t.Name; break }
        Warn "$($t.Name) 克隆失败，换下一条"
    }
}

if (-not $used) {
    if ($script:StopReason) { Die $script:StopReason }
    $urls = (@('direct') + @($Proxies.Keys) | ForEach-Object { Get-ChannelUrl $_ }) -join "`n  "
    Die "所有通道都不通（直连、反代、zip 全失败）。
  确认这台机器能上外网，或者换个网络再试。手动排查：
  $urls"
}

# ---------- 结果 ----------
Set-Location $Path
$after = (& $GitBin rev-parse --short HEAD 2>$null)
$subj = (& $GitBin log -1 --pretty='%s' 2>$null)

Say "完成：$before → $after"
Info "通道：$used"
Info "版本：$subj"
if ($used -eq 'zip' -and $isRepo -and $after -eq $before) {
    Warn '这次是用整包 zip 更新的工作文件，git 记录还停在旧提交。'
    Warn "网络恢复后执行 scripts\sync-repo.cmd -Recover 把记录对齐到远端。"
}
if (-not $isRepo) {
    Info "之后在这个目录里执行 scripts\build-apk.cmd 就能出 APK"
}
exit 0
