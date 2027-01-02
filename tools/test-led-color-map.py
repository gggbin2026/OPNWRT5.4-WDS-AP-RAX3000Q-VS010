#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R259 · LED 物理灯色映射回正桩（VS010 实机 brightness 实验，零联网/零改仓/非常驻）。

用户 TTL 实机实验【在旧固件（R258 及之前，未交换绑定）上做】，逐条写 brightness、
重启即复原，观察的是旧绑定的物理效果（不锁 (mesh,pwr) 与 (pwr,mesh) 的口头顺序）：
  · [pwr] 单独 255、其余 0（即 sysfs mesh=0 / pwr=255）→ 绿灯
  · 恢复出厂态 sysfs mesh=255 / pwr=0 → 「完事又变红了」
结合产物 DTB 与 sysfs 恒定 `mesh 255 / pwr 0`、四别名全指 mesh、零运行期写者，
唯一自洽解释：**GPIO31 是绿灯、GPIO33 是红灯**（旧档 sysfs pwr→GPIO31、
mesh→GPIO33），r23/r29.63 注释把物理灯色写反了。
之前把 default-state="on" 归一到 GPIO33，sysfs 看着是 0.1，物理上红灯常亮。
🔴 关键：实验观察是【旧固件】，R259 交换绑定后同一 sysfs 组合的物理灯色会翻转 ——
   出厂态 mesh=255/pwr=0 由红变绿，正是修复目标；不要把实验观察当成修复后预期。

R259 修法（本仓编译期，LED 全部由本仓解决、主题仓不再管）：
  只交换 VS010 两节点的 gpios 绑定与 leds_pins 的 pin 号；
  label(mesh/pwr)、default-state(on/off)、trigger=none、四别名、0.1 语义全不动；
  归一脚本仍按 default-state 识别绿/红，零运行期点灯写者。

本桩：解析真源 DTS → 按实机物理映射分别复算【旧固件实验观察】与
【R259 修复后预期】；正例出厂态必须绿；负例换回旧 GPIO 绑定复现「出厂态红」。
范围（用户拍板）：修复只以 VS010 实机测试为准；3000Q 未试、3000D-CI 未做过
亮度实验，两者 GPIO 绑定一字不动，不推定灯色。
"""
import pathlib, re, sys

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

fail = []; total = 0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + str(extra)) if (extra and not c) else ''), flush=True)
def txt(rel): return docview(rel)

# VS010 实机真值（用户 TTL brightness 实验）：GPIO → 物理灯色
PHYSICAL = {31: '绿', 33: '红'}
DTS = 'assets/dts/ipq5000-vs010.dts'
ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')
NODE = re.compile(r'^\s*([\w-]+):\s*[\w-]+\s*\{([^{}]*)\}', re.M | re.S)

def nodes(s):
    """leds 节点 → {phandle: (label, gpio, active_low, state, trigger)}"""
    out = {}
    for m in NODE.finditer(s):
        b = m.group(2)
        if 'gpios' not in b or 'label' not in b: continue
        g = re.search(r'gpios\s*=\s*<&tlmm\s+(\d+)\s+(GPIO_ACTIVE_(?:LOW|HIGH))', b)
        l = re.search(r'label\s*=\s*"([\w:-]+)"', b)
        st = re.search(r'default-state\s*=\s*"(\w+)"', b)
        tr = re.search(r'linux,default-trigger\s*=\s*"([\w-]+)"', b)
        if g and l:
            out[m.group(1)] = (l.group(1), int(g.group(1)), g.group(2) == 'GPIO_ACTIVE_LOW',
                               st.group(1) if st else '', tr.group(1) if tr else '')
    return out

def pins(s):
    m = re.search(r'^([ \t]*)leds_pins:\s*leds_pins\s*\{.*?^\1\};', s, re.M | re.S)
    if not m: return {}
    out = {}
    for name, body in re.findall(r'^\s{2,}([\w-]+)\s*\{([^{}]*)\}', m.group(0), re.M | re.S):
        g = re.search(r'pins\s*=\s*"gpio(\d+)"', body)
        b = re.search(r'bias-(pull-(?:up|down)|disable)', body)
        if g: out[name] = (int(g.group(1)), b.group(1) if b else '')
    return out

def visible(ns, state):
    """给定 sysfs brightness 组合 → 亮着的物理灯色集合。
    低有效 LED：brightness=255 即 GPIO 拉低点亮（DTS 极性归一后与 brightness 同向）。"""
    lit = []
    for label, gpio, alow, st, tr in ns.values():
        if state.get(label, 0) == 255:
            lit.append(PHYSICAL.get(gpio, '未知GPIO%d' % gpio))
    return set(lit)

s = txt(DTS)
ns = nodes(s)
pn = pins(s)
ck(len(ns) == 2, 'VS010 真源 DTS 恰 2 颗 gpio-led', sorted(ns))
mesh, pwr = ns.get('led_mesh'), ns.get('led_pwr')
ck(mesh is not None and pwr is not None, 'led_mesh / led_pwr 两节点在位', sorted(ns))
ck(mesh[0] == 'mesh' and pwr[0] == 'pwr', 'label(mesh/pwr) 未改（sysfs 名不变）', (mesh, pwr))

print('--- 1. 实机物理映射：交换后的 GPIO 绑定 ---', flush=True)
ck(mesh[1] == 31 and PHYSICAL.get(mesh[1]) == '绿', 'led_mesh(mesh) → GPIO31 绿灯', mesh)
ck(pwr[1] == 33 and PHYSICAL.get(pwr[1]) == '红', 'led_pwr(pwr) → GPIO33 红灯', pwr)
ck(mesh[2] and pwr[2], '两颗仍 GPIO_ACTIVE_LOW（低有效，极性没反）', (mesh[2], pwr[2]))
ck(mesh[3] == 'on' and pwr[3] == 'off', '绿 on / 红 off（0.1 语义不动）', (mesh[3], pwr[3]))
ck(mesh[4] == 'none' and pwr[4] == 'none', '两颗 trigger=none（不设活动 trigger）', (mesh[4], pwr[4]))
ck(pn.get('mesh') == (31, 'pull-down'), 'leds_pins mesh 组 = gpio31 下拉（绿上电即亮）', pn)
ck(pn.get('pwr') == (33, 'pull-up'), 'leds_pins pwr 组 = gpio33 上拉（红上电即灭）', pn)
green = next((k for k, v in ns.items() if v[3] == 'on'), None)
ck(green == 'led_mesh', 'default-state 识别出的绿 phandle 仍是 led_mesh（归一脚本不退化）', green)
for a in ALIASES:
    ck(re.search(r'^\s*' + a + r'\s*=\s*&led_mesh\s*;', s, re.M) is not None,
       '%s 仍指绿 mesh' % a)

print('--- 2. R259 修复后预期：复算四组 brightness 组合（新固件）---', flush=True)
cases = [
    ({'mesh': 255, 'pwr': 0}, {'绿'}, '出厂态 / 恢复出厂态 mesh=255,pwr=0 → 绿灯（修复目标）'),
    ({'mesh': 0, 'pwr': 255}, {'红'}, 'mesh=0,pwr=255 → 红灯（旧固件实验时是绿，交换后翻转）'),
    ({'mesh': 255, 'pwr': 255}, {'绿', '红'}, '两颗全亮 → 黄(1.1)'),
    ({'mesh': 0, 'pwr': 0}, set(), '两颗全灭'),
]
for state, want, name in cases:
    ck(visible(ns, state) == want, name, visible(ns, state))
ck(visible(ns, {'mesh': 255, 'pwr': 0}) == {'绿'} and
   visible(ns, {'mesh': 0, 'pwr': 255}) == {'红'},
   'R259 出厂态=绿、与旧固件实验观察互补（不是同一组预期）')

print('--- 3. 负例：换回旧 GPIO 绑定必须复现「出厂态红灯」---', flush=True)
old_ns = {'led_mesh': ('mesh', 33, True, 'on', 'none'),
          'led_pwr': ('pwr', 31, True, 'off', 'none')}
ck(visible(old_ns, {'mesh': 255, 'pwr': 0}) == {'红'},
   '旧绑定（r29.63 误判）出厂态 → 红灯，复现用户长期观察', visible(old_ns, {'mesh': 255, 'pwr': 0}))
ck(visible(old_ns, {'mesh': 0, 'pwr': 255}) == {'绿'},
   '旧绑定 pwr=255 → 绿灯，复现本次实验观察', visible(old_ns, {'mesh': 0, 'pwr': 255}))
ck(visible(old_ns, {'mesh': 0, 'pwr': 255}) != visible(ns, {'mesh': 0, 'pwr': 255}),
   '同一 sysfs 组合在旧/新固件物理灯色翻转（实验观察不等于修复后预期）')
ck(visible(ns, {'mesh': 255, 'pwr': 0}) != visible(old_ns, {'mesh': 255, 'pwr': 0}),
   'R259 交换确实改变了出厂态物理灯色（不是空桩）')

print('--- 4. 编译期归属与歧义消解 ---', flush=True)
a = txt('tools/apply-led-dts-mode.py')
ck('从【本仓真源 DTS】的 leds 节点 default-state 读' in a or 'default-state 识别绿/红' in a,
   '归一脚本仍按 default-state 识别绿/红（不靠节点名/GPIO 号）')
ck('PINS_RE' in a and 'leds_pins_block' in a, 'leds_pins 段行级归一带进产物 DTB（bias 同步生效）')
ck('R259' in s and '实机 LED 亮度实验' in s, 'VS010 DTS 留档实验结论（防把旧注释当现行）')
d3 = txt('assets/dts/ipq5000-mr3000d-ci.dts')
ck('待实机核验' in d3 and 'R259' in d3, '3000D-CI 明确标注物理映射待实机核验（不推定）')
q3 = txt('assets/dts/ipq5000-rax3000q.dts')
ck('R259' not in q3, 'RAX3000Q 未试，DTS 一字不动（不按 VS010 推定）')
ck('led_status_green: led_status_green {' in q3 and 'gpio = <&tlmm 19 GPIO_ACTIVE_HIGH>' in q3,
   'RAX3000Q 绿灯仍 GPIO19 / GPIO_ACTIVE_HIGH（历史绑定不动）')
n3 = nodes(d3)
ck(n3.get('led_mesh', (None, None))[1] == 33 and n3.get('led_pwr', (None, None))[1] == 31,
   '3000D-CI 历史 GPIO 绑定未动（无实机证据不跟猜）', n3)
for d in ('README.md', 'RELEASE_NOTES.md', '配置与模式清单.md', '变更日志.md'):
    dd = txt(d)
    ck('## 🔵 R259' in dd, '%s 有 R259 物理映射回正章节' % d)
    ck('GPIO31' in dd and 'GPIO33' in dd, '%s 写明绿灯 GPIO31 / 红灯 GPIO33' % d)
ck('test-led-color-map.py' in txt('tools/verify-full-repo.py'), '本桩纳入全仓核验自检桩列表')
ck('LED 物理灯色映射' in txt('tools/check-theme-r322-align.sh'), '复核 D39 物理映射硬护栏在位')

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail: print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
