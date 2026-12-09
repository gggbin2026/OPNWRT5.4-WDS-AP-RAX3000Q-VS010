#!/usr/bin/env python3
# R58 · 机器狗残留只读自检（不进编译链、不进 workflow）
#   python3 scripts/check-watchdog-residue.py --root .
#   python3 scripts/check-watchdog-residue.py --self-test
#
# 只查两类：① 会进固件的 files/ 里任何「已删守护进程」的活引用
#           ② 主文档里仍把已删服务当「当前功能」描述的过时短语
# 历史归档（修复日志汇总 / 剔除机器狗-R41.md / 启动判别卡 / reference / board /
# scripts/verify.sh 防回归断言）不检查，也不改。
import argparse, pathlib, re, sys, tempfile, shutil

# ① files/ 硬黑名单：出现即 FAIL（这几行属内核时钟 / CSS 类名，语义无关，豁免）
HARD = re.compile(
    r'nwrt-tick|tick\.conf|/tmp/nwrt-tick\.status|kick_enabled|kick_rssi|'
    r'"kick"\s*:|主动剔除|巡检守护|WATCHDOG|deauth|DRYRUN|状态快照')
HARD_EXEMPT = re.compile(r'内核 tick|u-seg-tick|nw-tick|CONFIG_|refs\.allow')

# ② 主文档的「现在时」过时短语（精确串，改完即消失；历史叙述不命中）
DOC_PHRASES = [
    '轻量巡检**：单个', '单常驻 | `nwrt-tick`', 'kick_enabled` 开关（默认关）',
    '/etc/init.d/nwrt-tick restart', '挂到已有 `nwrt-tick` 每轮',
    '⑧ 自检·机器狗', '防护、巡检脚本', '模式 / 巡检 / 温度',
    'DHCP 防护 / 巡检 全量自助修复', '单个 `nwrt-tick`，出厂 dryrun=1',
    '单个 `nwrt-tick` procd 常驻', '所谓机器狗是常驻 nwrt-tick',
]
DOC_FILES = [
    'README.md', 'FIRMWARE.md', 'FLASHING.md', 'MIGRATION.md',
    'docs/模式切换与巡检.md', 'docs/已刷机器热修复说明.txt',
    '交付核对规范.md', 'docs/界面与配置对齐-5.4.md', '修复总览.md',
]

# ③ 防误删：主线真实 UCI / 零常驻底座必须还在
MUST = [
    ('files/etc/nwrt/user.cfg', 'rssi_thr=-85'),
    ('files/etc/nwrt/user.cfg', 'rssi_timeout=10'),
    ('files/usr/sbin/nwrt-apply-config', 'rssi_reject_assoc_rssi'),
    ('files/www/app.js', "fld('弱信号拒绝连接阈值'"),
    ('files/www/cgi-bin/state', 'rssi_reject_assoc_rssi'),
    ('files/etc/init.d/nwrt-led', 'USE_PROCD=0'),
    ('files/etc/init.d/l2-guard', 'nft list table bridge nwrt_l2guard'),
]


def scan(root: pathlib.Path):
    errs = []
    # ① files/ 全量
    fd = root / 'files'
    if not fd.is_dir():
        errs.append('缺 files/ 目录')
    else:
        for p in sorted(fd.rglob('*')):
            if not p.is_file():
                continue
            try:
                lines = p.read_text(errors='replace').splitlines()
            except Exception:
                continue
            for i, l in enumerate(lines, 1):
                if HARD.search(l) and not HARD_EXEMPT.search(l):
                    errs.append(f'[运行态] {p.relative_to(root)}:{i} {l.strip()[:120]}')
    # ② 主文档过时短语
    for rel in DOC_FILES:
        p = root / rel
        if not p.exists():
            errs.append(f'[文档] 缺 {rel}')
            continue
        s = p.read_text(errors='replace')
        for ph in DOC_PHRASES:
            if ph in s:
                errs.append(f'[文档] {rel} 仍有现在时描述：{ph!r}')
    # ③ 真实 UCI 必须还在
    for rel, needle in MUST:
        p = root / rel
        if not p.exists() or needle not in p.read_text(errors='replace'):
            errs.append(f'[防误删] {rel} 缺 {needle!r}')
    return errs


def self_test():
    ok = True
    # 干净树：以本仓自己为样本（脚本所在目录的上一级）
    root = pathlib.Path(__file__).resolve().parent.parent
    e = scan(root)
    print('  [self-test] 干净树 errs =', len(e))
    for x in e[:5]:
        print('    ', x)
    if e:
        ok = False
    # 反例：故意塞一条 kick 死配置，必须 FAIL
    with tempfile.TemporaryDirectory() as td:
        t = pathlib.Path(td)
        shutil.copytree(root / 'files', t / 'files')
        for rel in DOC_FILES:
            q = t / rel
            if (root / rel).exists():
                q.parent.mkdir(parents=True, exist_ok=True)
                q.write_bytes((root / rel).read_bytes())
        with (t / 'files/etc/nwrt/user.cfg').open('a') as f:
            f.write('\nkick_enabled=1\n')
        e2 = scan(t)
        hit = any('kick_enabled' in x for x in e2)
        print('  [self-test] 注入 kick_enabled 后被检出 =', hit)
        if not hit:
            ok = False
    print('  [self-test]', 'PASS' if ok else 'FAIL')
    return 0 if ok else 1


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--root', default='.')
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    if a.self_test:
        return self_test()
    root = pathlib.Path(a.root).resolve()
    e = scan(root)
    if e:
        print('RESULT: FAIL（机器狗残留仍在）')
        for x in e:
            print('  FAIL', x)
        return 1
    print('RESULT: PASS（运行态零机器狗引用 / 主文档无过时描述 / 真实 UCI 未误删）')
    return 0


if __name__ == '__main__':
    sys.exit(main())
