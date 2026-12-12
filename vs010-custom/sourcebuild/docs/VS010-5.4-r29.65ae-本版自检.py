#!/usr/bin/env python3
# VS010-5.4 r29.65ae 本版自检（仓库根执行，只读）
import pathlib,re,hashlib,json,subprocess,sys,yaml
R=pathlib.Path('.'); S=R/'vs010-custom/sourcebuild'
WF=(R/'.github/workflows/vs010-build.yml').read_text()
CK=(S/'tools/check-no-protocols.py').read_text()
AD=(S/'tools/adapt-upstream-packages.py').read_text()
V=(S/'tools/verify.sh').read_text()
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
assert '_交付' not in WF
KEEP=re.search(r'^KEEP="""(.*?)"""',CK,re.M|re.S).group(1).split()
for k in ['kmod-ath11k','luci-base','luci-app-turboacc','dnsmasq-full','kmod-pptp','uhttpd','dropbear']:
    assert k in KEEP,'KEEP 被改 '+k
assert "UPSTREAM_OPTIONAL={'luci-app-turboacc'}" in CK
assert 'PKGINFO=pathlib.Path' in CK and 'HAVE=set(' in CK
assert "print(f'::error::[r29.5] 缺 {n}" in CK
assert 'MUST_KEEP' in CK and '--no-keep' in CK and '::error::' in CK
assert 'NSS_DEP' not in CK and '追加恢复' not in CK
assert 'ORPHAN_OK' in AD and 'exit(main())' in AD
assert 'adapt-upstream-packages.py' in WF
assert WF.index('adapt-upstream-packages.py')<WF.index('check-no-protocols.py" .config',WF.index('--repair .config'))
assert WF.index('check-no-protocols.py" .config',WF.index('--repair .config'))<WF.index('make download -j8')
d=yaml.safe_load(WF)
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF and 'git clone --depth 1 "$URL" -b "$BR" openwrt' in WF
assert 'sh sourcebuild/tools/verify.sh' in WF and '自检真失败，拒绝编译' in WF
assert '第 29.65ae 次' in V and 'r29.65ae 缺项' in V
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert len(C['items'])==211 and C.get('build_fix_note')
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
r=subprocess.run([sys.executable,str(S/'tools/slim-repo.py'),'--root','.'],capture_output=True,text=True)
assert r.returncode==0 and '可删 0 个文件' in r.stdout,r.stdout
MAN=(S/'files.manifest').read_text()
assert len([x for x in MAN.splitlines() if x.strip() and not x.startswith('#')])==63
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238
assert len(list((R/'ATR文件').iterdir()))>=6
assert len([p for p in (R/'vs010-custom/reference').rglob('*')])>=130
print('VS010-5.4 r29.65ae 自检 PASS：turboacc 自适应 / KEEP 未动 / 23 step / 契约211 全绿')
