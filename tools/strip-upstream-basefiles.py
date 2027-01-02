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
 'etc/board.d/02_network',         # R248 编译期网口映射注入锚点（补 cucc,vs010 / cmcc,mr3000d-ci）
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
        rc = inject_network_cases(root)
        if rc: return rc
        print('::notice::[purge] 直系上游 H3C 板专用 base-files 已净化；'
              '配置唯一来源 = 63 项 files + 99-vs010-zfinalize，常驻唯一 = vs010-tick')
    return 0

# 🔴 R248 / R261 · 编译期网口映射（R248 修 br-lan 挂错口；R261 按用户口径「所有网口都是 LAN 口」
#   把 lan_if 由 "eth1" 扩成 "eth0 eth1"，config_generate 两口都进 br-lan、wan_if 为空）
#   真值链：上游 R1 的 02_network 只有 cmcc,rax3000q) / h3c,* / xiaomi,* / redmi,* case，
#   没有 cucc,vs010 与 cmcc,mr3000d-ci → config_generate 生成 lan=eth0 + wan=eth1；
#   实机 TTL：eth0 NO-CARRIER、eth1 UP LOWER_UP（网线在外挂 QCA8337 侧），
#   本仓 DTS 注释「MAC1 ---SGMII---> QCA8337 SerDes」，主题仓老快照 D8「WAN+LAN 全进唯一 br-lan」。
#   R261 设 lan_if="eth0 eth1"，不 ucidef_add_switch（交换口由 DTS ess-switch / ssdk 管理，避免双写者），
#   不写 /etc/config/network（编译期按模式固化配置（运行期不切换、不回灌）红线不变），幂等、结构漂移判红。
NET_CASES = ('cucc,vs010', 'cmcc,mr3000d-ci')
NET_ANCHOR = '\t\tcmcc,rax3000q)'
# R262 · 「所有机型都是 LAN 口，不要 WAN」：把上游 02_network 里所有 wan 声明归一成 lan。
#   ucidef_add_switch 的 "<port>:wan" → "<port>:lan"；ucidef_set_interfaces_lan_wan "A" "B"
#   → ucidef_set_interface_lan "A B"（config_generate 空格分词两口都进 br-lan、wan_if 为空）。
#   不动 ucidef_add_switch 调用本身（交换口仍由 DTS ess-switch / ssdk 管，避免双写者）。
def normalize_lan_only(t):
    import re
    t = re.sub(r'("[^"\n]*:)wan(")', r'\1lan\2', t)
    t = re.sub(r'ucidef_set_interfaces_lan_wan\s+"([^"]+)"\s+"([^"]+)"',
               lambda m: 'ucidef_set_interface_lan "%s %s"' % (m.group(1), m.group(2)), t)
    return t
def net_inject_text(t):
    t = normalize_lan_only(t)
    add = []
    for b in NET_CASES:
        if b + ')' in t: continue
        add.append('\t\t%s)\n\t\t\tucidef_set_interface_lan "eth0 eth1"\n\t\t\t;;\n' % b)
    if add: t = t.replace(NET_ANCHOR, ''.join(add) + NET_ANCHOR, 1)
    return t
def inject_network_cases(root):
    q = root / 'etc/board.d/02_network'
    if not q.is_file():
        print('::notice::[purge] 02_network 不存在（上游已改址），跳过 R248 网口映射注入'); return 0
    t = q.read_text('utf8')
    if NET_ANCHOR not in t:
        print('::error::[purge] R248 02_network 缺 cmcc,rax3000q) 锚点，结构漂移拒编'); return 1
    out = net_inject_text(t)
    if out != t: q.write_text(out, 'utf8')
    final = q.read_text('utf8')
    for b in NET_CASES:
        if b + ')' not in final:
            print('::error::[purge] R248 注入后缺 %s case' % b); return 1
    if final.count('ucidef_set_interface_lan "eth0 eth1"') != len(NET_CASES):
        print('::error::[purge] R261 lan=eth0 eth1 声明数异常（缺注入或多写）'); return 1
    if net_inject_text(final) != final:
        print('::error::[purge] R248 / R262 网口映射注入不幂等'); return 1
    if ':wan"' in final or 'ucidef_set_interfaces_lan_wan' in final:
        print('::error::[purge] R262 02_network 仍有 wan 声明（所有机型必须是 LAN 口）'); return 1
    print('[purge] ✅ R262 全口 LAN：三机型无 wan_if / 无 :wan 端口；cucc,vs010 + cmcc,mr3000d-ci → ucidef_set_interface_lan "eth0 eth1"（幂等）')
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
