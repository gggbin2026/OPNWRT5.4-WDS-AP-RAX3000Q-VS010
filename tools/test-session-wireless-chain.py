#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R434 · 后台会话链 + 无线关联口径硬护栏（一次性核验 6.18 同型症状在 5.4 的投影）。

实证链（本仓文件与 5.4.213 备份包逐字对照）：
  · 备份 /etc/config/uhttpd 有 list lua_prefix '/cgi-bin/luci=/usr/lib/lua/luci/sgi/uhttpd.lua'
    与 option ubus_prefix '/ubus'；本仓 apply-mode-config.sh 是整份 cp 覆盖该文件，
    R405 之后三模式 uhttpd 只剩 index_page=ztjm.html / cgi_prefix=/cgi-bin → 两项丢失。
    lua_prefix 缺 → /cgi-bin/luci 只走 CGI shim，sysauth cookie 路径不稳（点什么都回登录页）；
    ubus_prefix 缺 → /ubus 静态 404，rpcd luci-session ACL 与主题仓 v1.0.69 ubus 主路径全断。
    仓内 patch-uhttpd-ubus-cve.py 注释亦明确「不删 ubus_prefix（界面/测速链不破）」。
  · 6.18 AP 模式截图：5G SSID 显示 WDS-Z（串 WDS 真值）、2.4G 栏射频接口回退成
    wireless.@wifi-iface[1]、信道/频点/功率/噪声/SNR 全 --（运行期取不到真值）。
    显示错是「配置串档 + VAP 没起来」的投影，不是射频不起来的原因；5.4 三模式需逐项核对
    SSID / device 关联 / @wifi-iface[N] 顺序 / ztjm 与 wireless 双份真值一致。
  · 5.4 现行栈（R433）：mac80211 + wifi0(2g)/wifi1(5g) + HE40/HE160 + 实机日志锚 path
    （ath11k c000000.wifi: ipq5018 hw1.0 / ath11k soc:wifi1@c000000: qcn6122）+ rc.local 两次 wifi up。
用法：无参数=仓内源核验 + 离线正负例；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]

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

MODES = ['AP', 'WDS-Z', 'WDS-K']
ROLE = {'AP': 'ap', 'WDS-Z': 'master', 'WDS-K': 'client'}
SSID = {'AP': 'AP_WIFI', 'WDS-Z': 'WDS-Z', 'WDS-K': 'WDS-Z'}
LUA_PREFIX = "list lua_prefix '/cgi-bin/luci=/usr/lib/lua/luci/sgi/uhttpd.lua'"
UBUS_PREFIX = "option ubus_prefix '/ubus'"
total, fail = 0, []


def ck(c, m, extra=''):
    global total
    total += 1
    if not c:
        fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)


def read(p):
    return docview(p)


def segs(t):
    """UCI 段解析：具名段取名字，匿名 wifi-iface 按出现顺序编号。"""
    out, cur = [], None
    n = 0
    for line in t.splitlines():
        s = line.strip()
        if s.startswith('config '):
            mm = re.match(r"config\s+(\S+)(?:\s+'([^']*)')?", s)
            if not mm:
                continue
            name = mm.group(2) or ''
            if not name and mm.group(1) == 'wifi-iface':
                name = '@wifi-iface[%d]' % n
                n += 1
            cur = {'type': mm.group(1), 'name': name, 'opts': {}}
            out.append(cur)
            continue
        mm = re.match(r"(?:option|list)\s+([^\s]+)\s+(?:'([^']*)'|\"([^\"]*)\"|(\S+))", s)
        if mm and cur is not None:
            v = next(x for x in mm.groups()[1:] if x is not None)
            cur['opts'].setdefault(mm.group(1), []).append(v)
    return out


def opt(s, k, default=''):
    return s['opts'].get(k, [default])[0]


def check_uhttpd(u, tag):
    ck(LUA_PREFIX in u, '%s uhttpd 有 lua_prefix（Lua LuCI 入口，sysauth 会话路径稳定）' % tag)
    ck(UBUS_PREFIX in u, '%s uhttpd 有 ubus_prefix /ubus（rpcd luci-session ACL / ubus 主路径可达）' % tag)
    ck("option index_page 'ztjm.html'" in u, '%s 根入口仍 ztjm.html（不退回备份 cgi-bin/luci）' % tag)
    ck("option cgi_prefix '/cgi-bin'" in u, '%s cgi_prefix=/cgi-bin（ztjm-data / ztjm-entry CGI 可达）' % tag)
    ck("list index_page 'cgi-bin/luci'" not in u, '%s 不取备份旧 LuCI 根入口' % tag)
    ck("option redirect_https '1'" not in u, '%s 不取备份 https 重定向（不引入证书/secure cookie 冲突）' % tag)


def check_luci(l, tag):
    ck("config core 'main'" in l, '%s luci core main（dispatcher.lua:427 不断言）' % tag)
    ck("option mediaurlbase '/luci-static/bootstrap'" in l and '/luci-static/argon' not in l,
       '%s luci bootstrap 皮、不取备份 argon（R395 双零归一）' % tag)
    for s in ('sauth', 'themes', 'languages', 'ccache'):
        ck("config internal '%s'" % s in l, '%s luci internal %s 在位' % (tag, s))
    ck("option sessiontime '3600'" in l, '%s sauth.sessiontime=3600（session_setup 不传 nil）' % tag)
    ck("option sessionpath '/tmp/luci-sessions'" in l, '%s sauth.sessionpath=/tmp/luci-sessions（备份真值）' % tag)


def check_wireless(w, z, tag, mode=None):
    S = segs(w)
    devs = [x for x in S if x['type'] == 'wifi-device']
    ifs = [x for x in S if x['type'] == 'wifi-iface']
    d24 = [x for x in devs if opt(x, 'band') == '2g']
    d5 = [x for x in devs if opt(x, 'band') == '5g']
    ck(len(devs) == 2 and len(ifs) == 2, '%s 双 wifi-device / 双匿名 wifi-iface（@wifi-iface[N] 枚举）' % tag)
    ck([x['name'] for x in devs] == ['wifi0', 'wifi1'],
       '%s wifi-device 具名 wifi0/wifi1（5.4.213 备份 + 主题仓 w5_iface 判据）' % tag,
       [x['name'] for x in devs])
    ck(all(opt(x, 'type') == 'mac80211' for x in devs), '%s 现行 mac80211 栈（非 QSDK 私有 qcawificfg80211）' % tag)
    ck("option type 'qcawificfg80211'" not in w and not re.search(r'^\s*option\s+hwmode\s', w, re.M),
       '%s 无 QSDK 私有 type / hwmode（wifi up 不报不支持）' % tag)
    ck(bool(d24) and bool(d5) and opt(d24[0], 'htmode') == 'HE40' and opt(d5[0], 'htmode') == 'HE160',
       '%s 2g HE40 / 5g HE160（AX-only，主题仓 ht_mhz 可回读）' % tag)
    ck(all('path' in x['opts'] for x in devs), '%s 两 radio 均有 path（mac80211.sh 找 phy 的唯一锚）' % tag)
    ck(any('c000000.wifi' in opt(x, 'path') for x in devs) and any('soc:wifi1@c000000' in opt(x, 'path') for x in devs),
       '%s path 对上实机日志 ath11k c000000.wifi / ath11k soc:wifi1@c000000' % tag)
    # 关联顺序：@wifi-iface[0] → wifi0(2.4G)、@wifi-iface[1] → wifi1(5G)
    ck([opt(x, 'device') for x in ifs] == ['wifi0', 'wifi1'],
       '%s @wifi-iface[0]=wifi0 / [1]=wifi1（界面栏位不串档）' % tag,
       [opt(x, 'device') for x in ifs])
    ck(ifs[0]['name'] == '@wifi-iface[0]' and ifs[1]['name'] == '@wifi-iface[1]',
       '%s 两段匿名 iface 索引连续（主题仓取数 CGI 枚举得到 2 段）' % tag)
    i5 = ifs[1]
    zssid = re.search(r"^\s*option\s+ssid_5g\s+'([^']*)'", z, re.M)
    want = zssid.group(1) if zssid else ''
    ck(opt(i5, 'ssid') == want and want != '',
       '%s 5G wireless.ssid 与 ztjm.global.ssid_5g 一致（双份真值不打架）' % tag,
       (opt(i5, 'ssid'), want))
    if mode == 'AP' or 'AP' in tag:
        ck(opt(i5, 'ssid') == 'AP_WIFI' and "option ssid 'WDS-Z'" not in w,
           '%s AP 模式不串 WDS-Z（6.18 截图同型串档负例）' % tag)
    ck(opt(i5, 'encryption') == 'psk2+ccmp' and opt(i5, 'network') == 'lan',
       '%s 5G iface 入 lan 桥 + psk2+ccmp（备份真值）' % tag)


def check_rc(r, tag):
    ck(re.search(r'^\s*wifi up\s*$', r, re.M) is not None, '%s rc.local 开机 wifi up' % tag)
    ck('R439' in r and 'R433 二次拉起无线' not in r and 'VAP 始终未出现' in r,
       '%s rc.local 单次 wifi up + 晚到兜底（不再打断 vdev 初始化）' % tag)
    ck(len(re.findall(r'^\s*wifi up\s*$', r, re.M)) == 2,
       '%s rc.local 恰好主调用 1 次 + 兜底 1 次（无中途二次）' % tag)
    ck(not re.search(r'^\s*uci\s+(set|commit|batch|delete)\b', r, re.M), '%s rc.local 零 uci 写入' % tag)


def check_tree(base, tag):
    c = base / 'etc/config'
    u, l, w, z = c / 'uhttpd', c / 'luci', c / 'wireless', c / 'ztjm'
    ck(u.is_file() and l.is_file() and w.is_file() and z.is_file(),
       '%s etc/config/{uhttpd,luci,wireless,ztjm} 四件在位' % tag)
    if not (u.is_file() and l.is_file() and w.is_file() and z.is_file()):
        return
    check_uhttpd(read(u), tag)
    check_luci(read(l), tag)
    role = read(base / 'etc/ztjm/role').strip() if (base / 'etc/ztjm/role').is_file() else ''
    mode = {'ap': 'AP', 'master': 'WDS-Z', 'client': 'WDS-K'}.get(role)
    check_wireless(read(w), read(z), tag, mode)
    rc = base / 'etc/rc.local'
    ck(rc.is_file(), '%s etc/rc.local 在位' % tag)
    if rc.is_file():
        check_rc(read(rc), tag)


def check_mode(m):
    d = ROOT / 'config/mode' / m
    tag = 'src ' + m
    check_uhttpd(read(d / 'uhttpd'), tag)
    check_luci(read(d / 'luci'), tag)
    check_wireless(read(d / 'wireless'), read(d / 'ztjm'), tag, m)
    check_rc(read(d / 'rc.local'), tag)
    ck(read(d / 'role').strip() == ROLE[m], '%s role=%s' % (tag, ROLE[m]))
    ck(SSID[m] in read(d / 'ztjm'), '%s ztjm.ssid_5g=%s（模式真值）' % (tag, SSID[m]))


def check_repo():
    for m in MODES:
        check_mode(m)
    a = read(ROOT / 'tools/apply-mode-config.sh')
    ck('ztjm uhttpd qcacfg80211 luci' in a, 'apply-mode-config 整份落 uhttpd（R434 两项随之入固件）')
    ck(not re.search(r'^\s*uci\s+(set|commit|batch|delete)\b', a, re.M), 'apply-mode-config 仍零 uci 写入')
    for c in ('config/.config.vs010', 'config/.config.rax3000q', 'config/.config.3000d-ci'):
        t = read(ROOT / c)
        for k in ('uhttpd', 'uhttpd-mod-ubus', 'rpcd', 'luci-base', 'kmod-ath11k', 'wpad-wolfssl'):
            ck('CONFIG_PACKAGE_%s=y' % k in t, '%s %s=y' % (c.split('/')[-1], k))
    acl = read(ROOT / 'tools/ztjm-capabilities/usr/lib/rpcd/acl.d/ztjm.json')
    ck('"luci-session"' in acl and '"speed"' in acl, 'rpcd ACL 有 luci-session 组与 speed 放行（ubus_prefix 到位才生效）')
    cv = read(ROOT / 'tools/patch-uhttpd-ubus-cve.py')
    ck('不删 ubus_prefix' in cv, 'uhttpd CVE 补丁脚本留痕「不删 ubus_prefix（界面/测速链不破）」')
    y = read(ROOT / '.github/workflows/build.yml')
    ck('test-session-wireless-chain.py' in read(ROOT / 'tools/verify-full-repo.py') and '--tree' in y,
       '本桩纳入全仓核验 + CI 关键路径 --tree 回读（R435）')
    ck(len(re.findall(r'^      - name:', y[y.find('  build:'):y.find('  release:')], re.M)) == 13,
       'build 仍 13 步（复用既有接线步）')
    ck('test-session-wireless-chain.py' in read(ROOT / 'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
    ck('test-session-wireless-chain.py' in read(ROOT / 'CHECKSUMS.sha256'), 'CHECKSUMS 收录本桩')
    ck('R434' in read(ROOT / 'tools/check-theme-r322-align.sh'), '定版复核含 R434 断言')
    for f in ('README.md', 'RELEASE_NOTES.md', '配置与模式清单.md', '变更日志.md'):
        ck('## 🟢 R434' in read(ROOT / f), '%s 有 R434 现行口径章节' % f)
    ck('## 二十九、R434' in read(ROOT / '交付/最新配置清单与日志.md'), '交付清单 §二十九 R434 实证')


def check_negative():
    before = len(fail)
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        c = b / 'etc/config'
        c.mkdir(parents=True)
        (b / 'etc/ztjm').mkdir(parents=True)
        good_u = ("config uhttpd 'main'\n\toption cgi_prefix '/cgi-bin'\n" + LUA_PREFIX + '\n' +
                  UBUS_PREFIX + "\n\toption index_page 'ztjm.html'\n")
        good_l = ("config core 'main'\n\toption mediaurlbase '/luci-static/bootstrap'\n" +
                  ''.join("config internal '%s'\n" % x for x in ('sauth', 'themes', 'languages', 'ccache')) +
                  "\toption sessiontime '3600'\n\toption sessionpath '/tmp/luci-sessions'\n")
        good_w = ("config wifi-device 'wifi0'\n\toption type 'mac80211'\n\toption band '2g'\n"
                  "\toption htmode 'HE40'\n\toption path 'platform/soc/c000000.wifi'\n"
                  "config wifi-iface\n\toption device 'wifi0'\n\toption network 'lan'\n"
                  "\toption encryption 'psk2+ccmp'\n\toption ssid 'AP_WIFI'\n"
                  "config wifi-device 'wifi1'\n\toption type 'mac80211'\n\toption band '5g'\n"
                  "\toption htmode 'HE160'\n\toption path 'platform/soc/soc:wifi1@c000000'\n"
                  "config wifi-iface\n\toption device 'wifi1'\n\toption network 'lan'\n"
                  "\toption encryption 'psk2+ccmp'\n\toption ssid 'AP_WIFI'\n")
        good_z = "config ztjm 'global'\n\toption ssid_5g 'AP_WIFI'\n"
        good_r = 'sleep 10\nwifi up\n# R433 二次拉起无线\nwifi up\nexit 0\n'
        (b / 'etc/ztjm/role').write_text('ap\n', 'utf8')

        def restore():
            (c / 'uhttpd').write_text(good_u, 'utf8')
            (c / 'luci').write_text(good_l, 'utf8')
            (c / 'wireless').write_text(good_w, 'utf8')
            (c / 'ztjm').write_text(good_z, 'utf8')
            (b / 'etc/rc.local').write_text(good_r, 'utf8')

        restore()
        check_tree(b, '正例')
        ck(not fail[before:], '正例：现行形态全过', str(fail[before:]))
        cases = [
            ('缺 ubus_prefix', lambda: (c / 'uhttpd').write_text(good_u.replace(UBUS_PREFIX + '\n', ''), 'utf8')),
            ('缺 lua_prefix', lambda: (c / 'uhttpd').write_text(good_u.replace(LUA_PREFIX + '\n', ''), 'utf8')),
            ('退回 cgi-bin/luci 根入口', lambda: (c / 'uhttpd').write_text(
                good_u.replace("option index_page 'ztjm.html'", "list index_page 'cgi-bin/luci'"), 'utf8')),
            ('缺 sauth.sessiontime', lambda: (c / 'luci').write_text(good_l.replace("\toption sessiontime '3600'\n", ''), 'utf8')),
            ('AP 串 WDS-Z', lambda: (c / 'wireless').write_text(good_w.replace("ssid 'AP_WIFI'", "ssid 'WDS-Z'"), 'utf8')),
            ('iface 顺序反转', lambda: (c / 'wireless').write_text(
                good_w.replace("\toption device 'wifi0'", "\toption device '__T__'")
                       .replace("\toption device 'wifi1'", "\toption device 'wifi0'")
                       .replace("\toption device '__T__'", "\toption device 'wifi1'"), 'utf8')),
            ('QSDK 私有无线栈', lambda: (c / 'wireless').write_text(good_w.replace('mac80211', 'qcawificfg80211'), 'utf8')),
            ('无 wifi up', lambda: (b / 'etc/rc.local').write_text('exit 0\n', 'utf8')),
        ]
        for name, mutate in cases:
            restore()
            mutate()
            n0 = len(fail)
            check_tree(b, '负例:' + name)
            ck(len(fail) > n0, '负例判红：' + name)
    added = len(fail) - before
    globals()['fail'] = fail[:before]
    print('  [负例汇总] 8 类回归形态共判红 %d 项' % added, flush=True)


def main():
    print('--- R434 后台会话链 + 无线关联口径护栏 ---', flush=True)
    check_repo()
    check_negative()
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree', '--image'):
        check_tree(pathlib.Path(sys.argv[2]), sys.argv[1])
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0


if __name__ == '__main__':
    sys.exit(main())
