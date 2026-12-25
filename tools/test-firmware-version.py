#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R252 · 系统版本 / 内核 / 构建批次命名 逐行核验桩（零联网、零改仓、非常驻）。

用户口径：固件包要含系统版本号（不是 25.xx 也别猜），仓库首页要写明编出来的
系统版本与内核。真值口径（全部来自本仓实证，不编造）：
  · 系统/用户态版本 = 24.10（opkg + ipk + Lua LuCI；主题仓 R346 双容器口径；R347 / v1.0.38 属历史归档，现行 v1.0.54 / R384 见 R263 现行口径节）
  · 内核 = 5.4.164 / QSDK 11.5.0.5（简写 5.4 QSDK11.5）+ NSS 12.2-156
  · 版本段 = 构建批次 YYYYMMDD-HHMM（北京时间，每次编译由 meta job 生成一次）；旧定版号 R237 属历史归档
  · 系统版本 24.10 与内核系 5.4 仍在文件名里（用户 R237 口径：要含版本号）；主题包版本不进文件名
做法：三机型各实跑 rename-uboot-sys.sh（含 R231 机型内容断言）+ 下载页生成器，
逐字核验产物名含 24.10+<批次>、页面/JSON/首页/Run Summary 明示系统版本与内核，且固定号 R237 不能回潮。
"""
import hashlib, json, os, pathlib, re, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPORT = None
if '--report' in sys.argv: REPORT = pathlib.Path(sys.argv[sys.argv.index('--report')+1])
RENAME = ROOT/'tools/rename-uboot-sys.sh'
GEN = ROOT/'tools/make-download-page.py'
DEVS = {'cucc_vs010':('vs010','CUCC VS010'),
        'cmcc_rax3000q':('rax3000q','CMCC RAX3000Q'),
        'cmcc_mr3000d-ci':('mr3000d-ci','CMCC MR3000D-CI')}
SYSVER, STAMP = '24.10', '20261222-1000'
VER = STAMP   # R252 起版本段 = 构建批次（北京时间 YYYYMMDD-HHMM）
fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)

rn=RENAME.read_text('utf8'); gen=GEN.read_text('utf8')
rd=(ROOT/'README.md').read_text('utf8'); notes=(ROOT/'RELEASE_NOTES.md').read_text('utf8')
wf=(ROOT/'.github/workflows/build.yml').read_text('utf8')

print('--- 1. 改名脚本里的版本真值链 ---',flush=True)
ck('SYSVER="${4:-24.10}"' in rn,'系统版本默认 24.10（可由参数覆盖）')
ck('VER="${3:-$STAMP}"' in rn,'版本段默认取构建批次 STAMP（旧定版号 R237 已归档）')
ck('YYYYMMDD-HHMM' in rn and '[0-9][0-9][0-9][0-9]-[0-9][0-9][0-9][0-9]' in rn,
   '改名脚本硬校验批次格式，传固定号判红')
ck("TAG=\"${M}+5.4+${SYSVER}+${VER}+${SIZETAG}\"" in rn,
   'TAG = <机型>+5.4+<系统版本>+<构建批次>+<大小>')
ck('24.10 口径' in rn or '24.10 opkg' in rn or 'opkg + ipk + Lua LuCI' in rn,
   '脚本注释留档 24.10 用户态口径来源')
ck('M=rax3000q' in rn and 'M=vs010' in rn and 'M=mr3000d-ci' in rn,'三机型前缀映射在')
ck('机型内容断言' in rn or 'HITS' in rn,'R231 机型内容断言未被破坏（不串包）')

print('--- 2. 三机型实跑改名：产物名必含系统版本与构建批次 ---',flush=True)
built={}
for dev,(m,model) in DEVS.items():
    print('  >>>> %s <<<<'%dev,flush=True)
    with tempfile.TemporaryDirectory(prefix='r237-ver-') as td:
        W=pathlib.Path(td)
        d=W/'openwrt/bin/targets/ipq50xx/arm'; d.mkdir(parents=True)
        # 假 factory：含本机型 MODEL 明文（通过 R231 内容断言）；假 sysupgrade：唯一候选
        fac=d/('openwrt-ipq50xx-arm-'+dev+'-nand-factory.ubi')
        fac.write_bytes(b'FAKE-FIT '+model.encode()+b' '+(b'x'*2048))
        sy=d/'openwrt-ipq50xx-arm-nand-sysupgrade.ubi'
        sy.write_bytes(b'FAKE-SYS '+(b'y'*1024))
        go=W/'gh_output'
        env=dict(os.environ,GITHUB_WORKSPACE=str(W),GITHUB_OUTPUT=str(go))
        r=subprocess.run(['sh',str(RENAME),dev,STAMP],capture_output=True,text=True,env=env)
        ck(r.returncode==0,'%s 改名脚本 exit=0'%dev,r.stdout[-300:]+r.stderr[-200:])
        out=W/'out'; fs=sorted(p.name for p in out.glob('*.ubi'))
        ck(len(fs)==2,'%s 恰好 2 包'%dev,str(fs))
        ub=[x for x in fs if x.endswith('-UBOOT.ubi')]; sy2=[x for x in fs if x.endswith('-SYS.ubi')]
        ck(len(ub)==1 and len(sy2)==1,'%s UBOOT/SYS 各 1'%dev)
        if not ub: continue
        n=ub[0]
        ck(n.startswith(m+'+5.4+'+SYSVER+'+'+VER+'+'),'%s 产物名含 <机型>+5.4+24.10+<批次>+ : %s'%(dev,n),n)
        ck('+5.4+' in n and '+24.10+' in n and ('+'+STAMP+'+') in n,'%s 文件名含内核系、系统版本、构建批次'%dev,n)
        ck(re.search(r'\+\d{8}-\d{4}\+',n) is not None,'%s 版本段是 YYYYMMDD-HHMM 时间戳'%dev,n)
        neg=subprocess.run(['sh',str(RENAME),dev,STAMP,'R237'],capture_output=True,text=True,env=env)
        ck(neg.returncode!=0 and '版本段必须是构建批次' in neg.stdout+neg.stderr,
           '%s 旧固定号 R237 作为版本段被拒编（防回潮）'%dev,neg.stdout[-200:])
        ck('R222' not in n,'%s 不再停留在 R222 旧版本段'%dev,n)
        ck('25.' not in n,'%s 不含 25.xx 之类猜测版本号'%dev,n)
        ck((out/'SHA256SUMS').is_file(),'%s SHA256SUMS 生成'%dev)
        sums=(out/'SHA256SUMS').read_text('utf8')
        ck(all(x in sums for x in fs) and all(hashlib.sha256((out/x).read_bytes()).hexdigest() in sums for x in fs),
           '%s 两包 sha256 与实物逐字节一致'%dev)
        go_txt=go.read_text('utf8') if go.is_file() else ''
        tag=[l.split('=',1)[1] for l in go_txt.splitlines() if l.startswith('tag=')]
        ck(tag and tag[0].startswith(m+'+5.4+'+SYSVER+'+'+VER+'+'),'%s GITHUB_OUTPUT tag 与产物 TAG 一致（含大小标识）'%dev,go_txt[:200])
        built[dev]={x:(out/x).read_bytes() for x in fs}

print('--- 3. 下载页/JSON/Run Summary 明示系统版本与内核 ---',flush=True)
with tempfile.TemporaryDirectory(prefix='r237-page-') as td:
    W=pathlib.Path(td); out=W/'out'; rel=W/'release'; out.mkdir(); rel.mkdir()
    for dev in built:
        for n,b in built[dev].items(): (out/n).write_bytes(b)
    r=subprocess.run([sys.executable,str(GEN),'--out-dir',str(out),'--release-dir',str(rel),
        '--repo','gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010','--run-id','50636507187',
        '--tag','fw-5.4-50636507187','--build-stamp',STAMP,
        '--build-time','2026-12-22 10:00:00 CST','--ztjm-version','v1.0.38'],
        capture_output=True,text=True)
    ck(r.returncode==0,'下载页生成器 exit=0',r.stderr[-200:])
    h=(rel/'固件下载页.html').read_text('utf8'); m=(rel/'release-body.md').read_text('utf8'); s=(rel/'step-summary.md').read_text('utf8')
    js=json.loads((rel/'download-summary.json').read_text('utf8'))
    ck('系统版本 <b>24.10</b>' in h and 'opkg / ipk / Lua LuCI' in h,'下载页首页明示系统版本 24.10 与用户态口径')
    ck('5.4 QSDK11.5（5.4.164）' in h and 'NSS 12.2-156' in h,'下载页明示内核细版本 5.4.164 与 NSS 版本')
    ck('版本段 <b>24.10+%s</b>'%STAMP in h,'下载页版本段 = 24.10+<批次>（随本次构建）')
    ck('主题包 <b>v1.0.38</b>' in h,'主题包版本 v1.0.38 单独标注（不进文件名）')
    ck(js['sys_version']=='24.10' and js['kver_full']=='5.4.164 / QSDK 11.5.0.5' and js['version']=='24.10+'+STAMP,
       'JSON 汇总含 sys_version / kver_full / version',str({k:js.get(k) for k in ('sys_version','kver_full','version')}))
    ck(js['firmware_count']==6 and all('+5.4+24.10+%s+'%STAMP in f['name'] for f in js['firmware']),
       'JSON 6 份固件名全部含系统版本与构建批次')
    ck('内核 5.4 QSDK11.5' in m or '5.4 QSDK11.5' in m,'Release 正文带内核口径')
    ck('24.10' in s or '24.10' in m,'Summary / Release 正文带系统版本口径')
    for f in js['firmware']:
        ck('releases/download/fw-5.4-50636507187/' in f['url'] and '+5.4+24.10+%s+'%STAMP in f['url'],
           '直链含版本段（一眼可见系统版本）：'+f['name'][:40])

print('--- 4. 仓库首页 / 文档 / workflow 口径 ---',flush=True)
first=rd.split('## 这个仓库是什么')[0]+rd.split('## 编译出来的系统版本 / 内核（先看这里）')[1].split('## 这个仓库是什么')[0] if '## 编译出来的系统版本 / 内核（先看这里）' in rd else rd[:3000]
ck('系统版本（用户态口径）' in first and '**24.10**' in first,'README 首页写明系统版本 24.10')
ck('5.4.164 / QSDK 11.5.0.5' in first and 'NSS 12.2-156' in first,'README 首页写明内核细版本与 NSS')
ck('构建批次' in rd and 'YYYYMMDD-HHMM' in rd,'README 首页写明构建批次口径（YYYYMMDD-HHMM 北京时间）')
ck('不是 25.xx' in rd and '不是官方 OpenWrt 24.10 发行版' in rd,'README 如实澄清不是 25.xx / 不是官方 24.10 发行版')
ck('24.10+<批次>' in notes and '5.4.164 / QSDK 11.5.0.5' in notes,'RELEASE_NOTES 命名段与内核口径同步')
ck('v1.0.38' in rd and 'v1.0.38' in notes,'主题包 v1.0.38 历史归档/离线桩形态在文档留档（现行 v1.0.54 / R384 见 R263 节）')
ck('系统版本: 24.10' in wf and '5.4.164 / QSDK 11.5.0.5' in wf and 'build_stamp' in wf,
     'workflow 本次构建 Summary 明示系统版本/内核/构建批次')
ck('outputs:' in wf and 'build_stamp: ${{ steps.stamp.outputs.stamp }}' in wf and
   'needs.meta.outputs.build_stamp' in wf,'meta 生成一次批次并传给三机型 + release（同一 run 不漂移）')
ck("pattern: '*+5.4+*'" in wf,'release 合并产物 pattern 仍兼容新命名')
ck('24.10 opkg' in (ROOT/'tools/fetch-ztjm-clean.sh').read_text('utf8'),
   '24.10 口径真源可追：R346 双容器 / 24.10 opkg ipk 解包器')
ck('5.4.164' in (ROOT/'assets/dl/README.md').read_text('utf8'),
   '内核细版本真源可追：assets/dl/README 5.4.164 / QSDK 11.5.0.5 口径')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
if REPORT:
    o=['# R252 系统版本 / 内核 / 构建批次命名 逐行核验报告','',
       '> 由 `python3 tools/test-firmware-version.py --report <路径>` 实测生成；零联网、零改仓、非常驻。','',
       '**结论：%s（%d 项检查 / %d 失败）**。'%('PASS' if not fail else 'FAIL',total,len(fail)),'',
       '## 一句话回答（仓库首页已写）','',
       '| 项目 | 实际值 |','|---|---|',
       '| 系统版本（用户态口径） | **24.10**：opkg + ipk + Lua LuCI，主题仓 R346 双容器口径（R347 / v1.0.38 属历史归档；现行 v1.0.54 / R384）；**不是 25.xx**，也**不是官方 OpenWrt 24.10 发行版**（官方 24.10 用 6.6 内核） |',
       '| 内核 | **Linux 5.4.164 / QSDK 11.5.0.5**（简写 5.4 QSDK11.5）+ **NSS 12.2-156**（LOW） |',
       '| 构建批次 | **YYYYMMDD-HHMM**（北京时间 年月日-时分，每次编译 meta job 生成一次、三机型共用；旧定版号 R237 属历史归档） |',
       '| 固件包命名 | `<机型>+5.4+24.10+<批次>+<大小标识>-UBOOT.ubi / -SYS.ubi` |','',
       '## 实证内容','',
       '- 三机型各实跑 `rename-uboot-sys.sh`：产物名逐字含 `+5.4+24.10+<批次>+` 且版本段为 YYYYMMDD-HHMM，旧固定号 R237 作版本段当场拒编；无 R222 滞后、无 25.xx 猜测；恰好 2 包 + SHA256SUMS 逐字节回算；R231 机型内容断言未破坏。',
       '- 下载页生成器实跑：HTML 首页 / JSON / Release 正文 / Run Summary 明示系统版本 24.10、内核 5.4.164 / QSDK 11.5.0.5、版本段 24.10+<批次>、构建批次、主题包离线桩形态 v1.0.38；现行 v1.0.54 / R384 由 /releases/latest 决定；6 个直链全部含版本段。',
       '- README 首页新增「编译出来的系统版本 / 内核」表；RELEASE_NOTES 命名段、workflow Summary、复核护栏、下载页自检全部同步。','',
       '## 边界','',
       '- 离线实桩核验命名/显示口径，未跑真实 1 小时 make、未实机刷机；版本真值来自主题仓 R346 口径（R347 属历史归档）与本仓 assets/dl/README 的 5.4.164 / QSDK 11.5.0.5 实证，不编造发行版号。','']
    REPORT.write_text('\n'.join(o),'utf8'); print('  报告已写 %s'%REPORT,flush=True)
sys.exit(1 if fail else 0)
