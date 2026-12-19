#!/bin/bash
# 取一个可用的 ldid（给巨魔版写 App Group 等 entitlements 用）。
# 优先 PATH / Homebrew，其次仓库内 scripts/tools/ldid，最后从 GitHub 下载。
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="$ROOT/scripts/tools/ldid"

if command -v ldid >/dev/null; then command -v ldid; exit 0; fi
for c in /opt/homebrew/bin/ldid /usr/local/bin/ldid; do
  [ -x "$c" ] && { echo "$c"; exit 0; }
done
if [ -x "$OUT" ]; then echo "$OUT"; exit 0; fi

mkdir -p "$(dirname "$OUT")"
URL="https://github.com/ProcursusTeam/ldid/releases/download/v2.1.5-procursus8/ldid_macosx_arm64"
echo "下载 ldid…" >&2
curl -fsSL --retry 2 -m 120 -o "$OUT" "https://gh-proxy.com/$URL" || curl -fsSL --retry 2 -m 120 -o "$OUT" "$URL"
chmod +x "$OUT"
echo "$OUT"
