#!/bin/bash
# 在 Mac 本机编译 iOS 原生包（不签名 ipa），等价于 .github/workflows/ios-native.yml
# 用法：bash scripts/build-ios-local.sh            # 产物在 build/
# 注意：Xcode 需要访问 ~/Library/Developer 与系统 SDK，若用沙箱 shell 执行会卡住，需在普通终端/提权下跑。
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
IOS="$ROOT/native-ios"
OUT="$ROOT/build"
mkdir -p "$OUT"

# 0) 取版本号：默认自动吃一个新号（25 → 25-1 → 25-2…，发布后才跳到 26）
#    只想用当前号重编（排查用）时加 --no-bump
BUMP=1
for a in "$@"; do [ "$a" = "--no-bump" ] && BUMP=0; done
if [ "$BUMP" = 1 ]; then
  NUM_OUT="$(bash "$ROOT/scripts/version.sh" next)"
  BUILD_NAME="${NUM_OUT% *}"; BUILD_NUM="${NUM_OUT##* }"
  echo "取号：build ${BUILD_NAME}（构建号 ${BUILD_NUM}）"
else
  BUILD_NAME="$(bash "$ROOT/scripts/version.sh" name)"
  BUILD_NUM="$(grep -m1 'CURRENT_PROJECT_VERSION' "$IOS/project.yml" | sed 's/.*"\(.*\)".*/\1/')"
  echo "不取号：沿用 build ${BUILD_NAME}（构建号 ${BUILD_NUM}）"
fi

# 1) xcodegen
XG="$(command -v xcodegen || true)"
if [ -z "$XG" ]; then
  for c in /opt/homebrew/bin/xcodegen /usr/local/bin/xcodegen "$HOME/.local/bin/xcodegen"; do
    [ -x "$c" ] && XG="$c" && break
  done
fi
if [ -z "$XG" ] && [ -x "/tmp/xg/xcodegen/bin/xcodegen" ]; then XG="/tmp/xg/xcodegen/bin/xcodegen"; fi
if [ -z "$XG" ]; then
  echo "没找到 xcodegen。装法二选一："
  echo "  brew install xcodegen"
  echo "  或下载 https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip 解压后用 bin/xcodegen"
  exit 1
fi
echo "xcodegen: $XG"

# 2) 生成工程
cd "$IOS"
"$XG" generate --spec project.yml

# 3) 编译归档（不签名）
VER=$(grep -m1 'MARKETING_VERSION' project.yml | sed 's/.*"\(.*\)".*/\1/')
BUILD=$(grep -m1 'CURRENT_PROJECT_VERSION' project.yml | sed 's/.*"\(.*\)".*/\1/')
# 文件名用显示名（25 / 25-1 / 25-2…），构建号仍是纯整数
BASE="ACC-$VER(build $BUILD_NAME)-ios"
echo "版本：${VER}（build $BUILD_NAME / ${BUILD}）→ $BASE"
rm -rf "$OUT/ACC.xcarchive" "$OUT/Payload"
xcodebuild -project ACCNative.xcodeproj \
  -scheme ACCNative -configuration Release \
  -sdk iphoneos -destination 'generic/platform=iOS' \
  -archivePath "$OUT/ACC.xcarchive" \
  -derivedDataPath "$OUT/dd" \
  CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
  archive | tail -3

# 4) 打包 ipa
APP=$(find "$OUT/ACC.xcarchive/Products/Applications" -maxdepth 1 -name '*.app' | head -1)
[ -n "$APP" ] || { echo "没找到 .app"; exit 1; }
# 3.5) 版本号对齐：包名 / 内部版本号 / 显示名三处统一成 25-2 这种形态
#      纯整数必须另存一份给更新比较用（更新判断只认递增的整数）
set_ver() {  # $1 = Info.plist
  /usr/libexec/PlistBuddy -c "Delete :ACCBuildNumber" "$1" >/dev/null 2>&1 || true
  /usr/libexec/PlistBuddy -c "Add :ACCBuildNumber string $BUILD" "$1" >/dev/null 2>&1 || true
  if ! /usr/libexec/PlistBuddy -c "Set :ACCBuildName $BUILD_NAME" "$1" >/dev/null 2>&1; then
    /usr/libexec/PlistBuddy -c "Add :ACCBuildName string $BUILD_NAME" "$1" >/dev/null 2>&1 || true
  fi
  /usr/libexec/PlistBuddy -c "Set :CFBundleVersion $BUILD_NAME" "$1" >/dev/null 2>&1 || true
}
set_ver "$APP/Info.plist"
for appex in "$APP"/PlugIns/*.appex; do
  [ -d "$appex" ] && set_ver "$appex/Info.plist"
done

PKG_VER=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$APP/Info.plist")
PKG_BUILD=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleVersion' "$APP/Info.plist")
echo "包内版本：$PKG_VER ($PKG_BUILD)"
[ "$PKG_VER" = "$VER" ] || { echo "包内版本和 project.yml 不一致，别发包"; exit 1; }

mkdir -p "$OUT/Payload" && cp -R "$APP" "$OUT/Payload/"
cd "$OUT" && zip -qry "$BASE-unsigned.ipa" Payload

# 5) 巨魔版：写 App Group 权限（TrollStore 安装时沿用该签名）
ENT="$IOS/ACC-TrollStore.entitlements"
LDID="$(bash "$ROOT/scripts/fetch-ldid.sh")"
PKG_APP="$OUT/Payload/$(basename "$APP")"
BIN="$PKG_APP/$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$APP/Info.plist")"
"$LDID" -S"$ENT" "$BIN"
# 扩展（分享扩展等）单独可执行文件也要带同一份权限，否则扩展拿不到 App Group
for appex in "$PKG_APP"/PlugIns/*.appex; do
  [ -d "$appex" ] || continue
  exe=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$appex/Info.plist" 2>/dev/null || true)
  [ -n "$exe" ] && "$LDID" -S"$ENT" "$appex/$exe"
done
cd "$OUT" && zip -qry "$BASE-trollstore.tipa" Payload
echo "  巨魔版 entitlements："
"$LDID" -e "$BIN" | sed 's/^/    /'
ls -lh "$OUT/$BASE-unsigned.ipa" "$OUT/$BASE-trollstore.tipa"
