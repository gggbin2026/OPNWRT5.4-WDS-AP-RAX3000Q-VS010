#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R83 · 下载页生成器自检：6 个分固件包 / 单机单用途 / 缺产物 / 空产物 / 同日两批次。"""
import pathlib, subprocess, tempfile, json, sys, hashlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
GEN = ROOT / 'scripts/make-download-page.py'
META = ROOT / 'scripts/make-build-meta.py'
REPO = 'gggbin2026/gggbin2026-vs010-rax3000q-6.18'
TAG = 'fw-6.18NSS-46299000000-split'
STAMP = '20261129-081049'
PACKAGES = [('vs010','wds'), ('vs010','ap'), ('rax3000q','wds'), ('rax3000q','ap'),
            ('mr3000d-ci','wds'), ('mr3000d-ci','ap')]

def names(stamp=STAMP):
    out = {}
    for d, p in PACKAGES:
        tag = ('VS010' if d == 'vs010' else 'MR3000DCI' if d == 'mr3000d-ci' else 'RAX3000Q')
        pu = 'WDS' if p == 'wds' else 'AP'
        pre = f'Nwrt-{tag}-{pu}-UBNT-6.18NSS-{stamp}-squashfs-nand-'
        out[(d,p)] = [pre + 'factory.ubi', pre + 'sysupgrade.bin']
    return out

F = [n for v in names().values() for n in v]
fail = []; total = 0

def run(root, files, pkgs, logs=True):
    out = root / 'out'; lg = root / 'logs'; rel = root / 'release'
    for q in (out, lg, rel): q.mkdir(parents=True, exist_ok=True)
    for i, n in enumerate(files):
        (out / n).write_bytes(b'FAKE-FW-' + bytes([48+i]) + b'x' * (900+i))
    for d, p in pkgs:
        subprocess.run([sys.executable, str(META), str(out), d, p, '6.18.64',
                        'flyfish-6.18-nss', 'abcdef1234567890', STAMP],
                       check=True, capture_output=True, text=True)
        if logs:
            (lg / f'build-{d}-{p}.log').write_text(
                f'[compile] 机型 {d} 用途 {p}\n[compile] 首轮成功\nRESULT: PASS\n' +
                ''.join(f'line {i}\n' for i in range(40)), encoding='utf-8')
    subprocess.run([sys.executable, str(GEN), '--out-dir', str(out), '--logs-dir', str(lg),
                    '--release-dir', str(rel), '--repo', REPO, '--run-id', '46299000000',
                    '--tag', TAG, '--baseline', 'flyfish-6.18-nss', '--mode', 'both',
                    '--build-stamp', STAMP, '--build-time', '2026-11-29 08:10:49 CST'],
                   check=True, capture_output=True, text=True)
    return rel

def ck(cond, msg, extra=''):
    global total
    total += 1
    if not cond: fail.append(msg)
    print(('  OK   ' if cond else '  FAIL ') + msg + ((' | ' + extra) if (extra and not cond) else ''), flush=True)

def links(rel):
    h = (rel / '固件下载页.html').read_text(encoding='utf-8')
    m = (rel / 'release-body.md').read_text(encoding='utf-8')
    return h, m, h.count('/releases/download/' + TAG + '/Nwrt-'), m.count('/releases/download/' + TAG + '/Nwrt-')

with tempfile.TemporaryDirectory(prefix='nwrt-dp-') as td:
    # ① 全量：4 包 / 8 文件 / 4 日志
    rel = run(pathlib.Path(td)/'a', F, PACKAGES)
    h, m, nh, nm = links(rel)
    print('--- 场景 1：6 个分固件包（both 一次三机型） ---', flush=True)
    ck(nh == 12 and nm == 12, 'HTML / Release 各 12 个固件直链（6 包 × 2 格式）')
    ck(h.count('<div class="card">') == 6, '页面恰好 6 张卡（按包，不按机型）')
    for d,p in PACKAGES:
        ck(('VS010' if d=='vs010' else 'MR3000DCI' if d=='mr3000d-ci' else 'RAX3000Q') in h and ('WDS 网桥' if p=='wds' else 'AP') in h,
           f'卡片含 {d}/{p} 标识')
    ck('本次产出 6 个包' in h and '单包双模式' not in h and '最多 3 机型' in h, '按本次产出显示，无旧单包说法')
    ck('AP⇄WDS 模式切换已删除' in h and 'WDS 主/客切换保留' in h or 'WDS 主' in h,
       '模式切换删除 / 主客保留说明在位')
    ck('UBOOT / TTL 首次刷机' in h and '系统内升级' in h, '两种格式都标注')
    l = (rel/'固件构建日志.txt').read_text(encoding='utf-8')
    ck(l.count('## 机型 ') == 6, '6 份日志全文合并（按 机型+用途 分块）')
    ck(l.count('line 39') == 6, '6 份日志全文都在（不是只留摘要，也不是互相覆盖）')
    ck('本次产出 6 个' in l and '日志片段: 6 份' in l, '合并日志头部写清本次产出 6 包 / 6 日志')
    s = (rel/'sha256sums-all.txt').read_text(encoding='utf-8').splitlines()
    ck(len(s) == len(F)+1, '校验和覆盖 12 个固件 + 合并日志')
    ck(all(hashlib.sha256((rel/n).read_bytes()).hexdigest() in '\n'.join(s) for n in F),
       '校验和逐字节正确')
    js = json.loads((rel/'download-summary.json').read_text(encoding='utf-8'))
    ck(js['firmware_count'] == 12 and js['log_count'] == 6 and js['package_count'] == 6,
       '机器可读汇总：12 文件 / 6 日志 / 6 包')
    ck(sorted((x['device'],x['profile']) for x in js['packages']) == sorted(PACKAGES),
       '汇总里 6 个 (机型, 用途) 键齐全')
    ck(len(list(rel.parent.joinpath('out').glob('meta-*.json'))) == 6, '6 份 meta 各自带 profile 不撞名')
    ck((rel/'step-summary.md').is_file() and (rel/'固件下载页.html').stat().st_size > 5000,
       'Step Summary 与离线 HTML 就位')
    ck(h.count('<html') == 1 and '</html>' in h, 'HTML 结构闭合')

    # ② 单跑 vs010/wds
    one = names()[('vs010','wds')]
    rel2 = run(pathlib.Path(td)/'b', one, [('vs010','wds')])
    h2, m2, n2, _ = links(rel2)
    print('--- 场景 2：单机单用途 ---', flush=True)
    ck(n2 == 2, '单机单用途只出 2 个直链')
    ck(h2.count('<div class="card">') == 6, '6 张卡仍在（缺的 5 包如实标未产出，不造假链接）')
    ck('本次未产出该格式' in h2, '缺包如实标注')
    ck('## 机型 ' in (rel2/'固件构建日志.txt').read_text(encoding='utf-8') and
       (rel2/'固件构建日志.txt').read_text(encoding='utf-8').count('## 机型 ') == 1,
       '只合并实际跑的 1 份日志')

    # ③ 某包缺 factory
    fs3 = [n for k,v in names().items() for n in v if not (k == ('rax3000q','ap') and n.endswith('factory.ubi'))]
    rel3 = run(pathlib.Path(td)/'c', fs3, PACKAGES)
    h3, m3, n3, _ = links(rel3)
    print('--- 场景 3：某包缺 factory ---', flush=True)
    ck(n3 == 11, '只给真实存在的 11 个直链')
    ck('本次未产出该格式' in h3 and '不提供假链接' in h3, '缺产物如实标注、不指向空气')

    # ④ 空产物
    rel4 = run(pathlib.Path(td)/'d', [], [])
    h4 = (rel4/'固件下载页.html').read_text(encoding='utf-8')
    print('--- 场景 4：空产物负向 ---', flush=True)
    ck('没有发现任何固件产物' in h4, '空产物如实提示')
    ck((rel4/'固件构建日志.txt').is_file(), '空产物也生成合并日志（不抛异常）')

# ⑤ 同日两批次
with tempfile.TemporaryDirectory(prefix='nwrt-dp-b-') as td:
    print('--- 场景 5：同日两批次区分 ---', flush=True)
    TAG2 = 'fw-6.18NSS-46299000001-split'
    def build2(root, stamp, hum, tag):
        out = root/'out'; lg = root/'logs'; rel = root/'release'
        for q in (out,lg,rel): q.mkdir(parents=True, exist_ok=True)
        for i,n in enumerate(names(stamp)):
            pass
        allf = [x for v in names(stamp).values() for x in v]
        for i,n in enumerate(allf):
            (out/n).write_bytes(b'FAKE-FW-' + bytes([48+i]) + b'x'*900)
        for d,p in PACKAGES:
            subprocess.run([sys.executable, str(META), str(out), d, p, '6.18.64',
                            'flyfish-6.18-nss', 'abcdef1234567890', stamp],
                           check=True, capture_output=True, text=True)
            (lg/f'build-{d}-{p}.log').write_text(f'[compile] {d}/{p} 成功\nRESULT: PASS\n', encoding='utf-8')
        subprocess.run([sys.executable, str(GEN), '--out-dir', str(out), '--logs-dir', str(lg),
                        '--release-dir', str(rel), '--repo', REPO, '--run-id', tag.split('-')[2],
                        '--tag', tag, '--baseline', 'flyfish-6.18-nss', '--mode', 'both',
                        '--build-stamp', stamp, '--build-time', hum],
                       check=True, capture_output=True, text=True)
        return rel
    r1 = build2(pathlib.Path(td)/'b1', '20261130-081049', '2026-11-30 08:10:49 CST', TAG)
    r2 = build2(pathlib.Path(td)/'b2', '20261130-143022', '2026-11-30 14:30:22 CST', TAG2)
    h1 = (r1/'固件下载页.html').read_text(encoding='utf-8')
    h2 = (r2/'固件下载页.html').read_text(encoding='utf-8')
    b1 = (r1/'release-body.md').read_text(encoding='utf-8')
    s1 = json.loads((r1/'download-summary.json').read_text(encoding='utf-8'))
    s2 = json.loads((r2/'download-summary.json').read_text(encoding='utf-8'))
    ck('20261130-081049' in h1 and '20261130-143022' not in h1, '批次 A 页面只显示自己的戳')
    ck('20261130-143022' in h2 and '20261130-081049' not in h2, '批次 B 页面只显示自己的戳')
    ck(s1['build_stamp'] == '20261130-081049' and s2['build_stamp'] == '20261130-143022',
       'download-summary.json 两批戳不同')
    ck('构建批次' in b1 and '20261130-081049' in b1, 'Release 正文带批次')
    ck(h1.count('<div class="card">') == 6 and h2.count('<div class="card">') == 6, '两批都是 6 张卡')
    ck('6 份合并成 1 份' in h1 or '日志片段: 6 份' in h1, '同日两批都是 6 份日志合并')

# ⑥ 场景 6（R75 · #24 回归）：download-artifact 0 匹配 → out-all 不存在，
#    生成器必须自己建目录、生成空页面并 RC=0，绝不抛 FileNotFoundError
with tempfile.TemporaryDirectory(prefix='nwrt-dp-c-') as td:
    print('--- 场景 6：out-all 目录不存在（#24 根因回归）---', flush=True)
    root = pathlib.Path(td); rel = root/'release'
    r = subprocess.run([sys.executable, str(GEN),
                        '--out-dir', str(root/'missing-out'), '--logs-dir', str(root/'missing-logs'),
                        '--release-dir', str(rel), '--repo', REPO, '--run-id', '46840759176',
                        '--tag', TAG, '--baseline', 'flyfish-6.18-nss', '--mode', 'both'],
                       capture_output=True, text=True)
    ck(r.returncode == 0, 'out-all 不存在时生成器 RC=0（不再 FileNotFoundError）',
       r.stderr[-200:])
    ck('FileNotFoundError' not in r.stderr, 'stderr 没有 FileNotFoundError')
    h6 = (rel/'固件下载页.html').read_text(encoding='utf-8') if (rel/'固件下载页.html').is_file() else ''
    ck('没有发现任何固件产物' in h6, '空目录也如实生成空页面')
    ck((rel/'固件构建日志.txt').is_file(), '空目录也生成合并日志')

import json
# ── 场景 7（R82）：新增 MR3000D-CI 机型的两包能被识别并自动补卡 ──
def scene7():
    td = pathlib.Path(tempfile.mkdtemp(prefix='nwrt-r82-'))
    fs = []
    for p in ('wds','ap'):
        pu = 'WDS' if p == 'wds' else 'AP'
        pre = f'Nwrt-MR3000DCI-{pu}-UBNT-6.18NSS-{STAMP}-squashfs-nand-'
        fs += [pre + 'factory.ubi', pre + 'sysupgrade.bin']
    rel = run(td, fs, [('mr3000d-ci','wds'), ('mr3000d-ci','ap')])
    h = (rel/'固件下载页.html').read_text(encoding='utf-8')
    ck('MR3000D-CI' in h, '场景7：第三机型名出现在下载页')
    ck(h.count('<div class="card">') == 6, '场景7：6 张卡（缺 4 包如实标未产出）')
    lg = (rel/'固件构建日志.txt').read_text(encoding='utf-8')
    ck('mr3000d-ci' in lg and lg.count('## 机型 ') == 2, '场景7：2 份日志正确归属第三机型')
    js = json.loads((rel/'download-summary.json').read_text(encoding='utf-8'))
    ck(js['firmware_count'] == 4 and js['log_count'] == 2, '场景7：汇总 4 文件 / 2 日志')
    ck(js['package_count'] == 2, '场景7：汇总 2 个包')

if '--r82' in sys.argv:
    print('--- 场景 7：只单独跑 MR3000D-CI 两包（6 卡，缺 4 如实标注） ---', flush=True)
    scene7()
print('\nRESULT: ' + ('PASS (%d checks)' % total if not fail else 'FAIL ' + str(fail)), flush=True)
sys.exit(1 if fail else 0)
