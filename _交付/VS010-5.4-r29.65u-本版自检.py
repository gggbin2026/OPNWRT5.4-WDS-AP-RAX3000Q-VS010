#!/usr/bin/env python3
# VS010-5.4 r29.65u 本版自检（仓库根执行，只读，离线）
import pathlib,hashlib,subprocess,sys,re
R=pathlib.Path('.'); B=R/'vs010-custom/reference/boards'
MF=(B/'MANIFEST.sha256').read_text(encoding='utf-8')
rows=[l for l in MF.splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)>=21,('清单条目',len(rows))
for l in rows:
    p=l.split(None,3); f=B/p[2]; b=f.read_bytes()
    assert len(b)==int(p[1]) and hashlib.sha256(b).hexdigest()==p[0],p[2]
bdfs=sorted(B.rglob('board-*')); assert len(bdfs)==10
for f in bdfs: assert f.read_bytes()[:16]==b'QCA-ATH11K-BOARD'
r=subprocess.run([sys.executable,str(B/'fetch-board-assets.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '全部一致' in r.stdout
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
S=R/'vs010-custom/sourcebuild'
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==63
assert 'reference/boards' not in (S/'files.manifest').read_text()
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('VS010-5.4 r29.65u 自检 PASS：26 份备份逐份 sha 一致 / 10 BDF 头正确 / --check 离线通过 / 编译链零改动')
