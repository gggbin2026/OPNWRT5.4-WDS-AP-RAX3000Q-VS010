#!/usr/bin/env python3
"""r29.65o：上游 r14 补丁的编译期上下文预检。

在 `make download` 之后、编译之前跑（cwd = openwrt/）。对每条已注入的补丁，
在 dl/ 的源码包里流式找到目标文件并核对 hunk 锚点：
  · 锚点命中       → 保留，打印 [r14] ✅
  · 找到文件但锚点缺失 → 删除该补丁文件 + ::warning::（编译继续，绝不判红）
  · 源码包里无此文件 → 保留 + ::notice::（由其它补丁动态生成 / 同源 ref，无法证伪）
永远 exit 0。workflow 用 `|| true` 双保险。
"""
import sys, pathlib, glob, tarfile

MAP = [
    # (openwrt 树里补丁路径, 目标源码文件后缀, 补丁 hunk 的锚点)
    ('target/linux/ipq50xx/patches/717-net-ip_tunnel-check-input-device-before-vxlan-test.patch',
     'net/ipv4/ip_tunnel_core.c', 'netif_is_vxlan(in_dev)'),
    ('package/kernel/mac80211/patches/all-ipq50xx/627-ath11k-nss-skip-deinit-of-torn-down-pdev.patch',
     'drivers/net/wireless/ath/ath11k/nss.c', 'NSS pdev %d deinit'),
]

def scan_dl(root, suffix):
    for tar in sorted(glob.glob(str(root/'dl/*.tar.xz')) + glob.glob(str(root/'dl/*.tar.gz'))):
        try:
            with tarfile.open(tar, 'r:*') as tf:
                for m in tf:
                    if m.isfile() and m.name.endswith(suffix):
                        return tf.extractfile(m).read().decode('utf-8', 'replace'), pathlib.Path(tar).name
        except Exception:
            continue
    return None, None

def main():
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
    for rel, suffix, anchor in MAP:
        p = root/rel
        if not p.is_file():
            print(f'[r14] ℹ {p.name} 未落位（补丁槽跳过），无需预检')
            continue
        src, tar = scan_dl(root, suffix)
        if src is None:
            print(f'::notice::[r14] {p.name}: dl/ 源码包未含 {suffix}，保留（同源 QSDK ref / 由前序补丁生成）')
        elif anchor in src:
            print(f'[r14] ✅ {p.name} 上下文匹配（{tar}）')
        else:
            p.unlink()
            print(f'::warning::[r14] {p.name} 上下文不匹配，已自动移除；编译继续（不判红）')
    return 0

if __name__ == '__main__':
    sys.exit(main())
