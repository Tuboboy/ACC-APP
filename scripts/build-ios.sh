#!/bin/bash
# 出 iOS 原生包的统一入口：Mac 在线就在本机编，Mac 不在线就走 GitHub Actions 云编译。
#
# 用法：
#   bash scripts/build-ios.sh              # 自动判断
#   bash scripts/build-ios.sh --local      # 强制本机编（要求 macOS + Xcode）
#   bash scripts/build-ios.sh --cloud      # 强制云编译
#
# 判定规则（也是默认约定）：
#   1. 当前机器是 macOS 且装了 Xcode → 本地编译（快，几十秒）
#   2. 否则 → 触发 .github/workflows/ios-native.yml 云编译，等完成后下载产物
#
# 产物统一落在 build/：ACC-<版本>-unsigned.ipa 与 ACC-<版本>-trollstore.tipa
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
REPO="Tuboboy/ACC-APP"
WORKFLOW="ios-native.yml"
BRANCH="main"
OUT="$ROOT/build"
# 云编译需要 GitHub token：只从环境变量读，仓库里不放任何凭据
TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
MODE="${1:-auto}"
NO_BUMP=0
case " $* " in *" --no-bump "*) NO_BUMP=1;; esac

mkdir -p "$OUT"

is_mac() { [ "$(uname -s)" = "Darwin" ] && xcodebuild -version >/dev/null 2>&1; }

if [ "$MODE" = "--cloud" ]; then
  WANT=cloud
elif [ "$MODE" = "--local" ]; then
  WANT=local
elif is_mac; then
  WANT=local
else
  WANT=cloud
fi

if [ "$WANT" = "local" ] && ! is_mac; then
  echo "✗ 指定了本地编译，但当前机器不是 macOS 或没装 Xcode。"
  exit 1
fi

# ---------------- 本地编译 ----------------
if [ "$WANT" = "local" ]; then
  echo "▶ Mac 本机在线，走本地编译"
  if [ "$NO_BUMP" = "1" ]; then exec bash "$ROOT/scripts/build-ios-local.sh" --no-bump
  else exec bash "$ROOT/scripts/build-ios-local.sh"; fi
fi

# ---------------- 云编译 ----------------
echo "▶ 不在 Mac 上（或 Mac 离线），走 GitHub Actions 云编译"
if [ -z "$TOKEN" ]; then
  echo "✗ 云编译需要环境变量 GITHUB_TOKEN（或 GH_TOKEN）"; exit 1
fi

# 前置检查：业务源码按闭源策略没有入库（.gitignore 排除），runner checkout 只有壳文件，
# 编译必定失败（cannot find 'ImportCenter' / 'FileStore' 一大片）。这里提前拦下来，别白跑 20 分钟。
if ! git -C "$ROOT" ls-files --error-unmatch native-ios/Sources/ChkView.swift >/dev/null 2>&1; then
  echo "✗ 云编译当前不可用：native-ios/Sources 下的业务源码没进仓库（.gitignore 按闭源策略排除）。"
  echo "  GitHub runner 只能拿到 28 个壳文件，编译会报 cannot find 'ImportCenter' 一类错误。"
  echo "  可选做法："
  echo "    1) 在 Mac 本机编译：bash scripts/build-ios.sh --local（推荐，几十秒）"
  echo "    2) 把业务源码推到私有仓，再让 workflow 从私有仓 checkout"
  exit 1
fi

# 取号：云编译读的是仓库里的 project.yml，号必须先提交上去
if [ "$NO_BUMP" = "1" ]; then
  BUILD_NAME="$(bash "$ROOT/scripts/version.sh" name)"
else
  NUM_OUT="$(bash "$ROOT/scripts/version.sh" next)"
  BUILD_NAME="${NUM_OUT% *}"
fi
echo "  版本号：build $BUILD_NAME"
if ! git -C "$ROOT" diff --quiet -- native-ios/project.yml native-ios/version-state.json; then
  git -C "$ROOT" add native-ios/project.yml native-ios/version-state.json
  git -C "$ROOT" -c user.name="TB" -c user.email="tb@acc.local" \
    commit -q -m "chore(ios): 取号 build $BUILD_NAME"
  git -C "$ROOT" push -q origin "$BRANCH"
  echo "  已提交并推送版本号"
fi

START=$(date -u +%Y-%m-%dT%H:%M:%SZ)

curl -sS -X POST \
  -H "Authorization: token $TOKEN" \
  -H "Accept: application/vnd.github+json" \
  "https://api.github.com/repos/$REPO/actions/workflows/$WORKFLOW/dispatches" \
  -d "{\"ref\":\"$BRANCH\"}" -o /dev/null -w "  触发 HTTP %{http_code}\n"

RUN_ID=""
for i in $(seq 1 60); do
  sleep 15
  RUN_ID=$(curl -sS -H "Authorization: token $TOKEN" \
    "https://api.github.com/repos/$REPO/actions/workflows/$WORKFLOW/runs?branch=$BRANCH&event=workflow_dispatch&per_page=5" \
    | python3 -c "
import sys,json,datetime
d=json.load(sys.stdin)
start=datetime.datetime.strptime('$START','%Y-%m-%dT%H:%M:%SZ')
for r in d.get('workflow_runs',[]):
    t=datetime.datetime.strptime(r['created_at'],'%Y-%m-%dT%H:%M:%SZ')
    if t >= start - datetime.timedelta(minutes=2):
        print(r['id']); break
")
  [ -n "$RUN_ID" ] && break
done
[ -n "$RUN_ID" ] || { echo "✗ 没等到云编译任务启动"; exit 1; }
echo "  任务 #$RUN_ID"

STATUS=""
for i in $(seq 1 80); do
  read -r STATUS CONCLUSION <<<"$(curl -sS -H "Authorization: token $TOKEN" \
    "https://api.github.com/repos/$REPO/actions/runs/$RUN_ID" \
    | python3 -c "import sys,json;d=json.load(sys.stdin);print(d['status'],d.get('conclusion') or '-')")"
  echo "  $STATUS $CONCLUSION"
  [ "$STATUS" = "completed" ] && break
  sleep 20
done
[ "$STATUS" = "completed" ] || { echo "✗ 云编译超时"; exit 1; }
[ "$CONCLUSION" = "success" ] || { echo "✗ 云编译失败，去 Actions 看日志"; exit 1; }

ART=$(curl -sS -H "Authorization: token $TOKEN" \
  "https://api.github.com/repos/$REPO/actions/runs/$RUN_ID/artifacts" \
  | python3 -c "
import sys,json
d=json.load(sys.stdin)
for a in d.get('artifacts',[]):
    if a['name']=='ACC-ios-ipa': print(a['archive_download_url']); break
")
[ -n "$ART" ] || { echo "✗ 没找到产物"; exit 1; }

TMP="$OUT/.cloud"; rm -rf "$TMP"; mkdir -p "$TMP"
curl -sSL -H "Authorization: token $TOKEN" "$ART" -o "$TMP/a.zip"
unzip -oq "$TMP/a.zip" -d "$TMP"

VER=$(grep -m1 'MARKETING_VERSION' "$ROOT/native-ios/project.yml" | sed 's/.*"\(.*\)".*/\1/')
BUILD=$(grep -m1 'CURRENT_PROJECT_VERSION' "$ROOT/native-ios/project.yml" | sed 's/.*"\(.*\)".*/\1/')
[ -n "${BUILD_NAME:-}" ] || BUILD_NAME="$BUILD"
NAME="ACC-$VER(build $BUILD_NAME)-ios"
cp "$TMP/$NAME-unsigned.ipa" "$OUT/$NAME-unsigned.ipa"
[ -f "$TMP/$NAME-trollstore.tipa" ] && cp "$TMP/$NAME-trollstore.tipa" "$OUT/$NAME-trollstore.tipa"
rm -rf "$TMP"

# 核一下包内版本，别把旧包当新包发
if command -v python3 >/dev/null; then
  PKG=$(python3 - "$OUT/ACC-$VER-unsigned.ipa" <<'PY'
import sys,zipfile,plistlib
z=zipfile.ZipFile(sys.argv[1])
n=[x for x in z.namelist() if x.count('/')==2 and x.endswith('.app/Info.plist')][0]
d=plistlib.loads(z.read(n))
print(d['CFBundleShortVersionString'])
PY
)
  echo "  包内版本：$PKG（project.yml：${VER}）"
  [ "$PKG" = "$VER" ] || { echo "✗ 版本不一致，先改 native-ios/project.yml 再发"; exit 1; }
fi

ls -lh "$OUT/$NAME-unsigned.ipa" "$OUT/$NAME-trollstore.tipa"
