#!/bin/bash
# 爱查查 Mac 版一键构建：xcodegen 生成工程 → Release 编译 → ad-hoc 签名 → 打 dmg
# 用法：bash scripts/build-mac-local.sh [输出目录]
set -euo pipefail

REPO="$(cd "$(dirname "$0")/.." && pwd)"
MAC="$REPO/native-mac"
OUT="${1:-$REPO/out}"

# xcodegen：优先 PATH，其次 /tmp/xg，最后 brew 前缀
XG="$(command -v xcodegen || true)"
[ -z "$XG" ] && [ -x /tmp/xg/xcodegen/bin/xcodegen ] && XG=/tmp/xg/xcodegen/bin/xcodegen
[ -z "$XG" ] && [ -x /opt/homebrew/bin/xcodegen ] && XG=/opt/homebrew/bin/xcodegen
if [ -z "$XG" ]; then
  echo "缺少 xcodegen，请先安装：brew install xcodegen"
  exit 1
fi

VER="$(grep -m1 'MARKETING_VERSION:' "$MAC/project.yml" | sed 's/.*"\(.*\)".*/\1/')"
BUILD="$(grep -m1 'CURRENT_PROJECT_VERSION:' "$MAC/project.yml" | sed 's/.*: *\([0-9]*\).*/\1/')"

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
codesign --force --deep -s - "$APP"
codesign -v "$APP"

echo "== 4/4 打包 dmg"
mkdir -p "$OUT"
STAGE="$(mktemp -d)"
cp -R "$APP" "$STAGE/爱查查.app"
ln -s /Applications "$STAGE/Applications"
DMG="$OUT/ACC-Mac-${VER}-build${BUILD}.dmg"
hdiutil create -volname "爱查查" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"

echo "完成：${DMG}（$(du -h "${DMG}" | cut -f1)）"
