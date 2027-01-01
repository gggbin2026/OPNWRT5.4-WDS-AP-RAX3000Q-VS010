#!/bin/sh
# R436 · 编译期一次性修「系统后台输密码点登录没反应」+「2.4G 关联的无线名称/接口显示错」。
#   实证（用户两张 5.4 AP 实机截图 + 主题仓现行三模式包逐文件核验）：
#     ① 主题包 /www/luci-static/ztjm/login.htm 是 LuCI sysauth 模板片段（<%# ... %> 开头，
#        有 <button type="submit">登录</button> 但【无 <form>、无提交 JS】）。
#        ztjm.js 的 requireLogin() 直接跳这个静态页 → 输密码点「登录」不发任何请求，
#        即「和 6.18 一样，进系统后台输入密码后点什么都没有反应」。
#     ② 主题包取数 CGI /www/cgi-bin/ztjm-data 把 w24._if 填成 UCI 段名 $W24_IF，
#        而 5G 的 wireless._if 填真实 device 名 $WL_IF → 2.4G 栏「射频接口」显示
#        wireless.@wifi-iface[0]、5G 显示 wifi1，两栏口径不一致（「关联的无线名称好像错了」）。
#        同脚本 radio_count() 只数 wireless.radioN= 段、w24_snr() 写死 iw dev radio0，
#        与本仓 wifi0/wifi1 段名口径错配 → 射频数量 0、2.4G SNR 恒 --。
#   修法（编译期、零运行期开销、主题包仍拉权威最新）：
#     ① 基于主题包当次解出的 login.htm 视觉，包一层 form POST /cgi-bin/luci，
#        两个 input 正名为 LuCI sysauth 认的 luci_username / luci_password；
#        登录 POST → LuCI 302 + Set-Cookie sysauth → /cgi-bin/luci 纠偏 →
#        /cgi-bin/ztjm-entry?admin=1 → admin.htm（R434 已补 lua_prefix/ubus_prefix）。
#     ② 取数 CGI 三处精确替换（锚点硬校验；主题仓已修则幂等跳过，形态未知则拒编）。
#   不动：三模式无线全部真值、SSID、wifi0/wifi1 段名、LED 绿灯 DTS、出厂 shadow、
#        .config 包集、uhttpd/luci 真值、主题包其余 10 件、13 步 build / 7 步 release 结构。
#   用法: sh tools/fix-theme-ui-runtime.sh [files目录]   （离线桩可传临时装配树）
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="${1:-$WS/openwrt/files}"
LOGIN="$FILES/www/luci-static/ztjm/login.htm"
DATA="$FILES/www/cgi-bin/ztjm-data"
say(){ echo "[r436] $*"; }
[ -d "$FILES" ] || { echo "::error::[r436] 缺装配树 $FILES（拉包步未落地）"; exit 1; }
[ -s "$LOGIN" ] || { echo "::error::[r436] 主题包缺 $LOGIN（R405 11 件装机映射不完整）"; exit 1; }
[ -s "$DATA" ]  || { echo "::error::[r436] 主题包缺 $DATA（13 段取数 CGI 不完整）"; exit 1; }

# ---- ① 登录页：模板片段 → 可提交的静态登录页（保留主题包全部视觉/字串/显示密码功能）----
if ! python3 - "$LOGIN" <<'PYLOGIN'
import sys, pathlib
p = pathlib.Path(sys.argv[1]); s = p.read_text('utf8')

def die(m): raise SystemExit('::error::[r436-login] ' + m)

# 主题仓若已自带可提交登录页，幂等跳过（不重复包 form、不改它一个字）
if '<form' in s and 'luci_username' in s and 'luci_password' in s:
    print('[r436-login] 主题仓已自带可提交登录页，幂等跳过')
    sys.exit(0)
if '<form' in s:
    die('登录页已有 <form> 但缺 LuCI 字段名（形态未知，拒绝静默装）')
for a in ('<div class="ztjm-login-wrap">', 'name="username"', 'name="password"',
          'type="submit"', '<script>'):
    if a not in s: die('主题包登录页形态未知，缺锚点 %s（拒绝静默装）' % a)
if 'http://' in s or 'https://' in s or 'setInterval' in s or 'setTimeout' in s:
    die('登录页混入外链/定时器（零运行期开销口径）')

lines = [l for l in s.splitlines() if not l.startswith('<%#')]
s = '\n'.join(lines) + '\n'
s = s.replace('name="username"', 'name="luci_username"', 1)
s = s.replace('name="password"', 'name="luci_password"', 1)
s = s.replace('<div class="ztjm-login-wrap">',
              '<form class="ztjm-login-form" method="post" action="/cgi-bin/luci">\n'
              '<div class="ztjm-login-wrap">', 1)
s = s.replace('<script>', '</form>\n<script>', 1)
p.write_text(s, 'utf8')

t = p.read_text('utf8')
for a in ('<form class="ztjm-login-form" method="post" action="/cgi-bin/luci">',
          'name="luci_username"', 'name="luci_password"', 'type="submit"',
          '</form>', 'data-lg-eye', 'data-lg-pwd'):
    if a not in t: die('落地后缺 %s' % a)
if t.count('<form') != 1 or t.count('</form>') != 1: die('form 不是恰好一对（嵌套/漏闭合）')
if '<%#' in t: die('LuCI 模板注释残留（静态页会露出 <%#）')
print('[r436-login] ✅ 静态登录页可提交化：form POST /cgi-bin/luci + luci_username/luci_password'
      ' + 显示密码功能保留；零 JS 定时器/常驻/外链')
PYLOGIN
then
  echo "::error::[r436] 登录页可提交化失败（详见 [r436-login] 诊断）"; exit 1
fi

# ---- ② 取数 CGI：三处名称口径修补（已修幂等跳过 / 形态未知拒编）----
if ! python3 - "$DATA" <<'PYDATA'
import sys, pathlib
p = pathlib.Path(sys.argv[1]); s = p.read_text('utf8')
def die(m): raise SystemExit('::error::[r436-data] ' + m)
# (说明, 源锚点, 目标)
PATCH = [
    ('2.4G 射频接口回真实 device 名（与 5G 同口径）',
     'V24_if="$W24_IF"', 'V24_if="$W24_DEV"'),
    ('射频数量按 UCI wifi-device 段类型数（不认 radioN 段名）',
     '/^wireless\\.radio[0-9]+=/ { n++ }', '/=wifi-device$/ { n++ }'),
    ('2.4G SNR 不写死 iw dev radio0',
     'iw dev radio0 station dump', 'iw dev "$W24_DEV" station dump'),
]
for name, src, dst in PATCH:
    # 先清源残留（同一目标可能在别处天然存在，不能因 dst 已出现就跳过残留），
    # 源不在且目标也不在才是「主题仓形态未知」，拒编不静默装。
    if src in s:
        s = s.replace(src, dst)
        print('[r436-data] ✅ 修补：' + name)
    elif dst in s:
        print('[r436-data] 已修/主题仓自带：' + name + '（幂等跳过）')
    else:
        die('形态未知：%s 缺源锚点 %s 也无目标 %s（拒绝静默装）' % (name, src, dst))
p.write_text(s, 'utf8')
t = p.read_text('utf8')
for _, src, dst in PATCH:
    if dst not in t or src in t: die('落地回读失败：%s（源残留或目标缺失）' % dst)
print('[r436-data] ✅ 三处口径回读通过；取数 CGI 仍只读 uci/iwinfo/iw，零新增请求/进程/定时器')
PYDATA
then
  echo "::error::[r436] 取数 CGI 名称口径修补失败（详见 [r436-data] 诊断）"; exit 1
fi
chmod 755 "$DATA"

# ---- ③ 装配树硬回读：登录页可提交 + 取数三口径 + CGI 可执行 + 零运行期写者 ----
# 不锁 form 的 class：主题仓若已自带可提交登录页（幂等跳过分支），同样要过这条回读
[ "$(grep -c '<form' "$LOGIN")" = "1" ] && grep -q 'action="/cgi-bin/luci"' "$LOGIN" || {
  echo "::error::[r436] 登录页缺唯一 form 或 POST 目标不对（点登录仍会没反应）"; exit 1; }
grep -q 'name="luci_username"' "$LOGIN" && grep -q 'name="luci_password"' "$LOGIN" || {
  echo "::error::[r436] 登录页缺 LuCI sysauth 字段名（POST 会被当未登录）"; exit 1; }
grep -q 'V24_if="\$W24_DEV"' "$DATA" || { echo "::error::[r436] 2.4G 射频接口口径未回正"; exit 1; }
grep -q '/=wifi-device\$/ { n++ }' "$DATA" || { echo "::error::[r436] 射频数量口径未回正"; exit 1; }
grep -q 'iw dev "\$W24_DEV" station dump' "$DATA" || { echo "::error::[r436] 2.4G SNR 仍写死 radio0"; exit 1; }
[ -x "$DATA" ] || { echo "::error::[r436] 取数 CGI 不可执行（界面数值会全 --）"; exit 1; }
say "✅ 编译期两件落地完成：登录页可提交 + 取数名称口径回正；主题包仍为当次权威最新版"
say "   不动三模式无线真值 / SSID / wifi0-wifi1 段名 / LED 绿灯 DTS / 包集 / uhttpd-luci 真值"
