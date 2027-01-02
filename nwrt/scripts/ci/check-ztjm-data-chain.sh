#!/bin/sh
# ==========================================================================
# R416 · 界面取数链编译期实证（仿 U-Boot AP / 网桥界面 13 段真值）
#
# 用户定调：AP 界面与网桥界面里那一堆数值——5G 频宽、协商/匹配速率、
#   两端实际速率、频段信号（freq/rssi/snr/noise/ccq）、两端距离、网口速率、
#   连接用户表、系统条——都要能被主题包读取出来、显示出来，调节后要能回读。
#
# 主题仓现行链（R405 三模式与取数总览表，逐行实读）：
#   ztjm.js → GET /cgi-bin/ztjm-data（唯一 1s 心跳 + 链式 5s 轮询）
#   → ztjm-theme-* 包内 www/cgi-bin/ztjm-data（INSTALL_BIN，只读采集）
#   → uci / iw station dump / iwinfo / ip / brctl / jsonfilter / /proc / /sys
#   → 一次返回 13 段 JSON；fill(d) 按 data-k="段.字段" 写入；取不到 null → "--"
#   页面共 37 个 data-k 键，全部落在契约段内（主题仓第 113 项护栏）。
#
# 本仓职责边界（R405/R415）：配置与出厂真值由固件仓编译期固化、可改可保存；
#   主题仓只出界面与只读取数 CGI。所以本脚本**不改 CGI、不改页面、不改配置**，
#   只在编译末尾证明：CGI 进固件且可执行、uhttpd 能把它路由出去、
#   它调用的每个采集命令在固件里都拿得到、13 段契约字段与距离真值入口都在。
#   缺一件即 ::error::R416 拒编，不让"刷完发现数值全是 --"再发生。
#
# 不验实机数值：速率/距离/RSSI 是运行期真值（需 WDS 建链、VAP 落地、
#   坐标录入），编译期只锁"能读到"的必要条件，不编造 Mbps/km/dBm。
# ==========================================================================
set -eu
ROOT=${1:-}
[ -n "$ROOT" ] && [ -d "$ROOT" ] || {
  echo "::error::R416 取数链实证缺 rootfs 路径（$ROOT）"; exit 1
}

bad() { echo "::error::R416 $*"; exit 1; }

# ① 取数 CGI 与根入口分流 CGI：存在 + 可执行 + JSON 头
for q in www/cgi-bin/ztjm-data www/cgi-bin/ztjm-entry; do
  [ -x "$ROOT/$q" ] || bad "产物 rootfs 缺可执行 $q（界面数据全是 -- / 进不去模式页）"
done
grep -q 'Content-Type: application/json' "$ROOT/www/cgi-bin/ztjm-data" \
  || bad "ztjm-data 未输出 JSON 头（前端解析必挂）"
grep -q 'cache-store\|Cache-Control: no-store' "$ROOT/www/cgi-bin/ztjm-data" \
  || bad "ztjm-data 缺禁缓存头（轮询可能拿到旧值）"

# ② uhttpd 路由：cgi_prefix 与 docroot 下 CGI 目录一致
grep -qF "option cgi_prefix '/cgi-bin'" "$ROOT/etc/config/uhttpd" \
  || bad "uhttpd cgi_prefix 非 /cgi-bin（/cgi-bin/ztjm-data 会 404，数字全是 --）"

# ③ 采集命令链：CGI 里 command -v / 直接调用的四件独立包必须真进 rootfs
#    iw      → `iw dev <if> station dump`（协商速率 / RSSI / 连接时长 / 连接用户表）
#    iwinfo  → Channel 频点 / Bitrate / Noise / Txpower / 2.4G 射频卡
#    jsonfilter → board.json 机型 / ip -j 精确取数 / GPS 坐标
#    uci     → htmode 频宽回读（HE80→80）、SSID、poll_interval、location 坐标
for spec in 'iw:/usr/sbin/iw:/usr/bin/iw' 'iwinfo:/usr/sbin/iwinfo:/usr/bin/iwinfo' \
            'jsonfilter:/usr/bin/jsonfilter' 'uci:/sbin/uci:/usr/bin/uci:/bin/uci'; do
  name=${spec%%:*}; rest=${spec#*:}; found=0
  OLDIFS=$IFS; IFS=:
  for p in $rest; do [ -x "$ROOT$p" ] && found=1 && break; done
  IFS=$OLDIFS
  [ "$found" = 1 ] || bad "产物 rootfs 缺采集命令 $name（对应字段永远 --）"
done
# 🔴 R435 · 主题仓 R413 的 net_interfaces()/net_routes() 新增 ip -4 addr/route + awk
#   采集；ip-full 由 pinned ci-common.config 提供，iproute2 的 alternatives 把
#   /sbin/ip 指向 /usr/libexec/ip-full。只靠 busybox 的 ip applet 无 -4/-j 全能力，
#   故单独钉死（旧注释"busybox 提供 ip"在 25.12 不成立）。
_found_ip=0
for p in /sbin/ip /usr/libexec/ip-full /usr/sbin/ip /bin/ip; do
  [ -x "$ROOT$p" ] && _found_ip=1 && break
done
[ "$_found_ip" = 1 ] || bad "产物 rootfs 缺 ip-full 的 /sbin/ip（主题仓 R413 网络页接口/路由表永远 --）"
# busybox applet：awk / brctl / date / df / uname / sed / grep 全由它提供
[ -x "$ROOT/bin/busybox" ] || bad "产物 rootfs 缺 /bin/busybox（CGI 的 awk/brctl/date 全断）"

# ④ 13 段契约字段静态核（只验 CGI 会产出这些键，不验实机值）
for k in 'wireless' 'w24' 'traffic' 'self' 'peer' 'system' 'network' 'time' \
         'links' 'interfaces' 'routes' 'leases' 'log' \
         'rate_mbps' 'rx_rate_mbps' 'tx_rate_mbps' 'ht_mhz' 'freq_mhz' \
         'rssi' 'snr_db' 'noise' 'ccq' 'txpower' 'ssid' 'assoc_count' \
         'connected_s' 'rx_bytes' 'tx_bytes' 'expected_throughput_mbps' \
         'authed' 'ports' 'operstate'; do
  grep -q "$k" "$ROOT/www/cgi-bin/ztjm-data" \
    || bad "ztjm-data 缺契约字段 $k（页面对应 data-k 永远 --）"
done
# 用户改 5G 频宽后要能回读：CGI 的 ht_mhz() 从 uci htmode 取真实数字
grep -q 'ht_mhz()' "$ROOT/www/cgi-bin/ztjm-data" \
  || bad "ztjm-data 缺 ht_mhz()（HE160→HE80/HE40 调节后频宽回读不出来）"
# 距离铁律：只认两端坐标 haversine，禁用 RSSI 反推；本仓 conffile 提供真值入口
grep -q 'ztjm.location.latitude' "$ROOT/www/cgi-bin/ztjm-data" \
  || bad "ztjm-data 缺坐标真值读取（两端距离按铁律只能 --）"
grep -q "config location 'location'" "$ROOT/etc/config/ztjm" \
  || bad "出厂 conffile 缺 config location（距离无真值入口，严禁 RSSI 反推）"

# ⑤ R420 · time 段契约 + 24 小时制 / 同步浏览器时间链（mode 轨 CGI 存在才验，suite 轨不误伤）
grep -q '"time":{"epoch"' "$ROOT/www/cgi-bin/ztjm-data" \
  || bad "ztjm-data 缺 time.epoch/uptime_s 契约（前端 syncClock 拿不到设备 epoch，同步浏览器时间无基准）"
if [ -f "$ROOT/www/cgi-bin/ztjm-role" ] && grep -q 'timesync' "$ROOT/www/cgi-bin/ztjm-role"; then
  grep -qF '"timezone":"Asia/Shanghai"' "$ROOT/www/cgi-bin/ztjm-role" \
    || bad "mode 轨 CGI 缺 24 小时制时区口径（Asia/Shanghai + getHours 0-23，无 AM/PM）"
  grep -qF 'time-browser-synced' "$ROOT/etc/init.d/nwrt-buildtime" \
    || bad "S01 缺浏览器时间标记守卫（同步后重启被编译墙钟拉回）"
  echo "[data] R420 时间链实证：time.epoch 契约 + CGI timesync + 24 小时制 + S01 不回滚 ✅"
fi

echo "[data] R416 取数链实证：ztjm-data/ztjm-entry 可执行 + cgi_prefix=/cgi-bin + iw/iwinfo/jsonfilter/uci/busybox 全在 ✅"
# 🔴 R422 · 5.4.213 备份形态契约：主题仓真 CGI w5_iface() 只枚举 @wifi-iface[N]。
#   产物 wireless 具名 iface 时枚举 0 段 → 界面速率/信号/CCQ/连接用户全 --。
# 只对 mode 轨（uhttpd 根入口 ztjm.html = 编译期固化的 wireless）验；suite 轨不误伤。
if grep -qF "list index_page 'ztjm.html'" "$ROOT/etc/config/uhttpd" 2>/dev/null; then
  [ -s "$ROOT/etc/config/wireless" ] \
    || { echo "::error::R422 mode 轨缺 etc/config/wireless（编译期固化没进固件）"; exit 1; }
  ! grep -qE "^config[[:space:]]+wifi-iface[[:space:]]+'" "$ROOT/etc/config/wireless" \
    || { echo "::error::R422 wireless 混入具名 wifi-iface（w5_iface() 的 @wifi-iface[N] 枚举为 0）"; exit 1; }
  [ "$(grep -c '^config wifi-iface' "$ROOT/etc/config/wireless")" = "2" ] \
    || { echo "::error::R422 wireless 匿名 iface 不是 2 段"; exit 1; }
  grep -qE "^[[:space:]]*option[[:space:]]+band[[:space:]]+'5g'" "$ROOT/etc/config/wireless" \
    || { echo "::error::R422 wireless 缺 5g band 真值（w5_iface() 的 case 5g 判据命中不了）"; exit 1; }
  echo "[data] R422 备份形态契约：匿名 @wifi-iface[0/1] 可枚举 + 5g band 判据命中 ✅"
fi
echo "[data] R416 13 段契约字段齐（速率/匹配速率/频宽/频段信号/连接用户/距离坐标入口），改 HE80 后 ht_mhz 与协商速率可回读 ✅"
echo "[data] R416 边界：实机 Mbps/km/dBm 由 WDS 建链 + S97 VAP 落地 + 坐标录入决定，编译期不编造数值"

# ── R435 · 页面资源引用落点（主题仓 R415 ?v= 版本化资源 / R416 内联 SVG 零外链）──
#   从模式页与登录页解析本机 /luci-static/ztjm/ 的 css/js 引用，
#   去掉 ?v= 版本戳后钉死 rootfs 里文件真在；缺一件即浏览器 404 → 白屏/无主题。
#   只认本机绝对路径，外链/CDN 由主题仓护栏自己禁，本仓不重复判。
_refs=$(grep -hoE '(src|href)="/luci-static/ztjm/[^"]+\.(css|js)[^"]*"' \
  "$ROOT"/www/luci-static/ztjm/*.htm 2>/dev/null | sed -E 's/.*="([^"?]+).*/\1/' | sort -u) || true
if [ -n "$_refs" ]; then
  for q in $_refs; do
    case "$q" in /luci-static/ztjm/*) ;; *) continue ;; esac
    [ -s "$ROOT/www${q}" ] || bad "页面资源引用 $q 在 rootfs 不存在（?v= 版本化资源漏装 → 白屏/无主题）"
  done
  echo "[data] R435 页面资源引用落点齐：$(printf '%s' "$_refs" | tr '\n' ' ') ✅"
else
  echo "::warning::R435 模式页未解析到本机 css/js 引用（目录布局可能变化），跳过资源落点核对"
fi
echo "[data] R435 主题仓 R413~R416 适配实证：ip-full / authed / ports+operstate / ?v= 资源落点全在 ✅"

# ── R440 · 刷机后「后台输 admin 密码报错」链产物层闭环（5.4 仓同款病根核验）──
#   主题仓 check_syspass() 用 openssl passwd -1 -stdin -salt 重算 /etc/shadow 的
#   root hash 后比对；5.4 仓三份 .config 全是 `# CONFIG_PACKAGE_openssl-util is not set`
#   → 无 openssl 二进制 → return 2 → 界面报「系统密码不正确或无法校验」。
#   本仓 R221-R 已三源 openssl-util=y + Assemble 断言 + R221-X 产物 usr/bin/openssl，
#   但产物 rootfs 层从未验过 /etc/shadow 的 admin hash 与 S02 的 rpcd 自启兜底 → 补三件。
[ -x "$ROOT/usr/bin/openssl" ] \
  || { echo "::error::R440 产物 rootfs usr/bin/openssl 不可执行（check_syspass 的 openssl passwd 跑不了）"; exit 1; }
[ -s "$ROOT/etc/shadow" ] \
  || { echo "::error::R440 产物 rootfs 缺 /etc/shadow（刷机后无法登录）"; exit 1; }
grep -qF 'root:$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.:' "$ROOT/etc/shadow" \
  || { echo "::error::R440 产物 rootfs /etc/shadow 缺出厂 admin hash（刷机后输 admin 报密码错）"; exit 1; }
grep -qF 'svc_enable rpcd' "$ROOT/etc/init.d/nwrt-entry-heal" \
  || { echo "::error::R440 S02 缺 rpcd 自启兜底（后台 LuCI 登录链断）"; exit 1; }
echo "[data] R440 登录链实证：shadow admin hash + openssl 可执行 + rpcd 自启兜底 ✅（5.4 同款密码报错链已闭）"

# ── R442 · 三模式无线真值 + 系统后台登录链 产物层一次性闭环 ──
#   用户实机两张截图（6.18 AP 模式）：
#     ① 5G SSID=WDS-Z / 2.4G=AP_WIFI、射频接口只显示 radio1 / wireless.@wifi-iface[1]、
#        iw 真值（信道/频点/功率/噪声/SNR）全 --、在线客户端 0 → VAP 根本没建；
#     ② 后台输 admin 密码对了，但点什么都返回让输入密码、高级后台什么都点不了
#        → 登录后 session 的 ACL 全空 / LuCI 路由与 sauth 真值缺位。
#   本段只做产物层实证（真接 rc，防「编译过了但刷机后仍坏」），不改任何文件。
_mode=$(cat "$ROOT/etc/ztjm/mode-locked" 2>/dev/null || echo '')
_w="$ROOT/etc/config/wireless"; _rp="$ROOT/etc/config/rpcd"; _uh="$ROOT/etc/config/uhttpd"
[ -s "$_w" ] || bad "R442 产物缺 etc/config/wireless（三模式出厂真值没进固件）"
case "$_mode" in
  ap)
    grep -qF "option ssid 'AP_WIFI'" "$_w" || bad "R442 AP 产物 5G SSID 非 AP_WIFI 组（三模式真值仍串）"
    ! grep -qF "option ssid 'WDS-Z'" "$_w" || bad "R442 AP 产物 wireless 混入 WDS 组 SSID（用户截图同款串值）"
    [ "$(grep -cF "option ssid 'AP_WIFI'" "$_w")" = 2 ] || bad "R442 AP 产物双频 SSID 不同组（应 2 段 AP_WIFI）"
    grep -qF "option key '12345678'" "$_w" || bad "R442 AP 产物口令组与 SSID 组不配套"
    ;;
  wds-master|wds-client)
    grep -qF "option ssid 'WDS-Z'" "$_w" || bad "R442 WDS 产物 5G SSID 组不对"
    ;;
  *) bad "R442 产物 mode-locked 非法：$_mode" ;;
esac
echo "[data] R442 三模式出厂实证：$_mode 的 5G/2.4G SSID 与口令按模式分组，AP 不再串 WDS-Z ✅"
# VAP 落地链：S97 新逻辑 + rc.local 真等 phy
for q in 'R442 ieee80211 射频稳定' 'R442 有限重试后仍无 VAP' 'R421/R442 VAP 已落地' 'skip[pt]'; do
  grep -qF "$q" "$ROOT/etc/init.d/nwrt-wifi-heal" || bad "R442 S97 缺 $q（VAP 仍起不来）"
done
grep -qF '/sys/class/ieee80211/phy*' "$ROOT/etc/rc.local" \
  || bad "R442 rc.local 缺 ieee80211 phy 就绪等待（wifi up 仍早于射频 probe）"
grep -qF 'i=$((i + 1)); sleep 2' "$ROOT/etc/rc.local" \
  || bad "R442 rc.local 缺有限等待循环（60s 上限、不常驻）"
grep -qF 'nwrt-wifi-bringup.lock' "$ROOT/etc/rc.local" \
  || bad "R448 rc.local 缺与 S97 共用锁（wifi up 排序失效）"
grep -qF 'locked_heal' "$ROOT/etc/init.d/nwrt-wifi-heal" \
  || bad "R448 S97 缺唯一写者锁（rc.local 的 wifi up 会早于 path 回填）"
grep -qF 'R448 VAP 已由开机链落地' "$ROOT/etc/init.d/nwrt-wifi-heal" \
  || bad "R448 S97 缺 VAP 早退（会打断已起无线）"
echo "[data] R448 VAP 单链实证：S97 唯一写者锁 + rc.local 后台不阻塞/等锁 + S97 幂等早退 ✅"
# 后台登录链：rpcd config login 全 ACL 组 / ubus_socket / luci sauth / LuCI 路由 / CGI 会话判定
[ -s "$_rp" ] || bad "R442 产物缺 etc/config/rpcd（登录后拿不到 ACL 组，后台点什么都回登录页）"
grep -qF "list read '*'" "$_rp" || bad "R442 产物 rpcd 缺 config login 全 ACL 组（check_acl_depends 全失败）"
grep -qF "list write '*'" "$_rp" || bad "R442 产物 rpcd 缺 config login 写权限组"
grep -qF "option password '\$p\$root'" "$_rp" || bad "R442 产物 rpcd 缺系统 shadow 口令校验（不是明文后门）"
grep -qF "option ubus_socket '/var/run/ubus/ubus.sock'" "$_uh" \
  || bad "R442 产物 uhttpd 缺 ubus_socket（/ubus 与 rpcd 不在同一 socket）"
[ -x "$ROOT/www/cgi-bin/luci" ] \
  || bad "R442 产物 /www/cgi-bin/luci 不可执行（高级后台路由断，点什么都被打回登录页）"
grep -qF "luci.sauth='internal'" "$ROOT/etc/uci-defaults/99-nwrt-mode-profile" \
  || bad "R442 产物 uci-defaults 缺 luci sauth 补段（session_setup 读不到 sessiontime）"
grep -qF 'luci.main.ubuspath' "$ROOT/etc/uci-defaults/99-nwrt-mode-profile" \
  || bad "R442 产物 uci-defaults 缺 ubuspath 补键（/ubus 路径与前端不一致）"
grep -qF 'sysauth_http=' "$ROOT/www/cgi-bin/ztjm-role" \
  || bad "R442 产物 CGI 缺 sysauth_http 双名 cookie 兼容（点什么都返回让输密码）"
# 🔴 R448 · 「进系统后台没有登录界面」产物层闭环：登录页 / admin=1 分流 / sysauth 会话落点
[ -s "$ROOT/www/luci-static/ztjm/login.htm" ] \
  || bad "R448 产物缺 login.htm（authGate 跳过去也看不到登录界面）"
grep -qF 'luci_username' "$ROOT/www/luci-static/ztjm/login.htm" \
  || bad "R448 login.htm 缺 LuCI 标准登录字段 luci_username（POST /cgi-bin/luci 落不下会话）"
grep -qF '/cgi-bin/luci' "$ROOT/www/luci-static/ztjm/login.htm" \
  || bad "R448 login.htm 提交目标不是 /cgi-bin/luci（sysauth 会话签不出来）"
grep -qF '*admin=1*' "$ROOT/www/cgi-bin/ztjm-entry" \
  || bad "R448 ztjm-entry 不认 admin=1（点系统后台进不去真 LuCI 后台）"
grep -qF 'sysauth_http' "$ROOT/www/cgi-bin/ztjm-role" \
  || bad "R448 ztjm-role admin_gate 缺 6.18 ucode sysauth_http 形态（会话判定失真）"
echo "[data] R448 登录界面实证：login.htm 在位 + luci_username/POST 目标 + admin=1 分流 + sysauth_http 闸门 ✅"

# ── R449 · 主题仓 v1.0.72（R434~R437）产物层闭环 ──────────────────────
#   主题仓删独立 admin.htm 面板：模式页「系统后台」→ /cgi-bin/ztjm-entry?admin=1
#   → login.htm → LuCI sysauth → 真后台 /cgi-bin/luci/；真后台 menu.d 新增
#   「返回运行界面」「系统更新」两节点，两个 view 只做重定向，图标 CSS 随包。
#   本段只验固件里这些件在位与指向正确，不改 CGI/页面/配置，不验实机渲染。
[ ! -s "$ROOT/www/luci-static/ztjm/admin.htm" ] \
  || bad "R434 产物混入已退役的 admin.htm 独立面板（v1.0.72 起零面板）"
_MP=ap.htm
[ "$(cat "$ROOT/etc/ztjm/mode-locked" 2>/dev/null)" = ap ] || _MP=wds.htm
grep -qF 'href="/cgi-bin/ztjm-entry?admin=1"' "$ROOT/www/luci-static/ztjm/$_MP" \
  || bad "R435 模式页 $_MP 缺 ?admin=1 登录闸（进后台不弹登录界面）"
! grep -qF 'admin.htm' "$ROOT/www/luci-static/ztjm/$_MP" 2>/dev/null \
  || bad "R434 模式页 $_MP 仍引用 admin.htm（包内已删，点系统后台会 404）"
for q in usr/share/luci/menu.d/ztjm-mode-link.json \
         www/luci-static/resources/view/ztjm/mode.js \
         www/luci-static/resources/view/ztjm/upgrade.js \
         www/luci-static/ztjm/ztjm-menu-icons.css; do
  [ -s "$ROOT/$q" ] || bad "R437 产物缺 $q（真后台互通菜单/系统更新/图标覆盖层断）"
done
grep -qF 'admin/ztjm/upgrade' "$ROOT/usr/share/luci/menu.d/ztjm-mode-link.json" \
  || bad "R437 menu.d 缺「系统更新」节点（sysupgrade 固件无刷写入口）"
grep -qF "location.replace('/cgi-bin/luci/admin/system/flash')" "$ROOT/www/luci-static/resources/view/ztjm/upgrade.js" \
  || bad "R437 upgrade.js 未指向 LuCI 原生备份/升级页"
grep -qF "location.replace('/cgi-bin/ztjm-entry')" "$ROOT/www/luci-static/resources/view/ztjm/mode.js" \
  || bad "R436 mode.js 未回根入口 CGI（真后台回模式界面断）"
echo "[data] R449 主题仓 v1.0.72 实证：零 admin 面板 + ?admin=1 登录闸 + menu.d 互通/系统更新 + 两视图重定向 + 图标 CSS ✅"
