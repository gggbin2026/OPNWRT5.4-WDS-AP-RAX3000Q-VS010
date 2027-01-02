#!/bin/sh
# R405 · 编译期把「本模式」配置写进 openwrt/files/（所有配置由固件仓解决）
#   用法: sh tools/apply-mode-config.sh <AP|WDS-Z|WDS-K> [files目录]
#   与主题仓关系：主题仓每内核出三个模式主题包；模式、IP、主机名、无线、
#   DHCP、NTP、STP、Snooping 全部由本仓编译期固化，刷机后无需切换。
set -eu
MODE="${1:-}"
FILES="${2:-$GITHUB_WORKSPACE/openwrt/files}"
case "$MODE" in AP|WDS-Z|WDS-K) ;; *)
  echo "::error::[mode3] 模式必须是 AP / WDS-Z / WDS-K，实得 '$MODE'"; exit 1 ;;
esac
CFG="$GITHUB_WORKSPACE/config/mode/$MODE"
[ -d "$CFG" ] || { echo "::error::[mode3] 缺模式配置目录 $CFG"; exit 1; }
mkdir -p "$FILES/etc/config" "$FILES/etc/ztjm" "$FILES/etc/uci-defaults" "$FILES/etc/sysctl.d" "$FILES/www"
for f in network system wireless ztjm uhttpd qcacfg80211 luci; do
  cp "$CFG/$f" "$FILES/etc/config/$f"
done
# R440 · 低内存稳态参数编译期固化（内核开机静态读取，不新增运行期写者/常驻/定时器）
cp "$GITHUB_WORKSPACE/config/99-ztjm-lowmem.conf" "$FILES/etc/sysctl.d/99-ztjm-lowmem.conf"
cp "$CFG/role" "$FILES/etc/ztjm/role"
# R422：编译期固化「开机拉起无线」；上游 /etc/init.d/done(START=95) 会 sh /etc/rc.local。
#   与用户 5.4.213 三模式备份包逐字同形态（sleep 10 + wifi up）；只拉起既有 wireless 配置，
#   不写 uci、不改模式、不启常驻服务。R405 之前漏了这一步 → 无线 probe 成功但 VAP 全 DOWN。
cp "$CFG/rc.local" "$FILES/etc/rc.local"
chmod +x "$FILES/etc/rc.local"
# R405：主题包不再下发任何配置；user-config 只由系统后台 cfgsave 写，编译期不预置
# AP 出厂 proto=dhcp（有 DHCP 自动取址）；无 DHCP 由 91 首启一次性回落 .241/22
# AP 主机名 = AP-<本机 MAC>（MAC 全用设备自己的，不写死备份里的 MAC）
if [ "$MODE" = AP ]; then
  cp "$CFG/90-mode-hostname" "$FILES/etc/uci-defaults/90-mode-hostname"
  chmod +x "$FILES/etc/uci-defaults/90-mode-hostname"
fi
# 根入口按 R405：uhttpd.main.index_page=ztjm.html（主题包装 /www/ztjm.html），
# 本仓不写 /www/index.html（归 luci-base）；接线步的兜底页只作最后防线。
if [ "$MODE" = AP ]; then
  cp "$CFG/91-ap-lan-fallback" "$FILES/etc/uci-defaults/91-ap-lan-fallback"
  chmod +x "$FILES/etc/uci-defaults/91-ap-lan-fallback"
fi
# 只取 lan 段的 ipaddr：旧写法 grep 全文 tail -1 会把 loopback 的 127.0.0.1
# 当成 AP 模式（proto=dhcp、本就无 ipaddr）的管理地址打印成假值，与真值口径不符。
IPX="$(sed -n "/^config interface 'lan'/,/^config /p" "$CFG/network" \
      | grep 'option ipaddr' | tail -1 | awk '{print $3}' | tr -d "'" || true)"
[ -n "$IPX" ] || IPX="DHCP 自动取址（无 DHCP 回落 172.10.10.241/22）"
echo "[mode3] ✅ $MODE 配置已固化: 地址=$IPX / role=$(cat "$CFG/role") / 入口=ztjm.html / 主题包=$MODE"
echo "[mode3] ✅ R422 开机拉起无线已固化: etc/rc.local(wifi up) + etc/config/qcacfg80211(enable=1)"
