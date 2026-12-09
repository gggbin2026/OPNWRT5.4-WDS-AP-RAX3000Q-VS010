#!/bin/sh
# R86 · 上游同步（本仓已是「纯定制层」，仓库里没有源码树）。
#
#   编译树由 workflow 直接 checkout FlyFish-go/H3C-Magic-NSS:h3c-magic → 上游修复
#   【每次编译自动生效】，不需要 merge、不需要把 11,340 个源码文件写回本仓。
#   本脚本只做三件事：取上游 HEAD → 对上游树做红线体检 → 更新 baseline.env 的 PIN 记录。
#
#   用法： sh nwrt/scripts/sync-upstream.sh --init | --check | --merge
#   测试钩子： UPSTREAM_HEAD_OVERRIDE=<40hex> / UPSTREAM_TARBALL=<本地 tarball>
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
cd "$ROOT"
UPREPO=https://github.com/FlyFish-go/H3C-Magic-NSS.git
BR=h3c-magic

case "${1:-}" in
  --init)
    git remote remove upstream 2>/dev/null || true
    git remote add upstream "$UPREPO"
    echo "[sync] upstream 已配置（仅作溯源；编译树由 workflow 直接 checkout 上游）"
    git remote -v; exit 0 ;;
  --check)
    echo "[sync] 上游 HEAD："
    timeout 40 git ls-remote "$UPREPO" "refs/heads/$BR" 2>/dev/null \
      | awk 'NR==1{print "  " $1 "  " $2}' || true
    echo "[sync] 本仓记录的 PIN：$(sed -n 's/^PIN_FLYFISH_6_18_NSS=//p' nwrt/baseline.env | head -1)"
    echo "[sync] 本仓源码树：无（纯定制层）；编译前红线体检由 upstream-preflight.sh 自动跑"
    exit 0 ;;
  --merge) ;;
  *) echo "用法: sh nwrt/scripts/sync-upstream.sh --init | --check | --merge"; exit 2 ;;
esac

PIN=$(sed -n 's/^PIN_FLYFISH_6_18_NSS=//p' nwrt/baseline.env | head -1)
if [ -n "${UPSTREAM_HEAD_OVERRIDE:-}" ]; then
  UP="$UPSTREAM_HEAD_OVERRIDE"
else
  UP=$(timeout 40 git ls-remote "$UPREPO" "refs/heads/$BR" | awk 'NR==1{print $1}')
fi
[ -n "$UP" ] || { echo "::error::[sync] 取不到上游 HEAD"; exit 1; }
echo "[sync] PIN=$PIN  上游 HEAD=$UP"

# 对上游树做红线体检（本仓没有源码树，临时解包 / 用离线包，验完即删）
TMP=$(mktemp -d); TREE="$TMP/upstream"; mkdir -p "$TREE"
if [ -n "${UPSTREAM_TARBALL:-}" ] && [ -f "$UPSTREAM_TARBALL" ]; then
  echo "[sync] 使用离线上游包：$UPSTREAM_TARBALL"
  tar -xzf "$UPSTREAM_TARBALL" -C "$TREE" --strip-components=1
elif curl -sL --max-time 180 "https://codeload.github.com/FlyFish-go/H3C-Magic-NSS/tar.gz/$UP" -o "$TMP/up.tgz" \
     && [ -s "$TMP/up.tgz" ]; then
  tar -xzf "$TMP/up.tgz" -C "$TREE" --strip-components=1
else
  echo "::warning::[sync] 上游 tarball 下载失败，只更新 PIN，红线交给编译前 preflight"
  TREE=""
fi
if [ -n "$TREE" ]; then
  echo "[sync] 🔴 上游修复红线复核："
  python3 nwrt/scripts/check-upstream-fixes.py "$TREE" || {
    echo "::error::[sync] 上游红线被破坏（NSS/LOW/caldata/三机型板级），先别编译"; rm -rf "$TMP"; exit 1; }
fi
rm -rf "$TMP"

if [ "$UP" != "$PIN" ]; then
  sed -i "s/^PIN_FLYFISH_6_18_NSS=.*/PIN_FLYFISH_6_18_NSS=$UP/" nwrt/baseline.env
  echo "[sync] baseline.env PIN → $UP（只是记录，编译树由 checkout 提供）"
else
  echo "[sync] ✅ 无新提交，PIN 不变"
fi

# 根 README 永远本仓版（纯定制层仓里没有上游 README 可被覆盖）
cp nwrt/README.home.md README.md
echo "[sync] 门禁："
sh nwrt/scripts/ci-gate.sh
echo "[sync] ✅ 完成。git add -A && git commit && git push；下次 Run workflow 自动用上游最新树"
