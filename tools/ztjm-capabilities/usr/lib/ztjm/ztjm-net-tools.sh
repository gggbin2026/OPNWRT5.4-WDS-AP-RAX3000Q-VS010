#!/bin/sh
# R430 · 固件仓编译期固化：主题包 v1.0.69 界面真按钮的共享能力实现。
#   主题仓现行 ztjm.js 三条 ubus 主路径 + CGI 兜底需要本仓落地：
#     ztjm.ping / ?ping=1&ip=   → Ping 窗口「开始」（三页 data-tool="ping"）
#     ztjm.kick / ?kick=1&mac=  → 客户端表「退出」按钮
#     ?timesync=1&epoch=        → 系统后台「同步浏览器时间」(btnSyncBrowserTime)
#   全部只在用户主动点击时触发：零开机回灌、零新增定时器、零常驻、零 uci 写入。
#   取不到真值一律 ok:false / null，绝不编造 rtt 或距离（对齐主题仓铁律）。
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
jstr() { printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g' | tr -d '\n\r'; }
bad() { printf '{"ok":false,"err":"%s"}' "$(jstr "$1")"; exit 0; }
ok4() { # 严格 IPv4，防注入与非法地址
  printf '%s' "$1" | grep -qE '^([0-9]{1,3}\.){3}[0-9]{1,3}$' || return 1
  local IFS=.; local a b c d
  set -- $1; a=$1; b=$2; c=$3; d=$4
  [ "$a" -le 255 ] && [ "$b" -le 255 ] && [ "$c" -le 255 ] && [ "$d" -le 255 ] || return 1
  return 0
}
okmac() { printf '%s' "$1" | grep -qE '^([0-9a-fA-F]{2}:){5}[0-9a-fA-F]{2}$'; }
# 5G VAP 真名按运行时存在性探测（QSDK 是 ath1/wlan1，不写死 UCI 段名）
wlan_if() {
  for d in /sys/class/net/*; do
    p="$(basename "$d" 2>/dev/null)"
    case "$p" in wlan1|ath1|wlan0|ath0) [ -e "$d" ] && { printf '%s' "$p"; return 0; } ;; esac
  done
  return 1
}
case "${1:-}" in
  ping)
    IP="${2:-}"
    ok4 "$IP" || bad 'ip 必须是严格 IPv4（Ping 窗口输入或界面自动取的对端）'
    OUT="$(ping -c 1 -W 1 -q "$IP" 2>/dev/null)" || { printf '{"ok":false,"rtt_ms":null,"err":"目标不可达或超时"}'; exit 0; }
    RTT="$(printf '%s\n' "$OUT" | sed -n 's/.*= \([0-9.]*\)\/.*/\1/p' | head -1)"
    case "$RTT" in ''|*[!0-9.]*) printf '{"ok":false,"rtt_ms":null,"err":"无法解析 rtt 真值"}' ;;
      *) printf '{"ok":true,"rtt_ms":%s,"ip":"%s","tool":"ping","unit":"ms"}' "$RTT" "$(jstr "$IP")" ;;
    esac ;;
  kick)
    MAC="${2:-}"
    okmac "$MAC" || bad 'mac 必须是 00:11:22:33:44:55 形态'
    IF="$(wlan_if)" || bad '本机无无线 VAP 接口（wifi 未启动）'
    command -v iw >/dev/null 2>&1 || bad '缺 iw（station del 能力）'
    iw dev "$IF" station del "$MAC" >/dev/null 2>&1 || bad 'station del 失败（该客户端可能已离线）'
    printf '{"ok":true,"mac":"%s","if":"%s","tool":"iw station del"}' "$(jstr "$MAC")" "$(jstr "$IF")" ;;
  timesync)
    E="${2:-}"
    case "$E" in ''|*[!0-9]*) bad 'epoch 必须是纯数字秒' ;; esac
    [ "${#E}" -ge 10 ] && [ "${#E}" -le 11 ] || bad 'epoch 位数非法（10~11 位）'
    [ "$E" -ge 946684800 ] && [ "$E" -le 4102444800 ] || bad 'epoch 超出合理范围(2000~2100)'
    LOCAL="$(date -d "@$E" '+%Y-%m-%d %H:%M:%S' 2>/dev/null)" || bad '设备 date 不支持 @epoch 转换'
    date -s "$LOCAL" >/dev/null 2>&1 || bad 'date -s 失败（uhttpd 默认以 root 运行）'
    # R419 同款：mtime = 浏览器时刻，S00sysfixtime 取 /etc 最新 mtime，重启不回弹
    printf '%s\n' "$(date '+%Y-%m-%d %H:%M:%S %Z')" > /etc/ztjm-time-synced
    touch /etc/ztjm-time-synced
    printf '{"ok":true,"time":"%s","synced":true,"persist":"/etc/ztjm-time-synced (sysfixtime 最新 mtime)"}' "$(jstr "$LOCAL")" ;;
  *) bad 'ztjm-net-tools.sh 仅提供 ping / kick / timesync 三种主动能力' ;;
esac
exit 0
