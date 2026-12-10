#!/bin/sh
# 在 VS010 / RAX3000Q 上直接从本机 ART 生成两个 cal-ahb 文件（立即验证，不依赖编译）
# 先执行：cat /proc/mtd   → 找到 ART 分区对应的 /dev/mtdN
# 把下面 ART=/dev/mtdN 改成实际的数字（chardev）

ART=/dev/mtd0        # 🔴 按 cat /proc/mtd 改

mkdir -p /lib/firmware/ath11k/IPQ5018/hw1.0 /lib/firmware/ath11k/QCN6122/hw1.0

# 2.4G IPQ5018：ART 偏移 0x1000，长度 0x20000 (131072 B)
dd if=$ART of=/lib/firmware/ath11k/IPQ5018/hw1.0/cal-ahb-c000000.wifi.bin \
   bs=1 skip=4096 count=131072

# 5G QCN6122：ART 偏移 0x26800 (157696)，长度 0x20000
dd if=$ART of=/lib/firmware/ath11k/QCN6122/hw1.0/cal-ahb-b00a040.wifi.bin \
   bs=1 skip=157696 count=131072

ls -l /lib/firmware/ath11k/IPQ5018/hw1.0/cal-ahb-c000000.wifi.bin \
      /lib/firmware/ath11k/QCN6122/hw1.0/cal-ahb-b00a040.wifi.bin
sync
echo "重启后验收：dmesg | grep -iE 'ath11k|board|cal' | tail -30; iw dev"
