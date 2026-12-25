#!/usr/bin/env python3
"""R258 · LED 恒绿契约唯一归属桩（LED 全部由固件仓编译期解决，主题仓零责任）。

用户拍板原则：LED 问题全部由本仓自己解决，主题仓不再管。故本桩把 LED 从
「依赖主题仓不写 sysfs」升级为「本仓编译期唯一写者 + 装配树零 LED 写者硬回读」：

  A. 装配树 openwrt/files/（主题包解包落地点）只读扫描：
       不得有 etc/config/system 的 config led 段、不得有写 /sys/class/leds/*/brightness
       的脚本、不得带 etc/init.d/led / S96led、不得自定义 status_led_on / led_on。
       主题包里 option led_boot 'green' 只是配置键，不是 brightness 写者，不算违规。
  B. 本仓真源 DTS 三份：led-boot / led-running / led-failsafe / led-upgrade 四别名
       全指同一绿 phandle；绿 default-state="on"、红 "off"，两者 trigger=none，
       红 pwr 上电默认态 bias 正确（VS010/3000D-CI 低有效上拉=灭，RAX3000Q 高有效下拉=灭）。
  C. tools/apply-led-dts-mode.py 编译树行级归一：BOOT_ALIASES 4 个、红节点 off+none。

只读、零联网、零改文件、非常驻：
  --tree <装配树>  真实 openwrt/files/ 逐项核验（CI 接线步调用）
  无参数           离线自桩：最小装配树/最小 DTS 正例 + 4 负例复现，RESULT: PASS/FAIL
"""
import os, sys, pathlib, tempfile, shutil, re

REPO = pathlib.Path(__file__).resolve().parent.parent
ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')
DTS_GREEN = {
    'assets/dts/ipq5000-vs010.dts': ('led_mesh', 'led_pwr', 'bias-pull-up'),
    'assets/dts/ipq5000-mr3000d-ci.dts': ('led_mesh', 'led_pwr', 'bias-pull-up'),
    'assets/dts/ipq5000-rax3000q.dts': ('led_status_green', 'led_status_red', 'bias-pull-down'),
}

fails = []
total = 0
def ck(cond, name, detail=''):
    global total
    total += 1
    if not cond:
        fails.append('%s%s' % (name, (' | ' + str(detail)) if detail else ''))

def text(p):
    return p.read_text('utf8', 'replace') if pathlib.Path(p).is_file() else ''

# 装配树里禁止出现的 LED 运行期写者特征（注释行先剔除，避免把口径说明误判成写者）
def strip_comments(s):
    return '\n'.join(l for l in s.splitlines() if not l.lstrip().startswith('#'))

def check(tree, repo=REPO):
    R = pathlib.Path(tree)
    S = pathlib.Path(repo)
    f = lambda p: R / p
    g = lambda p: S / p
    # ---- A. 装配树零 LED 写者（主题仓不再管 LED，若以后又带回写者本仓当场判红）----
    sysfile = text(f('etc/config/system'))
    ck('config led' not in sysfile,
       '装配树 etc/config/system 无 config led 段（S96led 会按它写 brightness）')
    ck(not f('etc/init.d/led').exists() and not f('etc/rc.d/S96led').exists(),
       '装配树不带 etc/init.d/led / S96led 点灯链')
    hits = []
    for p in sorted(R.rglob('*')):
        if not p.is_file() or '__pycache__' in str(p):
            continue
        if p.suffix in ('.bin', '.mbn', '.pdf', '.doc', '.xz', '.gz', '.pyc', '.png', '.jpg'):
            continue
        s = strip_comments(text(p))
        if '/sys/class/leds' in s and 'brightness' in s:
            hits.append('%s(/sys/class/leds+brightness)' % p.relative_to(R))
        for w in ('status_led_on', 'led_set_attr', 'led_on'):
            if re.search(r'\b' + re.escape(w) + r'\b', s):
                hits.append('%s(%s)' % (p.relative_to(R), w))
    ck(not hits, '装配树零 LED 运行期写者（LED 唯一写者=本仓编译期 DTS）', hits[:5])
    # ---- B. 本仓真源 DTS：恒绿 0.1 唯一写者 ----
    for rel, (green, red, bias) in DTS_GREEN.items():
        d = text(g(rel))
        ck(bool(d), '真源 DTS 在位: ' + rel)
        for a in ALIASES:
            ck(re.search(r'^\s*' + a + r'\s*=\s*&' + re.escape(green) + r'\s*;', d, re.M) is not None,
               '%s %s 指绿 %s' % (rel, a, green))
        mg = re.search(re.escape(green) + r'\s*:\s*[\w-]+\s*\{([^{}]*)\}', d, re.S)
        mr = re.search(re.escape(red) + r'\s*:\s*[\w-]+\s*\{([^{}]*)\}', d, re.S)
        ck(mg and 'default-state = "on"' in mg.group(1), rel + ' 绿 default-state=on')
        ck(mr and 'default-state = "off"' in mr.group(1), rel + ' 红 default-state=off')
        ck(mg and 'linux,default-trigger = "none"' in mg.group(1), rel + ' 绿 trigger=none')
        ck(mr and 'linux,default-trigger = "none"' in mr.group(1), rel + ' 红 trigger=none')
        ck(bias + ';' in d, rel + ' 上电默认态 ' + bias + ' 在（红不亮）')
    # ---- C. 编译树行级归一不退化 ----
    a = text(g('tools/apply-led-dts-mode.py'))
    ck("BOOT_ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')" in a,
       '归一脚本 BOOT_ALIASES 四个别名')
    ck("set_node(t, red, 'off', 'none')" in a, '归一脚本红节点 off + trigger none')

def build_min():
    T = pathlib.Path(tempfile.mkdtemp(prefix='r258-min-'))
    G = pathlib.Path(tempfile.mkdtemp(prefix='r258-repo-'))
    put = lambda root, p, s, x=0o644: (
        (root / p).parent.mkdir(parents=True, exist_ok=True),
        (root / p).write_text(s, 'utf8'), os.chmod(str(root / p), x))
    # 最小装配树：主题包形态，但零 LED 写者
    put(T, 'etc/config/ztjm', "config global 'global'\n\toption led_boot 'green'\n")
    put(T, 'usr/sbin/ztjm-role', '#!/bin/sh\napply "$r" 0 0 1\n', 0o755)
    # 最小真源 DTS + 归一脚本
    for rel, (green, red, bias) in DTS_GREEN.items():
        dts = ('aliases {\n' + ''.join('\t%s = &%s;\n' % (a, green) for a in ALIASES) + '};\n'
               + '\t%s: %s {\n\t\tdefault-state = "on";\n\t\tlinux,default-trigger = "none";\n\t};\n' % (green, green)
               + '\t%s: %s {\n\t\tdefault-state = "off";\n\t\tlinux,default-trigger = "none";\n\t};\n' % (red, red)
               + '\t%s;\n' % bias)
        put(G, rel, dts)
    put(G, 'tools/apply-led-dts-mode.py',
        "BOOT_ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')\n"
        "set_node(t, red, 'off', 'none')\n")
    return T, G

def run_offline():
    global fails, total
    T, G = build_min()
    check(T, G)
    ck(not fails, '正例：最小装配树 + 三份真源 DTS 恒绿契约全过', fails[:3])
    cases = [
        ('装配树塞 config led 段', lambda t, g: (
            (t / 'etc/config/system').write_text("config led 'pwr'\n\toption sysfs 'pwr'\n", 'utf8'), None)[1]),
        ('装配树塞 brightness 写者', lambda t, g: (
            (t / 'etc/init.d').mkdir(parents=True, exist_ok=True),
            (t / 'etc/init.d/ztjm-led').write_text('#!/bin/sh\nbri=255; printf %s "$bri" > /sys/class/leds/pwr/brightness\n', 'utf8'), None)[1]),
        ('四别名之一改回红', lambda t, g: (
            (g / 'assets/dts/ipq5000-vs010.dts').write_text(
                (g / 'assets/dts/ipq5000-vs010.dts').read_text().replace('led-failsafe = &led_mesh;', 'led-failsafe = &led_pwr;'), 'utf8'), None)[1]),
        ('绿 default-state 改 off', lambda t, g: (
            (g / 'assets/dts/ipq5000-vs010.dts').write_text(
                (g / 'assets/dts/ipq5000-vs010.dts').read_text().replace('default-state = "on"', 'default-state = "off"'), 'utf8'), None)[1]),
    ]
    for name, mutate in cases:
        U = pathlib.Path(tempfile.mkdtemp(prefix='r258-neg-t-'))
        V = pathlib.Path(tempfile.mkdtemp(prefix='r258-neg-g-'))
        shutil.copytree(str(T), str(U), dirs_exist_ok=True)
        shutil.copytree(str(G), str(V), dirs_exist_ok=True)
        mutate(U, V)
        saved = list(fails)
        check(U, V)
        hit = len(fails) > len(saved)
        fails[:] = saved
        ck(hit, '负例判红：' + name)
        shutil.rmtree(str(U), ignore_errors=True); shutil.rmtree(str(V), ignore_errors=True)
    shutil.rmtree(str(T), ignore_errors=True); shutil.rmtree(str(G), ignore_errors=True)

def main():
    if '--tree' in sys.argv:
        root = sys.argv[sys.argv.index('--tree') + 1]
        print('[led-ownership] 只读核验装配树：%s' % root, flush=True)
        check(root, REPO)
        print('[led-ownership] LED 唯一写者 = 本仓编译期 DTS（四别名全指绿 / 恒 0.1），主题仓零责任', flush=True)
    else:
        print('--- R258 LED 恒绿契约唯一归属（主题仓不再管 LED）---', flush=True)
        run_offline()
        print('[led-ownership] 正例 + 4 负例（config led 段 / brightness 写者 / 别名指红 / 绿改 off）', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fails else 'FAIL', total, len(fails)), flush=True)
    for x in fails:
        print('  FAIL ' + x)
    return 1 if fails else 0

if __name__ == '__main__':
    sys.exit(main())
