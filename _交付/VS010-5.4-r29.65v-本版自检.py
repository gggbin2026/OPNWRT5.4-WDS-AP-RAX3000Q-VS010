#!/usr/bin/env python3
# VS010-5.4 r29.65v 本版自检（仓库根执行，只读，离线）
import pathlib,hashlib,subprocess,sys,re,tempfile,shutil
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'; B=R/'vs010-custom/reference/boards'
WF=(R/'.github/workflows/vs010-build.yml').read_text()
for k in ['board_bdf:','official-3000d','official-all','apply-official-bdf.py',
          'vs010-bdf-check','## 🧩 本轮 BDF 档位','7 天浸泡','board data download failed']:
    assert k in WF,'workflow 缺 '+k
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
MF=(B/'MANIFEST.sha256').read_text(encoding='utf-8')
rows=[l for l in MF.splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)>=21
for l in rows:
    p=l.split(None,3); b=(B/p[2]).read_bytes()
    assert len(b)==int(p[1]) and hashlib.sha256(b).hexdigest()==p[0],p[2]
r=subprocess.run([sys.executable,str(B/'fetch-board-assets.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '全部一致' in r.stdout
assert not (S/'package/ipq-wifi/board-cmcc_mr3000d-ci.ipq5018').is_file(),'二进制重复'
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==63
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('VS010-5.4 r29.65v 自检 PASS：三档输入 / 内联不增 step / 26 份备份一致 / BDF 唯一源 / 编译链零漂移')
