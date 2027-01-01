#!/bin/sh
# R236 · TTL 串口/TTYD 登录状态行（紫色框继续显示 + 真实值 + 口令三态，只读，零配置写入）
# 由 /etc/profile 加载；与 /etc/banner 的出厂基准框互补：
#   banner = 静态出厂基准（IP/模式/账号/串口，不含任何密码字面值）；
#   本脚本 = 本机此刻真实生效值（br-lan 实际 IP + /etc/shadow 命令判定的口令状态）。
#   R236：默认口令未改时才显示 admin 并每次提示改密；用户改完后【不显示口令行、不再提示】。
# 不 uci set、不写 /etc/config、不写 shadow、不常驻；只 printf 到串口终端。
P='\033[38;5;141m'; Z='\033[0m'   # 之前那种紫色（--uf-purple:#a371f7 → ANSI 256 色 141）
# 注意：dash 的 printf '%s' 不解释变量内 \033，色码写进格式串才真出紫色
# 生产默认只读真实文件；仅自检桩可注入同构真实值做形态验证（绝不写、绝不瞎编）
SHADOW="${ZTJM_TTL_SHADOW:-/etc/shadow}"
ZTJMCFG="${ZTJM_TTL_CFG:-/etc/config/ztjm}"

# ① 实际管理 IP：br-lan → network.lan.ipaddr → 主题仓出厂基准（均真实来源，绝不瞎编）
IP=''
IP=$(ip -4 -o addr show dev br-lan 2>/dev/null | awk '{print $4}' | head -1)
IP=${IP%%/*}
[ -n "$IP" ] || IP=$(uci -q get network.lan.ipaddr 2>/dev/null)
[ -n "$IP" ] || IP=$(awk '/option ip_master/{gsub(/'\''/,"");print $3;exit}' "$ZTJMCFG" 2>/dev/null)
[ -n "$IP" ] || IP='172.10.10.241'   # 主题仓 package/ztjm-role/files/etc/config/ztjm 实值

# ② 口令状态：用命令读 /etc/shadow 的 root 字段与出厂真值 hash 比对（不打印 hash）
#    R236 三态（用户口径）：
#      空/锁定            → 未设置，提示改密（仅桩形态，生产由编译期 shadow 固化排除）
#      = 出厂真值 hash    → 仍是默认口令 admin：每次登录都显示 + 老提示改密
#      ≠ 出厂真值 hash    → 用户已改：不显示任何口令/密码行、不再提示改密（不泄露）
DEFAULT_HASH='$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.'
cur=$(awk -F: '$1=="root"{print $2;exit}' "$SHADOW" 2>/dev/null)
case "$cur" in
  ''|'!'|'*'|'x')   PW='未设置（首次登录请设置）';        WARN=1; PAD='                         ' ;;
  "$DEFAULT_HASH")  PW='默认口令 admin（出厂，尚未修改）'; WARN=1; PAD='                 ' ;;
  *)                PW='';                              WARN=0; PAD='' ;;
esac

# ③ 紫色框每次登录继续显示（Z 复位，不污染后续终端输出）
printf '\033[38;5;141m\n'
printf '┌─ TTL 实机状态（只读 · 真实值）─────────────────────────────────┐\n'
printf '│ 实际管理 IP : http://%s   (br-lan)                  │\n' "$IP"
printf '│ 登录账号    : root                                             │\n'
[ -z "$PW" ] || printf '│ 当前口令    : %s%s│\n' "$PW" "$PAD"
[ "$WARN" = 0 ] || printf '│ ⚠ 请及时修改登录密码：passwd 或 界面「系统 → 管理权」          │\n'
printf '└────────────────────────────────────────────────────────────────┘\033[0m\n'
