#!/usr/bin/env python3
# R216/R224/R231 · 把「开机绿灯 + WIFI 有数据黄闪 + ubi.block root 挂载」固化进【编译树 DTS】(不去上游取口径)
#
# R231: 增加 bootargs-append 行级归一（与 LED 归一同类、不整份替换）。
#       #18 实机卡 Waiting for root device：上游 R1 的 cmcc_rax3000q DTS 只有
#       " root=/dev/ubiblock0_1 coherent_pool=2M"，缺 ubi.block=0,1 → 内核不创建
#       /dev/ubiblock0_1。本仓三份真源 DTS 已补 ubi.block=0,1（并补 swiotlb/panic），
#       本脚本把该行写回编译树 DTS（含上游已有的 rax3000q DTS，stage 不动其主体）。
#
# R224: 编译树 DTS 定位不再写死单一上游路径 —— 上游树缺该文件/改了目录,
#       直接从【本仓 assets/dts】整份兜底落位再归一 LED 行, 不再判红停编。
#       (此时本来就没有上游文件可替换, 与「不整份替换」的 R213 实证不冲突)
#
# 真源 = assets/dts/ 下本仓三份实机 DTS(逐字节来自 R213 nwrt/target/ipq50xx/)。
# 只归一 LED 相关行, 不整份替换 DTS(分区/内存档/switch_bmp/校准节点一律不碰,
# 历史 R213 已实证整份替换会造成编译期回归甚至无限重启)。
#
# 模式落进 DTS 的部分(编译产物 DTB 自带, 开机即生效, 无需任何运行期点灯):
#   绿灯: default-state="on" + linux,default-trigger="none" → 上电 leds-gpio probe 即绿
#   aliases led-boot/led-running 全指绿 phandle → diag.sh 从 preinit 到 set_state done
#         点的都是绿灯, 不会像上游那样点成红灯(开机绿灯根因)
  #   红灯: default-state="off" + linux,default-trigger="none" → 不设活动 trigger
  #   R255 · 修「上电绿灯、运行起来后变红灯」：
  #     /etc/diag.sh 的 set_led_state 除 preinit/done 外还有 failsafe/upgrade 两个分支，
  #     会把 $status_led 切到 get_dt_led failsafe / upgrade 别名再 status_led_on；
  #     旧档这两个别名指红 pwr → 运行期走到这些态就点亮红、灭掉绿 → (1,0)。
  #     现四个 alias 全归一到绿 phandle（含编译树 DTS 行级归一），任何 set_state
  #     都只点/闪绿灯；红 pwr 保持 off，用户点名的 0.1（pwr灭/mesh亮）恒成立。
  #     phandles() 同步改为从 leds 节点 default-state 识别绿/红，不再靠 aliases 反查。
#   R254 · 修「刷固件后开机红灯、随后才变绿」回归（用户实证原厂开机先绿）：
#     VS010/3000D-CI 两颗 LED 都是 GPIO_ACTIVE_LOW（低有效），r23 沿用的
#     leds_pins 把 mesh/pwr 两组都写 bias-pull-down → pinctrl 一应用就把红 pwr
#     点亮，要等 leds-gpio probe 读 default-state="off" 才关掉。真源 DTS 已把
#     红 pwr 改 bias-pull-up（低有效上拉=灭）、绿 mesh 保持下拉=亮；本脚本
#     新增 leds_pins 段行级归一，把该默认态写进【编译树 DTS】→ 产物 DTB，
#     使开机绿灯不依赖 leds-gpio 加载时机。RAX3000Q 高有效，下拉本就是灭，不动。
#   R254 同时把红 trigger 由 netdev 回正为 none（与三份真源 DTS 逐字一致）：
#     黄闪/netdev 是 R217/R219 早已推倒的历史目标，本仓 R221 推倒 99 脚本、
#     主题仓 R331 删 LED 段后 device_name 无人绑定；保留 netdev 只会让真源与产物
#     不一致并留下「开机纯绿不闪」的脆弱假设。官方 Linux 5.4 ledtrig-netdev
#     在 device_name 为空时不点灯（netdev_trig_notify 对不上名即 NOTIFY_DONE），
#     但 QSDK 定制分支不可控，none 才是与用户「开机绿灯」基线一致的最小态。
#
# 用法: python3 apply-led-dts-mode.py --device <机型> --tree <编译树根> --assets <assets/dts>
# 命中不足 → ::error:: + exit 1 (开机绿灯是底线, 不放过)
import argparse, hashlib, pathlib, re, shutil, sys

DEV2DTS = {
    'cucc_vs010': 'ipq5000-vs010.dts',
    'cmcc_rax3000q': 'ipq5000-rax3000q.dts',
    'cmcc_mr3000d-ci': 'ipq5000-mr3000d-ci.dts',
}
BOOT_ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')

BOOTARGS_RE = re.compile(r'^\s*bootargs-append\s*=\s*"[^"]*"\s*;', re.M)
# R254 · leds_pins 段（含一层子节点），^\1}; 按同缩进锁定段尾，不整份替换 DTS
PINS_RE = re.compile(r'^([ \t]*)leds_pins:\s*leds_pins\s*\{.*?^\1\};', re.M | re.S)


def fail(m):
    print('::error::[led-dts] ' + m)
    raise SystemExit(1)


def phandles(ref):
    """R255 · 绿/红 phandle 从【本仓真源 DTS】的 leds 节点 default-state 读。
    不再依赖 aliases：R255 起四个 alias(boot/failsafe/running/upgrade)全指绿，
    若仍用 led-failsafe 反查"红"会把绿灯节点设成 off，彻底搞反。
    """
    pat = re.compile(r'^\s*([\w-]+):\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"(on|off)"', re.M | re.S)
    found = {m.group(2): m.group(1) for m in pat.finditer(ref)}
    g, r = found.get('on'), found.get('off')
    if not g or not r:
        fail('本仓真源 DTS 缺 default-state="on"/"off" 的 LED 节点, 无法识别绿/红 phandle')
    return g, r


def set_aliases(text, green):
    n = 0
    for a in BOOT_ALIASES:
        pat = re.compile(r'^(\s*)' + re.escape(a) + r'\s*=\s*&[\w-]+\s*;', re.M)
        text, k = pat.subn(lambda m: '%s%s = &%s;' % (m.group(1), a, green), text)
        n += k
    return text, n


def set_node(text, ph, state, trigger):
    pat = re.compile(r'(' + re.escape(ph) + r'\s*:\s*[\w-]+\s*\{)([^{}]*)(\})', re.S)
    m = pat.search(text)
    if not m:
        return text, 0
    body = m.group(2)
    body, k1 = re.subn(r'default-state\s*=\s*"[^"]*"\s*;',
                       'default-state = "%s";' % state, body, count=1)
    if not k1:
        body = '\n\t\t\tdefault-state = "%s";' % state + body
    body, k2 = re.subn(r'linux,default-trigger\s*=\s*"[^"]*"\s*;',
                       'linux,default-trigger = "%s";' % trigger, body, count=1)
    if not k2:
        body = '\n\t\t\tlinux,default-trigger = "%s";' % trigger + body
    return text[:m.start()] + m.group(1) + body + m.group(3) + text[m.end():], 1


def leds_pins_block(ref):
    """R254 · 从【本仓真源 DTS】取 leds_pins 整段（上电默认态），不猜 GPIO/bias。"""
    m = PINS_RE.search(ref)
    if not m:
        fail('本仓真源 DTS 缺 leds_pins 段，无法归一上电默认态')
    return m.group(0)


def set_leds_pins(text, pins):
    return PINS_RE.subn(lambda m: pins, text, count=1)


def bootargs_line(ref):
    """从本仓真源 DTS 取 bootargs-append 整行（必须含 ubi.block=0,1）。"""
    m = BOOTARGS_RE.search(ref)
    if not m:
        fail('本仓真源 DTS 缺 bootargs-append 行')
    line = m.group(0).strip()
    if 'ubi.block=0,1' not in line:
        fail('本仓真源 DTS 的 bootargs-append 缺 ubi.block=0,1（刷机后内核等不到 /dev/ubiblock0_1）')
    return line


def set_bootargs(text, line):
    t, n = BOOTARGS_RE.subn(lambda m: m.group(0)[:len(m.group(0)) - len(m.group(0).lstrip())] + line, text, count=1)
    return t, n


def normalize(text, green, red, ba, pins):
    t, na = set_aliases(text, green)
    t, n1 = set_node(t, green, 'on', 'none')
    t, n2 = set_node(t, red, 'off', 'none')
    t, nb = set_bootargs(t, ba)
    t, np = set_leds_pins(t, pins)
    return t, na, n1 + n2, nb, np


def locate_dst(tree, assets, name, explicit=''):
    """R224: 编译树 DTS 定位 —— 显式目录 → 标准路径 → 上游改址反查 → 本仓兜底落位。
    返回 (dst, source)；source 用于日志标明是上游已有还是本仓补齐。"""
    ref = assets / name
    std = tree / 'target/linux/ipq50xx/dts'
    cands = []
    if explicit:
        cands.append(tree / explicit)
    cands.append(std)
    base = tree / 'target/linux/ipq50xx'
    if base.is_dir():
        cands += [p.parent for p in sorted(base.rglob(name))]
    for d in cands:
        p = d / name
        if p.is_file():
            return p, '编译树已有(见 stage 留痕)'
    d = (tree / explicit) if explicit else std
    if not d.is_dir():
        d.mkdir(parents=True, exist_ok=True)
    dst = d / name
    shutil.copyfile(ref, dst)
    print('::notice::[led-dts] 编译树缺 %s / 上游 DTS 目录已变址 → 由【本仓 assets/dts】整份兜底落位: %s' % (name, d), flush=True)
    return dst, '本仓兜底'


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--device', required=True)
    ap.add_argument('--tree', required=True, help='编译树根(openwrt/)')
    ap.add_argument('--assets', required=True, help='本仓 assets/dts')
    ap.add_argument('--dts-dir', default='', help='编译树内 DTS 目录(相对 tree)，由 stage-local-board-assets.py 探测')
    ap.add_argument('--check', action='store_true')
    a = ap.parse_args()
    name = DEV2DTS.get(a.device)
    if not name:
        fail('未知机型 ' + a.device)
    ref = pathlib.Path(a.assets) / name
    if not ref.is_file():
        fail('缺本仓真源 DTS: ' + str(ref))
    dst, origin = locate_dst(pathlib.Path(a.tree), pathlib.Path(a.assets), name, a.dts_dir)
    ref_txt = ref.read_text('utf-8')
    src = dst.read_text('utf-8')
    green, red = phandles(ref_txt)
    ba = bootargs_line(ref_txt)
    pins = leds_pins_block(ref_txt)
    out, na, nn, nb, np = normalize(src, green, red, ba, pins)
    again, _, _, _, _ = normalize(out, green, red, ba, pins)
    if again != out:
        fail('LED DTS 归一不幂等')
    if na != 4 or nn != 2 or nb != 1 or np != 1:
        fail('命中不足(aliases=%d 节点=%d bootargs=%d leds_pins=%d), 开机绿灯与 root 挂载是底线, 拒编'
             % (na, nn, nb, np))
    # 硬核验: 归一后 LED 模式必须落在 DTS 里
    checks = [
        ('led-boot 指绿', re.search(r'^\s*led-boot\s*=\s*&' + re.escape(green) + r'\s*;', out, re.M)),
          ('led-running 指绿', re.search(r'^\s*led-running\s*=\s*&' + re.escape(green) + r'\s*;', out, re.M)),
          ('led-failsafe 指绿(R255)', re.search(r'^\s*led-failsafe\s*=\s*&' + re.escape(green) + r'\s*;', out, re.M)),
          ('led-upgrade 指绿(R255)', re.search(r'^\s*led-upgrade\s*=\s*&' + re.escape(green) + r'\s*;', out, re.M)),
        ('绿 default-state=on', re.search(re.escape(green) + r'\s*:\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"on"', out, re.S)),
        ('绿 trigger=none', re.search(re.escape(green) + r'\s*:\s*[\w-]+\s*\{[^{}]*linux,default-trigger\s*=\s*"none"', out, re.S)),
        ('红 default-state=off', re.search(re.escape(red) + r'\s*:\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"off"', out, re.S)),
        ('红 trigger=none', re.search(re.escape(red) + r'\s*:\s*[\w-]+\s*\{[^{}]*linux,default-trigger\s*=\s*"none"', out, re.S)),
        ('bootargs 含 ubi.block=0,1', re.search(r'^\s*bootargs-append\s*=\s*"[^"]*ubi\.block=0,1[^"]*"\s*;', out, re.M)),
        ('leds_pins 与真源逐字一致', PINS_RE.search(out) and PINS_RE.search(out).group(0) == pins),
    ]
    for label, ok in checks:
        if not ok:
            fail('归一后核验失败: ' + label)
    if not a.check:
        dst.write_text(out, 'utf-8')
    print('[led-dts] ✅ %s: 真源=本仓 %s (sha=%s) / 编译树来源=%s' % (a.device, name, hashlib.sha256(ref_txt.encode()).hexdigest()[:8], origin))
    print('[led-dts]   绿 phandle=&%s / 红 phandle=&%s / aliases %d 行 / LED 节点 %d 个 / bootargs 归一 %d 行 / 改 %d 字符'
          % (green, red, na, nn, nb, abs(len(out) - len(src))))
    print('[led-dts]   bootargs-append → %s' % ba)
    print('[led-dts]   leds_pins 归一：上电默认态与真源逐字一致（开机绿灯不依赖 leds-gpio 时机）')
    for label, _ in checks:
        print('[led-dts]   ✅ ' + label)
    print('[led-dts] ✅ 编译产物 DTB 自带: 上电(pinctrl)→leds-gpio probe→diag.sh 全程绿灯; 红灯仅留给 failsafe/upgrade')
    print('[led-dts] ✅ bootargs 自带 ubi.block=0,1 → 内核创建 /dev/ubiblock0_1, 不再卡 Waiting for root device')
    print('[led-dts]   不去上游取 BDF/DTS 口径, 只归一编译树 DTS 的 LED 相关行；上游缺/改址由本仓兜底，不停编')


if __name__ == '__main__':
    sys.exit(main())
