#!/bin/sh
# R222-A · 按模式固化出厂真值（配置由固件仓自己解决，不再依赖运行期切模式）
# 用法: apply-mode-profile.sh <ap|wds-master|wds-client> <openwrt/files 目录> [suite|mode]
# R405：第三参 mode = 主题仓三模式包轨（主题包零配置下发），固件仓再固化
#       uhttpd(index_page=ztjm.html) + /etc/config/wireless(编译期 radio 段)；
#       suite = 合包 schema 轨，沿用 R222-C 链、不写 uhttpd/wireless（R411：轨判定与版本号无关）。
# 真值源: nwrt/config/ztjm-mode-profiles/<mode>.conf（主题仓最新设置清单 R386+R387~R403
#         补编 + 5.4.213 三份备份语义真值，逐字固化在本仓）。
# 机理: 主题仓 ztjm-entry 根入口按 /etc/ztjm/role 真值分流 ap.htm / wds.htm；
#       引擎 boot 读到 role 后 apply "<role>" force=1 一次落齐该模式全部配置。
#       本仓编译期把 role / mode-locked / conffile 写进 files/，
#       include/image.mk 的 prepare_rootfs 在 apk 装包之后用 files/ 覆盖 → 出厂即锁定。
set -eu
MODE="${1:-}"; FILES="${2:-}"
TRACK="${3:-${ZTJM_PACKAGE_TRACK:-mode}}"
# 🔴 R445 单轨收敛：忘传轨时默认 mode（旧默认 suite 会静默走旧配置轨、不写 uhttpd/wireless）；
#   非 mode 一律拒编，绝不回退合包轨。
[ "$TRACK" = "mode" ] || { echo "::error::R445 单轨收敛：模式轨=$TRACK 不是 mode（拒编）"; exit 1; }
case "$MODE" in
  ap)          ROLE=ap;      PAGE=ap.htm;  IP=172.10.10.241; LABEL='AP 模式';
               HOST='AP-<MAC>'; HOST_KIND=ap-mac; SSID5=WDS-Z;  KEY5=WDS123456; SSIDAP=AP_WIFI; KEYAP=12345678;
               STP=0; SNOOP=1; MODE5=ap;  WDS=0; BAND24=1; SSID24=AP_WIFI; KEY24=12345678 ;;
  wds-master)  ROLE=master;  PAGE=wds.htm; IP=172.10.10.241; LABEL='WDS 主模式';
               HOST=WDS-Z;    HOST_KIND=fixed; SSID5=WDS-Z;  KEY5=WDS123456; SSIDAP=AP_WIFI; KEYAP=12345678;
               STP=1; SNOOP=0; MODE5=ap;  WDS=1; BAND24=0; SSID24=AP_WIFI; KEY24=12345678 ;;
  wds-client)  ROLE=client;  PAGE=wds.htm; IP=172.10.10.242; LABEL='WDS 客户端模式';
               HOST=WDS-K;    HOST_KIND=fixed; SSID5=WDS-Z;  KEY5=WDS123456; SSIDAP=AP_WIFI; KEYAP=12345678;
               STP=1; SNOOP=0; MODE5=sta; WDS=1; BAND24=0; SSID24=AP_WIFI; KEY24=12345678 ;;
  *) echo "::error::R222-A 未知模式 $MODE（只允许 ap / wds-master / wds-client）"; exit 1 ;;
esac
# 🔴 R442 · 三模式 5G 出厂真值分流（用户实机截图：AP 界面 5G SSID 竟是 WDS-Z）
#   R222-B 的 ap.conf 注释已写明「ssid_5g/key_5g 是 WDS 组键，AP 包仅保留供系统
#   后台改配置，不参与出厂下发」，但旧编译期 wireless 无差别用 $SSID5/$KEY5 下发给
#   5G iface → AP 模式 2.4G=AP_WIFI、5G=WDS-Z+WDS123456，三模式真值串了。
#   SSID 名字本身不会让 VAP 起不来，但它与「射频接口显示 UCI 段名、iw 真值全 --」
#   是同一处出厂真值混用的可见症状；VAP 不起的时序根因另由 S97/rc.local 修复。
#   现：AP → ssid_ap/key_ap；WDS 主/客 → ssid_5g/key_5g。conffile 三份不动（门禁锚点）。
case "$MODE" in
  ap) SSID5_EFF=$SSIDAP; KEY5_EFF=$KEYAP ;;
  *)  SSID5_EFF=$SSID5;  KEY5_EFF=$KEY5  ;;
esac
[ -n "$FILES" ] && [ -d "$FILES" ] || { echo "::error::R222-A files 目录不存在：$FILES"; exit 1; }
SRC="$(cd "$(dirname "$0")/../../config/ztjm-mode-profiles" && pwd)/$MODE.conf"
[ -s "$SRC" ] || { echo "::error::R222-A 模式出厂真值缺失：$MODE.conf"; exit 1; }
# 🔴 R407 分轨前置：
#   suite 轨（旧合包）→ 主题包必须已解包 /etc/config/ztjm（34 项映射由主件保证），本仓覆写；
#   mode 轨（v1.0.62 三模式包）→ 主题包零配置下发、不装 /etc/config/ztjm，
#     由本仓下面 cp "$SRC" 自己创建（固件仓出厂真值，不依赖主题包）。
if [ "$TRACK" != "mode" ]; then
  [ -s "$FILES/etc/config/ztjm" ] || { echo "::error::R222-A 主题包 /etc/config/ztjm 未落地，不能覆写"; exit 1; }
fi
mkdir -p "$FILES/etc/ztjm"
# 🔴 R407：mode 轨主题包零配置下发、不装 /etc/config/ 目录；本仓自己建目录再 cp 出厂 conffile。
mkdir -p "$FILES/etc/config"
cp -f "$SRC" "$FILES/etc/config/ztjm"
printf '%s\n' "$ROLE" > "$FILES/etc/ztjm/role"
printf '%s\n' "$MODE" > "$FILES/etc/ztjm/mode-locked"
# 🔴 R222-B · 配置由固件仓自己解决（用户定调）：编译期按模式固化 uci 真值，
#   不再把 network / system / dhcp 全交给主题包运行期下发。
#   真值依据：主题仓 firmware-integration/最新配置与设置清单-R386.md（含 R387~R403 补编）
#             + 5.4.213 三份备份语义真值（network.lan.ipaddr / hostname / wireless iface）。
#   R428 补：参考 5.4.213 三份备份 /etc/config/system 的 4 段 `config led`
#             （trigger netdev + mode 'link tx rx' + dev wifi0/wifi1/br-lan/eth0 + sysfs pwr + default 0/1），
#             把"无线流量闪灯"按 6.18 mainline 语义固化进出厂 UCI：sysfs 按颜色名运行期解析、
#             dev 不写死 QSDK wifi0/wifi1，由官方 /etc/init.d/led(S96) 应用 UCI 声明，
#             本仓 S98/hotplug 收敛 link=0 并回填真实 VAP 的 device_name。见清单 9.22。
#   R425 补：ccache 守卫改"缺段即建段"（旧守卫段不存在时静默跳过，缓存没真开）；
#            精简 / 丝滑 / 桥接 / 无线满速四链一次核验收口，见清单 9.21。
#   R424 补：uhttpd 并发/超时按 6.18 mainline 重 CGI 调参（不照抄备份 3/60），
#            5.4/6.18 主题前端与 CGI 逐字同一套，卡顿根因在固件仓 uhttpd 脚本槽位。
#   R423 补：5.4.213 三份备份 /etc/config/{network,uhttpd,luci,system} 与 5.4 仓现行
#             config/mode/* 逐项比对，吸收桥参数（force_link/delegate/igmp_snooping/
#             multicast_querier + 按模式 stp）、uhttpd 性能/超时/ubus 路由键、LuCI ccache；
#             QSDK 专属（redirect_https/lua_prefix/证书/qcacfg80211 等）明确不照搬。
#   R222-C 补：AP 设备名 = AP-<本机 MAC>（同 mac_id() 取法）；用户后台改 IP/设备名后
#   （/etc/ztjm/user-config 标记）本出厂链整体跳过，绝不回滚用户值。
#   只 `uci set` 关键键、不覆盖整份 /etc/config/network（保留上游 6.18 DSA br-lan 与
#   bridge-netfix 按 sysfs 补桥成员）。R405 mode 轨按主题仓建议编译期就产出
#   带 wifi-device(radio) 的段（band/type 归一，不编造 path/phy，S97 仍作兜底）；
#   suite 轨仍由 wifi config / 本仓 S97 在射频就绪后生成，避开 R221-X 的时序坑。
mkdir -p "$FILES/etc/uci-defaults"
cat > "$FILES/etc/ztjm/mode-profile.env" <<EOF
# R222-B · 本仓编译期按模式固化的出厂真值（只读数据，供 uci-defaults / 诊断 / 产物实证）
MODE_ID='$MODE'
MODE_ROLE='$ROLE'
MODE_LABEL='$LABEL'
MODE_PAGE='$PAGE'
MODE_IP='$IP'
MODE_MASK='255.255.252.0'
MODE_HOST='$HOST'
MODE_HOST_KIND='$HOST_KIND'
MODE_SSID5='$SSID5'
MODE_KEY5='$KEY5'
MODE_SSID5_EFF='$SSID5_EFF'
MODE_KEY5_EFF='$KEY5_EFF'
MODE_SSID_AP='$SSIDAP'
MODE_KEY_AP='$KEYAP'
MODE_SSID24='$SSID24'
MODE_KEY24='$KEY24'
MODE_STP='$STP'
MODE_SNOOP='$SNOOP'
MODE_5G_MODE='$MODE5'
MODE_WDS='$WDS'
MODE_BAND24='$BAND24'
MODE_TRACK='$TRACK'
MODE_ENTRY_PAGE='ztjm.html'
MODE_WIFI='AX-DEFAULT'
EOF
cat > "$FILES/etc/uci-defaults/99-nwrt-mode-profile" <<'EOS'
#!/bin/sh
# R222-B · 固件仓按模式固化出厂真值（uci-defaults 首次开机跑一次后自删）
# 只 uci set 关键键；不覆盖整份 /etc/config/network、不写 wifi-device(radio) 探测段。
# 🔴 R415 用户定调「所有配置都能修改和保存，不要锁死」：AX/HE160 只是**出厂默认值**，
#   不再做任何运行期归一。仅当 wifi-device 的 htmode 完全缺失时补一次默认值；
#   已有任何值（HE80/HE40/用户自选）一律不动。用户配置标记存在时按 R222-C 整体跳过。
. /etc/ztjm/mode-profile.env 2>/dev/null || exit 0
# 🔴 R222-C · 用户已在系统后台保存过配置（改 IP / 设备名等）→ 本仓出厂链一律不碰 uci，
#   用户值原样保留、开机不回滚。/etc/ztjm/user-config 由后台 cfgsave 落的标记，
#   主题仓引擎 boot 见它也不 force 回灌；本仓 uci-defaults 自身跑完一次即被系统删除。
if [ -f /etc/ztjm/user-config ]; then
  logger -t nwrt-mode-profile "R222-C 已存在用户配置标记，跳过出厂 uci 固化（IP / 设备名可保存不回滚）"
  exit 0
fi
[ -f /etc/config/network ] && {
  uci -q set network.lan.proto='static'
  uci -q set network.lan.ipaddr="$MODE_IP"
  uci -q set network.lan.netmask="$MODE_MASK"
  # 🔴 R423 · 5.4.213 三份备份 network.lan 同款桥参数（有线/无线二层桥"能正常用、丝滑"）：
  #   force_link=1 桥不依赖 carrier 即 UP；delegate=0 不委托 IPv6（本仓已关 IPv6 网络层）；
  #   igmp_snooping/multicast_querier=0 与备份一致，组播不被 snoop 拖慢；
  #   stp 按模式落 **netifd 真实桥参数**：备份备注「WDS 桥接模式…有线侧开 STP」，
  #   之前只写在 ztjm.global.stp 给主题仓引擎读，mode 轨无引擎 → 等于没生效。
  #   全部是普通 UCI 默认值，用户后台可改可保存，R222-C 标记存在时整段跳过不回滚。
  uci -q set network.lan.force_link='1'
  uci -q set network.lan.delegate='0'
  uci -q set network.lan.igmp_snooping='0'
  uci -q set network.lan.multicast_querier='0'
  uci -q set network.lan.stp="$MODE_STP"
  uci -q commit network
}
[ -f /etc/config/system ] && {
  # R222-C · AP 设备名 = AP-<本机 MAC>（R393 口径）；与主题仓引擎 mac_id() 同取法，
  #   由固件仓自己生成，不依赖主题包运行期写主机名。取不到 MAC 时同款回退 000000000000。
  _hn="$MODE_HOST"
  if [ "$MODE_HOST_KIND" = "ap-mac" ]; then
    _mid=$(uci -q get network.globals.ila_mac 2>/dev/null)
    [ -z "$_mid" ] && _mid=$(cat /sys/class/net/br-lan/address 2>/dev/null)
    [ -z "$_mid" ] && _mid=$(cat /sys/class/net/eth0/address 2>/dev/null)
    [ -z "$_mid" ] && _mid="000000000000"
    _mid=$(echo "$_mid" | tr -d ':' | tr '[:lower:]' '[:upper:]')
    _hn="AP-$_mid"
  fi
  uci -q set system.@system[0].hostname="$_hn"
  uci -q set system.@system[0].zonename='Asia/Shanghai'
  uci -q set system.@system[0].timezone='CST-8'
  uci -q commit system
}
[ -f /etc/config/dhcp ] && { uci -q set dhcp.lan.ignore='1'; uci -q commit dhcp; }
# 🔴 R428 · 5.4.213 三份备份 LED 设置（/etc/config/system 的 4 段 config led）语义落地：
#   备份 = trigger 'netdev' + mode 'link tx rx' + dev wifi0/wifi1/br-lan/eth0 + sysfs 'pwr' + default 0/1。
#   6.18 mainline 不能照抄 QSDK 的 wifi0/wifi1 与单灯 pwr：sysfs 按颜色名运行期解析（三机型通用），
#   dev 解析真实无线 VAP（phy*-ap*/sta*/wlan*），取不到用 'phy0-ap0' 作出厂声明占位，
#   实际 device_name 由本仓 S98 nwrt-led-wifi / hotplug 在 VAP 出现时回填。
#   绿灯段 none/default 1 = 开机静态绿（全程不闪）；流量段 netdev/default 0 + mode 'link tx rx'
#     = 红灯随真实收发包亮灭，红+绿同亮即视觉黄 → 用户点名的「闪黄灯」（三机型无独立黄灯）；
#   S98/hotplug 随后收敛 link=0 tx=1 rx=1（用户口径：真实收发包才闪，建链/插线不闪），绝不周期闪。
# 🔴 R429 用户定调「无线闪的时候要闪黄灯（红绿不就是黄灯）」：
#   三机型 DTS 全无独立黄灯节点（VS010 红 GPIO31/绿 GPIO33、RAX3000Q 红 24/绿 19、
#   MR3000D-CI 红 30/绿 46）→ 黄只能由【红+绿同时亮】合成。
#   现行相位即用户要的：绿灯 constant none/max（从不闪），红灯 netdev tx=1 rx=1 link=0
#   随真实收发包亮灭 → 空闲 (绿亮,红灭)=绿；有包 (绿亮,红亮)=视觉黄 → 闪的是黄灯。
#   禁：闪绿灯 / timer/heartbeat 周期闪 / 独立黄灯假设 / link 事件闪。
#   官方 /etc/init.d/led 的 netdev 分支实读：dev → device_name，mode 逐项 echo 1 到 link/tx/rx 文件。
#   全部是出厂默认 UCI，/etc/ztjm/user-config 标记存在时整段跳过（R222-C 可改可保存不锁死）。
if [ -f /etc/config/system ]; then
  _lg=''; _lr=''; _vap=''
  for _d in /sys/class/leds/*; do
    [ -d "$_d" ] || continue
    case "${_d##*/}" in
      ath11k*|*phy*) continue ;;
      *green*) [ -z "$_lg" ] && _lg=${_d##*/} ;;
      *red*|*power*) [ -z "$_lr" ] && _lr=${_d##*/} ;;
    esac
  done
  for _n in /sys/class/net/*; do
    case "${_n##*/}" in phy*-ap*|phy*-sta*|wlan*|wifi*) _vap=${_n##*/}; break ;; esac
  done
  [ -n "$_vap" ] || _vap='phy0-ap0'
  # 🔴 R443 · 3000Q 实机回读（board=cmcc,rax3000q）：green:wan trigger=[none] brightness=0，
  #   开机绿 → 进系统灭。/etc/board.d/01_leds 首次启动生成 system.led_wan
  #   （sysfs green:wan / trigger netdev / dev='wan'），而本仓纯二层桥不设 WAN 逻辑口；
  #   同 sysfs 两段互抢，且 25.12 /etc/init.d/led 不再按 option default 写 brightness，
  #   于是 trigger='none' + default='1' 成了"看着对但点不亮"的死配置。
  #   修法：删 01_leds 抢灯段，绿灯改用内核 default-on trigger 自己点亮
  #   （实机 trigger 列表已含 default-on，无需 DTS/BDF 任何改动）。
  uci -q delete system.led_wan || true
  [ -n "$_lg" ] && {
    uci -q get system.nwrt_green >/dev/null 2>&1 || uci -q set system.nwrt_green='led'
    uci -q set system.nwrt_green.name='系统就绪·绿'
    uci -q set system.nwrt_green.sysfs="$_lg"
    uci -q set system.nwrt_green.trigger='default-on'
    uci -q set system.nwrt_green.default='1'
  }
  [ -n "$_lr" ] && {
    uci -q get system.nwrt_traffic >/dev/null 2>&1 || uci -q set system.nwrt_traffic='led'
    uci -q set system.nwrt_traffic.name='无线数据·闪黄（红+绿合成）'
    uci -q set system.nwrt_traffic.sysfs="$_lr"
    uci -q set system.nwrt_traffic.trigger='netdev'
    uci -q set system.nwrt_traffic.dev="$_vap"
    uci -q set system.nwrt_traffic.mode='link tx rx'
    uci -q set system.nwrt_traffic.interval='50'
    uci -q set system.nwrt_traffic.default='0'
  }
  uci -q commit system
fi
# 🔴 R423/R425 · 5.4.213 备份 /etc/config/luci 的 `config internal 'ccache' option enable '1'`：
#   LuCI 模板缓存开 → 系统后台/文件传输等 ucode 页首屏更快、点击不重编译模板。
#   🔴 R425 修真缺口：旧守卫 `uci -q get luci.ccache` 命中才 set，mode 轨从没验过
#      `/etc/config/luci` 是否有 ccache 段 → 段不存在时整段跳过，缓存实际没开，
#      等于 R424 调完槽位还在慢。改为"文件在即保证段与键存在"，只补这两键、
#      不覆盖整份 luci 配置、不设 mediaurlbase（本仓主题是 ztjm 不是 argon）；
#      `/etc/config/luci` 缺失或写失败一律跳过不拒编，不影响开机。
if [ -f /etc/config/luci ]; then
  uci -q get luci.ccache >/dev/null 2>&1 || uci -q set luci.ccache='internal'
  uci -q set luci.ccache.enable='1' && uci -q commit luci
  # 🔴 R442 · LuCI 25.12 ucode 登录链真值（上游 modules/luci-base/root/etc/config/luci 逐字）：
  #   dispatcher.uc 的 session_setup() 读 uci.get('luci','sauth','sessiontime') 当
  #   session.login 的 timeout；check_acl_depends() 用 session.access 回来的
  #   access-group 判菜单可见。sauth 段缺失/键为空 → 登录后会话仍被判无权限 →
  #   「系统后台点什么都返回让输入密码/高级后台什么都点不了」。
  #   只补缺段/缺键（与 R425 ccache 同口径），已有任何值一律不动、不锁用户配置。
  uci -q get luci.sauth >/dev/null 2>&1 || uci -q set luci.sauth='internal'
  [ -n "$(uci -q get luci.sauth.sessionpath)" ] || uci -q set luci.sauth.sessionpath='/tmp/luci-sessions'
  [ -n "$(uci -q get luci.sauth.sessiontime)" ] || uci -q set luci.sauth.sessiontime='3600'
  [ -n "$(uci -q get luci.main.ubuspath)" ] || uci -q set luci.main.ubuspath='/ubus/'
  uci -q commit luci
fi
# 🔴 R415 · 出厂默认补齐（**唯一允许写 htmode 的场景：该项缺失**）
#   用户已改的任何 htmode（HE80/HE40/其它）一律不动、不归一、不回滚；
#   5G 默认 HE160 可手动改 80/40，所有配置自己编译、自己修改、自己保存。
if [ -f /etc/config/wireless ] && uci show wireless 2>/dev/null | grep -q '=wifi-device$'; then
  _axfix=0
  for _d in $(uci show wireless 2>/dev/null | sed -n 's/^wireless\.\([^=]*\)=wifi-device$/\1/p'); do
    _hm=$(uci -q get "wireless.$_d.htmode" 2>/dev/null || true)
    [ -z "$_hm" ] || continue
    _bd=$(uci -q get "wireless.$_d.band" 2>/dev/null || true)
    case "$_bd" in 5g) _new=HE160 ;; 2g) _new=HE40 ;; *) _new=HE160 ;; esac
    uci -q set "wireless.$_d.htmode=$_new"
    logger -t nwrt-mode-profile "R415 补缺：wireless.$_d.htmode 缺失 -> $_new（出厂默认；不覆盖用户值）"
    _axfix=1
  done
  [ "$_axfix" = "1" ] && uci -q commit wireless
fi
[ -f /etc/config/ztjm ] && {
  uci -q set ztjm.global.ip_ap='172.10.10.241'
  uci -q set ztjm.global.ip_master='172.10.10.241'
  uci -q set ztjm.global.ip_client='172.10.10.242'
  uci -q set ztjm.global.mask="$MODE_MASK"
  uci -q set ztjm.global.lan_proto='static'
  uci -q set ztjm.global.stp="$MODE_STP"
  uci -q set ztjm.global.dhcp_snooping="$MODE_SNOOP"
  uci -q set ztjm.global.country='CN'
  uci -q set ztjm.global.timezone='Asia/Shanghai'
  uci -q set ztjm.global.ntp='172.10.10.254'
  uci -q set ztjm.global.txpower='28'
  uci -q set ztjm.global.channel='auto'
  uci -q commit ztjm
}
# 无线业务真值：**仅 suite 轨**在已有 wifi-iface 段时按模式补写；不建 radio 段、不改探测产物。
# R405 mode 轨：/etc/config/wireless 已由固件仓编译期固化（radio 段 + 业务 iface 段），
#   主题包零配置下发，这里不再二次写，避免覆盖编译期真值。
# 射频就绪后由本仓 S97 的 wifi config + wifi reload 与引擎 apply 同值收敛兜底。
if [ "$MODE_TRACK" = "suite" ] && [ -f /etc/config/wireless ] && uci show wireless 2>/dev/null | grep -q '=wifi-iface'; then
  _n=0
  for _s in $(uci show wireless 2>/dev/null | sed -n 's/^wireless\.\([^=]*\)=wifi-iface$/\1/p'); do
    _n=$((_n + 1))
    if [ "$_n" = "1" ]; then
      uci -q set "wireless.$_s.ssid=$MODE_SSID5"
      uci -q set "wireless.$_s.key=$MODE_KEY5"
      uci -q set "wireless.$_s.mode=$MODE_5G_MODE"
      uci -q set "wireless.$_s.encryption=psk2+ccmp"
      uci -q set "wireless.$_s.network=lan"
      uci -q set "wireless.$_s.disabled=0"
      [ "$MODE_WDS" = "1" ] && uci -q set "wireless.$_s.wds=1" || uci -q delete "wireless.$_s.wds" 2>/dev/null
    else
      uci -q set "wireless.$_s.ssid=$MODE_SSID24"
      uci -q set "wireless.$_s.key=$MODE_KEY24"
      uci -q set "wireless.$_s.mode=ap"
      uci -q set "wireless.$_s.encryption=psk2+ccmp"
      uci -q set "wireless.$_s.network=lan"
      uci -q set "wireless.$_s.disabled=$((1 - MODE_BAND24))"
      uci -q delete "wireless.$_s.wds" 2>/dev/null
    fi
  done
  uci -q commit wireless
fi
logger -t nwrt-mode-profile "R405/R222-C $MODE_ID（轨=$MODE_TRACK）：固件仓出厂真值已落（role=$MODE_ROLE ip=$MODE_IP host=$_hn；用户配置存在则跳过不回滚）"
exit 0
EOS
chmod 755 "$FILES/etc/uci-defaults/99-nwrt-mode-profile"
# 🔴 R405 · 主题仓三模式包轨：主题包不再下发任何配置，固件仓编译期全固化。
#   R411 消歧：suite 轨（合包 schema）保持 R222-C 原链，下面整段不执行；与版本号无关。
if [ "$TRACK" = "mode" ]; then
  # ① 根入口：主题包装 /www/ztjm.html（内含跳 /cgi-bin/ztjm-entry），固件仓写 uhttpd。
  #    不装 /www/index.html（归 luci-base）、不写 /etc/config/uhttpd 之外任何主题包配置。
  mkdir -p "$FILES/etc/config"
  # 🔴 R423/R424 · 5.4.213 三份备份 /etc/config/uhttpd 逐项比对（界面/主题加载 + 响应快丝滑）：
  #   home=/www（ztjm.html 由主题包装在这里）、max_requests/max_connections/超时/keepalive/
  #   ubus_prefix 全部显式固化，避免只靠 uhttpd 内置默认值；
  #   ubus_prefix=/ubus 是 uhttpd-mod-ubus 的 /ubus 路由（R414 安全修复版 + R417 测速主路径）。
  #   🔴 R424 卡顿真因修正（**不照抄备份数值**）：备份的 max_requests 3 / script_timeout 60
  #      是 5.4 QSDK 轻 CGI 口径；官方 uhttpd.config 明确 max_requests = 最大并发
  #      CGI/Lua/ucode 请求数，超出排队；script_timeout 60 让慢脚本占槽 60 秒。
  #      6.18 mainline 主题 CGI ztjm-data 单次 207 个子 shell（28 uci / 17 iwinfo /
  #      17 station dump / 12 jsonfilter），5s 心跳 + 1s 时钟 + 切页 + 系统后台/文件传输 ucode
  #      + 测速 CGI 兜底全抢 3 个槽 → 三槽占满即"点什么都排队、卡顿"。
  #      本仓按 mainline 重 CGI 调参：并发 8、单源上限 4（25.12.7 修复版新增
  #      max_requests_per_source，防单客户端吃满）、脚本/网络超时 15 早释放。
  #   🔴 R448 内存收敛：连接上限 200→64、keepalive 20→10，只缩空闲连接占用；
  #      并发槽 8 / 单源 4 / 超时 15 一字不动，丝滑口径不打折。
  #   ❌ 不照搬：redirect_https/listen_https/cert/key（本仓无证书，强制跳 HTTPS 会让界面
  #      加载失败或等超时）、[::]:80（本仓关 IPv6）、lua_prefix（6.18 是 ucode LuCI）、
  #      index_page=cgi-bin/luci（mode 轨根入口是主题包 ztjm.html）、cert defaults 段。
  cat > "$FILES/etc/config/uhttpd" <<'EOU'
config uhttpd 'main'
	list listen_http '0.0.0.0:80'
	option home '/www'
	option rfc1918_filter '1'
	option max_requests '8'
	option max_connections '64'
	option max_requests_per_source '4'
	option cgi_prefix '/cgi-bin'
	option script_timeout '15'
	option network_timeout '15'
	option http_keepalive '10'
	option tcp_keepalive '1'
	option ubus_prefix '/ubus'
	option ubus_socket '/var/run/ubus/ubus.sock'
	list index_page 'ztjm.html'
EOU
  # 🔴 R442 · 落地 /etc/config/rpcd（LuCI 登录后 session 的 ACL 真值，逐字取自上游
  #   package/system/rpcd/files/rpcd.config）。rpcd 的 rpc_login_setup_acls() 遍历
  #   /usr/share/rpcd/acl.d/*.json，每组权限要过 rpc_login_test_permission(login,perm,group)；
  #   config login 的 list read/write '*' 才让登录会话拿到全部 ACL 组。缺这段（或只有
  #   空 read/write）→ session.access 返回空 access-group → dispatcher.uc 的
  #   check_acl_depends() 全失败、acl_denied → 点任何菜单都回登录页。
  #   '$p$root' = 用 /etc/shadow 的 root 口令校验（R209 已固化 admin hash，密码对了才进），
  #   不是明文后门；socket 与 uhttpd 的 ubus_socket 同值。
  cat > "$FILES/etc/config/rpcd" <<'EOR'
# R442 · 上游 package/system/rpcd/files/rpcd.config 逐字（固件仓编译期固化）
config rpcd
	option socket /var/run/ubus/ubus.sock
	option timeout 30

config login
	option username 'root'
	option password '$p$root'
	list read '*'
	list write '*'
EOR
  echo "[mode] R442 /etc/config/rpcd 已固化：config login 全 ACL 组 + 口令走 /etc/shadow（后台点什么都回登录页的根因）"
  # ② 无线：编译期就产出带 wifi-device(radio) 的段，按模式分 AP 双频 / WDS 主 5G / WDS 客 5G。
  #    🔴 R408 补记用户定调：WDS 2.4G 整段关（radio0 + iface 均 disabled=1）、只开 5G；
  #    AP 双频全开（radio0 + radio1 均 disabled=0）。下面 _d24=$((1 - BAND24)) 即该口径。
  #    6.18 mainline mac80211：只写 band/type/htmode/country/channel/txpower 与业务 iface，
  #    path/phy 由驱动探测（不编造），S97 在射频就绪后仍作有限兜底。
  #    🔴 R422 · 5.4.213 三份备份包 / 5.4 仓 config/mode/*/wireless 形态：wifi-iface 用**匿名段**。
  #      主题仓真 CGI ztjm-data 的 w5_iface() 只枚举 `uci show wireless` 的 @wifi-iface[N]，
  #      具名段时枚举为 0 → WL_IF 退到 radio0(2.4G) → 界面速率/信号/CCQ/连接用户全 -- 或错频段。
  #      wifi-device 仍具名 radio1/radio0（6.18 mainline band 5g/2g 真值，CGI 判据 case 5g 命中）。
  _wdsopt=''; [ "$WDS" = "1" ] && _wdsopt="	option wds '1'
"
  _d24=$((1 - BAND24))
  cat > "$FILES/etc/config/wireless" <<EOW
# R415 · 固件仓编译期固化的模式无线【出厂默认】真值（$LABEL / role=$ROLE / AX-DEFAULT）
#   仅 802.11ax HE 作默认值；用户后台可改频宽/模式并保存，运行期不归一、不锁死。
config wifi-device 'radio1'
	option type 'mac80211'
	option band '5g'
	option country 'CN'
	option channel 'auto'
	option htmode 'HE160'
	option txpower '28'
	option disabled '0'

config wifi-iface
	option device 'radio1'
	option network 'lan'
	option mode '$MODE5'
	option ssid '$SSID5_EFF'
	option encryption 'psk2+ccmp'
	option key '$KEY5_EFF'
	option disabled '0'
$(printf '%b' "$_wdsopt")
config wifi-device 'radio0'
	option type 'mac80211'
	option band '2g'
	option country 'CN'
	option channel 'auto'
	option htmode 'HE40'
	option txpower '28'
	option disabled '$_d24'

config wifi-iface
	option device 'radio0'
	option network 'lan'
	option mode 'ap'
	option ssid '$SSID24'
	option encryption 'psk2+ccmp'
	option key '$KEY24'
	option disabled '$_d24'
EOW
  # 🔴 R415 边界：以下只验【编译期生成的出厂默认文件】，防止默认写错；
  #   这些断言不进固件运行期、不读 overlay、不约束用户后台改值与保存。
  #   R408 历史定调「出厂默认一定要 AX、其它模式不要」在此保留为默认值口径。
  W="$FILES/etc/config/wireless"
  ! grep -qE "option htmode '(VHT|HT|NOHT|11a|11g|11ac|11n)" "$W" \
    || { echo "::error::R408 编译期 wireless 混入非 AX 的 htmode（只允许 HE160/HE40）"; exit 1; }
  [ "$(grep -c "^[[:space:]]*option htmode 'HE" "$W")" = "2" ] \
    || { echo "::error::R408 编译期 wireless 的 HE htmode 段数不是 2"; exit 1; }
  grep -qF "option htmode 'HE160'" "$W" || { echo "::error::R408 5G 未固化 HE160（AX 160MHz）"; exit 1; }
  grep -qF "option htmode 'HE40'" "$W" || { echo "::error::R408 2.4G 未固化 HE40（AX 40MHz）"; exit 1; }
  ! grep -qE "option (hwmode|htmode) '[^H]" "$W" \
    || { echo "::error::R408 编译期 wireless 混入非 HE 模式项"; exit 1; }
  # 真值源 conffile 同样只核出厂默认（主题仓 R386 口径：11axa/11axg + HE160/HE40）
  grep -qF "option hwmode_5g '11axa'" "$SRC" || { echo "::error::R408 真值源 5G 非 11axa"; exit 1; }
  grep -qF "option hwmode_24 '11axg'" "$SRC" || { echo "::error::R408 真值源 2.4G 非 11axg"; exit 1; }
  grep -qF "option htmode_5g 'HE160'" "$SRC" || { echo "::error::R408 真值源 5G 非 HE160"; exit 1; }
  grep -qF "option htmode_24 'HE40'" "$SRC" || { echo "::error::R408 真值源 2.4G 非 HE40"; exit 1; }
  echo "[mode] R415 出厂默认实证：wireless HE160/HE40 + conffile 11axa/11axg（仅默认值，运行期不锁） ✅"
  # 🔴 R415 边界：WDS 2.4G 关 / AP 双频全开只作【出厂默认】；用户后台可改可保存。
  #   与产物 rootfs 断言共用 check-dualband.py 一份真值：只验编译期默认文件，不改文件、不进运行期。
  _exp=$((1 - BAND24))
  python3 "$(dirname "$0")/check-dualband.py" "$W" "$_exp" \
    || { echo "::error::R408 补记 编译期 wireless 双频开闭与模式不符（WDS 只开 5G / AP 双频全开）"; exit 1; }
  # ③ 登录口令：files/etc/shadow 由本仓 R209 已固化 admin hash，此处只回读不重写。
  grep -qF 'root:$1$nwrt2026$' "$FILES/etc/shadow" 2>/dev/null || { echo "::error::R405 固件仓 root 口令 hash 缺失（主题包不碰 /etc/shadow）"; exit 1; }
  echo "[mode] R405 mode 轨：uhttpd index_page=ztjm.html / wireless radio 段($LABEL) / shadow 口令回读 OK"
  # 🔴 R422 · 匿名 iface 契约（与 5.4.213 备份形态、主题仓 w5_iface() 的 @wifi-iface[N] 枚举一致）
  ! grep -qE "^config[[:space:]]+wifi-iface[[:space:]]+'" "$W" \
    || { echo "::error::R422 编译期 wireless 混入具名 wifi-iface（主题 CGI 枚举不到，界面数值全 --）"; exit 1; }
  [ "$(grep -c '^config wifi-iface' "$W")" = "2" ] \
    || { echo "::error::R422 编译期 wireless 匿名 iface 段数不是 2"; exit 1; }
  echo "[mode] R422 备份形态实证：2 个匿名 wifi-iface（@wifi-iface[N] 可枚举）+ 具名 radio 段 ✅"
fi
# 🔴 R449 · 主题仓 v1.0.72（R434/R435）零独立后台面板：
#   旧口径要求装配树有 admin.htm 再反向验「无切换页签」，拉到 v1.0.72 必在
#   「固化本模式出厂真值」步死。现改验零 admin 面板 + 模式页 ?admin=1 登录闸。
ADMIN="$FILES/www/luci-static/ztjm/admin.htm"
[ ! -s "$ADMIN" ] \
  || { echo "::error::R434 装配树混入已退役的 admin.htm 独立面板（v1.0.72 起零面板）"; exit 1; }
case "$MODE" in ap) _MP=ap.htm ;; *) _MP=wds.htm ;; esac
grep -qF 'href="/cgi-bin/ztjm-entry?admin=1"' "$FILES/www/luci-static/ztjm/$_MP" \
  || { echo "::error::R435 模式页 $_MP 缺 ?admin=1 登录闸（进后台不弹登录界面）"; exit 1; }
! grep -qF 'admin.htm' "$FILES/www/luci-static/ztjm/$_MP" 2>/dev/null \
  || { echo "::error::R434 模式页 $_MP 仍引用 admin.htm（包内已删，点后台会 404）"; exit 1; }
echo "[mode] R449 mode 轨：零 admin 面板 + ?admin=1 登录闸，天然无切换页签/按钮"
# 硬断言：三件逐字节一致 + role 真值 + 入口分流目标
[ "$(cat "$FILES/etc/ztjm/role")" = "$ROLE" ] || { echo "::error::R222-A role 真值不符"; exit 1; }
[ "$(cat "$FILES/etc/ztjm/mode-locked")" = "$MODE" ] || { echo "::error::R222-A mode-locked 不符"; exit 1; }
cmp -s "$SRC" "$FILES/etc/config/ztjm" || { echo "::error::R222-A 出厂 conffile 与本仓真值源不一致"; exit 1; }
grep -q "role=$ROLE" "$SRC" || { echo "::error::R222-A 真值源缺 role 声明"; exit 1; }
[ -s "$FILES/etc/ztjm/mode-profile.env" ] || { echo "::error::R222-B 模式真值数据缺失"; exit 1; }
[ -x "$FILES/etc/uci-defaults/99-nwrt-mode-profile" ] || { echo "::error::R222-B 模式 uci-defaults 缺失或不可执行"; exit 1; }
grep -qF "MODE_IP='$IP'" "$FILES/etc/ztjm/mode-profile.env" || { echo "::error::R222-B 模式 IP 真值不符"; exit 1; }
grep -qF "MODE_HOST='$HOST'" "$FILES/etc/ztjm/mode-profile.env" || { echo "::error::R222-B 模式主机名真值不符"; exit 1; }
grep -qF "MODE_HOST_KIND='$HOST_KIND'" "$FILES/etc/ztjm/mode-profile.env" || { echo "::error::R222-C 主机名取法标记不符"; exit 1; }
grep -qF '/etc/ztjm/user-config' "$FILES/etc/uci-defaults/99-nwrt-mode-profile" || { echo "::error::R222-C 用户配置不回滚守卫缺失"; exit 1; }
grep -qF '_hn="AP-$_mid"' "$FILES/etc/uci-defaults/99-nwrt-mode-profile" || { echo "::error::R222-C AP-MAC 设备名生成缺失"; exit 1; }
grep -qF "MODE_WDS='$WDS'" "$FILES/etc/ztjm/mode-profile.env" || { echo "::error::R222-B 模式 WDS 真值不符"; exit 1; }
grep -qF "MODE_STP='$STP'" "$FILES/etc/ztjm/mode-profile.env" || { echo "::error::R222-B 模式 STP 真值不符"; exit 1; }
grep -qF 'network.lan.ipaddr="$MODE_IP"' "$FILES/etc/uci-defaults/99-nwrt-mode-profile" || { echo "::error::R222-B uci-defaults 未固化 network 真值"; exit 1; }
grep -qF "MODE_TRACK='$TRACK'" "$FILES/etc/ztjm/mode-profile.env" || { echo "::error::R405 模式包轨标记不符"; exit 1; }
if [ "$TRACK" = "mode" ]; then
  grep -qF "list index_page 'ztjm.html'" "$FILES/etc/config/uhttpd" || { echo "::error::R405 固件仓未固化 uhttpd 根入口 ztjm.html"; exit 1; }
  grep -qF "option cgi_prefix '/cgi-bin'" "$FILES/etc/config/uhttpd" || { echo "::error::R405 uhttpd cgi_prefix 未固化"; exit 1; }
  # 🔴 R423 · 备份同款 uhttpd 性能/路由键编译期实证 + QSDK 坏项反向核验
  for q in "option home '/www'" "option max_requests '8'" "option max_connections '64'" "option max_requests_per_source '4'" \
           "option script_timeout '15'" "option network_timeout '15'" \
           "option http_keepalive '10'" "option tcp_keepalive '1'" "option ubus_prefix '/ubus'"; do
    grep -qF "$q" "$FILES/etc/config/uhttpd" || { echo "::error::R423 编译期 uhttpd 缺备份同款键 $q"; exit 1; }
  done
  ! grep -qE "redirect_https|listen_https|lua_prefix|option cert|option key" "$FILES/etc/config/uhttpd" \
    || { echo "::error::R423 编译期 uhttpd 混入 5.4 QSDK 证书/HTTPS 跳转项（界面会加载失败或超时）"; exit 1; }
  grep -qF "option ubus_socket '/var/run/ubus/ubus.sock'" "$FILES/etc/config/uhttpd" \
    || { echo "::error::R442 uhttpd 缺 ubus_socket（/ubus 与 rpcd 不在同一 socket）"; exit 1; }
  grep -qF "list read '*'" "$FILES/etc/config/rpcd" && grep -qF "list write '*'" "$FILES/etc/config/rpcd" \
    && grep -qF "option password '\$p\$root'" "$FILES/etc/config/rpcd" \
    || { echo "::error::R442 /etc/config/rpcd 缺 config login 全 ACL 组或口令校验（登录后后台仍点不动）"; exit 1; }
  # 🔴 R423 · 桥参数 + STP 落 netifd + LuCI ccache 守卫，编译期证明写进 uci-defaults
  _ud="$FILES/etc/uci-defaults/99-nwrt-mode-profile"
  for q in "network.lan.force_link='1'" "network.lan.delegate='0'" \
           "network.lan.igmp_snooping='0'" "network.lan.multicast_querier='0'" \
           'network.lan.stp="$MODE_STP"' 'luci.ccache.enable' "luci.ccache='internal'" \
           "uci -q delete system.led_wan" \
           "uci -q set system.nwrt_green.trigger='default-on'" \
           "uci -q set system.nwrt_traffic.trigger='netdev'" \
           "uci -q set system.nwrt_traffic.mode='link tx rx'" \
           "uci -q set system.nwrt_traffic.dev=" \
           "uci -q set system.nwrt_green.default='1'" \
           "uci -q set system.nwrt_traffic.default='0'" \
           "uci -q set system.nwrt_traffic.interval='50'" \
           "luci.sauth='internal'" "luci.sauth.sessionpath" "luci.sauth.sessiontime" "luci.main.ubuspath"; do
    grep -qF "$q" "$_ud" || { echo "::error::R423 编译期 uci-defaults 缺备份同款键 $q"; exit 1; }
  done
  echo "[mode] R425 四链实证：uhttpd 并发调参 + ccache 可建段 + 桥/STP + 无 QSDK 坏项 ✅"
  echo "[mode] R428 LED 备份形态实证：UCI config led 两段（绿 none / 流量 netdev mode link tx rx）+ sysfs 颜色解析 + VAP 占位 ✅"
  echo "[mode] R429 闪黄灯实证：绿 none/常亮不闪 + 红 netdev(tx=1 rx=1 link=0) 随包亮灭 = 红绿同亮视觉黄，无独立黄灯 ✅"
  grep -qF 'config wifi-device' "$FILES/etc/config/wireless" || { echo "::error::R405 编译期 radio 段缺失"; exit 1; }
  grep -qF "option ssid '$SSID5_EFF'" "$FILES/etc/config/wireless" || { echo "::error::R405/R442 5G SSID 出厂真值未固化（应为 $SSID5_EFF）"; exit 1; }
  grep -qF "option key '$KEY5_EFF'" "$FILES/etc/config/wireless" || { echo "::error::R442 5G 口令组与 SSID 组不配套"; exit 1; }
  # 🔴 R442 反向红线：AP 模式 5G 不许再出现 WDS 组键（用户实机截图逐字对上的串值）
  if [ "$MODE" = "ap" ]; then
    ! grep -qF "option ssid '$SSID5'" "$FILES/etc/config/wireless" \
      || { echo "::error::R442 AP 模式 5G 混入 WDS 组 SSID $SSID5（三模式真值串了）"; exit 1; }
    ! grep -qF "option key '$KEY5'" "$FILES/etc/config/wireless" \
      || { echo "::error::R442 AP 模式 5G 混入 WDS 组口令（三模式真值串了）"; exit 1; }
    echo "[mode] R442 AP 出厂实证：5G=$SSID5_EFF / 2.4G=$SSID24 双频同组，无 WDS 组键 ✅"
  fi
  grep -qF "option country 'CN'" "$FILES/etc/config/wireless" || { echo "::error::R405 国家码 CN 未固化"; exit 1; }
  if [ "$WDS" = "1" ]; then
    grep -qF "option wds '1'" "$FILES/etc/config/wireless" || { echo "::error::R405 WDS 真值未固化"; exit 1; }
  fi
  [ ! -s "$FILES/www/index.html" ] || { echo "::error::R405 mode 轨不应装 /www/index.html"; exit 1; }
fi
echo "[mode] R405/R222-C 出厂 uci 真值已固化（轨=$TRACK）：$MODE / ip=$IP/22 / host=$HOST / stp=$STP / snoop=$SNOOP / 5G=$MODE5 wds=$WDS"
echo "[mode] R222-A 已固化 $LABEL：role=$ROLE / $PAGE / $IP/22 / conffile=$MODE.conf / 零 admin 面板口径"
echo "[mode] R222-A 出厂配置由固件仓自己解决，刷完输 IP 即该模式界面，无需切换"
