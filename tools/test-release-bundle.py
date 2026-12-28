#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R412 · 18 包发布闸（保证三机型 × 三模式都正常编译成功、两包语义正确）。

用法：
  python3 tools/test-release-bundle.py --dir out-all/out [--sha release/sha256sums-all.txt]
  无参数：跑正/负例自桩（造 18 包形态，不联网、不改仓、非常驻）。

判据（缺一判红，打印具体缺哪些）：
  ① 目录内固件恰好 18 个，全部符合 R406 六段式
  ② 三机型 × 三模式 9 组全覆盖，每组恰好 1 个 -UBOOT.ubi + 1 个 -SYS.bin
  ③ 每组两包通过 test-sysupgrade-image.py 内容级语义校验（UBI 卷 / sysupgrade-tar / 字节不同）
  ④ 可选 --sha：sha256sums-all.txt 恰好 18 行且每行 sha 与文件实算一致
  ⑤ 无多余的非六段式固件文件混进 out 目录

为什么需要：release 步 `download-artifact` 后原本直接生成下载页，生成器按「只给真实存在
出直链」原则把缺件标「⚠ 未产出」但**不判红** → 少包也会发 Release。本闸把「三机型全出」
变成发布前自动拦住的硬条件。
"""
import sys, re, hashlib, pathlib, tempfile, argparse, importlib.util

ROOT = pathlib.Path(__file__).resolve().parents[1]
spec = importlib.util.spec_from_file_location('sysimg', ROOT/'tools/test-sysupgrade-image.py')
si = importlib.util.module_from_spec(spec); spec.loader.exec_module(si)

R406 = re.compile(
    r'^(?P<dev>vs010|rax3000q|mr3000d-ci)-5\.4-'
    r'(?P<mode>AP|W-Z|W-K)-(?P<ver>[0-9.]+)-(?P<stamp>\d{12})-'
    r'(?P<kind>UBOOT|SYS)\.(?P<ext>ubi|bin)$')
DEVS = ('vs010', 'rax3000q', 'mr3000d-ci')
MODES = ('AP', 'W-Z', 'W-K')
NON_FW = ('SHA256SUMS', 'sha256sums-all.txt', 'ztjm-version.txt')

total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)

def check_bundle(d, sha_file=None):
    D = pathlib.Path(d)
    files = sorted(p.name for p in D.iterdir() if p.is_file() and p.name not in NON_FW)
    parsed = {}
    for n in files:
        m = R406.match(n)
        if not m: ck(False, '固件名符合 R406 六段式：'+n); continue
        g = m.groupdict()
        if (g['kind'], g['ext']) not in (('UBOOT','ubi'), ('SYS','bin')):
            ck(False, '用途/扩展名配对：'+n); continue
        key = (g['dev'], g['mode'])
        parsed.setdefault(key, {})[g['kind']] = D/n
    ck(len(files) == 18, '固件恰好 18 个（三机型 × 三模式 × 双包）', '实得 %d: %s' % (len(files), files))
    ck(not any(not R406.match(n) for n in files), '无非六段式固件混入')
    groups = [(d0,m0) for d0 in DEVS for m0 in MODES]
    ck(len(parsed) == 9, '9 组 (机型,模式) 全覆盖', '实得 %d 组: %s' % (len(parsed), sorted(parsed)))
    for g in groups:
        q = parsed.get(g, {})
        ck('UBOOT' in q and 'SYS' in q, '%s/%s 恰好 UBOOT.ubi + SYS.bin 两包' % g,
           '缺: %s' % [k for k in ('UBOOT','SYS') if k not in q])
        if 'UBOOT' in q and 'SYS' in q:
            # 内容级语义：复用两包硬闸（静音逐项输出、每次清空其模块级 fail 列表）
            si.fail = []
            with __import__('contextlib').redirect_stdout(__import__('io').StringIO()):
                si.check(str(q['UBOOT']), str(q['SYS']), '%s/%s' % g)
            bad = list(si.fail)
            ck(not bad, '%s/%s 两包内容级语义通过（UBI 卷 + sysupgrade-tar）' % g, '; '.join(bad))
    if sha_file:
        S = pathlib.Path(sha_file)
        ck(S.is_file(), 'sha256sums-all.txt 存在')
        if S.is_file():
            lines = [l for l in S.read_text('utf8').splitlines() if l.strip()]
            ck(len(lines) == 18, 'sha256sums-all.txt 恰好 18 行', '实得 %d' % len(lines))
            ok = True
            for l in lines:
                parts = l.split()
                if len(parts) != 2 or not (D/parts[1]).is_file() or \
                   hashlib.sha256((D/parts[1]).read_bytes()).hexdigest() != parts[0]:
                    ok = False; break
            ck(ok, '18 行 sha 与文件逐字节一致')

def make_bundle(T, mutate=None):
    T = pathlib.Path(T); T.mkdir(parents=True, exist_ok=True)
    for d in DEVS:
        for m in MODES:
            tag = '%s-5.4-%s-5.4.213-202612280746' % (d, m)
            u = T/(tag+'-UBOOT.ubi'); si.make_ubi(u, d.encode()+b'-'+m.encode())
            s = T/(tag+'-SYS.bin'); si.make_systar(s, d+'-'+m)
    if mutate: mutate(T)
    return T

def selftest():
    print('--- R412 18 包发布闸 · 正/负例自桩 ---', flush=True)
    with tempfile.TemporaryDirectory(prefix='r412-bundle-') as td:
        T = pathlib.Path(td)
        D = make_bundle(T/'ok')
        check_bundle(D)
        ck(not fail, '正例：18 包三机型全覆盖、两包语义全过')
        fail.clear()
        # 负例 1：少一个 SYS
        D2 = make_bundle(T/'miss', lambda x: (x/'vs010-5.4-AP-5.4.213-202612280746-SYS.bin').unlink())
        n0 = len(fail); check_bundle(D2); ck(len(fail) > n0, '负例·少 1 个 SYS 判红'); fail.clear()
        # 负例 2：SYS 复制 UBOOT
        def cp(x):
            p = x/'vs010-5.4-AP-5.4.213-202612280746-SYS.bin'
            p.write_bytes((x/'vs010-5.4-AP-5.4.213-202612280746-UBOOT.ubi').read_bytes())
        D3 = make_bundle(T/'copy', cp)
        n0 = len(fail); check_bundle(D3); ck(len(fail) > n0, '负例·SYS 复制 UBI 卷判红'); fail.clear()
        # 负例 3：混入非六段式文件
        D4 = make_bundle(T/'junk', lambda x: (x/'old+16.0MB-UBOOT.ubi').write_bytes(b'x'))
        n0 = len(fail); check_bundle(D4); ck(len(fail) > n0, '负例·旧命名混入判红'); fail.clear()
        # 正例 2：带 sha 文件
        D5 = make_bundle(T/'sha')
        sf = T/'sha256sums-all.txt'
        sf.write_text('\n'.join('%s  %s' % (hashlib.sha256(p.read_bytes()).hexdigest(), p.name)
                                for p in sorted(D5.iterdir()) if p.is_file()) + '\n', 'utf8')
        n0 = len(fail); check_bundle(D5, sf); ck(len(fail) == n0, '正例·18 行 sha 逐字节一致'); fail.clear()
        # 负例 4：sha 行数不足
        sf.write_text(sf.read_text().splitlines()[0] + '\n', 'utf8')
        n0 = len(fail); check_bundle(D5, sf); ck(len(fail) > n0, '负例·sha 少行判红'); fail.clear()

if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--dir'); ap.add_argument('--sha')
    a = ap.parse_args()
    if a.dir:
        check_bundle(a.dir, a.sha)
        print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
        sys.exit(1 if fail else 0)
    else:
        selftest()
        print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
        sys.exit(1 if fail else 0)
