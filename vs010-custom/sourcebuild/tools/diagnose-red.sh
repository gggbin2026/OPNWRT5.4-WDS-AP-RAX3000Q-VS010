#!/bin/sh
# R175 · 编译红点定位器  —— 在你【线上仓库】根目录跑，点名是哪个文件/哪一项
# 用法:  cd <你的固件仓根>
#        sh tools/diagnose-red.sh
# 只读，不改任何文件。输出 WHAT_IS_RED 段落就是红点。
set -u
ROOT="$(pwd)"
SB="$ROOT/vs010-custom/sourcebuild"
echo "=============================================="
echo " VS010-5.4 红点定位  $(date '+%F %T')"
echo " 仓库根: $ROOT"
echo "=============================================="

say(){ echo; echo "---- $* ----"; }

# ---------- 1. 我这几轮加的文件在不在 ----------
say "1. R169~R174 新增文件落位"
for f in \
  "vs010-custom/sourcebuild/tools/pull-theme-ztjm.sh" \
  "vs010-custom/sourcebuild/tools/theme-append-guard.sh" \
  "vs010-custom/sourcebuild/tools/write-theme-manifest.py" \
  "vs010-custom/sourcebuild/files/usr/lib/lua/luci/view/ztjm/clients.htm" \
  "vs010-custom/sourcebuild/files/usr/lib/lua/luci/view/ztjm/wds_pair.htm" \
  "vs010-custom/sourcebuild/files/usr/bin/vs010-state-ext" ; do
  if [ -e "$ROOT/$f" ]; then echo "  [有] $f  ($(wc -c <"$ROOT/$f" 2>/dev/null) B)"
  else echo "  [缺] $f"; fi
done

# ---------- 2. workflow 里 Pull 段长啥样 ----------
say "2. workflow Pull 段（看 set -eu / 路径）"
WF="$ROOT/.github/workflows/vs010-build.yml"
if [ -f "$WF" ]; then
  echo "  workflow: 存在 ($(wc -l <"$WF") 行)"
  grep -n 'Pull AP-WDS-ZTJM\|pull-theme-ztjm\|set -eu' "$WF" | head -20 | sed 's/^/  /'
  echo "  -- Pull 步前后 3 行 --"
  n=$(grep -n 'Pull AP-WDS-ZTJM' "$WF" | head -1 | cut -d: -f1)
  if [ -n "$n" ]; then awk -v n="$n" 'NR>=n-3 && NR<=n+12{printf "  %d: %s\n",NR,$0}' "$WF"; fi
else
  echo "  [缺] workflow 不在 $WF"
fi

# ---------- 3. 清单文件在哪、含不含新文件 ----------
say "3. manifest / 清单 是否登记了新文件"
found=0
for m in $(find "$SB" -maxdepth 3 -type f \( -name '*manifest*' -o -name 'MANIFEST*' -o -name '*.manifest' \) 2>/dev/null | head -20); do
  found=1
  echo "  清单: ${m#$ROOT/}  ($(wc -l <"$m") 行)"
  for k in clients.htm wds_pair.htm vs010-state-ext pull-theme-ztjm.sh; do
    if grep -q "$k" "$m" 2>/dev/null; then echo "      [已登记] $k"; else echo "      [未登记] $k   <== 自检可能因此 FAIL"; fi
  done
done
[ "$found" = 0 ] && echo "  没找到 manifest 文件（自检可能用别的口径，看第 5 段）"

# ---------- 4. 直接跑自检，抓 FAIL ----------
say "4. 跑 verify.sh，抓 FAIL 行（这就是红点真身）"
if [ -f "$SB/tools/verify.sh" ]; then
  out=$(cd "$SB" && sh tools/verify.sh 2>&1)
  echo "$out" | tail -40 | sed 's/^/  /'
  echo
  echo "  ===== FAIL 行汇总 ===== "
  echo "$out" | grep -nE 'FAIL|✗|不匹配|缺失|mismatch|拒绝编译|自检真失败' | head -30 | sed 's/^/  /'
  echo "$out" | grep -cE 'FAIL' | sed 's/^/  FAIL 计数: /'
else
  echo "  [缺] $SB/tools/verify.sh"
fi

# ---------- 5. check-all ----------
say "5. check-all.sh（若有）"
if [ -f "$SB/tools/check-all.sh" ]; then
  (cd "$SB" && sh tools/check-all.sh 2>&1 | tail -25 | sed 's/^/  /')
else
  echo "  无 check-all.sh，跳过"
fi

# ---------- 6. 脚本语法 ----------
say "6. 脚本语法"
for s in "$SB/tools/pull-theme-ztjm.sh" "$SB/tools/theme-append-guard.sh"; do
  [ -f "$s" ] && { sh -n "$s" 2>&1 && echo "  [OK] $(basename "$s")" || echo "  [语法错] $(basename "$s")"; }
done

echo
echo "=============================================="
echo " 把上面第 4 段 'FAIL 行汇总' 贴给我，我点行号给你改法"
echo "=============================================="
exit 0
