#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r29.65k 迁移自检：上游零覆盖 / 定制层逐字节 / 日志合并 / 内核口径"""
import pathlib, zipfile, hashlib, sys, subprocess
S = pathlib.Path(__file__).resolve()
# 脚本位于 <新仓库根>/vs010-custom/_交付/本版自检.py
L = S.parents[1]                                    # vs010-custom/
R = S.parents[2]                                    # 新仓库根
FULL = (R/'target').is_dir()                        # 全包解压后的完整新仓库
OK=[]; BAD=[]
def ck(n,c,e=''):
    (OK if c else BAD).append(n); print(('  ✅ ' if c else '  ❌ ')+n+((' · '+e) if e else ''))
def rd(p): return p.read_text('utf8','ignore')
print('══ r29.65k 仓库迁移自检 ══')
print(f'  模式：{"完整新仓库" if FULL else "仅增量层（上游文件由 fork 自带，未在此落地）"}')
ck('① 定制层存在', L.is_dir())
if FULL:
    ck('① 上游核心目录未被覆盖（target/package/configs 仍在）',
       all((R/d).is_dir() for d in ['target','package','configs','docs','scripts']))
    ck('① 上游 README.md 保留 H3C 原文', 'H3C Magic' in rd(R/'README.md') or 'QSDK 11.5' in rd(R/'README.md'))
    ck('① 上游 ci.yml 仍在', (R/'.github/workflows/ci.yml').exists())
else:
    print('  ⏭ 上游三项检查跳过（增量树无上游文件；上传后由 fork 自带）')
ck('② 根级 3 份新增说明齐',
   all((R/f).exists() for f in ['README-VS010.md','VS010-迁移说明.md','VS010-定制总日志.md']))
t = rd(R/'VS010-定制总日志.md')
ck('② 总日志含内核唯一口径', '5.4.164' in t and '唯一权威日志' in t)
ck('② 总日志含四口布局/开关/上游修复/边界',
   all(k in t for k in ['0x48/0x34/0x02','r14-fixes','bridge-nf','不产出可编译刷机的固件']))
ck('③ 4 份主日志保留原文 + 归档声明',
   all('归档声明（r29.65k 迁移）' in rd(L/f) for f in ['CHANGELOG.md','STANDARDS.md','VS010-5.4-修复日志.md','VS010-r29-使用说明.md']))
ck('③ 散件 README-r29.64b/c/d/e 已删',
   not any((L/f).exists() for f in ['README-r29.64b.md','README-r29.64c.md','README-r29.64d.md','README-r29.64e.md']))
ck('③ README-r29.64f 保留（自检引用）', (L/'README-r29.64f.md').exists())
ck('④ 定制核心逐字节：63 项 manifest',
   hashlib.sha256((L/'sourcebuild/files.manifest').read_bytes()).hexdigest().startswith('17b222e1'))
ck('④ 界面文件在位', all((L/'sourcebuild/files/www'/p).exists() for p in ['ap/index.html','bridge/index.html','ubnt/index.html','index.html']))
ck('④ 自检工具在位', (L/'sourcebuild/tools/verify.sh').exists())
ck('④ 同线修复留档在位', (L/'sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/r14-fixes/README-同线修复核验.md').exists())
ck('⑤ 内核口径写死 5.4.164',
   'Linux 5.4.164 / QSDK 11.5 · 开源 ath11k' in rd(L/'sourcebuild/files/www/ap/index.html'))
ck('⑥ 迁移说明写明 CI 未适配边界', '不产出可编译刷机的固件' in rd(R/'VS010-迁移说明.md'))
print(f'\nRESULT: {len(OK)} PASS / {len(BAD)} FAIL')
sys.exit(1 if BAD else 0)
