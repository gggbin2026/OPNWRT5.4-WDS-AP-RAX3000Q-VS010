#!/bin/sh
# R214 · 干净版：固件侧唯一的出厂项(用户本轮明确点名的 4 类), 其余全交给主题包。
# 生成 1 个一次性 uci-defaults(首次开机跑完自删) + 1 个根跳转页。零常驻/零守护/零 reload。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"; FILES="$WS/openwrt/files"
say(){ echo "[defaults] $*"; }
mkdir -p "$FILES/etc/uci-defaults"
cat > "$FILES/etc/uci-defaults/99_vs010-minimal" <<'UC'
#!/bin/sh
# 出厂四件事：默认IP / 绿灯 / NTP客户端 / 关IPv6。只写一次，跑完由系统自删。
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
# ① 默认管理地址 172.10.10.241/22（只设 UCI，不 flush 地址、不断网）
uci -q set network.lan.ipaddr=172.10.10.241
uci -q set network.lan.netmask=255.255.252.0
uci -q commit network
# ② LED 模式已由【编译树 DTS】固化: 绿灯 default-state=on/trigger=none,
#    led-boot/led-running 全指绿 → 上电到系统就绪全程绿, 本段绝不点灯、不改亮度。
#    红灯 DTS 里 linux,default-trigger="netdev", 开机 device_name 为空 → 内核
#    netdev trigger 处于【未绑定设备】态(net_dev=NULL), baseline=OFF: 默认绿灯、一上来不闪。
#    🔴 绝不回退 br-lan: 开机桥建立就有 ARP/STP/DHCP/组播包, 一绑上就立刻黄闪 ——
#       这正是"不要一上来就开始闪"要去掉的根因(R216 实测口径)。
#    只认【真实无线 VAP】(wlan*/ath* 带 statistics): 此刻已有 → 绑真名;
#    此刻还没有(VAP 常在开机 39s 才建) → 写 5.4 QSDK 实机口径预期名 wlan0,
#    由内核 netdev notifier 在 NETDEV_REGISTER 名字匹配时自动接管 ——
#    VAP 出现前 net_dev=NULL, 定时器不产生 blink, 全程保持纯绿。
#    link=0(不因 carrier up 常亮); tx=1 rx=1(只有该 VAP 收发包计数变化才闪一次);
#    interval=50。只写 sysfs 属性, 不点灯/不 reload/非常驻/非插件, 开机跑完自删。
DEV=""
for d in /sys/class/net/wlan* /sys/class/net/ath*; do
  [ -d "$d/statistics" ] || continue
  DEV=${d##*/}; break
done
[ -n "$DEV" ] || DEV=wlan0
for L in /sys/class/leds/*; do
  [ -r "$L/trigger" ] || continue
  grep -q '\[netdev\]' "$L/trigger" 2>/dev/null || continue
  [ -w "$L/link" ]        && echo 0     > "$L/link"        2>/dev/null || :
  [ -w "$L/device_name" ] && echo "$DEV" > "$L/device_name" 2>/dev/null || :
  [ -w "$L/interval" ]    && echo 50    > "$L/interval"    2>/dev/null || :
  [ -w "$L/tx" ]          && echo 1     > "$L/tx"          2>/dev/null || :
  [ -w "$L/rx" ]          && echo 1     > "$L/rx"          2>/dev/null || :
  break
done
# ③ NTP 客户端模式, 服务端 172.10.10.254；24 小时格式由主题界面 getHours() 天然保证
uci -q set system.ntp=timeserver
uci -q set system.ntp.enable_server=0
uci -q delete system.ntp.server 2>/dev/null || :
uci -q add_list system.ntp.server=172.10.10.254
uci -q set system.@system[0].zonename=Asia/Shanghai
uci -q set system.@system[0].timezone='CST-8'
uci -q commit system
# 主题包配置里 NTP 也对齐到 .254（主题包是唯一配置来源，这里只改用户指定值）
uci -q set ztjm.global.ntp_client=172.10.10.254 2>/dev/null || :
uci -q set ztjm.global.ntp=172.10.10.254 2>/dev/null || :
uci -q commit ztjm 2>/dev/null || :
# ④ 关 IPv6（编译期已不编，运行期再关一次 UCI 面）
uci -q set network.lan.ipv6=0 2>/dev/null || :
uci -q set dhcp.lan.dhcpv6=disabled 2>/dev/null || :
uci -q set dhcp.lan.ra=disabled 2>/dev/null || :
uci -q commit dhcp 2>/dev/null || :
# ⑤ 无线满速/满格的射频能力档（只补能力, 不写 SSID/密码/角色/切换, 那些由主题包）
#    主题包 ztjm-role 完全不管 txpower/htmode/hwmode；不补这层, 满格 BDF 也跑不满。
#    只在【无配置 / 全 disabled / 无 SSID】时下发一次, 有收敛戳不再重写(不覆盖主题包用户值)。
[ -f /etc/vs010/radio-cap-done ] && exit 0
if [ -s /etc/config/wireless ]; then
  grep -q "option disabled '0'" /etc/config/wireless 2>/dev/null || grep -q 'option disabled "0"' /etc/config/wireless 2>/dev/null || NEED=1
  grep -q 'option ssid' /etc/config/wireless 2>/dev/null || NEED=1
else
  NEED=1
fi
if [ "${NEED:-0}" = 1 ]; then
  uci -q batch <<-EORF
	set wireless.radio0.hwmode='11axg'
	set wireless.radio0.htmode='HE40'
	set wireless.radio0.country='CN'
	set wireless.radio0.disabled='0'
	set wireless.radio1.hwmode='11axa'
	set wireless.radio1.htmode='HE80'
	set wireless.radio1.channel='149'
	set wireless.radio1.country='CN'
	set wireless.radio1.txpower='28'
	set wireless.radio1.disabled='0'
	EORF
  uci -q commit wireless
fi
mkdir -p /etc/vs010 2>/dev/null; : > /etc/vs010/radio-cap-done
# 🔴 绝不 wifi reload（Q6 重解析 BDF 会 panic）；开机原生 wifi 流程按本档起 VAP
exit 0
UC
chmod 755 "$FILES/etc/uci-defaults/99_vs010-minimal"
# 唯一开机链: 把【主题包自带】的一次性 init.d 接上 rc.d(不是本仓脚本, 非常驻)
# 主题包 ztjm-role/Makefile 只装 init.d 不 enable; 编译期解包装配不走 opkg postinst,
# 不接这条链主题包自己的开机收敛(角色回灌/无线回灌/轻量更新)永远不跑。
if [ -f "$FILES/etc/init.d/ztjm-role" ] && grep -q 'USE_PROCD=0' "$FILES/etc/init.d/ztjm-role"; then
  mkdir -p "$FILES/etc/rc.d"
  ln -sf ../init.d/ztjm-role "$FILES/etc/rc.d/S96ztjm-role"
  say "✅ 唯一开机链 S96ztjm-role → 主题包自带 init.d (START=96, 一次性, 零常驻)"
else
  say "⚠ 主题包未带 etc/init.d/ztjm-role, 跳过开机链(不判红, 由主题 uci-defaults 收敛)"
fi
# 根跳转页直接进主题界面（不进 LuCI 登录页），由主题包提供界面本体
mkdir -p "$FILES/www"
cat > "$FILES/www/index.html" <<'HTML'
<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="refresh" content="0; url=/luci-static/ztjm/ap.htm">
<title>ZTJM</title></head><body style="background:#0d1117;color:#e6edf3;font:14px sans-serif;padding:24px">
<p>ZTJM 界面加载中… <a href="/luci-static/ztjm/ap.htm" style="color:#58a6ff">立即进入</a></p>
<p><a href="/cgi-bin/luci/" style="color:#8b949e">LuCI 后台</a></p></body></html>
HTML
say "✅ 出厂项 4 类(LED 已进 DTS): 172.10.10.241/22 · NTP客户端 172.10.10.254(24h) · IPv6 off · 无线射频能力档(AX/HE80/ch149/28dBm)"
say "   LED: 开机默认绿(不闪) → 仅无线 VAP 有实际收发才黄闪; 绝不回退 br-lan"
say "   固件 files/ 无本仓定制层(usr/sbin/vs010-* / sysctl / 品牌脚本 / 清单); rc.d 仅主题包自带 init.d 的一条链"
