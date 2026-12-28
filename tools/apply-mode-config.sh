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
mkdir -p "$FILES/etc/config" "$FILES/etc/ztjm" "$FILES/etc/uci-defaults" "$FILES/www"
for f in network system wireless ztjm uhttpd; do
  cp "$CFG/$f" "$FILES/etc/config/$f"
done
cp "$CFG/role" "$FILES/etc/ztjm/role"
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
IPX="$(grep -h "option ipaddr" "$CFG/network" | tail -1 | awk '{print $3}' || true)"
[ -n "$IPX" ] || IPX="DHCP 自动取址（无 DHCP 回落 172.10.10.241/22）"
echo "[mode3] ✅ $MODE 配置已固化: 地址=$IPX / role=$(cat "$CFG/role") / 入口=ztjm.html / 主题包=$MODE"
