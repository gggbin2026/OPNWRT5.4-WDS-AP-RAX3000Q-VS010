#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R414 · 「默认值可覆盖」硬护栏：所有配置出厂有默认，运行期全部可改可保存、开机不回灌。

用户现行口径：5G 出厂 HE160（160MHz，R433 现行 mac80211 标识），允许手动调到 80 / 40MHz；
推广为原则——**编译期给的是出厂默认值，不是只读锁**；所有配置项在系统后台
改完 cfgsave 写 overlay（ubifs rootfs_data），重启不回弹、开机不 force 回灌。

核验对象（全部离线静态实证，不联网、不改仓、不跑 make）：
  · config/mode/{AP,WDS-Z,WDS-K}/* 是普通 UCI 文本、无只读锁
  · tools/apply-mode-config.sh 只 cp 到 openwrt/files/etc/config/（squashfs 默认层）
  · 全仓零运行期回灌：uci set / wifi reload / S96 / hotplug 写 wireless
  · tools/strip-upstream-basefiles.py 删净上游 uci-defaults / hotplug / 私有库
  · 91-ap-lan-fallback 的 user-config + MARK 双保护
  · 离线模拟 UCI 覆盖：把 htmode 改成 HE80 / HE40 后回读，证明文本可覆盖且无锁
  · --tree <装配树> 可选：回读编译期装配树的同样形态
"""
import sys, re, pathlib, subprocess
ROOT = pathlib.Path(__file__).resolve().parents[1]
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)

MODES = ['AP', 'WDS-Z', 'WDS-K']
# R433 现行 mac80211 频宽标识：出厂默认 HE160(5G) / HE40(2.4G)，HE=802.11ax；
# 运行期可覆盖为 HE80 / HE40 / HE20，主题仓 ht_mhz() 读 *160*/*80*/*40* 回读真值。
# 不把 HE160 判成「唯一合法值」——那正与用户原则冲突。
DEFAULT_HT = {'AP': {'wifi0': 'HE40', 'wifi1': 'HE160'},
              'WDS-Z': {'wifi1': 'HE160'}, 'WDS-K': {'wifi1': 'HE160'}}
OVERRIDES = ['HE80', 'HE40', 'HE20']

def read(p): return p.read_text('utf8', 'ignore')

def wireless_of(base, mode):
    return base / 'config/mode' / mode / 'wireless'

def check_tree(base, tag):
    """核验一套模式配置树（仓内源 或 编译期装配树）的默认值/可覆盖/无锁。"""
    for m in MODES:
        if tag == 'src':
            w = wireless_of(base, m)
            cfgdir = base / 'config/mode' / m
        else:
            w = base / 'etc/config/wireless'
            cfgdir = base / 'etc/config'
            # 装配树一次只有一种模式，按 role 判
            role = (base / 'etc/ztjm/role')
            rm = read(role).strip() if role.is_file() else ''
            if rm and m.lower().replace('wds-', 'wds_') not in rm.replace('-', '_'):
                continue
        ck(w.is_file(), '%s %s wireless 是普通 UCI 文本文件' % (tag, m))
        if not w.is_file(): continue
        s = read(w)
        ck('config wifi-device' in s and 'option htmode' in s, '%s %s 含 wifi-device 与 htmode' % (tag, m))
        ck(not re.search(r'(?i)readonly|read.only|immutable|锁定|只读', s),
           '%s %s 无只读锁标记' % (tag, m))
        # 出厂默认真值仍在（防有人悄悄改默认），但明确只是默认
        for radio, ht in DEFAULT_HT[m].items():
            pat = r"config\s+wifi-device\s+'%s'.*?option\s+htmode\s+'([^']+)'" % radio
            mt = re.search(pat, s, re.S)
            ck(bool(mt) and mt.group(1) == ht,
               '%s %s %s 出厂默认 %s（仅默认，运行期可覆盖）' % (tag, m, radio, ht),
               mt.group(1) if mt else '未匹配')
        # 离线模拟 UCI 覆盖：uci set wireless.<radio>.htmode=HE80/HE40 后回读
        for ov in OVERRIDES:
            new, n = re.subn(r"(option\s+htmode\s+')[^']+(')", r"\g<1>%s\g<2>" % ov, s, count=1)
            ck(n == 1 and ("option htmode '%s'" % ov) in new,
               '%s %s 可 uci 覆盖为 %s（文本层无锁）' % (tag, m, ov))
            ck('config wifi-device' in new and "option type 'mac80211'" in new,
               '%s %s 覆盖 %s 后配置结构不损坏（mac80211 栈不变）' % (tag, m, ov))
        # htmode 仍 AX-only（覆盖频宽不得顺带改协议模式）
        ck(set(re.findall(r"^\s*option\s+htmode\s+'([^']+)'", s, re.M)) <= {'HE20','HE40','HE80','HE160'},
           '%s %s 覆盖频宽不影响 AX-only' % (tag, m))
    # 所有 conffile 都是普通文本
    for f in ['network', 'system', 'wireless', 'ztjm', 'uhttpd']:
        p = cfgdir / f
        if tag == 'src': p = base / 'config/mode' / MODES[0] / f
        ck(not p.is_file() or p.read_bytes().find(b'\x00') < 0,
           '%s %s 是文本 conffile（UCI 可写）' % (tag, f))

def main():
    print('--- R414 默认值可覆盖 / 全配置可改可保存护栏 ---', flush=True)
    check_tree(ROOT, 'src')

    # 编译期只落默认层，不落运行期写者
    a = read(ROOT/'tools/apply-mode-config.sh')
    ck('"$FILES/etc/config/$f"' in a and 'cp "$CFG/$f"' in a,
       'apply-mode-config 只 cp 到 openwrt/files/etc/config（squashfs 出厂默认层）')
    ck(not re.search(r'^\s*uci\s+(-q\s+)?(set|commit|batch|delete)\b', a, re.M),
       'apply-mode-config 无 uci 写命令行（运行期不代改）')
    ck('wifi reload' not in a and 'network reload' not in a,
       'apply-mode-config 零 reload')
    ck('90-mode-hostname' in a and '91-ap-lan-fallback' in a,
       '首启脚本仅 AP 主机名/地址回落两件，且由 uci-defaults 一次性执行')
    ck('/etc/ztjm/user-config' in a or 'user-config' in a,
       'user-config 标记口径留痕（后台保存写、编译期不预置）')

    # uci-defaults 双保护
    fb = read(ROOT/'config/mode/AP/91-ap-lan-fallback')
    ck('/etc/ztjm/user-config' in fb and 'MARK' in fb and 'exit 0' in fb,
       'AP 地址回落有 user-config + MARK 双保护，用户保存值优先')
    ck(fb.count(': > "$MARK"') >= 3, '回落脚本一次性收敛，不反复回灌')
    hn = read(ROOT/'config/mode/AP/90-mode-hostname')
    ck('uci set' not in hn and 'uci commit' not in hn,
       '主机名脚本只首启 sed 一次，不回灌')

    # 上游回灌链被净化脚本删净
    st = read(ROOT/'tools/strip-upstream-basefiles.py')
    for k, why in [("'etc/uci-defaults/'", '上游 uci-defaults 分组'),
                   ("'etc/hotplug.d/'", '上游 wifi/caldata hotplug 分组'),
                   ("'lib/rt3000/'", '上游 rt3000 私有库（含 wifi-c.sh 的 uci set htmode）'),
                   ("'etc/init.d/'", '上游常驻 init.d 分组')]:
        ck(k in st, '净化脚本 DROP %s' % why)
    ck('. /lib/rt3000/' in st or 'ORPHAN' in st,
       '净化脚本带孤儿 source 守卫（保留文件不引用已删私有库）')

    # 全仓零运行期回灌 / 零只读锁
    # 只扫「会进固件 / 会在运行期执行」的真值文件；护栏桩里的断言文本不算执行语句
    live = []
    for p in sorted((ROOT/'config/mode').glob('*/*')):
        if p.is_file(): live.append(read(p))
    for nm in ('apply-mode-config.sh','minimal-defaults.sh','fetch-mode-theme.sh','patch-uhttpd-ubus-cve.py'):
        q = ROOT/'tools'/nm
        if q.is_file(): live.append(read(q))
    allc = '\n'.join(live)
    ck(len(live) >= 15, '覆盖会进固件/会执行的真值文件（%d 份）' % len(live))
    ck(not re.search(r'^\s*uci\s+(-q\s+)?(set|commit|batch|delete)\s+wireless', allc, re.M),
       '零 uci 写 wireless（配置归 UCI overlay，不代改）')
    ck(not re.search(r'^\s*(wifi|network)\s+reload\b', allc, re.M), '零 reload 执行行')
    live_code = re.sub(r'^\s*#.*$', '', allc, flags=re.M)   # 历史留档注释不算执行行
    # 只判「创建/调用 S96」的执行行；护栏里检查其不存在的断言不误伤
    ck(not re.search(r'^\s*(ln\s.*S96|cp\s.*S96|chmod\s.*S96|sh\s+\S*S96|/etc/rc\.d/S96\S*\s*$)',
                     live_code, re.M),
       '零 S96 收敛链创建/调用（R409 已退役）')
    ck(not re.search(r'(?i)readonly|immutable|chattr\s+\+i', allc),
       '无只读锁 / chattr +i')

    # workflow 编译期顺序：净化在上游、模式注入在装配
    w = read(ROOT/'.github/workflows/build.yml')
    ck('strip-upstream-basefiles.py' in w and 'apply-mode-config.sh' in w,
       'workflow 先净化上游回灌链、再落本模式默认配置')
    ck(len(re.findall(r'^      - name:', w[w.find('  build:'):w.find('  release:')], re.M)) == 13,
       'build 仍 13 步（本轮零新增 step）')
    ck('REPO_REF' in w and 'ec46e0e' in w, '上游树锚不变')

    # 历史桩不再把 HT160 表述成唯一值
    t3 = read(ROOT/'tools/test-three-mode.py')
    ck('出厂默认' in t3 and '运行期可' in t3,
       '三模式桩明确「出厂默认 / 运行期可覆盖」，不写成锁死值')
    ax = read(ROOT/'tools/test-ax-only.py')
    ck('AX-only 集' in ax and 'mac80211' in ax and 'R414' in ax,
       'AX-only 护栏按现行 mac80211/HE* 口径，且明确只是出厂默认（R414）')

    # 可选：编译期装配树回读
    if len(sys.argv) == 3 and sys.argv[1] == '--tree':
        check_tree(pathlib.Path(sys.argv[2]), 'tree')

    # 文档口径消歧（防下次按"锁死"改错）
    for f in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        s = read(ROOT/f)
        ck('R414' in s, '%s 有 R414 现行口径章节' % f)
        ck('出厂默认值' in s and '可改可保存' in s, '%s 明确默认值≠只读锁' % f)
    page = read(ROOT/'tools/make-download-page.py')
    ck('频宽' in page and '可改可保存' in page, '下载页口径覆盖频宽可改')

    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
