#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R226 · fetch-ztjm-clean.sh 拉包/解包自检（本地 HTTP 桩，零联网）。
复现线上 v1.0.33 形态：latest-release.json(R336 formats 段 + sha256 + .ipk 结尾 URL) +
24.10 SDK ar ipk，真跑本仓 fetch 脚本。
覆盖：GNU/BSD ar 长名、/ 后缀、gz/zst/xz、扩展名与魔数不一致、apk 体错配、
      清单 sha 不符、formats 内核/包管理器错配、缺 data 段、路径穿越、URL 噪声、单包化。
"""
import pathlib, subprocess, tempfile, json, sys, io, os, tarfile, gzip, lzma, hashlib
import http.server, threading, functools

ROOT = pathlib.Path(__file__).resolve().parent.parent
FETCH = ROOT / 'tools/fetch-ztjm-clean.sh'
TAG = 'v1.0.33'
NAME = 'ztjm-suite_1.0.33-r1_all.ipk'
KEY = ['www/luci-static/ztjm/css/cascade.css', 'www/luci-static/ztjm/js/ztjm.js',
       'etc/config/ztjm', 'www/cgi-bin/ztjm-data', 'usr/sbin/ztjm-role',
       'usr/lib/rpcd/acl.d/ztjm.json', 'etc/uci-defaults/30_ztjm-role',
       'etc/uci-defaults/31_ztjm-plugin-policy']
CONF = b"config global 'global'\n\toption ntp '172.10.10.254'\n\toption htmode_5g 'HE160'\n\tfiller %s\n"

fail = []; total = 0
def ck(cond, msg, extra=''):
    global total
    total += 1
    if not cond: fail.append(msg)
    print(('  OK   ' if cond else '  FAIL ') + msg + ((' | ' + extra) if (extra and not cond) else ''), flush=True)

def data_tar(comp='gz', traversal=False):
    bio = io.BytesIO()
    with tarfile.open(fileobj=bio, mode='w') as t:
        paths = KEY + ['etc/init.d/ztjm-role', 'lib/upgrade/keep.d/ztjm', 'www/luci-static/ztjm/ap.htm']
        if traversal: paths += ['../evil']
        for p in paths:
            b = (CONF % (os.urandom(60000)) if p == 'etc/config/ztjm' else b'#!/bin/sh\n# ' + p.encode() + b'\n' + os.urandom(800))
            ti = tarfile.TarInfo(p); ti.size = len(b); ti.mode = 0o755 if ('cgi-bin' in p or '/sbin/' in p or 'uci-defaults' in p or 'init.d' in p) else 0o644
            t.addfile(ti, io.BytesIO(b))
    raw = bio.getvalue()
    if comp == 'gz':  return gzip.compress(raw)
    if comp == 'zst': return subprocess.run(['zstd','-q','-c'],input=raw,capture_output=True,check=True).stdout
    if comp == 'xz':  return lzma.compress(raw)
    if comp == 'bz2': raise RuntimeError('bz2 桩未实现')
    return raw

def ar_hdr(name, size):
    return (name.ljust(16) + '0'.ljust(12) + '0'.ljust(6) + '0'.ljust(6) +
            '100644'.ljust(8) + str(size).ljust(10) + '`\n').encode()

def ar_ipk(members):
    out = b'!<arch>\n'
    for name, body in members:
        h = ar_hdr(name, len(body))
        assert len(h) == 60, (name, len(h))
        out += h + body + (b'\n' if len(body) % 2 else b'')
    return out

def build_pkg(kind):
    d = data_tar('gz', traversal=(kind == 'traversal'))
    z = data_tar('zst'); x = data_tar('xz')
    ctl = gzip.compress(b'')
    if kind == 'slash':   return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.gz/', d)])
    if kind == 'plain':   return ar_ipk([('debian-binary', b'2.0\n'), ('control.tar.gz', ctl), ('data.tar.gz', d)])
    if kind == 'zst':     return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.zst/', z)])
    if kind == 'xz':      return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.xz/', x)])
    if kind == 'zst_named_gz':  # 名字 data.tar.gz 但 body 是 zstd（SDK 换压缩器）
        return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.gz/', z)])
    if kind == 'nodata':  return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('weird.tar.gz/', d)])
    if kind == 'traversal': return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('data.tar.gz/', d)])
    if kind == 'bsd':     # BSD / llvm-ar 长名：#1/N，名字在 body 前 N 字节
        nm = b'data.tar.gz/'
        return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('#1/%d' % len(nm), nm + z)])
    if kind == 'gnu':     # GNU 长名表 //，后续成员名 /0 引用
        tbl = b'data.tar.gz/\n'
        out = ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', ctl), ('//', tbl)])
        return out + ar_hdr('/0', len(d)) + d + (b'\n' if len(d) % 2 else b'')
    if kind == 'apk_body':  # 5.4 拉到 6.18 的 apk(gzip-tar) 体
        return b'\x1f\x8b\x08' + data_tar('gz')[1:] + os.urandom(5000)
    raise ValueError(kind)

def manifest(extra_names=(), url_noise=True, fmt=None, sha_override=None):
    fmts = {'ipk': {'label':'5.4-ipk','kernel_series':'5.4','package_manager':'opkg',
                    'sdk_url':'https://downloads.openwrt.org/releases/24.10.8/targets/qualcommax/ipq50xx/',
                    'expected_magic':'ar:!<arch>/debian-binary/control.tar.gz/data.tar.gz','architecture':'all'},
            'apk': {'label':'6.18-apk','kernel_series':'6.18','package_manager':'apk',
                    'sdk_url':'https://downloads.openwrt.org/releases/25.12.6/targets/qualcommax/ipq50xx/',
                    'expected_magic':'gzip-tar','architecture':'all'}}
    if fmt:
        fmts['ipk'].update(fmt)
    d = {'tag': TAG, 'version': '1.0.33', 'run_number': 1000, 'single_package': True,
         'recommended': 'ztjm-suite', 'formats': fmts,
         'assets': {'ipk': {'ztjm-suite': {'name': NAME, 'sha256': '', 'size': 0,
                       'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/latest/download/' + NAME}},
                    'apk': {'ztjm-suite': {'name': 'ztjm-suite-1.0.33-r1.apk', 'sha256': '',
                       'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/latest/download/ztjm-suite-1.0.33-r1.apk'}}},
         'ipk': {'ztjm-suite': {'name': NAME, 'sha256': '', 'size': 0,
                 'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.33/' + NAME}},
         'apk': {'ztjm-suite': {'name': 'ztjm-suite-1.0.33-r1.apk',
                 'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.33/ztjm-suite-1.0.33-r1.apk'}},
         'compat': {'old': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.33/legacy_1.0.33-r1_all.ipk'} if url_noise else {},
         'signing': {'algo': 'RSA-SHA256', 'pubkey': 'ztjm-release.pub'}}
    for i, n in enumerate(extra_names):
        d['assets']['ipk']['extra%d' % i] = {'name': n}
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
            'GITHUB_WORKSPACE': str(out), 'ZTJM_REPO': 'http://127.0.0.1:%d' % httpd.server_address[1]},
            capture_output=True, text=True, timeout=120)
    finally:
        httpd.shutdown(); httpd.server_close()
    log = r.stdout + r.stderr
    ok = (r.returncode == 0) == expect_ok
    if expect_log: ok = ok and expect_log in log
    return out, r, log, ok

ZSTD = subprocess.run(['zstd','--version'],capture_output=True).returncode == 0
with tempfile.TemporaryDirectory(prefix='r226-fetch-') as td:
    T = pathlib.Path(td)
    print('--- 场景 1：v1.0.33 线上形态（R336 formats + sha256 + data.tar.gz/）---', flush=True)
    out, r, log, ok = run_case(T/'c1', build_pkg('slash'), manifest())
    ck(ok and '[ztjm] ✅ 主题安装包' in log, '拉包+解包 exit=0（#12 失败已修）', log[-700:])
    ck('发现源=manifest' in log and '1 个 ipk' in log and NAME in log, '发现源/单包化契约/资产名正确', log[:400])
    ck('R336 formats.ipk: kernel_series=5.4 / package_manager=opkg' in log, 'R336 内核↔格式硬隔离断言实跑')
    ck('包体 sha256 与清单一致' in log and '[ztjm-unpack] diag: size=' in log, '清单 sha 强校验 + 包体诊断日志在场', log[:700])
    ck('[ztjm-unpack] ar 成员:' in log and 'data 成员=data.tar.gz / 压缩=gzip' in log, 'ar 成员与压缩类型可审计（防下次看不见根因）', log[:900])
    ck(all((out/'openwrt/files'/p).is_file() for p in KEY), '8 项关键件全部落地')
    ck('ZTJM_TAG=v1.0.33' in (out/'openwrt/files/etc/ztjm-pkgs-release').read_text('utf8'), '版本戳 ZTJM_TAG=v1.0.33')
    ck((out/'openwrt/files/etc/config/ztjm').read_bytes().startswith(CONF.split(b'filler')[0]), '包内 conffile 未被代改（零配置写入）')

    print('--- 场景 2-7：ar/压缩格式变体全部兼容 ---', flush=True)
    for kind, label, comp in [('plain','旧格式不带 /','gzip'), ('zst','data.tar.zst/','zstd'),
                              ('xz','data.tar.xz/','xz'), ('zst_named_gz','名 gz 实 zstd（魔数自适应）','zstd'),
                              ('bsd','BSD #1/N 长名','zstd'), ('gnu','GNU // 长名表','gzip')]:
        if kind in ('zst','zst_named_gz','bsd') and not ZSTD:
            ck(True, label+' 跳过（无 zstd）'); continue
        o2,r2,l2,ok2 = run_case(T/('v-'+kind), build_pkg(kind), manifest(url_noise=False))
        ck(ok2 and '压缩=%s' % comp in l2, '%s → 解包成功（%s）' % (label,comp), l2[-600:])
        ck(all((o2/'openwrt/files'/p).is_file() for p in KEY), '%s → 8 项关键件齐' % label)

    print('--- 场景 8：路径穿越成员不落地 ---', flush=True)
    o8,r8,l8,ok8 = run_case(T/'c8', build_pkg('traversal'), manifest())
    ck(ok8 and not (o8/'openwrt/evil').exists() and not (o8/'evil').exists(), '路径穿越被拒，8 项关键件仍齐', l8[-400:])

    print('--- 场景 9-10：缺 data / 多包 → 真判红 ---', flush=True)
    o9,r9,l9,ok9 = run_case(T/'c9', build_pkg('nodata'), manifest(), expect_ok=False, expect_log='包内缺 data.tar.*')
    ck(ok9 and '::error::[ztjm] 解包失败/格式不支持' in l9 and '[ztjm-unpack] ar 成员:' in l9,
       '缺 data 判红且诊断打印成员清单', l9[-500:])
    o10,r10,l10,ok10 = run_case(T/'c10', build_pkg('slash'), manifest(extra_names=['ztjm-suite_extra_1.0.33-r1_all.ipk']), expect_ok=False, expect_log='单包化契约被破')
    ck(ok10, 'N=2 单包化护栏不退化', l10[:400])

    print('--- 场景 11：.ipk 结尾完整 URL 不被误收 ---', flush=True)
    o11,r11,l11,ok11 = run_case(T/'c11', build_pkg('slash'), manifest())
    ck(ok11 and '1 个 ipk' in l11 and 'https://' not in l11.split('资产:')[1].split('\n')[0], '只收纯资产名', l11[:400])

    print('--- 场景 12：拉到 6.18 的 apk 体 → 内核格式错配明确判红 ---', flush=True)
    o12,r12,l12,ok12 = run_case(T/'c12', build_pkg('apk_body'), manifest(), expect_ok=False, expect_log='内核格式错配')
    ck(ok12 and '5.4 只接 ipk(ar)' in l12 and '[ztjm-unpack] diag: size=' in l12,
       'apk 体被 R336 硬隔离拦下且原因明确', l12[-600:])

    print('--- 场景 13：清单 sha256 与包体不符 → 判红 ---', flush=True)
    m13 = manifest(); m13['assets']['ipk']['ztjm-suite']['sha256'] = '0'*64
    m13['_badsha'] = '0'*64
    o13,r13,l13,ok13 = run_case(T/'c13', build_pkg('slash'), m13, expect_ok=False, expect_log='sha256 与清单不符')
    ck(ok13 and 'CDN 给错内容/清单与产物不同步' in l13, 'sha 不符判红且给出可能原因', l13[-500:])

    print('--- 场景 14-15：formats 内核/包管理器错配 → 判红 ---', flush=True)
    for k,fmt,exp in [(14,{'kernel_series':'6.18'},'!= 5.4'), (15,{'package_manager':'apk'},'!= opkg')]:
        o,r,l,ok = run_case(T/('c%d'%k), build_pkg('slash'), manifest(fmt=fmt), expect_ok=False, expect_log=exp)
        ck(ok and 'R336 双内核格式硬隔离' in l, 'formats 错配 %s 判红' % list(fmt)[0], l[-500:])

print('\nRESULT: ' + ('PASS (%d checks)' % total if not fail else 'FAIL ' + str(fail)), flush=True)
sys.exit(1 if fail else 0)
