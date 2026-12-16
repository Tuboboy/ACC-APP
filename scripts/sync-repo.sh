#!/usr/bin/env bash
# ACC核查 代码同步（macOS / Linux 版）
#
# 与 Windows 的 scripts/sync-repo.ps1 行为一致：直连不通自动降级反代，反代不通再用整包 zip 兜底。
# 每次先测通再决定走哪条，不会改死 origin，网络恢复后自动回到直连。
#
# 用法：
#   bash scripts/sync-repo.sh                    # 同步当前工程
#   bash scripts/sync-repo.sh --check            # 只探测各通道通不通
#   bash scripts/sync-repo.sh --channel gh-proxy # 强制通道：direct / gh-proxy / ghproxy-net / zip
#   bash scripts/sync-repo.sh --path ~/ACC-iOS   # 指定目录；没有仓库就先克隆
#   bash scripts/sync-repo.sh --recover          # zip 兜底后，网络恢复时把 git 记录对齐远端
set -uo pipefail

REPO_SLUG="Tuboboy/ACC-APP"
DIRECT_URL="https://github.com/${REPO_SLUG}.git"
PROXY_NAMES=("gh-proxy" "ghproxy-net")
PROXY_URLS=(
  "https://gh-proxy.com/https://github.com/${REPO_SLUG}.git"
  "https://ghproxy.net/https://github.com/${REPO_SLUG}.git"
)
BRANCH="${BRANCH:-main}"
ZIP_URLS=(
  "https://gh-proxy.com/https://github.com/${REPO_SLUG}/archive/refs/heads/${BRANCH}.zip"
  "https://ghproxy.net/https://github.com/${REPO_SLUG}/archive/refs/heads/${BRANCH}.zip"
)

# 网络卡死时不要干等：低于 1KB/s 持续 30 秒就断
export GIT_TERMINAL_PROMPT=0
export GIT_HTTP_LOW_SPEED_LIMIT=1000
export GIT_HTTP_LOW_SPEED_TIME=30

TARGET=""
CHANNEL="auto"
CHECK=0
RECOVER=0
while [ $# -gt 0 ]; do
  case "$1" in
    --check)   CHECK=1; shift ;;
    --recover) RECOVER=1; shift ;;
    --channel) CHANNEL="${2:-}"; shift 2 ;;
    --path)    TARGET="${2:-}"; shift 2 ;;
    -h|--help) sed -n '2,12p' "$0"; exit 0 ;;
    *) echo "未知参数：$1"; exit 2 ;;
  esac
done

say()  { printf '\n== %s\n' "$*"; }
info() { printf '   %s\n' "$*"; }
warn() { printf '   \033[33m%s\033[0m\n' "$*"; }
die()  { printf '\n\033[31m%s\033[0m\n' "$*"; exit 1; }

[ -n "$TARGET" ] || TARGET="$(cd "$(dirname "$0")/.." && pwd)"
IS_REPO=0
[ -d "$TARGET/.git" ] && IS_REPO=1

channel_url() {
  if [ "$1" = "direct" ]; then echo "$DIRECT_URL"; return; fi
  local i=0
  for n in "${PROXY_NAMES[@]}"; do
    [ "$n" = "$1" ] && { echo "${PROXY_URLS[$i]}"; return; }
    i=$((i + 1))
  done
  echo ""
}

# 探测一条通道：ls-remote 只握手不传数据，几秒内就能判定
test_channel() {
  local name="$1" url start end head err
  url="$(channel_url "$name")"
  start=$(date +%s%N)
  out="$(git ls-remote --heads "$url" "$BRANCH" 2>&1)"
  rc=$?
  end=$(date +%s%N)
  secs=$(awk -v s="$start" -v e="$end" 'BEGIN{printf "%.1f",(e-s)/1000000000}')
  head="-"
  if [ $rc -eq 0 ]; then
    head="$(printf '%s' "$out" | awk '{print substr($1,1,7); exit}')"
    TEST_OK=1
  else
    TEST_OK=0
    err="$(printf '%s' "$out" | grep -m1 . | tr -s ' ')"
  fi
  TEST_SECS="$secs"; TEST_HEAD="$head"; TEST_ERR="${err:-}"
}

if ! command -v git >/dev/null 2>&1; then die "没找到 git"; fi

if [ "$CHANNEL" = "auto" ]; then
  CHAIN=("direct" "${PROXY_NAMES[@]}" "zip")
else
  CHAIN=("$CHANNEL")
fi

if [ "$CHECK" = "1" ]; then
  say "通道探测（${REPO_SLUG}，分支 ${BRANCH}）"
  for n in direct "${PROXY_NAMES[@]}"; do
    test_channel "$n"
    if [ "$TEST_OK" = "1" ]; then
      printf '   %-12s 可用  %5ss  远端 %s\n' "$n" "$TEST_SECS" "$TEST_HEAD"
    else
      printf '   %-12s 不通  %5ss  %s\n' "$n" "$TEST_SECS" "$TEST_ERR"
    fi
  done
  for u in "${ZIP_URLS[@]}"; do printf '   %-12s 兜底        %s\n' zip "$u"; done
  say "只探测，未改动任何东西"
  exit 0
fi

if [ "$RECOVER" = "1" ]; then
  [ "$IS_REPO" = "1" ] || die "$TARGET 不是 git 仓库，没有可对齐的记录"
  warn "会把 $TARGET 的 HEAD 强制对齐到远端，未提交的本地改动会丢"
  for n in direct "${PROXY_NAMES[@]}"; do
    test_channel "$n"
    [ "$TEST_OK" = "1" ] || { info "$n 不通，试下一条"; continue; }
    if git -C "$TARGET" fetch --no-tags "$(channel_url "$n")" "${BRANCH}:refs/remotes/origin/${BRANCH}" >/dev/null 2>&1; then
      if git -C "$TARGET" reset --hard "origin/${BRANCH}" >/dev/null 2>&1; then
        say "已通过 $n 对齐到 origin/${BRANCH}（$(git -C "$TARGET" rev-parse --short HEAD)）"
        exit 0
      fi
    fi
    info "$n fetch 失败，试下一条"
  done
  die "所有通道都拿不到远端提交，暂时没法对齐"
fi

say "仓库：$TARGET"
if [ "$IS_REPO" = "1" ]; then
  BEFORE="$(git -C "$TARGET" rev-parse --short HEAD 2>/dev/null)"
  info "当前版本：$BEFORE"
else
  BEFORE="（无仓库）"
  info "目录里还没有仓库，将克隆一份"
fi

STOP_REASON=""
zip_sync() {
  local tmp zip src u ok=0
  tmp="$(mktemp -d)"
  zip="$tmp/src.zip"
  for u in "${ZIP_URLS[@]}"; do
    info "下载 $u"
    if curl -L --fail --max-time 300 --silent -o "$zip" "$u" && [ "$(wc -c <"$zip")" -gt 100000 ]; then ok=1; break; fi
  done
  [ "$ok" = "1" ] || { warn 'zip 也没下下来'; rm -rf "$tmp"; return 1; }
  mkdir -p "$tmp/x"
  unzip -q "$zip" -d "$tmp/x" || { warn '解压失败'; rm -rf "$tmp"; return 1; }
  src="$(find "$tmp/x" -maxdepth 1 -mindepth 1 -type d | head -1)"
  [ -n "$src" ] || { warn '解压后没找到工程目录'; rm -rf "$tmp"; return 1; }
  mkdir -p "$TARGET"
  local had_git=0
  [ -d "$TARGET/.git" ] && had_git=1
  (cd "$src" && tar cf - .) | (cd "$TARGET" && tar xf -)

  # zip 里是 LF，绕过了 .gitattributes；让 git 按属性重写一遍工作区（.cmd/.ps1 要 CRLF）
  if [ "$had_git" = "0" ]; then
    git -C "$TARGET" init -q >/dev/null 2>&1
    git -C "$TARGET" remote add origin "$DIRECT_URL" >/dev/null 2>&1
  fi
  git -C "$TARGET" add -A >/dev/null 2>&1
  git -C "$TARGET" checkout-index -a -f >/dev/null 2>&1
  if [ "$had_git" = "1" ]; then
    git -C "$TARGET" reset -q >/dev/null 2>&1
  else
    git -C "$TARGET" -c user.name=ACC-local -c user.email=acc@local commit -q -m "从 GitHub 快照导入" >/dev/null 2>&1
    info '已建成本地仓库（历史从这份快照开始）'
  fi
  rm -rf "$tmp"
  return 0
}

USED=""
for n in "${CHAIN[@]}"; do
  if [ "$n" = "zip" ]; then
    say "整包兜底（反代 zip）"
    zip_sync && { USED="zip"; break; }
    continue
  fi

  test_channel "$n"
  if [ "$TEST_OK" != "1" ]; then warn "$n 不通：$TEST_ERR"; continue; fi
  info "$n 可用（${TEST_SECS}s，远端 ${TEST_HEAD}）"

  if [ "$IS_REPO" = "1" ]; then
    if git -C "$TARGET" fetch --no-tags "$(channel_url "$n")" "${BRANCH}:refs/remotes/origin/${BRANCH}" >/dev/null 2>&1; then
      if git -C "$TARGET" merge --ff-only "origin/${BRANCH}" >/dev/null 2>&1; then USED="$n"; break; fi
      STOP_REASON="本地有未推送的提交或与远端分叉，没有自动合并。先自己处理：
  git -C \"$TARGET\" log --oneline origin/$BRANCH..HEAD"
      break
    fi
    warn "$n 拉取失败，换下一条"
  else
    if git clone --branch "$BRANCH" --single-branch "$(channel_url "$n")" "$TARGET" >/dev/null 2>&1; then
      git -C "$TARGET" remote set-url origin "$DIRECT_URL" >/dev/null 2>&1
      USED="$n"; break
    fi
    warn "$n 克隆失败，换下一条"
  fi
done

if [ -z "$USED" ]; then
  [ -n "$STOP_REASON" ] && die "$STOP_REASON"
  die "所有通道都不通（直连、反代、zip 全失败）。确认这台机器能上外网，或换个网络再试。"
fi

cd "$TARGET" || exit 1
AFTER="$(git rev-parse --short HEAD 2>/dev/null)"
SUBJ="$(git log -1 --pretty='%s' 2>/dev/null)"
say "完成：$BEFORE → $AFTER"
info "通道：$USED"
info "版本：$SUBJ"
if [ "$USED" = "zip" ] && [ "$IS_REPO" = "1" ] && [ "$AFTER" = "$BEFORE" ]; then
  warn '这次是用整包 zip 更新的工作文件，git 记录还停在旧提交。'
  warn '网络恢复后执行 bash scripts/sync-repo.sh --recover 把记录对齐到远端。'
fi
exit 0
