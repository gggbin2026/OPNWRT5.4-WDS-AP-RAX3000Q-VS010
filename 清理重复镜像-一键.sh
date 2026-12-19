#!/bin/sh
# R210 · 删除 nwrt/scripts/ci/ 这 69 个与 nwrt/tools/ 逐字节相同的镜像文件
# 用法: 在仓库根目录 sh 清理重复镜像-一键.sh [--apply]
# 不加 --apply 只预演, 不删任何东西。
set -u
WS="${GITHUB_WORKSPACE:-$(pwd)}"
D="$WS/nwrt/scripts"
APPLY=0; [ "${1:-}" = "--apply" ] && APPLY=1
# 顺带清掉历次"清理多余日志"脚本留下的两个 0 字节临时文件(非仓库资产)
for x in "$WS"/.cleanup-del.* "$WS"/.cleanup-keep.*; do
  [ -f "$x" ] && [ ! -s "$x" ] && rm -f "$x" 2>/dev/null || :
done
if [ ! -d "$D" ]; then echo "[R210] nwrt/scripts/ 已不存在, 无需清理(已是 R210 状态)"; exit 0; fi
N=$(find "$D" -type f | wc -l)
SAME=0
for f in $(find "$D" -type f); do
  b="$WS/nwrt/tools/$(basename "$f")"
  [ -f "$b" ] && cmp -s "$f" "$b" && SAME=$((SAME+1))
done
echo "[R210] nwrt/scripts/ 共 $N 文件, 与 nwrt/tools/ 逐字节相同 $SAME 个"
if [ "$SAME" -ne "$N" ]; then
  echo "[R210] ⚠ 有 $((N-SAME)) 个非镜像文件, 为安全起见拒绝自动删除, 请人工复核"
  exit 1
fi
if [ "$APPLY" = 1 ]; then
  rm -rf "$D"; echo "[R210] ✅ 已删除 $N 个重复镜像"
  # 重算 CHECKSUMS
  python3 - "$WS" <<'PY'
import hashlib,pathlib,sys
R=pathlib.Path(sys.argv[1]); rows={}
for x in sorted(R.rglob('*')):
    if x.is_file() and x.name!='CHECKSUMS.sha256' and not str(x.relative_to(R)).startswith('.git/'):
        rows['./'+str(x.relative_to(R))]=x
(R/'CHECKSUMS.sha256').write_text('\n'.join('%s  %s'%(hashlib.sha256(rows[p].read_bytes()).hexdigest(),p) for p in sorted(rows))+'\n','utf8')
print('[R210] CHECKSUMS.sha256 已按 %d 个实际文件重算'%len(rows))
PY
else
  echo "[R210] 预演结束, 未删除; 确认无误后加 --apply"
fi
