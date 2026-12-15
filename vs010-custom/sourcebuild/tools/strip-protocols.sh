#!/bin/sh
# r29.4 编译期物理删除 IPv6 / PPP 拨号协议包；r29.7 起 dnsmasq-full 保留
# r29.26：MUST 追加 luci 元包 / default-settings* —— 见 check-no-protocols.py
#   头部注释的 openwrt/luci collections/luci/Makefile:14-17 实证；不摘会在
#   defconfig 阶段把 5 个协议/主题包 select 回 =y，且装包时依赖必然不满足。
# r29.21：内核 PPPoE 模块放行（ECM 加速的硬依赖，见下方 MUST 注释）
# r29.23：dnsmasq（基础版）必须一并摘掉 —— 见下方 ★ 注释，否则 package/install Error 255
#（AP 界面可选 DHCP 服务端，默认 ignore=1 + init disable，不占运行内存）。
# 由 diy-part2.sh 在 openwrt/ 源码树根调用；用 sh 执行，不依赖执行位。
set -eu
# ★ r29.21：kmod-ppp / kmod-pppoe / kmod-pppox 不再关闭。
#   上游 package/kernel/qca/qca-nss-ecm/Makefile 的 KernelPackage/qca-nss-ecm/Default
#   明确 DEPENDS:=... +kmod-pppoe ...；kmod-qca-nss-ecm-standard 继承它。
#   把内核 PPPoE 模块关掉 = ECM 依赖断裂，defconfig 会取消 ECM，
#   r29.15 的 --repair 又在 defconfig 之后强行写 ECM=y 且不再解析依赖 → make 编到 ECM 必挂。
#   🔴 只放行【内核模块】；用户态 ppp / ppp-mod-pppoe / luci-proto-ppp 仍全关，绝不拨号。
# ★ r29.23：dnsmasq 必须摘掉。OpenWrt 21.02 include/target.mk:45-54 的
#   DEFAULT_PACKAGES.router 第一行就是 dnsmasq；r29.7 把 dnsmasq-full 编回后，
#   旧 MUST 漏了基础版 → make defconfig 拉回 CONFIG_PACKAGE_dnsmasq=y，
#   与 dnsmasq-full 抢 /etc/init.d/dnsmasq 等 9 个文件 → opkg check_data_file_clashes
#   → package/install Error 255（run 46208402675，57 分钟才炸）。
#   dnsmasq-full 是精确 token，不在本清单，不会被误关（AP 可选 DHCP 仍保留）。
# ★ r29.29：luci-lib-fs 必须关（immortalwrt/luci @ openwrt-21.02 的
#   libs/luci-lib-fs/Makefile 写 DEPENDS:=+luci +luci-lib-nixio，硬依赖 luci 元包）。
#   r29.26 关了元包却留着 luci-lib-fs=y → defconfig 把元包拉回、repair 又关掉
#   → 依赖预检在 Download package 1m55s 就拦停（run 46249330356）。
#   它唯一的依赖方 luci-app-filetransfer 早在 r29.5 已关，关掉零连锁。
# ★ r29.29：kmod-pptp 不再关闭。kkstone QSDK 树里 kmod-nf-conntrack 的
#   .packageinfo Depends 含 +kmod-pptp（PPTP conntrack helper 内核模块），
#   与 r29.21 放行的 kmod-ppp/pppoe/pppox 同口径：只是内核模块，不拨号；
#   用户态 ppp / ppp-mod-pppoe / luci-proto-ppp 仍全部 is not set。
MUST="ppp ppp-mod-pppoe luci-proto-ppp ipv6helper luci-proto-ipv6 odhcp6c 6in4 rpcd-mod-rrdns luci-theme-argon dnsmasq luci default-settings default-settings-chn luci-lib-fs"
BEST="firewall ip6tables ip6tables-mod-nat libip6tc kmod-ip6tables kmod-ipt-nat6 kmod-nf-conntrack6 kmod-nf-ipt6 kmod-nf-nat6 kmod-nf-reject6 block-mount luci-app-filetransfer luci-i18n-filetransfer-zh-cn"
NOISE="luci-app-passwall_INCLUDE_ luci-app-ssr-plus_INCLUDE_ luci-app-vssr_INCLUDE_ luci-app-rclone_INCLUDE_ luci-app-diskman_INCLUDE_"
python3 - "$MUST" "$BEST" "$NOISE" <<'PYSTRIP'
import sys,pathlib,re
must,best,noise=sys.argv[1].split(),sys.argv[2].split(),sys.argv[3].split()
alln=set(must+best)
p=pathlib.Path('.config'); L=p.read_text().splitlines(); out=[]; n=0
for l in L:
    m=re.match(r'^(CONFIG_(?:PACKAGE|DEFAULT)_)([\w.\-]+)=y$',l)
    if m and m.group(2) in alln:
        out.append(f'# {m.group(1)}{m.group(2)} is not set'); n+=1; continue
    if m and any(m.group(2).startswith(x) for x in noise):
        out.append(f'# {m.group(1)}{m.group(2)} is not set'); n+=1; continue
    out.append(l)
p.write_text('\n'.join(out)+'\n')
print(f'[strip] .config 关闭 {n} 行（PPP / IPv6 / 反向DNS / 冗余 / 空壳选项）')
# target 默认包集合才是 CONFIG_DEFAULT_* 的真正来源，必须一并摘掉，
# 否则 make defconfig 会把 CONFIG_PACKAGE_ppp 重新拉回 =y。
# ★ r29.15 根因修复：旧版只扫 target/linux，漏了 include/target.mk 里的
#   DEFAULT_PACKAGES.router（OpenWrt 里 ppp / ppp-mod-pppoe 的真正来源），
#   以及 feeds 里 ImmortalWrt 追加的 ipv6helper → make defconfig 全给拉回。
#   现在扫【所有】可能定义 DEFAULT_PACKAGES 的 Makefile / *.mk（限文本、<512KB）。
removed=0
roots=[pathlib.Path(x) for x in ('include','target','package','feeds') if pathlib.Path(x).is_dir()]
cands=[]
for root in roots:
    for f in root.rglob('*'):
        if not f.is_file(): continue
        if f.suffix not in ('','.mk','.in') and f.name not in ('Makefile',): continue
        try:
            if f.stat().st_size>512*1024: continue
            s=f.read_text()
        except (UnicodeDecodeError,OSError): continue
        if 'DEFAULT_PACKAGES' not in s: continue
        cands.append((f,s))
# ★ r29.23：旧 fix() 只处理「含 DEFAULT_PACKAGES 的那一行」，而 OpenWrt 21.02
#   include/target.mk:45-54 是多行续行定义（DEFAULT_PACKAGES.router:=\ 后面每行
#   一个包、以 \ 续行），续行里不含 DEFAULT_PACKAGES 字样 → 全部漏网。
#   现在改成块状态机：命中定义行起，逐行摘 token，直到行尾不再有续行反斜杠。
for f,s in cands:
    def rep(m):
        global removed
        tok=m.group(0)
        if tok.lstrip('+') in alln: removed+=1; return ''
        return tok
    out=[]; in_def=False
    for line in s.splitlines():
        if re.search(r'DEFAULT_PACKAGES(?:\.[A-Za-z0-9_]+)?\s*[:+?]?=',line):
            in_def=True
        if in_def:
            line=re.sub(r'\+?[A-Za-z0-9_.\-]+',rep,line)
            if not line.rstrip().endswith('\\'): in_def=False
        out.append(line)
    ns='\n'.join(out)+'\n'
    if ns!=s: f.write_text(ns)
print(f'[strip] DEFAULT_PACKAGES 扫描 {len(cands)} 个文件（include/target/package/feeds），摘掉 {removed} 个 token')
PYSTRIP
echo "[strip] ✅ 内核 CONFIG_IPV6 / NSS / bridge / netfilter 符号保留（QSDK 编译依赖）；由 sysctl 关死 v6"

# ── r29.5：源码树 uci-defaults 追加「删 WAN 逻辑接口」──
# 只动 UCI，绝不碰 board.d 的 switch/GMAC 寄存器（改错网口全灭）。
# board.d/02_network 由 boot 先执行，99- 前缀保证在其后跑；运行期 scrub() 每次开机再兜底。
UD=package/base-files/files/etc/uci-defaults
if [ -d "$UD" ]; then
  cat > "$UD/99-vs010-no-wan" <<'EOFUCIDEFAULT'
#!/bin/sh
# r29.5 编译期：board.d 生成 LAN/WAN 之后，删掉 WAN 逻辑接口。
# 只动 UCI，不动 switch/GMAC 寄存器；物理 WAN 口仍桥进 LAN。
# 运行期 /etc/init.d/vs010-mode scrub() 每次开机再兜底一次。
[ -f /etc/config/network ] || exit 0
uci -q delete network.wan
uci -q delete network.wan6
uci -q delete dhcp.wan6
uci -q set network.globals.ula_prefix=''
uci -q set network.lan.ipv6='0'
uci -q commit network
uci -q commit dhcp
exit 0
EOFUCIDEFAULT
  chmod 755 "$UD/99-vs010-no-wan" 2>/dev/null || true
  echo "[strip-wan] ✅ 已追加 99-vs010-no-wan（编译期删 WAN/WAN6）"
else
  echo "::notice::[strip-wan] 未找到 $UD，跳过（运行期 scrub() 仍每次开机删 WAN）"
fi

# ── r29.65d：开机配置【前移】到 netifd/hostapd 读配置之前 ──
#   实机四症同一个根：旧版全靠 S99 vs010-mode 改 uci，但 netifd 在 procd
#   阶段（8~9s）就读完 /etc/config/network|wireless 了，而 NSS VIF 护栏又
#   禁止 network/wifi reload → S99 写的 uci 本轮永远不生效，下次开机又被
#   board.d 重生成覆盖。表现：SSID 没改成 WDS-Z / 2.4G 没关 / 出厂 hwmode
#   停在 11ng·11na（LuCI 显示 N）/「设备」页三个 br-lan。uci-defaults（在 10-wifi-detect 之后、
#   netifd 之前、仅首启一次）才是真正注入点，与 99-vs010-no-wan 同一机制。
#   字典序 z 在 no-wan 之后，保证删 WAN 已先执行。
if [ -d "$UD" ]; then
  cat > "$UD/99-vs010-zfinalize" <<'EOFZFINAL'
#!/bin/sh
# r29.65d · 首启归一：只写 UCI，绝不 reload / wifi 命令 / 碰 BDF。
V=$(cat /etc/vs010/variant 2>/dev/null || echo wds)
case "$V" in ap|wds) ;; *) V=wds ;; esac
mkdir -p /etc/vs010
# ① br-lan 去重：config device 里 name=br-lan 的只留一个，其余删除。
#    network.lan 不再自己 type=bridge + ifname='eth0 eth1' 又建一个桥，
#    只引用唯一桥设备 —— 这是 LuCI「设备」页出现三个 br-lan 的直接根因。
KEEP=''
for s in $(uci show network 2>/dev/null | sed -n 's/^network\.\([^.=]*\)=device$/\1/p'); do
  [ "$(uci -q get network.$s.name 2>/dev/null)" = br-lan ] || continue
  if [ -z "$KEEP" ]; then KEEP=$s; else uci -q delete network.$s; fi
done
if [ -n "$KEEP" ]; then
  uci -q set network.$KEEP.type='bridge'
  # ★ r29.65g 四口全通「保证层①」：在 netifd 之前就把两个 GMAC 都写进
  #   唯一桥设备的 ports。DTS switch_wan_bmp=0x02 让端口 1 走 CPU port3 → eth0，
  #   lan_bmp=0x34（端口 2/4/5）走 CPU port6 → eth1；board.d 的 1:wan 是
  #   冻结基线不动，这里用【纯二层桥】把 eth0 一并纳进 br-lan，四个 RJ45 全通。
  #   🔴 用 list ports（netifd / 21.02 config device 的标准形式），不写 option。
  uci -q delete network.$KEEP.ports
  uci -q add_list network.$KEEP.ports='eth0'
  uci -q add_list network.$KEEP.ports='eth1'
  uci -q delete network.lan.type
  uci -q delete network.lan.ifname
  uci -q set network.lan.device='br-lan'
fi
uci -q set network.lan.stp='0'
uci -q set network.lan.igmp_snooping='0'
uci -q commit network
# ② 无线出厂归一。QSDK 私有 11axa + HT160 = Wi-Fi 6 HE160 160MHz；
#    🔴 绝不写 HE160（qcawifi.sh 不认，5G 起不来）。
# ★ r29.65h 认账：LuCI 里显示「N / 20·40MHz」不是显示层问题，是 uci 里
#    hwmode 真的还是 wifi-detect 出厂的 11ng/11na + HT20/HT40 ——
#    本仓库不带 /etc/config/wireless，旧归一被 `[ -f ... ]` 整段跳过，
#    apply_radio() 又只写 htmode、从不写 hwmode，还受 applied stamp 保护。
#    这里改成「缺文件先 wifi config 生成，再归一」，在 netifd 之前落地。
if [ ! -f /etc/config/wireless ]; then
  wifi config >/dev/null 2>&1 || true
fi
if [ -f /etc/config/wireless ]; then
  D5=''; D2=''
  for r in $(uci show wireless 2>/dev/null | sed -n 's/^wireless\.\([^.=]*\)=wifi-device$/\1/p'); do
    hw=$(uci -q get wireless.$r.hwmode 2>/dev/null | tr 'A-Z' 'a-z')
    case "$hw" in *axa*|*ac*|*a) D5=$r ;; *) D2=$r ;; esac
  done
  [ -n "$D5" ] || D5=wifi1
  [ -n "$D2" ] || D2=wifi0
  # ★ r29.65g 修实机「重启后无线也没有了」：出厂 /etc/config/wireless 常常
  #   只有 1 个 wifi-iface 且挂在 2.4G（radio0）。WDS 收敛会把所有非 5G
  #   iface 写 disabled=1 → 5G 上没有任何 VAP → netifd 起不来无线。
  #   先把一个 iface 改挂到 5G radio（vap 索引不动、不删段、不 reload），
  #   再进收敛循环，保证 D5 上恰好有一个 enabled VAP。
  #   顺带解决「无线名字 immXX」：下面循环会无条件把 SSID 归一成 WDS-Z / AP。
  if [ "$V" = wds ]; then
    H5=''
    for s in $(uci show wireless 2>/dev/null | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
      [ "$(uci -q get wireless.$s.device 2>/dev/null)" = "$D5" ] && { H5=$s; break; }
    done
    if [ -z "$H5" ]; then
      for s in $(uci show wireless 2>/dev/null | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
        uci -q set wireless.$s.device="$D5"; H5=$s; break
      done
    fi
    if [ -z "$H5" ]; then
      uci -q set wireless.vs010_5g=wifi-iface
      uci -q set wireless.vs010_5g.device="$D5"
      H5=vs010_5g
    fi
  fi
  uci -q set wireless.$D5.hwmode='11axa'
  uci -q set wireless.$D5.htmode='HT160'
  uci -q set wireless.$D5.channel='auto'
  uci -q set wireless.$D5.disabled='0'
  if [ "$V" = wds ]; then
    uci -q set wireless.$D2.disabled='1'          # 2.4G 彻底关（仅 5G 桥接）
  else
    uci -q set wireless.$D2.hwmode='11axg'
    uci -q set wireless.$D2.htmode='HT40'
    uci -q set wireless.$D2.channel='auto'
    uci -q set wireless.$D2.disabled='0'
  fi
  SEEN=''
  for s in $(uci show wireless 2>/dev/null | sed -n 's/^wireless\.\([^.=]*\)=wifi-iface$/\1/p'); do
    d=$(uci -q get wireless.$s.device 2>/dev/null)
    if [ "$V" = wds ] && [ "$d" != "$D5" ]; then uci -q set wireless.$s.disabled='1'; continue; fi
    case " $SEEN " in *" $d "*) uci -q set wireless.$s.disabled='1'; continue ;; esac
    SEEN="$SEEN $d"
    if [ "$V" = wds ]; then
      uci -q set wireless.$s.ssid='WDS-Z'
      uci -q set wireless.$s.key='WDS123456'
      uci -q set wireless.$s.wds='1'
      uci -q set wireless.$s.wds_bridge='br-lan'
    else
      uci -q set wireless.$s.ssid='AP'
      uci -q set wireless.$s.key='AP123456'
      uci -q set wireless.$s.wds='0'
    fi
    uci -q set wireless.$s.encryption='psk2+ccmp'
    uci -q set wireless.$s.network='lan'
    uci -q set wireless.$s.mode='ap'
    uci -q set wireless.$s.wmm='1'
    uci -q set wireless.$s.disabled='0'
  done
  uci -q commit wireless
fi
# ③ LED 事件登记：LuCI「系统 → LED 配置」可见两条；实际绿常亮 +
#    br-lan 收发黄闪由 vs010-led-apply 走内核 netdev trigger（零常驻守护）。
uci -q set system.vs010_green=led
uci -q set system.vs010_green.name='系统就绪·绿'
uci -q set system.vs010_green.sysfs='mesh'
uci -q set system.vs010_green.trigger='none'
uci -q set system.vs010_green.default='1'
uci -q set system.vs010_traffic=led
uci -q set system.vs010_traffic.name='WIFI/LAN 活动·黄'
uci -q set system.vs010_traffic.sysfs='pwr'
# ★★ r29.65bv：默认【纯绿】——红灯不挂 netdev、不参与闪烁 ★★
#   旧档 system.vs010_traffic.trigger='netdev' + mode='tx rx' 会让 OpenWrt
#   /etc/init.d/led 在开机时把 pwr(GPIO31 红) 挂上 br-lan 流量触发，
#   开机只要有 ARP/广播红/黄灯就亮 → 用户实机「开机不是绿色」。
#   现在事件段仍登记（LuCI 系统→LED 配置可见），但 trigger=none + default=0，
#   红灯常灭；要「有流量闪」显式执行：
#     touch /etc/vs010/led_traffic && /etc/init.d/vs010-led restart
uci -q set system.vs010_traffic.trigger='none'
uci -q set system.vs010_traffic.dev='br-lan'
uci -q set system.vs010_traffic.mode='tx rx'
uci -q set system.vs010_traffic.default='0'
uci -q commit system
printf '%s\n' "$V" > /etc/vs010/finalized
exit 0
EOFZFINAL
  chmod 755 "$UD/99-vs010-zfinalize" 2>/dev/null || true
  echo "[finalize] ✅ 99-vs010-zfinalize 已注入（桥去重 / 无线前移 / LED 事件登记）"
else
  echo "::notice::[finalize] 未找到 $UD，跳过（S99 运行期兜底仍在）"
fi
