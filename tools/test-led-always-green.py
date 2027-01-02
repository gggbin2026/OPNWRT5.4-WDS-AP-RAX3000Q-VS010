#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R255 · 恒绿(0.1)逐行核验桩：复现 /etc/diag.sh 全部 set_state 分支（零联网、零改仓）。

用户实证：刷入固件后「上电绿灯，运行起来后变成红灯」，并点名「0.1 这样是绿灯」。
0.1 编码来自本仓真源 DTS 注释：顺序 (pwr, mesh)，绿=0.1（pwr 灭 / mesh 亮）、
红=1.0（pwr 亮 / mesh 灭）、黄=1.1。目标即 (pwr,mesh)=(0,1) 恒成立。

上游逐行实读（openwrt/openwrt @ openwrt-21.02）：
  package/base-files/files/etc/diag.sh        → set_led_state 五个分支
  package/base-files/files/lib/functions/leds.sh → led_on/led_off/status_led_*
  package/base-files/files/etc/init.d/led     → 仅 /etc/config/system 有 config led 段才写 brightness

诊断结论：编译期绿灯链（DTS default-state + bias + aliases boot/running）本就完整；
会「运行起来后点红」的唯一已知写者是 set_state failsafe / upgrade 分支 —— 它们把
$status_led 切到 led-failsafe / led-upgrade 别名再 status_led_on。旧档这两个别名
指红 pwr，于是红被点亮、绿被 status_led_off 灭掉 → (1,0)。R255 四别名全指绿。

本桩逐字复现该逻辑，正例（四别名全绿）不得有分支点亮红灯；负例（failsafe/upgrade
指红）必须复现红灯被点亮，证明桩有效、不是空断言。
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

DTS = ['assets/dts/ipq5000-vs010.dts', 'assets/dts/ipq5000-rax3000q.dts',
       'assets/dts/ipq5000-mr3000d-ci.dts']
ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')
STATES = ('preinit', 'failsafe', 'preinit_regular', 'upgrade', 'done')
fail = []; total = 0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + extra) if (extra and not c) else ''), flush=True)
def txt(p): return docview(p)

def parts(s):
    """与 apply-led-dts-mode.py 的 phandles() 同口径：从 leds 节点 default-state 识别绿/红。"""
    pat = re.compile(r'^\s*([\w-]+):\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"(on|off)"', re.M | re.S)
    d = {m.group(2): m.group(1) for m in pat.finditer(s)}
    al = {}
    for a in ALIASES:
        m = re.search(r'^\s*' + a + r'\s*=\s*&([\w-]+)\s*;', s, re.M)
        al[a] = m.group(1) if m else None
    return d.get('on'), d.get('off'), al

def diag_set_led_state(state, green, red, al):
    """逐字复现 diag.sh set_led_state：返回 (点亮的灯集合, 设 timer 的灯, 灭掉的灯)。"""
    boot, failsafe, running, upgrade = (al[k] for k in ('led-boot','led-failsafe','led-running','led-upgrade'))
    on, timer, off = set(), set(), set()
    status_led = boot
    def led_on(x): on.add(x); off.discard(x)
    def led_off(x): off.add(x); on.discard(x)
    def led_timer(x, a, b): timer.add(x); off.discard(x); on.discard(x)
    if state == 'preinit':
        led_timer(status_led, 100, 100)                       # status_led_blink_preinit
    elif state == 'failsafe':
        led_off(status_led)                                   # status_led_off
        if running:
            status_led = running; led_off(status_led)
        status_led = failsafe; led_timer(status_led, 50, 50)  # status_led_blink_failsafe
    elif state == 'preinit_regular':
        led_timer(status_led, 200, 200)
    elif state == 'upgrade':
        if running:
            status_led = running; led_off(status_led)
        status_led = upgrade; led_timer(status_led, 200, 200)
    elif state == 'done':
        led_off(status_led)                                   # status_led_off
        if running:
            status_led = running; led_on(status_led)          # status_led_on
    return on, timer, off

print('--- 1. 三份真源 DTS：四别名全指绿、绿 on / 红 off ---', flush=True)
for p in DTS:
    s = txt(p); g, r, al = parts(s)
    ck(g is not None and r is not None, '%s 能识别绿/红 phandle (default-state)' % p)
    for a in ALIASES:
        ck(al[a] == g, '%s %s 指绿 %s' % (p, a, g), str(al[a]))
    ck(al['led-boot'] == al['led-running'] == al['led-failsafe'] == al['led-upgrade'],
       '%s 四别名完全一致' % p)
    ck(re.search(re.escape(g) + r'\s*:\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"on"', s, re.S) is not None,
       '%s 绿 default-state=on' % p)
    ck(re.search(re.escape(r) + r'\s*:\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"off"', s, re.S) is not None,
       '%s 红 default-state=off' % p)

print('--- 2. 逐字复现 diag.sh 五分支：任何状态都不得点亮红灯 ---', flush=True)
for p in DTS:
    g, r, al = parts(txt(p))
    for st in STATES:
        on, timer, off = diag_set_led_state(st, g, r, al)
        ck(r not in on and r not in timer,
           '%s set_state %s → 红灯 %s 未被点亮/闪烁' % (p.split('/')[-1], st, r),
           'on=%s timer=%s' % (on, timer))
        ck(all(x == g for x in on | timer),
           '%s set_state %s → 只操作绿灯 %s' % (p.split('/')[-1], st, g), str(on | timer))
    ck(g in diag_set_led_state('done', g, r, al)[0],
       '%s set_state done → 绿灯亮（就绪态 0.1）' % p)

print('--- 3. 负例：旧档 failsafe/upgrade 指红，必须复现「运行起来变红」---', flush=True)
g, r, al = parts(txt(DTS[0]))
old = dict(al); old['led-failsafe'] = r; old['led-upgrade'] = r
on, timer, off = diag_set_led_state('failsafe', g, r, old)
ck(r in timer and g in off, '旧档 failsafe 分支点红 pwr / 灭绿 mesh（复现用户现象）',
   'on=%s timer=%s off=%s' % (on, timer, off))
on, timer, off = diag_set_led_state('upgrade', g, r, old)
ck(r in timer and g in off, '旧档 upgrade 分支点红 pwr / 灭绿 mesh（复现用户现象）')
ck(r not in diag_set_led_state('done', g, r, old)[0], '旧档 done 态本身仍是绿灯（故上电/就绪先绿）')

print('--- 4. 归一脚本与护栏不退化 ---', flush=True)
a = txt('tools/apply-led-dts-mode.py')
ck("BOOT_ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')" in a,
   '归一脚本 BOOT_ALIASES 扩为 4 个')
ck('if na != 4 or' in a, '归一脚本要求 4 行 alias 归一命中')
ck('led-failsafe 指绿(R255)' in a and 'led-upgrade 指绿(R255)' in a,
   '归一脚本硬核验新增 2 条（防编译树回退）')
ck('default-state 识别绿/红' in a or '不再依赖 aliases' in a,
   'phandles() 改为从 default-state 识别（不再用 led-failsafe 反查红）')
ck('leds_pins' in a and 'ubi.block=0,1' in a, 'R254 上电 bias / R231 bootargs 归一未退化')
ck('! grep -rq' in txt('tools/check-theme-r322-align.sh'), '复核 LED 边界护栏在位')
ck('brightness' not in txt('tools/minimal-defaults.sh'),
   '接线层零运行期点灯写者（本仓不补 sysfs 写者）')

print('--- 5. 排除其他运行期写者（逐行实读结论留档）---', flush=True)
ck('CONFIG_PACKAGE_kmod-leds-gpio=y' in txt('config/.config.vs010'),
   'kmod-leds-gpio 在位（gpio-leds probe 读 default-state）')
ck('# CONFIG_PACKAGE_kmod-ledtrig-' in txt('config/.config.vs010'),
   'activity/gpio/oneshot/transient 等 ledtrig 包仍不编')
ck('trigger = "none"' in txt(DTS[0]) or 'default-trigger = "none"' in txt(DTS[0]),
   '真源 DTS 两颗灯 linux,default-trigger=none（不设活动 trigger）')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
    ck('## 🔵 R255' in txt(d), '%s 有 R255 恒绿章节'%d)

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail: print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
