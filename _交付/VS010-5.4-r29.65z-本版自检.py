#!/usr/bin/env python3
# VS010-5.4 r29.65z 本版自检（仓库根执行，只读）
import pathlib,re,hashlib,json,subprocess,sys
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'
AB=R/'vs010-custom/reference/art-backups'; D3=R/'vs010-custom/reference/boards/mr3000d-ci/art'
V=(S/'tools/verify.sh').read_text()
assert ('第 29.65z 次' in V or '第 29.65aa 次' in V) and 'r29.65z 缺项' in V
assert "rl=[l for l in VT.splitlines() if l.startswith('[ \"$F\" = 0 ] && echo \"RESULT: PASS')]" in V
assert not any(l.strip()=='[ "$F" = 0 ] && echo "RESULT: PASS\')]' for l in V.splitlines())
b=(AB/'3000D-CI_ART.bin').read_bytes(); J=json.loads((D3/'ART-布局核验.json').read_text())
assert len(b)==1048576 and hashlib.sha256(b).hexdigest()==J['sha256']
assert b[0x1000:0x1004]==bytes.fromhex('01000404') and b[0x26800:0x26804]==bytes.fromhex('01000404')
assert b[0x100c:0x1010]==bytes.fromhex('18040003') and b[0x2680c:0x26810]==bytes.fromhex('18040003')
assert J['into_firmware'] is False and not (D3/'3000D-CI_ART.bin').is_file()
MAN=(S/'files.manifest').read_text()
assert '3000D-CI_ART.bin' not in MAN and 'art-backups' not in MAN
assert len([x for x in MAN.splitlines() if x.strip() and not x.startswith('#')])==63
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF and 'Compare with upstream before build' in WF
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238
assert (R/'_交付/VS010-5.4-r29.65z-增量清单.txt').is_file()
assert (R/'_交付/VS010-5.4-r29.65z-全包清单.txt').is_file()
assert '已废弃' in (R/'_交付/VS010-5.4-r29.65y-出包清单与大小.txt').read_text()
tot=(R/'README.md').read_text()+(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['r29.65z','8 项一致','9864','18040003','Settings → General','ec46e0e']:
    assert k in tot,k
for p in [AB/'verify-art-backups.py',D3/'verify-3000d-art.py']:
    r=subprocess.run([sys.executable,str(p),'--check'],capture_output=True,text=True)
    assert r.returncode==0,(p,r.stdout,r.stderr)
print('VS010-5.4 r29.65z 自检 PASS：65y 已生效 / ART 唯一源 / 布局实证 / 编译链零漂移')
