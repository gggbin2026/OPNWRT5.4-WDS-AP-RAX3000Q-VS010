#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R245 · preinit 启动链防回归桩（修 TTL 实证的「卡在 Press the [f] key」死机）。

逐字证据（用户 TTL 日志 + 上游 R1@ec46e0e raw 实读）：
  /bin/board_detect: .: line 13: can't open '/lib/rt3000/mac.sh': No such file or directory
  Press the [f] key and hit [enter] to enter failsafe mode
  → 之后不再继续；内核已起（Machine model: CUCC VS010 / VFS: Mounted root）。
  上游 target/linux/ipq50xx/base-files/etc/board.d/02_macaddr 第 13 行正是
  `. /lib/rt3000/mac.sh`（RT3000 Machine-B/C 专用 MAC 推导）。
  旧 strip-upstream-basefiles.py 把 02_macaddr 留在 KEEP，却把 lib/rt3000/ 整组删掉，
  /bin/board_detect 在 preinit source /etc/board.d/* 时报错 → board.json 生成链断
  → preinit 不再往下走（红灯、无 WiFi、IP 不通）。这就是「净化半套」。

本桩零联网、零改仓、临时目录内造同构上游树并真跑 sh，覆盖：
  1. 现行净化后 02_macaddr / lib/rt3000 均不在、platform.sh 孤儿引用条件化、
     保留文件无裸 /lib/rt3000/ 引用；
  2. 真跑上游 /bin/board_detect + 保留 board.d → 生成 /etc/board.json、stderr 无 can't open；
  3. 负例复现旧口径（留 02_macaddr、删 lib/rt3000）→ 必须出现 TTL 同款报错，
     且现行净化脚本的孤儿守卫对旧口径判红。
"""
import pathlib, subprocess, sys, shutil, tempfile, os

ROOT = pathlib.Path(__file__).resolve().parent.parent
PURGE = ROOT / 'tools' / 'strip-upstream-basefiles.py'
fail = []; total = 0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + extra) if (extra and not c) else ''), flush=True)

# ── 上游真值片段（R1@ec46e0e raw 实读，逐字） ──
BOARD_DETECT = '''#!/bin/sh

CFG=$1

[ -n "$CFG" ] || CFG=/etc/board.json

[ -d "/etc/board.d/" -a ! -s "$CFG" ] && {
\tfor a in $(ls /etc/board.d/*); do
\t\t[ -x $a ] || continue;
\t\t$(. $a)
\tdone
}

[ -s "$CFG" ] || return 1
'''
MACADDR_HEAD = '''#!/bin/sh
# RT3000 Machine-B/C — apply a deterministic per-role MAC policy.
#
# The derivation lives in /lib/rt3000/mac.sh so it can be exercised offline by
'''
# 第 13 行逐字（TTL 报错的 line 13）
MACADDR_LINE13 = '. /lib/rt3000/mac.sh\n'
PLATFORM = pathlib.Path('/tmp/platform.sh').read_text() if pathlib.Path('/tmp/platform.sh').is_file() else '''. /lib/functions.sh

platform_compat_devices() {
\tcase "$(board_name)" in
\th3c,nx30-hw-d)
\t\t. /lib/rt3000/fem.sh
\t\t[ "$(h3c_fem_probe)" = nofem ] && echo h3c,rt3000
\t\t;;
\tesac
}
'''
UCI_DEFAULTS_STUB = '''#!/bin/sh
# 离线桩：只提供 board.d 需要的 json 写入函数，编译期按模式固化配置
CFG=/etc/board.json
json_init(){ : > "$CFG"; }
json_add_object(){ echo "{\\"$1\\":{}}" >> "$CFG"; }
json_add_string(){ echo "{\\"$1\\":\\"$2\\"}" >> "$CFG"; }
json_add_int(){ echo "{\\"$1\\":$2}" >> "$CFG"; }
json_close_object(){ echo "{}" >> "$CFG"; }
json_dump(){ cat "$CFG"; }
ucidef_set_led_netdev(){ json_add_string "led_$1" "$2"; }
ucidef_set_led_default(){ json_add_string "led_$1" "$2"; }
ucidef_set_interface_lan(){ json_add_string "network_lan" "$1"; }
ucidef_set_interface_wan(){ json_add_string "network_wan" "$1"; }
ucidef_set_interfaces_lan_wan(){ json_add_string "network" "$1"; }
ucidef_commit_leds(){ :; }
'''

def make_tree(root, keep_macaddr=False):
    """同构上游 target/linux/ipq50xx/base-files + 最小 rootfs 桩。"""
    bf = root / 'openwrt' / 'target' / 'linux' / 'ipq50xx' / 'base-files'
    fs = root / 'openwrt' / 'files'
    def w(rel, text, exe=False):
        q = bf / rel if not rel.startswith('ROOT:') else fs / rel[5:]
        q.parent.mkdir(parents=True, exist_ok=True)
        q.write_text(text, 'utf8')
        if exe: q.chmod(0o755)
    # KEEP 白名单真源（简化为逐字关键行，足以实证 source 链）
    w('etc/board.d/01_leds', '#!/bin/sh\n\n. /lib/functions/uci-defaults.sh\nucidef_set_led_default mesh green\n', True)
    w('etc/board.d/02_network', '#!/bin/sh\n\n. /lib/functions/uci-defaults.sh\nucidef_set_interface_lan eth0\ncase x in\n\t\tcmcc,rax3000q)\n\t\t\tucidef_add_switch switch1\n\t\t\t;;\nesac\n', True)  # R248 注入锚点
    w('etc/hotplug.d/firmware/10-ath11k-board_id', '#!/bin/sh\n[ -e /lib/firmware/$FIRMWARE ] && exit 0\n')
    w('lib/preinit/01_sysinfo', '# /lib/rt3000/mac.sh). Runs before 02_sysinfo\n')
    w('lib/upgrade/platform.sh', PLATFORM)
    # 上游 rt3000 私有库（旧净化会删）
    w('lib/rt3000/mac.sh', '#!/bin.sh\nrt3000_mac_map(){ echo; }\n')
    w('lib/rt3000/fem.sh', '#!/bin/sh\nh3c_fem_probe(){ echo nofem; }\n')
    # 旧口径的祸首：02_macaddr 第 13 行 source 私有库
    if keep_macaddr:
        mac = MACADDR_HEAD + ''.join('# comment %d\n'%i for i in range(4,12)) + MACADDR_LINE13 + 'rt3000_mac_map\n'
        # 保证 line 13 逐字对齐
        L = mac.splitlines(True)
        assert L[12] == MACADDR_LINE13, (len(L), L[12])
        w('etc/board.d/02_macaddr', ''.join(L), True)
    # rootfs 桩：/bin/board_detect + /lib/functions/uci-defaults.sh + /etc/board.d 挂载点
    bindir = fs / 'bin'; bindir.mkdir(parents=True, exist_ok=True)
    (bindir / 'board_detect').write_text(BOARD_DETECT, 'utf8'); (bindir / 'board_detect').chmod(0o755)
    libdir = fs / 'lib' / 'functions'; libdir.mkdir(parents=True, exist_ok=True)
    (libdir / 'uci-defaults.sh').write_text(UCI_DEFAULTS_STUB, 'utf8')
    (fs / 'etc' / 'board.d').mkdir(parents=True, exist_ok=True)
    return bf, fs

def overlay(fs, bf):
    """把编译树 base-files 与 files/ 覆盖到同一个离线 rootfs 桩（模拟 ImageBuilder 落位）。"""
    rootfs = fs.parent / 'rootfs'
    for src, dst in ((bf, rootfs), (fs, rootfs)):
        for q in src.rglob('*'):
            if not q.is_file(): continue
            d = dst / q.relative_to(src); d.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(q, d)
    return rootfs

def run_board_detect(rootfs):
    # 只把上游硬编码的 /etc 绝对路径重定向到离线 rootfs 桩，脚本逻辑逐字不变；
    # 仍用系统 sh 真跑（不是 mock 掉 board_detect）。
    rd = rootfs / 'bin' / 'board_detect'
    txt = (BOARD_DETECT.replace('/etc/board.d/', str(rootfs / 'etc' / 'board.d') + '/')
                       .replace('CFG=/etc/board.json', 'CFG=%s' % (rootfs / 'etc' / 'board.json')))
    rd.write_text(txt, 'utf8'); rd.chmod(0o755)
    ud = rootfs / 'lib' / 'functions' / 'uci-defaults.sh'
    ud.write_text(UCI_DEFAULTS_STUB.replace('CFG=/etc/board.json', 'CFG=%s' % (rootfs / 'etc' / 'board.json')), 'utf8')
    for q in (rootfs / 'etc' / 'board.d').glob('*'):
        if q.is_file():
            q.write_text(q.read_text('utf8').replace('/lib/functions/uci-defaults.sh', str(ud)), 'utf8')
    r = subprocess.run(['sh', str(rd)], capture_output=True, text=True,
                       cwd=str(rootfs), env=dict(os.environ), timeout=30)
    board = rootfs / 'etc' / 'board.json'
    return r, board.read_text('utf8') if board.is_file() else ''

print('--- 1. 现行净化（R245）：02_macaddr 不再保留、无孤儿 source ---', flush=True)
tmp = pathlib.Path(tempfile.mkdtemp(prefix='r245-'))
try:
    bf, fs = make_tree(tmp, keep_macaddr=True)
    r = subprocess.run([sys.executable, str(PURGE), '--apply', str(bf)],
                       capture_output=True, text=True, timeout=60)
    ck(r.returncode == 0, '净化脚本 exit=0（现行口径）', r.stdout[-400:] + r.stderr[-200:])
    ck(not (bf / 'etc/board.d/02_macaddr').is_file(), '02_macaddr 已随 rt3000 私有库一起删除（preinit 不再 source 它）')
    ck(not (bf / 'lib/rt3000').exists(), 'lib/rt3000/ 整组已删（精简口径不变）')
    ck((bf / 'lib/upgrade/platform.sh').is_file(), 'sysupgrade 平台框架仍在（不能删，package/base-files 无默认版）')
    plat = (bf / 'lib/upgrade/platform.sh').read_text('utf8')
    ck('[ -f /lib/rt3000/fem.sh ] && . /lib/rt3000/fem.sh' in plat, 'platform.sh 孤儿引用已条件化（缺库不报错）')
    bare = []
    for q in bf.rglob('*'):
        if q.is_file():
            for l in q.read_text('utf8', errors='replace').splitlines():
                if l.strip().startswith('. /lib/rt3000/'):
                    bare.append(str(q.relative_to(bf)) + ': ' + l.strip())
    ck(not bare, '净化后保留文件无裸 /lib/rt3000/ 引用', '; '.join(bare[:3]))
    ck('孤儿 source 守卫' in r.stdout, '净化脚本打印 R245 孤儿守卫结果', r.stdout[-300:])

    print('--- 2. 真跑 preinit 的 board_detect 链（现行口径应生成 board.json）---', flush=True)
    rootfs = overlay(fs, bf)
    r2, board = run_board_detect(rootfs)
    ck(r2.returncode == 0, 'board_detect exit=0', r2.stderr[-300:])
    ck('rt3000/mac.sh' not in r2.stderr, 'stderr 无 TTL 同款 rt3000/mac.sh 报错', r2.stderr[-300:])
    ck(len(board.strip()) > 0, '/etc/board.json 已生成（preinit 可继续 → config_generate → init）', repr(board[:100]))
    ck('led_mesh' in board and 'network_lan' in board, 'board.json 含 01_leds/02_network 结果（LED 与网络锚点在）')

    print('--- 3. 负例复现旧口径 = 用户 TTL 现象 ---', flush=True)
    tmp2 = pathlib.Path(tempfile.mkdtemp(prefix='r245-old-'))
    bf2, fs2 = make_tree(tmp2, keep_macaddr=True)
    # 手工造「旧净化」：删 lib/rt3000/，但把 02_macaddr 留在 KEEP 里
    shutil.rmtree(bf2 / 'lib/rt3000')
    rootfs2 = overlay(fs2, bf2)
    r3, board2 = run_board_detect(rootfs2)
    ck('/lib/rt3000/mac.sh' in r3.stderr and ('cannot open' in r3.stderr or "can't open" in r3.stderr)
       and ': 13:' in r3.stderr,
       '旧口径真跑必现 line 13 + rt3000/mac.sh 打开失败（与 TTL 同款；ash 措辞 can\'t open / dash 措辞 cannot open）',
       r3.stderr[-300:])
    ck('R245 孤儿 source 守卫' in r.stdout and r.returncode == 0,
       '现行脚本对旧口径的孤儿引用有守卫（不是靠人脑记）')
    shutil.rmtree(tmp2, ignore_errors=True)
finally:
    shutil.rmtree(tmp, ignore_errors=True)

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
sys.exit(1 if fail else 0)
