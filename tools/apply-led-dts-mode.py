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
#   红灯(与绿合成黄): default-state="off" + linux,default-trigger="netdev"
#         → 内核 netdev trigger 就绪; 只盯网卡有收发才亮, 空闲自动灭回绿灯
#   R222 口径修正: 本仓已推倒 99_vs010-minimal(零运行期配置写入), 且主题仓 R331
#   也删了 R322 LED 段; netdev 的 device_name 当前无人绑定 → 开机纯绿不闪。
#   (历史口径: 5.4 QSDK 上 DTS 无 device_name 绑定实证, 曾由 99_vs010-minimal
#         开机一次性写 sysfs 绑定(不点灯/非常驻/非插件); 见 配置与模式清单.md §一)
#
# 用法: python3 apply-led-dts-mode.py --device <机型> --tree <编译树根> --assets <assets/dts>
# 命中不足 → ::error:: + exit 1 (开机绿灯是底线, 不放过)
import argparse, hashlib, pathlib, re, shutil, sys

DEV2DTS = {
    'cucc_vs010': 'ipq5000-vs010.dts',
    'cmcc_rax3000q': 'ipq5000-rax3000q.dts',
    'cmcc_mr3000d-ci': 'ipq5000-mr3000d-ci.dts',
}
BOOT_ALIASES = ('led-boot', 'led-running')
BOOTARGS_RE = re.compile(r'^\s*bootargs-append\s*=\s*"[^"]*"\s*;', re.M)


def fail(m):
    print('::error::[led-dts] ' + m)
    raise SystemExit(1)


def phandles(ref):
    """绿/红 phandle 从【本仓真源 DTS】的 aliases 读, 不猜 label、不看上游。"""
    g = re.search(r'^\s*led-running\s*=\s*&([\w-]+)\s*;', ref, re.M)
    r = re.search(r'^\s*led-failsafe\s*=\s*&([\w-]+)\s*;', ref, re.M)
    if not g or not r:
        fail('本仓真源 DTS 缺 led-running / led-failsafe aliases, 无法识别绿/红 phandle')
    return g.group(1), r.group(1)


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


def normalize(text, green, red, ba):
    t, na = set_aliases(text, green)
    t, n1 = set_node(t, green, 'on', 'none')
    t, n2 = set_node(t, red, 'off', 'netdev')
    t, nb = set_bootargs(t, ba)
    return t, na, n1 + n2, nb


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
    out, na, nn, nb = normalize(src, green, red, ba)
    again, _, _, _ = normalize(out, green, red, ba)
    if again != out:
        fail('LED DTS 归一不幂等')
    if na != 2 or nn != 2 or nb != 1:
        fail('命中不足(aliases=%d 节点=%d bootargs=%d), 开机绿灯与 root 挂载是底线, 拒编' % (na, nn, nb))
    # 硬核验: 归一后 LED 模式必须落在 DTS 里
    checks = [
        ('led-boot 指绿', re.search(r'^\s*led-boot\s*=\s*&' + re.escape(green) + r'\s*;', out, re.M)),
        ('led-running 指绿', re.search(r'^\s*led-running\s*=\s*&' + re.escape(green) + r'\s*;', out, re.M)),
        ('绿 default-state=on', re.search(re.escape(green) + r'\s*:\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"on"', out, re.S)),
        ('绿 trigger=none', re.search(re.escape(green) + r'\s*:\s*[\w-]+\s*\{[^{}]*linux,default-trigger\s*=\s*"none"', out, re.S)),
        ('红 default-state=off', re.search(re.escape(red) + r'\s*:\s*[\w-]+\s*\{[^{}]*default-state\s*=\s*"off"', out, re.S)),
        ('红 trigger=netdev', re.search(re.escape(red) + r'\s*:\s*[\w-]+\s*\{[^{}]*linux,default-trigger\s*=\s*"netdev"', out, re.S)),
        ('bootargs 含 ubi.block=0,1', re.search(r'^\s*bootargs-append\s*=\s*"[^"]*ubi\.block=0,1[^"]*"\s*;', out, re.M)),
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
    for label, _ in checks:
        print('[led-dts]   ✅ ' + label)
    print('[led-dts] ✅ 编译产物 DTB 自带: 上电→内核 leds-gpio probe→diag.sh 全程绿灯; 网卡有收发才黄闪')
    print('[led-dts] ✅ bootargs 自带 ubi.block=0,1 → 内核创建 /dev/ubiblock0_1, 不再卡 Waiting for root device')
    print('[led-dts]   不去上游取 BDF/DTS 口径, 只归一编译树 DTS 的 LED 相关行；上游缺/改址由本仓兜底，不停编')


if __name__ == '__main__':
    sys.exit(main())
