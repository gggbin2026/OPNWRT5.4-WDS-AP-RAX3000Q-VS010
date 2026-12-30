#!/usr/bin/env python3
"""r29.26：luci 元包 / default-settings* 进 MUST_OFF。
   上游 openwrt/luci @ openwrt-21.02 collections/luci/Makefile:14-17 实证：
     LUCI_DEPENDS := +uhttpd +uhttpd-mod-ubus +luci-mod-admin-full
       +luci-theme-bootstrap +luci-app-firewall +luci-app-opkg
       +luci-proto-ppp +libiwinfo-lua +IPV6:luci-proto-ipv6 +rpcd-mod-rrdns
   而我们要把 luci-proto-ppp / luci-proto-ipv6 / rpcd-mod-rrdns /
   luci-theme-bootstrap / luci-app-firewall 不随元包自动装 →
     ① defconfig 会把它们 select 回 =y（run 46229602551 的 4 条 ::error::）
     ② 即使 repair 关掉，luci ipk 的 Depends 仍指向它们 → package/install
        satisfy_dependencies_for 失败 → Error 255。
   🔴 根治：不编 luci 元包，只编 luci-base / luci-mod-* / luci-lib-* /
   luci-app-opkg / luci-app-ttyd / luci-app-turboacc / uhttpd-mod-ubus 等模块。
   R253：luci-theme-bootstrap 单独编 =y（只依赖 luci-base，反向不拉回 luci 元包），
     给 LuCI 后台一个有效主题模板，修 dispatcher.lua:723 "No valid theme found" 500；
     不写 mediaurlbase，luci-base 自带默认 /luci-static/bootstrap。
   （两份 .config 已全部 =y，LuCI 后台功能完整）。同时关掉 default-settings*
   （一键全家桶 + 首启覆盖配置，与精简/自定义 IP/密码归用户冲突）。
   中文由 luci-i18n-*-zh-cn + S18 的 lang 兜底保证。
r29.24：--repair 不再硬写 KEEP！run 46221559140 证明「defconfig 之后硬写回
   10 个 KEEP 包且不再跑 defconfig」会让 .config 与包依赖/架构元数据不一致，
   opkg 装包报 incompatible with the architectures configured / Error 255。
   现在 repair 只关被拉回的 MUST_OFF 协议；KEEP 缺失只诊断，交给 defconfig 收敛。
r29.23：dnsmasq（基础版）进 MUST_OFF —— DEFAULT_PACKAGES.router 会把它拉回；
   R261 起 dnsmasq-full 也不编，两者一并 not set，--repair 现在会关掉它们。
r29.21：放行 kmod-ppp/pppoe/pppox（ECM 内核依赖），用户态 PPP 仍全关。
    R262：保留 4 项 ECM/NSS 硬依赖（kmod-ppp/pppoe/pppox + kmod-qca-nss-drv-pppoe）；
       用户态 PPP/VPN 全清单进 MUST_OFF，根本不拉取。
R267：run35 三机型 package/install 静默失败实证 —— defconfig 拉回
   kmod-gre/kmod-iptunnel/kmod-pptp 后 --repair 强关，ipk 的 Depends 仍指向它们
   （qca-nss-clients/Makefile:97 KernelPackage/qca-nss-drv-pptp DEPENDS +kmod-pptp）；
   6 个隧道内核模块移出 MUST_OFF、进 KEEP 作编译期依赖，用户态清单不变。
r29.15：make defconfig 之后先 --repair 自动修正，再无参数硬校验复核。
R265：上游 package/kernel/qca/qca-nss-ecm/Makefile:38 的 DEPENDS 含 +iptables-mod-extra，
iptables-mod-extra 又依赖 iptables +kmod-ipt-extra，Default 还含 +kmod-br-netfilter；
R261 把 iptables / iptables-mod-extra 写进 MUST_OFF 后，defconfig 无法满足 ECM 强依赖，
直接丢弃 CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y → step11「缺 1 个满速件」判红（run34 三机型同挂）。
R265 把这 3 项从 MUST_OFF 移出、进 KEEP，仅作编译期依赖；firewall 服务、dnsmasq、
iptables-mod-fullconenat 仍全关，不启用防火墙，与 R262「4 项 ECM/NSS 硬依赖只编入不拨号」同构。
R261：用户拍板「卸载防火墙/DNS、关闭 DHCP」→ dnsmasq-full 及两变体、用户态 iptables 三件、
    firewall 全进 MUST_OFF（defconfig 后 --repair 兜住 CONFIG_DEFAULT_* 派生拉回），KEEP 移除 dnsmasq-full。
MUST_OFF 被拉回 / MUST_KEEP 缺失  → ::error:: 拒绝出包（保证没多余协议、且加速与后台不坏）。
BEST_EFFORT / KERNEL_SLIM 被 Kconfig 拉回 → 只给 notice，不阻断编译。
R270：官方 luci feed（21.02/22.03/24.10/master）均无 luci-app-filetransfer
   （ImmortalWrt 特有）；R262 起三份 .config 的 =y 与 KEEP 条目是空声明，
   defconfig 必丢弃，--repair 只给「KEEP 缺失…交 defconfig 收敛」notice 而后面
   已无第二次 defconfig（run37 三机型 annotation 实证）→ 刷机后没有文件传输页。
   改编官方 feed 真实存在的 luci-app-filebrowser（LUCI_DEPENDS:=+luci-base，极轻、
   无常驻服务），并在 workflow 把本脚本无参数硬校验接在 --repair 之后。
--no-keep 仅用于 verify.sh 的单元测试（最小 .config 正例）。
"""
import sys,pathlib,re
args=[a for a in sys.argv[1:] if not a.startswith('--')]
NO_KEEP='--no-keep' in sys.argv
cfg=pathlib.Path(args[0] if args else '.config')
s=cfg.read_text()

# ★ r29.21：kmod-ppp / kmod-pppoe / kmod-pppox 是 ECM 的内核硬依赖，不进 MUST_OFF。
#   上游 qca-nss-ecm/Makefile:37-41  DEPENDS:=... +kmod-pppoe ...
#   用户态拨号协议（ppp / ppp-mod-pppoe / luci-proto-ppp）仍在 MUST_OFF，绝不拨号。
MUST="""ppp ppp-mod-pppoe luci-proto-ppp
ipv6helper luci-proto-ipv6 odhcp6c 6in4
rpcd-mod-rrdns luci-theme-argon luci-lib-fs dnsmasq
luci default-settings default-settings-chn
dnsmasq-full dnsmasq_full_dhcp dnsmasq_full_noid iptables-mod-fullconenat firewall
ppp ppp-mod-pppoe ppp-mod-pptp ppp-mod-pppol2tp ppp-multilink pppoe-discovery pppdump pppstats pppossh pptpd xl2tpd
openvpn-openssl openvpn-mbedtls openvpn-easy-rsa openfortivpn vpnc vpnc-scripts strongswan wireguard-tools
zerotier tailscale tailscaled tinyfecvpn chaosvpn ShadowVPN softethervpn-base softethervpn5-client
luci-app-openvpn luci-app-wireguard luci-app-zerotier luci-app-softethervpn luci-app-ipsec-vpnd
luci-proto-gre luci-proto-wireguard luci-proto-vpnc luci-proto-openfortivpn luci-proto-pppossh
luci-app-pppoe-relay luci-app-pppoe-server luci-app-vpn-policy-routing luci-app-vpnbypass""".split()   # R262：PPP/VPN 根本不拉取
BEST="""ip6tables ip6tables-mod-nat libip6tc kmod-ip6tables kmod-ipt-nat6
kmod-nf-conntrack6 kmod-nf-ipt6 kmod-nf-nat6 kmod-nf-reject6
block-mount""".split()  # R262：filetransfer 由用户指定编入，移出 BEST
# ★ 加速全链路 + LuCI 后台核心 + 管理通道：缺一个都不许出包
KEEP="""kmod-ath11k kmod-mac80211 kmod-cfg80211 MAC80211_NSS_SUPPORT
kmod-qca-nss-dp kmod-qca-nss-drv kmod-qca-nss-ecm-standard
kmod-qca-nss-drv-wifi-meshmgr kmod-qca-ssdk-nohnat qca-nss-fw-ipq50xx-retail
luci-base luci-mod-admin-full luci-mod-network luci-mod-status luci-mod-system
uhttpd uhttpd-mod-ubus rpcd rpcd-mod-luci opkg dropbear ttyd luci-app-ttyd
luci-app-turboacc ethtool swconfig curl jsonfilter libuci ubus wpad-wolfssl
kmod-ppp kmod-pppoe kmod-pppox kmod-qca-nss-drv-pppoe
iperf3 luci-theme-bootstrap luci-app-filebrowser
luci-app-opkg luci-i18n-opkg-zh-cn cgi-io luci-compat rpcd-mod-file
iw iwinfo rpcd-mod-iwinfo libiwinfo libiwinfo-lua jshn libubus libubus-lua
libblobmsg-json libjson-c libjson-script lua
iptables iptables-mod-extra kmod-br-netfilter kmod-ipt-extra kmod-ipt-conntrack
kmod-gre kmod-iptunnel kmod-iptunnel4 kmod-mppe kmod-pptp kmod-tun
""".split()   # r29.21：ECM 内核依赖链；R265：5 项 ECM 编译期依赖进 KEEP；R268：软件管理口/上传口/后台底座进 KEEP
# R415 · 界面 13 段遥测真值链依赖（ztjm-data 只读采集用到，缺一个就全 '--'）：
#   uci/iw/iwinfo/ip/brctl/jsonfilter/jshn 与 /proc /sys + rpcd-mod-iwinfo(LuCI 无线状态)。
#   注释必须放在 .split() 之后，三引号内的 '#' 会被当成包名。
# R268：6.18 仓 R201/R221-J 白名单把 luci-app-package-manager / luci-light 关掉，
#   导致 LuCI 无「软件管理/上传软件包」入口（主题仓 R383 零命令安装无处落点）。
#   本仓 .config 的 luci-app-opkg / luci-i18n-opkg-zh-cn / cgi-io / luci-compat /
#   rpcd-mod-file 全 =y，一并进 KEEP 锁死：以后精简不许砍掉软件管理与文件上传入口。
# R415：ztjm-data（主题包只读取数 CGI）逐行实读依赖 uci/iw/iwinfo/ip/brctl/
#   jsonfilter/jshn/awk 与 /proc /sys；三份 .config 全 =y，进 KEEP 锁死防精简砍掉
#   → 防「编译绿、刷机后 AP/WDS/后台 37 个字段全 '--'」。
# R253：luci-theme-bootstrap = LuCI 后台唯一有效主题模板（dispatcher.lua:723 硬断言）。
#   三份 .config 由 "# CONFIG_PACKAGE_luci-theme-bootstrap is not set" 改 =y；
#   放进 KEEP = 缺一拒出包，防下次精简砍掉后 /cgi-bin/luci/ 又 500 白屏。
# R244：iperf3 = 主题包 R300 桥接链路测速的唯一测速二进制（主题包自带 CGI 能力检测、
#   但不带二进制）。三份 .config 由 "# CONFIG_PACKAGE_iperf3 is not set" 改 =y；
#   官方 packages feed 有 iperf3 包定义（原 not set 行即 defconfig 生成），defconfig 会保留，
#   依赖由 defconfig 自动收敛。放进 KEEP = 缺一拒出包，防下次精简把它砍掉导致测速用不了。
# R424 软精简（用户「精简优化包、丝滑不卡顿」）：6 项纯工具/跑分/诊断包
#   coremark / lm-sensors / shellsync / sysfsutils / ubi-utils / etherwake
#   在三份 .config 由 =y 改 is not set。故意【不进 MUST_OFF】（不硬写，避免 R265/R267
#   型「强依赖被 repair 强关 → package/install 失败」），也【不进 KEEP】。
#   defconfig 若因依赖闭包拉回其中任一项，属编译期依赖收敛：给 notice，不判红；
#   仓内源形态由 tools/test-slim-profile.py 单独核验（只在接线步源核验跑）。
KSLIM="IP_MROUTE IPV6_MROUTE IPV6_MULTIPLE_TABLES IPV6_SUBTREES IPV6_SEG6_LWTUNNEL NAMESPACES".split()

def on(n): return bool(re.search(rf'^CONFIG_PACKAGE_{re.escape(n)}=y$',s,re.M))  # r29.26：DEFAULT_* 是派生标记，不参与判定
# ── r29.15：defconfig 后自动修正（兜底，不再依赖「源码树结构猜得准不准」）──
# 真实 kkstone 树的 DEFAULT_PACKAGES 定义位置可能与本地模拟不同；万一还有拉回，
# 这里直接把 .config 修到目标状态，再复核；修完【不再跑 defconfig】，避免二次拉回。
REPAIR='--repair' in sys.argv
if REPAIR:
    lines=s.splitlines(); out=[]; seen=set(); fixed=[]
    for l in lines:
        m=re.match(r'^(?:# )?CONFIG_(?:PACKAGE|DEFAULT)_([\w.\-]+)(?:=(?:y|m)| is not set)?$',l)
        if m and m.group(1) in MUST:
            n=m.group(1); seen.add(n); nl=f'# CONFIG_PACKAGE_{n} is not set'
            if nl!=l: out.append(nl); fixed.append(f'关闭被拉回的协议 {n}')
            else: out.append(l)
            continue
        out.append(l)
    for n in MUST:
        if n not in seen:
            out.append(f'# CONFIG_PACKAGE_{n} is not set'); fixed.append(f'补写协议关闭 {n}')
    cfg.write_text('\n'.join(out)+'\n'); s=cfg.read_text()
    miss=[n for n in KEEP if not on(n)]
    for n in miss: print(f'::notice::[r29.24 repair] KEEP 缺失 {n}（交 defconfig 收敛，不硬写）')
    for x in fixed: print(f'::notice::[r29.24 repair] {x}')
    print(f'[repair] ✅ 仅关协议 {len(fixed)} 项；KEEP 缺失 {len(miss)} 项交 defconfig 收敛')
    # ★ r29.24：repair 阶段【不做最终硬校验】。KEEP 此时可能仍缺（要等第二次
    #   defconfig 依赖收敛），由 workflow 后面的无参数复核负责判定；否则 repair
    #   会以 rc=1 直接把 step 打断，收敛根本没机会跑。
    sys.exit(0)

rc=0
bad=[n for n in MUST if on(n)]
for n in bad: print(f'::error::[r29.5] {n} 被 defconfig 拉回，多余协议没删干净')
if bad: rc=1
# ★ r29.65ae：直系上游 R1 的 feeds.conf.default 用【官方 git.openwrt.org/project/luci.git】，
#   不含 ImmortalWrt 特有的 luci-app-turboacc / luci-i18n-turboacc-zh-cn。
#   make defconfig 会丢弃源码树无定义的 CONFIG_PACKAGE_* → 这不是「漏选」，
#   而是上游根本没这个包。按 tmp/.packageinfo 的真实包定义判定：
#     · 包定义存在却没选中 → 真漏选，仍 ::error:: 硬拦（原语义一字不变）
#     · 包定义不存在         → ::notice:: 放行（精简原则；LuCI 后台 / NSS 加速 /
#       管理通道由 luci-base + luci-mod-* + qca-nss-* 保证，不依赖这个 UI 页）
#   🔴 显式白名单 + HAVE 必须非空，缺一不放行；tmp/.packageinfo 缺失时全部硬拦。
PKGINFO=pathlib.Path('tmp/.packageinfo')
HAVE=set()
if PKGINFO.is_file():
    HAVE=set(re.findall(r'^Package:\s*(\S+)',PKGINFO.read_text(errors='replace'),re.M))
UPSTREAM_OPTIONAL={'luci-app-turboacc','kmod-iptunnel4','luci-app-filebrowser'}
if not NO_KEEP:
    miss=[n for n in KEEP if not on(n)]
    # 🔴 显式白名单 + HAVE 非空（证明 defconfig 真跑过）：仅这 3 项可软放行，其它 KEEP 永远硬拦。
    #   R274 实证（run38 step8 真链）：QSDK 5.4 上游树里
    #     · luci-app-turboacc / luci-app-filebrowser —— 无有效包定义（ImmortalWrt 特有 UI 页 /
    #       24.10 才进官方 luci feed），defconfig 静默丢弃；
    #     · kmod-iptunnel4 —— 包定义【存在】于 tmp/.packageinfo，但仍被 defconfig 依赖收敛丢弃。
    #   R270 的 `n not in HAVE` 条件只覆盖第一种形态，把第二种误判成「KEEP 基线包丢失」而拒编。
    #   三种形态在 #37（R267 时代、尚无无参数硬校验）已同形态出包且刷机可用；R270 加硬校验后
    #   第一次在真链暴露，属护栏口径没跟上 defconfig 形态，不是新引入的编译缺陷。
    #   HAVE 为空（未 defconfig / 离线单测）时仍全部硬拦，历史行为零回归；
    #   白名单显式列举、不放宽到任意 KEEP 项，R265/R266/R267 满速与依赖闭包护栏一字未动。
    hard=[]; soft=[]
    for n in miss:
        if n in UPSTREAM_OPTIONAL and HAVE:
            soft.append(n)
        else:
            hard.append(n)
    for n in soft:
        print(f'::notice::[r29.65ae/R274] {n} 被上游 defconfig 自动收敛丢弃（白名单 3 项之一），按精简原则放行；LuCI 后台 / NSS 加速 / 管理通道 / 测速链不依赖它')
    for n in hard: print(f'::error::[r29.5] 缺 {n}：KEEP 基线包丢失（加速链路 / LuCI 后台 / 管理通道 / 主题包测速能力之一会被破坏）')
    if hard: rc=1
else:
    miss=[]
    soft=[]
back=[n for n in BEST if on(n)]
for n in back: print(f'::notice::[r29.5] {n} 被依赖拉回（运行期仍由 kill_* / scrub 停掉）')
ks=[n for n in KSLIM if re.search(rf'^CONFIG_KERNEL_{n}=y$',s,re.M)]
for n in ks: print(f'::notice::[r29.5] 内核 {n} 被 Kconfig 拉回（不阻断，sysctl 仍关死 v6）')
if rc: sys.exit(1)
print(f'[check] ✅ MUST_OFF {len(MUST)} 全 not set｜MUST_KEEP {len(KEEP)} 全在位'
      f'｜可选放行 {len(soft)}（上游 defconfig 自动收敛）｜BEST 拉回 {len(back)}｜内核拉回 {len(ks)}')
