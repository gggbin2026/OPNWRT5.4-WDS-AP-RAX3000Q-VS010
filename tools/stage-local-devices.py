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

修法：编译前（make defconfig 之前）把两个机型定义幂等注入编译树 image/Makefile，
      make 的 tmp/.targetinfo 重扫后 profile 就能命中；DTS 由
      stage-local-board-assets.py 从本仓 assets/dts 兜底落位，
      LED + bootargs 由 apply-led-dts-mode.py 归一。

🔴 R411 · 修 Run 52221477352 的 9 errors（rax3000q 三模式 SYS 判红）：
  上游 PIN ec46e0e 的原生 define Device/cmcc_rax3000q 是
  `IMAGES := nand-factory.ubi release.json` + `IMAGE/release.json := rt3000-release-manifest`，
  **没有 sysupgrade.bin**；本仓 R410 注入的两机型带 sysupgrade.bin → 6 个 job 成功、
  3 个 rax3000q job 在出货步被「无原生 sysupgrade 拒绝复制 factory 冒充」判红。
  现于编译前幂等归一上游原生定义：IMAGES 追加 sysupgrade.bin，并补
  `IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata`（与上游 h3c_* 已成功形态同款）。
  `rt3000-release-manifest` 只读 IMAGE_KERNEL/IMAGE_ROOTFS/$@，不遍历 IMAGES →
  保留 release.json 生成链无副作用。护栏不回退：真没有 sysupgrade 产物仍判红。

🔴 R239 · 修 #20「出包时报 [art] 未找到任何 factory(UBOOT) 产物」：
  上游 image/Makefile 最后一行是 `$(eval $(call BuildImage))`，GNU make 在【读到
  这一行时立即展开】其中的 `$(foreach device,$(TARGET_DEVICES),...)`。
  R231 旧写法把 block 追加到文件【末尾】，也就是 BuildImage 之后 → 那两行
  `TARGET_DEVICES += cucc_vs010 / cmcc_mr3000d-ci` 还没被解析，设备根本没被
  实例化：make 全程 success、但 bin/targets 里一个 factory 都没有；同时 DUMP=1
  的 .targetinfo 也看不到它们 → defconfig 把 profile 回落到 cmcc_rax3000q
  （#20 日志里的 [pin-profile] notice 就是旁证），rax3000q 是上游原生设备所以
  只有它出了 1 个 artifact。
  现改为【插到 BuildImage 锚点之前】，并剥离历史误位的同名块，幂等可修复。
"""
import argparse, pathlib, re, sys

ANCHOR = '$(eval $(call BuildImage))'
MARKER = '# R231'   # 兼容旧块 `# R231 · 本仓机型` 与新块 `# R231/R239 · 本仓机型`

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
# R231/R239 · 本仓机型（由 tools/stage-local-devices.py 幂等注入到 BuildImage 之前；上游 R1 无此定义）
define Device/{dev}
  $(call Device/FitImage)
  $(call Device/UbiFit)
  SOC := ipq5000
  DEVICE_VENDOR := {vendor}
  DEVICE_MODEL := {model}
  BLOCKSIZE := 128k
  PAGESIZE := 2048
  DEVICE_DTS_CONFIG := config@mp02.1
  # R410：照上游 image/Makefile 的 h3c_nx30_hw_d 同款形态（IMAGES 含 sysupgrade.bin），
  #   让编译树真出 sysupgrade-tar 容器；旧 IMAGES := nand-factory.ubi release.json 无原生
  #   sysupgrade，出货脚本只能复制 factory UBI 卷贴成 -SYS.bin（假系统升级包，R410 已禁）。
  IMAGES := nand-factory.ubi sysupgrade.bin
  IMAGE/nand-factory.ubi := append-ubi
  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata
  DEVICE_PACKAGES := \\
\tath11k-firmware-ipq5018 \\
\tath11k-firmware-qcn6122
endef
TARGET_DEVICES += {dev}
'''

NATIVE = 'cmcc_rax3000q'   # 上游原生设备（本仓不注入，只归一 IMAGES）
SYSIMG_LINE = '  IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata'

def normalize_native_sysupgrade(lines):
    """R411：让上游原生 cmcc_rax3000q 也真出 sysupgrade.bin（幂等、只动该 define 块内）。

    上游 cmcc_rax3000q 的 IMAGES 是 `nand-factory.ubi release.json`，无系统升级镜像；
    出货脚本 R410 起禁止复制 factory UBI 卷贴成 -SYS.bin，缺件即判红。
    这里在编译前把它的 IMAGES 追加 sysupgrade.bin，并补与上游 h3c_nx30_hw_d
    同款的 IMAGE/sysupgrade.bin 定义（sysupgrade-tar 容器，不是 UBI 卷）。
    """
    start = next((i for i,l in enumerate(lines) if l.strip() == 'define Device/' + NATIVE), None)
    if start is None:
        fail('上游 image/Makefile 缺 define Device/%s（结构漂移，无法归一 SYS 镜像）' % NATIVE)
    end = next((i for i in range(start+1,len(lines)) if lines[i].strip() == 'endef'), None)
    if end is None: fail('define Device/%s 缺 endef' % NATIVE)
    blk = lines[start:end+1]
    imgs = next((i for i,l in enumerate(blk) if l.strip().startswith('IMAGES :=')), None)
    if imgs is None: fail('define Device/%s 缺 IMAGES 行（上游结构漂移）' % NATIVE)
    if 'sysupgrade.bin' not in blk[imgs]:
        blk[imgs] = blk[imgs].rstrip() + ' sysupgrade.bin'
    if not any(l.strip().startswith('IMAGE/sysupgrade.bin') for l in blk):
        anchor = next((i for i,l in enumerate(blk) if l.strip().startswith('IMAGE/release.json')), imgs)
        blk.insert(anchor+1, SYSIMG_LINE)
    out = lines[:start] + blk + lines[end+1:]
    print('[devices] ✅ R411 归一 %s: IMAGES 含 sysupgrade.bin + sysupgrade-tar 定义（与上游 h3c_* 同款）' % NATIVE)
    return out

def strip_injected(lines):
    """剥离任何历史注入块（含 R231 误追加到 BuildImage 之后的），便于幂等重插。"""
    out, i, n = [], 0, len(lines)
    while i < n:
        if lines[i].startswith(MARKER):
            j = i
            while j < n and not any(lines[j].strip() == 'TARGET_DEVICES += ' + d for d in DEVICES):
                j += 1
            if j >= n:
                fail('image/Makefile 存在残缺的 R231 注入块（缺 TARGET_DEVICES 行）')
            i = j + 1
            continue
        out.append(lines[i]); i += 1
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('tree', help='编译树根(openwrt/)')
    ap.add_argument('--check', action='store_true')
    a = ap.parse_args()
    tree = pathlib.Path(a.tree)
    mk = tree / 'target/linux/ipq50xx/image/Makefile'
    if not mk.is_file(): fail('编译树缺 image/Makefile: ' + str(mk))
    txt = mk.read_text('utf8')
    # 结构护栏：Device/Default 的 DEVICE_DTS 规则 / BuildImage 锚点不能变
    if 'DEVICE_DTS = $$(SOC)-$(lastword $(subst _, ,$(1)))' not in txt:
        fail('上游 image/Makefile 的 DEVICE_DTS 生成规则已变，需重新核对本仓 DTS 命名口径')
    if 'define Device/cmcc_rax3000q' not in txt:
        fail('上游 image/Makefile 缺 cmcc_rax3000q 定义，树结构漂移')
    lines = normalize_native_sysupgrade(strip_injected(txt.splitlines()))
    idx = next((i for i, l in enumerate(lines) if l.strip() == ANCHOR), None)
    if idx is None:
        fail('上游 image/Makefile 缺 BuildImage 锚点 `$(eval $(call BuildImage))`，无法安全注入（结构漂移）')
    # 幂等：去掉上一轮注入留下的、紧邻锚点前的空白行（否则每跑一次多一行）
    j = idx
    while j > 0 and lines[j-1].strip() == '':
        j -= 1
    lines = lines[:j] + lines[idx:]
    idx = j
    add_lines = []
    for dev, (vendor, model, dts) in DEVICES.items():
        add_lines += block(dev, vendor, model).strip('\n').split('\n')
        print('[devices] ✅ 注入 %s (DEVICE_DTS=ipq5000-%s, model=%s, 位于 BuildImage 之前)' %
              (dev, dev.split('_')[-1], model))
    new_lines = lines[:idx] + [''] + add_lines + [''] + lines[idx:]
    out = '\n'.join(new_lines) + '\n'
    if not a.check:
        mk.write_text(out, 'utf8')
    # 核验：设备定义与 TARGET_DEVICES 行都必须严格在 BuildImage 之前
    oi = next((i for i, l in enumerate(new_lines) if l.strip() == ANCHOR), None)
    for dev, (vendor, model, dts) in DEVICES.items():
        di = next((i for i, l in enumerate(new_lines) if l.strip() == 'define Device/' + dev), None)
        ti = next((i for i, l in enumerate(new_lines) if l.strip() == 'TARGET_DEVICES += ' + dev), None)
        if di is None or ti is None or oi is None or not (di < ti < oi):
            fail('%s 注入位置无效：define=%s / TARGET_DEVICES=%s / BuildImage=%s（必须在锚点之前）' %
                 (dev, di, ti, oi))
        dtsp = tree / 'target/linux/ipq50xx/dts' / dts
        if not dtsp.is_file():
            print('::notice::[devices] %s 的 DTS 尚未落位（stage-local-board-assets.py 会在编译期兜底）' % dev)
    # BuildImage 展开时的设备清单（GNU make 在读到该行时立即展开）
    seen = [l.strip().removeprefix('TARGET_DEVICES += ') for l in new_lines[:oi]
            if l.strip().startswith('TARGET_DEVICES += ')]
    print('[devices] ✅ BuildImage 展开前 TARGET_DEVICES(%d): %s' % (len(seen), ' '.join(seen)))
    n = sum(1 for dev in DEVICES if 'define Device/' + dev in out)
    print('[devices] ✅ 本仓 %d/2 机型已实例化（不再 defconfig 回落 / 不再无 factory 产物）' % n)

if __name__ == '__main__':
    sys.exit(main())
