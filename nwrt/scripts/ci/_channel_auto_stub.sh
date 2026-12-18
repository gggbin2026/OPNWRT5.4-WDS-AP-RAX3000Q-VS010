#!/bin/sh
# r29.65ba · P 组护栏专用 sh stub（verify-channel-auto.py 抽函数体真跑用）
# 每个 wifi-device 段一个 .dev 文件，行格式 key=value；不碰真实 /etc/config/wireless
ROOT="$1"; export ROOT
uci(){
  [ "$1" = -q ] && shift
  op="$1"; arg="${2:-}"
  case "$op" in
    show) for f in "$ROOT"/*.dev; do [ -f "$f" ] || continue
            s=$(basename "$f" .dev); echo "wireless.$s=wifi-device"; done ;;
    get)  key="$arg"
          s=$(printf '%s' "$key" | sed 's/^wireless\.//; s/\..*$//')
          k=$(printf '%s' "$key" | sed 's/.*\.//')
          sed -n "s/^$k=//p" "$ROOT/$s.dev" 2>/dev/null | head -n1 ;;
    set)  val="$arg"
          s=$(printf '%s' "$val" | sed 's/^wireless\.//; s/\..*$//')
          kv=$(printf '%s' "$val" | sed 's/^wireless\.[^.]*\.//')
          k=$(printf '%s' "$kv" | cut -d= -f1); v=$(printf '%s' "$kv" | cut -d= -f2-)
          f="$ROOT/$s.dev"
          if grep -q "^$k=" "$f" 2>/dev/null; then
            sed -i "s/^$k=.*/$k=$v/" "$f"
          else printf '%s=%s\n' "$k" "$v" >> "$f"; fi ;;
    commit) : ;;
  esac
  return 0
}
cfg_get(){ sed -n "s/^$1=//p" "$ROOT/user.cfg" 2>/dev/null | head -n1; }
log(){ :; }
WCFG="$ROOT/wireless"; export WCFG
