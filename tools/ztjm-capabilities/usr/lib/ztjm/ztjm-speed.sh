#!/bin/sh
# R416 · 固件仓编译期固化的「网桥链路测速」能力件（主题界面只负责显示）。
#   用户口径：所有配置/能力都由固件仓做，主题仓仿 UBNT 界面只是显示界面。
#   WDS 主 / WDS 客两端同刷本仓固件 → 两端都能点「测速」，测的是本端↔对端这段无线网桥。
#
#   用法（只被 rpcd 方法与 CGI 调用，不对外直接暴露业务参数）：
#     ztjm-speed.sh client [ip]   跑一次 3 秒单流，输出与 ztjm.js finish(d) 对齐的 JSON
#     ztjm-speed.sh serve         被对端请求时起一次性 iperf3 服务端（一次连接后自动退出）
#
#   铁律：只输出真值，取不到明确报 err；零常驻守护、零 uci 写、零服务重启、零配置改动。
PATH=/usr/sbin:/usr/bin:/sbin:/bin
export PATH
SECS=3
LOCK=/tmp/ztjm-speed.lock
ROLE_FILE=/etc/ztjm/role

valid_ipv4() {
  case "${1:-}" in ''|*[!0-9.]*) return 1 ;; esac
  local IFS=.; set -- ${1:-}; [ "$#" -eq 4 ] || return 1
  for o in "$@"; do
    case "$o" in ''|*[!0-9]*) return 1 ;; esac
    [ "$o" -le 255 ] 2>/dev/null || return 1
  done
  return 0
}

# 对端 IP 留空时的真值口径：WDS 主(.241)→客(.242)，客(.242)→主(.241)，AP→.242
peer_ip() {
  local r
  r="$(cat "$ROLE_FILE" 2>/dev/null | tr -d '\r\n')"
  case "$r" in
    client|wds-client|wds-k|WDS-K) echo '172.10.10.241' ;;
    *) echo '172.10.10.242' ;;
  esac
}

jfail() { printf '{"ok":false,"err":"%s"}' "$1"; exit 0; }
num_or_null() { case "${1:-}" in ''|*[!0-9.]*) printf 'null' ;; *) printf '%s' "$1" ;; esac; }

# ---- 一次性服务端：iperf3 -1 表示接一次连接后退出，-D 只把这一次放到后台 ----
do_serve() {
  command -v iperf3 >/dev/null 2>&1 || jfail '固件未安装 iperf3'
  if pidof iperf3 >/dev/null 2>&1; then
    printf '{"ok":true,"msg":"iperf3 一次性服务端已在运行"}'; exit 0
  fi
  if iperf3 -s -1 -D >/dev/null 2>&1; then
    printf '{"ok":true,"msg":"iperf3 一次性服务端已就绪（一次连接后自动退出，非常驻）"}'
  else
    jfail '对端无法启动 iperf3 一次性服务端'
  fi
  exit 0
}

# ---- 客户端：ubus 主路径与 CGI 兜底可能同时到达，用目录锁串行，绝不并发跑两次 ----
take_lock() {
  local n=0
  while [ "$n" -lt 12 ]; do
    mkdir "$LOCK" 2>/dev/null && { trap 'rmdir "$LOCK" 2>/dev/null' EXIT INT TERM; return 0; }
    n=$((n+1)); sleep 1
  done
  return 1
}

do_client() {
  local ip="${1:-}" out rx tx bps mbps rxm txm
  [ -n "$ip" ] || ip="$(peer_ip)"
  valid_ipv4 "$ip" || jfail 'IP 格式不合法（仅 IPv4）'
  take_lock || jfail '已有测速在进行，请稍后重试'
  command -v iperf3 >/dev/null 2>&1 || jfail '固件未安装 iperf3'
  command -v jsonfilter >/dev/null 2>&1 || jfail '固件未安装 jsonfilter'

  # 让对端起一次性服务端（两端同刷本仓固件，任一端点测速都能拿到对端服务）。
  # curl / uclient-fetch 三份 .config 全 =y；失败不判红，可能服务端已在跑。
  if command -v curl >/dev/null 2>&1; then
    curl -s --max-time 3 "http://$ip/cgi-bin/ztjm-role?serve=1" >/dev/null 2>&1 || :
  elif command -v uclient-fetch >/dev/null 2>&1; then
    uclient-fetch -q -T 3 -O /dev/null "http://$ip/cgi-bin/ztjm-role?serve=1" >/dev/null 2>&1 || :
  fi
  sleep 1   # 等对端 daemon 就绪（不是轮询、不是常驻）

  out="$(timeout 8 iperf3 -c "$ip" -t "$SECS" -P 1 -J 2>/dev/null)"
  [ -n "$out" ] || jfail "未取到测速结果：请确认对端 WDS 已起 iperf3 -s、两端 IP 互通且未被防火墙拦截"
  rx="$(printf '%s' "$out" | jsonfilter -e '@.end.sum_received.bits_per_second' 2>/dev/null)"
  tx="$(printf '%s' "$out" | jsonfilter -e '@.end.sum_sent.bits_per_second' 2>/dev/null)"
  bps="$rx"
  [ -n "$bps" ] || bps="$(printf '%s' "$out" | awk 'match($0,/"bits_per_second"[[:space:]]*:[[:space:]]*[0-9.]+/){v=substr($0,RSTART,RLENGTH);sub(/.*:/,"",v);gsub(/[^0-9.]/,"",v);print v;exit}')"
  case "$bps" in ''|*[!0-9.]*) jfail '测速完成但未取到吞吐数值（对端服务端是否已就绪？）' ;; esac
  case "$rx" in ''|*[!0-9.]*) rx='' ;; esac
  case "$tx" in ''|*[!0-9.]*) tx='' ;; esac
  mbps="$(awk -v b="$bps" 'BEGIN{printf "%.1f",b/1000000}')"
  rxm="$( [ -n "$rx" ] && awk -v b="$rx" 'BEGIN{printf "%.1f",b/1000000}' || printf 'null' )"
  txm="$( [ -n "$tx" ] && awk -v b="$tx" 'BEGIN{printf "%.1f",b/1000000}' || printf 'null' )"
  printf '{"ok":true,"ip":"%s","tool":"iperf3","mbps":%s,"rx_mbps":%s,"tx_mbps":%s,"secs":%s,"msg":"本端↔对端无线桥接链路，单次 %s 秒单流"}' \
    "$ip" "$(num_or_null "$mbps")" "$(num_or_null "$rxm")" "$(num_or_null "$txm")" "$SECS" "$SECS"
  exit 0
}

case "${1:-}" in
  serve)  do_serve ;;
  client) do_client "${2:-}" ;;
  *) jfail '未知动作' ;;
esac
