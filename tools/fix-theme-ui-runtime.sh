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

# ---- ② 取数 CGI：三处名称口径（语义判据；主题仓已修幂等跳过 / 老形态精确补 / 真未知拒编）----
#   R438：主题仓后续版本自己修好了三处，且变量名换成了 radio_dev 映射后的真 netdev
#   （V24_if="$R24_DEV" / iw dev "$R24_DEV"）。旧脚本按旧包字面量硬锚点，
#   源锚点不在、目标字面量也不同 → 误判「形态未知」拒编，把 9 个 job 全挡在接线步。
#   现改为认口径不认变量名：三处语义达成即幂等跳过，老形态仍精确补，真缺件才拒编。
if ! python3 - "$DATA" <<'PYDATA'
import sys, pathlib, re
p = pathlib.Path(sys.argv[1]); s = p.read_text('utf8')
def die(m): raise SystemExit('::error::[r438-data] ' + m)
def ok(t):
    # ① 2.4G 射频接口绑真实 device/VAP 变量，不能是 UCI 段名变量 W24_IF
    m = re.search(r'^V24_if="\$([A-Za-z0-9_]+)"', t, re.M)
    c1 = bool(m) and m.group(1) != 'W24_IF' and 'DEV' in m.group(1)
    # ② 射频数量按 wifi-device 段类型真值数，且无旧 radioN 段名判据
    c2 = '/=wifi-device$/ { n++ }' in t and '/^wireless\\.radio[0-9]+=/ { n++ }' not in t
    # ③ 2.4G SNR 用设备真值变量，不写死 radio0
    c3 = bool(re.search(r'iw dev "\$[A-Za-z0-9_]*DEV[A-Za-z0-9_]*" station dump', t)) \
         and 'iw dev radio0 station dump' not in t
    return c1 and c2 and c3
if ok(s):
    print('[r438-data] 主题仓已自带三处口径（语义判据命中），幂等跳过，不改包内一个字')
    sys.exit(0)
# (说明, 老形态源锚点, 目标)
PATCH = [
    ('2.4G 射频接口回真实 device 名（与 5G 同口径）',
     'V24_if="$W24_IF"', 'V24_if="$W24_DEV"'),
    ('射频数量按 UCI wifi-device 段类型数（不认 radioN 段名）',
     '/^wireless\\.radio[0-9]+=/ { n++ }', '/=wifi-device$/ { n++ }'),
    ('2.4G SNR 不写死 iw dev radio0',
     'iw dev radio0 station dump', 'iw dev "$W24_DEV" station dump'),
]
for name, src, dst in PATCH:
    if src in s:
        s = s.replace(src, dst)
        print('[r438-data] ✅ 修补老形态：' + name)
    elif dst in s:
        print('[r438-data] 该项已达标：' + name + '（幂等跳过）')
    else:
        die('真形态未知：%s 缺源锚点 %s 也无目标 %s（拒绝静默装）' % (name, src, dst))
if not ok(s):
    die('三处口径语义回读未全达成（拒绝静默装）')
p.write_text(s, 'utf8')
t = p.read_text('utf8')
if not ok(t):
    die('落地后语义回读失败')
print('[r438-data] ✅ 三处口径语义回读通过；取数 CGI 仍只读 uci/iwinfo/iw，零新增请求/进程/定时器')
PYDATA
then
  echo "::error::[r438] 取数 CGI 名称口径修补失败（详见 [r438-data] 诊断）"; exit 1
fi
chmod 755 "$DATA"

# ---- ③ 装配树硬回读：登录页可提交 + 取数三口径 + CGI 可执行 + 零运行期写者 ----
# 不锁 form 的 class：主题仓若已自带可提交登录页（幂等跳过分支），同样要过这条回读
# R438：只数带 action 的真实 form 开标签——主题仓新登录页的 JS 注释里也写了
#   「<form method=post>」两处，旧 grep -c '<form' 会数成 3 而误判红。
if ! python3 - "$LOGIN" <<'PYFORM'
import sys, pathlib, re
s = pathlib.Path(sys.argv[1]).read_text('utf8')
forms = [x for x in re.findall(r'<form\b[^>]*>', s) if 'action=' in x]
if len(forms) != 1 or 'action="/cgi-bin/luci"' not in forms[0] or 'method="post"' not in forms[0]:
    raise SystemExit('::error::[r438-form] 缺唯一可提交 form 或 POST 目标不对')
if 'name="luci_username"' not in s or 'name="luci_password"' not in s:
    raise SystemExit('::error::[r438-form] 缺 LuCI sysauth 字段名')
print('[r438-form] ✅ 唯一 form POST /cgi-bin/luci + 两字段名（注释里的字面量不计入）')
PYFORM
then exit 1; fi
# R438：语义回读，不锁死某个版本的变量名（主题仓 W24_DEV / R24_DEV 等真名变量都认）
grep -Eq '^V24_if="\$[A-Za-z0-9_]*DEV[A-Za-z0-9_]*"' "$DATA" || { echo "::error::[r438] 2.4G 射频接口口径未回正"; exit 1; }
grep -Fq '/=wifi-device$/ { n++ }' "$DATA" || { echo "::error::[r438] 射频数量口径未回正"; exit 1; }
grep -Eq 'iw dev "\$[A-Za-z0-9_]*DEV[A-Za-z0-9_]*" station dump' "$DATA" \
  && ! grep -Fq 'iw dev radio0 station dump' "$DATA" || { echo "::error::[r438] 2.4G SNR 仍写死 radio0"; exit 1; }
[ -x "$DATA" ] || { echo "::error::[r436] 取数 CGI 不可执行（界面数值会全 --）"; exit 1; }
say "✅ 编译期两件落地完成：登录页可提交 + 取数名称口径回正；主题包仍为当次权威最新版"
say "   不动三模式无线真值 / SSID / wifi0-wifi1 段名 / LED 绿灯 DTS / 包集 / uhttpd-luci 真值"
