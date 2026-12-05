#!/usr/bin/env python3
# VS010-5.4 r29.65x 本版自检（仓库根执行，只读，离线）
import pathlib,hashlib,subprocess,sys,json,re
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'; B=R/'vs010-custom/reference/boards'
sha=lambda b:hashlib.sha256(b).hexdigest()
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count("default: 'ported-3000d-5.4'")==1
assert WF.count("github.event.inputs.board_bdf || 'ported-3000d-5.4'")==2
assert "default: 'official-3000d'" not in WF
assert "options: ['stable', 'official-3000d', 'official-all', 'ported-3000d-5.4']" in WF
assert "'stable', 'official-3000d', 'official-all'" in WF
assert '`ported-3000d-5.4` ✅ 默认' in WF and '`official-3000d` ✅ 默认' not in WF
assert '上游树已自带' in WF and 'git apply --reverse --check' in WF
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
UF=(S/'tools/upstream-first.py').read_text()
assert re.search(r'^import sys, pathlib, re$',UF,re.M) and '    import re\n' not in UF
APP=(S/'tools/apply-official-bdf.py').read_text()
assert 'names=sorted({t[0] for d in TARGETS for t in TARGETS[d]})' in APP
assert 'ported-3000d-5.4' in (S/'tools/vs010-bdf-check').read_text()
for n in ['README.md','README-VS010.md','VS010-定制总日志.md','vs010-custom/reference/boards/README.md',
          'vs010-custom/reference/boards/mr3000d-ci/5.4-line/README.md']:
    s=(R/n).read_text(); assert 'r29.65x' in s or 'ported-3000d-5.4' in s,n
    assert '`official-3000d`（默认）' not in s,n
MAN=(B/'MANIFEST.sha256').read_text(encoding='utf-8')
rows=[l for l in MAN.splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
for l in rows:
    p=l.split(None,3); b=(B/p[2]).read_bytes(); assert len(b)==int(p[1]) and sha(b)==p[0],p[2]
r=subprocess.run([sys.executable,str(B/'fetch-board-assets.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '全部一致' in r.stdout
r=subprocess.run([sys.executable,str(B/'mr3000d-ci/5.4-line/build-3000d-5.4-bdf.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '0 项异常' in r.stdout
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==63
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238
b2=json.loads((S/'release/boards.json').read_text()); assert len(b2['boards'])==3 and b2['kernel']=='5.4.164'
assert sha((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).startswith('781df06c8855')
print('VS010-5.4 r29.65x 自检 PASS：默认 5.4 档 / 补丁双保险 / 30 份备份 / 编译链零漂移')
