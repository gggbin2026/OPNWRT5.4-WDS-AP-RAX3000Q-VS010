#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r26 · DTS label 引用预检（clone 之前 / 注入时都能跑，秒级）。

run 46209241072 的教训：board-check 只查了「文件名 / 花括号 / uniphy 符号」，
没查「&label 是否在这棵上游树里存在」。结果 make 编完 46 分钟的包，最后 dtc
编 DTB 才报 phandle_references fatal。本脚本把这一步提前到秒级。

用法:
  python3 scripts/dts-refs-check.py [WORKSPACE] [BASELINE_ID]
  无 BASELINE_ID → 检查四条基线全部；有 → 只查该基线。

判定:
  1. 剥离 /* */ 与 // 注释后，提取所有 &label；
  2. 允许集合 = 该基线 refs.allow（实证白名单） ∪ DTS 内自定义 label；
  3. 引用 ⊆ 允许集合，否则 ::error::（列出缺失 label）；
  4. layout.env 的 FORBIDDEN_REFS 里任一字符串出现在正文 → ::error::
     （6.12 组禁 gmac/uniphy/ethernet-ports；6.18 组禁 dp1/dp2/ESS 旧写法）。
"""
import sys, pathlib, re

EXPECTED = ['official-25.12', 'official-main', 'qosmio-25.12-nss', 'kuncy7-6.18-nss']


def strip_comments(t):
    t = re.sub(r'/\*.*?\*/', '', t, flags=re.S)
    return re.sub(r'//[^\n]*', '', t)


def layout(p):
    d = {}
    for l in p.read_text(encoding='utf-8').splitlines():
        l = l.strip()
        if l and not l.startswith('#') and '=' in l:
            k, v = l.split('=', 1)
            d[k.strip()] = v.strip()
    return d


def check(W, bid):
    d = W / 'board/baselines' / bid
    lp = d / 'layout.env'
    if not lp.is_file():
        print(f'::error::{bid} 缺 layout.env')
        return 1
    c = layout(lp)
    dtsdir = c.get('DTS_DIR', '')
    allow_file = d / c.get('REFS_ALLOW', 'refs.allow')
    if not allow_file.is_file():
        print(f'::error::{bid} 缺 {c.get("REFS_ALLOW", "refs.allow")}（跑 make_r26_dts.py 生成）')
        return 1
    allow = {l.strip() for l in allow_file.read_text(encoding='utf-8').splitlines()
             if l.strip() and not l.startswith('#')}
    forbidden = [x.strip() for x in c.get('FORBIDDEN_REFS', '').split('|') if x.strip()]
    ok = True
    for name in c.get('DTS_FILES', 'ipq5018-vs010.dts ipq5018-rax3000q.dts').split():
        f = d / dtsdir / name
        if not f.is_file():
            print(f'::error::{bid} 缺 {dtsdir}/{name}')
            ok = False
            continue
        body = strip_comments(f.read_text(encoding='utf-8'))
        refs = set(re.findall(r'&([A-Za-z_][A-Za-z0-9_]*)', body))
        own = set(re.findall(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(?:[A-Za-z0-9_,.+\-@]+\s*)?\{', body, re.M))
        own |= set(re.findall(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*$', body, re.M))
        miss = sorted(refs - allow - own)
        if miss:
            print(f'::error::{bid}/{name} 引用了本树不存在的 label {miss} → dtc 会报 '
                  f'ERROR (phandle_references) 并 FATAL；检查是否混了另一内核版本的 DTS')
            ok = False
        hit = [k for k in forbidden if k in body]
        if hit:
            print(f'::error::{bid}/{name} 正文含本基线禁用写法 {hit}（跨内核版本混用）')
            ok = False
        if not miss and not hit:
            print(f'  OK  {bid:24s} {name:30s} 引用 {len(refs):2d} 个 / 自定义 {len(own):2d} 个，全部在白名单内')
    return 0 if ok else 1


def main():
    W = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else pathlib.Path(__file__).resolve().parent.parent).resolve()
    only = sys.argv[2] if len(sys.argv) > 2 else None
    targets = [only] if only else EXPECTED
    rc = 0
    print('=== r26 DTS label 引用预检（防 dtc phandle_references FATAL）===')
    for b in targets:
        if check(W, b) != 0:
            rc = 1
    print('RESULT:', 'PASS' if rc == 0 else 'FAIL')
    return rc


if __name__ == '__main__':
    sys.exit(main())
