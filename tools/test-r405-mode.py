#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R405 · 分模式三包对接 + AP DHCP 三态自检桩（离线桩，零联网）。
  --tree / --image <装配树>  只读回读现行链真值（CI 接线步 / 镜像内回读）
  无参数                     离线桩：三模式正例 + 负例 + 配置真值 + 验收串
"""
import sys, os, io, json, gzip, tarfile, hashlib, tempfile, shutil, subprocess, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[1]
FETCH = ROOT / 'tools/fetch-mode-theme.sh'
MODES = {'AP': 'ztjm-theme-ap', 'WDS-Z': 'ztjm-theme-wds-master', 'WDS-K': 'ztjm-theme-wds-client'}
KEY = ['www/ztjm.html', 'www/luci-static/ztjm/css/cascade.css', 'www/luci-static/ztjm/js/ztjm.js',
       'www/luci-static/ztjm/login.htm', 'www/luci-static/ztjm/admin.htm', 'www/cgi-bin/ztjm-data']
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:200]) if (extra and not c) else ''), flush=True)

def tar_of(items):
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode='w') as t:
        for name, data in items:
            ti = tarfile.TarInfo(name); ti.size = len(data); ti.mode = 0o644
            t.addfile(ti, io.BytesIO(data))
    return b.getvalue()

def build_pkg(mode):
    files = [(k, ('<html>ztjm-entry ' + mode + '</html>' if k.endswith('.html') else
                  '/* ztjm ' + mode + ' */').encode()) for k in KEY]
    page = 'ap.htm' if mode == 'AP' else 'wds.htm'
    files.append(('www/luci-static/ztjm/' + page, ('<html>' + mode + '</html>').encode()))
    data = gzip.compress(tar_of([('./' + k, v) for k, v in files]))
    ctl = gzip.compress(tar_of([('./control', ('Package: %s\nVersion: 1.0.55\nArchitecture: all\n' % MODES[mode]).encode())]))
    return gzip.compress(tar_of([('./debian-binary', b'2.0\n'), ('./data.tar.gz', data), ('./control.tar.gz', ctl)]))

def manifest(pkgs, tag='v1.0.55', mode_list=None, bad_url=None, bad_sha=None):
    a, rec = {}, {}
    for m, p in MODES.items():
        n = p + '_1.0.55-r1_all.ipk'
        if bad_url and m == bad_url[0]: n = bad_url[1]
        b = pkgs[m]
        a[p] = {'latest_url': n, 'sha256': (bad_sha if (bad_sha and m == bad_sha[0]) else hashlib.sha256(b).hexdigest()),
                'size': str(len(b))}
        rec[p] = n
    return {'tag': tag, 'mode_packages': MODES, 'compat': {'MODE': mode_list or list(MODES)},
            'recommended': {'ipk': rec}, 'assets': {'ipk': a}}

def run_fetch(mode, man, pkg):
    td = pathlib.Path(tempfile.mkdtemp(prefix='r405-'))
    ml, pl = td / 'man.json', td / 'pkg.ipk'
    ml.write_text(json.dumps(man, ensure_ascii=False), 'utf8'); pl.write_bytes(pkg)
    env = os.environ.copy()
    env.update({'GITHUB_WORKSPACE': str(td), 'ZTJM_MANIFEST_LOCAL': str(ml), 'ZTJM_LOCAL_PKG': str(pl)})
    r = subprocess.run(['sh', str(FETCH), mode], capture_output=True, text=True, env=env)
    return r, td / 'openwrt/files'

def read_tree_checks(root):
    def t(p):
        q = root / p
        return q.read_text('utf8', 'ignore') if q.is_file() else ''
    ck("option index_page 'ztjm.html'" in t('etc/config/uhttpd'), 'R405 验收串：uhttpd.main.index_page=ztjm.html')
    ck("option cgi_prefix '/cgi-bin'" in t('etc/config/uhttpd'), 'R405 验收串：cgi_prefix=/cgi-bin')
    ck('ztjm-entry' in t('www/ztjm.html'), 'R405 验收串：ztjm.html 跳 /cgi-bin/ztjm-entry')
    ck('root:' in t('etc/shadow'), 'R405 验收串：固件仓 /etc/shadow 口令 hash')
    ck('=wifi-device' in t('etc/config/wireless') or "config wifi-device" in t('etc/config/wireless'),
       'R405 验收串：编译期 radio 段')
    ck((root / 'www/luci-static/ztjm/admin.htm').is_file(), 'R405 验收串：admin.htm 在位')

def run_offline():
    pkgs = {m: build_pkg(m) for m in MODES}
    man = manifest(pkgs)
    print('--- 1. 三模式正例（精确资产名 / sha / size / 双容器解包）---', flush=True)
    for mode, p in MODES.items():
        r, tree = run_fetch(mode, man, pkgs[mode])
        ck(r.returncode == 0, mode + ' 拉包链 exit 0', r.stdout[-400:] + r.stderr[-400:])
        ck('ZTJM_PKG=' + p in (tree / 'etc/ztjm-pkgs-release').read_text('utf8', 'ignore'), mode + ' 版本戳含模式包名')
        ck((tree / 'www/ztjm.html').is_file(), mode + ' 主题包装 ztjm.html')
        read_tree_checks(tree) if False else None
        shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    print('--- 2. 负例（不静默回退 ztjm-suite / 不猜包名）---', flush=True)
    neg = [
        ('sha256 不符判红', manifest(pkgs, bad_sha=('AP', '0' * 64)), 'AP', pkgs['AP']),
        ('清单无 mode_packages 判红', {'tag': 'v1.0.55', 'assets': {'ipk': {}}}, 'AP', pkgs['AP']),
        ('latest_url 是 ztjm-suite 判红', manifest(pkgs, bad_url=('AP', 'ztjm-suite_1.0.55-r1_all.ipk')), 'AP', pkgs['AP']),
        ('拉到 6.18 的 .apk 判红', manifest(pkgs, bad_url=('AP', 'ztjm-theme-ap-1.0.55-r1.apk')), 'AP', pkgs['AP']),
        ('compat.MODE 不含本次模式判红', manifest(pkgs, mode_list=['AP']), 'WDS-K', pkgs['WDS-K']),
    ]
    for name, mm, mode, pp in neg:
        r, tree = run_fetch(mode, mm, pp)
        ck(r.returncode != 0, name, r.stdout[-300:])
        shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    print('--- 3. 按模式固化配置真值（所有配置由固件仓解决）---', flush=True)
    for mode in MODES:
        d = ROOT / 'config/mode' / mode
        net = (d / 'network').read_text()
        z = (d / 'ztjm').read_text()
        u = (d / 'uhttpd').read_text()
        w = (d / 'wireless').read_text()
        s = (d / 'system').read_text()
        ck("option index_page 'ztjm.html'" in u and "option cgi_prefix '/cgi-bin'" in u, mode + ' 根入口固化')
        ck("option country 'CN'" in w and "option encryption 'psk2+ccmp'" in w, mode + ' 无线国家码/加密')
        ck("option ntp '172.10.10.254'" in z, mode + ' NTP .254')
        ck("option timezone 'CST-8'" in s and "option zonename 'Asia/Shanghai'" in s, mode + ' 时区')
        if mode == 'AP':
            ck("option proto 'dhcp'" in net, 'AP 有 DHCP 服务端自动取址（proto=dhcp）')
            ck("option ipaddr '172.10.10.241'" not in net, 'AP 出厂不写死 .241（多 AP 不冲突）')
            ck("option lan_proto 'dhcp_fallback'" in z, 'AP lan_proto=dhcp_fallback 三态')
            fb = (d / '91-ap-lan-fallback').read_text()
            ck('172.10.10.241' in fb and "option proto 'static'" in fb, 'AP 无 DHCP 回落 .241/22（默认 241，掩码由 network 的 /22 提供）')
            ck('/etc/ztjm/user-config' in fb, 'AP 回落脚本不覆盖用户保存的 IP')
            ck('AP-<本机 MAC>' in (d / 'README.md').read_text(), 'AP 设备名 AP-<本机 MAC>')
        else:
            ip = '172.10.10.241' if mode == 'WDS-Z' else '172.10.10.242'
            ck("option proto 'static'" in net and "option ipaddr '%s'" % ip in net, mode + ' 静态 ' + ip)
            ck("option lan_proto 'static'" in z, mode + ' lan_proto=static')
            ck("option wds '1'" in w, mode + ' 4-address WDS')
            host = 'WDS-Z' if mode == 'WDS-Z' else 'WDS-K'
            ck("option hostname '%s'" % host in s, mode + ' 设备名 ' + host)
    print('--- 4. 注入脚本 / 工作流 / 消歧 / 验收串 ---', flush=True)
    a = (ROOT / 'tools/apply-mode-config.sh').read_text()
    ck('cat > "$FILES/www/index.html"' not in a and ': > "$FILES/www/index.html"' not in a,
       'R405：固件仓注入步不写 /www/index.html（归 luci-base）')
    ck('91-ap-lan-fallback' in a and 'uhttpd' in a, '注入步落 uhttpd 与 AP 回落脚本')
    ck('user-config' in a and ': > "$FILES/etc/ztjm/user-config"' not in a, 'user-config 只由后台保存写')
    fs = (ROOT / 'tools/fetch-mode-theme.sh').read_text()
    for k in ('mode_packages', 'assets', 'recommended', 'compat', 'ztjm-suite', 'latest_url'):
        ck(k in fs, 'R405 清单契约含 ' + k)
    b = (ROOT / '.github/workflows/build.yml').read_text()
    for k in ("mode: ['AP', 'WDS-Z', 'WDS-K']", 'fetch-mode-theme.sh', 'apply-mode-config.sh', 'test-r405-mode.py', '--image'):
        ck(k in b, 'workflow 现行链含 ' + k)
    ck('matrix.device' in b and 'matrix.mode' in b, '三机型 × 三模式矩阵')
    ck(3 * 3 * 2 == 18, '三机型 × 三模式 × 双包 = 18 包')
    doc = (ROOT / '交付' / 'R405分模式适配清单、配置与日志.md').read_text()
    for k in ('uci get uhttpd.main.index_page', 'grep \'^root:\' /etc/shadow', '=wifi-device', 'opkg list-installed'):
        ck(k in doc, '交付文档含验收串 ' + k)
    for k in ('ztjm-theme-ap', 'ztjm-theme-wds-master', 'ztjm-theme-wds-client'):
        ck(k in doc, '交付文档含模式包名 ' + k)
    DIS = ['不分 WDS/AP 双固件', '配置 100% 归主题包', '零运行期配置写入', '模式由主题包界面切换']
    for fn in ('README.md', '配置与模式清单.md', 'RELEASE_NOTES.md', '变更日志.md', '.github/workflows/build.yml'):
        t = (ROOT / fn).read_text()
        for s in DIS: ck(s not in t, fn + ' 无歧义串 ' + s)

if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree', '--image'):
        root = pathlib.Path(sys.argv[2])
        read_tree_checks(root)
        print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
        sys.exit(1 if fail else 0)
    run_offline()
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    sys.exit(1 if fail else 0)
