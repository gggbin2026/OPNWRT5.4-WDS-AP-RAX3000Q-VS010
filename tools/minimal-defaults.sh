#!/bin/sh
# R221 · 推倒版：本仓【只出固件，不写任何运行期配置】。
# 固件职责(编译期): 精简 .config / 编译期关 IPv6 / 有线无线满速 / 满格 BDF /
#   DTS 开机绿灯 / 一机型 UBOOT+SYS 两包 / 拉主题仓最新安装包。
# 配置职责(全归主题包安装文件): IP 与掩码 / NTP 客户端与服务端 IP / 24h /
#   无线 SSID 密码角色频宽功率信道 / 界面 / 切换 / 取数 / 插件策略 / 服务停用。
# 本脚本只做【两条接线】, 不是配置:
#   ① 把主题包自带 etc/init.d/ztjm-role 接进 rc.d(S96) —— 编译期解包不走 opkg
#      postinst, 不接这条链主题包自己的 boot 收敛(IP/掩码/NTP/无线回灌)永远不跑;
#   ② 根跳转页 → 主题界面(输入设备 IP 进 ZTJM 界面, 不进 LuCI 登录页)。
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

# ---- 接线 ②: 根跳转入口(界面本体由主题包提供) ----
mkdir -p "$FILES/www"
cat > "$FILES/www/index.html" <<'HTML'
<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<meta http-equiv="refresh" content="0; url=/luci-static/ztjm/ap.htm">
<title>ZTJM</title></head><body style="background:#0d1117;color:#e6edf3;font:14px sans-serif;padding:24px">
<p>ZTJM 界面加载中… <a href="/luci-static/ztjm/ap.htm" style="color:#58a6ff">立即进入</a></p>
<p><a href="/cgi-bin/luci/" style="color:#8b949e">LuCI 后台</a></p></body></html>
HTML
say "✅ 根跳转 → /luci-static/ztjm/ap.htm (R193 实证: uhttpd 无 index_page, 改根页即生效)"

say "✅ 本仓零配置写入: IP/NTP/IPv6/无线/LED 运行期配置 100% 由主题包安装文件解决"
say "   files/ 本仓定制层 = 0; rc.d 仅 S96ztjm-role 一条链"
