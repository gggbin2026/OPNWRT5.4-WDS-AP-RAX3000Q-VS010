#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R249 · 主题包「拉最新 / 防混存」自检桩（本地 HTTP 桩，零联网）。

复现主题仓发版后的 CDN 缓存窗口：
  /releases/latest/download/latest-release.json 仍给旧 tag 清单，
  而 API /releases/latest 或 releases.atom 已指向新 tag。
旧清单的 tag / 资产名 / sha256 完全自洽，旧口径（清单优先、不交叉校验、
files/ 覆盖式解包）会「编译绿灯但装老包」，甚至新旧文件混存。

R249 修法在 fetch-ztjm-clean.sh：
  · 权威 tag = API /releases/latest（限流时退 releases.atom）
  · 清单 tag 与权威 tag 硬比对，不等即判红并点名 CDN 缓存老清单
  · 资产名必须含权威版本串
  · 下载优先用 API 具体 tag 的 browser_download_url
  · 解包前清空 files/，杜绝旧版残留文件与新版混存
本桩 5 个场景全部实跑 shell 脚本，不靠静态 grep。
"""
import pathlib, subprocess, tempfile, json, sys, io, os, tarfile, gzip, hashlib
import http.server, threading, functools

ROOT = pathlib.Path(__file__).resolve().parent.parent
FETCH = ROOT / 'tools/fetch-ztjm-clean.sh'
KEY = ['www/luci-static/ztjm/css/cascade.css', 'www/luci-static/ztjm/js/ztjm.js',
       'etc/config/ztjm', 'www/cgi-bin/ztjm-data', 'usr/sbin/ztjm-role',
       'usr/lib/rpcd/acl.d/ztjm.json', 'etc/uci-defaults/30_ztjm-role',
       'etc/uci-defaults/31_ztjm-plugin-policy', 'www/cgi-bin/ztjm-entry',
       'etc/uci-defaults/34_ztjm-entry-guard',
       'etc/hotplug.d/iface/99-ztjm-lan-fallback']
GZ_MAGIC = 'ipk:gzip-tar(24.10 opkg)'
AR_MAGIC = 'ar:!<arch>+debian-binary+control.tar.gz+data.tar.gz'

total = 0
fail = []
def ck(cond, msg, extra=''):
    global total
    total += 1
    if not cond: fail.append(msg)
    print(('  ✅ ' if cond else '  ❌ ') + msg + ((' | ' + str(extra)[:300]) if (extra and not cond) else ''), flush=True)

def raw_tar(files):
    bio = io.BytesIO()
    with tarfile.open(fileobj=bio, mode='w') as t:
        for p, b in files:
            ti = tarfile.TarInfo(p); ti.size = len(b); ti.mode = 0o644
            t.addfile(ti, io.BytesIO(b))
    return bio.getvalue()

def data_tar():
    bio = io.BytesIO()
    with tarfile.open(fileobj=bio, mode='w') as t:
        for p in KEY + ['etc/init.d/ztjm-role', 'www/luci-static/ztjm/ap.htm']:
            b = (os.urandom(60000) if p=='etc/config/ztjm' else b'#!/bin/sh\n# ' + p.encode() + b'\n')
            ti = tarfile.TarInfo('./' + p); ti.size = len(b); ti.mode = 0o755
            t.addfile(ti, io.BytesIO(b))
    return gzip.compress(bio.getvalue())

def build_pkg(version='1.0.48'):
    ctl = gzip.compress(raw_tar([('./control',
        ('Package: ztjm-suite\nVersion: %s\nArchitecture: all\nDescription: ZTJM suite\n' % version).encode())]))
    return gzip.compress(raw_tar([('./debian-binary', b'2.0\n'),
                                  ('./data.tar.gz', data_tar()),
                                  ('./control.tar.gz', ctl)]), mtime=0)

def manifest(tag='v1.0.48', name='ztjm-suite_1.0.48-r1_all.ipk', sha='', bad_sha=False):
    d = {'tag': tag, 'version': tag[1:], 'run_number': 1100, 'single_package': True,
         'recommended': 'ztjm-suite',
         'formats': {'ipk': {'label':'5.4-ipk','kernel_series':'5.4','package_manager':'opkg',
                             'expected_magic':AR_MAGIC,'magic_actual':GZ_MAGIC,
                             'magic_allowed':[AR_MAGIC,GZ_MAGIC],'architecture':'all'},
                     'apk': {'kernel_series':'6.18','package_manager':'apk'}},
         'assets': {'ipk': {'ztjm-suite': {'name': name, 'sha256': sha or '0'*64, 'size': 0,
                       'latest_url':'https://github.com/gggbin2026/AP-WDS-ZTJM/releases/latest/download/'+name}}},
         'signing': {'algo':'RSA-SHA256','pubkey':'ztjm-release.pub'}}
    return d

# R423 桩稳定性（实证）：fetch-ztjm-clean.sh 用固定 /tmp/ztjm-manifest.json 等
#   作中间文件；同一机多轮复核若上一轮异常退出留下旧内容，下轮首个用例会串档
#   （实测 10 次里 9~10 次假阳性 FAIL）。每个用例前清固定中间文件 + finally
#   join 主服务线程，消除「偶发 1 项 FAIL / 复核级联判红」假阳性（清残留后 10/10 PASS）。
class Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *a): pass
    def do_GET(self):
        REQUESTS.append((self.path, dict(self.headers)))
        return super().do_GET()
REQUESTS = []

TMP_MID = ['/tmp/ztjm-manifest.json', '/tmp/ztjm-api.json', '/tmp/ztjm-auth-tag',
           '/tmp/ztjm-want-sha256', '/tmp/ztjm-landed-check.log']
def clean_tmp():
    for f in TMP_MID:
        try: pathlib.Path(f).unlink()
        except FileNotFoundError: pass

def run_case(root, *, atom_tag=None, man=None, name=None, pkg=None, stale_files=(), bad_sha=False,
             api=None, allow=False, version='1.0.48'):
    """起本地主题仓桩，实跑 fetch-ztjm-clean.sh，返回 (workspace, returncode, log)。"""
    srv, out = root/'srv', root/'ws'
    clean_tmp()
    REQUESTS.clear()
    tag = (man or manifest())['tag']
    nm = name or (man or manifest())['assets']['ipk']['ztjm-suite']['name']
    (srv/'releases/latest/download').mkdir(parents=True, exist_ok=True)
    (srv/'releases/download'/tag).mkdir(parents=True, exist_ok=True)
    (out/'openwrt/files/www/luci-static/ztjm').mkdir(parents=True, exist_ok=True)
    p = pkg if pkg is not None else build_pkg(version)
    (srv/'releases/download'/tag/nm).write_bytes(p)
    m = man or manifest()
    m['assets']['ipk']['ztjm-suite']['name'] = nm
    m['assets']['ipk']['ztjm-suite']['sha256'] = '0'*64 if bad_sha else hashlib.sha256(p).hexdigest()
    m['assets']['ipk']['ztjm-suite']['size'] = len(p)
    (srv/'releases/latest/download/latest-release.json').write_text(json.dumps(m, ensure_ascii=False, indent=2),'utf8')
    # 具体 tag 清单（供 API/atom 都不可达时的自洽形态）
    (srv/'releases/download'/tag/'latest-release.json').write_text(json.dumps(m, ensure_ascii=False, indent=2),'utf8')
    if atom_tag:
        (srv/'releases.atom').write_text(
            '<?xml version="1.0"?><feed><entry><title>%s</title></entry></feed>' % atom_tag,'utf8')
    for f in stale_files:
        q = out/'openwrt/files'/f; q.parent.mkdir(parents=True, exist_ok=True); q.write_text('OLD-VERSION-ONLY\n','utf8')
    httpd = http.server.ThreadingHTTPServer(('127.0.0.1',0), functools.partial(Quiet,directory=str(srv)))
    th = threading.Thread(target=httpd.serve_forever,daemon=True); th.start()
    try:
        port = httpd.server_address[1]
        env = {**os.environ, 'GITHUB_WORKSPACE':str(out), 'ZTJM_REPO':'http://127.0.0.1:%d'%port}
        if allow: env['ZTJM_ALLOW_UNAUTH'] = '1'
        if api is not None:
            # R250：桩内模拟 API /releases/latest（含具体 tag 的 assets 直链）
            obj = {'tag_name': api.get('tag_name','v1.0.48'),
                   'assets': [{'name': n,
                               'browser_download_url': 'http://127.0.0.1:%d/releases/download/%s/%s'
                                                        % (port, api.get('tag_name','v1.0.48'), n)}
                              for n in api.get('assets', [])]}
            (srv/'api-latest.json').write_text(json.dumps(obj,ensure_ascii=False,indent=2),'utf8')
            env['ZTJM_API_URL'] = 'http://127.0.0.1:%d/api-latest.json' % port
        r = subprocess.run(['sh',str(FETCH)], env=env,
            capture_output=True,text=True,timeout=120)
    finally:
        httpd.shutdown(); httpd.server_close(); th.join(timeout=5)
    (out/'http-requests.json').write_text(json.dumps(REQUESTS,ensure_ascii=False,indent=1),'utf8')
    return out, r.returncode, r.stdout+r.stderr

print('--- 1. 缓存老清单负例（主题仓已发 v1.0.49，CDN 仍给 v1.0.48 自洽清单）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c1', atom_tag='v1.0.49', man=manifest())
    ck(rc == 1, '旧清单自洽但权威 latest 更新 → 判红 exit=1', log[-500:])
    ck('CDN 缓存了老清单' in log and '禁止用老包编译' in log,
       '明确点名 CDN 缓存老清单，不静默用旧包', log[-500:])
    ck('权威 latest: v1.0.49' in log, 'atom 权威 tag 被读到', log[:400])

print('--- 2. 一致正例（权威 = 清单 = v1.0.48）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c2', atom_tag='v1.0.48', man=manifest())
    ck(rc == 0, '版本一致 → exit=0', log[-600:])
    ck('R249 版本交叉校验' in log and '资产版本=1.0.48' in log, '交叉校验留痕', log[:600])
    stamp = (out/'openwrt/files/etc/ztjm-pkgs-release').read_text('utf8')
    ck('ZTJM_TAG=v1.0.48' in stamp and 'ZTJM_AUTH_TAG=v1.0.48' in stamp and 'ZTJM_AUTH_SOURCE=atom' in stamp,
       '版本戳写明清单 tag / 权威 tag / 权威来源', stamp)
    ck('::notice::[ztjm] 装机主题包 = v1.0.48' in log, 'CI notice 可直接核验收装机版本', log[-600:])
    ck(all((out/'openwrt/files'/p).is_file() for p in KEY), '11 项关键件齐（改动未退化解包链）')

print('--- 3. 资产版本串档负例 ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c3', atom_tag='v1.0.48',
                            man=manifest(name='ztjm-suite_1.0.47-r1_all.ipk'))
    ck(rc == 1 and '资产名不含权威版本 1.0.48' in log,
       '清单 tag 对但资产是旧版 → 判红', log[-500:])

print('--- 4. 防新旧混存（解包前清空 files/）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c4', atom_tag='v1.0.48', man=manifest(),
                            stale_files=['www/luci-static/ztjm/old-only.htm','etc/config/old-only.cfg'])
    ck(rc == 0, '带旧版残留文件时仍能正常编译', log[-500:])
    ck(not (out/'openwrt/files/www/luci-static/ztjm/old-only.htm').exists()
       and not (out/'openwrt/files/etc/config/old-only.cfg').exists(),
       '旧包独有文件已随 files/ 清空消失，不混存')
    ck((out/'openwrt/files/etc/config/ztjm').is_file(), '新版文件正常落地')

print('--- 5. sha 不符仍判红（R336 强校验未退化）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c5', atom_tag='v1.0.48', man=manifest(), bad_sha=True)
    ck(rc == 1 and 'sha256 与清单不符' in log, '包体 sha 与清单不符 → 判红', log[-500:])


print('--- 6. R250 严格模式：权威 API 与 atom 都不可达 → 拒编 ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c6', man=manifest())
    ck(rc == 1 and 'R250 严格最新口径' in log and '拒绝编译' in log,
       '无法证明清单是最新 → 直接判红，不静默按缓存清单编译', log[-500:])
    ck('ZTJM_ALLOW_UNAUTH=1' in log, '错误信息给出唯一显式放行方式', log[-400:])

print('--- 7. R250 显式离线放行（必须留痕、版本戳标非严格）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c7', man=manifest(), allow=True)
    ck(rc == 0, 'ZTJM_ALLOW_UNAUTH=1 显式放行 → exit=0', log[-500:])
    ck('显式放行' in log and '不保证是最新' in log, '放行有 ::warning:: 明确留痕')
    ck('ZTJM_STRICT_LATEST=0' in (out/'openwrt/files/etc/ztjm-pkgs-release').read_text('utf8'),
       '版本戳标记本次非严格模式')

print('--- 8. R250 API 权威路径（assets 列表 + 具体 tag 直链）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    nm = 'ztjm-suite_1.0.48-r1_all.ipk'
    out, rc, log = run_case(pathlib.Path(td)/'c8', man=manifest(),
                            api={'tag_name':'v1.0.48','assets':[nm]})
    ck(rc == 0, 'API 权威路径 → exit=0', log[-700:])
    ck('用 API 具体 tag 资产直链' in log and 'R250 资产归属权威 tag' in log,
       '走具体 tag 直链且资产归属校验通过', log[:900])
    stamp = (out/'openwrt/files/etc/ztjm-pkgs-release').read_text('utf8')
    ck('ZTJM_AUTH_SOURCE=api' in stamp and 'ZTJM_STRICT_LATEST=1' in stamp,
       '版本戳写明权威来源=api / 严格模式开', stamp)

print('--- 9. R250 资产不在权威 tag 的 API assets 列表 → 拒编 ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c9', man=manifest(),
                            api={'tag_name':'v1.0.48','assets':['other_1.0.48-r1_all.ipk']})
    ck(rc == 1 and 'R250 资产不在权威 tag 的 Release 资产列表内' in log,
       '清单 tag 对但资产错档 → 判红', log[-600:])

print('--- 10. R250 包内 control Version 是老版本 → 拒编（不依赖清单/CDN）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c10', atom_tag='v1.0.48', man=manifest(), version='1.0.47')
    ck(rc == 1 and '包内 control Version=1.0.47' in log and '串档为老包' in log,
       '清单与包体一起缓存成老包，仍被包内真值拦下', log[-600:])


print('--- 11. B① 清单拉取：no-cache 头 + 时间戳 + 每次覆盖写 ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c11', atom_tag='v1.0.48', man=manifest())
    ck(rc == 0, 'B① 场景正常编译', log[-500:])
    reqs = json.loads((out/'http-requests.json').read_text('utf8'))
    mani = [(path, h) for path, h in reqs if 'latest/download/latest-release.json' in path]
    ck(len(mani) >= 1 and '?ts=' in mani[0][0],
       '清单 URL 带时间戳 query（绕 CDN 缓存）', str([x[0] for x in reqs])[:300])
    ck(any(h.get('Cache-Control') == 'no-cache' for _, h in mani),
       '清单请求带 Cache-Control: no-cache 头', str(mani[0][1])[:250] if mani else '')
    ck('rm -f /tmp/ztjm-manifest.json' in FETCH.read_text('utf8'),
       '每次显式覆盖写：拉清单前先删旧文件，不残留被 CJ 逻辑读走')

print('--- 12. B②③：解前清空 + 解后 sha256sum -c 留痕 / 零 actions/cache ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r249-') as td:
    out, rc, log = run_case(pathlib.Path(td)/'c12', atom_tag='v1.0.48', man=manifest(),
                            stale_files=['www/luci-static/ztjm/old-only.htm'])
    ck(rc == 0 and '解后 sha256sum -c:' in log and '0 失败' in log,
       '解包后逐文件 sha256sum -c 通过并留痕', log[-600:])
    ck(not (out/'openwrt/files/www/luci-static/ztjm/old-only.htm').exists(),
       '解包前清空目录生效（旧独有文件不残留）')
    landed = (out/'openwrt/files/etc/ztjm-pkgs-release').read_text('utf8')
    ck('ZTJM_STRICT_LATEST=1' in landed, '版本戳仍标严格模式（B 三处未破坏 R250 硬保证）')
    wf = ROOT/'.github/workflows/build.yml'
    ck('actions/cache' not in wf.read_text('utf8') and 'restore-keys' not in wf.read_text('utf8'),
       'B② 本仓 build.yml 零 actions/cache（直接不缓存那几 MB 包）')
    ck('mktemp -d /tmp/ztjm' in FETCH.read_text('utf8') and 'trap' in FETCH.read_text('utf8'),
       'B② 包体每次 mktemp 新目录 + trap 清理，跨 run 不复用')

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
