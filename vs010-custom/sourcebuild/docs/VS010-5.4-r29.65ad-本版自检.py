#!/usr/bin/env python3
# VS010-5.4 r29.65ad 本版自检（仓库根执行，只读；不写 _交付）
import pathlib,re,hashlib,json,subprocess,sys,yaml
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'
WF=(R/'.github/workflows/vs010-build.yml').read_text()
V=(S/'tools/verify.sh').read_text()
SL=(S/'tools/slim-repo.py').read_text()
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists(),'仓库仍含 _交付'
assert '_交付' not in WF,'workflow 仍引用 _交付'
assert '$RUNNER_TEMP/VS010-5.4-上游修复清单.md' in WF
for k in ['_交付/VS010-5.4-r29.65w-3000D专用5.4BDF说明.md',
          "old=(R/'_交付/VS010-5.4-r29.65y-出包清单与大小.txt').read_text()",
          "SET=(R/'_交付/VS010-5.4-r29.65aa-仓库设置核对清单.md').read_text()",
          "assert n in dl,'_交付 历史资料被删：'"]:
    assert k not in V,'旧硬断言残留 '+k[:50]
assert "DROP_INNER=['vs010-custom/_交付']" in SL and "'_交付'" in SL
assert 'sh sourcebuild/tools/verify.sh' in WF and '自检真失败，拒绝编译' in WF
d=yaml.safe_load(WF)
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF and 'git clone --depth 1 "$URL" -b "$BR" openwrt' in WF
assert '第 29.65ad 次' in V and 'r29.65ad 缺项' in V
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert len(C['items'])==211 and C.get('delivery_note')
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
r=subprocess.run([sys.executable,str(S/'tools/slim-repo.py'),'--root','.'],capture_output=True,text=True)
assert r.returncode==0 and '可删 0 个文件' in r.stdout,r.stdout
MAN=(S/'files.manifest').read_text()
assert len([x for x in MAN.splitlines() if x.strip() and not x.startswith('#')])==63
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238
assert len(list((R/'ATR文件').iterdir()))==6
assert len([p for p in (R/'vs010-custom/reference').rglob('*')])>=130
print('VS010-5.4 r29.65ad 自检 PASS：零 _交付 / 闸口仍在 / 契约211 全绿 / 编译链零漂移')
