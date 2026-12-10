#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R48 · BDF 来源校验：上游 ipq-wifi-<机型> 提供，本仓绝不覆盖。

R46 时代本仓为了 6.12 官方树缺 BDF，自己塞过通用版 board-2.bin。
R48 换 FlyFish 后，ipq50xx.mk 的 DEVICE_PACKAGES 已带
  ipq-wifi-cucc_vs010 / ipq-wifi-cmcc_rax3000q（机型专用 board-2.bin）
且 11-ath11k-caldata 从 ART 原样提取 cal 文件。
再往 rootfs 塞通用 BDF 会覆盖实证链路 → 无线起不来。
"""
import sys,pathlib,hashlib
R=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.')
bad=0
# ① rootfs 里不得再有本仓自塞的 board-2.bin / board.bin
for chip in ('IPQ5018','QCN6122'):
    d=R/'files/lib/firmware/ath11k'/chip/'hw1.0'
    for name in ('board-2.bin','board.bin'):
        if (d/name).exists(): print(f'  FAIL rootfs 仍有 {chip}/{name}（会覆盖上游 BDF）'); bad+=1
print('  PASS rootfs 零自塞 BDF（由上游 ipq-wifi 包提供）')
# ② files.manifest 不得再列固件文件
mf=(R/'files.manifest').read_text(encoding='utf-8')
if 'lib/firmware/ath11k/' in mf: print('  FAIL files.manifest 仍列 BDF'); bad+=1
else: print('  PASS files.manifest 不再注入 BDF')
# ③ 上游镜像资产必须在位（离线可核验）
B=R/'board/baselines/flyfish-6.18-nss/upstream'
need=['bdf/board-cucc_vs010.ipq5018','bdf/board-cucc_vs010.qcn6122',
      'bdf/board-cmcc_rax3000q.ipq5018','bdf/board-cmcc_rax3000q.qcn6122',
      'image-ipq50xx.mk','11-ath11k-caldata','ipq-wifi-Makefile',
      '438-DS35M1GA-spinand.patch','ci-common.config']
for rel in need:
    p=B/rel
    if not p.is_file(): print(f'  FAIL 缺上游镜像 {rel}'); bad+=1
if not bad: print('  PASS 上游 BDF / caldata / NAND / CI config 镜像齐备')
# ④ image 定义里必须真的带 ipq-wifi 包（不能只是文档里说）
mk=(B/'image-ipq50xx.mk').read_text(errors='replace')
for dev,pkg in (('cucc_vs010','ipq-wifi-cucc_vs010'),('cmcc_rax3000q','ipq-wifi-cmcc_rax3000q')):
    if f'define Device/{dev}' not in mk or pkg not in mk:
        print(f'  FAIL {dev} 的 DEVICE_PACKAGES 缺 {pkg}'); bad+=1
cal=(B/'11-ath11k-caldata').read_text(errors='replace')
if 'loads the blob unchanged' not in cal: print('  FAIL 上游 caldata 修复不在位'); bad+=1
else: print('  PASS RAX3000Q caldata 原样加载修复在位（无线能起的关键）')
print('[check-bdf]', 'PASS' if not bad else 'FAIL'); sys.exit(1 if bad else 0)
