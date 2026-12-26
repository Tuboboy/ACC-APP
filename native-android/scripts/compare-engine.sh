#!/usr/bin/env bash
# 引擎对拍：同一份附表分别跑 iOS（Swift）与 Android（Kotlin）的 ChkEngine，逐字节比较结果。
#
# 用法：
#   bash scripts/compare-engine.sh <附表1.xlsx> [附表2.xlsx ...]
#   bash scripts/compare-engine.sh --all          # 跑默认的 5 份回归样本
#
# 依赖：本机 swiftc（CommandLineTools 自带）、本工程的 JDK 17 与 gradle。
set -uo pipefail

REPO=${REPO:-/Users/no9527/Doubao/chats/2026-12-18/new-chat-3/acc-repo}
ANDROID_DIR=$(cd "$(dirname "$0")/.." && pwd)
JDK=${JDK:-$HOME/jdk/jdk-17.0.21.1+2/Contents/Home}
GRADLE=${GRADLE:-$(find "$HOME/.gradle/wrapper/dists" -maxdepth 6 -path "*/gradle-*/bin/gradle" | head -1)}
SWIFT_CLI=${SWIFT_CLI:-/tmp/chkcli}

DEFAULT_SAMPLES=(
  "/Users/no9527/Downloads/3、报告附表.xlsx"
  "/Users/no9527/Downloads/3、报告附表 1.xlsx"
  "/Users/no9527/Downloads/样本一/报告附表.xlsx"
  "/Users/no9527/Downloads/样本二/报告附表.xlsx"
  "/Users/no9527/Downloads/副本报告附表.xlsx"
)

if [ "$#" -eq 0 ]; then
  echo "用法：bash scripts/compare-engine.sh <附表.xlsx> [...]  或  --all"
  exit 2
fi

if [ "$1" = "--all" ]; then
  set -- "${DEFAULT_SAMPLES[@]}"
fi

echo "== 编译 Swift 侧 CLI =="
swiftc -O \
  "$REPO/native-ios/Sources/XMLTree.swift" \
  "$REPO"/native-ios/Sources/ChkEngine/ChkChecks.swift \
  "$REPO"/native-ios/Sources/ChkEngine/ChkChecks2.swift \
  "$REPO"/native-ios/Sources/ChkEngine/ChkEngine.swift \
  "$REPO"/native-ios/Sources/ChkEngine/ChkSpec.swift \
  "$REPO"/native-ios/Sources/ChkEngine/CmpCols.swift \
  "$REPO"/native-ios/Sources/ChkEngine/XLSX.swift \
  "$REPO"/native-ios/Sources/ChkEngine/Zip.swift \
  "$REPO"/native-ios/Sources/ChkEngine/Inflate.swift \
  "$REPO/scripts/chk-cli/main.swift" -o "$SWIFT_CLI" || exit 1
echo "    → $SWIFT_CLI"

export JAVA_HOME="$JDK"
fail=0
for f in "$@"; do
  if [ ! -f "$f" ]; then
    echo "!! 跳过（文件不存在）：$f"
    continue
  fi
  name=$(basename "$f")
  "$SWIFT_CLI" "$f" > /tmp/chk-swift.txt 2>/tmp/chk-swift.err
  s_rc=$?
  ( cd "$ANDROID_DIR" && "$GRADLE" :app:chkCli -Pxlsx="$f" --offline -q > /tmp/chk-kotlin.txt 2>/tmp/chk-kotlin.err )
  k_rc=$?
  d=$(diff /tmp/chk-swift.txt /tmp/chk-kotlin.txt | wc -l | tr -d ' ')
  head=$(head -2 /tmp/chk-swift.txt | tail -1)
  if [ "$s_rc" != "0" ] || [ "$k_rc" != "0" ] || [ "$d" != "0" ]; then
    echo "✗ $name   swift_rc=$s_rc kotlin_rc=$k_rc diff=$d"
    [ "$s_rc" != "0" ] && head -3 /tmp/chk-swift.err
    [ "$k_rc" != "0" ] && head -3 /tmp/chk-kotlin.err
    [ "$d" != "0" ] && diff /tmp/chk-swift.txt /tmp/chk-kotlin.txt | head -20
    fail=1
  else
    echo "✓ $name   $(wc -l < /tmp/chk-swift.txt | tr -d ' ') 行一致"
    echo "    $head"
  fi
done

if [ "$fail" = "0" ]; then
  echo "== 全部一致 =="
else
  echo "== 存在差异 =="
  exit 1
fi
