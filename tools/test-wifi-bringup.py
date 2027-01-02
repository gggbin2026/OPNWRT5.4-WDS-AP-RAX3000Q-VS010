#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R422 · 无线开机拉起护栏（固件仓编译期固化，防「probe 成功但 VAP 全 DOWN」回归）。

实证：备份包 /etc/rc.local = sleep 10; wifi up; exit 0；上游 /etc/init.d/done(START=95)
执行 sh /etc/rc.local；本仓 R405 后漏了此件 → wlan0/wlan1 DOWN、不入 br-lan、无 vdev。

用法：无参数=仓内源核验；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def read(p): return p.read_text('utf8','ignore')
MODES=['AP','WDS-Z','WDS-K']
BAD=['uci set','uci commit','ztjm-role','date -s','wifi reload','network reload']

def check_tree(base, tag):
    rc = base/'etc/rc.local'
    ck(rc.is_file(), '%s etc/rc.local 在位（开机拉起无线唯一触发者）' % tag)
    if rc.is_file():
        t = read(rc)
        ck(re.search(r'^\s*wifi up\s*$', t, re.M) is not None, '%s rc.local 含 wifi up（备份包同款）' % tag)
        ck('sleep 10' in t and 'exit 0' in t, '%s rc.local 延后 10s 后正常退出' % tag)
        # R439：ath11k vdev 起得慢（2.4G +30s / 5G +90s），中途再 wifi up 会拆掉重建；
        # 只允许「主调用 1 次 + VAP 始终未出现时的晚到兜底 1 次」。
        ck('R439' in t and 'R433 二次拉起无线' not in t and 'VAP 始终未出现' in t,
           '%s rc.local 单次拉起 + 晚到兜底（无中途二次打断 vdev）' % tag)
        ck(len(re.findall(r'^\s*wifi up\s*$', t, re.M)) == 2,
           '%s rc.local 恰好主调用 1 次 + 兜底 1 次' % tag)
        code = '\n'.join(l for l in t.splitlines() if not l.lstrip().startswith('#'))
        ck('sleep 5' not in code and 'operstate' not in code,
           '%s rc.local 无短 sleep 探测 operstate 的旧二次形态（注释历史口径不计）' % tag)
        ck(not [b for b in BAD if b in t],
           '%s rc.local 零配置写入/零模式切换/零 reload（只拉起既有 wireless）' % tag,
           str([b for b in BAD if b in t]))
        if tag in ('tree','image'):
            ck(bool(rc.stat().st_mode & 0o111), '%s 装配树 rc.local 可执行（git 素材 644 由 install 步 chmod）' % tag)
    qc = base/'etc/config/qcacfg80211'
    ck(qc.is_file(), '%s etc/config/qcacfg80211 在位' % tag)
    if qc.is_file():
        ck("option enable '1'" in read(qc), '%s qcacfg80211 使能（备份包真值）' % tag)
    ck((base/'etc/config/wireless').is_file(), '%s 编译期无线配置在位（wifi up 拉起它）' % tag)

def check_mode(m):
    d = ROOT/'config/mode'/m
    rc, qc = d/'rc.local', d/'qcacfg80211'
    ck(rc.is_file() and qc.is_file(), '%s 模式目录含 rc.local / qcacfg80211' % m)
    if rc.is_file():
        t = read(rc)
        ck(re.search(r'^\s*wifi up\s*$', t, re.M) is not None, '%s rc.local 与 5.4.213 备份包同形态' % m)
        ck(not [b for b in BAD if b in t], '%s rc.local 无回灌/切换动作' % m)
    if qc.is_file(): ck("option enable '1'" in read(qc), '%s qcacfg80211 enable=1' % m)
    w = read(d/'wireless')
    ck('config wifi-device' in w and 'config wifi-iface' in w, '%s 编译期无线配置结构完好' % m)

def check_repo():
    for m in MODES: check_mode(m)
    a = read(ROOT/'tools/apply-mode-config.sh')
    ck('qcacfg80211' in a and 'cp "$CFG/rc.local" "$FILES/etc/rc.local"' in a and 'chmod +x' in a,
       'apply-mode-config 编译期落 rc.local + qcacfg80211（并还原可执行位）')
    ck(not re.search(r'^\s*uci\s+(-q\s+)?(set|commit|batch|delete)\b', a, re.M),
       'apply-mode-config 仍零 uci 写命令行')
    ck('wifi reload' not in a and 'network reload' not in a, 'apply-mode-config 仍零 reload')
    y = read(ROOT/'.github/workflows/build.yml')
    ck('test-wifi-bringup.py' in read(ROOT/'tools/verify-full-repo.py') and 'test-wifi-bringup.py' in read(ROOT/'CHECKSUMS.sha256'),
       '本桩纳入全仓核验与校验清单（R435 不占 CI 关键路径）')
    ck(len(re.findall(r'^      - name:', y[y.find('  build:'):y.find('  release:')], re.M)) == 13,
       'build 仍 13 步（本桩复用既有接线步，未新增 step）')
    ck('test-wifi-bringup.py' in read(ROOT/'tools/verify-full-repo.py'), '本桩纳入全仓核验 SELFTESTS')
    ck(read(ROOT/'tools/check-theme-r322-align.sh').count('R422') >= 2, '定版复核含 R422 断言')
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('R422' in read(ROOT/d), '%s 有 R422 根因与验收章节' % d)
    ck('## 二十、R422' in read(ROOT/'交付/最新配置清单与日志.md'), '交付清单 §二十 实证与验收串')
    # 上游开机执行链留痕（不联网，引用本仓实证记录）
    ck('START=95' in read(ROOT/'交付/最新配置清单与日志.md'),
       '上游 /etc/init.d/done(START=95) → sh /etc/rc.local 留痕')

def check_negative():
    before = len(fail); t0 = total
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        (b/'etc/config').mkdir(parents=True)
        (b/'etc/config/wireless').write_text('config wifi-device\n', 'utf8')
        (b/'etc/rc.local').write_text('# no bring-up\nexit 0\n', 'utf8')
        check_tree(b, '负例A')
        (b/'etc/rc.local').write_text('sleep 10\nwifi up\nexit 0\n', 'utf8')
        check_tree(b, '负例B')
        (b/'etc/rc.local').write_text('# R433 · netifd 异步二次机会\nsleep 10\nwifi up\nsleep 5\n'
                                      "case \"$(cat /sys/class/net/wlan1/operstate 2>/dev/null)\" in\n"
                                      "\tup) : ;;\n\t*)  logger -t ztjm-wifi 'R433 二次拉起无线（wifi up）'\n"
                                      '\t    wifi up ;;\nesac\nexit 0\n', 'utf8')
        check_tree(b, '负例C')
    added = fail[before:]
    ck(any('wifi up' in x for x in added), '负例：rc.local 无 wifi up → 判红（正是本次实机形态）')
    ck(any('qcacfg80211' in x for x in added), '负例：缺 qcacfg80211 使能配置 → 判红')
    ck(any('无中途二次打断' in x or '旧二次形态' in x or '恰好主调用' in x for x in added),
       '负例：R433 旧二次拉起形态 → 判红（防 #52 实机震荡回归）')
    globals()['total'] = t0 + 3
    globals()['fail'] = fail[:before]

def main():
    print('--- R422 无线开机拉起护栏（本仓编译期固化 / 装配树回读）---', flush=True)
    check_repo(); check_negative()
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree','--image'):
        check_tree(pathlib.Path(sys.argv[2]), sys.argv[1])
    print('[wifi-bringup] wifi up 只拉起既有 /etc/config/wireless；不写 uci、不切模式、非常驻。', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
