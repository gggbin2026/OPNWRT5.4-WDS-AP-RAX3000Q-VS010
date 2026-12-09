#!/bin/sh
# R92 · BDF 静态注入通用 rootfs（修 R89「BDF 空包」误报停编）
#
# 根因：上游 ipq-wifi/Makefile 用的是 Package/ipq-wifi-$(1)/install-overlay，
#   且 common.config 开了 CONFIG_TARGET_PER_DEVICE_ROOTFS=y。board-2.bin 只进
#   「设备专属 rootfs overlay」，按设计【不进】通用 root.squashfs。
#   而 R89 的固件内容回读解包的是通用 root.squashfs（或 rootfs 源目录），
#   → 必然查不到两个 board-2.bin → 6 个 job 全在回读步被误报拦下。
#
# 修法：从 ipq-wifi 包自己的 files/（board-fallback.sh 已保证三机型 6 份齐全，
#   MR3000D-CI 由 R87 官方源兜底）把【本机型】两份 BDF 也拷一份进
#   openwrt/files/lib/firmware/ath11k/<bus>/hw1.0/board-2.bin（通用 rootfs 基础层）。
#   · 与 install-overlay 同源同内容，包后装覆盖也是同一份，不会分叉；
#   · R89 的硬校验一条没删没放宽，直接 PASS；
#   · 最终设备镜像确定性带 BDF，不再依赖 per-device 机制是否生效。
# 绝不从本地救砖快照取源：那样会与 ipq-wifi 包未来更新分叉。
set -eu
WS=${GITHUB_WORKSPACE:-$(pwd)}
TREE="$WS/openwrt"
D=${NWRT_DEVICE:-}
case "$D" in
  vs010)        BD=cucc_vs010 ;;
  rax3000q)     BD=cmcc_rax3000q ;;
  mr3000d-ci)   BD=cmcc_mr3000d-ci ;;
  *) echo "::error::R92 未知机型 '$D'（NWRT_DEVICE 未设？）"; exit 1 ;;
esac
SRC="$TREE/package/firmware/ipq-wifi/files"
DST="$TREE/files/lib/firmware/ath11k"
[ -d "$SRC" ] || { echo "::error::R92 编译树缺 package/firmware/ipq-wifi/files（Checkout 上游没成功？）"; exit 1; }
for ext in ipq5018 qcn6122; do
  s="$SRC/board-$BD.$ext"
  [ -s "$s" ] || { echo "::error::R92 BDF 源缺失/为空 $s（board-fallback 没补齐？）"; exit 1; }
  case "$ext" in
    ipq5018) bus=IPQ5018/hw1.0 ;;
    qcn6122) bus=QCN6122/hw1.0 ;;
  esac
  mkdir -p "$DST/$bus"
  cp "$s" "$DST/$bus/board-2.bin"
  # 魔数校验：防止把 ART / 空文件 / 别的机型数据当 BDF 塞进固件
  head -c 16 "$DST/$bus/board-2.bin" | grep -qF 'QCA-ATH11K-BOARD' \
    || { echo "::error::R92 $bus 不是合法 BDF（缺 QCA-ATH11K-BOARD 头）"; exit 1; }
done
echo "[bdf] R92 静态注入 $BD：IPQ5018/hw1.0 + QCN6122/hw1.0 两份 board-2.bin 进通用 rootfs"
