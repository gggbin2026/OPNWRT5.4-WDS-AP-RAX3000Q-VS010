#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R72 · workflow 逐 run 块「变量绑定」静态检查（纯标准库，零第三方依赖）

背景：#22（run 46793461240）3 个 job 的 make 全部成功，却挂在 #12 体检；
     根因是 `set -uo pipefail` 下引用了没定义的 $P → bash `unbound variable`
     → 整个 step 立即终止、连 ::error:: 都来不及打印。
     `bash -n` 查不出（那是运行时错误），PyYAML 也查不出。本脚本补这个洞。

用法：
    python3 scripts/check-workflow-vars.py .github/workflows/build.yml
    python3 scripts/check-workflow-vars.py --self-test
退出：0 = 全部 run 块变量已绑定；1 = 发现未绑定变量（逐条列出块名/行/变量）

原理（纯文本，不解析 YAML 语法）：
  · 按 `^\\s*- name:` 切块，取 `run: |` 之后的 shell 正文
  · 剥离单行注释与【单引号字符串】（避免 `HASH='$1$nwrt2026$...'` 误报）
  · 把 `${{ ... }}` 当成已替换的字面量，不再当变量
  · 引用集合 = `$NAME` / `${NAME...}`；赋值集合 = `NAME=`、`for NAME in`、
    `read NAME`、`while read NAME`、函数定义
  · 白名单 = workflow 顶层 `env:` 键 + 各 job/step 的 `env:` 键 +
    GitHub/RUNNER 内置 + shell 内置 + 常见位置参数
  · 未绑定 = 引用 − 赋值 − 白名单
"""
import re, sys, pathlib

GITHUB_BUILTINS = {
    # GitHub Actions 提供
    'GITHUB_WORKSPACE','GITHUB_STEP_SUMMARY','GITHUB_ENV','GITHUB_OUTPUT',
    'GITHUB_PATH','GITHUB_REPOSITORY','GITHUB_REPOSITORY_OWNER','GITHUB_RUN_ID',
    'GITHUB_RUN_NUMBER','GITHUB_ACTOR','GITHUB_REF','GITHUB_REF_NAME','GITHUB_SHA',
    'GITHUB_EVENT_NAME','GITHUB_EVENT_PATH','GITHUB_API_URL','GITHUB_SERVER_URL',
    'GITHUB_TOKEN','GH_TOKEN','GITHUB_ACTIONS','GITHUB_JOB','GITHUB_ACTION',
    'RUNNER_TEMP','RUNNER_TOOL_CACHE','RUNNER_OS','RUNNER_ARCH','RUNNER_NAME',
    'RUNNER_WORKSPACE','CI','TZ','HOME','PATH','PWD','OLDPWD','IFS','SHELL',
    'USER','LOGNAME','LANG','LC_ALL','TERM','TMPDIR','CDPATH','LINENO','RANDOM',
    'SECONDS','BASH_VERSION','BASH','BASHOPTS','SHELLOPTS','PIPESTATUS','FUNCNAME',
    'BASH_SOURCE','HOSTTYPE','MACHTYPE','OSTYPE','PPID','UID','EUID','?','!','$',
    '#','@','*','-','0','1','2','3','4','5','6','7','8','9',
}

def strip_lines(code):
    """去注释行 + 去单引号字符串（保留行结构，便于报行号）"""
    out=[]
    for line in code.splitlines():
        if line.lstrip().startswith('#'):
            out.append(''); continue
        # 单引号内的 $xxx 不是变量引用（典型：shadow hash）
        line=re.sub(r"'[^']*'", "''", line)
        out.append(line)
    return out

def analyze(text):
    # 顶层 / job 级 / step 级 env 键（YAML 缩进 2~12 空格的 KEY: VALUE）
    # R78.5：step 级 env 缩进 10 空格，原 {2,8} 漏掉 → 新 env 变量会被误判未绑定
    env_keys=set()
    for line in text.splitlines():
        m=re.match(r'^\s{2,12}([A-Z][A-Z0-9_]*):\s',line)
        if m and not line.lstrip().startswith('- '):
            env_keys.add(m.group(1))
    # 切 run 块
    starts=[m.start() for m in re.finditer(r'^\s*- name:',text,re.M)]
    problems=[]; blocks=0
    for i,st in enumerate(starts):
        en=starts[i+1] if i+1<len(starts) else len(text)
        blk=text[st:en]
        nm=re.search(r'- name:\s*(.+)',blk)
        name=nm.group(1).strip() if nm else f'block#{i+1}'
        run=re.search(r'^\s*run:\s*\|\s*$',blk,re.M)
        if not run: continue
        blocks+=1
        raw=blk[run.end():]
        # 去 YAML 缩进（取最小公共前导空格）
        body_lines=[]
        for l in raw.splitlines():
            if l.startswith('          '): l=l[10:]
            elif l.startswith('        '): l=l[8:]
            body_lines.append(l)
        lines=strip_lines('\n'.join(body_lines))
        code='\n'.join(lines)
        # GitHub 表达式在 shell 里是字面替换，不当变量
        code=re.sub(r'\$\{\{[^}]*\}\}','EXPR',code)
        assigned=set(re.findall(r'(?:^|[;&|(\s])([A-Za-z_][A-Za-z0-9_]*)\s*=',code))
        assigned|=set(re.findall(r'\bfor\s+([A-Za-z_][A-Za-z0-9_]*)\s+in',code))
        # R78.9：read 一次可绑定多个变量（如 `read -r id num concl`），
        # 老正则只抓第一个 → 把 $concl 误报成未绑定。这里抓整行所有标识符。
        for _m in re.finditer(r'\bread\s+([^\n;|&#]*)', code):
            _seg = re.sub(r'(?:^|\s)-[A-Za-z]+\b', ' ', _m.group(1))
            assigned |= set(re.findall(r'[A-Za-z_][A-Za-z0-9_]*', _seg))
        assigned|=set(re.findall(r'\bfunction\s+([A-Za-z_][A-Za-z0-9_]*)',code))
        # 引用：$NAME 或 ${NAME...}
        refs=set()
        for a,b in re.findall(r'\$\{([A-Za-z_][A-Za-z0-9_]*)[^}]*\}|\$([A-Za-z_][A-Za-z0-9_]*)',code):
            refs.add(a or b)
        unbound=sorted(r for r in refs if r not in assigned and r not in env_keys
                       and r not in GITHUB_BUILTINS and r!='EXPR')
        if unbound:
            # 找出每个变量第一次出现的行号
            for v in unbound:
                ln=next((n for n,l in enumerate(lines,1)
                         if re.search(r'\$\{?'+re.escape(v)+r'\b',l)), 0)
                problems.append((name,ln,v))
    return blocks,problems

def self_test():
    good="""name: t
env:
  TARGET: qualcommax/ipq50xx
jobs:
  build:
    steps:
      - name: ok
        run: |
          set -euo pipefail
          D='${{ matrix.device }}'; P='${{ matrix.profile }}'
          case "$P" in wds) echo "$D/${TARGET}" ;; esac
          HASH='$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.'
          read -r AA BB CC < /dev/null; echo "$CC" >/dev/null
"""
    bad=good.replace("P='${{ matrix.profile }}'","# 故意漏掉 P")
    b1,p1=analyze(good); b2,p2=analyze(bad)
    assert b1==1 and not p1, f'正例不该报错: {p1}'
    assert any(v=='P' for _,_,v in p2), f'反例应检出 P: {p2}'
    print('  self-test PASS：正例绿 / 漏 P 能检出 / shadow hash 不误报')

def main():
    if '--self-test' in sys.argv:
        self_test(); return 0
    path=sys.argv[1] if len(sys.argv)>1 else '.github/workflows/build.yml'
    text=pathlib.Path(path).read_text(encoding='utf-8')
    blocks,problems=analyze(text)
    print(f'[workflow-vars] 检查 {blocks} 个 run 块')
    if problems:
        for name,ln,v in problems:
            print(f'  FAIL  {name}  line {ln}: ${v} 未绑定（set -u 会直接终止 step）')
        print(f'[workflow-vars] FAIL：{len(problems)} 处未绑定变量')
        return 1
    print('[workflow-vars] PASS：所有 run 块变量已绑定（含 env 白名单）')
    return 0

if __name__=='__main__':
    sys.exit(main())
