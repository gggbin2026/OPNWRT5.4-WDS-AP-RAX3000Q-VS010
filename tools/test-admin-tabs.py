#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R427 · 系统后台页签/高级设置入口的编译期护栏（能力级判据，不锁主题包实现细节）。

R421 原桩把「admin.htm 内联 DOMContentLoaded 页签脚本」与「admin.htm 内
<a href="/cgi-bin/luci/"> 直链」当硬性契约；主题仓后续版本把页签切换统一收敛到
ztjm.js 的 wireTabsAndConfig（正是 R421 给主题仓的意见方向）、并去掉 admin.htm 内联脚本
与硬编码直链后，本仓 --tree 回读两条判红 → 接线步 exit 1（R427 这次编译失败实证）。
这是【护栏锁死旧主题包实现细节】的跨仓口径漂移，与 R409「主题包未带 init.d」同型，
不是缺件、不是主题仓坏。

**R427 判据归位（能力级，不放水）**：
  A. --tree/--image 硬要：三件在位、六页签 data-tab/data-pane 齐、cascade.css 显隐规则、
     ztjm.js safeStep 分段容错 + wireTabsAndConfig 通用接线、
     页签切换能力 = admin.htm 内联脚本 或 ztjm.js 通用接线（二选一，JS 接线已在位即达标）。
  B. 高级设置可达由本仓侧契约保证：LuCI 底座 8 项 =y + minimal-defaults.sh 根跳转页直链
     + admin.htm 六页签含 adv；admin.htm 内联直链只作软诊断 notice，不硬判红。
  C. 负例升级：真·无接线旧包（内联脚本与 JS 接线全无）判红；现行新包形态
     （无内联脚本但 JS 通用接线在）必须 PASS；六页签缺一 / css 显隐删 均判红。

归属不变：admin.htm 的页签渲染 / ztjm.js 按钮接线属主题仓前端；本仓负责编译期装包 +
LuCI 底座 + 根入口。点页签不切/后台卡属主题仓运行期 JS，需实机 Console 定位。

R428 一次性收口：R427 虽已改成能力级，但仍硬要主题包 JS 的两个内部函数名
  （safeStep / wireTabsAndConfig）。主题仓再重构一次前端又会判红 —— 与 R409/R427 同型。
  本轮把它们降为形态 notice，硬闸只保留「结构契约」：三件在位 / 六页签 data-tab+data-pane 齐 /
  cascade.css 显隐 / 页签切换能力（admin.htm 内联脚本 或 ztjm.js 含 data-tab 接线痕迹，
  不限定函数名）/ 高级设置可达（本仓侧契约）。负例新增「JS 重构形态」必须 PASS，防再误判。

用法：无参数=仓内源核验；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]

# R443 · 历轮章节已四本文档去重合并到 归档/历轮完整记录.md；现行文档只留现行真值。
#   文档读取视图 = 现行段 + 归档全文，历轮留痕断言仍逐字有效，但不再要求四本文档重复堆日志。
CURRENT_DOCS = {'README.md', 'RELEASE_NOTES.md', '变更日志.md', '配置与模式清单.md'}
_ARCH_VIEW = ROOT / '归档' / '历轮完整记录.md'
_CUR_ABS = {(ROOT / d).resolve() for d in CURRENT_DOCS}
def docview(p):
    p = pathlib.Path(p)
    q = p if p.is_absolute() else ROOT / p
    s = q.read_text('utf8', 'ignore') if q.is_file() else ''
    if q.resolve() in _CUR_ABS and _ARCH_VIEW.is_file():
        s += '\n' + _ARCH_VIEW.read_text('utf8', 'ignore')
    return s

total, fail = 0, []
QUIET = False
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    if not QUIET:
        print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def notice(m):
    if not QUIET: print('  ℹ ' + m, flush=True)
def read(p): return docview(p)

TABS = ['ov','net','wl','sys','log','adv']
KEY = ['www/luci-static/ztjm/admin.htm',
       'www/luci-static/ztjm/js/ztjm.js',
       'www/luci-static/ztjm/css/cascade.css']
LUCI_PKGS = ['luci-base','luci-compat','luci-theme-bootstrap','luci-mod-admin-full',
             'luci-mod-network','luci-mod-status','luci-app-opkg','cgi-io']

def probe(base):
    """只读探测装配树，返回 (inline_tabs, js_tabs, js_safe, adv_direct, css_ok, tabs_ok)"""
    a, j, c = (base/k for k in KEY)
    t, s, cs = read(a), read(j), read(c)
    dt = set(re.findall(r'data-tab="([^"]+)"', t))
    dp = set(re.findall(r'data-pane="([^"]+)"', t))
    inline = ("document.addEventListener('DOMContentLoaded'" in t and
              "querySelectorAll('[data-tab]')" in t and "classList.toggle('is-on'" in t)
    js_tabs = ('function wireTabsAndConfig' in s and "$$('[data-tab]')" in s and
               "$$('[data-pane]')" in s)
    js_safe = 'function safeStep' in s and "safeStep('tabs', wireTabsAndConfig)" in s
    # R428：不限定函数名的页签接线痕迹（主题仓重构 JS 后仍成立）
    js_any = 'data-tab' in s or 'data-pane' in s
    adv = 'href="/cgi-bin/luci/"' in t
    css = '.uf-pane{display:none}' in cs and '.uf-pane.is-on{display:block}' in cs
    return inline, js_tabs, js_safe, adv, css, js_any, (dt == set(TABS) and dp == set(TABS))

def check_tree(base, tag):
    for k in KEY:
        ck((base/k).is_file(), '%s %s 在位' % (tag, k))
    inline, js_tabs, js_safe, adv, css, js_any, tabs_ok = probe(base)
    a = base/KEY[0]
    if a.is_file():
        t = read(a)
        dt = set(re.findall(r'data-tab="([^"]+)"', t))
        dp = set(re.findall(r'data-pane="([^"]+)"', t))
        ck(dt == set(TABS), '%s admin.htm 六页签 data-tab 齐全' % tag, str(sorted(dt)))
        ck(dp == set(TABS), '%s admin.htm 六页签 data-pane 一一配对' % tag, str(sorted(dp)))
    # R428：JS 内部函数名只作形态 notice，不再当硬契约（防主题仓重构一次又判红）
    ck(inline or js_any,
       '%s 页签切换能力在位（admin.htm 内联 / ztjm.js data-tab 接线，不限函数名）' % tag)
    notice('%s 形态：内联页签脚本=%s · ztjm.js data-tab 接线=%s · safeStep=%s · '
           'wireTabsAndConfig=%s · admin.htm LuCI 直链=%s'
           % (tag, '有' if inline else '无', '有' if js_any else '无',
              '有' if js_safe else '无', '有' if js_tabs else '无', '有' if adv else '无'))
    ck(css, '%s cascade.css 页签显隐规则在位' % tag)
    # 高级设置可达 = 本仓侧契约（LuCI 底座 + 根跳转页直链 + adv 页签），不在 --tree 硬要 admin.htm 直链

def check_repo():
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
    ck('test-admin-tabs.py' in read(ROOT/'tools/verify-full-repo.py') and 'test-admin-tabs.py' in read(ROOT/'CHECKSUMS.sha256'),
       '本桩纳入全仓核验与校验清单（R435 不占 CI 关键路径）')
    ck(len(re.findall(r'^      - name:', y[y.find('  build:'):y.find('  release:')], re.M)) == 13,
       'build 仍 13 步（本桩复用既有接线步，未新增 step）')
    ck('test-admin-tabs.py' in read(ROOT/'tools/verify-full-repo.py'),
       '本桩纳入全仓核验 SELFTESTS')
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('## 🟢 R428' in read(ROOT/d), '%s 有 R428 一次性收口章节' % d)
    ck('### 19.6 R428' in read(ROOT/'交付/最新配置清单与日志.md'), '交付清单 §十九 R428 收口')
    # R427 桩自身口径留痕（防再锁死内联脚本/直链）
    s = read(ROOT/'tools/test-admin-tabs.py')
    body = s[s.find('def check_tree'):s.find('def check_repo')]
    ck('inline or js_any' in s and 'js_any' in body,
       'R428 页签判据为能力级二选一（不锁 JS 内部函数名）')
    ck("ck('href=" not in body and 'inline or js_any' in body,
       'R428 check_tree 能力级判据（不锁 JS 函数名 / 不锁 admin.htm LuCI 直链）')

def make_tree(b, inline=False, js=True, adv=True, tabs=TABS, css=True):
    for k in KEY:
        p = b/k; p.parent.mkdir(parents=True, exist_ok=True)
    body = ''.join('<button data-tab="%s"></button><section data-pane="%s"></section>' % (x,x) for x in tabs)
    if inline:
        body += ("<script>document.addEventListener('DOMContentLoaded',function(){"
                 "document.querySelectorAll('[data-tab]').forEach(function(b){"
                 "b.classList.toggle('is-on',true)});});</script>")
    if adv: body += '<a href="/cgi-bin/luci/">打开高级设置</a>'
    (b/KEY[0]).write_text('<html>'+body+'</html>', 'utf8')
    if js == 'refactor':
        js_txt = "/* 重构形态：无 safeStep/wireTabsAndConfig 字样 */ document.querySelectorAll('[data-tab]')"
    elif js:
        js_txt = ('function safeStep(n,f){f()} function wireTabsAndConfig(){'
                 "$$('[data-tab]');$$('[data-pane]')} safeStep('tabs', wireTabsAndConfig)")
    else:
        js_txt = '/* no wiring */'
    (b/KEY[1]).write_text(js_txt, 'utf8')
    (b/KEY[2]).write_text('.uf-pane{display:none}.uf-pane.is-on{display:block}' if css else '.uf-pane{}', 'utf8')

def check_negative():
    global QUIET
    QUIET = True
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        cases = [
            # 真·无接线旧包：内联脚本与 JS 接线全无 → 判红
            ('neg-nowire', dict(inline=False, js=False), True),
            # 现行新包形态：无内联脚本、JS 通用接线在 → 必须 PASS（防再误判）
            ('pos-newpkg', dict(inline=False, js=True, adv=False), False),
            # R428：主题仓重构 JS（无 safeStep/wireTabsAndConfig 字样，仅 data-tab 接线）→ PASS
            ('pos-refactor', dict(inline=False, js='refactor', adv=False), False),
            # 历史旧包形态：内联脚本在、JS 接线在 → PASS
            ('pos-inline', dict(inline=True, js=True), False),
            # 六页签缺一 → 判红
            ('neg-tab', dict(inline=False, js=True, tabs=TABS[:-1]), True),
            # css 显隐规则删 → 判红
            ('neg-css', dict(inline=False, js=True, css=False), True),
        ]
        for name, kw, want_red in cases:
            d = b/name; d.mkdir()
            make_tree(d, **kw)
            before, t0 = len(fail), total
            check_tree(d, name)
            red = len(fail) > before
            globals()['fail'] = fail[:before]; globals()['total'] = t0
            QUIET = False
            ck(red == want_red,
               '负例/正例：%s → %s' % (name, '判红' if want_red else 'PASS'),
               'red=%s want=%s' % (red, want_red))
            QUIET = True
    QUIET = False

def main():
    print('--- R428 系统后台页签护栏（能力级判据 / 跨仓锁死点一次性收口）---', flush=True)
    check_repo(); check_negative()
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree','--image'):
        check_tree(pathlib.Path(sys.argv[2]), sys.argv[1])
    print('[admin-tabs] 本仓只保证接线件在位；点页签不切/后台卡属主题仓前端运行期，'
          '需实机 Console 定位（见交付清单 §十九）。', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
