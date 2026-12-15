#!/usr/bin/env python3
# -*- coding: utf-8 -*-
r"""
r29.65cd · workflow 续行注释护栏（只读 / 不联网；check-all.sh 挂载）

#33 六个 build 全在 step 17「Load custom configuration + DIY part 2」exit 127：
`python3 ... \\` 的续行中间插了 3 行 `#` 注释，shell 把 `\`+换行删掉后
首个注释行吞进 python3 命令行，后续 `--profile 'false'` 变成独立命令 →
`--profile: command not found`，rc=127，make 根本没开始。

本护栏扫所有 `.github/workflows/*.yml` 的 `run: |` 块：
  ① 任何以 `\` 结尾的行，其后紧跟注释行（可连续多行）→ 判红
  ② 注释后首个实际行若以 `-` 或 `--` 开头（典型参数行）→ 特别提示 exit 127 风险
  ③ 负例真跑：临时副本注回一段续行注释，护栏必须能拦
  ④ 不改 workflow、不写缓存；配合 r29.65cc 立的「CI 同口径复验」规矩
"""
import pathlib
import shutil
import sys
import tempfile

R = pathlib.Path(__file__).resolve().parent.parent.parent.parent  # 仓库根
WF_DIR = R / '.github/workflows'


def scan(root):
    bad = []
    d = root / '.github/workflows'
    if not d.is_dir():
        return ['缺 .github/workflows/ 目录']
    for f in sorted(d.glob('*.yml')):
        lines = f.read_text('utf-8').splitlines()
        in_run = False
        for i, l in enumerate(lines):
            st = l.strip()
            # 只检查 run: | 块（缩进 >= 8 的脚本体），不误伤 YAML 顶层注释
            if st.startswith('run: |'):
                in_run = True
                continue
            if in_run and l and not l.startswith(' ' * 8) and st and not st.startswith('#'):
                in_run = False
            if not in_run:
                continue
            if not l.rstrip().endswith('\\'):
                continue
            j = i + 1
            comments = []
            while j < len(lines) and lines[j].strip().startswith('#'):
                comments.append(lines[j].strip())
                j += 1
            if comments:
                nxt = lines[j].strip() if j < len(lines) else ''
                hint = '；后续参数行会变成独立命令 → exit 127' if nxt.startswith('--') or (nxt.startswith('-') and len(nxt) > 1) else ''
                bad.append('%s:%d 续行符后紧跟 %d 行注释%s（注回负例同款）'
                           % (f.name, i + 1, len(comments), hint))
    return bad


def negative(root):
    out = []
    with tempfile.TemporaryDirectory() as td:
        T = pathlib.Path(td)
        (T / '.github/workflows').mkdir(parents=True)
        src = root / '.github/workflows/vs010-build.yml'
        p = T / '.github/workflows/probe.yml'
        p.write_text('''jobs:
  x:
    steps:
      - name: probe
        run: |
        echo ok \\
          # 注回的续行注释
          --profile 'false'
''', 'utf-8')
        out.append(('注回续行注释', any('续行符后紧跟' in x for x in scan(T))))
        # 合法态：注释在命令之前
        p.write_text('''jobs:
  x:
    steps:
      - name: probe
        run: |
        # 合法注释在命令之前
        echo ok \\
          --profile 'false'
''', 'utf-8')
        out.append(('合法态应放行', not scan(T)))
    return out


def main():
    bad = scan(R)
    print('WORKFLOW-CONTINUATION: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    for x in bad:
        print('  🔴', x)
    if not bad:
        neg = negative(R)
        for name, ok in neg:
            if not ok:
                bad.append('负例未拦住：' + name)
            print('  负例 %-18s → %s' % (name, '已拦 ✅' if ok else '未拦 🔴'))
        print('  扫过 %d 个 workflow / 续行注释 0 处 / step 数未动' % len(list(WF_DIR.glob('*.yml'))))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    sys.exit(main())
