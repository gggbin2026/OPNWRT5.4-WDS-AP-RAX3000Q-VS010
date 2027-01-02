#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R406 · 下载页生成器自检：18 份实桩 / 9 卡 / 三处各 18 直链 / 单机型 / 缺 SYS / 空目录 / 两批戳。
采纳 6.18 仓 R406 六段式命名口径，与 make-download-page.py 的 parse() 判据同款。
R432：三处页面出厂登录口径一致（root=账号 / admin=密码）护栏。"""
import pathlib, subprocess, tempfile, json, sys, hashlib, re

ROOT = pathlib.Path(__file__).resolve().parent.parent
GEN = ROOT / 'tools/make-download-page.py'
REPO = 'gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010'
TAG = '24.10-5.4.213-202612201130'
STAMP = '202612201130'
ORDER = ['rax3000q', 'vs010', 'mr3000d-ci']
MODES = ['AP', 'W-Z', 'W-K']
VER = '5.4.213'
R406 = re.compile(r'^[a-z0-9-]+-5\.4-(AP|W-Z|W-K)-5\.4\.213-\d{12}-(UBOOT\.ubi|SYS\.bin)$')


def names(devs=ORDER, modes=MODES, kinds=('UBOOT', 'SYS'), stamp=STAMP):
    return ['%s-5.4-%s-%s-%s-%s.%s' % (d, m, VER, stamp, k, 'ubi' if k == 'UBOOT' else 'bin')
            for d in devs for m in modes for k in kinds]


F = names()
fail = []; total = 0


def ck(cond, msg, extra=''):
    global total
    total += 1
    if not cond: fail.append(msg)
    print(('  OK   ' if cond else '  FAIL ') + msg + ((' | ' + extra) if (extra and not cond) else ''), flush=True)


def run(root, files, tag=TAG, stamp=STAMP, updates=None):
    out = root / 'out'; rel = root / 'release'
    for q in (out, rel): q.mkdir(parents=True, exist_ok=True)
    for i, n in enumerate(files):
        (out / n).write_bytes(b'FAKE-FW-' + bytes([48 + i]) + b'x' * (900 + i))
    cmd = [sys.executable, str(GEN), '--out-dir', str(out), '--release-dir', str(rel),
           '--repo', REPO, '--run-id', '49438942413', '--tag', tag,
           '--build-stamp', stamp, '--build-time', '2026-12-20 11:30:00 CST',
           '--ztjm-version', 'v1.0.54']
    if updates: cmd += ['--updates', str(updates)]
    r = subprocess.run(cmd, check=True, capture_output=True, text=True)
    return rel, r


def links(rel, tag=TAG):
    h = (rel / '固件下载页.html').read_text(encoding='utf-8')
    m = (rel / 'release-body.md').read_text(encoding='utf-8')
    s = (rel / 'step-summary.md').read_text(encoding='utf-8')
    # 只数固件直链（-UBOOT.ubi / -SYS.bin）；说明页/校验和链接不算
    pat = r"/releases/download/" + re.escape(tag) + r"/[^\s\"<)]*-(?:UBOOT\.ubi|SYS\.bin)"
    return h, m, s, len(re.findall(pat, h)), len(re.findall(pat, m)), len(re.findall(pat, s))


ck(all(R406.match(n) for n in F) and len(F) == 18, '18 份实桩全部符合 R406 六段式', str(len(F)))

with tempfile.TemporaryDirectory(prefix='r406-dp-') as td:
    # ① 全量：3 机型 × 3 模式 / 18 文件 / 三处各 18 直链
    rel, r = run(pathlib.Path(td) / 'a', F)
    h, m, s, nh, nm, ns = links(rel)
    print('--- 场景 1：三机型 × 三模式全量 ---', flush=True)
    ck(nh == 18 and nm == 18 and ns == 18, 'HTML / Release 正文 / Summary 三处各 18 个可点直链',
       '%s/%s/%s' % (nh, nm, ns))
    ck(h.count('<div class="card">') == 9, '页面恰好 9 张卡（机型 × 模式）')
    ck(h.count('⬇ 下载') == 18, '18 个下载按钮')
    ck(all(('%s · ' % d) in h and ('R406 %s<' % mo) in h for d in ORDER for mo in MODES),
       '9 组机型×模式都在页面')
    ck(all(n in h for n in F), '18 个 R406 精确文件名都在页面')
    ck('UBOOT 首次刷机（UBI 卷）' in h and 'SYS 系统内升级' in h, '两种用途都标注')
    sums = (rel / 'sha256sums-all.txt').read_text(encoding='utf-8').splitlines()
    ck(len(sums) == 18 and all(hashlib.sha256((rel.parent / 'out' / n).read_bytes()).hexdigest() in '\n'.join(sums) for n in F),
       'sha 18 行逐字节正确')
    js = json.loads((rel / 'download-summary.json').read_text(encoding='utf-8'))
    ck(js['firmware_count'] == 18 and js['device_count'] == 3 and js['modes'] == MODES,
       'JSON 汇总：18 文件 / 3 机型 / 3 模式')
    ck(js['version'] == '5.4.213' and js['name_scheme'].startswith('<机型>-5.4-'),
       'JSON 版本号 5.4.213 与六段式名方案在位')
    ck(all(f['url'].startswith('https://github.com/%s/releases/download/%s/' % (REPO, TAG)) for f in js['firmware']),
       '18 条直链 URL 格式正确')
    ck(all(R406.match(f['name']) for f in js['firmware']), 'JSON firmware 名全为 R406 六段式')
    ck(r.returncode == 0, '生成器 RC=0')

    # ② 单机型单模式（2 份）
    one = names(devs=['rax3000q'], modes=['AP'])
    rel2, _ = run(pathlib.Path(td) / 'b', one)
    h2, m2, s2, n2, nm2, ns2 = links(rel2)
    print('--- 场景 2：单机型单模式 ---', flush=True)
    ck(n2 == 2 and nm2 == 2 and ns2 == 2, '三处各 2 个直链（不伪造其余机型/模式）', '%s/%s/%s' % (n2, nm2, ns2))
    ck(h2.count('<div class="card">') == 9, '9 张卡恒在（缺的如实标未产出）')
    ck('本次 Run 未产出该机型' in h2 and '不提供假链接' in h2, '缺机型如实标注')

    # ③ 缺一份 SYS
    fs3 = [n for n in F if n != 'vs010-5.4-AP-5.4.213-%s-SYS.bin' % STAMP]
    rel3, _ = run(pathlib.Path(td) / 'c', fs3)
    h3, m3, s3, n3, _, _ = links(rel3)
    print('--- 场景 3：某组缺 SYS ---', flush=True)
    ck(n3 == 17, '只给真实存在的 17 个直链')
    ck('本次未产出该格式' in h3 and '不提供假链接' in h3, '缺格式如实标注、不指向空气')

    # ④ 空目录
    rel4, r4 = run(pathlib.Path(td) / 'd', [])
    h4, m4, s4, n4, nm4, ns4 = links(rel4)
    print('--- 场景 4：空产物负向 ---', flush=True)
    ck(r4.returncode == 0 and '没有发现任何固件产物' in h4, '空产物 RC=0 且如实提示')
    ck(n4 == 0 and nm4 == 0 and ns4 == 0, '空产物零直链')

    # ⑤ 同日两批次
    print('--- 场景 5：同日两批次 ---', flush=True)
    TAG2 = '24.10-5.4.213-202612201430'
    F2 = names(stamp='202612201430')
    rel5, _ = run(pathlib.Path(td) / 'e', F2, tag=TAG2, stamp='202612201430')
    h5, m5, s5, n5, nm5, ns5 = links(rel5, TAG2)
    ck(n5 == 18 and nm5 == 18 and ns5 == 18, '批次 B 仍 18 直链', '%s/%s/%s' % (n5, nm5, ns5))
    ck('202612201430' in h5 and '202612201130' not in h5, '批次 B 页面只显示自己的戳')
    ck(json.loads((rel5 / 'download-summary.json').read_text(encoding='utf-8'))['tag'] == TAG2,
       'JSON tag 随批次变')

    # ⑧ R432 出厂登录口径消歧（root=账号 / admin=密码，三处页面一致）
    print('--- 场景 8：出厂登录口径三处一致 ---', flush=True)
    for _nm, _t in [('固件下载页.html', h), ('release-body.md', m), ('step-summary.md', s)]:
        ck('出厂登录' in _t and 'root' in _t and 'admin' in _t, '%s 写出厂登录账号/口令' % _nm)
        ck('不是账号' in _t, '%s 明确 admin 不是账号（防填反）' % _nm)
    ck('awk -F:' in h and '/etc/shadow' in h, '下载页留 TTL 只读自查命令')

    # ⑨ R433 现行速览：三处同文且言简意赅（主页/下载页两显示不堆长文）
    print('--- 场景 9：R433 现行速览三处一致且短 ---', flush=True)
    for _nm, _t in [('固件下载页.html', h), ('release-body.md', m), ('step-summary.md', s)]:
        ck('现行速览（R433）' in _t, '%s 含 R433 现行速览' % _nm)
        _line = [x for x in _t.splitlines() if '现行速览（R433）' in x]
        ck(bool(_line) and len(_line[0]) < 200, '%s 速览单行言简意赅' % _nm,
           str(len(_line[0]) if _line else -1))
    ck('root / admin' in h and 'mac80211 AX' in h and 'HE160' in h, '下载页速览含登录/无线现行真值')

    # ⑩ R437 更新速览：三处只显示最近两次更新 + 长说明折叠（不堆历轮日志）
    print('--- 场景 10：R437 最近两次更新渲染 ---', flush=True)
    rel10, r10 = run(pathlib.Path(td) / 'j', F, updates=ROOT / '交付/更新速览.md')
    h10 = (rel10 / '固件下载页.html').read_text('utf8')
    m10 = (rel10 / 'release-body.md').read_text('utf8')
    s10 = (rel10 / 'step-summary.md').read_text('utf8')
    pat10 = r"/releases/download/" + re.escape(TAG) + r"/[^\s\"<)]*-(?:UBOOT\.ubi|SYS\.bin)"
    ck(len(re.findall(pat10, h10)) == 18 and len(re.findall(pat10, m10)) == 18
       and len(re.findall(pat10, s10)) == 18, '速览渲染不扰动 18 直链')
    ck(h10.count('<div class="card">') == 9 and h10.count('⬇ 下载') == 18,
       '速览渲染不扰动 9 卡 / 18 按钮')
    for _nm, _t in [('固件下载页.html', h10), ('release-body.md', m10), ('step-summary.md', s10)]:
        ck('最近两次更新' in _t and '本次更新' in _t and '上一次更新' in _t,
           '%s 只显示本次 + 上一次两段更新' % _nm)
        ck('<details>' in _t, '%s 长说明折进 details（不占下载版面）' % _nm)
    ck('完整更新历史' not in h10 and '历轮完整归档' not in m10,
       '三处页面不堆完整历史（单独随包发布）')

    # ⑥ 旧 R252 命名不得冒充现行（parse 判据负例）
    print('--- 场景 6：旧命名负例 ---', flush=True)
    old = ['vs010+5.4+24.10+20261220-1130+8.3MB-UBOOT.ubi',
           'vs010+5.4+24.10+20261220-1130+8.3MB-SYS.ubi']
    rel6, _ = run(pathlib.Path(td) / 'f', old)
    _, _, _, n6, nm6, ns6 = links(rel6)
    ck(n6 == 0 and nm6 == 0 and ns6 == 0, '旧 +5.4+24.10+<大小> 命名零直链（不猜、不造假链接）')
    ck(json.loads((rel6 / 'download-summary.json').read_text(encoding='utf-8'))['firmware_count'] == 0,
       'JSON 不收旧命名')

# ⑦ out 目录不存在
with tempfile.TemporaryDirectory(prefix='r406-dp-c-') as td:
    print('--- 场景 7：out 目录不存在 ---', flush=True)
    root = pathlib.Path(td); rel = root / 'release'
    r = subprocess.run([sys.executable, str(GEN), '--out-dir', str(root / 'missing-out'),
                        '--release-dir', str(rel), '--repo', REPO, '--run-id', '49438942413', '--tag', TAG],
                       capture_output=True, text=True)
    ck(r.returncode == 0 and 'FileNotFoundError' not in r.stderr, 'out 不存在时 RC=0（无 traceback）', r.stderr[-200:])
    ck('没有发现任何固件产物' in (rel / '固件下载页.html').read_text(encoding='utf-8'), '空目录也如实生成空页面')

print('\nRESULT: ' + ('PASS (%d checks)' % total if not fail else 'FAIL ' + str(fail)), flush=True)
sys.exit(1 if fail else 0)
