#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R254 · 开机绿灯（上电默认态）逐行核验桩（零联网、零改仓、非常驻）。

用户实证：原厂开机先绿灯，刷本仓固件后变红灯；同一份 TTL 就绪态是
`mesh 255 / pwr 0`（绿）。差异必在【内核 gpio-leds probe 之前】。
根因：VS010/3000D-CI 两颗 LED 均 GPIO_ACTIVE_LOW（低有效），而 r23 沿用的
`leds_pins` 把 mesh/pwr 都写 bias-pull-down → pinctrl 一应用红 pwr 即亮，
要等 gpio-leds 读 default-state="off" 才关掉。`default-state` 不是上电默认态。

R254 修法：真源 DTS 把红 pwr 改 bias-pull-up（低有效上拉=灭）、绿 mesh 保持
下拉=亮；apply-led-dts-mode.py 新增 leds_pins 段行级归一并写进产物 DTB；
红 trigger 由 netdev 回正 none（与真源逐字一致）。

本桩：三机型解析真源 DTS 的极性 / default-state / leds_pins bias →
复算上电默认态；实跑归一脚本修「编译树旧下拉」负例；负例真源应被判红。
"""
import pathlib, re, subprocess, sys, tempfile, shutil

ROOT = pathlib.Path(__file__).resolve().parent.parent
DTS = ROOT/'assets/dts'
APPLY = ROOT/'tools/apply-led-dts-mode.py'
DEVS = {'cucc_vs010':'ipq5000-vs010.dts',
        'cmcc_rax3000q':'ipq5000-rax3000q.dts',
        'cmcc_mr3000d-ci':'ipq5000-mr3000d-ci.dts'}
PINS_RE = re.compile(r'^([ \t]*)leds_pins:\s*leds_pins\s*\{.*?^\1\};', re.M | re.S)

fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)

def txt(p): return pathlib.Path(p).read_text('utf8')
def ph(a, s): return (re.search(r'^\s*'+a+r'\s*=\s*&([\w-]+)\s*;', s, re.M) or [None,None])[1]
def redph(s):
    # R255：四别名已全指绿，不能再靠 led-failsafe 反查红 phandle；
    # 与 test-led-always-green.py / apply-led-dts-mode.py 同口径，从 default-state 识别
    pat=re.compile(r'^[ \t]*([\w-]+):[ \t]*[\w-]+[ \t]*\{[^{}]*default-state[ \t]*=[ \t]*"(on|off)"', re.M|re.S)
    return {m.group(2):m.group(1) for m in pat.finditer(s)}.get('off')

def node(s, phandle):
    m = re.search(r'('+re.escape(phandle)+r'\s*:\s*[\w-]+\s*\{)([^{}]*)(\})', s, re.S)
    return m.group(2) if m else ''

def pins_of(s):
    """leds_pins 段 → {组名: (gpio号, bias)}"""
    m = PINS_RE.search(s)
    if not m: return {}
    out={}
    for name, body in re.findall(r'^\s{2,}([\w-]+)\s*\{([^{}]*)\}', m.group(0), re.M|re.S):
        g=re.search(r'pins\s*=\s*"gpio(\d+)"', body)
        b=re.search(r'bias-(pull-(?:up|down)|disable)', body)
        if g: out[name]=(int(g.group(1)), b.group(1) if b else '')
    return out

def led(s, phandle):
    b = node(s, phandle)
    g = re.search(r'(?:gpios?|gpio)\s*=\s*<&tlmm\s+(\d+)\s+(GPIO_ACTIVE_(?:LOW|HIGH))', b)
    st = re.search(r'default-state\s*=\s*"(\w+)"', b)
    tr = re.search(r'linux,default-trigger\s*=\s*"([\w-]+)"', b)
    return {'gpio': int(g.group(1)) if g else None, 'active_low': bool(g and g.group(2)=='GPIO_ACTIVE_LOW'),
            'state': st.group(1) if st else '', 'trigger': tr.group(1) if tr else ''}

def poweron(ledinfo, pininfo):
    """低有效: down=亮 / up=灭；高有效: down=灭 / up=亮。返回 'on'/'off'/'?'。"""
    if not pininfo: return '?'
    if pininfo[1]=='pull-down': return 'on' if ledinfo['active_low'] else 'off'
    if pininfo[1]=='pull-up': return 'off' if ledinfo['active_low'] else 'on'
    return '?'

print('--- 1. 三份真源 DTS：上电默认态必须「无红、绿可亮」---', flush=True)
src={}
for dev,name in DEVS.items():
    s=txt(DTS/name); src[dev]=s
    green,red=ph('led-running',s),redph(s)
    ck(bool(green and red), '%s aliases 绿/红 phandle 齐'%dev, str((green,red)))
    g,r=led(s,green),led(s,red)
    pins=pins_of(s)
    gp=next((v for v in pins.values() if v[0]==g['gpio']), None)
    rp=next((v for v in pins.values() if v[0]==r['gpio']), None)
    print('    %s 绿=%s %s / 红=%s %s'%(dev,g,poweron(g,gp),r,poweron(r,rp)),flush=True)
    ck(r['state']=='off' and r['trigger']=='none', '%s 红 LED: off/none（不设活动 trigger）'%dev, str(r))
    ck(poweron(r,rp)=='off', '%s 红 LED 上电默认态 = 灭（R254 关键）'%dev, str((r,rp)))
    ck(g['state']=='on' and g['trigger']=='none', '%s 绿 LED: on/none'%dev, str(g))
    if g['active_low']:
        ck(poweron(g,gp)=='on', '%s 低有效绿 LED 上电即亮（下拉）'%dev, str((g,gp)))
    else:
        ck(poweron(g,gp)=='off', '%s 高有效绿 LED 上电灭（由 default-state=on 在 probe 点亮）'%dev, str((g,gp)))
    ck(re.search(r'led-boot\s*=\s*&'+re.escape(green)+r'\s*;',s,re.M) is not None,
       '%s led-boot 指绿'%dev)
    ck(all(re.search(r'led-%s\s*=\s*&'%al+re.escape(green)+r'\s*;',s,re.M) is not None
           for al in ('boot','failsafe','running','upgrade')),
       '%s 四别名全指绿（R255：任何 set_state 都不点亮红）'%dev)

print('--- 2. 归一脚本：真源与产物逐字一致、netdev 已回正 ---', flush=True)
a=txt(APPLY)
ck('PINS_RE' in a and 'leds_pins_block' in a and 'set_leds_pins' in a,
   '归一脚本含 leds_pins 段行级归一（不整份替换 DTS）')
ck("set_node(t, red, 'off', 'none')" in a, '红 trigger 归一为 none（与真源一致）')
ck('np != 1' in a and 'leds_pins=%d' in a, 'leds_pins 命中不足即拒编')
ck("'leds_pins 与真源逐字一致'" in a and "PINS_RE.search(out).group(0) == pins" in a,
   '归一后硬核验 leds_pins 与真源逐字一致')
ck('leds-gpio 加载时机' in a and 'R254' in a, '注释留档根因（开机绿灯不依赖 probe 时机）')

print('--- 3. 三机型实跑归一（含编译树旧下拉负例）---', flush=True)
for dev,name in DEVS.items():
    with tempfile.TemporaryDirectory(prefix='r254led-') as td:
        T=pathlib.Path(td); d=T/'openwrt/target/linux/ipq50xx/dts'; d.mkdir(parents=True)
        shutil.copyfile(DTS/name, d/name)
        f=d/name; s=f.read_text('utf8')
        r=redph(s); rgpio=led(s,r)['gpio']
        # 造负例：把编译树里红 LED 对应的 pin 改回下拉、红 trigger 改 netdev
        pm=PINS_RE.search(s); blk=pm.group(0)
        bad=re.sub(r'(pins = "gpio%d";[^{}]*?)bias-pull-up;'%rgpio, r'\1bias-pull-down;', blk, flags=re.S)
        if bad==blk: bad=blk.replace('bias-pull-down;','bias-pull-down;')  # 高有效机型本就下拉
        s2=s.replace(blk,bad)
        s2=re.sub(r'('+re.escape(r)+r'\s*:\s*[\w-]+\s*\{[^{}]*?linux,default-trigger\s*=\s*)"none"',
                  r'\1"netdev"', s2, flags=re.S)
        f.write_text(s2,'utf8')
        cp=subprocess.run([sys.executable,str(APPLY),'--device',dev,'--tree',str(T/'openwrt'),
                           '--assets',str(DTS),'--dts-dir','target/linux/ipq50xx/dts'],
                          capture_output=True,text=True)
        ck(cp.returncode==0, '%s 归一脚本 exit=0'%dev, cp.stdout[-300:]+cp.stderr[-200:])
        ck('leds_pins 与真源逐字一致' in cp.stdout and '红 trigger=none' in cp.stdout,
           '%s 归一后两项硬核验过'%dev)
        out=f.read_text('utf8')
        om=PINS_RE.search(out)
        ck(om and om.group(0)==PINS_RE.search(src[dev]).group(0),
           '%s 产物 leds_pins 与真源逐字一致（旧下拉被修正）'%dev)
        ck("linux,default-trigger = \"none\"" in node(out,r) or 'linux,default-trigger = "none"' in out,
           '%s 产物红 trigger=none'%dev)
        cp2=subprocess.run([sys.executable,str(APPLY),'--device',dev,'--tree',str(T/'openwrt'),
                            '--assets',str(DTS),'--dts-dir','target/linux/ipq50xx/dts','--check'],
                           capture_output=True,text=True)
        ck(cp2.returncode==0, '%s 二次归一幂等（--check）'%dev)

print('--- 4. 负例识别：真源红改回下拉必须被判红 ---', flush=True)
s=src['cucc_vs010']
r=redph(s); rgpio=led(s,r)['gpio']
# R259：VS010 已按实机亮度实验交换 GPIO 绑定，红 pin 号由真源动态取，
# 不再写死 gpio31（写死会在 R259 后构造不出负例，桩变成空断言）。
_pins=PINS_RE.search(s).group(0)
_redpin=next(v[0] for v in pins_of(s).values() if v[0]==rgpio)
_old=re.sub(r'(pins = "gpio%d";[^{}]*?)bias-pull-up;'%_redpin,
            r'\1bias-pull-down;', _pins, flags=re.S)
ck(_old!=_pins, '红 pwr 对应 pin(gpio%d) 上拉在真源'%_redpin)
bad=s.replace(_pins,_old,1)
ck(bad!=s, '负例构造成功（真源红 pwr 回退下拉）')
rb=led(bad,r); rp=next((v for v in pins_of(bad).values() if v[0]==rb['gpio']),None)
ck(poweron(rb,rp)=='on', '负例复现「上电红亮」（即用户看到的回归）', str((rb,rp)))
ck(poweron(led(s,r),next(v for v in pins_of(s).values() if v[0]==rgpio))=='off',
   '正例（R254 真源）上电红灭')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
