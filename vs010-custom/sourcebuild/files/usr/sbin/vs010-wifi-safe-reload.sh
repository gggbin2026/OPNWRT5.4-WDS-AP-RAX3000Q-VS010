#!/bin/sh
# r29.41 · Q6/BDF 安全守卫：射频未就绪时【绝不】下发配置到驱动。
# r29.58 · 借 6.18 (FlyFish-go/H3C-Magic-NSS) nss-wifi-netifd.hotplug 的工作方式：
#   正常路径也【绝不】用 /sbin/wifi reload —— 它把配置重新下发到 ath11k →
#   Q6 重新解析 BDF → phyrf_bdf.c:6245 断言 → panic 复位（用户实机「点按钮就重启」）。
#   6.18 在 phy 晚于 netifd 出现时用的是「netifd 整桥重载」：只让 netifd
#   重读 /etc/config/wireless，完全不碰驱动、不触发 Q6 重解析。
#
# 背景（用户实机实证）：
#   VS010 刷 RAX3000Q 固件 → 不操作界面不重启；一点「保存 / 切模式」就重启。
#   根因链：保存 → vs010-apply-config（190/234/306 行）或 vs010-wds-pair
#           → /sbin/wifi reload → Q6 WLAN 固件重新解析 BDF
#           → phyrf_bdf.c:6245 Assertion axis_value == ANTENNACHAIN_AXIS_Z failed
#           → remoteproc crash → ath11k_core_ssr_notifier_cb BUG() → Kernel panic → 复位。
#   静置时不 reload，Q6 不重新解析 BDF，所以能一直开着。
#
# 本脚本只做【只读探测】，不写任何配置、不重启机器：
#   ① /sys/class/ieee80211/phy* 为 0        → 射频没注册（跨机型 BDF 不匹配常见）
#   ② dmesg 出现 phyrf_bdf / fatal error / crash detected → Q6 已崩过
#   ③ remoteproc 状态非 running             → Q6 没起来
# 任一异常 → 打印原因、exit 0（不阻断保存），但【跳过 reload】。
# r29.60：正常也【不 reload】—— 只写 UCI，避免拆掉 NSS 虚拟接口。
#
# 配置只写进 UCI，开机脚本会重读；射频修好后重启一次即自然生效。
# 用法：sh /usr/sbin/vs010-wifi-safe-reload.sh [原因标签]
set -u
TAG=${1:-apply}
log(){ logger -t vs010-wifi-guard "$*" 2>/dev/null || true; }

PHY=0
for p in /sys/class/ieee80211/phy*; do [ -e "$p" ] && PHY=$((PHY+1)); done
REASON=''
[ "$PHY" -eq 0 ] && REASON='未发现 ieee80211 phy（ath11k/cnss2 未注册或 BDF 不匹配）'

if [ -z "$REASON" ]; then
  if dmesg 2>/dev/null | grep -qiE 'phyrf_bdf|fatal error received|crash detected in .*remoteproc|axis_value =='; then
    REASON='dmesg 里有 Q6/BDF 致命错误（phyrf_bdf.c 断言或 remoteproc crash）'
  fi
fi

if [ -z "$REASON" ]; then
  BAD=0
  for r in /sys/class/remoteproc/remoteproc*; do
    [ -e "$r" ] || continue
    st=$(cat "$r/state" 2>/dev/null || echo unknown)
    case "$st" in running|'') ;; *) BAD=$((BAD+1)) ;; esac
  done
  [ "$BAD" -gt 0 ] && REASON="Q6 remoteproc 有 $BAD 个未处于 running"
fi

if [ -n "$REASON" ]; then
  echo "SKIP:$REASON"
  log "[$TAG] 跳过 wifi reload：$REASON（UCI 已保存，不触发 Q6 重新解析 BDF；修好 BDF 后重启生效）"
  exit 0
fi

# ★ r29.60 VS010_NO_NET_RELOAD：本脚本不再重载【任何】网络。
#   /sbin/wifi reload / wifi down / wifi up → Q6 重解析 BDF → 整机复位；
#   netifd 整桥重载（r29.58 曾以为安全）→ flap br-lan →
#   NSS 虚拟接口 Destroyed 且 debugfs virt_if 残留建不回来（实机串口实证）。
#   配置只写 UCI，由下一次全新启动的 netifd 一次性带起，绝不碰正在跑的无线。
echo 'OK:配置已写入 UCI（r29.60 不重载网络，NSS 虚拟接口保持完好；下次启动生效）'
log "[$TAG] VS010_NO_NET_RELOAD：只写 UCI，不 reload / 不 flap 桥（phy=$PHY）"
exit 0
