#!/bin/bash
# iOS 构建号与显示名管理（唯一的版本号入口，别手改 project.yml）
#
# 规则（2026-12-21 用户拍板）：
#   正式发布过的版本号叫「基号线」（24、25、26…）。
#   基号线内第一次出包 = 25；没发布就继续改，出包依次是 25-1、25-2、25-3……
#   一旦正式发布，发布名固定回基号线（25），再往下一条线从 26 开始。
#
#   CFBundleVersion 必须保持纯整数单调递增（App 内 UpdateCenter 用 Int 比较），
#   所以显示名与构建号分开记：显示名进文件名 / 发布页标题，构建号只用于安装覆盖与更新比较。
#
# 用法：
#   bash scripts/version.sh show              # 看当前状态与「下一次会叫什么」
#   bash scripts/version.sh next              # 吃掉一个号：构建号 +1，写回 project.yml，打印「显示名 构建号」
#                                             #   可选 --no-write：只打印，不改文件
#   bash scripts/version.sh publish           # 把当前号标成已发布，打印发布名 / tag / 附件名，并推进到下一条线
#   bash scripts/version.sh name              # 只打印当前构建号对应的显示名
#   bash scripts/version.sh set 2704 28       # 强行把两端写回指定构建号 / 显示名（回退用，同时把状态标成该版已发布）
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
STATE="$ROOT/native-ios/version-state.json"
YML="$ROOT/native-ios/project.yml"
VER="$(grep -m1 'MARKETING_VERSION' "$YML" | sed 's/.*"\(.*\)".*/\1/')"

[ -f "$STATE" ] || { echo "✗ 缺 $STATE"; exit 1; }

read_state() {
  python3 - "$STATE" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
print("SERIES=%d; ITER=%d; BUILD=%d; RS=%d; RB=%d" % (
    d["series"], d["iter"], d["build"], d["releasedSeries"], d["releasedBuild"]))
PY
}

write_state() {
  python3 - "$STATE" "$1" "$2" "$3" "$4" "$5" <<'PY'
import json,sys
p,s,i,b,rs,rb=sys.argv[1],*map(int,sys.argv[2:7])
d=json.load(open(p))
d.update(series=s, iter=i, build=b, releasedSeries=rs, releasedBuild=rb)
json.dump(d,open(p,'w'),ensure_ascii=False,indent=2)
open(p,'a').write('\n')
PY
}

# 显示名：iter 0 表示「刚发完版、还没出新包」，就是上一条基号线；
# iter 1 是这条线的第一包（就是「25」），之后每多出一包加 -1 / -2 …
display_name() {
  local series=$1 iter=$2
  if [ "$iter" -eq 0 ]; then echo "$((series-1))"
  elif [ "$iter" -eq 1 ]; then echo "$series"
  else echo "$series-$((iter-1))"; fi
}

apply_build() {
  local b=$1 name=$2
  # iOS 与 Mac 共用同一个构建号与显示名：两端 project.yml 一起写
  python3 - "$ROOT/native-ios/project.yml" "$ROOT/native-mac/project.yml" "$b" "$name" <<'PYEOF'
import re, sys
ios, mac, b, name = sys.argv[1], sys.argv[2], sys.argv[3], sys.argv[4]

s = open(ios).read()
s = re.sub(r'(CURRENT_PROJECT_VERSION:\s*)"[^"]*"', r'\1"%s"' % b, s, count=1)
if re.search(r'ACCBUILD_NAME:\s*"[^"]*"', s):
    s = re.sub(r'(ACCBUILD_NAME:\s*)"[^"]*"', r'\1"%s"' % name, s, count=1)
else:
    s = re.sub(r'(CURRENT_PROJECT_VERSION:\s*"[^"]*")', r'\1\n    ACCBUILD_NAME: "%s"' % name, s, count=1)
open(ios, 'w').write(s)

try:
    m = open(mac).read()
except FileNotFoundError:
    m = ""
if m:
    m = re.sub(r'(CURRENT_PROJECT_VERSION:\s*)\S+', lambda x: x.group(1) + b, m, count=1)
    if re.search(r'ACCBUILD_NAME:\s*"', m):
        m = re.sub(r'(ACCBUILD_NAME:\s*)"[^"]*"', lambda x: x.group(1) + '"' + name + '"', m, count=1)
    else:
        m = re.sub(r'(CURRENT_PROJECT_VERSION:\s*\S+)', lambda x: x.group(1) + '\n    ACCBUILD_NAME: "' + name + '"', m, count=1)
    open(mac, 'w').write(m)
PYEOF
}

CMD="${1:-show}"
eval "$(read_state)"

case "$CMD" in
  show)
    echo "版本号      $VER"
    echo "当前显示名  $(display_name "$SERIES" "$ITER")（构建号 ${BUILD}）"
    echo "已发布      $(display_name "$RS" "1")（构建号 ${RB}）"
    echo "下一次出包  $(display_name "$SERIES" "$((ITER+1))")（构建号 $((BUILD+1))）"
    echo "Mac 同步    $(display_name "$SERIES" "$ITER") / 构建号 ${BUILD}（与 iOS 同号）"
    ;;
  name)
    display_name "$SERIES" "$ITER"
    ;;
  next)
    NO_WRITE=0
    [ "${2:-}" = "--no-write" ] && NO_WRITE=1
    NB=$((BUILD+1)); NI=$((ITER+1))
    NAME="$(display_name "$SERIES" "$NI")"
    if [ "$NO_WRITE" = "0" ]; then
      write_state "$SERIES" "$NI" "$NB" "$RS" "$RB"
      apply_build "$NB" "$NAME"
    fi
    echo "$NAME $NB"
    ;;
  set)
    B="${2:?用法: version.sh set <构建号> <显示名> [series] [iter]}"
    N="${3:?用法: version.sh set <构建号> <显示名> [series] [iter]}"
    S="${4:-$N}"; I="${5:-0}"
    apply_build "$B" "$N"
    write_state "$S" "$I" "$B" "$S" "$B"
    echo "已设为 ${N}（构建号 ${B}，下一条线 $((S+1))）"
    ;;
  publish)
    NAME="$(display_name "$SERIES" "$ITER")"
    TAG="v$VER-ios.$BUILD"
    # 发布名固定回基号线，不带 -1/-2 后缀
    echo "发布名      ACC-${VER}（build ${SERIES}）"
    echo "tag         $TAG"
    echo "附件        ACC-$VER-build${SERIES}-ios-unsigned.ipa / ACC-$VER-build${SERIES}-ios-trollstore.tipa / ACC-$VER-build${SERIES}-mac.dmg"
    echo "包内显示    ${NAME}（构建号 ${BUILD}）"
    if [ "${2:-}" != "--dry-run" ]; then
      PUB=0
      for KIND in unsigned trollstore; do
        EXT=ipa; [ "$KIND" = "trollstore" ] && EXT=tipa
        SRC="build/ACC-$VER(build $NAME)-ios-$KIND.$EXT"
        DST="build/ACC-$VER-build${SERIES}-ios-$KIND.$EXT"
        if [ -f "$SRC" ]; then
          cp -f "$SRC" "$DST" && echo "rel asset   $DST" && PUB=$((PUB+1))
        else
          echo "rel asset   missing $SRC"
        fi
      done
      # Mac dmg：本地名按显示名（ACC-1.0.0-build28-3-mac.dmg），发布名回基号线（build28）
      MSRC="build/ACC-$VER-build${NAME}-mac.dmg"
      MDST="build/ACC-$VER-build${SERIES}-mac.dmg"
      if [ -f "$MSRC" ]; then
        cp -f "$MSRC" "$MDST" && echo "rel asset   $MDST" && PUB=$((PUB+1))
      else
        echo "rel asset   missing $MSRC"
      fi
      # 推进到下一条线：下次出包叫 26，构建号继续往上加
      write_state "$((SERIES+1))" 0 "$BUILD" "$SERIES" "$BUILD"
      echo "已标记发布，下一条线：$((SERIES+1))（构建号从 $((BUILD+1)) 起）"
    fi
    ;;
  *)
    echo "用法：bash scripts/version.sh {show|next|publish|name}"; exit 1
    ;;
esac
