#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R436 · 主题界面运行链护栏：登录页可提交 + 取数名称口径回正（编译期注入，零运行期开销）。

用户两张 5.4 AP 实机截图：
  ① 进系统后台输密码点「登录」什么都没有反应 → 主题包 login.htm 是 LuCI sysauth
     模板片段（有 submit 按钮、无 form、无提交 JS），ztjm.js requireLogin() 直接跳它；
  ② 「关联的无线名称好像错了」→ 取数 CGI 把 w24._if 填 UCI 段名
     wireless.@wifi-iface[0]，而 5G wireless._if 填真实 device 名 wifi1；
     radio_count() 只认 wireless.radioN= 段、w24_snr() 写死 iw dev radio0，
     与本仓 wifi0/wifi1 口径错配（射频数量 0 / 2.4G SNR 恒 --）。
R436 修法见 tools/fix-theme-ui-runtime.sh（编译期 2 件落地，主题包仍拉权威最新）。
本桩：仓内核验 + 内嵌同构装配树离线正例/幂等/主题仓已修形态 + 5 类负例判红。
零联网、零改仓、非常驻。
"""
import hashlib, pathlib, re, shutil, subprocess, sys, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]
FIX = ROOT / 'tools/fix-theme-ui-runtime.sh'
total, fail = 0, []


def ck(c, m, extra=''):
    global total
    total += 1
    if not c:
        fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)


# ---- 内嵌同构样本：与主题仓 v1.0.69 三模式包 11 件映射的锚点逐字一致 ----
LOGIN = '''<%# 登录页: 默认账号 root / 密码 admin, 提示及时改密; R303 居中卡片 %>
<link rel="stylesheet" href="/luci-static/ztjm/css/cascade.css?v=1.0.1">
<div class="ztjm-login-wrap">
  <div class="ztjm-browser-tip">建议使用 Chrome 或 Edge 浏览器访问</div>
  <div class="ztjm-login">
    <h1>AP-WDS-ZTJM</h1>
    <div class="field lg-field"><input name="username" value="root" autocomplete="username"></div>
    <div class="field lg-field">
      <input name="password" type="password" placeholder="admin" autocomplete="current-password" data-lg-pwd>
      <button class="lg-eye" type="button" data-lg-eye title="显示密码">显示</button>
    </div>
    <button class="btn primary lg-submit" type="submit">登录</button>
    <div class="lg-foot">ZTJM 无线网桥管理后台</div>
  </div>
</div>
<script>
(function(){var b=document.querySelector('[data-lg-eye]'),i=document.querySelector('[data-lg-pwd]');
  if(!b||!i)return; b.addEventListener('click',function(){ var show=i.getAttribute('type')==='password';
    i.setAttribute('type',show?'text':'password'); b.textContent=show?'隐藏':'显示';});})();
</script>
'''
DATA = '''#!/bin/sh
w5_iface() { :; }
WL_IF="$(uci -q get "$W5_IF.device" 2>/dev/null)"
w24_iface() { :; }
W24_IF="$(w24_iface)"
W24_DEV="$(uci -q get "$W24_IF.device" 2>/dev/null)"
radio_count() {
\tuci -q show wireless 2>/dev/null | awk '
\t\t/^wireless\\.radio[0-9]+=/ { n++ } END { print n+0 }'
}
w24_assoc() { iw dev "$W24_DEV" station dump 2>/dev/null | grep -c '^Station'; }
w24_snr() {
\tlocal dump avg n
\tdump="$(iw dev radio0 station dump 2>/dev/null)"
\tprintf '%s' "$avg"
}
V24_ssid="$(w24_ssid)"
V24_if="$W24_IF"; V24_ht="$(ht_mhz "$W24_DEV")"; V24_snr="$(w24_snr)"
printf '%s'  '"_if":"'"$(jstr "$V24_if")"'"'
'''


# R438 · 主题仓后续版本自己修好三处、且变量名换成 radio_dev 映射后的真 netdev
#   （与线上主题仓现行取数 CGI 逐字同构：R24_DEV / =wifi-device$ / iw dev "$R24_DEV"）
DATA_NEW = '''#!/bin/sh
W24_IF="$(w24_iface)"
W24_DEV="$(uciget "$W24_IF.device")"
R24_DEV="$(radio_dev "$W24_DEV")"
radio_count() {
\tucishow | awk '
\t\t/=wifi-device$/ { n++ } END { print n+0 }'
}
w24_assoc() { iw dev "$R24_DEV" station dump 2>/dev/null | grep -c '^Station'; }
w24_snr() {
\tdump="$(iw dev "$R24_DEV" station dump 2>/dev/null)"
}
V24_if="$R24_DEV"; V24_ht="$(ht_mhz "$W24_DEV")"; V24_snr="$(w24_snr)"
printf '%s'  '"_if":"'"$(jstr "$V24_if")"'"'
'''
LOGIN_NEW = '''<div class="ztjm-login-wrap">
<form class="ztjm-login" id="ztjm-login-form" method="post" action="/cgi-bin/luci">
  <input name="luci_username" value="root">
  <input name="luci_password" type="password" data-lg-pwd>
  <button class="btn primary lg-submit" type="submit">登录</button>
</form>
<script>
(function(){var f=document.getElementById('ztjm-login-form');})();
</script>
'''


def tree(td, login=LOGIN, data=DATA):
    p = pathlib.Path(td) / 'tree'
    (p / 'www/luci-static/ztjm').mkdir(parents=True, exist_ok=True)
    (p / 'www/cgi-bin').mkdir(parents=True, exist_ok=True)
    (p / 'www/luci-static/ztjm/login.htm').write_text(login, 'utf8')
    (p / 'www/cgi-bin/ztjm-data').write_text(data, 'utf8')
    return p


def run(p):
    return subprocess.run(['sh', str(FIX), str(p)], capture_output=True, text=True, cwd=str(ROOT))


def sha(p):
    return hashlib.sha256(p.read_bytes()).hexdigest()


def check_tree(p, tag):
    L = (p / 'www/luci-static/ztjm/login.htm').read_text('utf8')
    D = (p / 'www/cgi-bin/ztjm-data').read_text('utf8')
    forms = [x for x in re.findall(r'<form\b[^>]*>', L) if 'action=' in x]
    ck(len(forms) == 1 and L.count('</form>') == 1, '%s 登录页可提交 form 恰好一对（注释字面量不计）' % tag)
    ck('action="/cgi-bin/luci"' in forms[0] and 'method="post"' in forms[0],
       '%s 登录 POST 到 /cgi-bin/luci' % tag)
    ck('name="luci_username"' in L and 'name="luci_password"' in L, '%s LuCI sysauth 字段名正名' % tag)
    ck(L.index('<form') < L.index('type="submit"') < L.index('</form>'), '%s 登录按钮在 form 内（点了会发请求）' % tag)
    ck('<%#' not in L and 'data-lg-eye' in L and 'data-lg-pwd' in L, '%s 模板注释清除 / 显示密码功能保留' % tag)
    ck('setInterval' not in L and 'setTimeout' not in L and 'http://' not in L,
       '%s 零定时器/零外链（低占用口径）' % tag)
    # R438：认口径不认变量名（主题仓后续版本换 R24_DEV 等真名变量仍为真值）
    m = re.search(r'^V24_if="\$([A-Za-z0-9_]+)"', D, re.M)
    ck(bool(m) and m.group(1) != 'W24_IF' and 'DEV' in m.group(1),
       '%s 2.4G 射频接口回真实 device 名（与 5G 同口径）' % tag)
    ck('/=wifi-device$/ { n++ }' in D and '/^wireless\\.radio[0-9]+=/ { n++ }' not in D,
       '%s 射频数量按 wifi-device 段类型数（不认 radioN 段名）' % tag)
    ck(bool(re.search(r'iw dev "\$[A-Za-z0-9_]*DEV[A-Za-z0-9_]*" station dump', D))
       and 'iw dev radio0 station dump' not in D,
       '%s 2.4G SNR 不写死 radio0' % tag)
    ck((p / 'www/cgi-bin/ztjm-data').stat().st_mode & 0o111, '%s 取数 CGI 可执行' % tag)


def main():
    print('--- R436 主题界面运行链护栏（仓内 + 离线同构装配树）---', flush=True)
    # 1. 仓内核验
    ck(FIX.is_file(), 'tools/fix-theme-ui-runtime.sh 在位')
    s = FIX.read_text('utf8')
    y = (ROOT / '.github/workflows/build.yml').read_text('utf8')
    ck('sh "$GITHUB_WORKSPACE/tools/fix-theme-ui-runtime.sh"' in y, '接线步接入 R436 落地（拉包之后、编译之前）')
    ck('tools/fix-theme-ui-runtime.sh' in (ROOT / 'tools/test-ci-critical-path.py').read_text('utf8'),
       'R435 关键路径护栏 LAND 收录本落地')
    ck('test-theme-ui-runtime.py' in (ROOT / 'tools/verify-full-repo.py').read_text('utf8'), '本桩纳入 SELFTESTS')
    ck('test-theme-ui-runtime.py' in (ROOT / 'CHECKSUMS.sha256').read_text('utf8'), '本桩纳入校验清单')
    for bad in ('uci set', 'uci commit', 'wifi up', 'init.d', 'rc.d', 'curl ', 'wget ', 'systemctl',
                'v1.0.69', 'zv1.'):
        ck(bad not in s, '落地脚本零运行期写者/零联网/零版本字面量: %s' % bad)
    ck('def ok(' in s and '语义回读' in s and 'R438' in s,
       'R438 取数口径为语义判据（主题仓换变量名不再误判形态未知）')
    for m in ('AP', 'WDS-Z', 'WDS-K'):
        w = (ROOT / 'config/mode' / m / 'wireless').read_text('utf8')
        ck("config wifi-device 'wifi0'" in w and "config wifi-device 'wifi1'" in w,
           '%s 无线 wifi0/wifi1 段名真值未动（LED 绿灯/SSID 口径不退化）' % m)
    u = (ROOT / 'config/mode/AP/uhttpd').read_text('utf8')
    ck('list lua_prefix' in u and "option ubus_prefix '/ubus'" in u,
       'R434 会话链两项仍在（R436 不覆盖 uhttpd）')

    # 2. 离线正例 + 幂等
    with tempfile.TemporaryDirectory() as td:
        p = tree(td)
        r = run(p)
        ck(r.returncode == 0, '离线正例：落地脚本 exit=0', r.stdout + r.stderr)
        check_tree(p, '正例')
        h1 = (sha(p / 'www/luci-static/ztjm/login.htm'), sha(p / 'www/cgi-bin/ztjm-data'))
        r2 = run(p)
        ck(r2.returncode == 0 and h1 == (sha(p / 'www/luci-static/ztjm/login.htm'), sha(p / 'www/cgi-bin/ztjm-data')),
           '幂等：二次落地内容逐字节不变', r2.stdout + r2.stderr)
        ck('幂等跳过' in r2.stdout, '幂等：主题仓已修形态显式跳过')

        # 3. 主题仓自带可提交登录页 + 已修取数：不重复包 form、不判红
        p2 = tree(td, login=LOGIN.replace('<div class="ztjm-login-wrap">',
                                         '<form method="post" action="/cgi-bin/luci">\n<div class="ztjm-login-wrap">')
                             .replace('name="username"', 'name="luci_username"')
                             .replace('name="password"', 'name="luci_password"')
                             .replace('<script>', '</form>\n<script>'),
                  data=DATA.replace('V24_if="$W24_IF"', 'V24_if="$W24_DEV"')
                           .replace('/^wireless\\.radio[0-9]+=/ { n++ }', '/=wifi-device$/ { n++ }')
                           .replace('iw dev radio0 station dump', 'iw dev "$W24_DEV" station dump'))
        r3 = run(p2)
        ck(r3.returncode == 0, '主题仓已自带修法：幂等跳过不判红', r3.stdout + r3.stderr)
        ck(p2.joinpath('www/luci-static/ztjm/login.htm').read_text('utf8').count('<form') == 1,
           '主题仓已修：不重复包 form')

        # 3b. R438 主题仓新形态（自带 form + R24_DEV 真 netdev）：幂等跳过、逐字节不变、不判红
        p4 = tree(td, login=LOGIN_NEW, data=DATA_NEW)
        h4 = (sha(p4 / 'www/luci-static/ztjm/login.htm'), sha(p4 / 'www/cgi-bin/ztjm-data'))
        r4 = run(p4)
        ck(r4.returncode == 0, 'R438 主题仓新形态：接线步不再判红（旧字面量锚点同型回归）',
           r4.stdout + r4.stderr)
        ck('主题仓已自带三处口径' in r4.stdout, 'R438 语义判据命中并显式跳过')
        ck(h4 == (sha(p4 / 'www/luci-static/ztjm/login.htm'), sha(p4 / 'www/cgi-bin/ztjm-data')),
           'R438 主题仓新形态逐字节不改（不覆盖上游修法）')
        ck((p4 / 'www/cgi-bin/ztjm-data').stat().st_mode & 0o111,
           'R438 跳过分支仍保证取数 CGI 可执行')

        # 4. 负例：形态异常一律判红，绝不静默装
        neg = [
            ('登录页缺 wrap 锚点', lambda t: t.replace('<div class="ztjm-login-wrap">', '<div class="x">'), DATA),
            ('登录页有 form 但缺 LuCI 字段名',
             lambda t: t.replace('<div class="ztjm-login-wrap">', '<form>\n<div class="ztjm-login-wrap">'), DATA),
            ('登录页混入定时器', lambda t: t.replace('<script>', '<script>setInterval(function(){},1000);'), DATA),
            ('取数 CGI 缺 V24_if 锚点', LOGIN and (lambda t: t), DATA.replace('V24_if="$W24_IF"', 'V24_if="$OTHER"')),
            ('取数 CGI 缺 radio_count 锚点', LOGIN and (lambda t: t),
             DATA.replace('/^wireless\\.radio[0-9]+=/ { n++ }', '/^wireless\\.xyz=/ { n++ }')),
            ('取数 CGI 缺 w24_snr 源锚点且目标也不在', LOGIN and (lambda t: t),
             DATA.replace('iw dev "$W24_DEV" station dump', 'iw dev "$V24_DEV" station dump')
                 .replace('iw dev radio0 station dump', 'iw dev xyz0 station dump')),
        ]
        for name, lm, dm in neg:
            shutil.rmtree(p, ignore_errors=True)
            p = tree(td, login=lm(LOGIN), data=dm)
            r = run(p)
            ck(r.returncode != 0, '负例判红：' + name, r.stdout[-400:] + r.stderr[-400:])

        # 5. 清空后重建：接线步真链顺序（拉包解包 10 件 → 落地 → 3 回读）不受影响
        fetch = (ROOT / 'tools/fetch-mode-theme.sh').read_text('utf8')
        ck("'www/luci-static/ztjm/login.htm'" in fetch and 'R441 10 项装机映射' in fetch,
           'R441 拉包链 10 项映射仍含 login.htm（R436 在其后落地，不改包内一个字）')
        ck('R441 系统后台入口' in fetch and 'legacy_panel' in fetch,
           'R441 拉包链后台入口为语义判据（不锁 admin.htm 面板实现）')

    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0


if __name__ == '__main__':
    sys.exit(main())
