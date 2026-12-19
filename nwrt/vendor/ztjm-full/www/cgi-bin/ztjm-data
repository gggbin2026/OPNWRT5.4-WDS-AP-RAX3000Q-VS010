#!/bin/sh
# ============================================================
#  ztjm-data.sh —— ZTJM 主题取数后端（R254）
#  输出 JSON 到 stdout，供 /www/cgi-bin/ztjm-data 调用
# ------------------------------------------------------------
#  【铁律】
#   1) 只输出从系统真实读到的值。取不到 → 输出 null。
#      **禁止 echo 示例值 / 默认值 / 猜测值**。
#      页面侧收到 null 会显示 "--"。
#   2) 无线速率只取 station dump / iwinfo 的协商速率，
#      不假设 1000 / 1200 / 2400。双极化多流协商到多少就报多少。
#   3) 距离只在两端坐标都有值时按 haversine 算；
#      缺一端输出 null。禁止用 RSSI 反推距离。
#   4) 机型读 board_name/model，VS010 换 VS020 界面自动跟着变，
#      本文件不得出现任何机型常量。
#   5) 本脚本只读，不改写系统状态。
# ============================================================

PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH

# ---------- JSON 基础 ----------
jstr() { # 转义字符串
  printf '%s' "$1" | sed 's/\\/\\\\/g; s/"/\\"/g; s/\t/ /g' | tr -d '\n\r'
}
kv_s() { # key, value -> "key":"value"  (空值 -> null)
  if [ -z "$2" ]; then printf '"%s":null' "$1"; else printf '"%s":"%s"' "$1" "$(jstr "$2")"; fi
}
kv_n() { # key, num -> "key":num (非数字 -> null)
  case "$2" in
    ''|*[!0-9.\-]*) printf '"%s":null' "$1" ;;
    *) printf '"%s":%s' "$1" "$2" ;;
  esac
}
kv_b() { printf '"%s":%s' "$1" "${2:-false}"; }
num_or_null() { case "$1" in ''|*[!0-9.\-]*) printf 'null' ;; *) printf '%s' "$1" ;; esac; }

# ---------- 无线 ----------
WL_IF="$(uci -q get wireless.@wifi-iface[0].device 2>/dev/null)"
[ -z "$WL_IF" ] && WL_IF="radio0"
STA_MAC=""      # 对端(客户端模式时的上级 / 主模式时的已关联)

wlan_mode() {
  local m w
  m="$(uci -q get wireless.@wifi-iface[0].mode 2>/dev/null)"
  [ -z "$m" ] && return
  # WDS 判定：option wds '1' 时，ap→wds-ap(WDS主)，sta→wds-sta(WDS客户端)
  # 只输出一次；旧版先 printf "$m" 再 printf 'wds-*' 会拼成 "apwds-ap"，
  # 前端 MODE_MAP 正则匹配不到，主客标识会退化成 "--"（R287 修复）
  w="$(uci -q get wireless.@wifi-iface[0].wds 2>/dev/null)"
  if [ "$w" = "1" ] || [ "$w" = "true" ]; then
    case "$m" in
      ap) printf 'wds-ap'; return ;;
      sta) printf 'wds-sta'; return ;;
    esac
  fi
  printf '%s' "$m"
}

# 协商速率(Mbps)：优先 station dump(tx bitrate)，其次 iwinfo bitrate
wlan_rate() {
  local r
  if [ -n "$STA_MAC" ] && command -v iw >/dev/null 2>&1; then
    r="$(iw dev "$WL_IF" station get "$STA_MAC" 2>/dev/null | awk '/tx bitrate:/{print $3; exit}')"
    [ -n "$r" ] && { printf '%s' "$r"; return; }
  fi
  if command -v iwinfo >/dev/null 2>&1; then
    r="$(iwinfo "$WL_IF" info 2>/dev/null | awk -F: '/Bitrate/{gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2; exit}')"
    [ -n "$r" ] && { printf '%s' "$r" | awk '{print $1}'; return; }
  fi
  printf ''
}
wlan_chan() {
  iwinfo "$WL_IF" info 2>/dev/null | awk -F: '/Channel/{gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2; exit}' | awk '{print $1}'
}
wlan_freq() {
  iwinfo "$WL_IF" info 2>/dev/null | awk '/MHz/{print $2; exit}'
}
wlan_ssid() {
  uci -q get wireless.@wifi-iface[0].ssid 2>/dev/null
}
wlan_rssi() {
  [ -n "$STA_MAC" ] && iw dev "$WL_IF" station get "$STA_MAC" 2>/dev/null | awk '/signal:/{print $2; exit}'
  return
}
wlan_noise() {
  iwinfo "$WL_IF" info 2>/dev/null | awk '/Noise/{print $2; exit}'
}
wlan_assoc() { # 已关联终端数
  iw dev "$WL_IF" station dump 2>/dev/null | grep -c '^Station'
}
wlan_txpower() {
  iwinfo "$WL_IF" txpower 2>/dev/null | awk '/Current/{print $2; exit}'
}
# 首个已关联/上行对端 MAC
pick_sta() {
  iw dev "$WL_IF" station dump 2>/dev/null | awk '/^Station/{print $2; exit}'
}

# ---------- 系统 ----------
board_model() {
  local m
  m="$(cat /tmp/sysinfo/model 2>/dev/null)"
  [ -z "$m" ] && m="$(uci -q get system.@system[0].pretty_hostname 2>/dev/null)"
  [ -z "$m" ] && m="$(cat /proc/device-tree/model 2>/dev/null | tr -d '\0')"
  printf '%s' "$m"
}
board_name() { cat /tmp/sysinfo/board_name 2>/dev/null; }
firmware() { cat /etc/openwrt_release 2>/dev/null | awk -F"'" '/DISTRIB_RELEASE/{print $2; exit}'; }
kernel() { uname -r 2>/dev/null; }
hostname() { uci -q get system.@system[0].hostname 2>/dev/null || uname -n 2>/dev/null; }
uptime_s() { awk '{print int($1)}' /proc/uptime 2>/dev/null; }
epoch_now() { date +%s 2>/dev/null; }
mem_pct() {
  awk '/MemTotal/{t=$2} /MemAvailable/{a=$2} END{if(t>0)printf "%d",(t-a)*100/t}' /proc/meminfo 2>/dev/null
}
load_pct() {
  awk '{printf "%d",$1*100}' /proc/loadavg 2>/dev/null
}
disk_pct() {
  df 2>/dev/null | awk '/\/overlay|\/rom|\/$/{if($2>0){printf "%d",$3*100/$2; exit}}'
}
temp_c() {
  for z in /sys/class/thermal/thermal_zone*/temp /sys/class/hwmon/hwmon*/temp1_input; do
    [ -r "$z" ] && { v="$(cat "$z" 2>/dev/null)"; [ -n "$v" ] && { echo $((v/1000)); return; }; }
  done
  printf ''
}
# 坐标：只认配置或外部 GPS，缺则空（不估算）
coord_self() {
  local la lo al
  la="$(uci -q get ztjm.location.latitude 2>/dev/null)"
  lo="$(uci -q get ztjm.location.longitude 2>/dev/null)"
  al="$(uci -q get ztjm.location.altitude 2>/dev/null)"
  [ -z "$la" ] && [ -x /usr/bin/gpsd-json ] && {
    la="$(/usr/bin/gpsd-json 2>/dev/null | jsonfilter -e '@.lat' 2>/dev/null)"
    lo="$(/usr/bin/gpsd-json 2>/dev/null | jsonfilter -e '@.lon' 2>/dev/null)"
  }
  # 经纬度必须齐全且为数字，否则输出空（调用方转 null），绝不拼出半截对象
  case "$la$lo" in ''|*[!0-9.\-]*) return ;; esac
  [ -z "$la" ] || [ -z "$lo" ] && return
  printf '{"lat":%s,"lon":%s' "$la" "$lo"
  case "$al" in ''|*[!0-9.\-]*) ;; *) printf ',"alt":%s' "$al" ;; esac
  printf '}'
}
# 供 printf 使用：coord 为空 → 字面 null（旧版 sed 引号写错会吞掉后续整段 JSON）
coord_or_null() {
  local c; c="$(coord_self)"
  if [ -z "$c" ]; then printf 'null'; else printf '%s' "$c"; fi
}

# ---------- 网络 ----------
self_ipmac() {
  local dev ifn
  dev="$(uci -q get network.lan.device 2>/dev/null || uci -q get network.lan.ifname 2>/dev/null)"
  ifn="br-lan"
  ip -j addr show dev "$ifn" 2>/dev/null | jsonfilter -e '@[0].addr_info[@.family="inet"].local' 2>/dev/null
  return
}
self_mac() {
  ip -j link show dev br-lan 2>/dev/null | jsonfilter -e '@[0].address' 2>/dev/null
  return
}
# 对端：邻居表 + station dump（本端只能看到 MAC，IP 需 ARP/邻居表命中）
peer_mac() { printf '%s' "$STA_MAC"; }
peer_ip_from_arp() {
  [ -z "$STA_MAC" ] && return
  # ip neigh 实际格式：IP dev DEV lladdr MAC STATE
  # 旧版按 $4 判状态（其实是 lladdr），状态列在 $6，导致永远取不到对端 IP。
  # 改为扫描所有字段找状态，命中再取 $1（R287 修复）
  ip neigh 2>/dev/null | grep -i "$STA_MAC" \
    | awk '{for(i=3;i<=NF;i++) if($i=="REACHABLE"||$i=="STALE"||$i=="DELAY"){print $1; exit}}'
}

# ---------- 主输出 ----------
STA_MAC="$(pick_sta)"
MODE="$(wlan_mode)"

printf '{'
# --- wireless ---
printf '"wireless":{'
printf '%s,' "$(kv_s mode "$MODE")"
printf '%s,' "$(kv_s ssid "$(wlan_ssid)")"
printf '%s,' "$(kv_n channel "$(wlan_chan)")"
printf '%s,' "$(kv_n freq_mhz "$(wlan_freq)")"
printf '%s,' "$(kv_n rate_mbps "$(wlan_rate)")"
printf '%s,' "$(kv_n rssi "$(wlan_rssi)")"
printf '%s,' "$(kv_n noise "$(wlan_noise)")"
printf '%s,' "$(kv_s txpower "$(wlan_txpower)")"
printf '%s,' "$(kv_n assoc_count "$(wlan_assoc)")"
printf '%s,' "$(kv_b associated "$([ -n "$STA_MAC" ] && echo true || echo false)")"
printf '%s'  '"_if":"'"$(jstr "$WL_IF")"'"'
printf '},'
# --- self ---
printf '"self":{'
printf '%s,' "$(kv_s hostname "$(hostname)")"
printf '%s,' "$(kv_s model "$(board_model)")"
printf '%s,' "$(kv_s board "$(board_name)")"
printf '%s,' "$(kv_s ip "$(self_ipmac)")"
printf '%s,' "$(kv_s mac "$(self_mac)")"
printf '%s,' "$(kv_s role "$MODE")"
printf '"coord":%s' "$(coord_or_null)"
printf '},'
# --- peer（本端只能看到 MAC；其余需对端回报）---
printf '"peer":{'
printf '%s,' "$(kv_s mac "$(peer_mac)")"
printf '%s,' "$(kv_s ip "$(peer_ip_from_arp)")"
printf '%s,' "$(kv_n rssi "$(wlan_rssi)")"
printf '%s'  '"coord":null'
printf '},'
# --- system ---
printf '"system":{'
printf '%s,' "$(kv_s hostname "$(hostname)")"
printf '%s,' "$(kv_s model "$(board_model)")"
printf '%s,' "$(kv_s firmware "$(firmware)")"
printf '%s,' "$(kv_s kernel "$(kernel)")"
printf '%s,' "$(kv_s board "$(board_name)")"
printf '%s,' "$(kv_n uptime_s "$(uptime_s)")"
printf '%s,' "$(kv_n mem_pct "$(mem_pct)")"
printf '%s,' "$(kv_n load_pct "$(load_pct)")"
printf '%s,' "$(kv_n disk_pct "$(disk_pct)")"
printf '%s,' "$(kv_n temp_c "$(temp_c)")"
printf '"coord":%s' "$(coord_or_null)"
printf '},'
# --- network：网口只报网口速率 ---
printf '"network":{'
printf '"ports":['
first=1
for p in $(ls /sys/class/net 2>/dev/null | grep -E '^(eth|wan|lan)' | head -8); do
  sp="$(cat /sys/class/net/$p/speed 2>/dev/null)"
  op="$(cat /sys/class/net/$p/operstate 2>/dev/null)"
  ma="$(cat /sys/class/net/$p/address 2>/dev/null)"
  case "$sp" in ''|*[!0-9.\-]*) sp=null ;; esac
  [ -z "$sp" ] && sp=null
  [ "$first" = 0 ] && printf ','
  printf '{"name":"%s","speed_mbps":%s,"operstate":"%s","mac":"%s"}' \
    "$(jstr "$p")" "$sp" "$(jstr "${op:-unknown}")" "$(jstr "$ma")"
  first=0
done
printf ']},'
# --- time：设备时间权威 ---
printf '"time":{"epoch":%s,"uptime_s":%s},' "$(num_or_null "$(epoch_now)")" "$(num_or_null "$(uptime_s)")"
# --- 列表：无数据给空数组，页面显示 -- ---
printf '"links":[],"interfaces":[],"routes":[],"leases":[],"log":[]'
printf '}\n'
