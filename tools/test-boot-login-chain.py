#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R433 · 登录链与无线启动链硬护栏（实机两处 500/DOWN 的根因收口）。

实机实证（12-31 13:15 批次 WDS-Z）：
  · POST /cgi-bin/luci 返回 500：dispatcher.lua:427 `/etc/config/luci seems to be
    corrupt, unable to find section 'main'` → R424 只取 ccache 一段覆盖了
    luci-base 自带的完整主配置；账号 root / 口令 admin 都没错，是 LuCI 起不来。
  · wlan0/wlan1 DOWN、不入 br-lan、无 vdev：R422 把 5.4.213 备份包的 QSDK 私有
    无线形态照搬进 config/mode，而现行树只有 /lib/netifd/wireless/mac80211.sh。
用法：无参数=仓内源核验 + 离线正负例；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]
MODES = ['AP', 'WDS-Z', 'WDS-K']
DEFAULT_HASH = '$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.'
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)
def read(p): return p.read_text('utf8', 'ignore')

def check_tree(base, tag):
    L = base / 'etc/config/luci'
    ck(L.is_file(), '%s etc/config/luci 在位' % tag)
    if L.is_file():
        t = read(L)
        ck("config core 'main'" in t, '%s luci 含 core main（dispatcher.lua:427 不断言）' % tag)
        ck("option mediaurlbase '/luci-static/bootstrap'" in t,
           '%s mediaurlbase=bootstrap（luci-theme-bootstrap 模板在，不报 No valid theme found）' % tag)
        ck('/luci-static/argon' not in t, '%s luci 不取备份 argon 皮（R395 双零归一）' % tag)
        for sec in ('sauth','themes','languages','ccache'):
            ck("config internal '%s'" % sec in t, '%s luci 含 internal %s（dispatcher 会读）' % (tag, sec))
        ck("option sessiontime '3600'" in t, '%s sauth.sessiontime 在位（session_setup 不传 nil）' % tag)
        ck("option enable '1'" in t, '%s ccache=1（R424 备份性能项保留）' % tag)
    W = base / 'etc/config/wireless'
    ck(W.is_file(), '%s etc/config/wireless 在位' % tag)
    if W.is_file():
        t = read(W)
        ck("option type 'mac80211'" in t, '%s wireless 走现行树唯一 netifd 无线栈 mac80211' % tag)
        ck("option type 'qcawificfg80211'" not in t, '%s wireless 无 QSDK 私有 type（wifi up 不报不支持）' % tag)
        ck(not re.search(r"^\s*option\s+hwmode\s", t, re.M), '%s wireless 无 QSDK hwmode 赋值' % tag)
        ck("option htmode 'HE160'" in t, '%s 5G HE160（AX，160MHz 出厂默认可改）' % tag)
        ck("option band '5g'" in t, '%s 5G band=5g（主题仓 w5_iface 首选判据）' % tag)
    R = base / 'etc/rc.local'
    ck(R.is_file(), '%s etc/rc.local 在位' % tag)
    if R.is_file():
        t = read(R)
        ck(re.search(r'^\s*wifi up\s*$', t, re.M) is not None, '%s rc.local 拉起无线' % tag)
        ck('R439' in t and 'R433 二次拉起无线' not in t and 'VAP 始终未出现' in t,
           '%s rc.local 单次 wifi up + 晚到兜底（无二次打断 vdev）' % tag)
        ck(not re.search(r'^\s*uci\s+(set|commit|batch|delete)\b', t, re.M), '%s rc.local 零 uci 写入' % tag)
    if (base / 'etc/shadow').is_file():
        ck(DEFAULT_HASH in read(base / 'etc/shadow'), '%s 出厂 shadow root=admin 真值哈希' % tag)
    U = base / 'etc/config/uhttpd'
    if U.is_file():
        ck("option index_page 'ztjm.html'" in read(U), '%s 根入口 ztjm.html（输 IP 进 ZTJM 界面）' % tag)

def check_mode(m):
    d = ROOT / 'config/mode' / m
    tag = 'src ' + m
    # 仓内源目录结构与装配树差一层（luci/wireless 在 etc/config/，rc.local 在 etc/）
    L, W, R = read(d/'luci'), read(d/'wireless'), read(d/'rc.local')
    ck("config core 'main'" in L and "option mediaurlbase '/luci-static/bootstrap'" in L and '/luci-static/argon' not in L,
       '%s luci 主配置完整（core main + bootstrap，不取 argon）' % tag)
    ck(all("config internal '%s'" % s in L for s in ('sauth','themes','languages','ccache')),
       '%s luci 四段 internal 齐（dispatcher 逐处读）' % tag)
    ck("option type 'mac80211'" in W and "option type 'qcawificfg80211'" not in W,
       '%s wireless=mac80211（现行编译树）' % tag)
    ck("option htmode 'HE160'" in W and "option htmode 'HE40'" in W,
       '%s 出厂 HE160/HE40（AX-only，可覆盖）' % tag)
    ck(re.search(r'^\s*wifi up\s*$', R, re.M) is not None and 'R439' in R
       and 'R433 二次拉起无线' not in R,
       '%s rc.local 单次拉起 + 晚到兜底（无二次机会）' % tag)

def check_repo():
    for m in MODES: check_mode(m)
    a = read(ROOT/'tools/apply-mode-config.sh')
    ck('ztjm uhttpd qcacfg80211 luci' in a, 'apply-mode-config 落 luci 主配置（R433 完整版）')
    ck('cp "$CFG/rc.local" "$FILES/etc/rc.local"' in a, 'apply-mode-config 落 rc.local（wifi up）')
    cfg = read(ROOT/'config/.config.vs010')
    for k in ('luci-base','luci-theme-bootstrap','luci-i18n-base-zh-cn','wpad-wolfssl',
              'hostapd-common','netifd','kmod-ath11k'):
        ck('CONFIG_PACKAGE_%s=y' % k in cfg, '.config 登录/无线底座 %s =y' % k)
    y = read(ROOT/'.github/workflows/build.yml')
    ck('test-boot-login-chain.py' in read(ROOT/'tools/verify-full-repo.py'), '本桩纳入全仓核验（R435 不占 CI 关键路径）')
    ck(len(re.findall(r'^      - name:', y[y.find('  build:'):y.find('  release:')], re.M)) == 13,
       'build 仍 13 步（复用既有接线步）')
    ck('test-boot-login-chain.py' in read(ROOT/'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
    ck('test-boot-login-chain.py' in read(ROOT/'CHECKSUMS.sha256'), 'CHECKSUMS 收录本桩')
    ck(read(ROOT/'tools/check-theme-r322-align.sh').count('R433') >= 2, '定版复核含 R433 断言')
    for f in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
        ck('R433' in read(ROOT/f), '%s 有 R433 现行口径章节' % f)
    ck('## 二十八、R433' in read(ROOT/'交付/最新配置清单与日志.md'), '交付清单 §二十八 R433 实证')

def check_negative():
    """离线正负例：现行形态必过；四类回归形态必判红。零改仓、零联网。"""
    save = globals()['fail']
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        (b/'etc/config').mkdir(parents=True)
        good_l = "#\nconfig core 'main'\n\toption mediaurlbase '/luci-static/bootstrap'\n" + \
                 ''.join("config internal '%s'\n" % x for x in ('sauth','themes','languages','ccache')) + \
                 "\toption sessiontime '3600'\n\toption enable '1'\n"
        good_w = "config wifi-device 'wifi1'\n\toption type 'mac80211'\n\toption htmode 'HE160'\n\toption band '5g'\n"
        good_r = 'sleep 10\nwifi up\n# R433 二次拉起无线\nwifi up\nexit 0\n'
        (b/'etc/config/uhttpd').write_text("option index_page 'ztjm.html'\n",'utf8')
        def restore():
            (b/'etc/config/luci').write_text(good_l,'utf8')
            (b/'etc/config/wireless').write_text(good_w,'utf8')
            (b/'etc/rc.local').write_text(good_r,'utf8')
        restore()
        globals()['fail'] = []
        check_tree(b, '正例')
        ck(not globals()['fail'], '正例：现行形态全过', str(globals()['fail']))
        neg = []
        cases = [
            ('缺 core main', lambda: (b/'etc/config/luci').write_text(good_l.replace("config core 'main'", "# gone"),'utf8')),
            ('argon 皮', lambda: (b/'etc/config/luci').write_text(good_l.replace('bootstrap','argon'),'utf8')),
            ('QSDK 私有无线', lambda: (b/'etc/config/wireless').write_text(good_w.replace('mac80211','qcawificfg80211'),'utf8')),
            ('无 wifi up', lambda: (b/'etc/rc.local').write_text('exit 0\n','utf8')),
        ]
        for name, fn in cases:
            restore(); fn()
            globals()['fail'] = []
            check_tree(b, '负例')
            ck(bool(globals()['fail']), '负例：%s → 判红' % name)
    globals()['fail'] = save

def main():
    print('--- R433 登录链（luci core main）与无线启动链（mac80211）硬护栏 ---', flush=True)
    check_repo(); check_negative()
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree','--image'):
        check_tree(pathlib.Path(sys.argv[2]), sys.argv[1])
    print('[boot-login] 账号 root / 口令 admin 不变；修的是 LuCI 主配置与无线栈形态。', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)), flush=True)
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
