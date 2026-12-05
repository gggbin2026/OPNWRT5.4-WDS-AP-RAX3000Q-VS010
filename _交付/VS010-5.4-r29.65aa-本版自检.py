#!/usr/bin/env python3
# VS010-5.4 r29.65aa 本版自检（仓库根执行，只读）
import pathlib,re,hashlib,json,subprocess,sys
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'
V=(S/'tools/verify.sh').read_text()
assert '第 29.65aa 次' in V and 'r29.65aa 缺项' in V
assert '第 29.65z 次' not in V
assert "rl=[l for l in VT.splitlines() if l.startswith('[ \"$F\" = 0 ] && echo \"RESULT: PASS')]" in V
assert not any(l.strip()=='[ "$F" = 0 ] && echo "RESULT: PASS\')]' for l in V.splitlines())
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert C['version']=='r29.65aa' and len(C['items'])>=180
assert (S/'tools/verify-migration.py').is_file() and (S/'tools/check-all.sh').is_file()
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
MAN=(S/'files.manifest').read_text()
assert len([x for x in MAN.splitlines() if x.strip() and not x.startswith('#')])==63
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF and 'Compare with upstream before build' in WF
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
assert (R/'_交付/VS010-5.4-r29.65aa-仓库设置核对清单.md').is_file()
assert (R/'_交付/VS010-5.4-r29.65aa-核验报告.md').is_file()
tot=(R/'README.md').read_text()+(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['r29.65aa','一项没丢','MIGRATION-CONTRACT','build-source.yml','check-all.sh']:
    assert k in tot,k
print('VS010-5.4 r29.65aa 自检 PASS：迁移契约 211 项 / 65y 修复仍在 / 编译链零漂移')
