#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R223 · fetch-ztjm-clean.sh 拉包/解包自检（本地 HTTP 桩，零联网）。
复现线上 v1.0.32 形态：latest-release.json(schema5, 含 .ipk 结尾完整 URL) +
SDK 出的 ar ipk(成员名带 / 后缀)，真跑本仓 fetch 脚本。
场景：带/成员名、不带/旧格式、data.tar.zst、缺 data 成员、多包破契约、URL 混入不误收。
"""
import pathlib, subprocess, tempfile, json, sys, io, os, tarfile, gzip, hashlib
import http.server, threading, functools

ROOT = pathlib.Path(__file__).resolve().parent.parent
FETCH = ROOT / 'tools/fetch-ztjm-clean.sh'
TAG = 'v1.0.32'
NAME = 'ztjm-suite_1.0.32-r1_all.ipk'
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

def data_tar(zst=False):
    bio = io.BytesIO()
    with tarfile.open(fileobj=bio, mode='w') as t:
        for p in KEY + ['etc/init.d/ztjm-role', 'lib/upgrade/keep.d/ztjm', 'www/luci-static/ztjm/ap.htm']:
            b = (CONF % (os.urandom(60000)) if p == 'etc/config/ztjm' else b'#!/bin/sh\n# ' + p.encode() + b'\n' + os.urandom(800))
            # 大文件保证 ipk > 4096 B（不可压缩随机数据）
            ti = tarfile.TarInfo(p); ti.size = len(b); ti.mode = 0o755 if ('cgi-bin' in p or '/sbin/' in p or 'uci-defaults' in p or 'init.d' in p) else 0o644
            t.addfile(ti, io.BytesIO(b))
    raw = bio.getvalue()
    return gzip.compress(raw) if not zst else subprocess.run(['zstd','-q','-c'],input=raw,capture_output=True,check=True).stdout

def ar_ipk(members):
    out = b'!<arch>\n'
    for name, body in members:
        hdr = (name.ljust(16) + '0'.ljust(12) + '0'.ljust(6) + '0'.ljust(6) +
               '100644'.ljust(8) + str(len(body)).ljust(10) + '`\n').encode()
        assert len(hdr) == 60, (name, len(hdr))
        out += hdr + body + (b'\n' if len(body) % 2 else b'')
    return out

def build_pkg(kind):
    if kind == 'slash':      return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', gzip.compress(b'')), ('data.tar.gz/', data_tar())])
    if kind == 'plain':      return ar_ipk([('debian-binary', b'2.0\n'), ('control.tar.gz', gzip.compress(b'')), ('data.tar.gz', data_tar())])
    if kind == 'zst':        return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', gzip.compress(b'')), ('data.tar.zst/', data_tar(True))])
    if kind == 'nodata':     return ar_ipk([('debian-binary/', b'2.0\n'), ('control.tar.gz/', gzip.compress(b'')), ('weird.tar.gz/', data_tar())])
    raise ValueError(kind)

def manifest(extra_names=(), url_noise=True):
    d = {'tag': TAG, 'version': '1.0.32', 'run_number': 999, 'single_package': True,
         'recommended': 'ztjm-suite',
         'ipk': {'ztjm-suite': {'name': NAME, 'sha256': '', 'size': 0,
                                'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.32/' + NAME}},
         'apk': {'ztjm-suite': {'name': 'ztjm-suite-1.0.32-r1.apk',
                                'latest_url': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.32/ztjm-suite-1.0.32-r1.apk'}},
         'compat': {'old': 'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/download/v1.0.32/legacy_1.0.32-r1_all.ipk'} if url_noise else {},
         'signing': {'algo': 'RSA-SHA256', 'pubkey': 'ztjm-release.pub'}}
    for i, n in enumerate(extra_names):
        d['ipk']['extra%d' % i] = {'name': n}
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
        man['ipk']['ztjm-suite']['sha256'] = hashlib.sha256(pkg).hexdigest()
        man['ipk']['ztjm-suite']['size'] = len(pkg)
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

with tempfile.TemporaryDirectory(prefix='r223-fetch-') as td:
    T = pathlib.Path(td)
    print('--- 场景 1：v1.0.32 线上形态（ar 成员 data.tar.gz/ + schema5 清单含 .ipk 结尾 URL）---', flush=True)
    out, r, log, ok = run_case(T/'c1', build_pkg('slash'), manifest())
    ck(ok and '[ztjm] ✅ 主题安装包' in log, '拉包+解包 exit=0（CI 失败根因已修）', log[-600:])
    ck('发现源=manifest' in log and '1 个 ipk' in log and NAME in log, '发现源/单包化契约/资产名正确', log[:400])
    ck(all((out/'openwrt/files'/p).is_file() for p in KEY), '8 项关键件全部落地')
    ck((out/'openwrt/files/etc/ztjm-pkgs-release').read_text('utf8').find('ZTJM_TAG=v1.0.32') >= 0, '版本戳写入 ZTJM_TAG=v1.0.32')
    ck((out/'openwrt/files/etc/config/ztjm').read_bytes().startswith(CONF.split(b'filler')[0]), '包内 conffile 未被代改（零配置写入）')
    ck(not any(x in log for x in ('单包化契约被破', '不是 24.10 opkg ipk', '解包失败')), '无旧误判信息')

    print('--- 场景 2：旧格式（ar 成员不带 / 后缀）---', flush=True)
    out2, r2, log2, ok2 = run_case(T/'c2', build_pkg('plain'), manifest(url_noise=False))
    ck(ok2 and 'data.tar.gz)' in log2, '旧格式仍兼容', log2[-400:])

    print('--- 场景 3：data.tar.zst/（需 zstd）---', flush=True)
    if subprocess.run(['zstd','--version'],capture_output=True).returncode == 0:
        out3, r3, log3, ok3 = run_case(T/'c3', build_pkg('zst'), manifest())
        ck(ok3 and 'data.tar.zst)' in log3, 'zst 成员解包成功', log3[-400:])
    else:
        ck(True, 'zstd 不可用，场景 3 跳过（CI 已装 zstd）')

    print('--- 场景 4：缺 data 成员 → 真判红 ---', flush=True)
    out4, r4, log4, ok4 = run_case(T/'c4', build_pkg('nodata'), manifest(), expect_ok=False, expect_log='包内缺 data.tar.gz')
    ck(ok4 and '::error::[ztjm] 解包失败/格式不支持' in log4, '缺 data 成员判红且错误信息明确', log4[-400:])

    print('--- 场景 5：清单混入 2 个纯名 ipk → R218 单包化护栏仍判红 ---', flush=True)
    out5, r5, log5, ok5 = run_case(T/'c5', build_pkg('slash'), manifest(extra_names=['ztjm-suite_extra_1.0.32-r1_all.ipk']), expect_ok=False, expect_log='单包化契约被破')
    ck(ok5, 'N=2 判红（护栏不退化）', log5[:400])

    print('--- 场景 6：.ipk 结尾完整 URL 不被误收（R218 过滤仍有效）---', flush=True)
    out6, r6, log6, ok6 = run_case(T/'c6', build_pkg('slash'), manifest())
    ck(ok6 and '1 个 ipk' in log6 and 'https://' not in log6.split('资产:')[1].split('\n')[0], '只收纯资产名，URL 不混入', log6[:400])

print('\nRESULT: ' + ('PASS (%d checks)' % total if not fail else 'FAIL ' + str(fail)), flush=True)
sys.exit(1 if fail else 0)
