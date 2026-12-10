#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R78.9 回归：mock gh CLI，真跑「手工脚本」与「workflow 内联清理」两份实现。

验证：只保留最近 5 条、当前 run 不删、进行中不删、DELETE 幂等、
dry-run 不删、KEEP_RUNS / KEEP_LAST_SUCCESS 覆盖、set -e 下不提前终止。
"""
import pathlib, yaml, re, subprocess, tempfile, shutil, os, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
WF = yaml.safe_load((ROOT/'.github/workflows/build.yml').read_text())
STAMP = WF['jobs']['stamp']
INLINE = [x for x in STAMP['steps'] if '自动清理历史运行条目' in str(x.get('name',''))][0]
SCRIPT = ROOT/'scripts/prune-runs.sh'

P=[];F=[]
def ok(n,c,d=''):
    if c: P.append(n); print('  PASS ',n)
    else: F.append(n); print('  FAIL ',n,'|',str(d)[:240].replace('\n',' '))

# 12 条 run：前 5 保留；第 8 位是另一条进行中；第 6 位是 success（测 KEEP_LAST_SUCCESS）
ROWS = [
 ('300','30',''),          # 当前 run（in_progress）
 ('290','29','failure'),
 ('280','28','cancelled'),
 ('270','27','startup_failure'),
 ('260','26','success'),
 ('210','21','success'),    # 第 6 位：默认删，KEEP_LAST_SUCCESS=1 时保住
 ('200','20','success'),
 ('190','19',''),           # 第 8 位：别的进行中 → 永不删
 ('180','18','failure'),
 ('170','17','cancelled'),
 ('160','16','success'),
 ('150','15','failure'),
]
EXPECT_DEL = {'210','200','180','170','160','150'}

def make_mock(d):
    """假 gh：列表从 $MOCK_TSV 读，DELETE 记录到 $DELETE_LOG"""
    gh = d/'gh'
    gh.write_text('''#!/bin/sh
for a in "$@"; do :; done
case "$1" in
  api)
    if echo "$2" | grep -q 'actions/runs?'; then cat "$MOCK_TSV"; exit 0; fi
    if [ "$2" = "-X" ] && [ "$3" = "DELETE" ]; then
      echo "$4" >> "$DELETE_LOG"
      echo "$GH_TOKEN" > "$TOKEN_USED"
      if [ -n "$MOCK_404" ] && echo "$4" | grep -q "$MOCK_404"; then
        echo "HTTP 403: Resource not accessible by integration" >&2; exit 1; fi
      if [ -n "$MOCK_ALL_FAIL" ]; then
        echo "HTTP 403: Resource not accessible by integration" >&2; exit 1; fi
      exit 0
    fi
    exit 1 ;;
  *) exit 1 ;;
esac
''')
    gh.chmod(0o755)

def run_impl(kind, keep=5, keep_success=0, cur='300', rows=None,
             apply=True, fail404='', shell='sh', all_fail='', pat=''):
    d = pathlib.Path(tempfile.mkdtemp(prefix='nwrt-r789-'))
    try:
        make_mock(d)
        (d/'runs.tsv').write_text(''.join('\t'.join(r)+'\n' for r in (rows or ROWS)))
        (d/'del.log').write_text(''); (d/'token.log').write_text('')
        env=os.environ.copy()
        env.update(PATH=str(d)+os.pathsep+env['PATH'], MOCK_TSV=str(d/'runs.tsv'),
                   DELETE_LOG=str(d/'del.log'), MOCK_404=fail404, MOCK_ALL_FAIL=all_fail,
                   GITHUB_REPOSITORY='o/r', GITHUB_RUN_ID=cur, GH_TOKEN='fake',
                   TOKEN_USED=str(d/'token.log'),
                   KEEP_RUNS=str(keep), KEEP_LAST_SUCCESS=str(keep_success))
        if pat: env['ACTIONS_CLEANUP_TOKEN']=pat
        if kind=='script':
            cmd=[shell,str(SCRIPT)]+(['--apply'] if apply else [])
            r=subprocess.run(cmd,cwd=d,env=env,capture_output=True,text=True,timeout=90)
        else:
            code=INLINE['run'].replace('${{ secrets.GITHUB_TOKEN }}','fake')
            exe='bash' if shell=='sh' else shell
            r=subprocess.run([exe,'-e','-o','pipefail','-c',code],cwd=d,env=env,
                             capture_output=True,text=True,timeout=90)
        deleted=[x.rsplit('/',1)[-1] for x in (d/'del.log').read_text().splitlines() if x.strip()]
        return r, set(deleted), (d/'token.log').read_text().strip().splitlines()[-1:] 
    finally:
        shutil.rmtree(d,ignore_errors=True)

print('=== R78.9 自动清理回归（mock gh 真跑）===')
# 静态约束
ok('① 顶层 permissions 含 actions: write（删 run 必需）',
   WF['permissions'].get('actions')=='write')
ok('② 清理 step continue-on-error（绝不阻断编译）',
   INLINE.get('continue-on-error') is True)
ok('③ stamp 无 needs → 每次编译、哪怕失败也执行',
   'needs' not in STAMP)
ok('④ KEEP_RUNS=5 且 stamp 两个 step 合并（无重复键）',
   INLINE['env'].get('KEEP_RUNS')==5 and len(STAMP['steps'])==2
   and list(STAMP.get('outputs',{}))==['build_stamp','build_time'])

# 手工脚本
r,dl,_tk=run_impl('script',apply=True)
ok('⑤ 手工 --apply：删除集合精确 = 第6位起的所有已结束 run',
   r.returncode==0 and dl==EXPECT_DEL, 'rc=%d del=%s out=%s'%(r.returncode,sorted(dl),r.stdout[-160:]))
ok('⑥ 当前 run(300) 与另一条进行中(190) 都没被删',
   '300' not in dl and '190' not in dl, sorted(dl))
r,dl,_tk=run_impl('script',apply=False)
ok('⑦ dry-run 一个都不删',r.returncode==0 and dl==set(),sorted(dl))
r,dl,_tk=run_impl('script',keep=3)
ok('⑧ KEEP_RUNS=3 覆盖生效',r.returncode==0 and len(dl)>len(EXPECT_DEL),'del=%d'%len(dl))
r,dl,_tk=run_impl('script',keep_success=1)
ok('⑨ KEEP_LAST_SUCCESS=1 保住首个将被删的成功 run',
   r.returncode==0 and '210' not in dl and dl==EXPECT_DEL-{'210'}, sorted(dl))

# workflow 内联实现（bash -e -o pipefail，与 GitHub 默认一致）
r,dl,_tk=run_impl('inline')
ok('⑩ ★ workflow 内联清理真跑：删除集合精确一致',
   r.returncode==0 and dl==EXPECT_DEL, 'rc=%d del=%s out=%s err=%s'%(
       r.returncode,sorted(dl),r.stdout[-160:],r.stderr[-160:]))
r,dl,_tk=run_impl('inline',fail404='180')
ok('⑪ DELETE 报 404 也不提前终止（set -e 安全）',
   r.returncode==0 and '[prune] 共' in r.stdout, 'rc=%d out=%s'%(r.returncode,r.stdout[-160:]))
r,dl,_tk=run_impl('inline',rows=ROWS[:5])
ok('⑫ 幂等：已经只剩 5 条时不删任何东西',
   r.returncode==0 and dl==set(), sorted(dl))
ok('⑬ 两份实现关键口径一致（CUR / 空 concl / DELETE 幂等 / KEEP）',
   all(k in INLINE['run'] for k in ['"$CUR"',"case \"$concl\"",'actions/runs/$id','KEEP_RUNS'])
   and all(k in SCRIPT.read_text() for k in ['"$CUR"','KEEP_RUNS','case "$concl"','|| true']))

# R78.10：失败可见 + PAT 兜底
r,dl,_=run_impl('inline', all_fail='1')
out=r.stdout
ok('⑭ ★ DELETE 全 403 时错误原因可见（不再静默）',
   r.returncode==0 and 'HTTP 403' in out and '删除失败' in out
   and '0 条被删' in out and 'actions: write' in out, out[-220:])
r,dl,tk=run_impl('inline', pat='pat-actions-write')
ok('⑮ ★ ACTIONS_CLEANUP_TOKEN（PAT）优先于 GITHUB_TOKEN',
   r.returncode==0 and dl==EXPECT_DEL and tk==['pat-actions-write'], str(tk)+' '+r.stdout[-120:])
r,dl,tk=run_impl('script', pat='pat-actions-write')
ok('⑯ 手工脚本同样支持 PAT 兜底',
   r.returncode==0 and dl==EXPECT_DEL and tk==['pat-actions-write'], str(tk)+' '+r.stdout[-120:])
ok('⑰ workflow 与手工脚本都打印 0 条被删的修复指引',
   all('ACTIONS_CLEANUP_TOKEN' in x for x in [
       (ROOT/'scripts/prune-runs.sh').read_text(),
       [s2 for s2 in WF['jobs']['stamp']['steps'] if '自动清理' in str(s2.get('name',''))][0]['run']]))
ok('⑱ 变量绑定检查器（新 TOKEN / shown / ACTIONS_CLEANUP_TOKEN）',
   subprocess.run([sys.executable,'scripts/check-workflow-vars.py','.github/workflows/build.yml'],
                  cwd=ROOT,capture_output=True,text=True).returncode==0)

print('\n=== 汇总 ===')
print('  '+('✅ ALL PASS (%d 条断言)'%len(P) if not F else '❌ FAIL: '+', '.join(F)))
sys.exit(0 if not F else 1)
