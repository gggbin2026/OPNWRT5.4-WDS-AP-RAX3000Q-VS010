#!/bin/sh
# VS010 / RAX3000Q 固件详细日志采集 · r29.17
# 🔴 只读：不 uci set / 不 mtd write / 不 reboot / 不 sysupgrade / 不改任何配置
# 用法： sh VS010-日志采集.sh [输出文件]
# 导出文件含本机 MAC 等，外发前请自行脱敏。
PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH
OUT=${1:-/tmp/vs010-log-$(date +%Y%m%d-%H%M%S).txt}
ADMIN_HASH='$1$VS010Z$UZ4qew78etSeRS5gXbjrR1'
: > "$OUT" 2>/dev/null || { echo "无法写 $OUT，试试 /tmp/"; exit 1; }
sec(){ printf '\n===== %s =====\n' "$*" >> "$OUT"; }
put(){ printf '%s\n' "$*" >> "$OUT"; }
have(){ command -v "$1" >/dev/null 2>&1; }
run(){ sec "$1"; shift; "$@" >> "$OUT" 2>&1 || put "  （命令不可用或未返回）"; }
kv(){ sec "$1"; shift; for f in "$@"; do
        if [ -r "$f" ]; then put "--- $f"; cat "$f" >> "$OUT" 2>/dev/null
        else put "--- $f : 不存在"; fi
      done; }

sec '00 · 报告头'
put "采集时间   : $(date '+%Y-%m-%d %H:%M:%S %Z')"
put "主机       : $(cat /proc/sys/kernel/hostname 2>/dev/null)"
put "内核       : $(uname -a 2>/dev/null)"
put "运行时长   : $(cat /proc/uptime 2>/dev/null | cut -d' ' -f1) 秒"
put "固件 build : $(cat /etc/firmware_build 2>/dev/null)"
put "产品标识   : $(cat /etc/vs010/product 2>/dev/null)"
put "当前模式   : $(cat /etc/vs010/mode 2>/dev/null)  / 固件兜底 $(cat /etc/firmware_mode 2>/dev/null)"
put "当前角色   : $(cat /etc/vs010/role 2>/dev/null)"

sec '01 · 全量 syslog（logread）'
if have logread; then logread >> "$OUT" 2>&1; else put 'logread 不可用'; fi

for t in vs010-luci-fix vs010-mode vs010-tick vs010-wds-pair vs010-apply-config \
         ap-rssi-guard dhcp-guard ntp-sync; do
  sec "02 · syslog 分组 - $t"
  if have logread; then logread -e "$t" >> "$OUT" 2>&1 || put '  （本 tag 无记录）'
  else put 'logread 不可用'; fi
done

sec '03 · 首启完成标志 / 红字 DHCP 警示'
if have logread; then
  logread 2>/dev/null | grep -E '就绪 mode=|!!! DHCP !!!' >> "$OUT" 2>&1 || put '  （未找到；可能已滚出环形缓冲）'
fi

sec '04 · 开机自启顺序'
ls -l /etc/rc.d/S*vs010* /etc/rc.d/S*uhttpd* >> "$OUT" 2>&1 || put '  （无匹配）'
put '进程（常驻应只有 vs010-tick 一个）：'
ps w 2>/dev/null | grep -E 'vs010|dropbear|ttyd|uhttpd|dnsmasq|odhcpd' | grep -v grep >> "$OUT" 2>&1 || true

sec '05 · UCI 配置'
for c in network wireless dhcp system luci uhttpd firewall dropbear argon; do
  sec "05.$c"; uci show "$c" >> "$OUT" 2>&1 || put "  （$c 不存在/为空）"
done

sec '06 · /etc/vs010 状态文件（19 项）'
for f in mode role ipaddr netmask user.cfg applied product ap.ssid \
         weak.rssi weak.timeout theme.chosen wds.pending wds.manual peer \
         ntp.interval ntp.round snooping.state wdog.bad wdog.ever_ok; do
  if [ -r "/etc/vs010/$f" ]; then
    if [ "$f" = user.cfg ]; then
      put "--- /etc/vs010/user.cfg （已脱敏：不打印 *_key / *_ssid 的密码字段）"
      grep -vE '^[a-z0-9_]*key=' "/etc/vs010/$f" >> "$OUT" 2>/dev/null || true
    else
      put "--- /etc/vs010/$f : $(cat /etc/vs010/$f 2>/dev/null | tr '\n' ' ')"
    fi
  else put "--- /etc/vs010/$f : 不存在"; fi
done

sec '07 · 登录密码状态（脱敏，不打印 hash / 不打印密码）'
h=$(sed -n 's/^root:\([^:]*\):.*/\1/p' /etc/shadow 2>/dev/null | head -n 1)
case "$h" in
  ''|'!'|'*'|'x'|'!!') put 'root 密码为空或锁定（异常，建议 passwd root）' ;;
  "$ADMIN_HASH")         put 'root 仍为出厂 admin' ;;
  *)                     put 'root 为用户自设密码（若已写 /etc/vs010/keep_password 则开机保留）' ;;
esac
# ★ r29.65ar · J7：改完密码后也要提示，防止忘记（用户 2026-12-08 要求）
#   🔴 只加脱敏提示，不打印 hash / 明文；不改动上面的口令状态判定口径。
case "$h" in
  "$ADMIN_HASH"|''|'!'|'*'|'x'|'!!') ;;
  *)
    put '🔒 改完密码请务必牢记：新密码永久保存（重启 / 切模式 / sysupgrade -c 保留配置升级都不回退）'
    put '   系统只存 hash、不存明文、无法找回；忘记后 SSH / LuCI / 串口都进不去，只能恢复出厂或不保配置重刷（重置）'
    if [ -f /etc/vs010/keep_password ]; then
      put '   ✅ 已写 /etc/vs010/keep_password：自设口令开机保留、不会被归一回 admin'
    else
      put '   🔴 未写 /etc/vs010/keep_password：重启会按 r29.63 归一回 admin，先执行 touch /etc/vs010/keep_password && passwd root'
    fi
    ;;
esac
# ★ r29.65ap：默认口令安全提示 —— 日志里也必须提醒改口令（用户 2026-12-08 要求）
case "$h" in
  ''|'!'|'*'|'x'|'!!'|"$ADMIN_HASH")
    put '⚠ 安全提示：root 仍为出厂默认口令 admin，存在被他人用默认口令改动配置的风险'
    put '  请立即修改：LuCI 系统 → 管理权，或 SSH 执行 passwd root'
    put '  让自设口令重启后仍生效：touch /etc/vs010/keep_password && passwd root'
    ;;
esac

sec '08 · 无线 / BDF'
run 'iw dev' iw dev
run 'vs010-wifi-check' vs010-wifi-check
put '--- 固件目录'
ls -l /lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin \
      /lib/firmware/ath11k/qcn6122/hw1.0/board-2.bin >> "$OUT" 2>&1 || put '  （BDF 路径与机型有关，按实际为准）'
put '--- dmesg ath11k / nss'
dmesg 2>/dev/null | grep -iE 'ath11k|board-2|qca_nss|bdwlan' | tail -n 60 >> "$OUT" 2>&1 || true

sec '09 · 网口状态 / 速率'
run 'portstat' portstat
run 'swconfig' swconfig list
for i in /sys/class/net/eth*; do
  [ -d "$i" ] || continue
  put "--- $i : carrier=$(cat $i/carrier 2>/dev/null) operstate=$(cat $i/operstate 2>/dev/null) speed=$(cat $i/speed 2>/dev/null) duplex=$(cat $i/duplex 2>/dev/null)"
done
run '/proc/net/dev' cat /proc/net/dev

sec '10 · 协议与加速包（应无 PPP/IPv6/DHCP 服务端残留）'
if have opkg; then
  opkg list-installed 2>/dev/null | grep -iE 'ppp|ipv6|odhcp|6in4|ip6tables|dnsmasq|luci-theme-argon' >> "$OUT" 2>&1 || put '  ✅ 无 PPP / IPv6 / DHCP 服务端 / Argon 包'
else put 'opkg 不可用'; fi
put '--- IPv6 sysctl'
cat /proc/sys/net/ipv6/conf/all/disable_ipv6 >> "$OUT" 2>/dev/null || put '  不可用'
put '--- 加速模块'
lsmod 2>/dev/null | grep -iE 'qca_nss|ath11k|mac80211|ecm' >> "$OUT" 2>&1 || put '  （无匹配）'

sec '11 · 管理通道 / 主题 / 后台路径'
put '--- dropbear / ttyd / 串口 getty'
ps w 2>/dev/null | grep -E 'dropbear|ttyd|[g]etty.*ttyMSM0' | grep -v grep >> "$OUT" 2>&1 || true
put "luci.main.mediaurlbase = $(uci -q get luci.main.mediaurlbase 2>/dev/null)"
put "luci.themes.UBNT       = $(uci -q get luci.themes.UBNT 2>/dev/null)"
put '--- UBNT 独立主题模板 / 资源'
ls -l /usr/lib/lua/luci/view/themes/vs010-ubnt/ >> "$OUT" 2>&1 || put '  ⚠ 缺模板目录（后台会找不到 header.htm）'
ls -l /www/luci-static/vs010-ubnt/css/cascade.css /www/luci-static/vs010-ubnt/icon/ >> "$OUT" 2>&1 || true
put '--- CSS 中不应有导入规则'
grep -nE '^[[:space:]]*@import' /www/luci-static/vs010-ubnt/css/cascade.css >> "$OUT" 2>&1 || put '  ✅ 零导入规则（单文件合并）'

sec '12 · 界面可达性（本机 HTTP 状态）'
IP=$(uci -q get network.lan.ipaddr 2>/dev/null || echo 127.0.0.1)
for p in / /bridge/ /ap/ /ubnt/ /cgi-bin/luci/; do
  if have curl; then
    put "$p -> $(curl -s -o /dev/null -w '%{http_code}' --max-time 3 "http://127.0.0.1$p" 2>/dev/null)"
  else put "$p -> （curl 不可用）"; fi
done
put "🔧 高级设置后台直达： http://$IP/cgi-bin/luci/  （或 http://$IP/cgi-bin/luci ）"
put '   根路径 / 自 r28 起是状态页自动跳转，不再直达 LuCI'

sec '13 · 时间 / 对时 / 分区'
run 'date' date
run 'system.ntp.server' uci get system.ntp.server
run 'NTP 日志' sh -c "logread 2>/dev/null | grep -E 'NTP OK|NTP 本轮三台' | tail -n 12"
run '/proc/mtd' cat /proc/mtd
put '--- /etc/vs010/snooping.state / ntp.round'
cat /etc/vs010/snooping.state /etc/vs010/ntp.round >> "$OUT" 2>/dev/null || true

sec '14 · 🔴 DHCP 红线（务必确认本机未发地址）'
put "dhcp.lan.ignore = $(uci -q get dhcp.lan.ignore 2>/dev/null)  （1 = 关闭）"
put '内网只允许上级一台 DHCP；WDS 主/客户端两端都绝不能开 DHCP 服务端。'
if have logread; then logread 2>/dev/null | grep '!!! DHCP !!!' | tail -n 3 >> "$OUT" 2>&1 || true; fi

sec '15 · 采集结束（只读，未改动任何配置）'
put "输出文件：$OUT"
printf '\n✅ 报告已生成：%s （%s 行）\n' "$OUT" "$(wc -l < "$OUT" 2>/dev/null)"
