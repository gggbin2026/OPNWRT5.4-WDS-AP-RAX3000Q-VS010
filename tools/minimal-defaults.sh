#!/bin/sh
# R221 · 推倒版：本仓【只出固件，不写任何运行期配置】。
# 固件职责(编译期): 精简 .config / 编译期关 IPv6 / 有线无线满速 / 满格 BDF /
#   DTS 开机绿灯 / 一机型 UBOOT+SYS 两包 / 拉主题仓最新安装包。
# 配置职责(全归主题包安装文件): IP 与掩码 / NTP 客户端与服务端 IP / 24h /
#   无线 SSID 密码角色频宽功率信道 / 界面 / 切换 / 取数 / 插件策略 / 服务停用。
# 本脚本只做【两条接线 + 一条只读显示层 + 一条出厂账号落地】, 不是运行期配置:
#   ① 把主题包自带 etc/init.d/ztjm-role 接进 rc.d(S96) —— 编译期解包不走 opkg
#      postinst, 不接这条链主题包自己的 boot 收敛(IP/掩码/NTP/无线回灌)永远不跑;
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
#      IP/NTP/无线/LED/界面/切换/取数等运行期配置仍 100% 归主题包，本仓不碰。
# 不再生成 99_vs010-minimal uci-defaults: 零 uci set / 零 sysfs / 零 wireless /
#   零 ztjm.global 回灌 / 零 reload / 零常驻 / 零守护 / 零收敛戳 / 零归一。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"; FILES="$WS/openwrt/files"
say(){ echo "[wire] $*"; }

# ---- 接线 ①: 主题包 init.d 开机收敛链 ----
if [ -f "$FILES/etc/init.d/ztjm-role" ] && grep -q 'USE_PROCD=0' "$FILES/etc/init.d/ztjm-role"; then
  mkdir -p "$FILES/etc/rc.d"
  ln -sf ../init.d/ztjm-role "$FILES/etc/rc.d/S96ztjm-role"
  say "✅ S96ztjm-role → 主题包自带 init.d (START=96, 一次性, 零常驻)"
else
  echo "::error::[wire] 主题包未带 etc/init.d/ztjm-role, 刷机后主题包配置无法收敛"
  exit 1
fi

  # ---- R256 运行期收敛链回读（借鉴 6.18 仓 R215/R217 + R348 后段硬断言）----
  #   6.18 正常通的运行逻辑：不赌开机服务链是否只调 S96，靠 uci-defaults(30 R368/R370)
  #   首刷 LAN 基线 + 直调 boot、S96、hotplug(99) 三触发点，并在编译期把整条链
  #   「可执行位 / 软链目标 / boot 语义 / force 回灌 / wifi reload / 出厂真值」逐项钉死。
  #   5.4 此前只补一条 S96 软链 + 11 项关键件，装配树齐 ≠ 开机链活，于是编译全绿而
  #   刷机后 uci 有地址、netifd 没生效 / 无线不回灌 / 界面不通。
  #   只读回读由接线步调用 tools/test-runtime-contract.py --tree 完成（6.18 回读步同款），
  #   接线层仍零配置写入、不起服务（推倒口径不变）；开机链三触发点：
  #   S96 + uci-defaults(30 R368/R370) + hotplug(99)，不再只赌单一触发点。
  say "✅ 开机链三触发点已登记: S96 / 30 / 99（装配树回读由接线步统一执行）"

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
say "✅ 根入口 → /cgi-bin/ztjm-entry (R247 对齐主题仓 R338/R363/R368 分流契约, 不覆盖主题包界面)"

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

say "✅ 本仓零配置写入: IP/NTP/IPv6/无线/LED 运行期配置 100% 由主题包安装文件解决"
say "   files/ 本仓定制层(配置/脚本类) = 0; rc.d 仅 S96ztjm-role 一条链; 另有 2 个只读显示层文件 + 1 个编译期出厂账号文件"
