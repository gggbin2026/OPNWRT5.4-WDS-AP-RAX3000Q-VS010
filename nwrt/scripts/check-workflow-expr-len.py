#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R78.5 · GitHub Actions「表达式长度 21000」硬门禁（纯标准库）

背景（#28 / run 47014233467）：
  `run: |` 里只要出现 GitHub 表达式插值，GitHub 会把**整段 shell 脚本**编译成
  一个表达式，硬上限 21000；超了就在解析阶段拒绝整个 workflow 文件
  → Startup failure、Total duration "–"、0 个 job、0 个 artifact，
  连 actionlint / bash -n / 变量绑定检查都查不出来（它们不看这个上限）。

本门禁：
  · 逐个 `run: |` 块算 UTF-8 字节数（中文比字符数更接近 GitHub 的计数）
  · 含插值且 >= 15000 字节 → FAIL（留 6000 余量，编译后形式比原文更长）
  · 不含插值 → 纯文本，GitHub 不做表达式长度校验，放行并打印实际字节
  · 顺带查全文件插值配对与单个表达式长度 < 21000
  · --self-test 构造超长含插值块，验证门禁真能拦下

用法：python3 scripts/check-workflow-expr-len.py [build.yml] [--self-test]
"""
import re, sys, pathlib

LIMIT_SOFT = 15000   # 含插值的 run 块告警/阻断线（GitHub 硬线 21000）
LIMIT_HARD = 21000   # GitHub Actions 表达式硬上限

def run_blocks(text):
    """返回 [(run 所在行号, 块正文, 字节数)]"""
    ls = text.splitlines(True)
    out, k = [], 0
    while k < len(ls):
        m = re.match(r'^(\s*)run:\s*\|\s*$', ls[k])
        if not m:
            k += 1; continue
        base = len(m.group(1)); j = k + 1; body = []
        while j < len(ls):
            l = ls[j]
            ind = len(l) - len(l.lstrip())
            if l.strip() == '' or ind > base:
                body.append(l); j += 1
            else:
                break
        b = ''.join(body)
        out.append((k + 1, b, len(b.encode('utf-8'))))
        k = j
    return out

def check(path):
    text = pathlib.Path(path).read_text(encoding='utf-8')
    blocks = run_blocks(text)
    expr_n = len(re.findall(r'\$\{\{', text))
    close_n = len(re.findall(r'\}\}', text))
    errs = []
    if expr_n != close_n:
        errs.append(f'插值配对不齐：开 {expr_n} / 闭 {close_n}')
    # 单个表达式长度
    for m in re.finditer(r'\$\{\{(.*?)\}\}', text, re.S):
        if len(m.group(0).encode('utf-8')) >= LIMIT_HARD:
            errs.append(f'单个表达式 {len(m.group(0))} 字符，逼近/超过 {LIMIT_HARD}')
    print(f'  workflow: {path}  共 {len(blocks)} 个 run 块  插值 {expr_n} 处')
    print(f'  {"块起点":>8} {"字节":>8}  插值  判定')
    for line, body, n in blocks:
        has = '${{'
        cnt = body.count(has)
        if cnt and n >= LIMIT_SOFT:
            verdict = f'❌ FAIL（{cnt} 个插值 + {n} 字节 ≥ {LIMIT_SOFT}）'
            errs.append(f'L{line} run 块 {n} 字节含 {cnt} 个插值 → #28 同源')
        elif cnt:
            verdict = f'✅ OK（{cnt} 个插值，余量 {LIMIT_SOFT-n} 字节）'
        else:
            verdict = '✅ OK（纯文本，无表达式长度限制）'
        print(f'  L{line:>6} {n:>8}  {cnt:>4}  {verdict}')
    return errs

def self_test():
    fake = 'x' * 16000
    blk = '      - name: t\n        run: |\n          set -eu\n          echo "${{ matrix.device }}"\n' + ''.join(
        f'          # {fake[i:i+100]}\n' for i in range(0, 16000, 100))
    errs = check_text(blk, 'self-test')
    ok = any('FAIL' in e or '同源' in e for e in errs)
    print('  [self-test] 超长含插值块被拦下:', 'YES' if ok else 'NO')
    # 纯文本超长应放行
    clean = blk.replace('${{ matrix.device }}', '$DEVICE')
    e2 = check_text(clean, 'self-test-clean')
    ok2 = not any('同源' in e for e in e2)
    print('  [self-test] 同样长度纯文本放行:', 'YES' if ok2 else 'NO')
    return 0 if (ok and ok2) else 1

def check_text(text, label):
    import tempfile, os
    p = pathlib.Path(tempfile.mktemp(suffix='.yml'))
    p.write_text(text, encoding='utf-8')
    try: return check(p)
    finally: p.unlink(missing_ok=True)

if __name__ == '__main__':
    if '--self-test' in sys.argv:
        sys.exit(self_test())
    path = next((a for a in sys.argv[1:] if not a.startswith('--')),
                str(pathlib.Path(__file__).resolve().parent.parent / '.github/workflows/build.yml'))
    errs = check(path)
    if errs:
        print('\n  ❌ FAIL：')
        for e in errs: print('    -', e)
        print('  修法：把该 run 块里的 GitHub 插值移到 step 的 env:，脚本读 $NAME；')
        print('        或把长脚本拆成 .github/scripts/*.sh 由 run 调用。')
        sys.exit(1)
    print(f'\n  ✅ PASS：无含插值的超长 run 块（软线 {LIMIT_SOFT} / GitHub 硬线 {LIMIT_HARD}）')
    sys.exit(0)
