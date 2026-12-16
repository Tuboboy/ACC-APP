#!/usr/bin/env bash
# 编译 Android APK（debug 版自带调试签名，可直接安装；不需要证书）
#   用法：bash scripts/build-apk.sh
set -u
cd "$(dirname "$0")/.." || exit 1
APP_NAME="ACC核查"

say() { printf '\n\033[1;36m== %s\033[0m\n' "$1"; }
die() { printf '\n\033[1;31m%s\033[0m\n' "$1"; exit 1; }

# ---- 1. Node（Capacitor CLI 9 要求 >= 24）----
node_major() { command -v node >/dev/null 2>&1 && node -p 'process.versions.node.split(".")[0]' 2>/dev/null || echo 0; }
# 本机 node 版本不够时，优先用工程自带/已下载的 v24
if [ "$(node_major)" -lt 24 ]; then
  NODE_DIR="$PWD/.tools/node-v24.11.1-darwin-arm64/bin"
  [ -x "$NODE_DIR/node" ] && export PATH="$NODE_DIR:$PATH"
fi
[ "$(node_major)" -ge 24 ] || die "没找到 Node 24+（当前：$(node -v 2>/dev/null || echo 无)）。把 Node 24 放到 .tools/node-v24.11.1-darwin-arm64/ 下，或先跑一次 scripts/build-ipa.sh 让它自动下载。"

# ---- 2. JDK 21 ----
if [ -z "${JAVA_HOME:-}" ] || ! command -v java >/dev/null 2>&1; then
  for c in "$HOME/.jdks/temurin-21" /opt/homebrew/opt/openjdk@21 /usr/local/opt/openjdk@21 "/Applications/Android Studio.app/Contents/jbr/Contents/Home"; do
    [ -x "$c/bin/java" ] && export JAVA_HOME="$c" && export PATH="$c/bin:$PATH" && break
  done
fi
if ! command -v java >/dev/null 2>&1; then
  die "没找到 Java 21。三条路任选：
  1) 装 Android Studio（自带 JDK + SDK，最省事）：https://developer.android.com/studio
  2) brew install --cask temurin@21 && brew install --cask android-commandlinetools
  3) 直接用 GitHub Actions 云构建（本工程 .github/workflows/android-apk.yml 已配好），本机什么都不用装"
fi

# ---- 3. Android SDK ----
SDK="${ANDROID_HOME:-${ANDROID_SDK_ROOT:-$HOME/Library/Android/sdk}}"
[ -d "$SDK" ] || die "没找到 Android SDK（默认路径 ~/Library/Android/sdk）。
装 Android Studio 后打开一次，或在 SDK Manager 里勾选 Android SDK Platform 36 + Build-Tools 即可。
本机不想装的话，直接推 GitHub 跑 android-apk.yml。"

export ANDROID_HOME="$SDK" ANDROID_SDK_ROOT="$SDK"
printf 'sdk.dir=%s\n' "$SDK" > android/local.properties

# ---- 4. 同步 + 编译 ----
say "同步 Web 资源（npm install + cap sync android）"
npm install --no-audit --no-fund || die "npm install 失败"
npx cap sync android || die "cap sync android 失败"

say "编译 debug APK"
( cd android && chmod +x gradlew && ./gradlew assembleDebug --no-daemon ) || die "gradle 编译失败，看上面的报错"

APK=$(find android/app/build/outputs/apk/debug -name '*.apk' | head -1)
[ -n "$APK" ] || die "没找到产物 apk"
mkdir -p build
cp "$APK" "build/${APP_NAME}-debug.apk"

say "完成：$(pwd)/build/${APP_NAME}-debug.apk"
echo "装到手机：adb install -r build/${APP_NAME}-debug.apk（或把 apk 发到手机点安装，需允许「安装未知来源应用」）"
