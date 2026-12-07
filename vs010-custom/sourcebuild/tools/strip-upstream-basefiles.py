#!/usr/bin/env python3
"""VS010-5.4 r29.65q · 编译期净化直系上游的 H3C 板专用 base-files。

背景：kkstone @ e1ea5628 的 target/linux/ipq50xx/base-files/ 是空的；
直系上游 R1 @ ec46e0e 有 33 个文件 —— 3 个 init.d、9 个 uci-defaults、
2 个 etc/config、11-ath11k-caldata、bridge-accel sysctl、firewall、
luci-language / package-mirror 等。切源后它们会全进固件，导致：
  · 配置重复（99-rt3000-wifi / 98-rt3000-lan-default 与 99-vs010-zfinalize 抢 uci）
  · 常驻守护（ath11k-recovery / rt3000-accel / uboot_env）破坏「单 vs010-tick」
  · IPv6 / bridge-nf（96-...-icmpv6 / 12-...-bridge-accel.conf）踩 NSS 红线
  · 上游 caldata 与我们的 12-vs010-caldata 双份分派

本脚本只保留三机型编译/启动必需的白名单，其余删除；幂等、可 dry-run、
永远 exit 0（净化失败只 warning，绝不判红编译）。

用法（cwd=openwrt 源码树）：
  strip-upstream-basefiles.py --apply target/linux/ipq50xx/base-files
  strip-upstream-basefiles.py        target/linux/ipq50xx/base-files   # dry-run
"""
import sys,pathlib

# 白名单：三机型都需要的板级检测 / 升级框架，不写 uci、不常驻、不重复分派 caldata
KEEP = {
 'etc/board.d/01_leds',            # LED 板级检测（运行期由 vs010-led-apply 接管 trigger）
 'etc/board.d/02_macaddr',         # MAC 初始化
 'etc/board.d/02_network',         # 注入锚点 cmcc,rax3000q)；VS010/3000D-CI 已补 case
 'etc/hotplug.d/firmware/10-ath11k-board_id',  # 只设 board_id，不生成 caldata 文件
 'lib/preinit/01_sysinfo',         # sysinfo / board_name，LuCI 依赖
 'lib/upgrade/platform.sh',        # sysupgrade 平台框架（刷机路径必需）
}
# 明确要删的（用于报告分类；不在 KEEP 的一律删）
DROP_GROUPS = {
 'uci-defaults（与 99-vs010-zfinalize 重复/抢配置）': 'etc/uci-defaults/',
 'init.d 常驻守护（破坏单 tick）': 'etc/init.d/',
 'etc/config 模板（我们的 63 项 files 注入）': 'etc/config/',
 'caldata 重复分派 / wifi hotplug': 'etc/hotplug.d/',
 'sysctl / bridge-nf 踩红线': 'etc/sysctl.d/',
 'rt3000 私有库 / 升级脚本': 'lib/rt3000/',
 'H3C/小米专用升级脚本': 'lib/upgrade/',
 'rt3000 状态脚本': 'usr/libexec/',
 'bridge.fw': 'etc/rt3000-bridge.fw',
}
# lib/upgrade/platform.sh 在 KEEP 里，需从分组删除里豁免

def main():
    apply='--apply' in sys.argv
    args=[a for a in sys.argv[1:] if a!='--apply']
    root=pathlib.Path(args[0] if args else 'target/linux/ipq50xx/base-files')
    if not root.is_dir():
        print(f'[purge] ℹ {root} 不存在（kkstone 回退档），无需净化'); return 0
    files=sorted(p for p in root.rglob('*') if p.is_file())
    rels=[str(p.relative_to(root)) for p in files]
    drop=[p for p in files if str(p.relative_to(root)) not in KEEP]
    keep=[p for p in files if str(p.relative_to(root)) in KEEP]
    print(f'[purge] 上游 base-files 共 {len(files)} 文件 / 保留 {len(keep)} / 删除 {len(drop)}'
          +('' if apply else '（dry-run）'))
    for p in keep: print(f'  KEEP  {p.relative_to(root)}')
    for p in drop: print(f'  DROP  {p.relative_to(root)}')
    if apply:
        for p in drop: p.unlink()
        # 清掉空目录（不影响留档）
        for d in sorted((q for q in root.rglob('*') if q.is_dir()),
                        key=lambda x: -len(x.parts)):
            try: d.rmdir()
            except OSError: pass
        print('::notice::[purge] 直系上游 H3C 板专用 base-files 已净化；'
              '配置唯一来源 = 63 项 files + 99-vs010-zfinalize，常驻唯一 = vs010-tick')
    return 0

if __name__=='__main__': sys.exit(main())
