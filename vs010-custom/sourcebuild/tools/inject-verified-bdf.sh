#!/bin/sh
# VS010-5.4 · R151 可选：把「实机满格专用档」两份放进编译注入层
# 用法: sh compile/inject-verified-bdf.sh <5.4仓库根>
#
# 🔴 默认不跑：这是可选项。跑完编译出的固件开机即带 QCN6122 的配对专属
#    board-2.bin（qmi-board-id=96），日志 ① 的「缺 QCN6122」红字消失。
#    不跑也不影响别的修复，设备侧仍有 vs010-bdf-derive-qcn6122 同档补缺兜底。
# 🔴 用的是本仓冻结档逐字节复制（IPQ5018 d5e813cd… / QCN6122 b6cbcddc…），
#    不从上游 cp 板级文件，符合 FROZEN54「逐字节锁定」口径。
# 🔴 注入层新增 2 项；若 workflow 的 assemble 严格按 63 项 files.manifest 拷贝，
#    需把生成的 files.manifest.r151 与仓库原 manifest 核对/合并（脚本只生成不覆盖）。
set -e
HERE=$(cd "$(dirname "$0")/.." && pwd)
ROOT=${1:-}
[ -n "$ROOT" ] && [ -d "$ROOT" ] || { echo "usage: sh compile/inject-verified-bdf.sh <5.4仓库根>" >&2; exit 2; }
SB="$ROOT/vs010-custom/sourcebuild"
[ -d "$SB" ] || { echo "🔴 不像 5.4 仓库：缺 $SB" >&2; exit 2; }
D="$HERE/BDF/cucc_vs010-VS010实机满格档-5.4.164专用"
[ -f "$D/IPQ5018/hw1.0/board-2.bin" ] || { echo "🔴 缺 $D" >&2; exit 2; }
WANT_I=d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b
WANT_Q=b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090
check(){ # check <file> <want>
  [ -f "$1" ] || { echo "🔴 缺 $1"; exit 1; }
  s=$(sha256sum "$1" | awk '{print $1}')
  [ "$s" = "$2" ] || { echo "🔴 sha 不符 $1：$s"; exit 1; }
  echo "  ✅ $(basename "$(dirname "$1")")/board-2.bin sha 锁定 ${s%%:}…"
}
check "$D/IPQ5018/hw1.0/board-2.bin" "$WANT_I"
check "$D/QCN6122/hw1.0/board-2.bin" "$WANT_Q"

F="$SB/files/lib/firmware/ath11k"
BAK="$HERE/.backup/$(date '+%Y%m%d-%H%M%S')"
for bus in IPQ5018 QCN6122; do
  dst="$F/$bus/hw1.0/board-2.bin"
  mkdir -p "$(dirname "$dst")"
  if [ -f "$dst" ]; then
    mkdir -p "$BAK/$bus/hw1.0"; cp -p "$dst" "$BAK/$bus/hw1.0/board-2.bin" 2>/dev/null || cp "$dst" "$BAK/$bus/hw1.0/board-2.bin"
    echo "  · 备份原有 $dst → $BAK"
  fi
  cp -p "$D/$bus/hw1.0/board-2.bin" "$dst" 2>/dev/null || cp "$D/$bus/hw1.0/board-2.bin" "$dst"
  cp -p "$D/$bus/hw1.0/board-2.bin.meta" "$(dirname "$dst")/board-2.bin.meta" 2>/dev/null || \
    cp "$D/$bus/hw1.0/board-2.bin.meta" "$(dirname "$dst")/board-2.bin.meta"
  echo "  + vs010-custom/sourcebuild/files/lib/firmware/ath11k/$bus/hw1.0/board-2.bin"
done

# 生成含新增 2 项的 manifest 备查（不覆盖仓库原有 63 项）
M="$SB/files.manifest.r151"
if [ -f "$SB/files.manifest" ]; then cp "$SB/files.manifest" "$M"; else : > "$M"; fi
for rel in lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin \
           lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin; do
  grep -qxF "$rel" "$M" || echo "$rel" >> "$M"
done
echo "  + vs010-custom/sourcebuild/files.manifest.r151（含新增 2 项，仅备查）"
echo
echo "OK 实机满格专用档已注入编译层（零字节改动、sha 锁定）。"
echo "🔴 下一步：核对/合并 files.manifest.r151 → files.manifest（若 workflow 严格按 manifest 拷贝），"
echo "   再 cd $SB && sh tools/verify.sh → PASS → push → Run workflow。"
