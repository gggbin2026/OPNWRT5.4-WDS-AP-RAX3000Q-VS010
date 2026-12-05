#!/usr/bin/env python3
# VS010-5.4 r29.65t 本版自检（仓库根执行，只读）
import pathlib,re,hashlib,subprocess,sys
R=pathlib.Path('.')
U=R/'vs010-custom/reference/upstream/openwrt-firmware-qca-wireless'
D=(U/'README-MR3000D-CI-BDF.md').read_text()
for k in ['4b7ccdeadfc0eb65c5459234a6d17432052f47f2','2026-02-17','131188',
          'QCA-ATH11K-BOARD','CMCC-MR3000D-CI','BDF 补不了丢失的 ART',
          '0x26800 0x20000','netpower','只留档','不接入编译链','FROZEN54']:
    assert k in D,'留档缺: '+k
assert '完整 64 位待补' in D and '不假装校验过' in D
assert not (U/'board-cmcc_mr3000d-ci.ipq5018').is_file()   # 二进制未入库，如实
r=subprocess.run([sys.executable,str(U/'verify-bdf.py')],capture_output=True,text=True)
assert r.returncode==0 and '槽位为空' in r.stdout
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count('body: |')==1 and 'body_path:' not in WF
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
S=R/'vs010-custom/sourcebuild'
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==63
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
RM=(R/'README.md').read_text()
assert 'BDF 补不了丢失的 ART' in RM and '3000Q BDF' in RM
print('VS010-5.4 r29.65t 自检 PASS：官方 BDF 只留档 / 槽位空不判红 / 编译链零改动')
