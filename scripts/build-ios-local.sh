#!/bin/bash
# 本机（Mac）一键出未签名 ipa，不需要开发者证书、不需要云构建
#
#   bash scripts/build-ios-local.sh                 # 版本号读 native-ios/project.yml
#   bash scripts/build-ios-local.sh 3.2.0 320       # 指定版本与 build 号
#   bash scripts/build-ios-local.sh 3.2.0 320 "更新说明"   # 顺带写进 version.json
#
# 产物：out/ACC-<版本>-native-unsigned.ipa + .sha256；同时刷新 native-ios/version.json（App 内检查更新用）
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROJ="$ROOT/native-ios"
OUT="$ROOT/out"
BUILD="$PROJ/build"

VERSION="${1:-$(awk -F'"' '/MARKETING_VERSION/{print $2; exit}' "$PROJ/project.yml")}"
BUILDNO="${2:-$(awk -F'"' '/CURRENT_PROJECT_VERSION/{print $2; exit}' "$PROJ/project.yml")}"
NOTES="${3:-}"
IPA="$OUT/ACC-${VERSION}-native-unsigned.ipa"

# 1. 找 XcodeGen：优先 PATH，其次工程内 .tools，最后 /tmp/xgen
XG="$(command -v xcodegen || true)"
[ -z "$XG" ] && [ -x "$ROOT/.tools/xcodegen/bin/xcodegen" ] && XG="$ROOT/.tools/xcodegen/bin/xcodegen"
[ -z "$XG" ] && [ -x /tmp/xgen/xcodegen/bin/xcodegen ] && XG=/tmp/xgen/xcodegen/bin/xcodegen
if [ -z "$XG" ]; then
  echo "找不到 xcodegen。安装方式（任选其一）："
  echo "  brew install xcodegen"
  echo "  或下载 release 后解压到 $ROOT/.tools/xcodegen/bin/xcodegen"
  exit 1
fi
xattr -dr com.apple.quarantine "$(dirname "$(dirname "$XG")")" 2>/dev/null || true

echo "==> XcodeGen: $("$XG" --version 2>/dev/null || echo unknown)"
echo "==> 版本: $VERSION ($BUILDNO)"

cd "$PROJ"
/usr/bin/sed -i '' -E "s/^([[:space:]]*MARKETING_VERSION:).*/\1 \"$VERSION\"/" project.yml
/usr/bin/sed -i '' -E "s/^([[:space:]]*CURRENT_PROJECT_VERSION:).*/\1 \"$BUILDNO\"/" project.yml
grep -E "MARKETING_VERSION|CURRENT_PROJECT_VERSION" project.yml | sed "s/^/    /"

echo "==> 生成 Xcode 工程"
"$XG" generate --spec project.yml >/dev/null

echo "==> 编译归档（未签名）"
mkdir -p "$BUILD"
rm -rf "$BUILD/ACC.xcarchive" "$BUILD/DerivedData"
xcodebuild -project ACCNative.xcodeproj -scheme ACCNative \
  -configuration Release -sdk iphoneos -destination 'generic/platform=iOS' \
  -archivePath "$BUILD/ACC.xcarchive" -derivedDataPath "$BUILD/DerivedData" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  archive > "$BUILD/xcodebuild.log" 2>&1 || { tail -40 "$BUILD/xcodebuild.log"; exit 1; }

APP="$BUILD/ACC.xcarchive/Products/Applications/ACCNative.app"
[ -d "$APP" ] || { echo "归档里没有 .app：$APP"; exit 1; }
grep -q 'ARCHIVE SUCCEEDED' "$BUILD/xcodebuild.log" && echo "    ARCHIVE SUCCEEDED"

echo "==> 打包 ipa"
rm -rf "$BUILD/pkg" && mkdir -p "$BUILD/pkg/Payload" "$OUT"
cp -R "$APP" "$BUILD/pkg/Payload/"
( cd "$BUILD/pkg" && zip -qry "$IPA" Payload )

echo "==> 校验"
python3 "$ROOT/scripts/ipa-verify.py" "$IPA" "$PROJ/version.json" "$NOTES"

echo "==> 完成：$IPA"
