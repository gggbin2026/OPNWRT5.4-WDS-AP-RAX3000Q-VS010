#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R253 · LuCI 主题模板 / 开机 LED 归属 逐行核验桩（零联网、零改仓、非常驻）。

用户实机报错（输入设备 IP 进后台）：
  /usr/lib/lua/luci/dispatcher.lua:723: No valid theme found
真值链（上游 openwrt/luci @ openwrt-21.02 modules/luci-base/luasrc/dispatcher.lua 逐行实读）：
  local function init_template_engine(ctx)
      local media = luci.config.main.mediaurlbase
      if not pcall(tpl.Template, "themes/%s/header" % fs.basename(media)) then
          media = nil
          for name, theme in pairs(luci.config.themes) do ... end
          assert(media, "No valid theme found")   -- 723 行
      end
  → 固件里必须存在 /usr/lib/lua/luci/view/themes/<basename(media)>/header.htm 模板。
  luci-base 自带 /etc/config/luci 默认 mediaurlbase=/luci-static/bootstrap；
  本仓此前把全部 luci-theme-* 设 not set（为断 luci 元包依赖链），主题包只提供
  ZTJM 自有界面 www/luci-static/ztjm + /cgi-bin/ztjm-entry，不提供 LuCI 主题模板
  → 打开 /cgi-bin/luci/ 必 500。R253 单独编 luci-theme-bootstrap 兜底。

另验「开机红灯」归属：同一份 TTL 日志实证就绪态 mesh=255 / pwr=0、
led-boot / led-running → led_mesh；R255 起 led-failsafe / led-upgrade 也指绿 mesh。
逐行实读 diag.sh：failsafe/upgrade 分支会点亮别名所指 LED，旧档指红 pwr 正是
「运行起来后变红灯」的根因；R255 四别名全指绿后任何 set_state 都恒绿 0.1。
本桩只锁死设计口径，不加写者。
"""
import pathlib, sys, re

ROOT = pathlib.Path(__file__).resolve().parent.parent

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

CONFIGS = ['config/.config.vs010', 'config/.config.rax3000q', 'config/.config.3000d-ci']
fail = []; total = 0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + extra) if (extra and not c) else ''), flush=True)

def txt(p): return docview(p)

def lu_ci_engine(theme_templates, mediaurlbase='/luci-static/bootstrap', themes=None):
    """逐字复现 dispatcher.lua:711-724 的判定；返回 (是否 500, 选中 media)。"""
    themes = themes or {}
    name = pathlib.PurePosixPath(mediaurlbase).name
    if 'themes/%s/header' % name in theme_templates:
        return False, mediaurlbase
    media = None
    for k, theme in themes.items():
        if k.startswith('.'): continue
        if 'themes/%s/header' % pathlib.PurePosixPath(theme).name in theme_templates:
            media = theme
    return media is None, media

cfg = {p: txt(p) for p in CONFIGS}
keep = txt('tools/check-no-protocols.py')
wire = txt('tools/minimal-defaults.sh')
fet = txt('tools/fetch-ztjm-clean.sh')
dts = txt('assets/dts/ipq5000-vs010.dts')
rev = txt('tools/check-theme-r322-align.sh')

print('--- 1. 三份 .config：LuCI 后台有且仅有一个有效主题兜底 ---', flush=True)
for p, s in cfg.items():
    ck(s.count('CONFIG_PACKAGE_luci-theme-bootstrap=y') == 1,
       '%s 恰好 1 行 luci-theme-bootstrap=y' % p)
    ck('# CONFIG_PACKAGE_luci-theme-bootstrap is not set' not in s,
       '%s 无 bootstrap not set 残留' % p)
    ck('# CONFIG_PACKAGE_luci-theme-argon is not set' in s,
       '%s Argon 主题仍不编（断元包依赖链口径不退化）' % p)
    ck('CONFIG_PACKAGE_luci-base=y' in s, '%s luci-base 在位（bootstrap 只依赖它）' % p)
    ck('# CONFIG_PACKAGE_luci is not set' in s or 'CONFIG_PACKAGE_luci=y' not in s,
       '%s 不编 luci 元包（bootstrap 反向不会拉回）' % p)

print('--- 2. 逐字复现 dispatcher.lua:723 判定（正例 / 负例）---', flush=True)
tpl_ok = {'themes/bootstrap/header'}
tpl_bad = set()
for name, tpls in [('R253 修复后(有 bootstrap)', tpl_ok), ('R252 及更早(全主题 not set)', tpl_bad)]:
    err, media = lu_ci_engine(tpls)
    print('    %s → 500=%s media=%s' % (name, err, media), flush=True)
ck(lu_ci_engine(tpl_ok)[0] is False, '正例：bootstrap 模板在 → 不报 No valid theme found')
ck(lu_ci_engine(tpl_bad)[0] is True, '负例：无任何主题模板 → 复现 No valid theme found（#723）')
ck(lu_ci_engine(tpl_bad, themes={'Bootstrap': '/luci-static/bootstrap'})[0] is True,
   '负例：/etc/config/luci 里 themes 段指向不存在的模板也救不了')
tpl_ubnt = tpl_ok | {'themes/vs010-ubnt/header'}
ck(lu_ci_engine(tpl_ubnt, mediaurlbase='/luci-static/vs010-ubnt') == (False, '/luci-static/vs010-ubnt'),
   '正例：mediaurlbase 指向 UBNT 皮且模板在时优先用它（本仓不写该值）')

print('--- 3. 防回潮护栏 / 单写者 ---', flush=True)
ck('iperf3 luci-theme-bootstrap' in keep and 'KEEP' in keep,
   'check-no-protocols.py KEEP 含 luci-theme-bootstrap（缺一拒出包）')
ck('R253：luci-theme-bootstrap' in keep, 'KEEP 注释留档 R253 根因')
ck('mediaurlbase' not in wire, '接线层不写 mediaurlbase（主题仓 R292 白屏实证不破）')
ck('不写 mediaurlbase（主题仓 R292）' in rev, '复核硬护栏：不写 mediaurlbase 仍在位')
ck('ztjm-entry' in wire and '/cgi-bin/ztjm-entry' in wire,
   '根入口仍纯跳主题包分流 CGI（bootstrap 不影响 ZTJM 界面链）')
ck('www/luci-static/ztjm/css/cascade.css' in fet,
   '主题包界面关键件断言未退化（两条链互不干扰）')

print('--- 4. 开机 LED 归属：DTS 编译期归一 + R255 四别名全指绿（恒 0.1）---', flush=True)
ck('led-boot = &led_mesh' in dts and 'led-running = &led_mesh' in dts,
   'DTS aliases boot/running 指绿 mesh（就绪态绿灯真值链）')
ck('led-failsafe = &led_pwr' not in dts,
   'R255：failsafe 别名不再指红 pwr（diag.sh 该分支曾点亮红灯）')
ck(all('led-%s = &led_mesh'%a in dts for a in ('boot','failsafe','running','upgrade')),
   'R255：四别名全指绿 mesh，任何 set_state 都恒绿 0.1')
ck(re.search(r'default-state = "on"', dts) is not None and re.search(r'default-state = "off"', dts) is not None,
   'DTS 绿 on / 红 off 编译期归一在位（用户要求"改成绿灯"未退化）')
ck('apply-led-dts-mode.py' in txt('.github/workflows/build.yml'),
   'workflow 接线步仍调 DTS 归一（命中不足拒编）')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
    ck('## 🔵 R253' in txt(d), '%s 有 R253 白屏根因 / 红灯归属章节'%d)
ck('mesh 255' in txt('README.md') and 'pwr 0' in txt('README.md'),
   '文档留档 TTL 就绪态 LED 实证口径（防把 failsafe 红误判成故障再改坏）')

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail: print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
