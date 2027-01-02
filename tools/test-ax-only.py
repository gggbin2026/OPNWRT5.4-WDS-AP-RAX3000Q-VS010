#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R408/R433 · 无线硬护栏：AX-only + 频段开关(AP 双频全开 / WDS 只 5G)。
  无参数                  核验仓内三模式 wireless 源 + 全仓无线栈赋值 + 接线/workflow/文档
  --tree / --image <dir>  回读固件装配树 / 编译产物 rootfs 的 etc/config/wireless

R433 实证：现行编译树 ec46e0e 的 /lib/netifd/wireless/ 只有 mac80211.sh；
R422 照搬的 5.4.213 备份 QSDK 私有形态（type qcawificfg80211 / hwmode 11axa /
ifname ath0 / htmode HT160）会让 wifi up 报 "Interface type not supported"，
wlan0/wlan1 DOWN、不入 br-lan。现行 AX-only = type mac80211 + band 2g/5g +
htmode HE40/HE160（HE = 802.11ax），主题仓 ht_mhz() 读 *160*/*80*/*40*。
R414：htmode 只是出厂默认，后台改 HE80/HE40 写 overlay、重启不回弹。
R415：wifi-iface 匿名段口径（按 option device 归属判 2.4G/5G 开关）。
"""
import sys, re, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[1]
AX_HT = {'HE20', 'HE40', 'HE80', 'HE160'}
TYP = re.compile(r"^\s*option\s+type\s+'([^']+)'\s*$", re.M)
BAND = re.compile(r"^\s*option\s+band\s+'([^']+)'\s*$", re.M)
HT = re.compile(r"^\s*option\s+htmode\s+'([^']+)'\s*$", re.M)
CH = re.compile(r"^\s*option\s+channel\s+'([^']+)'\s*$", re.M)
HW = re.compile(r"^\s*option\s+hwmode\s+'([^']+)'\s*$", re.M)
DEV = re.compile(r"^\s*config\s+wifi-device\b", re.M)
SEG = re.compile(r"^\s*config\s+(wifi-device|wifi-iface)(?:\s+'([^']+)')?", re.M)
DEVREF = re.compile(r"^\s*option\s+device\s+'([^']+)'", re.M)
DIS = re.compile(r"^\s*option\s+disabled\s+'([^']+)'\s*$", re.M)
MODES = ['AP', 'WDS-Z', 'WDS-K']
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:200]) if (extra and not c) else ''), flush=True)

def check_wireless(text, label):
    devs = len(DEV.findall(text))
    typ, band, hts = TYP.findall(text), BAND.findall(text), HT.findall(text)
    ck(devs >= 1, label + '：有 config wifi-device radio 段', 'devs=%d' % devs)
    ck(len(typ) == devs, label + '：每个 radio 段都显式写 type（不许靠默认值回落）', str(typ))
    ck(all(v == 'mac80211' for v in typ), label + '：全部 type=mac80211（现行树唯一 netifd 无线栈）', str(typ))
    ck(len(band) == devs, label + '：每个 radio 段都显式写 band', str(band))
    ck(all(v in ('2g','5g') for v in band), label + '：band 只取 2g/5g', str(band))
    ck(len(hts) == devs, label + '：每个 radio 段都显式写 htmode', str(hts))
    ck(all(v in AX_HT for v in hts), label + '：全部 htmode 属于 AX-only 集 HE20/HE40/HE80/HE160', str(hts))
    # R440：mac80211.sh/hostapd.sh 把 channel auto 变成 hostapd ACS(channel=0)；
    # ath11k 5.4 full-offload 无可靠 ACS survey / DFS CAC → vdev start 却不发 beacon。
    chs = CH.findall(text)
    ck(len(chs) == devs, label + '：每个 radio 段都显式写 channel', str(chs))
    ck(all(v.isdigit() and 1 <= int(v) <= 196 for v in chs),
       label + '：channel 全为固定数值（R440 禁 auto/ACS，VAP 必发 beacon）', str(chs))
    ck("option channel 'auto'" not in text, label + '：不出现 channel auto（ACS 语义漂移）')
    # 旧 QSDK 私有形态不得回到现行配置（逐字点名便于日志定位）
    ck("option type 'qcawificfg80211'" not in text, label + '：不出现 QSDK 私有 type qcawificfg80211')
    ck(not HW.findall(text), label + '：不出现 QSDK hwmode 赋值（11axa/11axg 等）', str(HW.findall(text)))
    ck(not re.search(r"^\s*option\s+ifname\s+'ath", text, re.M), label + '：不写 QSDK ifname ath0/ath1')
    ck(not re.search(r"^\s*option\s+wband\s", text, re.M), label + '：不写 QSDK wband 项')
    for legacy in ('VHT20','VHT40','VHT80','VHT160','HT20','HT40','HT80','HT160','NOHT'):
        ck("option htmode '%s'" % legacy not in text, label + '：不出现非 AX 频宽标识 ' + legacy)
    return devs, hts

def segments(text):
    """按 UCI 段切分，取每段的 disabled 值（None=未写，靠默认不靠谱）。"""
    ms = list(SEG.finditer(text)); out = {}
    iface_n = 0
    for i, m in enumerate(ms):
        body = text[m.end():ms[i+1].start() if i+1 < len(ms) else len(text)]
        d = DIS.search(body)
        typ, name = m.group(1), m.group(2)
        if typ == 'wifi-iface' and not name:
            ref = DEVREF.search(body)
            name = {'wifi0': 'w24', 'wifi1': 'w50'}.get(ref.group(1) if ref else '') \
                   or '@wifi-iface[%d]' % iface_n
            iface_n += 1
        out[(typ, name)] = d.group(1) if d else None
    return out

def check_band_switch(text, mode, label):
    """用户现行口径：AP 2.4G+5G 双频全开；WDS 2.4G radio+iface 显式关，只开 5G。"""
    seg = segments(text)
    need = [('wifi-device','wifi0'), ('wifi-device','wifi1'),
            ('wifi-iface','w24'), ('wifi-iface','w50')]
    ck(all(k in seg for k in need), label + '：四个 UCI 段齐（2 radio + 2 iface）', str(seg))
    if not all(k in seg for k in need): return
    d0, d1, i24, i50 = (seg[k] for k in need)
    ck(d1 != '1' and i50 != '1', label + '：5G radio/iface 恒开（disabled 不为 1）',
       'wifi1=%s w50=%s' % (d1, i50))
    ck(d0 != '1' or i24 == '1', label + '：2.4G radio 关时 w24 iface 也必须关（防半开半关）',
       'wifi0=%s w24=%s' % (d0, i24))
    if mode == 'AP':
        ck(d0 != '1' and i24 != '1', label + '：AP 2.4G 全开', 'wifi0=%s w24=%s' % (d0, i24))
        ck(d0 == '0' and i24 == '0', label + '：AP 2.4G 开为显式 disabled=0（不靠默认）',
           'wifi0=%s w24=%s' % (d0, i24))
    else:
        ck(d0 == '1' and i24 == '1', label + '：WDS 2.4G radio+iface 显式关闭（只开 5G）',
           'wifi0=%s w24=%s' % (d0, i24))
    return seg

def check_tree(root):
    p = root / 'etc/config/wireless'
    ck(p.is_file(), '装配树 / 镜像内存在 etc/config/wireless', str(p))
    if not p.is_file(): return
    t = p.read_text('utf8', 'ignore')
    check_wireless(t, '装配树/镜像 ' + str(root))
    mode = ''
    rp = root / 'etc/ztjm/role'
    if rp.is_file():
        r = rp.read_text('utf8', 'ignore').strip()
        mode = 'AP' if r == 'ap' else ('WDS' if r in ('master', 'client', 'wds-master', 'wds-client') else '')
    sp = root / 'etc/ztjm-pkgs-release'
    if not mode and sp.is_file():
        m = re.search(r'^ZTJM_MODE=(\S+)', sp.read_text('utf8', 'ignore'), re.M)
        if m: mode = 'AP' if m.group(1) == 'AP' else 'WDS'
    label = '装配树/镜像 ' + str(root) + (' [%s]' % mode if mode else '')
    if mode: check_band_switch(t, mode, label)
    else:
        seg = segments(t)
        ck(seg.get(('wifi-device','wifi1')) != '1' and seg.get(('wifi-iface','w50')) != '1',
           label + '：模式不可读时仍守住 5G 恒开', str(seg))
        ck(seg.get(('wifi-device','wifi0')) != '1' or seg.get(('wifi-iface','w24')) == '1',
           label + '：模式不可读时仍守 2.4G 开关不错配', str(seg))

def main():
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree', '--image'):
        check_tree(pathlib.Path(sys.argv[2]))
        print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
        sys.exit(1 if fail else 0)
    print('--- 1. 三模式 wireless 源真值 ---', flush=True)
    for m in MODES:
        p = ROOT / 'config/mode' / m / 'wireless'
        ck(p.is_file(), m + ' wireless 在位')
        if p.is_file():
            t = p.read_text('utf8')
            devs, hts = check_wireless(t, m)
            ck(hts == ['HE40', 'HE160'], m + ' 2.4G=HE40 / 5G=HE160 顺序与值固定', str(hts))
            check_band_switch(t, 'AP' if m == 'AP' else 'WDS', m + ' 频段开关')
    print('--- 2. 全仓无线栈赋值扫描（不许有非 AX / QSDK 私有形态漏网）---', flush=True)
    hits = []
    for p in (ROOT / 'config/mode').rglob('wireless'):
        for v in HT.findall(p.read_text('utf8')): hits.append((str(p.relative_to(ROOT)), v))
    ck(all(v in AX_HT for _, v in hits), '全仓三模式 htmode 均为 AX（HE*，共 %d 处）' % len(hits),
       str([h for h in hits if h[1] not in AX_HT]))
    ck(len(hits) >= 6, '三模式各 2 段共 6 处 htmode 赋值在位', str(hits))
    ck(not any("option type 'qcawificfg80211'" in (ROOT/'config/mode'/m/'wireless').read_text('utf8')
               for m in MODES), '三模式 wireless 无 QSDK 私有 type（wifi up 才能识别）')
    print('--- 2b. 频段开关口径落到文档 / 工作台 ---', flush=True)
    doc = (ROOT / '交付/最新配置清单与日志.md').read_text('utf8')
    for k in ('WDS 2.4G 关闭', 'AP 双频全开', "option disabled '1'", '频段开关'):
        ck(k in doc, '最新配置清单与日志含频段开关口径：' + k)
    print('--- 3. 接线层不代改 / 不归一 无线模式 ---', flush=True)
    a = (ROOT / 'tools/apply-mode-config.sh').read_text('utf8')
    ck('wireless' in a, 'apply-mode-config.sh 整体落 wireless（编译期固化）')
    ck('hwmode' not in a and 'qcawificfg80211' not in a and '11ax' not in a,
       '注入步不代改 hwmode / 不按驱动归一（AX 由 config 真值唯一决定）')
    ck('strip-upstream-basefiles.py' not in a, '注入步不引入上游 basefiles 改无线')
    print('--- 4. workflow 接线 + 文档 / 校验和口径 ---', flush=True)
    b = (ROOT / '.github/workflows/build.yml').read_text('utf8')
    ck('test-ax-only.py' in (ROOT/'CHECKSUMS.sha256').read_text('utf8'),
       'AX-only 护栏纳入全仓核验清单（R435 降为本地核验素材，不占 CI 关键路径）')
    ck('--tree' in b and '--image' in b, '装配树 / 镜像两处回读护栏齐')
    doc = (ROOT / '交付/最新配置清单与日志.md').read_text('utf8')
    for k in ('AX-only', 'HE160', 'HE40', 'test-ax-only.py', 'mac80211'):
        ck(k in doc, '最新配置清单与日志含 AX 硬约束：' + k)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    sys.exit(1 if fail else 0)

if __name__ == '__main__': main()
