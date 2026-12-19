#!/bin/sh
# VS010-5.4 · R212 固定资产核对(只读)
# 用法: 仓库根 sh 固定资产核对-一键.sh
# 逐项比对 固定资产清单.md 登记的 sha256; 任一缺失/改动 → 判红 exit 1。
set -u
R="${GITHUB_WORKSPACE:-$(pwd)}"; L="$R/固定资产清单.md"
[ -f "$L" ] || { echo "::error::缺 固定资产清单.md"; exit 1; }
TMP="${TMPDIR:-/tmp}/vs010-fixed-check.$$"
awk -F'|' '/^\| / && $3 ~ /`[^`]+`/ {
  gsub(/[ `]/,"",$3); gsub(/[ `]/,"",$5);
  if (length($5)==64) print $5"  "$3
}' "$L" > "$TMP.list"
while IFS= read -r line; do
  [ -n "$line" ] || continue
  want=${line%%  *}; f=${line#*  }
  got=$(sha256sum "$R/$f" 2>/dev/null | cut -d' ' -f1)
  if [ "$got" = "$want" ]; then echo "  ✅ $f"
  else echo "  ❌ $f 已被改动或缺失(期望 ${want%${want#????????????}})"; fi
done < "$TMP.list" > "$TMP.out"
cat "$TMP.out"
N=$(grep -c '^  [✅❌]' "$TMP.out" 2>/dev/null); [ -n "$N" ] || N=0
BAD=$(grep -c '^  ❌' "$TMP.out" 2>/dev/null); [ -n "$BAD" ] || BAD=0
rm -f "$TMP.list" "$TMP.out"
echo "========== 固定资产核对: $N 项, 不符 $BAD 项 =========="
if [ "$BAD" = 0 ]; then echo "  RESULT: PASS — 首页介绍/配置清单/编译配置/红线资产 全部原样固定"; exit 0
else echo "  RESULT: FAIL — 固定文件被改动，请恢复后再 Run workflow"; exit 1; fi
