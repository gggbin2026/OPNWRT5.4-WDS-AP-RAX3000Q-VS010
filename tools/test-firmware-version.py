#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R406 · 六段式命名 逐行核验桩（零联网、零改仓、非常驻）。

用户口径（采纳 6.18 仓 R406 建议）：
  <机型>-<5.4|6.18>-<AP|W-Z|W-K>-<版本号>-<YYYYMMDDHHmm>-<UBOOT|SYS>.<ubi|bin>
  5.4 侧：<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<时间>-<UBOOT.ubi|SYS.bin>，不带大小标识。
做法：三机型 × 三模式各实跑 rename-uboot-sys.sh + 下载页生成器，逐字核验 18 名字符合
  R406 正则、模式映射、时间一次算好共用、tag 只作锚点、旧 +5.4+24.10+<大小> 不当现行。
"""
import hashlib, json, os, pathlib, re, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPORT = None
if '--report' in sys.argv: REPORT = pathlib.Path(sys.argv[sys.argv.index('--report')+1])
RENAME = ROOT/'tools/rename-uboot-sys.sh'
GEN = ROOT/'tools/make-download-page.py'
DEVS = {'cucc_vs010':('vs010','CUCC VS010'),
        'cmcc_rax3000q':('rax3000q','CMCC RAX3000Q'),
        'cmcc_mr3000d-ci':('mr3000d-ci','CMCC MR3000D-CI')}
MODES = {'AP':'AP', 'WDS-Z':'W-Z', 'WDS-K':'W-K'}
STAMP, VER = '202612280746', '5.4.213'
R406 = re.compile(r'^(?P<dev>vs010|rax3000q|mr3000d-ci)-5\.4-(?P<mode>AP|W-Z|W-K)-'
                  r'5\.4\.213-(?P<stamp>\d{12})-(?P<kind>UBOOT\.ubi|SYS\.bin)$')
fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)

rn=RENAME.read_text('utf8'); gen=GEN.read_text('utf8')
rd=(ROOT/'README.md').read_text('utf8'); notes=(ROOT/'RELEASE_NOTES.md').read_text('utf8')
cl=(ROOT/'配置与模式清单.md').read_text('utf8'); lg=(ROOT/'变更日志.md').read_text('utf8')
wf=(ROOT/'.github/workflows/build.yml').read_text('utf8')

print('--- 1. 改名脚本里的 R406 真值链 ---',flush=True)
ck('R406 · 唯一现行命名' in rn, '改名脚本头部登记 R406 六段式为唯一现行')
ck('TAG="${M}-5.4-${MCODE}-${VER}-${STAMP}"' in rn, 'TAG 五段前缀（第六段用途+扩展名）')
ck('MODE="${3:-AP}"' in rn and 'case "$MODE" in' in rn and 'WDS-Z) MCODE=W-Z' in rn and 'WDS-K) MCODE=W-K' in rn,
   'matrix.mode → AP / W-Z / W-K 映射在位')
ck('VER="${4:-5.4.213}"' in rn, '版本号段默认 5.4.213（5.4 实机内核口径）')
ck('date +%Y%m%d%H%M' in rn and 'YYYYMMDDHHmm' in rn, '时间 = 北京时间 YYYYMMDDHHmm')
ck('SIZETAG' not in rn and '+5.4+' not in rn.split('# R406')[0].split('历史归档')[0],
   '现行段不带大小标识 / 不用旧 + 分隔')
ck('UB="${TAG}-UBOOT.ubi"' in rn and 'SY="${TAG}-SYS.bin"' in rn, 'UBOOT.ubi / SYS.bin 用途段')
ck('机型内容断言' in rn or 'HITS' in rn, 'R231 机型内容断言未被破坏（不串包）')
ck('nand-factory.ubi' in rn, 'R242 UBI 卷镜像来源契约未退化')

print('--- 2. 三机型 × 三模式实跑改名：18 名字符合 R406 ---',flush=True)
built={}
for dev,(m,model) in DEVS.items():
  for mode,mcode in MODES.items():
    tag='%s/%s'%(m,mode)
    with tempfile.TemporaryDirectory(prefix='r406-ver-') as td:
        W=pathlib.Path(td)
        d=W/'openwrt/bin/targets/ipq50xx/arm'; d.mkdir(parents=True)
        fac=d/('openwrt-ipq50xx-arm-'+dev+'-nand-factory.ubi')
        # R412：UBOOT 带 UBI 卷 magic；SYS 是与 OpenWrt sysupgrade-tar 同构的真 tar 容器
        fac.write_bytes(b'UBI#\x01\x00\x00\x00FAKE-FIT '+model.encode()+b' '+(b'x'*2048))
        sy=d/'openwrt-ipq50xx-arm-nand-sysupgrade.ubi'
        import io, tarfile
        buf=io.BytesIO()
        with tarfile.open(fileobj=buf,mode='w') as tf:
            for nm,data in [('sysupgrade-test/CONTROL',b'board=test\n'),
                            ('sysupgrade-test/kernel',b'K'*512),('sysupgrade-test/root',b'R'*1024)]:
                ti=tarfile.TarInfo(nm); ti.size=len(data); tf.addfile(ti,io.BytesIO(data))
        sy.write_bytes(buf.getvalue()+b'\n# append-metadata\n')
        go=W/'gh_output'
        env=dict(os.environ,GITHUB_WORKSPACE=str(W),GITHUB_OUTPUT=str(go))
        r=subprocess.run(['sh',str(RENAME),dev,STAMP,mode],capture_output=True,text=True,env=env)
        ck(r.returncode==0,'%s 改名脚本 exit=0'%tag,r.stdout[-300:]+r.stderr[-200:])
        if r.returncode!=0: continue
        out=W/'out'; fs=sorted(p.name for p in out.iterdir() if p.is_file() and p.name!='SHA256SUMS')
        ck(len(fs)==2,'%s 每模式恰好 2 包'%tag,str(fs))
        ck(all(R406.match(x) for x in fs),'%s 名字符合 R406 六段式'%tag,str(fs))
        ck(all(('-%s-'%mcode) in x and x.endswith(('-UBOOT.ubi','-SYS.bin')) for x in fs),
           '%s 模式段 = %s / 用途后缀正确'%(tag,mcode))
        ck(all('-5.4.213-%s-'%STAMP in x for x in fs),'%s 9 套共用同一时间与版本号'%tag)
        ck(not any('MB-' in x or '+' in x for x in fs),'%s 不带大小标识 / 不用旧 + 分隔'%tag)
        go_txt=go.read_text('utf8') if go.is_file() else ''
        t=[l.split('=',1)[1] for l in go_txt.splitlines() if l.startswith('tag=')]
        ck(t and t[0]=='%s-5.4-%s-%s-%s'%(m,mcode,VER,STAMP),'%s artifact 名 = TAG 五段前缀'%tag,go_txt[:200])
        sums=(out/'SHA256SUMS').read_text('utf8') if (out/'SHA256SUMS').is_file() else ''
        ck(all(x in sums and hashlib.sha256((out/x).read_bytes()).hexdigest() in sums for x in fs),
           '%s 两包 sha256 与实物逐字节一致'%tag)
        built[tag]={x:(out/x).read_bytes() for x in fs}
        if mode=='AP':
            bad=subprocess.run(['sh',str(RENAME),dev,'20261228-0746',mode],capture_output=True,text=True,env=env)
            ck(bad.returncode!=0 and 'YYYYMMDDHHmm' in bad.stdout+bad.stderr,'旧带横线批次当场判红',bad.stdout[-200:])
            bad2=subprocess.run(['sh',str(RENAME),dev,STAMP,'NOPE'],capture_output=True,text=True,env=env)
            ck(bad2.returncode!=0 and '未知模式' in bad2.stdout+bad2.stderr,'未知模式当场判红')

print('--- 3. 下载页生成器：18 直链 / 9 卡 ---',flush=True)
with tempfile.TemporaryDirectory(prefix='r406-page-') as td:
    W=pathlib.Path(td); out=W/'out'; rel=W/'release'; out.mkdir(); rel.mkdir()
    for tag,fs in built.items():
        for n,b in fs.items(): (out/n).write_bytes(b)
    r=subprocess.run([sys.executable,str(GEN),'--out-dir',str(out),'--release-dir',str(rel),
        '--repo','gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010','--run-id','51776426414',
        '--tag','24.10-5.4.213-'+STAMP,'--build-stamp',STAMP,
        '--build-time','2026-12-28 07:46:00 CST','--ztjm-version','v1.0.54'],
        capture_output=True,text=True)
    ck(r.returncode==0,'下载页生成器 exit=0',r.stderr[-300:])
    if r.returncode==0:
        h=(rel/'固件下载页.html').read_text('utf8'); m=(rel/'release-body.md').read_text('utf8')
        s=(rel/'step-summary.md').read_text('utf8'); sums=(rel/'sha256sums-all.txt').read_text('utf8')
        js=json.loads((rel/'download-summary.json').read_text('utf8'))
        ck(h.count('<div class="card">')==9,'页面 9 张卡（3 机型 × 3 模式）')
        pat=r"/releases/download/24\.10-5\.4\.213-"+STAMP+r"/[^\s\"<)]*-(?:UBOOT\.ubi|SYS\.bin)"
        ck(all(len(re.findall(pat,x))==18 for x in (h,m,s)),'卡片页 / 正文 / 汇总各 18 直链')
        ck(len(sums.strip().splitlines())==18,'sha256sums-all 18 行')
        ck(js['firmware_count']==18 and js['modes']==['AP','W-Z','W-K'],'JSON 18 固件 / 三模式段')
        ck(js['version']=='5.4.213' and 'R406' in gen,'版本号段与 R406 parse 判据在位')

print('--- 4. 仓库首页 / 文档 / workflow 口径 ---',flush=True)
ck('R406' in rd and 'R406' in notes and 'R406' in cl and 'R406' in lg, '四份文档同步 R406 章节')
ck('<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>' in rd,
   'README 现行口径含 R406 六段式')
ck('vs010-5.4-AP-5.4.213-202612280746-UBOOT.ubi' in rd, 'README 含 5.4 侧六段式示例')
ck("TAG=\"24.10-5.4.213-${{ needs.meta.outputs.stamp }}\"" in wf, 'Release tag 只作锚点（不是文件名前缀）')
ck("pattern: '*-5.4-*'" in wf, 'artifact 合并 pattern 同步 R406')
ck('out-all/out/*.ubi out-all/out/*-SYS.bin' in wf, '发布 glob 同步 R406 两用途')
ck("date '+%Y%m%d%H%M'" in wf and 'stamp: ${{ steps.stamp.outputs.stamp }}' in wf,
   'meta 一次算好时间并输出 stamp（9 套共用）')
ck('rename-uboot-sys.sh' in wf and 'matrix.mode' in wf, '改名步按 matrix.mode 映射')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
if REPORT:
    REPORT.write_text('\n'.join(['# R406 六段式命名 逐行核验报告','',
      '> 由 `python3 tools/test-firmware-version.py --report <路径>` 实测生成；零联网、零改仓、非常驻。','',
      '**结论：%s（%d 项检查 / %d 失败）**。'%('PASS' if not fail else 'FAIL',total,len(fail)),'',
      '| 项 | 现行真值 |','|---|---|',
      '| 唯一现行命名 | `<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>` |',
      '| 时间 | 北京时间精确到分，meta 一次算好 9 套共用；不标识大小 |',
      '| Release tag | `24.10-5.4.213-<批次>`，只作直链与版本锚点 |',
      '| 历史归档 | `<机型>+5.4+24.10+<批次>+<模式>+<大小标识>-UBOOT.ubi / -SYS.ubi` |',''],),'utf8')
    print('  报告已写 %s'%REPORT,flush=True)
sys.exit(1 if fail else 0)
