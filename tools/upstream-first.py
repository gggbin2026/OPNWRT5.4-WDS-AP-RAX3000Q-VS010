#!/usr/bin/env python3
"""VS010-5.4 r29.65p · 直系上游唯一来源护栏（编译期，永远不直接判红）。

两种模式，cwd = openwrt/ 源码树：
  --check  预检上游树是否具备编译能力；缺项 exit 1（由 workflow 自动回退 kkstone）
  --dedup  上游 r14 树已自带修复补丁时（r29.65x：patch step 再加一层双保险）
           ，把 sourcebuild/patches/ 根目录的
           2 条元补丁改名为 .upstream-present（Apply user patches 的 *.patch glob
           扫不到），避免重复落位被 git apply --check 判红；kkstone 回退时保留注入。

直系上游 = FlyFish-go/H3C-RT3000-Product-R1（Linux 5.4.164 / QSDK 11.5）。
不去别的地方：6.x / 第三方仓库的补丁与板级文件一律不进 patches/ 根目录。
"""
import sys, pathlib, re

# R224: 切树依据只看「编译框架」(board Makefile / image 设备定义 / NSS 驱动)。
#   DTS 与 ipq-wifi BDF 已由本仓 assets 兜底(stage-local-board-assets.py /
#   ensure-fullspeed.sh), 上游有没有、地址变没变都不该触发整树回退 → 降级为软提示。
UPSTREAM_CHECKS = [
    ('target/linux/ipq50xx/Makefile', ['BOARD:=ipq50xx', 'KERNEL_PATCHVER:=5.4',
                                       'd5fcb18e5420670c8734c6a659873e73adab6dac']),
    ('target/linux/ipq50xx/image/Makefile', ['define Device/cmcc_rax3000q']),
    ('package/kernel/qca/qca-nss-drv/Makefile', []),
]
UPSTREAM_SOFT = [
    ('target/linux/ipq50xx/dts/ipq5000-rax3000q.dts', ['model = "CMCC RAX3000Q"']),
    ('package/firmware/ipq-wifi/board-cmcc_rax3000q.ipq5018', []),
    ('package/firmware/ipq-wifi/board-cmcc_rax3000q.qcn6122', []),
]
# 上游 r14 自带 8 条同线修复；前 2 条正是 r29.65o 的元补丁目标
UPSTREAM_FIXES = [
    'target/linux/ipq50xx/patches/717-net-ip_tunnel-check-input-device-before-vxlan-test.patch',
    'package/kernel/mac80211/patches/all-ipq50xx/627-ath11k-nss-skip-deinit-of-torn-down-pdev.patch',
    'package/kernel/mac80211/patches/all-ipq50xx/216-ath11k-dont-enable-bss-color-collision-detection-on-non-transmitting-BSS.patch',
    'target/linux/ipq50xx/patches/431-mtd-h3c-honor-uboot-nand-handoff.patch',
    'target/linux/ipq50xx/patches/430-mtd-hwd-accept-ecc4-spare64-nands.patch',
    'package/network/services/hostapd/patches/371-ap_sta_update_follow_uplink_width.patch',
    'package/network/config/netifd/patches/100-wireless-do-not-force-ap-isolation.patch',
    'package/network/utils/iwinfo/patches/100-nl80211-scan-on-ap-interface.patch',
]

def check(root):
    miss=[]
    for rel, keys in UPSTREAM_CHECKS:
        p=root/rel
        if not p.is_file(): miss.append(rel+' (缺失)'); continue
        if keys:
            s=p.read_text(errors='replace')
            for k in keys:
                if k not in s: miss.append(rel+' 缺 '+k)
    if miss:
        for m in miss: print('::warning::[upstream] 预检不通过 → '+m)
        print('[upstream] 将自动回退 kkstone 基线（编译继续，不判红）')
        return 1
    soft=[]
    for rel, keys in UPSTREAM_SOFT:
        p=root/rel
        if not p.is_file():
            soft.append(rel+' (上游缺/已变址)')
        else:
            s=p.read_text(errors='replace')
            for k in keys:
                if k not in s: soft.append(rel+' 缺 '+k)
    for m in soft:
        print('::warning::[upstream] 板级资产软提示（不切树、不判红）: '+m)
    if soft:
        print('[upstream] ℹ DTS/BDF 由本仓 assets 兜底补位，上游缺失或改地址不影响编译（R224）')
    have=[f for f in UPSTREAM_FIXES if (root/f).is_file()]
    print(f'[upstream] ✅ 直系 5.4 上游树预检通过（r14 自带 {len(have)}/8 条同线修复；板级资产软提示 {len(soft)} 条）')
    return 0

def dedup(root, patches):
    if not patches.is_dir():
        print('[upstream] ℹ 无 patches/ 目录，跳过'); return 0
    n=0
    for f in sorted(patches.glob('VS010-5.4-r14-*.patch')):
        # 元补丁的文件头里写着落位目标
        m=re.search(r'^diff --git a/(\S+) b/\1', f.read_text(errors='replace'), re.M)
        if not m: continue
        if (root/m.group(1)).is_file():
            f.rename(f.with_suffix('.patch.upstream-present'))
            print(f'[upstream] ℹ 上游树已含 {m.group(1)} → 跳过注入 {f.name}')
            n+=1
        else:
            print(f'[upstream] ↳ 上游树未含 {m.group(1)} → 保留注入 {f.name}')
    print(f'[upstream] dedup 完成：跳过 {n} 条（上游优先）')
    return 0

if __name__ == '__main__':
    mode=sys.argv[1] if len(sys.argv)>1 else '--check'
    root=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else '.')
    if mode=='--check': sys.exit(check(root))
    if mode=='--dedup':
        patches=pathlib.Path(sys.argv[3] if len(sys.argv)>3 else 'sourcebuild/patches')
        sys.exit(dedup(root,patches))
    print('用法: upstream-first.py --check|--dedup <openwrt根> [patches目录]'); sys.exit(0)
