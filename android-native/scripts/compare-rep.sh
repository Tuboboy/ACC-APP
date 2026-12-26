#!/usr/bin/env bash
# 报告生成对拍：Android(Kotlin) 与 iOS(Swift) 各生成 report.docx，比较文本输出与 word/document.xml 字节
# 前置：/tmp/repcli 为 Swift 侧 CLI（acc-repo/scripts/rep-cli/main.swift 编译产物）
set -u
cd "$(dirname "$0")/.." || exit 1
export JAVA_HOME=~/jdk/jdk-17.0.21.1+2/Contents/Home
GR=~/.gradle/wrapper/dists/gradle-9.8.2-all/5xecsnx1v1ypz0za8yyzm2yym/gradle-9.8.2/bin/gradle
SAMPLES=(
  "/Users/no9527/Downloads/3、报告附表.xlsx"
  "/Users/no9527/Downloads/3、报告附表 1.xlsx"
  "/Users/no9527/Downloads/样本一/报告附表.xlsx"
  "/Users/no9527/Downloads/样本二/报告附表.xlsx"
  "/Users/no9527/Downloads/副本报告附表.xlsx"
)
$GR :app:compileDebugKotlin --offline -q 2>&1 | grep -E "^e:" && { echo "编译失败"; exit 1; }
fail=0
for f in "${SAMPLES[@]}"; do
  [ -f "$f" ] || { echo "跳过（不存在）: $f"; continue; }
  rm -rf /tmp/rk /tmp/rs; mkdir -p /tmp/rk /tmp/rs
  $GR :app:repCli -Pxlsx="$f" -Pout=/tmp/rk --offline -q > /tmp/k.txt 2>&1
  /tmp/repcli "$f" /tmp/rs > /tmp/s.txt 2>&1
  if diff -q /tmp/k.txt /tmp/s.txt >/dev/null; then TXT=same; else TXT=DIFF; fail=1; fi
  DOC=$(python3 - "$f" <<'PY'
import sys, zipfile
a=zipfile.ZipFile('/tmp/rs/report.docx').read('word/document.xml')
b=zipfile.ZipFile('/tmp/rk/report.docx').read('word/document.xml')
if a==b:
    print("same", len(a))
else:
    n=min(len(a),len(b)); i=0
    while i<n and a[i]==b[i]: i+=1
    print("DIFF", len(a), len(b), "first-diff@", i)
PY
)
  echo "$(basename "$f") => 文本:$TXT 文档:$DOC"
done
exit $fail
