#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R238 · 编译条目自动清理自检桩（离线 fixture，零联网、零删除、非常驻）。

用 tools/keep-five-runs.py 的 KEEP5_FIXTURE / KEEP5_DRY 模式，复现线上 19 条形态，
逐项核验「保留最新 5 / 当前 run 不动 / 进行中不删 / 删除失败忽略 / exit 0」。
"""
import json, os, pathlib, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPT = ROOT/'tools/keep-five-runs.py'
fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)

def rows(n, cur=None, progressing=()):
    out=[]
    for k in range(n,0,-1):
        out.append({'id':50000000000+k,'run_number':k,
                    'created_at':'2026-12-%02dT%02d:00:00Z'%(20+(k//100)%2, k%24),
                    'status':'in_progress' if k in progressing else 'completed',
                    'conclusion':'success'})
    return out

def run(fix, keep=5, cur='', extra=None):
    with tempfile.TemporaryDirectory(prefix='r238-k5-') as td:
        p=pathlib.Path(td)/'runs.json'; p.write_text(json.dumps(fix),'utf8')
        env=dict(os.environ,KEEP5_FIXTURE=str(p),KEEP5_DRY='1',KEEP_RUNS=str(keep),GITHUB_RUN_ID=cur,
                 GITHUB_REPOSITORY='gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010')
        env.pop('GH_TOKEN',None); env.pop('GITHUB_TOKEN',None)
        r=subprocess.run([sys.executable,str(SCRIPT)],capture_output=True,text=True,env=env)
        return r

print('--- 1. 线上 19 条形态（#19 in_progress = 当前 run）---',flush=True)
fix=rows(19,progressing=(19,)); cur=str(50000000000+19)
r=run({'workflow_runs':fix},cur=cur)
o=r.stdout
ck(r.returncode==0,'线上形态 cleanup exit=0（永不阻断编译）',r.stderr[-200:])
ck(o.count('[keep5] 拟删 ' )==14,'19 条 → 拟删 14 条',str(o.count('[keep5] 拟删 ')))
ck('保留 5 条（含当前 run %s）'%cur in o,'保留最新 5 条且含当前 run')
ck('#19 (50000000019)' not in o.replace('线上 19 条','') or '[keep5] 拟删 #19' not in o,
   '当前 run #19 不在删除清单')
ck('[keep5] 拟删 #18' not in o and '[keep5] 拟删 #15' not in o and '[keep5] 拟拆 #14' not in o
   and '[keep5] 拟删 #14' in o,
   '最新 5 条 #19~#15 全保留、#14 起才删')
ck('进行中跳过 0' in o and 'in_progress' not in o, '进行中条目不被当普通历史条目误删')

print('--- 2. 当前 run 在最老位置也强制保留（6.18 keep-five.sh 同款）---',flush=True)
r=run({'workflow_runs':rows(9)},cur=str(50000000000+1))
o=r.stdout
ck(r.returncode==0 and '[keep5] 拟删 #1 ' not in o,'当前 run #1 强制保留（不在最新 5 也换进来）')
ck(o.count('[keep5] 拟删 ')==4,'9 条 → 删 4、保留 5',str(o.count('[keep5] 拟删 ')))

print('--- 3. 恰好 5 / 少于 5 条不删任何条目 ---',flush=True)
for n in (5,3):
    r=run({'workflow_runs':rows(n)})
    ck(r.returncode==0 and '[keep5] 拟删 ' not in r.stdout,'%d 条 → 0 删除（不误删）'%n)

print('--- 4. KEEP 可配置 + 历史进行中条目跳过 ---',flush=True)
r=run({'workflow_runs':rows(10,progressing=(4,))},keep=3)
o=r.stdout
ck(r.returncode==0 and '保留 3 条' in o,'KEEP=3 生效')
ck('[keep5] 拟删 #4 ' not in o and '进行中跳过 1' in o,'历史 in_progress 条目跳过不删')

print('--- 5. 无 token 时跳过但 exit 0（不阻断编译）---',flush=True)
with tempfile.TemporaryDirectory(prefix='r238-k5-') as td:
    env=dict(os.environ); env.pop('KEEP5_FIXTURE',None); env.pop('KEEP5_DRY',None)
    env.pop('GH_TOKEN',None); env.pop('GITHUB_TOKEN',None)
    r=subprocess.run([sys.executable,str(SCRIPT)],capture_output=True,text=True,env=env)
    ck(r.returncode==0 and '无 GH_TOKEN' in r.stdout,'无 token 明确跳过且 exit=0')

print('--- 6. 脚本语法与 workflow 接线 ---',flush=True)
ck(subprocess.run([sys.executable,'-m','py_compile',str(SCRIPT)]).returncode==0,'keep-five-runs.py py_compile OK')
wf=(ROOT/'.github/workflows/build.yml').read_text('utf8')
ck('keep-five-runs.py' in wf and 'meta:' in wf and 'actions: write' in wf,
   'workflow 已接 meta job / actions: write / keep-five-runs.py')
ck('continue-on-error: true' in wf and 'secrets.GITHUB_TOKEN' in wf,
   'meta job 总在跑且用 CI 自带 GITHUB_TOKEN（6.18 同款）')
ck('needs: meta' in wf,'build 依赖 meta（清理先跑）')
seg=wf.split('  build:')[0]
ck('actions/checkout@v4' in seg,'meta job 先 checkout（否则 GITHUB_WORKSPACE 无清理脚本，清理永远不执行）')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
