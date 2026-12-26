#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R230 · fetch-ztjm-clean.sh 拉包/解包自检（本地 HTTP 桩，零联网）。
复现线上 v1.0.38（主题仓 R347 后）容器形态；R271 起桩包带随包入口模板，复现 R393+ 形态：主题仓 R346「24.10 opkg ipk 真口径」，即合法 .ipk 是
gzip(tar of ./debian-binary ./data.tar.gz ./control.tar.gz)，头 1f8b08(gzip -n)，
清单带 R336 formats / magic_actual / magic_allowed / sha256 与 .ipk 结尾 URL。
覆盖：ipk 双容器(ar / 24.10 gzip-tar)、按 tar 成员区分 apk v2 段、./ 前缀归一化、
      Architecture: all、GNU/BSD ar 长名、魔数自适应 gz/zstd/xz、清单 sha 与 formats 契约、
      错配/sha 不符/坏包/路径穿越/串包全部明确判红。
"""
import pathlib, subprocess, tempfile, json, sys, io, os, tarfile, gzip, lzma, hashlib
import http.server, threading, functools

ROOT = pathlib.Path(__file__).resolve().parent.parent
FETCH = ROOT / 'tools/fetch-ztjm-clean.sh'
TAG = 'v1.0.38'
NAME = 'ztjm-suite_1.0.38-r1_all.ipk'
KEY = ['www/luci-static/ztjm/css/cascade.css', 'www/luci-static/ztjm/js/ztjm.js',
       'etc/config/ztjm', 'www/cgi-bin/ztjm-data', 'usr/sbin/ztjm-role',
       'usr/lib/rpcd/acl.d/ztjm.json', 'etc/uci-defaults/30_ztjm-role',
       'etc/uci-defaults/31_ztjm-plugin-policy', 'www/cgi-bin/ztjm-entry',
       'etc/uci-defaults/34_ztjm-entry-guard',
       'etc/hotplug.d/iface/99-ztjm-lan-fallback']
CONF = b"config global 'global'\n\toption ntp '172.10.10.254'\n\toption htmode_5g 'HE160'\n\tfiller %s\n"
CTL = 'Package: ztjm-suite\nVersion: 1.0.38\nArchitecture: %s\nMaintainer: ztjm\nDescription: ZTJM suite\n'
AR_MAGIC = 'ar:!<arch>+debian-binary+control.tar.gz+data.tar.gz'
GZ_MAGIC = 'ipk:gzip-tar(24.10 opkg)'

fail = []; total = 0
def ck(cond, msg, extra=''):
    global total
    total += 1
    if not cond: fail.append(msg)
    print(('  OK   ' if cond else '  FAIL ') + msg + ((' | ' + extra) if (extra and not cond) else ''), flush=True)

def raw_tar(files):
    bio = io.BytesIO()
    with tarfile.open(fileobj=bio, mode='w') as t:
        for p, b in files:
            ti = tarfile.TarInfo(p); ti.size = len(b); ti.mode = 0o644
            t.addfile(ti, io.BytesIO(b))
    return bio.getvalue()

def data_tar(comp='gz', traversal=False, prefix=''):
    bio = io.BytesIO()
    with tarfile.open(fileobj=bio, mode='w') as t:
        paths = KEY + ['etc/init.d/ztjm-role', 'lib/upgrade/keep.d/ztjm', 'www/luci-static/ztjm/ap.htm',
                      'usr/lib/ztjm/ztjm-entry-index.html']  # R271：复现 R393+ 随包入口模板形态
        if traversal: paths += ['../evil']
        for p in paths:
            b = (CONF % (os.urandom(60000)) if p == 'etc/config/ztjm'
                 else (b'<html>ztjm-entry /cgi-bin/ztjm-entry</html>\n' if 'ztjm-entry-index.html' in p
                      else b'#!/bin/sh\n# ' + p.encode() + b'\n' + os.urandom(800)))
            ti = tarfile.TarInfo(prefix + p); ti.size = len(b)
            ti.mode = 0o755 if ('cgi-bin' in p or '/sbin/' in p or 'uci-defaults' in p or 'init.d' in p) else 0o644
            t.addfile(ti, io.BytesIO(b))
    raw = bio.getvalue()
    if comp == 'gz':  return gzip.compress(raw)
    if comp == 'zst': return subprocess.run(['zstd','-q','-c'],input=raw,capture_output=True,check=True).stdout
    if comp == 'xz':  return lzma.compress(raw)
    return raw

def control_gz(arch='all'):
    return gzip.compress(raw_tar([('./control', (CTL % arch).encode())]))

def ar_hdr(name, size):
    return (name.ljust(16) + '0'.ljust(12) + '0'.ljust(6) + '0'.ljust(6) +
            '100644'.ljust(8) + str(size).ljust(10) + '`\n').encode()

def ar_ipk(members):
    out = b'!<arch>\n'
    for name, body in members:
        h = ar_hdr(name, len(body)); assert len(h) == 60, (name, len(h))
        out += h + body + (b'\n' if len(body) % 2 else b'')
    return out

def gzip_ipk(comp='gz', arch='all', traversal=False, outer=None, mtime=0):
    """R346 24.10 opkg ipk：gzip(tar of ./debian-binary ./data.tar.gz ./control.tar.gz)"""
    triples = [('./debian-binary', b'2.0\n'),
               ('./data.tar.gz', data_tar(comp, traversal=traversal, prefix='./')),
               ('./control.tar.gz', control_gz(arch))]
    if outer is not None: triples = outer
    return gzip.compress(raw_tar(triples), mtime=mtime)

def build_pkg(kind):
    ctl = control_gz()
    if kind == 'gz24':      return gzip_ipk()                    # v1.0.38 线上形态
    if kind == 'gz24_zst':  return gzip_ipk('zst')              # data 段是 zstd，魔数自适应
    if kind == 'gz24_arch': return gzip_ipk(arch='ipq50xx')     # control 缺 Architecture: all
    if kind == 'gz24_trav': return gzip_ipk(traversal=True)
    if kind == 'apk_v2':    # gzip 头但外层 tar 不是 24.10 opkg 三件套（6.18 apk v2 段）
        return gzip.compress(raw_tar([('./PKGINFO', b'pkgname=ztjm\n'), ('./data.tar.gz', data_tar())]), mtime=0)
    if kind == 'adb_v3':    return b'ADBd' + os.urandom(9000)
    if kind == 'slash':   return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.gz/', data_tar())])
    if kind == 'plain':   return ar_ipk([('debian-binary', b'2.0\n'), ('control.tar.gz', ctl), ('data.tar.gz', data_tar())])
    if kind == 'zst':     return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.zst/', data_tar('zst'))])
    if kind == 'xz':      return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.xz/', data_tar('xz'))])
    if kind == 'zst_named_gz': return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.gz/', data_tar('zst'))])
    if kind == 'nodata':  return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('weird.tar.gz/', data_tar())])
    if kind == 'bsd':
        nm = b'data.tar.gz/'
        return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('#1/%d' % len(nm), nm + data_tar('zst'))])
    if kind == 'gnu':
        tbl = b'data.tar.gz/\n'; d = data_tar()
        return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('//', tbl)]) + ar_hdr('/0', len(d)) + d + (b'\n' if len(d) % 2 else b'')
    raise ValueError(kind)

def manifest(extra_names=(), url_noise=True, fmt=None, sha_override=None, magic_actual=GZ_MAGIC):
    fmts = {'ipk': {'label':'5.4-ipk','kernel_series':'5.4','package_manager':'opkg',
                    'sdk_url':'https://downloads.openwrt.org/releases/24.10.8/targets/qualcommax/ipq50xx/',
                    'expected_magic': AR_MAGIC, 'magic_actual': magic_actual,
                    'magic_allowed': [AR_MAGIC, GZ_MAGIC], 'architecture':'all'},
            'apk': {'label':'6.18-apk','kernel_series':'6.18','package_manager':'apk',
                    'sdk_url':'https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq50xx/',
                    'expected_magic':'apk:adb-v3(ADBd)','magic_actual':'apk:adb-v3(ADBd)',
                    'magic_allowed':['apk:adb-v3(ADBd)','apk:gzip-tar-segments(v2)'],'architecture':'all'}}
    if fmt: fmts['ipk'].update(fmt)
    d = {'tag': TAG, 'version': '1.0.38', 'run_number': 1036, 'single_package': True,
         'recommended': 'ztjm-suite', 'formats': fmts,
         'assets': {'ipk': {'ztjm-suite': {'name': NAME, 'sha256': '', 'size': 0,
                       'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/latest/download/' + NAME}},
                    'apk': {'ztjm-suite': {'name': 'ztjm-suite-1.0.38-r1.apk', 'sha256': '',
                       'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/latest/download/ztjm-suite-1.0.38-r1.apk'}}},
         'ipk': {'ztjm-suite': {'name': NAME, 'sha256': '', 'size': 0,
                 'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.38/' + NAME}},
         'apk': {'ztjm-suite': {'name': 'ztjm-suite-1.0.38-r1.apk',
                 'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.38/ztjm-suite-1.0.38-r1.apk'}},
         'compat': {'old': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.38/legacy_1.0.38-r1_all.ipk'} if url_noise else {},
         'signing': {'algo': 'RSA-SHA256', 'pubkey': 'ztjm-release.pub'}}
    for i, n in enumerate(extra_names): d['assets']['ipk']['extra%d' % i] = {'name': n}
    if sha_override: d['assets']['ipk']['ztjm-suite']['sha256'] = sha_override
    return d

class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass

def run_case(root, pkg, man, expect_ok=True, expect_log=''):
    srv = root / 'srv'; out = root / 'ws'
    (srv / 'releases/latest/download').mkdir(parents=True, exist_ok=True)
    (srv / 'releases/download' / TAG).mkdir(parents=True, exist_ok=True)
    (out / 'openwrt').mkdir(parents=True, exist_ok=True)
    if pkg is not None:
        (srv / 'releases/download' / TAG / NAME).write_bytes(pkg)
        for base in (man['assets']['ipk']['ztjm-suite'], man['ipk']['ztjm-suite']):
            if base['sha256'] != (man.get('_badsha') if isinstance(man, dict) else None):
                base['sha256'] = hashlib.sha256(pkg).hexdigest()
            base['size'] = len(pkg)
    (srv / 'releases/latest/download/latest-release.json').write_text(json.dumps(man, ensure_ascii=False, indent=2), 'utf8')
    handler = functools.partial(Quiet, directory=str(srv))
    httpd = http.server.ThreadingHTTPServer(('127.0.0.1', 0), handler)
    th = threading.Thread(target=httpd.serve_forever, daemon=True); th.start()
    try:
        r = subprocess.run(['sh', str(FETCH)], env={**os.environ,
            'GITHUB_WORKSPACE': str(out), 'ZTJM_REPO': 'http://127.0.0.1:%d' % httpd.server_address[1],
            # R250：本桩只测解包器，本地 HTTP 桩无 API/atom 权威源 → 显式离线放行；
            #       「严格最新」由 tools/test-latest-release-fetch.py 专门场景实证。
            'ZTJM_ALLOW_UNAUTH': '1'},
            capture_output=True, text=True, timeout=120)
    finally:
        httpd.shutdown(); httpd.server_close()
    log = r.stdout + r.stderr
    ok = (r.returncode == 0) == expect_ok
    if expect_log: ok = ok and expect_log in log
    return out, r, log, ok

ZSTD = subprocess.run(['zstd','--version'],capture_output=True).returncode == 0
with tempfile.TemporaryDirectory(prefix='r227-fetch-') as td:
    T = pathlib.Path(td)
    print('--- 场景 1：v1.0.38 线上形态（R346 24.10 gzip-tar ipk + ./ 前缀 + R336 契约）---', flush=True)
    out, r, log, ok = run_case(T/'c1', build_pkg('gz24'), manifest())
    ck(ok and '[ztjm] ✅ 主题安装包' in log, '拉包+解包 exit=0（#13 失败已修）', log[-800:])
    ck('发现源=manifest' in log and '1 个 ipk' in log and NAME in log, '发现源/单包化契约/资产名正确', log[:400])
    ck('R336 formats.ipk: kernel_series=5.4 / package_manager=opkg' in log, 'R336 内核↔格式硬隔离断言实跑')
    ck('magic_actual=%s' % GZ_MAGIC in log and GZ_MAGIC in log, 'R346 magic_actual / magic_allowed 允许集打印', log[:700])
    ck('包体 sha256 与清单一致' in log and '[ztjm-unpack] diag: size=' in log, '清单 sha 强校验 + 包体诊断日志在场', log[:700])
    ck('识别 24.10 opkg ipk 的 gzip-tar 容器' in log and '容器=gzip-tar(24.10 opkg)' in log,
       '按外层 tar 三件套识别 24.10 合法 ipk（不再一律当 apk）', log[:900])
    ck('控制段校验 OK: Architecture: all' in log, '两种 ipk 容器都验 Architecture: all', log[:900])
    ck('data 成员=data.tar.gz / 压缩=gzip' in log, '压缩类型可审计（防下次看不见根因）', log[:900])
    ck(all((out/'openwrt/files'/p).is_file() for p in KEY), '11 项关键件全部落地（./ 前缀归一化生效）')
    ck('R271' in FETCH.read_text('utf8') and 'ztjm-entry-index.html' in FETCH.read_text('utf8'),
       'R271 解包器含入口页只补缺（兼容主题仓 R393 不装机 index.html 形态）')
    _ix = out/'openwrt/files/www/index.html'
    ck(_ix.is_file() and 'ztjm-entry' in _ix.read_text('utf8','replace'),
       'R271 根入口页由随包模板补写且指向分流 CGI（step10 --tree / step12 --image 不判红）')
    ck('ZTJM_TAG=v1.0.38' in (out/'openwrt/files/etc/ztjm-pkgs-release').read_text('utf8'), '版本戳 ZTJM_TAG=v1.0.38')
    ck((out/'openwrt/files/etc/config/ztjm').read_bytes().startswith(CONF.split(b'filler')[0]), '包内 conffile 未被代改（零配置写入）')

    print('--- 场景 2：gzip-tar 容器内 data 段是 zstd（双容器 + 魔数自适应）---', flush=True)
    if ZSTD:
        o2,r2,l2,ok2 = run_case(T/'c2', build_pkg('gz24_zst'), manifest())
        ck(ok2 and '压缩=zstd' in l2 and all((o2/'openwrt/files'/p).is_file() for p in KEY), 'R346 双容器 + 魔数自适应', l2[-600:])
    else: ck(True, 'zstd 不可用，场景 2 跳过（CI 已装 zstd）')

    print('--- 场景 3-8：ar 容器全部变体仍兼容（R226 成果不退化）---', flush=True)
    for kind, label, comp in [('slash','data.tar.gz/','gzip'), ('plain','旧格式不带 /','gzip'),
                              ('zst','data.tar.zst/','zstd'), ('xz','data.tar.xz/','xz'),
                              ('zst_named_gz','名 gz 实 zstd','zstd'), ('bsd','BSD #1/N 长名','zstd'), ('gnu','GNU // 长名表','gzip')]:
        if kind in ('zst','zst_named_gz','bsd') and not ZSTD:
            ck(True, label+' 跳过（无 zstd）'); continue
        o,r,l,ok = run_case(T/('v-'+kind), build_pkg(kind), manifest(url_noise=False, magic_actual=AR_MAGIC))
        ck(ok and '压缩=%s' % comp in l, '%s → 解包成功（%s）' % (label,comp), l[-600:])
        ck(all((o/'openwrt/files'/p).is_file() for p in KEY), '%s → 11 项关键件齐' % label)

    print('--- 场景 9：路径穿越成员不落地（gzip-tar 容器）---', flush=True)
    o9,r9,l9,ok9 = run_case(T/'c9', build_pkg('gz24_trav'), manifest())
    ck(ok9 and not (o9/'openwrt/evil').exists() and not (o9/'evil').exists(), '路径穿越被拒，11 项关键件仍齐', l9[-400:])

    print('--- 场景 10-12：缺 data / 多包 / URL 噪声 ---', flush=True)
    o10,r10,l10,ok10 = run_case(T/'c10', build_pkg('nodata'), manifest(magic_actual=AR_MAGIC), expect_ok=False, expect_log='包内缺 data.tar.*')
    ck(ok10 and '::error::[ztjm] 解包失败/格式不支持' in l10 and '[ztjm-unpack] 容器=ar / 成员:' in l10,
       '缺 data 判红且诊断打印容器与成员', l10[-500:])
    o11,r11,l11,ok11 = run_case(T/'c11', build_pkg('gz24'), manifest(extra_names=['ztjm-suite_extra_1.0.38-r1_all.ipk']), expect_ok=False, expect_log='单包化契约被破')
    ck(ok11, 'N=2 单包化护栏不退化', l11[:400])
    o12,r12,l12,ok12 = run_case(T/'c12', build_pkg('gz24'), manifest())
    ck(ok12 and '1 个 ipk' in l12 and 'https://' not in l12.split('资产:')[1].split('\n')[0], '只收纯资产名', l12[:400])

    print('--- 场景 13：gzip 头但 tar 无三件套（6.18 apk v2 段）→ 明确判红 ---', flush=True)
    o13,r13,l13,ok13 = run_case(T/'c13', build_pkg('apk_v2'), manifest(), expect_ok=False, expect_log='很可能拉到 6.18 的 apk v2 段')
    ck(ok13 and '5.4 只接 ipk' in l13 and '[ztjm-unpack] diag: size=' in l13,
       'R346 硬隔离不静默放行 apk v2 段（坏串包仍判红）', l13[-700:])

    print('--- 场景 14：24.10 ipk 的 control 段缺 Architecture: all → 判红 ---', flush=True)
    o14,r14,l14,ok14 = run_case(T/'c14', build_pkg('gz24_arch'), manifest(), expect_ok=False, expect_log='Architecture: all')
    ck(ok14 and 'noarch 口径被破坏' in l14, '控制元数据自洽项硬断言', l14[-600:])

    print('--- 场景 15：6.18 apk v3 ADB 容器 → 判红 ---', flush=True)
    o15,r15,l15,ok15 = run_case(T/'c15', build_pkg('adb_v3'), manifest(), expect_ok=False, expect_log='ADBd')
    ck(ok15, 'ADBd 形态被拦且原因明确', l15[-600:])

    print('--- 场景 16：清单 sha256 与包体不符 → 判红 ---', flush=True)
    m16 = manifest(); m16['assets']['ipk']['ztjm-suite']['sha256'] = '0'*64; m16['_badsha'] = '0'*64
    o16,r16,l16,ok16 = run_case(T/'c16', build_pkg('gz24'), m16, expect_ok=False, expect_log='sha256 与清单不符')
    ck(ok16 and 'CDN 给错内容/清单与产物不同步' in l16, 'sha 不符判红且给出可能原因', l16[-500:])

    print('--- 场景 17-19：formats 内核/包管理器/magic_actual 错配 → 判红 ---', flush=True)
    for k,fmt,exp in [(17,{'kernel_series':'6.18'},'!= 5.4'), (18,{'package_manager':'apk'},'!= opkg'),
                      (19,{'magic_actual':'apk:gzip-tar-segments(v2)'},'不是 ipk 双容器之一')]:
        o,r,l,ok = run_case(T/('c%d'%k), build_pkg('gz24'), manifest(fmt=fmt), expect_ok=False, expect_log=exp)
        ck(ok and 'R336 双内核格式硬隔离' in l, 'formats 错配 %s 判红' % list(fmt)[0], l[-500:])

print('\nRESULT: ' + ('PASS (%d checks)' % total if not fail else 'FAIL ' + str(fail)), flush=True)
sys.exit(1 if fail else 0)
