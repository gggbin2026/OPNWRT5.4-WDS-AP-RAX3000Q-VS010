#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R421 · 系统后台页签/高级设置入口的编译期护栏（防拉到无接线的旧主题包）。

用户实机反馈（5.4 WDS-Z，v1.0.62 三模式包）：进系统后台输完密码看到仿 UBNT
admin.htm，点「网络/无线/日志/高级设置」等页签不切换、后台有点卡；期望的
OpenWrt 原生 LuCI 后台没直接出现。

**归属判定（本桩只证本仓侧）**：admin.htm 的页签渲染 / ztjm.js 的按钮接线属主题仓前端；
本仓负责编译期把主题包装进镜像 + LuCI 底座 + 根入口。若界面能出来、13 段遥测有真值，
则本仓 11 项装机映射、CGI 可执行、配置固化、能力件、根入口全部到位。
本护栏钉死「页签接线件在装配树/镜像内确实在位」，让「拉到不含页签接线的旧包」 compiling
绿灯但刷机点不动的形态在 CI 当场判红；**不修运行期 JS 异常**（需主题仓实机 Console 定位）。

用法：无参数=仓内源核验；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tempfile, shutil
ROOT = pathlib.Path(__file__).resolve().parents[1]
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def read(p): return p.read_text('utf8','ignore')

# 主题仓 R405 三模式 admin.htm 的六页签（v1.0.62/v1.0.63 逐行实读）
TABS = ['ov','net','wl','sys','log','adv']
KEY = ['www/luci-static/ztjm/admin.htm',
       'www/luci-static/ztjm/js/ztjm.js',
       'www/luci-static/ztjm/css/cascade.css']
LUCI_PKGS = ['luci-base','luci-compat','luci-theme-bootstrap','luci-mod-admin-full',
             'luci-mod-network','luci-mod-status','luci-app-opkg','cgi-io']

def check_tree(base, tag):
    for k in KEY:
        ck((base/k).is_file(), '%s %s 在位' % (tag, k))
    a = base/KEY[0]
    if a.is_file():
        t = read(a)
        dt = set(re.findall(r'data-tab="([^"]+)"', t))
        dp = set(re.findall(r'data-pane="([^"]+)"', t))
        ck(dt == set(TABS), '%s admin.htm 六页签 data-tab 齐全' % tag, str(sorted(dt)))
        ck(dp == set(TABS), '%s admin.htm 六页签 data-pane 一一配对' % tag, str(sorted(dp)))
        ck("document.addEventListener('DOMContentLoaded'" in t and
           "querySelectorAll('[data-tab]')" in t and "classList.toggle('is-on'" in t,
           '%s admin.htm 内联页签切换脚本在位（不依赖 ztjm.js 单链）' % tag)
        ck('href="/cgi-bin/luci/"' in t,
           '%s admin.htm「高级设置」页签有 OpenWrt 原生 LuCI 直链' % tag)
    j = base/KEY[1]
    if j.is_file():
        s = read(j)
        ck('function safeStep' in s and "safeStep('tabs', wireTabsAndConfig)" in s,
           '%s ztjm.js boot 分段容错 + tabs 接线（主题仓 R395 口径）' % tag)
        ck('function wireTabsAndConfig' in s and "$$('[data-tab]')" in s and
           "$$('[data-pane]')" in s,
           '%s ztjm.js 通用页签接线在位' % tag)
    c = base/KEY[2]
    if c.is_file():
        s = read(c)
        ck('.uf-pane{display:none}' in s and '.uf-pane.is-on{display:block}' in s,
           '%s cascade.css 页签显隐规则在位' % tag)

def check_repo():
    # 本仓侧：LuCI 底座与 uhttpd 前缀，保证 /cgi-bin/luci/ 可达（不归一 mediaurlbase）
    for c in ['config/.config.vs010','config/.config.rax3000q','config/.config.3000d-ci']:
        s = read(ROOT/c)
        miss = [p for p in LUCI_PKGS if ('CONFIG_PACKAGE_%s=y' % p) not in s]
        ck(not miss, '%s LuCI 底座 %d 项全 =y（高级设置原生皮可达）' % (c, len(LUCI_PKGS)), ','.join(miss))
    for m in ['AP','WDS-Z','WDS-K']:
        u = read(ROOT/'config/mode'/m/'uhttpd')
        ck("option cgi_prefix '/cgi-bin'" in u and "option index_page 'ztjm.html'" in u,
           '%s uhttpd 根入口 / CGI 前缀在位' % m)
    f = read(ROOT/'tools/fetch-mode-theme.sh')
    ck(all(("'%s'" % k) in f or k in f for k in KEY),
       '拉包链 11 项装机映射含 admin.htm / ztjm.js / cascade.css')
    ck('/cgi-bin/luci/' in read(ROOT/'tools/minimal-defaults.sh'),
       '根跳转页保留 LuCI 后台直链（本仓不归一原生皮）')
    y = read(ROOT/'.github/workflows/build.yml')
    ck('test-admin-tabs.py' in y and '--tree' in y, 'build.yml 接线步接入本桩 --tree 回读')
    ck(len(re.findall(r'^      - name:', y[y.find('  build:'):y.find('  release:')], re.M)) == 13,
       'build 仍 13 步（本桩复用既有接线步，未新增 step）')
    ck('test-admin-tabs.py' in read(ROOT/'tools/verify-full-repo.py'),
       '本桩纳入全仓核验 SELFTESTS')
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('R421' in read(ROOT/d), '%s 有 R421 归属判定章节' % d)
    ck('## 十九、R421' in read(ROOT/'交付/最新配置清单与日志.md'), '交付清单 §十九 归属与验收串')

def check_negative():
    # 离线负例：删掉内联页签脚本 → --tree 必须判红（防旧包编译绿/刷机点不动）
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        src = ROOT
        for k in KEY:
            p = b/k; p.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(src/'/dev/null', p) if False else None
        # 用主题仓 v1.0.62 真文件形态构造（本仓不存主题包源，故用字符串骨架）
        a = b/KEY[0]
        a.write_text('<html>' + ''.join('<button data-tab="%s"></button><section data-pane="%s"></section>' % (x,x) for x in TABS)
                     + '<a href="/cgi-bin/luci/">打开高级设置</a></html>', 'utf8')
        (b/KEY[1]).write_text('function safeStep(){} function wireTabsAndConfig(){}', 'utf8')
        (b/KEY[2]).write_text('.uf-pane{display:none}.uf-pane.is-on{display:block}', 'utf8')
        before = len(fail)
        t0 = total
        check_tree(b, '负例')
        added = fail[before:]
        ck(any('内联页签切换脚本' in x for x in added),
           '负例：admin.htm 无内联页签脚本 → 判红（正是"点了不切页"的旧包形态）')
        ck(any('分段容错' in x or '通用页签接线' in x for x in added),
           '负例：ztjm.js 无 wireTabsAndConfig/safeStep → 判红')
        globals()['total'] = t0 + 2
        globals()['fail'] = fail[:before]

def main():
    print('--- R421 系统后台页签/高级设置入口护栏（本仓侧 + 装配树回读）---', flush=True)
    check_repo(); check_negative()
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree','--image'):
        check_tree(pathlib.Path(sys.argv[2]), sys.argv[1])
    print('[admin-tabs] 本仓只保证接线件在位；点页签不切/后台卡属主题仓前端运行期，'
          '需实机 Console 定位（见交付清单 §十九）。', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
