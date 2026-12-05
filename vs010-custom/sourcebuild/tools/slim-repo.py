#!/usr/bin/env python3
# VS010-5.4 r29.65ab · 仓库精简（dry-run 默认；--apply 才真删；幂等可重复跑）
# 🔴 只删「根级 OpenWrt 上游源码树」：编译期源码由 workflow 每次 git clone
#    直系上游获得，仓库根级这份 9364 项从未被编译读取。
# ★ r29.65ad：_交付/（仓库根）与 vs010-custom/_交付/ 已按用户要求移除，
#    两者都进删集（幂等：已删则 0 项），且 verify.sh 不再在仓库里重建。
# 🔴 真正保留块：ATR文件/（6 项）、vs010-custom/reference/（130 项）、
#    vs010-custom/sourcebuild/ 整个定制层、README_EN.md、编译入口、四份主文档。
import argparse,pathlib,sys,shutil
DROP_DIRS=['target','package','tools','toolchain','scripts','include','config','configs',
           'tests','LICENSES','rt3000-machine-b','rt3000-machine-c','_交付']
DROP_INNER=['vs010-custom/_交付']
DROP_FILES=['.github/workflows/ci.yml','BSDmakefile','Config.in','Makefile',
            'feeds.conf.default','rules.mk','version','version.date','COPYING']
KEEP_EXACT={'README_EN.md','README.md','README-VS010.md','VS010-定制总日志.md',
            'VS010-迁移说明.md','.gitattributes','.gitignore',
            '.github/workflows/vs010-build.yml'}
KEEP_PREFIX=('vs010-custom/sourcebuild/','vs010-custom/reference/','vs010-custom/docs/',
             'vs010-custom/demo/','ATR文件/')
def targets(R):
    out=[]
    for d in DROP_DIRS:
        p=R/d
        if p.is_dir(): out.append(('dir',p))
    for f in DROP_FILES:
        p=R/f
        if p.is_file(): out.append(('file',p))
    for d in DROP_INNER:
        p=R/d
        if p.is_dir(): out.append(('dir',p))
    for t,p in out:
        rel=p.relative_to(R).as_posix()
        assert not rel.startswith(KEEP_PREFIX),'护栏触发（保留块）：'+rel
        assert not rel.startswith('vs010-custom/') or rel.startswith(KEEP_PREFIX) or rel in ('vs010-custom/_交付',),'护栏触发（定制层）：'+rel
        assert rel not in KEEP_EXACT,'护栏触发（主文档/编译入口）：'+rel
        assert not rel.startswith('vs010-custom/reference/'),'护栏触发（reference）：'+rel
    return out
def main():
    a=argparse.ArgumentParser(); a.add_argument('--root',default='.'); a.add_argument('--apply',action='store_true')
    x=a.parse_args(); R=pathlib.Path(x.root).resolve()
    ts=targets(R)
    files=[]
    for t,p in ts:
        files += [q for q in p.rglob('*') if q.is_file()] if t=='dir' else [p]
    size=sum(q.stat().st_size for q in files)
    if not x.apply:
        print('[slim] dry-run：可删 %d 个文件 / %.2f MiB（%d 个顶层项）'%(len(files),size/1048576,len(ts)))
        for t,p in ts[:18]: print('  -',p.relative_to(R))
        if len(ts)>18: print('  ... 其余 %d 项'%(len(ts)-18))
        print('[slim] 删除：根级上游树 + 两个 _交付/；保留：ATR文件/ · reference/ · sourcebuild/ · README_EN.md · 编译入口')
        return 0
    n=0
    for t,p in ts:
        if t=='dir': shutil.rmtree(p,ignore_errors=True)
        else:
            try: p.unlink(); n+=1
            except FileNotFoundError: pass
    print('[slim] --apply：已删 %d 个顶层项 / %d 个散文件；两个 _交付/ 已清，ATR/reference/sourcebuild 原样保留'%(len(ts),n))
    print('[slim] 二次运行 dry-run 应报「可删 0 个文件」（幂等）')
    return 0
if __name__=='__main__': sys.exit(main())
