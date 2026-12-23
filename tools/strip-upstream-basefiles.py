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

本脚本只保留三机型编译/启动必需的白名单，其余删除；幂等、可 dry-run。
R245（TTL 实证）：旧口径把 etc/board.d/02_macaddr 留在 KEEP、却把 lib/rt3000/ 整组删掉，
  02_macaddr 第 13 行 `. /lib/rt3000/mac.sh` 在 preinit 被 /bin/board_detect source 时
  报 `can't open '/lib/rt3000/mac.sh'` → board.json 生成链断 → 卡在
  `Press the [f] key ...` 之后（红灯、无 WiFi、IP 不通）。现把 02_macaddr 移出 KEEP，
  并对保留文件做「孤儿 source 守卫」+ 硬断言：任何裸 `. /lib/rt3000/...` 都判红。

用法（cwd=openwrt 源码树）：
  strip-upstream-basefiles.py --apply target/linux/ipq50xx/base-files
  strip-upstream-basefiles.py        target/linux/ipq50xx/base-files   # dry-run
"""
import sys,pathlib

# 白名单：三机型都需要的板级检测 / 升级框架，不写 uci、不常驻、不重复分派 caldata
KEEP = {
 'etc/board.d/01_leds',            # LED 板级检测（运行期由 vs010-led-apply 接管 trigger）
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
 'rt3000 MAC 策略（R245：依赖已删 lib/rt3000/mac.sh，preinit 会 source 失败）': 'etc/board.d/02_macaddr',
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
        rc = guard_orphan_sources(root)
        if rc: return rc
        print('::notice::[purge] 直系上游 H3C 板专用 base-files 已净化；'
              '配置唯一来源 = 63 项 files + 99-vs010-zfinalize，常驻唯一 = vs010-tick')
    return 0

# 🔴 R245 · 孤儿 source 守卫：净化后保留文件不得再 source 已删的 rt3000 私有库。
#   lib/upgrade/platform.sh 在 h3c,nx30-hw-d 分支有 `. /lib/rt3000/fem.sh`（升级框架必需、
#   不能删），条件化成「文件在才 source」；其余裸引用一律判红，绝不静默放过。
ORPHAN = '/lib/rt3000/'
def guard_orphan_sources(root):
    import re
    bad=[]
    for q in sorted(p for p in root.rglob('*') if p.is_file()):
        try: L=q.read_text('utf8').splitlines(True)
        except (UnicodeDecodeError, OSError): continue
        out=[]; fixed=0
        for l in L:
            m=re.match(r'^(\s*)\.\s+(/lib/rt3000/[\w.\-]+\.sh)\s*$', l.rstrip('\n'))
            if m:
                ind, path = m.group(1), m.group(2)
                out.append(f'{ind}[ -f {path} ] && . {path}\n'); fixed+=1
            elif re.search(r'^\s*\.?\s*' + re.escape(ORPHAN), l):
                bad.append('%s: %s'%(q.relative_to(root),l.strip()))
                out.append(l)
            else: out.append(l)
        if fixed:
            q.write_text(''.join(out),'utf8')
            print(f'[purge] R245 孤儿引用条件化 {q.relative_to(root)}: {fixed} 行')
    if bad:
        for x in bad: print(f'::error::[purge] R245 保留文件仍引用已删的 rt3000 私有库: {x}')
        return 1
    print('[purge] ✅ R245 孤儿 source 守卫：保留文件无裸 /lib/rt3000/ 引用（preinit 可正常生成 board.json）')
    return 0

if __name__=='__main__': sys.exit(main())
