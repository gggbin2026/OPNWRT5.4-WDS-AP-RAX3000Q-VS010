#!/usr/bin/env python3
# r29.65an：固化「5.4.164 主线 UBI 不会自动为卷建块设备」这一开机硬前提。
# 上游 target/linux/ipq50xx/config-5.4 实证：L727 CONFIG_MTD_UBI=y / L729 CONFIG_MTD_UBI_BLOCK=y。
# 但主线 drivers/mtd/ubi/block.c L577-580 明确「卷添加时不自动创建」，
# 必须由 cmdline 的 ubi.block=0,1 显式创建 /dev/ubiblock0_1。
# 🔴 仓库里三份 DTS 是 FROZEN54 冻结基线，本工具【绝不改仓库文件】，
#    只在编译期给已注入 openwrt 源码树的 DTS 副本追加参数；幂等、永远 exit 0。
import argparse,pathlib,sys,re
KEEP=('CONFIG_MTD_UBI','CONFIG_MTD_UBI_BLOCK')
def fix_config(p):
    lines=p.read_text(errors='replace').splitlines(); out=[]; seen={k:False for k in KEEP}; changed=0
    rx=re.compile(r'^(?:# )?(CONFIG_MTD_UBI(?:_BLOCK)?)(?: is not set|=y)?$')
    for l in lines:
        m=rx.match(l)
        if m and m.group(1) in KEEP:
            k=m.group(1)
            if l==k+'=y': seen[k]=True; out.append(l); continue
            out.append(k+'=y'); seen[k]=True; changed+=1; continue
        out.append(l)
    for k in KEEP:
        if not seen[k]: out.append(k+'=y'); changed+=1
    if changed: p.write_text('\n'.join(out)+'\n')
    return changed
def patch_dts(d):
    n=0
    for p in sorted(d.glob('ipq5000-*.dts')):
        t=p.read_text(errors='replace')
        if 'ubi.block=0,1' in t: continue
        m=re.search(r'(bootargs-append\s*=\s*"[^"]*?panic=0)(";)',t)
        if not m:
            print('::warning::[ubi-boot] %s 的 bootargs-append 找不到 panic=0 锚点，跳过注入'%p.name)
            continue
        p.write_text(t[:m.end(1)]+' ubi.block=0,1'+t[m.end(1):]); n+=1
    return n
def main():
    ap=argparse.ArgumentParser(); ap.add_argument('--root',default='.'); a=ap.parse_args()
    root=pathlib.Path(a.root); d=root/'target/linux/ipq50xx'
    cfg=sorted(d.glob('config-5.4*')) if d.is_dir() else []
    if not cfg:
        print('::notice::[ubi-boot] 未找到 target/linux/ipq50xx/config-5.4*，跳过内核开关钉死')
    n=sum(fix_config(f) for f in cfg)
    dd=root/'target/linux/ipq50xx/dts'
    nd=patch_dts(dd) if dd.is_dir() else 0
    print('[ubi-boot] ✅ 内核开关 CONFIG_MTD_UBI / CONFIG_MTD_UBI_BLOCK 钉死 =y（%d 个 config，改动 %d 行）'%(len(cfg),n))
    print('[ubi-boot] ✅ 源码树 DTS 副本追加 ubi.block=0,1：%d 份（仓库冻结 DTS 一字未动、二次运行零动作）'%nd)
    return 0
if __name__=='__main__': sys.exit(main())
