#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R231 · 编译期把【本仓两机型 device 定义】注入上游 R1 的 image/Makefile（不去上游仓改）。

根因（#18 刷机卡 Waiting for root device 实证）：
  上游 FlyFish-go/H3C-RT3000-Product-R1 的 target/linux/ipq50xx/image/Makefile
  只定义了 cmcc_rax3000q / redmi_ax3000 / xiaomi_cr881x / h3c_* 等 device，
  【没有 cucc_vs010 / cmcc_mr3000d-ci】。三份 .config 写的
  CONFIG_TARGET_PROFILE="DEVICE_<机型>" 在 make defconfig 时被回落到上游实存的
  profile（cmcc_rax3000q），于是三个 job 编出的 nand-factory.ubi 里 FIT 的 fdt
  都是 ipq5000-rax3000q.dtb（Machine model: CMCC RAX3000Q），改名脚本再按 matrix
  贴成 vs010/mr3000d-ci 的名字 —— 刷到 VS010 上内核等不到 /dev/ubiblock0_1 卡死。

修法：编译前（make defconfig 之前）把两个机型定义幂等追加进编译树 image/Makefile，
      make 的 tmp/.targetinfo 重扫后 profile 就能命中；DTS 由
      stage-local-board-assets.py 从本仓 assets/dts 兜底落位，
      LED + bootargs 由 apply-led-dts-mode.py 归一。
"""
import argparse, pathlib, re, sys

DEVICES = {
    'cucc_vs010':      ('CUCC', 'VS010',       'ipq5000-vs010.dts'),
    'cmcc_mr3000d-ci': ('CMCC', 'MR3000D-CI',  'ipq5000-mr3000d-ci.dts'),
}

def fail(m):
    print('::error::[devices] ' + m); raise SystemExit(1)

def block(dev, vendor, model):
    # 与上游 cmcc_rax3000q 定义同构；不写 ipq-wifi-<dev>（上游无该包定义，
    # defconfig 会丢弃，专属 BDF 由本仓 assets/boards 注入 files/ 即可）。
    return f'''
# R231 · 本仓机型（由 tools/stage-local-devices.py 幂等注入；上游 R1 无此定义）
define Device/{dev}
  $(call Device/FitImage)
  $(call Device/UbiFit)
  SOC := ipq5000
  DEVICE_VENDOR := {vendor}
  DEVICE_MODEL := {model}
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  DEVICE_DTS_CONFIG := config@mp02.1
  IMAGES := nand-factory.ubi release.json
  IMAGE/release.json := rt3000-release-manifest
  DEVICE_PACKAGES := \\
\tath11k-firmware-ipq5018 \\
\tath11k-firmware-qcn6122
endef
TARGET_DEVICES += {dev}
'''

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('tree', help='编译树根(openwrt/)')
    ap.add_argument('--check', action='store_true')
    a = ap.parse_args()
    tree = pathlib.Path(a.tree)
    mk = tree / 'target/linux/ipq50xx/image/Makefile'
    if not mk.is_file(): fail('编译树缺 image/Makefile: ' + str(mk))
    txt = mk.read_text('utf8')
    # 结构护栏：Device/Default 的 DEVICE_DTS 规则不能变（否则注入的 device 找不到本仓 DTS）
    if 'DEVICE_DTS = $$(SOC)-$(lastword $(subst _, ,$(1)))' not in txt:
        fail('上游 image/Makefile 的 DEVICE_DTS 生成规则已变，需重新核对本仓 DTS 命名口径')
    if 'define Device/cmcc_rax3000q' not in txt:
        fail('上游 image/Makefile 缺 cmcc_rax3000q 定义，树结构漂移')
    add = ''
    for dev, (vendor, model, dts) in DEVICES.items():
        if ('define Device/' + dev) in txt:
            print('[devices] ℹ %s 已定义，跳过注入' % dev); continue
        add += block(dev, vendor, model)
        print('[devices] ✅ 注入 %s (DEVICE_DTS=ipq5000-%s, model=%s)' % (dev, dev.split('_')[-1], model))
    if add and not a.check:
        mk.write_text(txt.rstrip('\n') + '\n' + add, 'utf8')
    out = mk.read_text('utf8') if not a.check else txt + add
    for dev, (vendor, model, dts) in DEVICES.items():
        if ('define Device/' + dev) not in out or ('TARGET_DEVICES += ' + dev) not in out:
            fail('%s 注入后核验失败' % dev)
        dtsp = tree / 'target/linux/ipq50xx/dts' / dts
        if not dtsp.is_file():
            print('::notice::[devices] %s 的 DTS 尚未落位（stage-local-board-assets.py 会在编译期兜底）' % dev)
    n = sum(1 for dev in DEVICES if 'define Device/' + dev in out)
    print('[devices] ✅ 编译树 device 定义: 本仓 %d/2 + 上游 cmcc_rax3000q；profile 不会再回落到别的机型' % n)

if __name__ == '__main__':
    sys.exit(main())
