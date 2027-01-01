#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R243 · 「仓库形态无关」防回归桩（修 #23「只要清空仓库就会编译失败」）。

背景（#23 实证）：step10 接线步的 check-theme-r322-align.sh 有一条形态分支 ——
线上含 nwrt/ 或 0-先看我-R22*.txt 就跳过内联全仓核验；清空重建后落到 else，
而 verify-full-repo.py 当时用 rglob 扫全树逐行做 UTF-8 断言，把用户重新上传的
14 份 .mbn/.pdf/.doc 留档层当文本判红 → 复核 exit 1 → 三个 build job 全挂 step10。

R243 口径：核验范围 = CHECKSUMS.sha256 定义的核心交付层（+内置 sha 清单文件），
留档/备份层只如实统计不判红；复核脚本不再按形态决定是否核验。

本桩（零联网、零改仓、零编译、不实跑复核脚本以免递归）：
  ① 造 4 种形态临时树（干净核心 / 清空后带二进制留档 / 原地覆盖带 nwrt 旧口径 /
     中文路径 + GBK 文本留档），每种实跑 verify-full-repo.py --shape-only --no-align
     断言 exit 0 且 RESULT: PASS 且留档层被如实统计；
  ② 负例：删掉一个核心文件 → 必须判红（R235「缺文件判红」护栏不退化）；
  ③ 静态断言复核脚本已无形态分支、总是实跑全仓核验、D22 护栏在位。
"""
import pathlib, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
fail = [] ; total = 0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + extra) if (extra and not c) else ''), flush=True)

def core_files():
    man = ROOT / 'CHECKSUMS.sha256'
    core = set()
    for l in man.read_text('utf8').splitlines():
        l = l.strip()
        if l and not l.startswith('#') and len(l.split()) >= 2:
            core.add(l.split()[-1].lstrip('*').removeprefix('./'))
    for q in ROOT.rglob('*'):
        if q.is_file() and q.name in ('CHECKSUMS.sha256', 'MANIFEST.sha256'):
            core.add(str(q.relative_to(ROOT)))
    return sorted(core)

CORE = core_files()
MANIFEST_LINES = len([l for l in (ROOT / 'CHECKSUMS.sha256').read_text('utf8').splitlines()
                      if l.strip() and not l.startswith('#')])
BUILTIN = [c for c in CORE if pathlib.Path(c).name in ('CHECKSUMS.sha256', 'MANIFEST.sha256')]

print('--- 1. 核心层定义（CHECKSUMS 清单 + 内置 sha 清单）---', flush=True)
ck(len(CORE) == MANIFEST_LINES + len(BUILTIN),
   '核心集 = 清单 %d 条 + 内置清单 %d 份 = %d 文件' % (MANIFEST_LINES, len(BUILTIN), len(CORE)),
   str(len(CORE)))
ck(all((ROOT / c).is_file() for c in CORE), '核心集每个文件都在工作树')
ck('tools/test-repo-shape.py' in CORE, '本桩自身已纳入 CHECKSUMS 核心交付层')
ck('tools/verify-full-repo.py' in CORE and '.github/workflows/build.yml' in CORE,
   '全仓核验脚本与 workflow 都在核心层')

vf = (ROOT / 'tools/verify-full-repo.py').read_text('utf8')
al = (ROOT / 'tools/check-theme-r322-align.sh').read_text('utf8')
print('--- 2. 形态无关契约（静态）---', flush=True)
ck('def core_set' in vf and 'archive=' in vf and 'SHAPE_ONLY' in vf,
   '全仓核验按 CHECKSUMS 核心层定范围 / 留档层只统计 / 支持 shape-only')
ck('if [ -d nwrt ] || ls 0-先看我-R22' not in al, '复核脚本已删除脆弱形态分支')
ck(al.count('python3 tools/verify-full-repo.py --no-align') == 1,
   '复核脚本对任何形态都只走同一条内联实跑路径')
ck('D22' in al and 'test-repo-shape.py' in al, 'D22 形态无关护栏在位')

def make_tree(base):
    (base / 'tools').mkdir(parents=True, exist_ok=True)
    for c in CORE:
        d = base / c
        d.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(ROOT / c, d)
    return base

def run_shape(base, label, expect_ok=True):
    r = subprocess.run([sys.executable, str(base / 'tools/verify-full-repo.py'),
                        '--shape-only', '--no-align'],
                       cwd=str(base), capture_output=True, text=True, timeout=300)
    out = r.stdout + r.stderr
    ok = (r.returncode == 0) and ('RESULT: PASS' in out)
    ck(ok == expect_ok, '%s → verify-full-repo %s' % (label, 'PASS' if expect_ok else '判红'),
       'exit=%d %s' % (r.returncode, out[-300:]))
    if expect_ok:
        ck('留档层' in out and '不参与逐行/语义判红' in out, '%s → 留档层被如实统计且排除' % label)
    return out

print('--- 3. 四种形态实跑（--shape-only --no-align，防递归）---', flush=True)
with tempfile.TemporaryDirectory(prefix='r243-shape-') as td:
    T = pathlib.Path(td)
    # ① 干净核心树（清空重建、不留任何备份）
    a = make_tree(T / 'clean')
    run_shape(a, '干净核心树')

    # ② #23 同款：清空重建后重新上传 14 份 .mbn/.pdf/.doc 留档
    b = make_tree(T / 'uboot')
    U = b / '最新UBOOT-RAX3000Q-VS010X64'
    for d in ('3000D-CI', 'RAX3000Q', 'VS010'):
        (U / d).mkdir(parents=True, exist_ok=True)
        for m in ('ipq5018_cmcc_mr3000d_ci.mbn', 'ipq5018_cmcc_pz_l8-untested.mbn',
                  'ipq5018_cmcc_rax3000q.mbn', 'ipq5018_cucc_vs010.mbn'):
            (U / d / m).write_bytes(b'\x92\x00\xd3' * 40)
    (U / '中国移动 RAX3000Q - IPQ50XX-Uboot.pdf').write_bytes(b'%PDF-1.4\xd3\xd0')
    (U / '刷UBOOT教程.doc').write_bytes(b'\xd0\xcf\x11\xe0' * 8)
    (b / '0-全包覆盖说明-R242.txt').write_text('说明层\n', 'utf8')
    out = run_shape(b, '清空后带二进制留档（#23 同款）')
    ck('[archive] 最新UBOOT-RAX3000Q-VS010X64' in out, '#23 同款留档逐项列出')

    # ③ 原地覆盖：带 nwrt/ 旧口径脚本（内含 uci set 等危险语句）与 0-先看我 说明
    c = make_tree(T / 'online')
    (c / 'nwrt/scripts/ci').mkdir(parents=True, exist_ok=True)
    (c / 'nwrt/scripts/ci/ztjm-install-suite.sh').write_text(
        '#!/bin/sh\nuci set network.lan.ipaddr=172.10.10.241\nwifi reload\n', 'utf8')
    (c / 'nwrt/.config').write_text('# CONFIG_IPV6 is not set\n', 'utf8')
    (c / '0-先看我-R222-2怎么打.txt').write_text('历史打法说明\n', 'gbk')
    run_shape(c, '原地覆盖带 nwrt/ 旧口径与 GBK 说明')

    # ④ 中文路径 + GBK 文本留档 + 任意二进制
    d = make_tree(T / 'gbk')
    A = d / 'ATR文件/无线校准'
    A.mkdir(parents=True, exist_ok=True)
    (A / '备份说明.txt').write_text('中文 GBK 留档\n', 'gbk')
    (A / 'art.bin').write_bytes(b'\xff\xfe\x00' * 100)
    run_shape(d, '中文路径 + GBK 文本 + 二进制留档')

    # ⑤ 负例：核心文件缺失必须判红（R235 护栏不退化）
    (a / 'tools/minimal-defaults.sh').unlink()
    run_shape(a, '负例：删掉核心接线脚本', expect_ok=False)

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail: print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
