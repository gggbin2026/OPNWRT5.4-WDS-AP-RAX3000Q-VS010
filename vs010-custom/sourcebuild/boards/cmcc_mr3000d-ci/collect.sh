#!/bin/sh
# 3000D-CI 实机只读采集（不写入、不刷写）。把整份输出贴回即可出真板级档。
echo "===== 3000D-CI 实机采集 ====="
date; cat /proc/cpuinfo | grep -E 'Hardware|Processor' | head -4
grep -E 'MemTotal|MemAvailable' /proc/meminfo
echo "--- U-Boot / 内核 ---"; cat /proc/cmdline; uname -a
echo "--- MTD 分区 ---"; cat /proc/mtd
echo "--- 板名 / Device ---"; cat /tmp/sysinfo/model 2>/dev/null; cat /tmp/sysinfo/board_name 2>/dev/null
echo "--- 网口 ---"; ip -o link show | head -20
echo "--- GPIO / LED ---"; ls /sys/class/leds/ 2>/dev/null; ls /sys/class/gpio/ 2>/dev/null | head
echo "--- ART 偏移（只读，不 dd 出分区内容）---"
grep -E '0:art|0:ART' /proc/mtd 2>/dev/null || echo "无 ART 命名分区"
echo "===== 采集完成（只读）====="
