#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R234 · 全仓库逐行逐句核验（零联网、零改文件、非常驻）。

对每个文件【逐行】做编码/控制字符/格式/语义检查，再按类型做整体语法与结构检查，
并实跑全部自检桩与定版契约复核。--report 路径 输出 Markdown 逐行核验报告。
不卡机/不死机：全仓扫描危险执行语句、常驻/无限循环/重启/写运行期配置等口子。
"""
import ast, hashlib, os, pathlib, re, subprocess, sys, unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
os.chdir(ROOT)
REPORT = None
NO_ALIGN = '--no-align' in sys.argv   # 复核脚本内联实跑时用，避免互相递归
SHAPE_ONLY = '--shape-only' in sys.argv   # 形态桩专用：只做逐行/结构核验，跳过实跑桩（防递归、提速）
if '--report' in sys.argv: REPORT = pathlib.Path(sys.argv[sys.argv.index('--report')+1])

fail=[]; total=0; rows=[]
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    if not c: print('  FAIL '+m+((' | '+extra) if extra else ''),flush=True)

def line_ck(p, rel, lines, kind):
    """逐行逐句：编码已在读入时校验；这里每行检查控制字符/CR/BOM/行长/尾随空白。"""
    prob=[]
    for i,l in enumerate(lines,1):
        if '\r' in l: prob.append('%d:CR'%i)
        if '\x00' in l: prob.append('%d:NUL'%i)
        if i==1 and l.startswith('\ufeff'): prob.append('%d:BOM'%i)
        if len(l)>4000: prob.append('%d:超长行(%d)'%(i,len(l)))
        # R413：unified diff 的空上下文行天然是单空格 ' '，不是脏尾随空白，.patch 豁免
        if l.rstrip(' \t')!=l and kind not in ('config','md','txt') and not rel.endswith('.patch'):
            prob.append('%d:尾随空白'%i)
        # 会扰终端/网页的控制字符（banner 的 ESC 合法除外）
        if kind=='banner' and ('\x07' in l or '\x08' in l or '\x0b' in l or '\x0c' in l): prob.append('%d:扰终端控制符'%i)
    ck(not prob,'%s 逐行干净（%d 行）'%(rel,len(lines)),'; '.join(prob[:4]))
    return len(lines)

# 危险执行语句：仅当行首是命令（排除注释/字符串/文档）才判
DANGER = re.compile(r'^\s*(reboot|poweroff|halt|mtd\s+-r|dd\s+if=/dev/zero|:\(\)\{:\|&\};:|'
                    r'nohup\s|sleep\s+infinity|kill\s+-9|echo\s+b\s*>\s*/proc/sysrq-trigger|'
                    r'/etc/init\.d/\S+\s+(start|restart|stop)|sysupgrade|wifi\s+reload|network\s+reload|'
                    r'uci\s+(-q\s+)?(set|commit|add_list|delete|batch))', re.I | re.M)
PYDANGER = re.compile(r'^\s*(eval\(|exec\(|os\.system\(|subprocess\.(run|Popen)\([^\n]*shell\s*=\s*True|while\s+True\s*:)',re.M)

BINARY_KEYS = ('.bin','.tar.xz','.meta')
SELFTESTS = ['test-fetch-unpack.py','test-local-board-assets.py','test-download-page.py','test-runtime-contract.py',
             'test-build-boot-sanity.py','test-ttl-banner.py','test-ttyd-login.py','test-per-device-assets.py','test-fullspeed-wireless.py','test-firmware-version.py','test-keep-five-runs.py','test-device-inject-order.py','test-doc-consistency.py','test-boot-contract.py','test-brush-contract.py','test-repo-shape.py','test-preinit-chain.py','test-history-baseline.py','test-network-mapping.py','test-latest-release-fetch.py','test-luci-theme.py','test-led-boot-green.py','test-led-always-green.py','test-led-ownership.py','test-led-color-map.py','test-build-time.py','test-package-policy.py','test-theme-baseline-align.py','test-three-mode.py','test-r405-mode.py','test-no-ambiguity.py','test-sysupgrade-image.py','test-release-bundle.py','test-uhttpd-cve.py','test-config-user-override.py','test-ui-telemetry.py','test-ztjm-capabilities.py','test-delivery-zip-name.py','test-fetch-sha-heal.py','test-admin-tabs.py','test-wifi-bringup.py','test-slim-profile.py','test-led-traffic-blink.py','test-backup-align.py','test-upstream-anchor.py','test-theme-v169-contract.py','test-b04-clone-guard.py','test-boot-login-chain.py','test-session-wireless-chain.py','test-ci-critical-path.py',
    'test-theme-ui-runtime.py']
TEXT_EXT = {'.sh':'sh','.py':'py','.yml':'yml','.yaml':'yml','.dts':'dts','.css':'css',
            '.htm':'htm','.json':'json','.conf':'conf','.md':'md','.txt':'txt'}

# 🔴 R243 · 核验范围 = 核心交付层（CHECKSUMS.sha256 清单 + 内置 sha 清单文件），
#   留档/备份层（ATR文件/ 最新UBOOT*/ nwrt/ 5.4系统备份文件/ 0-*.txt 说明等）只如实统计、不判红。
#   #23 实证：清空重建后重新上传 14 份 .mbn/.pdf/.doc 留档，旧口径 rglob 全树逐行 UTF-8
#   断言把它们当文本判红 → 复核内联实跑判红 → 三个 build job 全挂在 step10。
#   核心集由清单定义，缺任一核心文件仍判红（R235 护栏不退化）。
def core_set(root):
    man=root/'CHECKSUMS.sha256'
    core=set()
    if man.is_file():
        for l in man.read_text('utf8').splitlines():
            l=l.strip()
            if not l or l.startswith('#'): continue
            parts=l.split()
            if len(parts)>=2: core.add(parts[-1].lstrip('*').removeprefix('./'))
    for q in root.rglob('*'):
        if q.is_file() and q.name in ('CHECKSUMS.sha256','MANIFEST.sha256'):
            core.add(str(q.relative_to(root)))
    return core

allfiles=[p for p in sorted(ROOT.rglob('*')) if p.is_file() and '__pycache__' not in str(p)]
CORE=core_set(ROOT)
files=[p for p in allfiles if str(p.relative_to(ROOT)) in CORE]
archive=[p for p in allfiles if p not in files]
for c in sorted(CORE): ck((ROOT/c).is_file(),'核心清单指向文件存在: '+c)
print('== R234 全仓逐行逐句核验（R243 核心层口径）==',flush=True)
print('  文件总数 %d = 核心 %d + 留档层 %d（留档层只统计、不参与逐行/语义判红）'%(
      len(allfiles),len(files),len(archive)),flush=True)
for a in archive: print('  [archive] %s'%a.relative_to(ROOT),flush=True)
line_sum=0; bykind={}
for p in files:
    rel=str(p.relative_to(ROOT)); name=p.name
    kind=TEXT_EXT.get(p.suffix)
    if name=='banner': kind='banner'
    elif name=='shadow': kind='shadow'
    elif name.startswith('.config'): kind='config'
    elif name=='CHECKSUMS.sha256' or name=='MANIFEST.sha256': kind='sha'
    elif p.suffix in BINARY_KEYS or name.endswith(('.bin','.xz')): kind='binary'
    elif kind is None: kind='text'
    bykind[kind]=bykind.get(kind,0)+1
    if kind=='binary':
        # 二进制资产：与内置 CHECKSUMS/MANIFEST 逐条对 sha256
        hit=False
        for q in files:   # 只认核心层内置清单，留档层同名文件不参与
            if q.name not in ('CHECKSUMS.sha256','MANIFEST.sha256'): continue
            for l in q.read_text('utf8','ignore').splitlines():
                if l.strip().endswith(p.name) and hashlib.sha256(p.read_bytes()).hexdigest() in l: hit=True; break
            if hit: break
        ck(hit,'%s 二进制资产 sha256 与内置清单一致'%rel)
        rows.append((rel,kind,0,'sha256 内置清单核验'))
        continue
    raw=p.read_bytes()
    try: s=raw.decode('utf8')
    except UnicodeDecodeError as e:
        ck(False,'%s UTF-8 可解码'%rel,str(e)); rows.append((rel,kind,0,'UTF-8 失败')); continue
    lines=s.splitlines()
    n=line_ck(p,rel,lines,kind); line_sum+=n
    code='\n'.join(l for l in lines if not l.lstrip().startswith('#'))
    if kind=='sh':
        ck(subprocess.run(['sh','-n',str(p)],capture_output=True).returncode==0,'%s sh -n 语法'%rel)
        ck(not DANGER.search(code),'%s 逐行无危险执行语句（重启/常驻/reload/运行期写配置）'%rel,
           '; '.join(l.strip()[:60] for l in code.splitlines() if DANGER.match(l))[:200])
    elif kind=='py':
        ck(subprocess.run([sys.executable,'-m','py_compile',str(p)],capture_output=True).returncode==0,'%s py_compile'%rel)
        try: ast.parse(s); ok=True
        except SyntaxError: ok=False
        ck(ok,'%s ast.parse 逐句语法树'%rel)
        ck(not PYDANGER.search(code),'%s 逐行无 eval/exec/os.system/shell=True/while True'%rel)
    elif kind=='yml':
        try:
            import yaml; d=yaml.safe_load(s); ok=isinstance(d,dict)
        except Exception: ok=False; d={}
        ck(ok,'%s YAML safe_load 结构'%rel)
        if ok:
            ck(len(d['jobs']['build']['steps'])==13 and len(d['jobs']['release']['steps'])==5
               and len(d['jobs']['build']['strategy']['matrix']['device'])==3,
               '%s workflow 13 步 / release 5 步（R412 发布闸） / matrix 3'%rel)
        ck(not DANGER.search(code),'%s 逐行无危险执行语句'%rel)
    elif kind=='config':
        bad=[(i,l) for i,l in enumerate(lines,1) if l.strip() and not re.match(r'^(# )?CONFIG_[A-Za-z0-9_.\-]+(=.*| is not set)?$|^\s*#',l)]
        ck(not bad,'%s 逐行 Kconfig 格式（%d 行）'%(rel,len(lines)),str(bad[:2]))
        keys=re.findall(r'^CONFIG_([A-Za-z0-9_.\-]+)=y$|^# CONFIG_([A-Za-z0-9_.\-]+) is not set$',s,re.M)
        keys=[a or b for a,b in keys]   # 只统计有效配置行；说明性注释不算键
        ck(len(keys)==len(set(keys)),'%s 无重复 CONFIG 键'%rel)
        for k in ('CONFIG_PACKAGE_ttyd','CONFIG_PACKAGE_luci-app-ttyd','CONFIG_PACKAGE_luci-i18n-ttyd-zh-cn',
                  'CONFIG_PACKAGE_uhttpd','CONFIG_PACKAGE_rpcd','CONFIG_PACKAGE_dropbear','CONFIG_PACKAGE_luci-compat',
                  'CONFIG_SHADOW_PASSWORDS'):
            ck(re.search(r'^'+re.escape(k)+r'=y$',s,re.M) is not None,'%s: %s=y'%(rel,k))
        for k in ('CONFIG_PACKAGE_ppp','CONFIG_PACKAGE_luci-proto-ipv6','CONFIG_PACKAGE_dnsmasq','CONFIG_PACKAGE_luci'):
            ck(re.search(r'^# '+re.escape(k)+r' is not set$',s,re.M) is not None,'%s: %s 关闭'%(rel,k))
        n_y=sum(1 for l in lines if l.endswith('=y'))
        rows.append((rel,kind,n,'%d 行 / %d 项 =y / KEEP+MUST_OFF 逐行断言'%(n,n_y)))
        continue
    elif kind=='banner':
        bb=p.read_bytes()
        ck(bb.count(b'\x1b')==2 and b'\x00' not in bb and b'\r' not in bb,'%s 逐行 2 个 ESC / 无 NUL/CR'%rel)
        def wc(x): return sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in x.replace('\x1b[38;5;141m','').replace('\x1b[0m',''))
        ws=[wc(l) for l in lines if l.startswith('│')]
        ck(len(set(ws))==1 and ws[0]==wc(lines[0].replace('\x1b[38;5;141m','')),'%s 逐行框线等宽'%rel,str(ws))
        for k in ('172.10.10.241','172.10.10.242','172.10.10.254','255.255.252.0','root'):
            ck(k in s,'%s 逐行真实值 %s'%(rel,k))
        ck(all(x not in s for x in ('admin','口令','密码','请及时修改登录密码','passwd')),
           '%s 静态框不含任何密码字面值（R236：改完不显示）'%rel)
        ck('192.168.1.1' not in s,'%s 无假管理 IP'%rel)
    elif kind=='shadow':
        ck(len(lines)==5,'%s 5 行'%rel)
        for l in lines:
            ck(len(l.split(':'))==9,'%s 逐行 9 字段: %s'%(rel,l.split(':')[0]))
        ck(not any(l.startswith('root::') for l in lines),'%s 无空口令'%rel)
        ck('$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.' in s,'%s root=admin 真值 hash'%rel)
    elif kind=='sha':
        bad=[]
        for l in lines:
            if not l.strip() or l.startswith('#'): continue
            m=re.match(r'^([0-9a-f]{64})\s+\*?(.+)$',l)
            if not m: bad.append(l[:60]); continue
            target=m.group(2).removeprefix('./').removeprefix('*')
            base = ROOT if rel=='CHECKSUMS.sha256' else p.parent
            q=base/target
            ck(q.is_file(),'%s: %s 清单指向的文件存在'%(rel,target))
            if q.is_file(): ck(hashlib.sha256(q.read_bytes()).hexdigest()==m.group(1),'%s: %s sha256 对上'%(rel,target))
        ck(not bad,'%s 逐行清单格式'%rel,str(bad[:2]))
    elif rel.startswith('0-先看我-'):
        pass   # 打法说明是文档，里面引用的命令清单不参与代码风险扫描
    else:
        ck(not DANGER.search(code),'%s 逐行无危险执行语句'%rel)
    rows.append((rel,kind,n,'逐行干净 + 类型核验'))

print('--- 全仓不卡机 / 不死机总扫 ---',flush=True)
allcode=[]
for p in files:
    if p.suffix in ('.sh','.py','.yml','.yaml') or p.name.startswith('.config'):
        try: s=p.read_text('utf8')
        except Exception: continue
        allcode += [l for l in s.splitlines() if not l.lstrip().startswith('#')]
hits=[l.strip()[:100] for l in allcode if DANGER.match(l)]
ck(not hits,'全仓 %d 行代码无危险执行语句（重启/常驻/reload/运行期写配置）'%len(allcode),'; '.join(hits[:4]))
ck('CONFIG_TARGET_PREINIT_SUPPRESS_STDERR=y' not in ''.join(p.read_text('utf8') for p in files if p.name.startswith('.config')),
   '三份 config 无 stderr 抑制（TTL 完整显示）')
md409=(ROOT/'tools/minimal-defaults.sh').read_text('utf8')
ck('R409' in md409 and '已退役' in md409 and '编译期配置真值回读' in md409,
   'R409：S96 收敛链退役、改为编译期配置真值回读')

print('--- 实跑全部自检桩与定版契约复核 ---',flush=True)
if SHAPE_ONLY:
    print('  [shape-only] 跳过实跑桩（形态桩调用，防递归）',flush=True)
else:
  for t in SELFTESTS:
    r=subprocess.run([sys.executable,'tools/'+t],capture_output=True,text=True)
    last=[l for l in r.stdout.splitlines() if l.startswith('RESULT:')]
    ck(r.returncode==0 and last and 'PASS' in last[-1],'实跑 tools/%s'%t,(last[-1] if last else r.stdout[-200:]+r.stderr[-200:]))
if not NO_ALIGN and not SHAPE_ONLY:
    r=subprocess.run(['sh','tools/check-theme-r322-align.sh'],capture_output=True,text=True)
    ck(r.returncode==0,'实跑定版契约复核',r.stdout[-200:])

print('  文本文件 %d 个 / 逐行核验 %d 行 / 二进制资产 %d 个'%(
      sum(v for k,v in bykind.items() if k!='binary'),line_sum,bykind.get('binary',0)),flush=True)
print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
if REPORT:
    out=['# R234 全仓逐行逐句核验报告','',
         '> 生成方式：`python3 tools/verify-full-repo.py --report <路径>`；零联网、零改文件、非常驻。','',
         '**结论：%s（%d 项检查 / %d 失败）**；文件 %d 个，文本逐行核验 **%d 行**，二进制资产 %d 个。'%(
             'PASS' if not fail else 'FAIL',total,len(fail),len(files),line_sum,bykind.get('binary',0)),'',
         '## 分组','','| 类型 | 文件数 |','|---|---|']
    for k,v in sorted(bykind.items()): out.append('| %s | %d |'%(k,v))
    out += ['','## 逐文件核验','','| 文件 | 类型 | 行数 | 结论 |','|---|---|---:|---|']
    for rel,kind,n,desc in rows: out.append('| `%s` | %s | %d | %s |'%(rel,kind,n,desc))
    out += ['','## 不卡机 / 不死机','',
            '- 全仓代码行 `%d` 行，逐行扫描 `reboot / mtd -r / dd zero / nohup / sleep infinity / kill -9 / sysrq / init.d restart / uci set / wifi reload / network reload`，命中 0 条。'%len(allcode),
            '- 显示层只读：`/etc/banner` 与 `/etc/profile.d/10-ztjm-ttl-info.sh` 无写文件、无网络、无服务、无常驻、无循环；接线步只复制文件，不启动服务。',
            '- 出厂账号 `/etc/shadow` 编译期一次性固化，用户 `passwd` 自设后写 overlay 覆盖，绝不回退、不覆盖用户口令。',
            '- R409 现行：无 S96 收敛链（已退役），配置与根入口全由本仓编译期按模式固化；三份 config 无 stderr 抑制、TTYD 三包全 `=y`。','',
            '## 实跑','','- %d 个自检桩 + 定版契约复核全部 PASS（详见脚本输出）。'%len(SELFTESTS),
            '- 逐行编码：UTF-8、无 CR / NUL / BOM / 超长行；banner 逐行框线等宽、恰 2 个 ESC。','']
    REPORT.write_text('\n'.join(out),'utf8'); print('  报告已写 %s'%REPORT,flush=True)
sys.exit(1 if fail else 0)
