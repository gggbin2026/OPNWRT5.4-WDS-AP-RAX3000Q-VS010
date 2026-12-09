#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R104-hotfix1 · 产物级全量回读（make 前验 openwrt/files/，make 后验解包 squashfs）。
   用法: verify-rootfs.py <root> <ap|wds> <src|image>
   任何一项不成立 → ::error:: + exit 1（编译成功也绝不发半残固件）。
"""
import sys, pathlib, os

REV='VS010-6.18-R104'
root=pathlib.Path(sys.argv[1]); P=sys.argv[2]; mode=sys.argv[3]
assert P in ('ap','wds') and mode in ('src','image'), 'usage: verify-rootfs.py ROOT ap|wds src|image'
bad=[]; n=0
def f(rel, note=''):
    global n; n+=1
    p=root/rel
    if not p.is_file() or p.stat().st_size==0:
        bad.append(f'文件缺/空 {rel} {note}')
def t(rel, needle, note=''):
    global n; n+=1
    p=root/rel
    if not p.is_file() or needle not in p.read_text(errors='replace'):
        bad.append(f'{rel} 缺字面串 {needle!r} {note}')
def no(rel, needle, note=''):
    global n; n+=1
    p=root/rel
    if p.is_file() and needle in p.read_text(errors='replace'):
        bad.append(f'{rel} 不该含 {needle!r} {note}')
def eq(rel, val):
    global n; n+=1
    p=root/rel
    if not p.is_file() or p.read_text(errors='replace').strip()!=val:
        bad.append(f'{rel} != {val!r}')

# ── ① 版本标记：证明本次补丁真进了镜像（R99 翻车就栽在这）──
eq('etc/nwrt/patch-rev', REV)
# ── ①-bis hotfix2 · 编译成功后的免责声明（src + image 双回读，证明真进镜像）──
f('etc/nwrt/DISCLAIMER.txt', '编译成功声明文件')
t('etc/nwrt/DISCLAIMER.txt', '没有用于商业行为')
t('etc/nwrt/DISCLAIMER.txt', '没有侵权的意思表示')
# ── ② 固件身份 / 开机默认 AP 或 WDS 界面 ──
eq('etc/nwrt/profile', P)
eq('etc/nwrt/cfg-rev', '4')
t('www/index.html', f'content="{P}"', '编译期烤死的 profile meta（CGI 挂了也对）')
t('www/index.html', 'nwrt-profile')
t('www/index.html', 'R103-UBNT')
t('www/index.html', 'class="side"')
t('www/index.html', 'f-ht24', 'AP 界面 2.4G 频宽')
no('www/index.html', '倚频'); no('www/index.html', '&#x5032;')
t('www/cgi-bin/nwrt-state', 'lan_ip_src', 'AP 实际管理地址回读')
t('www/cgi-bin/nwrt-state', 'profile_src')
# ── ③ 界面 / 主题 / 根入口 ──
for c in ('cascade.css','ubnt-dark.css','r96-dark.css','login.css','main.css','nwrt-traffic.js'):
    f('www/luci-static/ubnt/'+c)
t('etc/config/uhttpd', "'index.html'", 'IP 根入口')
t('etc/config/luci', '/luci-static/ubnt')
f('usr/lib/lua/luci/controller/admin/nwrt.lua')
f('usr/lib/lua/luci/view/admin_nwrt/setup.htm', '本模式设置页')
t('usr/lib/lua/luci/view/admin_nwrt/setup.htm', f'data-profile="{P}"')
f('usr/lib/lua/luci/view/admin_nwrt/status.htm')
f('usr/lib/lua/luci/view/admin_nwrt/overview.htm')
t('usr/lib/lua/luci/view/admin_nwrt/setup.htm', 'class="nw-nav"')
t('etc/init.d/luci-fix', '/rom/www/luci-static/ubnt')
f('etc/init.d/nwrt-entry-guard')
# ── ④ 静态无线出厂基线（不再靠开机动作层生成）──
f('etc/config/wireless')
for s in ("option htmode 'HE160'", "option txpower '28'", "option channel 'auto'",
          "option band '5g'", "option band '2g'", "option country 'CN'"):
    t('etc/config/wireless', s)
no('etc/config/wireless', "option ssid 'OpenWrt'")
if P=='ap':
    t('etc/config/wireless', "option ssid 'AP-WIFI'")
    t('etc/config/wireless', "option htmode 'HE40'", '2.4G HE40')
    no('etc/config/wireless', "option ssid 'WDS-Z'")
else:
    t('etc/config/wireless', "option ssid 'WDS-Z'")
    t('etc/config/wireless', "option wds '1'")
    # WDS 的 2.4G iface 保留 AP-WIFI 作占位但 disabled=1，不能按 SSID 字面禁
    t('etc/config/wireless', "option disabled '1'")
# ── ⑤ user.cfg 出厂值 ──
for s in ('txpower=28','ch5g=auto','htmode=HE160','ht24=HE40','ch24g=auto','wmm=1'):
    t('etc/nwrt/user.cfg', s)
if P=='ap':
    t('etc/nwrt/user.cfg','lan_proto=dhcp'); t('etc/nwrt/user.cfg','ssid5=AP-WIFI')
else:
    t('etc/nwrt/user.cfg','lan_proto=static'); t('etc/nwrt/user.cfg','ssid5=WDS-Z')
# ── ⑥ 有线 / 纯二层桥 / 不委派 IPv6 ──
for s in ("option delegate '0'", "option stp '0'", "option igmp_snooping '0'", "option ipv6 '0'"):
    t('etc/config/network', s)
if P=='ap':
    t('etc/config/network', "option proto 'dhcp'")
    no('etc/config/network', "option ipaddr '172.10.10.241'", 'AP 无固定 IP')
    t('etc/config/network', "option defaultroute '0'")
else:
    t('etc/config/network', "option proto 'static'")
    t('etc/config/network', "option ipaddr '172.10.10.241'")
# ── ⑦ 本机 DHCP 服务端恒关（AP 明确要求）──
for s in ("option ignore '1'", "option dhcpv6 'disabled'", "option ra 'disabled'", "option ndp 'disabled'"):
    t('etc/config/dhcp', s)
t('etc/uci-defaults/99-nwrt-firstboot','dnsmasq')
t('etc/uci-defaults/99-nwrt-firstboot','odhcpd')
t('etc/uci-defaults/99-nwrt-firstboot','disable')
t('etc/init.d/nwrt-entry-guard','dnsmasq')
t('etc/init.d/nwrt-entry-guard','disable')
t('usr/sbin/nwrt-apply-config',"dhcp.lan.ignore='1'")
# ── ⑧ AP：无上级 DHCP 时默认有 172.10.10.241（即时回落，不写 UCI）──
f('usr/sbin/nwrt-ap-fallback'); f('etc/init.d/nwrt-ap-fallback')
f('etc/hotplug.d/iface/89-nwrt-ap-fallback'); f('etc/hotplug.d/iface/90-nwrt-devname')
f('usr/sbin/nwrt-devname')
# 🔴 R104-hotfix2 回归：这里原写成 'R104-hotfix1 开机即时回落'，但源文件
#    usr/sbin/nwrt-ap-fallback 的日志字面串一直是 'R103 开机即时回落'，
#    ci-gate.sh 的门禁断言、init.d 注释也都是 R103；清单 D4 只要求「开机即时
#    回落、不写 UCI」，并未要求版本标签。该错字让 src/ap 144 项里唯一 1 项
#    假 FAIL、6 个 job 全在「合并 rootfs」停编。改为与源文件/门禁一致。
for s in ('FBIP=172.10.10.241','FBMASK=22','has_real_ipv4','R103 开机即时回落'):
    t('usr/sbin/nwrt-ap-fallback', s)
t('etc/hotplug.d/iface/89-nwrt-ap-fallback','172.10.10.241/22')
# ── ⑨ LED：WiFi 有数据 → 黄绿交替 ──
for s in ('LED_TRAFFIC_MODE=alternate','LED_GREEN_PS=0,1','LED_AMBER_PS=1,1','LED_COLOR=green',
          'LED_TRAFFIC_HOLD=3','LED_TRAFFIC_SCAN_EVERY=5','LED_TRAFFIC_BUSY=0.2'):
    t('etc/nwrt/led.conf', s)
t('etc/init.d/nwrt-led-color','"$MODE" = alternate')
t('etc/init.d/nwrt-led-color','phy*-ap*')
t('etc/init.d/nwrt-led-color','NWRT_LED_SCAN_EVERY')
t('etc/init.d/nwrt-led-color','NWRT_LED_HOLD')
# R104-hotfix1 用户点名：WiFi 有数据 → 绿↔红黄闪烁 / 无数据绿常亮
for s in ('rescan','THROTTLE','rx_packets','tx_packets','NWRT_LED_HOLD','NWRT_LED_SCAN_EVERY',
          'WiFi 有数据','绿常亮'):
    t('usr/sbin/nwrt-led-traffic', s)
t('etc/config/system',"config led 'nwrt_traffic'")
t('etc/config/system',"config led 'nwrt_green'")
t('etc/config/system',"config led 'nwrt_traffic'")
t('etc/config/system',"option zonename 'Asia/Shanghai'")
t('etc/config/system',"option enabled '1'")
# ── ⑩ 开机动作层：14 条有效 rc.d 链接（R99 实机只有 8 条全断）──
LINKS=['S02nwrt-time','S18luci-fix','S19nwrt-passwd','S21bridge-netfix','S22l2-guard',
       'S23nwrt-wifi-bringup','S23no-firewall','S24nwrt-mode','S25nwrt-mem-tune',
       'S26nwrt-longrun','S28nwrt-ap-fallback','S97nwrt-led','S98nwrt-led-color',
       'S99nwrt-entry-guard']
for l in LINKS:
    global_ok=False
    p=root/'etc/rc.d'/l
    n+=1
    if not os.path.lexists(str(p)) or not p.exists():
        bad.append(f'etc/rc.d/{l} 缺失或断链')
for s in ('nwrt-time','luci-fix','nwrt-passwd','bridge-netfix','l2-guard','nwrt-wifi-bringup',
          'no-firewall','nwrt-mode','nwrt-mem-tune','nwrt-longrun','nwrt-ap-fallback',
          'nwrt-led','nwrt-led-color','nwrt-entry-guard'):
    f('etc/init.d/'+s)
t('etc/init.d/nwrt-mode','nwrt-apply-mode boot')
t('usr/sbin/nwrt-apply-mode','wifi up')
t('usr/sbin/nwrt-apply-mode','cfg ch5g')
t('etc/hotplug.d/ieee80211/20-nss-wifi-netifd','nwrt-apply-mode')
f('etc/uci-defaults/99-nwrt-firstboot')
f('etc/sysupgrade.conf')
# ── ⑪ 出厂密码 / 长稳 / 自检 ──
f('usr/sbin/nwrt-factory-check'); f('usr/sbin/nwrt-entry-check')
f('usr/sbin/nwrt-boot-check'); f('etc/nwrt/log.sh'); f('etc/nwrt/log-level')
f('etc/sysctl.d/99-nwrt-no-ipv6.conf')
f('etc/banner'); f('etc/config/aurora'); f('etc/shadow') if (root/'etc/shadow').exists() else None
# ── ⑫ R104-hotfix5 · 默认 admin 密码安全提示（用户点名，三处都要在）──
f('usr/sbin/nwrt-passwd-notice', '默认密码检测/提示脚本')
for s in ('DEFHASH=', '--check', 'WARN 当前仍是出厂默认密码', '/etc/nwrt/passwd-notice'):
    t('usr/sbin/nwrt-passwd-notice', s)
t('etc/init.d/nwrt-passwd', 'nwrt-passwd-notice', 'S19 开机链路接线')
t('etc/banner', '请立即修改', 'SSH/TTYD/串口静态兜底')
t('www/cgi-bin/nwrt-state', 'passwd_default', 'CGI 实时判定')
t('www/index.html', 'passwd-warn')
t('www/index.html', '前往「系统 → 管理权」修改密码')
t('usr/lib/lua/luci/view/admin_nwrt/overview.htm', 'nwrt-passwd-notice')
t('usr/sbin/nwrt-logs', '请立即修改密码')

if bad:
    for b in bad: print('::error::R104-hotfix2 产物回读 FAIL：'+b)
    print(f'[verify-rootfs] {mode}/{P}: {len(bad)} 项 FAIL / 共 {n} 项')
    sys.exit(1)
print(f'[verify-rootfs] ✅ R104-hotfix2 {mode}/{P}: {n}/{n} PASS（版本 / 身份 / 免责声明 / 界面 / 无线 / 有线 / 241 / DHCP关 / LED / rc.d）')
