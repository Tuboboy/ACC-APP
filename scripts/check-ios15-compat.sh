#!/usr/bin/env bash
# iOS 15 兼容护栏：扫出直接使用 iOS 16+ 专有 API 的地方（应该走 Sources/Compat15.swift 的封装）。
# 用法：bash scripts/check-ios15-compat.sh     非 0 退出即有违规，CI 里可当门禁。
set -uo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$ROOT/native-ios/Sources"

if [ ! -d "$SRC" ]; then
  echo "找不到 $SRC"
  exit 2
fi

PATTERNS=(
  'NavigationStack {'
  '\.presentationDetents\('
  '\.presentationDragIndicator\('
  '\.presentationBackground'
  '\.scrollContentBackground\('
  '\.contentMargins\('
  '\.scrollIndicators\('
  '\.scrollDismissesKeyboard\('
  '\.textSelection\('
  '\.toolbarBackground\('
  '\.toolbar\(\.hidden, for:'
  '\.toolbar\(\.visible, for:'
  '\.menuStyle\(\.button\)'
  '[^a-zA-Z]TextField\([^)]*, axis:'
  '[^a-zA-Z]LabeledContent\('
  'UnevenRoundedRectangle'
  '\.fontWeight\('
)

fail=0
for p in "${PATTERNS[@]}"; do
  hits=$(grep -rn -E "$p" "$SRC" --include='*.swift' 2>/dev/null | grep -v 'Compat15.swift' | grep -v '^\s*//' | grep -v '// ' || true)
  if [ -n "$hits" ]; then
    echo "✗ 直接用了 iOS 16+ 专有 API，请改成 Compat15 封装： $p"
    echo "$hits" | sed "s|$ROOT/||" | head -20
    echo
    fail=1
  fi
done

if [ "$fail" = "0" ]; then
  echo "✓ 没发现裸用的 iOS 16+ 专有 API"
fi
exit $fail
