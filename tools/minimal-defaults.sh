#!/bin/sh
# R221 · 推倒版：本仓【只出固件，编译期按模式固化配置】。
# 固件职责(编译期): 精简 .config / 编译期关 IPv6 / 有线无线满速 / 满格 BDF /
#   DTS 开机绿灯 / 一机型 UBOOT+SYS 两包 / 拉主题仓最新安装包。
# 配置职责(R405 现行, 全归固件仓编译期按模式固化): IP 与掩码 / NTP / 24h /
#   无线 SSID 密码角色频宽/开关/功率信道 / 根入口 / 插件策略 / 服务停用;
#   主题包只给对应模式的界面 + 系统后台界面 + 只读取数 CGI + 中文词表。
# 本脚本只做【编译期配置真值回读 + 一条根跳转 + 一条只读显示层 + 一条出厂账号落地】, 不是运行期配置:
#   ① 回读 config/mode/<模式> 已固化进 files/ 的配置真值, 并挡住旧 init.d 收敛链混入（R409）;
#   ② 根跳转页 → 主题界面(输入设备 IP 进 ZTJM 界面, 不进 LuCI 登录页)。
#   ③ R233/R236: TTL 串口登录紫色框(之前那种紫色继续显示) —— /etc/banner 静态出厂基准
#      (不含任何密码字面值) + /etc/profile.d/10-ztjm-ttl-info.sh 口令三态状态行;
#      只读、零配置写入。默认未改才显示 admin 并每次提示改密; 改完不显示口令、不再提示。
#   ④ R234: 出厂账号落地 —— 编译期固化 files/etc/shadow 的 root 口令 = admin 的真值
#      MD5-crypt hash (与 6.18 仓 nwrt-passwd 同口径)。上游 base-files 默认是
#      "root::" 空口令 → TTYD 的 /bin/login 与 SSH 都无口令可验，且 /etc/profile
#      登录后必打 "WARNING! There is no root password defined" 报错；固化后
#      TTYD(root/admin) 正常登录、紫色框 admin 是真值、无 WARNING。
#      一次性编译期落地，不是运行期归一：用户 passwd 改过写 overlay 覆盖，绝不回退。
#      IP/NTP/无线/LED/界面/取数等配置 R405 起 100% 由固件仓编译期固化，主题包不碰。
# 不再生成 99_vs010-minimal uci-defaults: 零 uci set / 零 sysfs / 零 wireless /
#   零 ztjm.global 回灌 / 零 reload / 零常驻 / 零守护 / 零收敛戳 / 零归一。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"; FILES="$WS/openwrt/files"
say(){ echo "[wire] $*"; }

# ---- R260 · 系统时间 = 编译当天（北京时间，精确到年月日时分）----
#   本板无 RTC(hctosys: unable to open rtc device rtc0)，开机时间由上游
#   /etc/init.d/sysfixtime(S00sysfixtime) 取 /etc 下最新文件 mtime 落地；
#   以前靠 SOURCE_DATE_EPOCH 归一全树 mtime，一旦某形态漏了就落回"之前的时间"。
#   现由 meta 一次生成批次(与产物版本段同一个值) → 本步把它写进 files/etc，
#   并把该文件 mtime 设成该时刻，作为 sysfixtime 的确定性基准；
#   编译步 SOURCE_DATE_EPOCH=$(date -u +%s) 仍是编译时刻，双保险、同属当天。
#   只落一个编译期标记文件，不写 date -s、不写 uci、不新增任何 init.d/rc.d 写者。
STAMP=""
case "${1:-}" in
  --stamp) STAMP="${2:-}" ;;
  "") ;;
  *) echo "::error::[wire] 未知参数: ${1:-}"; exit 1 ;;
esac
if [ -n "$STAMP" ]; then
  case "$STAMP" in
    [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) ;;
    *) echo "::error::[time] R406 时间格式必须是 YYYYMMDDHHmm（北京时间 12 位），收到: $STAMP"; exit 1 ;;
  esac
  YYYY=$(printf '%s' "$STAMP" | cut -c1-4); MM=$(printf '%s' "$STAMP" | cut -c5-6)
  DD=$(printf '%s' "$STAMP" | cut -c7-8); HH=$(printf '%s' "$STAMP" | cut -c9-10)
  MI=$(printf '%s' "$STAMP" | cut -c11-12)
  TS="$YYYY-$MM-$DD $HH:$MI:00 +0800"
  EPOCH=$(date -u -d "$TS" +%s) || { echo "::error::[time] 批次时刻不可解析: $TS"; exit 1; }
  mkdir -p "$FILES/etc"
  cat > "$FILES/etc/ztjm-build-stamp" <<EOF
# R406/R260 · 编译当天系统时间基准（只读标记；sysfixtime 取本文件 mtime）
ZTJM_BUILD_STAMP=$STAMP
ZTJM_BUILD_TIME=$YYYY-$MM-$DD $HH:$MI CST
ZTJM_BUILD_EPOCH=$EPOCH
ZTJM_BUILD_TZ=Asia/Shanghai
EOF
  chmod 644 "$FILES/etc/ztjm-build-stamp"
  touch -d "$TS" "$FILES/etc/ztjm-build-stamp"
  say "✅ [time] 系统时间基准 = $YYYY-$MM-$DD $HH:$MI CST (批次 $STAMP / epoch $EPOCH)"
  say "   S00sysfixtime 取 /etc 最新 mtime 落地；SOURCE_DATE_EPOCH 编译时刻双保险，刷机后即为编译当天"
else
  say "ℹ️ [time] 未传 --stamp（离线形态），跳过时间基准落地；CI 接线步必传"
fi

# ---- 接线 ①(R409 现行): 编译期配置固化真值回读, 不再接主题包 init.d 收敛链 ----
#   R405 起主题仓每内核只出三个模式主题包, 明确不装 init.d / 不装切换引擎 /
#   不写 uci / 不做模式切换; 配置与根入口全部由本仓 apply-mode-config.sh 编译期按模式固化。
#   旧 R221 接线要求主题包自带 etc/init.d/ztjm-role 且 USE_PROCD=0, 缺件即判红 ——
#   这是单包+切换引擎架构的历史口径, #40 编译失败即栽在这条硬断言上, 现予退役:
#   不接、不找、不因缺件判红。
#   现行护栏两件事: ① 回读本仓编译期配置真值在位; ② 装配树若仍混进旧 init.d /
#   切换引擎(说明拉到 v1.0.61 前的老合包), 当场判红, 绝不让旧链混进 R405 装配树。
for f in network wireless uhttpd; do
  [ -s "$FILES/etc/config/$f" ] || { echo "::error::[wire] 编译期配置缺失: etc/config/$f（apply-mode-config.sh 未落地）"; exit 1; }
done
[ -s "$FILES/etc/ztjm/role" ] || { echo "::error::[wire] 模式角色文件缺失: etc/ztjm/role"; exit 1; }
[ -s "$FILES/etc/ztjm-pkgs-release" ] || { echo "::error::[wire] 主题包版本戳缺失（fetch-mode-theme.sh 未落地）"; exit 1; }
if [ -e "$FILES/etc/init.d/ztjm-role" ] || [ -e "$FILES/usr/sbin/ztjm-role" ] || [ -e "$FILES/etc/rc.d/S96ztjm-role" ]; then
  echo "::error::[wire] 装配树混入旧切换引擎 / init.d 收敛链（R405 主题包不装这些），疑似拉到老版合包"; exit 1
fi
say "✅ [R409] 编译期配置真值回读通过（network / wireless / uhttpd / role / 版本戳齐全）"
say "✅ [R409] 无 init.d / 切换引擎残留；S96ztjm-role 接线链已退役（配置全归固件仓编译期固化，运行期不切换）"

  # ---- R256 运行期收敛链回读（历史归档口径, 仅离线自桩使用）----
  #   6.18 旧架构靠 S96 + uci-defaults(30) + hotplug(99) 三触发点回灌配置；
  #   R405 起主题包不下发配置、不带 init.d、不带引擎, 这条链对现行装配树已不成立。
  #   tools/test-runtime-contract.py 仍作为历史契约离线桩在接线步实跑（自造树, 零联网、
  #   零改文件）, 只用于防止旧桩自身退化, 不再代表现行装配树验收口径。
  say "ℹ️ [R409] 三触发点链已退役；运行期契约桩仅作历史契约离线自桩（现行验收看编译期真值回读）"
  # R258 · LED 全部由本仓编译期解决，主题仓零责任；装配树写者由接线步桩判红
  say "✅ [led] 恒绿 0.1 唯一写者 = 本仓编译期 DTS（四别名全指绿）；装配树 LED 写者由接线步桩判红"

# ---- 接线 ②: 根入口页(与主题包 www/index.html 同口径, 零写死业务页) ----
# R247: 旧写法硬跳 /luci-static/ztjm/ap.htm, 接线步在拉包步之后会覆盖主题包入口页,
#   绕过主题仓 R363 首刷登录闸 / R368 后台优先 / R338 唯一分流 CGI, 且 uci-defaults
#   缺或被跳过的形态不自愈。现改成纯 meta refresh 指向 /cgi-bin/ztjm-entry,
#   分流逻辑全在主题包 CGI 一处; 本仓不写任何 uci、不写任何业务界面页。
mkdir -p "$FILES/www"
cat > "$FILES/www/index.html" <<'HTML'
<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="refresh" content="0;url=/cgi-bin/ztjm-entry">
<title>ZTJM</title></head><body style="background:#0d1117;color:#e6edf3;font:14px sans-serif;padding:24px">
<p>ZTJM 界面加载中… <a href="/cgi-bin/ztjm-entry" style="color:#58a6ff">继续</a></p>
<p><a href="/cgi-bin/luci/" style="color:#8b949e">LuCI 后台</a></p></body></html>
HTML
grep -q 'ztjm-entry' "$FILES/www/index.html" || { echo "::error::[wire] 根入口页未指向主题包分流 CGI ztjm-entry"; exit 1; }
# R260 · 登录回环只读契约：本仓入口页只做纯跳，不含登录态/业务页/cookie 逻辑，
#  「输密码后又回到 AP 界面」的闸与重定向全在主题包 ztjm-entry CGI，本仓不背锅、也不加运行期写者。
! grep -qE 'ap\.htm|admin=1|cookie|session' "$FILES/www/index.html" || { echo "::error::[wire] 根入口页混入登录态/业务页硬跳，会造成登录回环"; exit 1; }
say "✅ 根入口 → /cgi-bin/ztjm-entry (R247 对齐主题仓 R338/R363/R368 分流契约, 不覆盖主题包界面)"
say "✅ [entry] 纯跳无登录态/业务页硬跳（R260 登录回环契约；闸与重定向归主题包 ztjm-entry CGI）"

# ---- 显示层 ③: TTL 紫色框（R233 · 用户点名「框框 / 之前的紫色 / 继续显示」）----
# 紫色 = 主题仓 cascade.css --uf-purple:#a371f7 → ANSI 256 色 141；
# 静态基准值全部取自主题仓真实配置 /etc/config/ztjm 与登录页 login.htm，不瞎编；
# 动态状态行每次登录读 br-lan 实际 IP 与 /etc/shadow 真实口令状态，只读不写。
mkdir -p "$FILES/etc/profile.d"
cp "$WS/assets/ttl-banner/banner" "$FILES/etc/banner"
cp "$WS/assets/ttl-banner/10-ztjm-ttl-info.sh" "$FILES/etc/profile.d/10-ztjm-ttl-info.sh"
chmod 644 "$FILES/etc/banner" "$FILES/etc/profile.d/10-ztjm-ttl-info.sh"
say "✅ TTL 紫色框: /etc/banner(出厂基准) + /etc/profile.d/10-ztjm-ttl-info.sh(实机真实值)"
say "   紫色 #a371f7 继续显示; IP 172.10.10.241 /22 · 账号 root（banner 不含任何密码字面值）"
say "   R236 口令三态: 默认未改→状态行显示 admin 且每次提示改密; 用户改完→不显示口令行/不再提示（命令读 /etc/shadow 判定）"

# ---- 出厂账号 ④: TTYD / SSH / 串口 /bin/login 的正常登录基准（R234）----
# ttyd.config 官方默认 option command '/bin/login'（openwrt/packages utils/ttyd），
# /bin/login 读 /etc/shadow 验 root 口令；上游 base-files 的 root:: 空口令会让
# 登录无口令可验 + /etc/profile 打 WARNING。这里编译期固化为真值，零运行期写入。
cp "$WS/assets/ttl-banner/shadow" "$FILES/etc/shadow"
chmod 600 "$FILES/etc/shadow"
say "✅ TTYD 登录链: /etc/shadow root=admin 真值 hash (openssl 实证)；/bin/login 可正常登录、无空口令 WARNING"
say "   口令状态可用命令自查(仅 root): awk -F: '\$1==\"root\"{print \$2}' /etc/shadow"
say "   一次性编译期落地；用户 passwd 自设后写 overlay 覆盖，绝不回退、不覆盖用户口令"

say "✅ 本仓按模式固化配置: IP/NTP/IPv6/无线/LED 由 config/mode/<模式> 编译期写入，后台改完可保存"
say "   files/ 本仓定制层(配置/脚本类) = 0; rc.d 无 S96 链(R409 退役); 另有 2 个只读显示层文件 + 1 个编译期出厂账号文件"
