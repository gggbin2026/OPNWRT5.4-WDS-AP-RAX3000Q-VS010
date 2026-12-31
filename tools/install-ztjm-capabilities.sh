#!/bin/sh
# R416 · 编译期把「测速能力件」装进 openwrt/files/（用户口径：所有配置/能力由固件仓做）。
#   主题仓 R405 三模式包只给仿 UBNT 显示界面 + 13 段只读取数；点「测速」的两条路
#   （ubus ztjm.speed / /cgi-bin/ztjm-role?speed=1）它都不带，本仓在接线步补齐：
#     www/cgi-bin/ztjm-role          测速 CGI（兼对端 serve=1 一次性服务端入口）
#     usr/libexec/rpcd/ztjm          ubus 对象 ztjm 的 speed 方法
#     usr/lib/rpcd/acl.d/ztjm.json   未登录/LuCI 会话放行 speed
#     usr/lib/ztjm/ztjm-speed.sh     共享测速实现（严格 IPv4 / 目录锁 / iperf3 真值）
#     usr/lib/ztjm/ztjm-net-tools.sh  R430 共享 Ping / 踢除 / 时间同步真值实现
#     www/cgi-bin/ztjm-time-sync   浏览器时间同步 CGI（R419：date -s + 同步标记，不回弹）
#   iperf3 二进制与 luci-app-filebrowser 文件传输插件由三份 .config 编译期 =y 装进镜像，
#   并由 check-no-protocols.py 的 KEEP 锁死；本脚本只做「包策略真值回读 + 能力件落地」。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
SRC="$WS/tools/ztjm-capabilities"
FILES="$WS/openwrt/files"
say(){ echo "[r416-cap] $*"; }

[ -d "$SRC" ] || { echo "::error::[r416-cap] 缺能力件源目录 $SRC"; exit 1; }
[ -d "$FILES" ] || { echo "::error::[r416-cap] 缺装配树 $FILES（拉包步未落地）"; exit 1; }

# ① 包策略真值回读：测速二进制 + 文件传输插件 + 上传口依赖，三份 .config 全 =y
PKG='iperf3 luci-app-filebrowser luci-app-opkg cgi-io luci-compat rpcd-mod-file uhttpd-mod-ubus rpcd jsonfilter curl'
for c in "$WS"/config/.config.vs010 "$WS"/config/.config.rax3000q "$WS"/config/.config.3000d-ci; do
  [ -f "$c" ] || { echo "::error::[r416-cap] 缺 .config $c"; exit 1; }
  for p in $PKG; do
    grep -q "^CONFIG_PACKAGE_${p}=y" "$c" || {
      echo "::error::[r416-cap] $(basename "$c") 缺 CONFIG_PACKAGE_${p}=y（测速/文件传输能力断链）"; exit 1; }
  done
done
say "✅ 三份 .config 的测速二进制 / 文件传输插件 / 上传口 $(echo $PKG|wc -w) 项全 =y（KEEP 已锁死）"

# ② 能力件按相对路径落地（不改主题包任何文件；同名件本仓唯一写者）
KEY='www/cgi-bin/ztjm-role www/cgi-bin/ztjm-time-sync usr/libexec/rpcd/ztjm usr/lib/rpcd/acl.d/ztjm.json usr/lib/ztjm/ztjm-speed.sh usr/lib/ztjm/ztjm-net-tools.sh'
n=0
for k in $KEY; do
  [ -f "$SRC/$k" ] || { echo "::error::[r416-cap] 缺能力件 $k"; exit 1; }
  d="$FILES/$(dirname "$k")"; mkdir -p "$d"
  cp "$SRC/$k" "$FILES/$k"; n=$((n+1))
done
chmod 755 "$FILES/www/cgi-bin/ztjm-role" \
           "$FILES/www/cgi-bin/ztjm-time-sync" \
           "$FILES/usr/libexec/rpcd/ztjm" \
           "$FILES/usr/lib/ztjm/ztjm-speed.sh" \
           "$FILES/usr/lib/ztjm/ztjm-net-tools.sh"
chmod 644 "$FILES/usr/lib/rpcd/acl.d/ztjm.json"

# ③ 装配树硬回读：缺件 / 不可执行 / ACL 没放行 speed 一律拒编
for k in $KEY; do
  [ -s "$FILES/$k" ] || { echo "::error::[r416-cap] 装配树缺 $k"; exit 1; }
done
for k in www/cgi-bin/ztjm-role usr/libexec/rpcd/ztjm usr/lib/ztjm/ztjm-speed.sh usr/lib/ztjm/ztjm-net-tools.sh; do
  [ -x "$FILES/$k" ] || { echo "::error::[r416-cap] $k 不可执行（点测速会出 500/无结果）"; exit 1; }
done
grep -q '"speed"' "$FILES/usr/lib/rpcd/acl.d/ztjm.json" || {
  echo "::error::[r416-cap] ACL 未放行 ztjm.speed（ubus 主路径不可达）"; exit 1; }
grep -q '"ping"' "$FILES/usr/lib/rpcd/acl.d/ztjm.json" && grep -q '"kick"' "$FILES/usr/lib/rpcd/acl.d/ztjm.json" || {
  echo "::error::[r430-cap] ACL 未放行 ztjm.ping / ztjm.kick（Ping 窗口与退出按钮不可达）"; exit 1; }
grep -q 'iperf3 -s -1 -D' "$FILES/usr/lib/ztjm/ztjm-speed.sh" || {
  echo "::error::[r416-cap] 缺一次性服务端 -1 口径（会留常驻守护）"; exit 1; }
# R419：浏览器时间同步 CGI 在位且可执行（用户口径：能同步、不能关掉）
[ -x "$FILES/www/cgi-bin/ztjm-time-sync" ] || {
  echo "::error::[r419-cap] 缺可执行 /cgi-bin/ztjm-time-sync（浏览器时间同步不可用）"; exit 1; }
grep -q 'date -s' "$FILES/www/cgi-bin/ztjm-time-sync" && grep -q '/etc/ztjm-time-synced' "$FILES/www/cgi-bin/ztjm-time-sync" || {
  echo "::error::[r419-cap] 时间同步 CGI 缺 date -s / 持久化标记（同步后会回弹编译当天）"; exit 1; }
say "✅ $n 项能力件已装进 files/ 且可执行；ACL 放行 speed/ping/kick、服务端一次性退出（零常驻）"
say "   WDS 主/客两端同刷本仓固件 → 两端界面点「测速」即测本端↔对端无线网桥 3 秒单流真值"
