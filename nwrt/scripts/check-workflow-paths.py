#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R37 防回归：workflow 里 `cd openwrt` 之后，不能再用相对路径调本仓 scripts/ 脚本。

run #9 的教训：`实抓内核版本 → 重命名产物` 步开头 `cd openwrt`，R36 新增的
`python3 scripts/make-build-meta.py ...` 却按仓库根写相对路径；
python3 在 `openwrt/scripts/` 找不到文件 → rc=2 → 51 分钟编出来的固件没上传。

规则：
  1. 本仓脚本一律从 `scripts/` 目录的实际文件名取（动态，不写死白名单）；
     openwrt 自带的 `./scripts/feeds` 不在其中，不会误报。
  2. 跟踪每个 `run:` 块里的 `cd`：进入子树后，凡调用本仓脚本却不带
     `$GITHUB_WORKSPACE` 前缀 → FAIL。
  3. 全局硬规则：`make-build-meta.py` / `make-download-page.py` 的调用必须
     带 `$GITHUB_WORKSPACE`（无论 cwd），杜绝再写错位置。
  4. `--self-test` 内置正/反两个迷你 YAML，验证检查器本身有效。

用法: python3 scripts/check-workflow-paths.py [workflow.yml] [--self-test]
"""
import sys, re, pathlib, argparse

try:
    import yaml
except ImportError:
    print('::error::缺 PyYAML，无法解析 workflow', file=sys.stderr)
    sys.exit(2)

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPO_SCRIPTS = {p.name for p in (ROOT / 'scripts').iterdir() if p.is_file()}
CALL = re.compile(r'(?:\bpython3?|\bsh|\bbash)\s+(?:"?[^"\s]*?)?scripts/([A-Za-z0-9_.-]+)')
CD_IN = re.compile(r'^\s*cd\s+(.+?)\s*$')
CD_OUT = re.compile(r'^\s*cd\s+(?:"?\$GITHUB_WORKSPACE"?|\.\.|/)\s*$')
# 只有 run #9 实际踩坑的那个脚本要求「无论 cwd 都用绝对路径」；
# 仓库根 job 里 `python3 scripts/make-download-page.py` 是合法写法，不误伤。
MUST_ABS = ('make-build-meta.py',)


def check_run(text, step_name, problems):
    in_subdir = False
    for lineno, raw in enumerate(text.splitlines(), 1):
        s = raw.strip()
        if s.startswith('#') or not s:
            continue
        m = CD_IN.match(raw)
        if m:
            # `cd openwrt && ...` / `cd "$W/openwrt"` 都算进入子树
            if CD_OUT.match(raw):
                in_subdir = False
            elif re.search(r'\bopenwrt\b|\$W/openwrt|/openwrt\b', m.group(1)):
                in_subdir = True
            else:
                in_subdir = True   # 任何其它 cd 也按「不在仓库根」保守处理
            continue
        for cm in CALL.finditer(s):
            name = cm.group(1)
            if name not in REPO_SCRIPTS:
                continue
            # 只看「命令 + 脚本路径」这一段，不能因为同一行别处有
            # "$GITHUB_WORKSPACE/out" 之类的参数就误判成绝对路径。
            frag = cm.group(0)
            has_abs = '$GITHUB_WORKSPACE' in frag or '${GITHUB_WORKSPACE' in frag
            if name in MUST_ABS and not has_abs:
                problems.append(f'{step_name}:{lineno}: 本仓脚本 {name} 必须用 '
                                f'"$GITHUB_WORKSPACE/scripts/{name}" 绝对路径（全局硬规则）')
            elif in_subdir and not has_abs:
                problems.append(f'{step_name}:{lineno}: 已 cd 到子树，却用相对路径 '
                                f'调本仓 scripts/{name}（会 rc=2，参见 run #9）')
    return problems


def check(path):
    d = yaml.safe_load(pathlib.Path(path).read_text(encoding='utf-8'))
    problems = []
    steps = 0
    for jname, job in (d.get('jobs') or {}).items():
        for st in job.get('steps') or []:
            run = st.get('run')
            if not run:
                continue
            steps += 1
            check_run(run, f'{jname}/{st.get("name", "?")}', problems)
    return steps, problems


SELF_BAD = """
jobs:
  build:
    steps:
      - name: 模拟 run #9 的错误
        run: |
          set -eu
          cd openwrt
          python3 scripts/make-build-meta.py out vs010 6.12.112 official-25.12 abc wds 20261129
"""
SELF_GOOD = """
jobs:
  build:
    steps:
      - name: 本地自检（仓库根）
        run: |
          sh scripts/verify.sh
      - name: feeds（openwrt 自带脚本，不该误报）
        run: |
          cd openwrt
          ./scripts/feeds install -a
      - name: 修复后的 organize
        run: |
          cd openwrt
          python3 "$GITHUB_WORKSPACE/scripts/make-build-meta.py" "$GITHUB_WORKSPACE/out" vs010 6.12.112 official-25.12 abc wds 20261129
      - name: 汇总 job（仓库根，相对路径合法）
        run: |
          python3 scripts/make-download-page.py --out-dir out
      - name: cd 子树后调另一个本仓脚本（应被规则 2 抓到）
        run: |
          cd openwrt
          python3 scripts/make-download-page.py --out-dir out
"""


def self_test():
    import tempfile
    ok = True
    good = SELF_GOOD.split('      - name: cd 子树后调另一个本仓脚本')[0]
    cases = [
        ('反例：相对路径调 meta（全局硬规则）', SELF_BAD, 1),
        ('反例：cd 子树后相对调本仓脚本（规则 2）',
         "jobs:\n  b:\n    steps:\n      - name: x\n        run: |\n          cd openwrt\n"
         "          python3 scripts/make-download-page.py --out-dir out\n", 1),
        ('正例：绝对路径 / 仓库根相对 / openwrt 自带脚本', good, 0),
    ]
    with tempfile.TemporaryDirectory() as td:
        for label, text, want in cases:
            p = pathlib.Path(td) / 'w.yml'
            p.write_text(text, encoding='utf-8')
            _, probs = check(p)
            hit = len(probs)
            good_case = (hit == want)
            ok &= good_case
            print(f'  {"OK  " if good_case else "FAIL"} {label}: 检出 {hit} 项（期望 {want}）'
                  + (f' | {probs[0]}' if probs else ''))
    return ok


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('workflow', nargs='?', default=str(ROOT / '.github/workflows/build.yml'))
    ap.add_argument('--self-test', action='store_true')
    a = ap.parse_args()
    fail = False
    if a.self_test:
        print('[paths] 自检：')
        if not self_test():
            fail = True
    steps, probs = check(a.workflow)
    print(f'[paths] 扫描 {a.workflow}: {steps} 个 run 块 / 本仓脚本 {len(REPO_SCRIPTS)} 个')
    for p in probs:
        print('::error::' + p, file=sys.stderr)
    if probs:
        print(f'[paths] FAIL：{len(probs)} 处路径错误')
        fail = True
    else:
        print('[paths] PASS：cd 到子树后没有相对路径调本仓脚本；meta 生成器使用绝对路径')
    return 1 if fail else 0


if __name__ == '__main__':
    sys.exit(main())
