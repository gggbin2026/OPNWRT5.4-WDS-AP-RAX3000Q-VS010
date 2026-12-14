#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65cr · 高级后台「去白 → UBNT 深蓝」护栏（只读 / 不联网；check-all.sh 挂载）

用户诉求：「高级后台界面的白色按钮、图片等问题修改为 ubnt 主题界面那种蓝色，
修界面一定要出图片」。

根因：workflow 把 Argon v2.4.3 原版 cascade.css + 官方 dark.css（ubnt-dark.css）
+ 本仓 overlay 依次拼接；overlay 用 `html body … !important` 特异性最高，
旧 overlay 整片写 #ffffff / #f4f6fa，把暗皮又盖回浅色 → 实机高级后台
白色按钮 / 白卡片 / 白登录框 / 白图标，与三套仿 UBNT 界面割裂。

r29.65cs 扩展：从「高级后台一个 overlay」扩到【所有界面】——
  常用设置（vs010-setup.js 内联 .vsf CSS）、LuCI 六视图（各自内联浅色 CSS）、
  根界面 variant/ubnt-index.html、AP/WDS/ubnt 三页、linkcard 共享 JS。
  上一轮只改了 cascade.css，这些自带内联样式的页面仍是白底浅蓝紫渐变；
  本轮把 189 处颜色常量统一到 --u-* 同源色板，并把内存口径 / 刷新文案一并收口。

修复口径（本护栏锁死）：
  ① 唯一色板 = www/vs010-ubnt.css 的 --u-*（nav/card/soft/line/brand/tx/mut）
  ② --dark-primary 紫 #483d8b → 品牌蓝 #2f7bff，一处变量收口 Argon dark 皮
  ③ 按钮 / 输入 / 卡片 / 表格 / tabs / 进度条 / 登录页全部深蓝，主操作品牌蓝实心
  ④ 单色 SVG / 图标伪元素染品牌蓝；内联白色块兜底改深蓝
  ⑤ STANDARDS 第二十三节：只改颜色/背景/边框/圆角/阴影/字体/filter，不碰布局
  ⑥ 编译链零改动（5.4 每次 install 覆盖，无 6.18 那种 feed_css 标记短路）
"""
import hashlib
import pathlib
import re
import shutil
import sys
import tempfile

S = pathlib.Path(__file__).resolve().parent.parent          # sourcebuild/
R = S.parent.parent                                         # 仓库根
OVERLAY = S / 'files/www/luci-static/vs010-ubnt/css/cascade.css'
PALETTE = S / 'files/www/vs010-ubnt.css'
WORKFLOW = R / '.github/workflows/vs010-build.yml'

LIGHT_FILL = ('#ffffff', '#f4f6fa', '#f7f9fc', '#eef2f9', '#eef4ff',
              '#e6ebf3', '#d8e0ed', '#1b2b45', '#5a6b85')


def load(root):
    s = root / 'vs010-custom/sourcebuild'
    return {
        'css': (s / 'files/www/luci-static/vs010-ubnt/css/cascade.css').read_text('utf-8'),
        'pal': (s / 'files/www/vs010-ubnt.css').read_text('utf-8'),
        'wf': (root / '.github/workflows/vs010-build.yml').read_text('utf-8'),
        'ca': (s / 'tools/check-all.sh').read_text('utf-8'),
        'setup': (s / 'files/www/vs010-setup.js').read_text('utf-8'),
        'root': (s / 'variant/ubnt-index.html').read_text('utf-8'),
        'ap': (s / 'files/www/ap/index.html').read_text('utf-8'),
        'br': (s / 'files/www/bridge/index.html').read_text('utf-8'),
        'link': (s / 'files/www/vs010-linkcard.js').read_text('utf-8'),
        'views': {p.name: p.read_text('utf-8') for p in
                  sorted((s / 'files/usr/lib/lua/luci/view').glob('vs010_*.htm'))},
    }


def check(root, quiet=False):
    bad = []
    def ck(c, m):
        if not c:
            bad.append(m)

    t = load(root)
    css, pal = t['css'], t['pal']
    # 只看真实规则行：先整段剥离 /* … */ 注释块（含多行），避免说明文字里的旧色值误判
    rules = re.sub(r'/\*.*?\*/', '', css, flags=re.S)
    rules = '\n'.join(l for l in rules.splitlines() if l.strip())

    # ① 色板同源
    uvars = dict(re.findall(r'--u-(nav|nav2|brand|line|card|soft|tx|mut)\s*:\s*(#[0-9a-fA-F]{6})', pal))
    ck(len(uvars) >= 8, '三界面 --u-* 色板解析失败')
    for k in ['nav', 'nav2', 'brand', 'line', 'card', 'soft', 'tx', 'mut']:
        ck(uvars.get(k, '').lower() in css.lower(), 'overlay 缺同源色 --u-' + k + '=' + uvars.get(k, ''))
    ck('--dark-primary: #2f7bff' in css and '#483d8b' not in rules,
       'Argon dark 皮的紫色 --dark-primary 未归一为品牌蓝')

    # ② 白填充清零（文字色 #ffffff 不算，只看 background / border-color 前的白）
    for c in LIGHT_FILL:
        for m in re.finditer(r'(background|background-color|border|border-color)[^;:]*:\s*' + re.escape(c), rules, re.I):
            bad.append('残留浅色填充/边框：' + m.group(0)[:80])
    ck('background-color: #17273c !important' in rules, '普通按钮/输入未落到 UBNT soft 深蓝')
    ck('background: #2f7bff !important' in rules, '主操作按钮未用品牌蓝实心')
    ck('background: #132033 !important' in rules, '卡片/标题未落到 UBNT card 深蓝')

    # ③ 图片 / 图标
    ck('filter: invert(56%) sepia(62%)' in rules, '单色图标染蓝 filter 缺失')
    ck('img.svgmonochrome' in rules and 'img[src$=".svg"]' in rules,
       'SVG 图标选择器不全（白图标会漏网）')
    ck('td[class$="-icon"]::before' in rules, '文件管理器图标伪元素未收口')
    ck('[style*="background:#fff"]' in rules, '内联白色块兜底规则缺失')

    # ④ 登录页 / 顶栏 / 进度条
    ck('html body .login-page .login-container .login-form' in css and
       'background-color: #132033 !important' in rules, '登录框仍是浅色')
    ck('html body .cbi-progressbar div { background-color: #2f7bff' in css,
       '进度条填充不是品牌蓝')
    ck('html body header.bg-primary' in css and 'background-color: #132033 !important' in rules,
       '顶栏仍是白')
    ck('html body header::after { background-color: #2f7bff' in rules,
       '顶栏 2rem 装饰条未改品牌蓝（会盖住按钮）')
    ck('html body code, html body pre, html body var' in rules,
       '行内 code 白底补丁未收口')

    # ⑤ STANDARDS：不碰布局属性
    # (?<![-\w]) 排除 min-width: 这类媒体查询条件，只看真实属性赋值
    layout = re.findall(r'(?<![-\w])(display|visibility|position|width|height|float|overflow)\s*:', rules)
    ck(not [x for x in layout if x != 'display'], 'overlay 写了布局属性：' + ','.join(layout))
    ck(rules.count('display: block') <= 2,
       'display:block 只允许两处品牌副标伪元素（侧栏 + 登录页）')

    # ⑦ r29.65cs · 所有界面：浅色清零 + 色板同源
    ui = [('setup.js', t['setup']), ('根界面', t['root']), ('AP 页', t['ap']),
          ('WDS 页', t['br']), ('linkcard', t['link'])] + \
         sorted(t['views'].items())
    LEGACY = ('#f5f7fa', '#fafbfd', '#eaf1fa', '#1b2430', '#1677d2', '#7a5cf0',
              '#6f56e8', '#eef7f0', '#fdeaea', '#fff4e5', '#f7f7f7')
    for name, txt in ui:
        body = re.sub(r'/\*.*?\*/', '', txt, flags=re.S)
        for c in LEGACY:
            ck(c not in body, '%s 残留旧浅色/蓝紫 %s' % (name, c))
        ck('background:#fff' not in body.replace(' ', ''),
           '%s 仍有白底填充 background:#fff' % name)
    ck(len(t['views']) == 6, 'LuCI 六视图数量异常：%d' % len(t['views']))
    # 常用设置 CSS 体量大，要求全套同源色；六视图只有一套导航 CSS，要求核心三色
    for c in ['#2f7bff', '#132033', '#17273c', '#22334b', '#e8eef7', '#8fa3bd']:
        ck(c in t['setup'], 'setup.js 缺同源色 ' + c)
    for name, txt in sorted(t['views'].items()):
        for c in ['#2f7bff', '#17273c', '#9dc0ff']:
            ck(c in txt, '%s 缺同源核心色 %s' % (name, c))

    # ⑧ 内存口径 / 单位 / 刷新文案全界面收口（与 verify-memory-parity.py 同口径）
    ck("String(y.mem_avail).replace(' MiB','')" in t['ap'],
       'AP 页 sysMemAvail 未跟上 MiB（上轮回归）')
    ck("+esc(q.mem_total||'—')+' MiB'" in t['setup'],
       '常用设置 sysChip 内存单位仍是 MB')
    ck("(num(D.memavail)/1024).toFixed(2)+' <small>MiB</small>'" in t['root'],
       '根界面可用内存未统一 MiB 两位小数')
    ck("' GiB'" in t['root'] and "' MiB/s'" in t['root'],
       '根界面 human()/速率单位未归一 GiB / MiB/s')
    ck("(b/1048576).toFixed(2)+' MiB'" in t['root'] and "' MB'" not in t['root'],
       '根界面 human() 小单位仍标 MB（二进制值误标十进制）')
    ck('主面板 30 秒自动刷新' in t['ap'] and '主面板 30 秒自动刷新' in t['br'],
       'AP/WDS 主面板刷新文案未对齐 30s')
    ck('跟随页面自动刷新' in t['link'] and
       "setInterval(function(){ if(!document.hidden) load(false) },6000)" in t['root'],
       '根页 6s 轮询 / linkcard 刷新文案未对齐')
    ck('页面 30 秒刷新一次' in (S / 'files/www/cgi-bin/apstatus').read_text('utf-8'),
       'CGI 注释仍写 10 秒')

    # ⑥ 编译链零改动 + 护栏挂载
    ck('r29.65cr' not in t['wf'], '编译链被误改（本次只动源 overlay）')
    ck('install -m 644 sourcebuild/files/www/luci-static/vs010-ubnt/css/cascade.css' in t['wf'],
       'workflow 不再无条件覆盖 overlay（会有标记短路风险）')
    ck('verify-ubnt-dark-ui.py' in t['ca'], 'check-all.sh 未挂界面配色护栏')

    if not quiet:
        print('[UBNT-DARK-UI] 色板同源 --u-nav=%s / --u-card=%s / --u-brand=%s' %
              (uvars.get('nav'), uvars.get('card'), uvars.get('brand')))
        print('[UBNT-DARK-UI] %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    return bad


def negative():
    """负例真跑：五种回灌都必须判红。"""
    out = []
    with tempfile.TemporaryDirectory(prefix='vs010-ui-neg-') as td:
        base = pathlib.Path(td) / 'tree'
        shutil.copytree(R, base, symlinks=True,
                        ignore=shutil.ignore_patterns('__pycache__', '*.pyc'))
        css = base / 'vs010-custom/sourcebuild/files/www/luci-static/vs010-ubnt/css/cascade.css'
        orig = css.read_text('utf-8')

        # ① 白按钮回灌
        css.write_text(orig.replace('background-color: #17273c !important;',
                                    'background-color: #ffffff !important;', 1), 'utf-8')
        out.append(('白按钮回灌', len(check(base, True)) > 0))
        css.write_text(orig, 'utf-8')

        # ② 图标 filter 被摘
        css.write_text(orig.replace('filter: invert(56%) sepia(62%) saturate(1876%) hue-rotate(206deg) brightness(104%) contrast(104%) !important;',
                                    'filter: invert(90%) !important;'), 'utf-8')
        out.append(('图标染蓝被摘', len(check(base, True)) > 0))
        css.write_text(orig, 'utf-8')

        # ③ 紫色 --dark-primary 回潮
        css.write_text(orig.replace('--dark-primary: #2f7bff !important;',
                                    '--dark-primary: #483d8b !important;'), 'utf-8')
        out.append(('紫色主色回潮', len(check(base, True)) > 0))
        css.write_text(orig, 'utf-8')

        # ④ 写布局属性
        css.write_text(orig.replace('html body { background: #0b1422',
                                    'html body { position: absolute; background: #0b1422'), 'utf-8')
        out.append(('写布局属性', len(check(base, True)) > 0))
        css.write_text(orig, 'utf-8')

        # ⑥ 常用设置白底回潮
        sj = base / 'vs010-custom/sourcebuild/files/www/vs010-setup.js'
        o = sj.read_text('utf-8')
        sj.write_text(o.replace('background:#17273c', 'background:#fafbfd', 1), 'utf-8')
        out.append(('常用设置白底回潮', len(check(base, True)) > 0))
        sj.write_text(o, 'utf-8')

        # ⑦ 根界面单位回潮
        ri = base / 'vs010-custom/sourcebuild/variant/ubnt-index.html'
        r = ri.read_text('utf-8')
        ri.write_text(r.replace("+' MiB'}", "+' MB'}"), 'utf-8')
        out.append(('根界面单位回潮 MB', len(check(base, True)) > 0))
        ri.write_text(r, 'utf-8')

        # ⑧ 上轮 MiB 回归复现
        apf = base / 'vs010-custom/sourcebuild/files/www/ap/index.html'
        a = apf.read_text('utf-8')
        apf.write_text(a.replace("replace(' MiB','')", "replace(' MB','')"), 'utf-8')
        out.append(('AP 页 MiB strip 回灌', len(check(base, True)) > 0))
        apf.write_text(a, 'utf-8')

        # ⑤ 摘护栏挂载
        ca = base / 'vs010-custom/sourcebuild/tools/check-all.sh'
        c = ca.read_text('utf-8')
        ca.write_text(c.replace('python3 tools/verify-ubnt-dark-ui.py ||', '#'), 'utf-8')
        out.append(('摘护栏挂载', len(check(base, True)) > 0))
    return out


if __name__ == '__main__':
    bad = check(R)
    for x in bad:
        print('   ❌', x)
    for name, ok in negative():
        print('   %s 负例：%s' % ('✓' if ok else '❌', name))
        if not ok:
            bad.append('负例未拦：' + name)
    print('UBNT-DARK-UI: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    sys.exit(1 if bad else 0)
