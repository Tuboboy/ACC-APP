#!/bin/bash
# 爱查查 Android 出包
# 用法：
#   bash scripts/build-apk.sh            # debug（可直接 sideload），沿用 iOS 当前构建号
#   bash scripts/build-apk.sh release    # release（未签名，内测分发前自行签名）
#   bash scripts/build-apk.sh --bump     # 先向 iOS 的 version.sh 取一个新号，再编（两端同号）
# 版本规则：安卓不自行编号，构建号/显示名一律沿用 iOS 的号（同一条版本线）
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
export JAVA_HOME="${JAVA_HOME:-$HOME/jdk/jdk-17.0.21.1+2/Contents/Home}"
export PATH="$JAVA_HOME/bin:$PATH"
GRADLE="$(find "$HOME/.gradle/wrapper/dists" -maxdepth 6 -type f -path "*/gradle-*/bin/gradle" 2>/dev/null | tail -1)"
[ -n "$GRADLE" ] || { echo "✗ 没找到 gradle（~/.gradle/wrapper/dists）"; exit 1; }

MODE="debug"; BUMP=0
for a in "$@"; do
  case "$a" in
    release) MODE="release" ;;
    --bump) BUMP=1 ;;
  esac
done
cd "$ROOT"

# —— 0/2 版本号同源：从 iOS 仓（native-mac/project.yml，由 version.sh 统一写）同步到 version.json ——
# 默认：本工程放在 acc-repo/native-android 里时，上一级就是 iOS/Mac 仓；独立目录时退回老路径
if [ -f "$ROOT/../native-mac/project.yml" ]; then
  IOS_REPO="${ACC_IOS_REPO:-$ROOT/..}"
else
  IOS_REPO="${ACC_IOS_REPO:-$ROOT/../../new-chat-3/acc-repo}"
fi
if [ "$BUMP" = 1 ] && [ -f "$IOS_REPO/scripts/version.sh" ]; then
  echo "== 取新号（iOS version.sh next）"
  bash "$IOS_REPO/scripts/version.sh" next >/dev/null
fi
if [ -f "$IOS_REPO/native-mac/project.yml" ]; then
  python3 "$ROOT/scripts/sync-version.py" "$IOS_REPO" "$ROOT/version.json"
else
  echo "   ⚠ 没找到 iOS 仓（$IOS_REPO），沿用 version.json 现有号；可用 ACC_IOS_REPO= 指定"
fi

# —— 1/2 编译 ——
if [ "$MODE" = "release" ]; then
  "$GRADLE" -p . assembleRelease --no-daemon
  APK="$ROOT/app/build/outputs/apk/release/app-release-unsigned.apk"
else
  "$GRADLE" -p . assembleDebug --no-daemon
  APK="$ROOT/app/build/outputs/apk/debug/app-debug.apk"
fi
[ -f "$APK" ] || { echo "✗ 产物缺失：$APK"; exit 1; }

# —— 2/2 按 version.json 命名产物 ——
read -r VER CODE NAME <<<"$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf-8"));print(d["version"],d["build"],d["name"])' "$ROOT/version.json")"

mkdir -p "$ROOT/out"
OUT="$ROOT/out/ACC-${VER}-build${NAME}-android.apk"
cp "$APK" "$OUT"
echo "完成：${OUT}（$(du -h "$OUT" | cut -f1)，versionCode ${CODE}，显示名 ${NAME}）"
