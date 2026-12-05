#!/usr/bin/env python3
# VS010-5.4 r29.65s 本版自检（仓库根执行，只读）
import pathlib,json,re,hashlib
R=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
RM=(R/'README.md').read_text(); RE=(R/'README_EN.md').read_text()
cfg=json.loads((R/'vs010-custom/sourcebuild/release/boards.json').read_text())
assert [b['id'] for b in cfg['boards']]==['VS010','RAX3000Q','3000D-CI']
assert cfg['kernel']=='5.4.164'
for k in ['${{ steps.notes.outputs.table }}','Generate board-aware release table',
          'Compare with upstream before build','check-upstream-before-build.py',
          '${{ needs.meta.outputs.upstream_summary }}','要换模式必须重刷对应那个包']:
    assert k in WF,'workflow 缺: '+k
assert WF.count('body: |')==1 and 'body_path:' not in WF
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
for k in ['VS010-5.4','5.4.164','MR3000D-CI','仿 UBNT','GitHub 仓库 About 描述','Settings → General']:
    assert k in RM,'根 README 缺: '+k
for k in ['Not','H3C Magic','5.4.164','172.10.10.10','MR3000D-CI']:
    assert k in RE,'README_EN 缺: '+k
S=R/'vs010-custom/sourcebuild'
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('VS010-5.4 r29.65s 自检 PASS：3 机型单一数据源 / 动态下载页 / 上游比对固化 / README+EN 按实际 / 编译链零改动')
