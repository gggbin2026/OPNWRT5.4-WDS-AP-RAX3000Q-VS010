#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R83 · 上游 1ccf836 修复保住 + 三机型板级体检（只读，不改动任何源码）。

用法（GitHub Actions，Assemble .config 里 cwd=openwrt）：
    python3 "$GITHUB_WORKSPACE/nwrt/scripts/check-upstream-fixes.py" .
用法（本地核验）：
    python3 check-upstream-fixes.py /path/to/upstream-tree

硬失败 = 上游修复被回退 / 三机型板级缺项 / NSS 红线被改；
warning（不拦编译）= MR3000D-CI 暂无专用 BDF 实体文件、无实机测试。
"""
import pathlib, re, sys

NL = chr(10)
tree = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.').resolve()
fails, warns, oks = [], [], []


def ck(cond, msg):
    (oks if cond else fails).append(msg)
    print(('  PASS  ' if cond else '  FAIL  ') + msg, flush=True)


def rd(rel):
    p = tree / rel
    return p.read_text(encoding='utf-8', errors='replace') if p.is_file() else ''


CAL = 'target/linux/qualcommax/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata'
WIFI_MK = 'package/firmware/ipq-wifi/Makefile'
BDF_DIR = 'target/linux/qualcommax'  # 占位，BDF 实文件在 package/firmware/ipq-wifi/files/
NET = 'target/linux/qualcommax/ipq50xx/base-files/etc/board.d/02_network'
UPG = 'target/linux/qualcommax/ipq50xx/base-files/lib/upgrade/platform.sh'
IMG = 'target/linux/qualcommax/image/ipq50xx.mk'
H3C = '.github/ci/ipq50xx/h3c.config'

DEVICES = {
    'VS010':       ('cucc,vs010',      'cucc_vs010'),
    'RAX3000Q':    ('cmcc,rax3000q',   'cmcc_rax3000q'),
    'MR3000D-CI':  ('cmcc,mr3000d-ci', 'cmcc_mr3000d-ci'),
}

print('=== R83 · 上游修复 / 三机型板级体检 ===', flush=True)
print('  树:', tree, flush=True)

# ① 上游 1ccf836 的关键修复：RAX3000Q caldata 不再改写 MAC
#    旧版 ath11k_patch_mac 改写 0x0e-0x13（属 RF 表）→ Q6 固件 phyrf_reset.c
#    assert → wmi unified ready -110 → 双射频起不来。上游最新提交已改 raw extract。
cal = rd(CAL)
ck(bool(cal), 'caldata 脚本存在（11-ath11k-caldata）')
seg = ''
m = re.search(r'cmcc,rax3000q\)(.*?);;', cal, re.S)
if m:
    seg = m.group(1)
    # 上游注释里写了 "the bytes ath11k_patch_mac rewrites..."，只看非注释的实指令
    code = NL.join(x for x in seg.splitlines() if not x.lstrip().startswith('#'))
    ck('ath11k_patch_mac' not in code and 'ath11k_set_macflag' not in code,
       '🔴 上游修复在位：RAX3000Q caldata 保持 raw extract（1ccf836，防 wmi -110）')
    ck('caldata_extract "0:art" 0x1000 0x20000' in code,
       'RAX3000Q caldata 仍取 ART 0x1000/0x20000（未被改偏移）')
else:
    ck(False, 'RAX3000Q caldata 分支存在')

# ② 三机型 caldata / 网口 / 升级平台 / image.mk / h3c.config 全在位
for name, (compat, dev) in DEVICES.items():
    ck(compat + ')' in cal, name + ' · caldata 分支在位')
    ck(compat in rd(NET), name + ' · 02_network 网口定义在位')
    ck(compat in rd(UPG) or dev in rd(UPG), name + ' · platform.sh 升级分支在位')
    ck('define Device/' + dev in rd(IMG), name + ' · image.mk Device 定义在位')
    ck('DEVICE_' + dev + '=y' in rd(H3C), name + ' · h3c.config 机型开关在位')

# ③ ipq-wifi BDF：Makefile 名单 + 实体文件
mk = rd(WIFI_MK)
for name, (_, dev) in DEVICES.items():
    ck(dev in mk, name + ' · ipq-wifi ALLWIFIBOARDS 列了 ' + dev)
bdf_dir = tree / 'package/firmware/ipq-wifi/files'
for name, (_, dev) in DEVICES.items():
    have = [(bdf_dir / ('board-' + dev + ext)).is_file() for ext in ('.ipq5018', '.qcn6122')]
    if name == 'MR3000D-CI':
        if not all(have):
            warns.append(name + ' · 专用 BDF 实体文件缺失（board-' + dev + '.{ipq5018,qcn6122}）')
            print('  WARN  ' + warns[-1] + '：ipq-wifi 包为空包，射频能否 probe 未实机验证', flush=True)
        else:
            ck(True, name + ' · 专用 BDF 实体文件齐（2 份）')
    else:
        ck(all(have), name + ' · 专用 BDF 实体文件齐（2 份）')

# ④ MR3000D-CI 同类风险提示（不拦编译，如实标红进文档）
m3 = re.search(r'cmcc,mr3000d-ci\)(.*?);;', cal, re.S)
if m3 and 'ath11k_patch_mac' in m3.group(1):
    warns.append('MR3000D-CI caldata 仍用 ath11k_patch_mac（与 RAX3000Q 已修的 -110 同类风险）')
    print('  WARN  ' + warns[-1] + '：实机若出现 wmi unified ready -110，见刷机与验收.md 可选热修', flush=True)

# ⑤ NSS 12.2-156 + LOW 红线（256MB 不死机口径）
h3c = rd(H3C)
ck('CONFIG_NSS_FIRMWARE_VERSION_12_2=y' in h3c, '🔴 NSS 固件 12.2-156（非 12.5，防 OOM）')
ck('CONFIG_NSS_MEM_PROFILE_LOW=y' in h3c, '🔴 NSS 内存档 LOW（256MB 红线）')
ecc = [p.name for p in (tree / 'target/linux/qualcommax/patches-6.18').glob('*qpic-snand*')] \
    if (tree / 'target/linux/qualcommax/patches-6.18').is_dir() else []
ck(len(ecc) >= 2, 'QPIC SPI-NAND ECC 补丁在位（%d 个）' % len(ecc))

# ⑥ 主线 1ccf836 三机型 DTS 都带 NSS DTSi（旧 board/cucc-vs010 分支反而没有）
for name in ('ipq5018-cucc-vs010.dts', 'ipq5018-rax3000q.dts', 'ipq5018-mr3000d-ci.dts'):
    s = rd('target/linux/qualcommax/dts/' + name)
    ck('ipq5018-nss.dtsi' in s, name + ' · 主线 NSS DTSi 在位（1ccf836）')

print()
print('RESULT: PASS %d / FAIL %d / WARN %d' % (len(oks), len(fails), len(warns)), flush=True)
if warns:
    print('WARN 明细（不拦编译，已标红进刷机与验收.md）:', flush=True)
    for w in warns: print('  - ' + w, flush=True)
if fails:
    print('FAIL 明细:', flush=True)
    for f in fails: print('  - ' + f, flush=True)
    sys.exit(1)
sys.exit(0)
