#!/bin/sh
# R106-final 合并包施放：写改动文件 + 按目标仓库当前状态重算根 CHECKSUMS
# 🔴 本包不要解压进仓库；apply.sh 不会把包控文件写进仓库（防门禁 ㉔ 红）
set -eu
D=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd); T=$(pwd)
[ -d "$T/nwrt/scripts" ] || { echo "错误：$T 不像仓库根（缺 nwrt/scripts），未写任何文件"; exit 1; }
N=0
while IFS= read -r f; do
  [ -z "$f" ] && continue
  mkdir -p "$T/$(dirname -- "$f")"
  cp -f "$D/$f" "$T/$f"; N=$((N+1)); echo "  + $f"
done < "$D/包内文件清单.txt"
echo "[apply] 写入 $N 个文件"
python3 - "$T" <<'PYEOF'
import pathlib, hashlib, sys
R = pathlib.Path(sys.argv[1]); rows = []
for p in R.rglob('*'):
    if not p.is_file() or '.git' in p.parts: continue
    rel = p.relative_to(R).as_posix()
    if rel == 'CHECKSUMS.sha256': continue   # 只排除根清单
    rows.append((rel, hashlib.sha256(p.read_bytes()).hexdigest()))
rows.sort()
(R/'CHECKSUMS.sha256').write_text('\n'.join(f'{h}  {r}' for r,h in rows)+'\n', encoding='utf-8')
print(f'[apply] 根 CHECKSUMS.sha256 已按当前仓库重算：{len(rows)} 行')
PYEOF
echo "[apply] 完成。请跑: sh nwrt/scripts/ci-gate.sh"
