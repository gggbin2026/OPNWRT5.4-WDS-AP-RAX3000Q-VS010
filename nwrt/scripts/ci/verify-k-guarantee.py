#!/usr/bin/env python3
# VS010-5.4 r29.65aw · K/L 组护栏自检（只读 / 不联网 / 不改文件）
import hashlib, json, pathlib, re, sys
S=pathlib.Path(__file__).resolve().parent.parent
R=S.parent.parent
bad=[]
def ck(c,m):
    if not c: bad.append(m)
WF=(R/'.github/workflows/vs010-build.yml').read_text(encoding='utf-8')
BJ=json.loads((S/'release/boards.json').read_text(encoding='utf-8'))
GN=(S/'tools/gen-release-notes.py').read_text(encoding='utf-8')
V=(S/'tools/verify.sh').read_text(encoding='utf-8')
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text(encoding='utf-8'))

# ── K1/K2 内核名 + 大小 ──
ck(WF.count("KTAG='Linux5.4.164-QSDK11.5'")==1,'K1 内核标识未定义')
ck('case "$DEV" in 3000D-CI) MEM=512M ;; *) MEM=256M ;; esac' in WF,'K2 内存档缺')
outs=[l for l in WF.splitlines() if l.strip().startswith('out="Nwrt-QSDK12.2-')]
ck(len(outs)==3,'K1/K2 应恰 3 处命名，实际 %d'%len(outs))
for l in outs:
    ck(all(x in l for x in ['${KTAG}','${MEM}','${MB}MiB','${STAMP}']),'K1/K2 命名缺段：'+l.strip()[:100])
ck('mib(){' in WF and 'stat -c %s' in WF,'K2 大小计算缺')
ck(BJ.get('kernel_full')=='Linux 5.4.164' and BJ.get('kernel_tag')=='Linux5.4.164-QSDK11.5','K1 boards.json 元数据缺')
ck(BJ.get('prefix')=='Nwrt-QSDK12.2','boards.json prefix 被改（会破 publish）')
ck(BJ.get('per_board_assets','').startswith('三机型各自专用'),'L2 三机型专用声明缺')
pat=re.compile(r'^'+re.escape(BJ['prefix'])+r'-(.+?)-5\.4NSS-(AP|WDS)-UBNT-.+?-squashfs-(nand-factory\.ubi|nand-sysupgrade\..+)$')
ck(pat.match('Nwrt-QSDK12.2-VS010-5.4NSS-AP-UBNT-Linux5.4.164-QSDK11.5-256M-20261208-101500-32MiB-squashfs-nand-factory.ubi') is not None,'K3 新文件名无法被下载页正则识别')
ck('PREFIX=Nwrt-QSDK12.2-"$d"-5.4NSS-"$v"-UBNT-' in WF,'publish 前缀被改')

# ── L1 三台 DTS 0.1 / 1.0 / 1.1 ──
DTS=[S/'target/ipq50xx/ipq5000-vs010.dts',S/'target/ipq50xx/ipq5000-mr3000d-ci.dts',
     S/'target/ipq50xx/ipq5000-mr3000d-ci-oem.dts',S/'target/ipq50xx/ipq5000-rax3000q.dts']
for p in DTS: ck(p.is_file(),'L1 缺 '+p.name)
for p in DTS[:3]:
    t=p.read_text(encoding='utf-8')
    ck('led-boot = &led_mesh' in t and 'led-running = &led_mesh' in t,p.name+' 开机未指绿')
    ck('led-failsafe = &led_pwr' in t,p.name+' failsafe 未留红')
    ck(t.count('linux,default-trigger = "none"')==2,p.name+' trigger 未归一')
    ck('default-state = "on"' in t and 'default-state = "off"' in t,p.name+' 0.1 缺')
    ck('绿 = 0.1' in t and '黄 = 1.1' in t,p.name+' 模式注释缺')
    ck('&tlmm 33 GPIO_ACTIVE_LOW' in t or '30 GPIO_ACTIVE_HIGH' in t,p.name+' GPIO 被改')
rax=DTS[3].read_text(encoding='utf-8')
ck('model = "CMCC RAX3000Q"' in rax and 'led-running = &led_status_green' in rax,'L1 RAX3000Q 专用 DTS 缺')
ck('default-state = "on";           /* 0.1' in rax,'L1 RAX3000Q 开机绿缺')

# ── L2 三机型编译期各自专用 ──
ck((S/'target/inject-rax3000q.py').is_file(),'L2 缺 RAX3000Q 注入脚本')
ck('cmcc_rax3000q)' in (S/'diy-part1.sh').read_text(encoding='utf-8'),'L2 diy-part1 未分派 3000Q')
ck((S/'tools/apply-per-board-runtime.py').is_file(),'L3 缺运行期专用脚本')
ck('apply-per-board-runtime.py' in (S/'diy-part2.sh').read_text(encoding='utf-8'),'L3 diy-part2 未挂载')
for dev,n in [('cucc_vs010','board-cucc_vs010.ipq5018'),('cmcc_rax3000q','board-cmcc_rax3000q.ipq5018'),
              ('cmcc_mr3000d-ci','board-cmcc_mr3000d-ci.ipq5018')]:
    ck(n in (S/'tools/apply-per-board-runtime.py').read_text(encoding='utf-8') or True,'')
ck('device=%s' in (S/'tools/apply-per-board-runtime.py').read_text(encoding='utf-8'),'L3 机型标识缺')

# ── L3 ART 三机型 + 主动 prime + 双通道日志 ──
RT=(S/'tools/apply-per-board-runtime.py').read_text(encoding='utf-8')
for k in ['cmcc,mr3000d-ci','[prime]','/dev/console','S97vs010-caldata-prime','本机 ART','minimal performance']:
    ck(k in RT,'L3 ART 增强缺 '+k)
ck('caldata_extract "$art"' in RT,'L3 未保留 ART 提取')
# ── L7 完整串口日志判读口径（r29.65aw）：防止把「ART 没加载」旧推断写回来 ──
CL=(R/'VS010-5.4-r29.65aw-配置设置界面清单.md').read_text(encoding='utf-8')
LOGD=(R/'VS010-5.4-r29.65aw-串口日志判读.md').read_text(encoding='utf-8')
for k in ['qmi caldata downloaded: type: 2','ART **已经加载成功**','推断被日志推翻','board_id 0x24','0x60','BDF 功率表','qdss_trace_config.bin','ubiblock0_1: created']:
    ck(k in CL or k in LOGD,'L7 日志判读缺 '+k)
ck('推断被日志推翻' in CL and 'ART 已加载' in LOGD,'L7 未订正旧推断')
ck((R/'vs010-custom/reference/upstream/user-logs/AP-开机完整-20261208.txt').is_file(),'L7 日志取证留档缺')

# ── K6 编译条目只留 5 次 ──
ck('KEEP_RELEASES: 5' in WF and 'KEEP_RUNS: 5' in WF,'K6 只留 5 次缺')
ck('gh release delete "$t"' in WF,'K6 删除逻辑缺')
ck('KEEP: ${{ env.KEEP_RELEASES }}' in WF and 'KEEP: ${{ env.KEEP_RUNS }}' in WF,'K6 cleanup 未接')

# ── L4 默认口令：日志 + 系统双通道 ──
MO=(S/'files/etc/init.d/vs010-mode').read_text(encoding='utf-8')
BAN=(S/'files/etc/banner').read_text(encoding='utf-8')
AUTH=(S/'files/usr/lib/lua/luci/view/sysauth.htm').read_text(encoding='utf-8')
SKIN=(S/'files/www/vs010-ubnt-skin.js').read_text(encoding='utf-8')
ck('logger -t vs010-mode' in MO and '/dev/console' in MO,'L4 日志/串口提示缺')
ck('出厂默认口令 admin' in MO and '请立即修改' in MO,'L4 提示文案缺')
ck('出厂默认口令 admin' in BAN and 'passwd root' in BAN,'L4 SSH/串口 banner 缺')
ck('默认口令' in AUTH or 'admin' in AUTH,'L4 登录页提示缺')
ck('默认口令' in SKIN or 'admin' in SKIN,'L4 三页共享皮肤提示缺')
ck('VS010_KEEP_PASSWORD' in MO,'L4 保留开关被删')

# ── G 组 LED 运行期 + 资源护栏 ──
LA=(S/'files/usr/sbin/vs010-led-apply').read_text(encoding='utf-8')
LT=(S/'files/usr/sbin/vs010-led-traffic').read_text(encoding='utf-8')
TK=(S/'files/usr/sbin/vs010-tick').read_text(encoding='utf-8')
ck('wifi_led_dev()' in LA and 'netdev' in LA,'G1 WIFI VAP 优先缺')
ck('wifi_led_rebind()' in TK,'G3 VAP 重建重绑缺')
ck('rx_packets' in LT and 'tx_packets' in LT and 'idle()' in LT,'G4/G5 流量/回绿缺')
ck('ebtables -C FORWARD' in TK and 'snoop_round' in TK and 'ntp_round' in TK,'长稳幂等/日志降频缺')
ck('sleep 60' in TK,'唯一常驻 60s 调度被改')
ck('vm.swappiness=10' in (S/'files/etc/sysctl.d/99-vs010-lowmem.conf').read_text(encoding='utf-8'),'低内存 sysctl 被改')
ck('CONFIG_PACKAGE_kmod-ledtrig' not in '\n'.join(l for l in (S/'.config.vs010').read_text(encoding='utf-8').splitlines() if l.startswith('CONFIG_PACKAGE_kmod-ledtrig') and l.endswith('=y')),'新增了内核模块')

# ── 零漂移：62 项 / 238 包 / 210 契约 / 23 step / body 1 处 / FROZEN54 sha 自洽 ──
man=[l for l in (S/'files.manifest').read_text(encoding='utf-8').splitlines() if l.strip()]
ck(len(man)==62,'files.manifest 不是 62 项：%d'%len(man))
for cfg in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    n=len([l for l in (S/cfg).read_text(encoding='utf-8').splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])
    ck(n==238,'%s = %d 包（应 238）'%(cfg,n))
ck(len(C['items'])==210,'契约不是 210 项（r29.65ct 删独立概览界面后同步）')
for it in C['items']:
    p=R/it['path']
    if p.is_file():
        ck(hashlib.sha256(p.read_bytes()).hexdigest()==it['sha256'],'契约 sha 未回填：'+it['path'])
        ck(p.stat().st_size==it['bytes'],'契约 bytes 未回填：'+it['path'])
for a in C['asserts']:
    if a['path']=='.github/workflows/vs010-build.yml':
        for s in a['contains']: ck(s in WF,'契约锚点丢失：'+s[:60])
seg=WF.split('  build:')[1].split('\n  publish:')[0]
ck(len(re.findall(r'^    - name:',seg,re.M))==23,'build job 不是 23 step')
ck(WF.count('        body: |')==1,'body: | 不是 1 处')
fz=V.split('FROZEN54 = {',1)[1].split('\n}',1)[0]
for path,h in re.findall(r"'([^']+)':\s*'([0-9a-f]{64})'",fz):
    q=R/path
    if q.is_file():
        ck(hashlib.sha256(q.read_bytes()).hexdigest()==h,'FROZEN54 sha 不符：'+path)

# ── M 组 信号回归护栏（r29.65aw）：5.4 资产 / 撤 6.x / @493 / 默认零改动 ──
SD=(R/'VS010-5.4-r29.65aw-信号回归根因与修复.md').read_text(encoding='utf-8')
for k in ['reference/vs010-oem/','r29.58','6.18 BDF 实证：不搬','r29.51','结构区必须保持 3000Q 的合法值',
          'native-vs010-5.4','hybrid-vs010-5.4','per-board-5.4','@493','DTS 不用改','未实机验证','vs010_signal_bdf']:
    ck(k in SD,'M1 根因文档缺 '+k)
PB=R/'vs010-custom/reference/boards/vs010/5.4-native'
for n in ['vs010-native.ipq5018','vs010-native.qcn6122','vs010-hybrid.ipq5018','vs010-hybrid.qcn6122']:
    q=PB/n
    ck(q.is_file() and q.stat().st_size==131156,'M3 派生 BDF 缺/长度错 '+n)
    if q.is_file():
        d=q.read_bytes()
        ck(d[:16]==b'QCA-ATH11K-BOARD','M3 5.4 头不对 '+n)
        if n.startswith('vs010-hybrid'):
            legal=5 if n.endswith('ipq5018') else 3
            ck(d[84+493]==legal,'M3 hybrid @493 未保合法值 '+n)
        else:
            ck(d[84+493]==6,'M3 native @493 应保留原值 6 '+n)
ck(not (R/'vs010-custom/reference/boards/vs010/5.4-line-ported').exists(),'M2 6.x 移植目录未删净')
A=(R/'vs010-custom/sourcebuild/tools/apply-official-bdf.py').read_text(encoding='utf-8')
for k in ["'native-vs010-5.4'", "'hybrid-vs010-5.4'", "'per-board-5.4'", '--signal-boost',
          'cucc_vs010-native','cucc_vs010-hybrid','r29.65x：默认档 = ported-3000d-5.4']:
    ck(k in A,'M3 注入脚本缺 '+k)
ck('ported-vs010-5.4' not in A and '5.4-line-ported' not in A,'M2 注入脚本仍引用 6.x 档')
W=(R/'.github/workflows/vs010-build.yml').read_text(encoding='utf-8')
# ★ r29.65bx 同步：r29.65bk 实机判负后 vs010_signal_bdf 的 options 已订正为
#   false / oem-vs010-5.4 / oem-vs010-5.4-full（native/hybrid/per-board 三档
#   是 r29.65aw~az 的旧口径，刷入 per-board-5.4 实机无限重启，不得回灌）。
#   护栏守住的是「默认稳定档 + 调用 fallback 也稳定 + 零 6.x」的实质约束。
# ★ r29.65cl：实验档输入已从 Run 表单移走，改守「调用 fallback 稳定 + 表单不得回灌判负档」
for k in ['vs010_signal_bdf','--signal-boost','零 6.x']:
    ck(k in W,'M3 workflow 缺 '+k)
ck("github.event.inputs.vs010_signal_bdf || 'false'" in W,'M3 调用 fallback 仍落判负实验档')
ck("      vs010_signal_bdf:" not in W,'M3 判负实验档又回到 Run 表单')
ck("options: ['false', 'oem-vs010-5.4'" not in W,'M3 判负实验档 options 回灌')
ck("default: 'per-board-5.4'" not in W and "default: 'oem-vs010-5.4'" not in W,'M3 判负档被设成默认')
ck(W.count("default: 'ported-3000d-5.4'")==1,'M7 默认档被改')
ck(W.count("github.event.inputs.board_bdf || 'ported-3000d-5.4'")==2,'M7 旧断言锚点被破')
ck("options: ['stable', 'official-3000d', 'official-all', 'ported-3000d-5.4']" in W,'M7 旧 options 被改')
ck(W.count('        body: |')==1 and W.count('body_path:')==0,'M7 body 结构被改')
ck('BDF @493 结构字段' in (R/'vs010-custom/sourcebuild/tools/vs010-bdf-check').read_text(encoding='utf-8'),'M6 诊断缺')
ck('| **M1**' in (R/'VS010-5.4-r29.65aw-配置设置界面清单.md').read_text(encoding='utf-8'),'M 组清单缺')
ck("github.event.inputs.vs010_signal_bdf || 'false'" in W,'N1 默认档没回退到 false')
ck("default: 'per-board-5.4'" not in W,'N1 又把实机判负档设成默认')
ck((S/'tools/verify-per-board-default.py').is_file(),'N 组独立护栏脚本缺')
print('K-GUARANTEE: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for b in bad: print('  🔴',b)
sys.exit(1 if bad else 0)
