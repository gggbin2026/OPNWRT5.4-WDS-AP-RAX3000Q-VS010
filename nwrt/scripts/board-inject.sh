#!/bin/sh
# r25 · 方案 B：薄 wrapper，真逻辑在 scripts/board-sync.py。
# 用法: sh scripts/board-inject.sh <WORKSPACE> <BOARD_POLICY> <DEVICE> <BASELINE>
#   BOARD_POLICY: native（R48 默认，FlyFish 上游自带板级，只校验零覆盖）| inject | warn
#   BASELINE    : 必须与 board/baselines/<id>/ 及 workflow choice 一致
#
# 和 r24 的区别：不再「三种布局探测兜底」、不再「运行时改 DTS 文件名」、
# 不再「一套 DTS 塞给所有基线」。四条基线各自按上游路径镜像在仓库里，
# board-sync.py 严格校验布局后零改名同步，上游目录/内核一变 30 秒内停编。
set -eu
W=${1:-.}; POLICY=${2:-inject}; D=${3:-vs010}; B=${4:-official-25.12}
TREE="$W/openwrt"
[ -d "$TREE/target/linux/qualcommax" ] || { echo "::error::不是 qualcommax ipq50xx 源码树"; exit 1; }
[ -f "$W/scripts/board-sync.py" ] || { echo "::error::缺 scripts/board-sync.py"; exit 1; }
[ -f "$W/board/baselines/$B/layout.env" ] || { echo "::error::基线 $B 没有板级镜像 layout.env"; exit 1; }

# ART / BDF 边界（沿用旧口径，只读提示）
if grep -rq 'ART_CALIBRATION=1' "$W/baseline.env" 2>/dev/null; then
  echo "::warning::ART_CALIBRATION=1 是实验项；实机日志证明好固件加载模板 BDF 且 Caldata not present，刷完必须用 TTL 验证射频"
fi
exec python3 "$W/scripts/board-sync.py" "$W" "$B" "$POLICY" "$D"
