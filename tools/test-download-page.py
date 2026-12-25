#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R222-2 · 下载页生成器自检：三机型 6 直链 / 单机型 2 / 缺 SYS / 空目录 / 两批戳。
对齐 6.18 仓 test-download-page.py 的场景化断言口径，但按本仓「一机型两包」形态。"""
import pathlib, subprocess, tempfile, json, sys, hashlib, re

ROOT = pathlib.Path(__file__).resolve().parent.parent
GEN = ROOT / 'tools/make-download-page.py'
REPO = 'gggbin2026/OPENWRT5.4-WDS-AP-RAX3000Q-VS010'
TAG = 'fw-5.4-49438942413'
STAMP = '20261220-1130'
ORDER = ['rax3000q', 'vs010', 'mr3000d-ci']
SIZETAG = '8.3MB'


def names(devs=ORDER, kinds=('UBOOT', 'SYS'), stamp=STAMP):
    return ['%s+5.4+24.10+%s+%s-%s.ubi' % (d, stamp, SIZETAG, k) for d in devs for k in kinds]


F = names()
fail = []; total = 0


def ck(cond, msg, extra=''):
    global total
    total += 1
    if not cond: fail.append(msg)
    print(('  OK   ' if cond else '  FAIL ') + msg + ((' | ' + extra) if (extra and not cond) else ''), flush=True)


def run(root, files, tag=TAG, stamp=STAMP):
    out = root / 'out'; rel = root / 'release'
    for q in (out, rel): q.mkdir(parents=True, exist_ok=True)
    for i, n in enumerate(files):
        (out / n).write_bytes(b'FAKE-FW-' + bytes([48 + i]) + b'x' * (900 + i))
    r = subprocess.run([sys.executable, str(GEN), '--out-dir', str(out), '--release-dir', str(rel),
                        '--repo', REPO, '--run-id', tag.split('-')[-1], '--tag', tag,
                        '--build-stamp', stamp, '--build-time', '2026-12-20 11:30:00 CST',
                        '--ztjm-version', 'v1.0.30'], check=True, capture_output=True, text=True)
    return rel, r


def links(rel, tag=TAG):
    h = (rel / '固件下载页.html').read_text(encoding='utf-8')
    m = (rel / 'release-body.md').read_text(encoding='utf-8')
    s = (rel / 'step-summary.md').read_text(encoding='utf-8')
    # 只数【固件直链】(.ubi)；sha256sums-all.txt / 固件下载页.html 是附加说明链接，不算固件直链
    pat = r"/releases/download/" + re.escape(tag) + r"/[^\s\"<)]*\.ubi"
    return h, m, s, len(re.findall(pat, h)), len(re.findall(pat, m)), len(re.findall(pat, s))


with tempfile.TemporaryDirectory(prefix='r222-dp-') as td:
    # ① 全量：3 机型 / 6 文件 / 6 直链
    rel, r = run(pathlib.Path(td) / 'a', F)
    h, m, s, nh, nm, ns = links(rel)
    print('--- 场景 1：三机型全量 ---', flush=True)
    ck(nh == 6 and nm == 6 and ns == 6, 'HTML / Release 正文 / Summary 三处各 6 个可点直链',
       '%s/%s/%s' % (nh, nm, ns))
    ck(h.count('<div class="card">') == 3, '页面恰好 3 张卡（按机型）')
    ck(h.count('⬇ 下载') == 6, '6 个下载按钮')
    ck(all('%s+5.4+24.10+%s+' % (d, STAMP) in h for d in ORDER), '三机型新命名口径（含构建批次）都在页面')
    ck('UBOOT 首次刷机（UBI 卷）' in h and 'SYS 系统内升级' in h, '两种格式都标注')
    ck('UBI 卷，不是 raw .bin' in h and '写进不用的系统槽' in h and '别改扩展名' in h,
       'R242 防回归：HTML 写明 U-Boot 救援页 UBI 卷刷入口径')
    ck('实际管理地址落地链' in h and 'lan_proto=static' in h and 'dhcp_fallback' in h and '回落' in h,
       'R263 防回归：HTML 写明 R384 静态落地链 + dhcp_fallback 历史归档（不是无条件 .241）')
    ck('实际管理地址落地链' in m and 'lan_fallback_check()' in m and 'lan_proto=static' in m,
       'R263 防回归：Release 正文写明 R384 静态落地链 + 历史回落链已退役')
    ck('实际管理地址落地链' in h, 'HTML 写清实际管理地址落地链（IP 归主题包）')
    ck('本机不发 DHCP' in h and '172.10.10.241' in m, '标红必读与 IP 口径在')
    ck('WDS-Z' in m and 'AP_WIFI' in m and '12345678' in m and 'v1.0.54 / R384' in m,
       'R263 模式表含 R384 SSID/密码与现行主题仓口径')
    sums = (rel / 'sha256sums-all.txt').read_text(encoding='utf-8').splitlines()
    ck(len(sums) == len(F) and all(hashlib.sha256((rel.parent / 'out' / n).read_bytes()).hexdigest() in '\n'.join(sums) for n in F),
       '6 份校验和逐字节正确')
    js = json.loads((rel / 'download-summary.json').read_text(encoding='utf-8'))
    ck(js['firmware_count'] == 6 and js['device_count'] == 3 and js['version'] == '24.10+'+STAMP,
       'JSON 汇总：6 文件 / 3 机型 / 版本段 24.10+<批次>')
    ck(js['sys_version'] == '24.10' and js['kver_full'] == '5.4.164 / QSDK 11.5.0.5',
       'JSON 明确系统版本 24.10 与内核细版本 5.4.164 / QSDK 11.5.0.5')
    ck('系统版本 <b>24.10</b>' in h and '5.4 QSDK11.5（5.4.164）' in h,
       '下载页首页明示系统版本与内核（人家一眼知道编出来是什么）')
    ck(all(f['url'].startswith('https://github.com/%s/releases/download/%s/' % (REPO, TAG)) for f in js['firmware']),
       '直链 URL 格式正确')
    ck('<html' in h and '</html>' in h and h.count('<style>') == 1, 'HTML 结构闭合')
    ck(r.returncode == 0, '生成器 RC=0')

    # ② 单机型
    one = names(devs=['rax3000q'])
    rel2, _ = run(pathlib.Path(td) / 'b', one)
    h2, m2, s2, n2, nm2, ns2 = links(rel2)
    print('--- 场景 2：单机型 ---', flush=True)
    ck(n2 == 2 and nm2 == 2 and ns2 == 2, '三处各 2 个直链（不伪造其余机型）', '%s/%s/%s' % (n2, nm2, ns2))
    ck(h2.count('<div class="card">') == 3, '3 张卡恒在（缺的 2 机型如实标未产出）')
    ck('本次 Run 未产出该机型' in h2 and '不提供假链接' in h2, '缺机型如实标注')

    # ③ 缺 SYS
    fs3 = [n for n in F if not n.endswith('vs010+5.4+24.10+%s+8.3MB-SYS.ubi'%STAMP)]
    rel3, _ = run(pathlib.Path(td) / 'c', fs3)
    h3, m3, s3, n3, _, _ = links(rel3)
    print('--- 场景 3：某机型缺 SYS ---', flush=True)
    ck(n3 == 5, '只给真实存在的 5 个直链')
    ck('本次未产出该格式' in h3 and '不提供假链接' in h3, '缺格式如实标注、不指向空气')

    # ④ 空目录
    rel4, r4 = run(pathlib.Path(td) / 'd', [])
    h4, m4, s4, n4, nm4, ns4 = links(rel4)
    print('--- 场景 4：空产物负向 ---', flush=True)
    ck(r4.returncode == 0 and '没有发现任何固件产物' in h4, '空产物 RC=0 且如实提示')
    ck(n4 == 0 and nm4 == 0 and ns4 == 0, '空产物零直链')
    ck((rel4 / 'download-summary.json').is_file(), '空产物也生成 JSON 汇总')

    # ⑤ 同日两批次
    print('--- 场景 5：同日两批次 ---', flush=True)
    TAG2 = 'fw-5.4-49438942414'
    F2 = names(stamp='20261220-1430')
    rel5, _ = run(pathlib.Path(td) / 'e', F2, tag=TAG2, stamp='20261220-1430')
    h5, m5, s5, _, _, _ = links(rel5, TAG2)
    ck('20261220-1430' in h5 and '20261220-1130' not in h5, '批次 B 页面只显示自己的戳')
    ck('20261220-1130' in m and '20261220-1430' in m5, '两批 Release 正文各带自己批次')
    ck(json.loads((rel5 / 'download-summary.json').read_text(encoding='utf-8'))['tag'] == TAG2,
       'JSON tag 随批次变')
    ck(len(re.findall(r"/releases/download/" + re.escape(TAG2) + r"/[^\s\"<)]*\.ubi", h5)) == 6, '批次 B 直链指向自己的 tag')

# ⑥ 目录不存在（download-artifact 0 匹配回归）
with tempfile.TemporaryDirectory(prefix='r222-dp-c-') as td:
    print('--- 场景 6：out 目录不存在 ---', flush=True)
    root = pathlib.Path(td); rel = root / 'release'
    r = subprocess.run([sys.executable, str(GEN), '--out-dir', str(root / 'missing-out'),
                        '--release-dir', str(rel), '--repo', REPO, '--run-id', '49438942413', '--tag', TAG],
                       capture_output=True, text=True)
    ck(r.returncode == 0 and 'FileNotFoundError' not in r.stderr, 'out 不存在时 RC=0（无 traceback）', r.stderr[-200:])
    ck('没有发现任何固件产物' in (rel / '固件下载页.html').read_text(encoding='utf-8'), '空目录也如实生成空页面')

print('\nRESULT: ' + ('PASS (%d checks)' % total if not fail else 'FAIL ' + str(fail)), flush=True)
sys.exit(1 if fail else 0)
