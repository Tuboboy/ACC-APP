#!/bin/bash
# 一键出 iPhone 安装包（.ipa）
#
#   bash scripts/build-ipa.sh                       # 不签名，产出 build/ACC核查-unsigned.ipa（AltStore / 爱思 / Sideloadly 侧载）
#   TEAM_ID=ABCDE12345 bash scripts/build-ipa.sh    # 用开发者团队签名，产出 build/ACC核查.ipa
#
# 前置：Mac 上装了 Xcode（App Store 搜 Xcode，装完打开一次让它装附加组件）。
# Node 由脚本自己解决：本机没有 Node 24 时自动下载一份到 .tools/（不污染系统）。
set -euo pipefail

cd "$(dirname "$0")/.."
ROOT="$(pwd)"
APP_NAME="ACC核查"
SCHEME="App"
PROJ="ios/App/App.xcodeproj"
OUT="$ROOT/build"
NODE_VER="24.11.1"

say() { printf '\033[1;34m▸\033[0m %s\n' "$*"; }
die() { printf '\033[1;31m✗\033[0m %s\n' "$*" >&2; exit 1; }

# ---------- 0. Xcode 检查 ----------
DEVDIR="$(xcode-select -p 2>/dev/null || true)"
case "$DEVDIR" in
  *Xcode.app/Contents/Developer) ;;
  *) die "没有可用的 Xcode（当前 xcode-select 指向 ${DEVDIR:-空}）。
   1) 打开 App Store，搜 Xcode，安装（约 12 GB，需登录 Apple ID）
   2) 装完打开一次，同意协议、等它装完附加组件
   3) sudo xcode-select -s /Applications/Xcode.app/Contents/Developer
   然后重新执行本脚本。" ;;
esac

# ---------- 1. Node ≥ 24（Capacitor 9 要求） ----------
node_ok() { command -v node >/dev/null 2>&1 && [ "$(node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0)" -ge 24 ]; }
if ! node_ok; then
  ARCH="$(uname -m)"; case "$ARCH" in arm64) NARCH="darwin-arm64" ;; x86_64) NARCH="darwin-x64" ;; *) die "不支持的架构：$ARCH" ;; esac
  TB="$ROOT/.tools/node-v$NODE_VER-$NARCH"
  if [ ! -x "$TB/bin/node" ]; then
    say "本机 Node 版本不足，下载 Node $NODE_VER（约 50 MB）"
    mkdir -p "$ROOT/.tools"
    curl -fSL --progress-bar -o "$ROOT/.tools/node.tgz" \
      "https://registry.npmmirror.com/-/binary/node/v$NODE_VER/node-v$NODE_VER-$NARCH.tar.gz"
    tar xzf "$ROOT/.tools/node.tgz" -C "$ROOT/.tools" && rm -f "$ROOT/.tools/node.tgz"
  fi
  export PATH="$TB/bin:$PATH"
fi
say "Node $(node -v)"

# ---------- 2. 依赖 + 同步 ----------
[ -d node_modules ] || { say "安装前端依赖"; npm install --no-audit --no-fund; }
say "同步 Capacitor 工程"
npx cap sync ios

# ---------- 3. 编译 ----------
rm -rf "$OUT"; mkdir -p "$OUT"
ARCHIVE="$OUT/$APP_NAME.xcarchive"

if [ -n "${TEAM_ID:-}" ]; then
  say "编译并签名（Team: $TEAM_ID）"
  xcodebuild -project "$PROJ" -scheme "$SCHEME" -configuration Release \
    -sdk iphoneos -destination 'generic/platform=iOS' \
    -archivePath "$ARCHIVE" -allowProvisioningUpdates \
    DEVELOPMENT_TEAM="$TEAM_ID" CODE_SIGN_STYLE=Automatic \
    archive
  say "导出 ipa"
  xcodebuild -exportArchive -archivePath "$ARCHIVE" \
    -exportPath "$OUT/export" -exportOptionsPlist scripts/ExportOptions.plist \
    -allowProvisioningUpdates
  cp "$(ls "$OUT/export"/*.ipa | head -1)" "$OUT/$APP_NAME.ipa"
  say "完成：$OUT/$APP_NAME.ipa"
else
  say "编译（不签名）"
  xcodebuild -project "$PROJ" -scheme "$SCHEME" -configuration Release \
    -sdk iphoneos -destination 'generic/platform=iOS' \
    -archivePath "$ARCHIVE" \
    CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="" \
    archive

  say "打包 ipa"
  APP="$(find "$ARCHIVE/Products/Applications" -maxdepth 1 -name '*.app' | head -1)"
  [ -n "$APP" ] || die "没找到 .app，编译可能失败了"
  rm -rf "$OUT/Payload"; mkdir -p "$OUT/Payload"
  cp -R "$APP" "$OUT/Payload/"
  ( cd "$OUT" && zip -qry "$APP_NAME-unsigned.ipa" Payload )
  rm -rf "$OUT/Payload"
  say "完成：$OUT/$APP_NAME-unsigned.ipa"
  echo "  这个包没有签名，用 AltStore / 爱思助手 / Sideloadly 装到 iPhone 即可（AltStore 会用你的 Apple ID 重签）。"
fi
