#!/bin/bash
# 爱查查 Mac 版一键构建：xcodegen 生成工程 → Release 编译 → ad-hoc 签名 → 打 dmg
#
# 版本号与 iOS 同号同规则（见 docs/ios-version-rule.md）：号由 scripts/version.sh 统一管理，
# 默认沿用当前号（一般先跑 iOS 出包取号，两端就用同一个构建号）；单独给 Mac 取新号加 --bump。
#
# 用法：bash scripts/build-mac-local.sh [--bump] [输出目录]
# 产物：out/ACC-<版本>-build<显示名>-mac.dmg（例：ACC-1.0.0-build28-3-mac.dmg）
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
MAC="$REPO/native-mac"
OUT="$REPO/out"

# xcodegen：优先 PATH，其次 /tmp/xg，最后 brew 前缀
XG="$(command -v xcodegen || true)"
[ -z "$XG" ] && [ -x /tmp/xg/xcodegen/bin/xcodegen ] && XG=/tmp/xg/xcodegen/bin/xcodegen
[ -z "$XG" ] && [ -x /opt/homebrew/bin/xcodegen ] && XG=/opt/homebrew/bin/xcodegen
if [ -z "$XG" ]; then
  echo "缺少 xcodegen，请先安装：brew install xcodegen"
  exit 1
fi

ARGS=()
for a in "$@"; do
  case "$a" in
    --bump) ARGS+=("--bump") ;;
    *) OUT_ARG="$a" ;;
  esac
done
[ -n "${OUT_ARG:-}" ] && OUT="$OUT_ARG"

# --bump：吃掉一个新号（同时写回 iOS 与 Mac 的 project.yml，保证两端同号）
if [ "${ARGS[0]:-}" = "--bump" ]; then
  echo "== 0/4 取号（version.sh next）"
  bash "$REPO/scripts/version.sh" next
fi

VER="$(grep -m1 'MARKETING_VERSION:' "$MAC/project.yml" | sed 's/.*"\(.*\)".*/\1/')"
BUILD="$(grep -m1 'CURRENT_PROJECT_VERSION:' "$MAC/project.yml" | sed 's/.*: *\([0-9]*\).*/\1/')"
NAME="$(grep -m1 'ACCBUILD_NAME:' "$MAC/project.yml" | sed 's/.*"\(.*\)".*/\1/')"
[ -n "$NAME" ] || NAME="$BUILD"
echo "版本：${VER}（显示名 ${NAME}，构建号 ${BUILD}）"

echo "== 1/4 生成工程（xcodegen）"
cd "$MAC"
"$XG" generate

echo "== 2/4 编译 Release（v${VER}）"
xcodebuild -project ACCMac.xcodeproj -scheme ACCMac -configuration Release \
  -derivedDataPath build CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO build \
  | tail -3

APP="$MAC/build/Build/Products/Release/ACCMac.app"
[ -d "$APP" ] || { echo "编译产物缺失"; exit 1; }

echo "== 3/4 ad-hoc 签名"
xattr -cr "$APP" 2>/dev/null || true
codesign --force --deep -s - "$APP"
codesign -v "$APP"

echo "== 4/4 打包 dmg"
mkdir -p "$OUT"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/爱查查.app"
ln -s /Applications "$STAGE/Applications"
dot_clean "$STAGE" 2>/dev/null || true
DMG="$OUT/ACC-${VER}-build${NAME}-mac.dmg"
hdiutil create -volname "爱查查" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

echo "完成：${DMG}（$(du -h "${DMG}" | cut -f1)）"
