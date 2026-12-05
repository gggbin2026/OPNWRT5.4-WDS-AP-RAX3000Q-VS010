#!/usr/bin/env python3
# VS010-5.4 r29.65y 本版自检（仓库根执行，只读）
import pathlib,re,subprocess,sys,ast,hashlib
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'
V=(S/'tools/verify.sh').read_text(); WC=(S/'files/usr/sbin/vs010-wifi-check').read_text()
assert "rl=[l for l in VT.splitlines() if l.startswith('[ \"$F\" = 0 ] && echo \"RESULT: PASS')]" in V
assert not any(l.strip()=='[ \"$F\" = 0 ] && echo \"RESULT: PASS\')]' for l in V.splitlines())
assert V.index('\nPY64K') < V.index('# ══════════ r29.65n · 按 fork 仓库原生 Device')
assert V.index('\nPY64K') < V.index('# ══════════ r29.65x · 编译前全量核查修复')
assert '配置注入链路验收（r29.65n）' in WC
assert ('第 29.65y 次' in V or '第 29.65z 次' in V) and 'r29.65y 缺项' in V
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==63
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238
print('VS010-5.4 r29.65y 自检 PASS：腰斩行接回 / 历史段解放 / 诊断段齐 / 编译链零漂移')
