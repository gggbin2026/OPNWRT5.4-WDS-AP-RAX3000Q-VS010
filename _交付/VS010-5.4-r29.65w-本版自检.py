#!/usr/bin/env python3
# VS010-5.4 r29.65w 本版自检（仓库根执行，只读，离线）
import pathlib,hashlib,subprocess,sys,struct
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'; B=R/'vs010-custom/reference/boards'
D=B/'mr3000d-ci/5.4-line'
sha=lambda b:hashlib.sha256(b).hexdigest()
WF=(R/'.github/workflows/vs010-build.yml').read_text()
for k in ['ported-3000d-5.4','## 🧩 `ported-3000d-5.4` 是什么','build-3000d-5.4-bdf.py',
          "'stable', 'official-3000d', 'official-all'"]: assert k in WF,'workflow 缺 '+k
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
MF=(B/'MANIFEST.sha256').read_text(encoding='utf-8')
rows=[l for l in MF.splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
for l in rows:
    p=l.split(None,3); b=(B/p[2]).read_bytes()
    assert len(b)==int(p[1]) and sha(b)==p[0],p[2]
assert len(list(B.rglob('board-*')))==12
for ext,bid in [('ipq5018',b'36'),('qcn6122',b'96')]:
    f=(D/('board-cmcc_mr3000d-ci.'+ext)).read_bytes()
    exp=(B/('rax3000q/5.4-line/board-cmcc_rax3000q.'+ext)).read_bytes()[:0x50] + \
        (B/('mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.'+ext)).read_bytes()[0x70:]
    assert f==exp and len(f)==131156
    assert b'variant=' not in f[:0x50] and ('qmi-board-id='+bid.decode()).encode() in f[:0x50]
r=subprocess.run([sys.executable,str(D/'build-3000d-5.4-bdf.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '0 项异常' in r.stdout
r=subprocess.run([sys.executable,str(B/'fetch-board-assets.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '全部一致' in r.stdout
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==63
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('VS010-5.4 r29.65w 自检 PASS：两份 5.4 移植 BDF 逐字节正确 / 30 份 MANIFEST / 第 4 档 / 编译链零漂移')
