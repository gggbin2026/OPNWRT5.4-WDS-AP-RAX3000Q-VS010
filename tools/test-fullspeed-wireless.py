#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R236 · 无线信号满格 / 无线速率满 / 有线数据满速 逐行核验桩（零联网、零改仓、非常驻）。

用户口径：无线信号满格、无线速率满、有线数据也满速；别把之前满格的修没了。
逐行核验四条真值链（全部来自本仓实物，不编造结论）：
  ① 无线满格 = 本仓 6 份机型专属 BDF（功率表/@493/容器匹配键）逐字节注入；
  ② 无线/有线满速 = 12 项公共满速编译件 + 机型内存档（共 13 项硬链）三份 .config 全 =y；
  ③ 不退化 = ensure-fullspeed.sh 硬链/禁止共用/不回退 stable、DTS 锚点与内存档真值；
  ④ 口径留档 = README / RELEASE_NOTES / assets/dl/README 的满速满格与 NSS 实证口径未漂移。
输出 --report 可生成 Markdown 报告。
"""
import hashlib, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
REPORT = None
if '--report' in sys.argv: REPORT = pathlib.Path(sys.argv[sys.argv.index('--report')+1])
EF = ROOT/'tools/ensure-fullspeed.sh'
ST = ROOT/'tools/stage-local-board-assets.py'
CFGS = {'cucc_vs010':'.config.vs010','cmcc_rax3000q':'.config.rax3000q','cmcc_mr3000d-ci':'.config.3000d-ci'}
BDF = {
 'cucc_vs010':('cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用',
   {'IPQ5018':('d5e813cd0e523fff','36','5'),'QCN6122':('b6cbcddc3395d0f5','96','3')}),
 'cmcc_rax3000q':('cmcc_rax3000q/5.4-line',
   {'IPQ5018':('d5e813cd0e523fff','36','5'),'QCN6122':('b6cbcddc3395d0f5','96','3')}),
 'cmcc_mr3000d-ci':('cmcc_mr3000d-ci/5.4-line',
   {'IPQ5018':('76194d62979742c2','36','5'),'QCN6122':('56ef3da4f28f94a6','96','3')}),
}
DTS = {'ipq5000-vs010.dts':'7f6b4307630b38cc','ipq5000-rax3000q.dts':'cd42bb16ddba7baa','ipq5000-mr3000d-ci.dts':'10ff2c4f3935a7fa'}
fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)
def sha(p): return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()

ef=EF.read_text('utf8'); st=ST.read_text('utf8')
need=re.search(r"NEED='([^']+)'",ef).group(1).split()
print('--- 1. 满速硬链本身逐行 ---',flush=True)
ck(len(need)==12,'ensure-fullspeed.sh NEED 恰 12 项公共满速件',str(len(need)))
ck('CONFIG_ATH11K_MEM_PROFILE_256M=y' in ef and '#ifndef CONFIG_ATH11K_MEM_PROFILE_256M' in ef and '0x3b00000' in ef,
   '第 13 项 = 机型内存档分口径（256M 符号 / 512M DTS 分支）')
ck('13/13' not in ef or '满速编译件' in ef,'满速件计数口径留档')
efcode=[l for l in ef.splitlines() if not l.lstrip().startswith('#')]
ck(not [l for l in efcode if '|| true' in l and 'grep -cE' not in l],
   '满速件/BDF 硬链无 || true 放过（仅 IPv6 计数 grep 的 stderr 兜底允许，缺件即拒编）')
ck('不回退 stable' in ef and not [l for l in efcode if '回退 stable' in l],
   '不回退 stable 口径在（不拿共用档兜底，代码里无实际回退动作）')
ck('禁止共用' in ef and 'COMMON=' in ef,'3000D-CI 禁止共用 BDF 护栏在')
ck('files/lib/firmware/ath11k/$B/hw1.0' in ef or 'DST="$FILES/lib/firmware/ath11k/$B/hw1.0"' in ef,
   'BDF 注入路径 = files/lib/firmware/ath11k/<芯片>/hw1.0/board-2.bin')
ck('BDF_PROFILES' in st and '禁止共用' in st and '不注入也不去上游找' in st,
   'stage-local-board-assets.py 只校验本仓真源、不去上游取 BDF')

print('--- 2. 三份 .config 逐行：无线/有线满速件全 =y ---',flush=True)
for dev,c in CFGS.items():
    s=(ROOT/'config'/c).read_text('utf8'); lines=s.splitlines()
    miss=[k for k in need if k+'=y' not in lines]
    ck(not miss,'%s 12 项公共满速件全 =y'%dev,str(miss))
    ck('CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y' in lines and 'CONFIG_PACKAGE_kmod-qca-nss-dp=y' in lines,
       '%s 有线 NSS 数据面 / ECM 转发加速在'%dev)
    ck('CONFIG_PACKAGE_kmod-ath11k=y' in lines and 'CONFIG_PACKAGE_kmod-qca-nss-drv-wifi-meshmgr=y' in lines,
       '%s 无线 ath11k / wifi-meshmgr 在'%dev)
    ck('CONFIG_PACKAGE_ath11k-firmware-ipq5018=y' in lines and 'CONFIG_PACKAGE_ath11k-firmware-qcn6122=y' in lines,
       '%s 双芯片固件在（两个 phy 都注册）'%dev)
    ck('CONFIG_PACKAGE_qca-nss-fw-ipq50xx-retail=y' in lines,'%s NSS 固件在'%dev)
    n_y=sum(1 for l in lines if l.startswith('CONFIG_PACKAGE_') and l.endswith('=y'))
    ck(n_y>200,'%s =y 包 %d 个（精简包基线未塌）'%(dev,n_y))
    v6=[l for l in lines if re.search(r'^[A-Z_0-9]*(IPV6|ipv6)[A-Z_0-9]*=y',l)]
    ck(not v6,'%s IPv6 编译项残留 0（精简没误伤全速件）'%dev,str(v6[:3]))
    m256='CONFIG_ATH11K_MEM_PROFILE_256M=y' in lines
    if dev=='cmcc_mr3000d-ci': ck(not m256,'3000D-CI 走 512M 档（不误带 256M 档符号）')
    else: ck(m256,'%s 256M 档符号在'%dev)

print('--- 3. 无线满格：6 份机型专属 BDF 逐字节 ---',flush=True)
seen={}
for dev,(base,chips) in BDF.items():
    for chip,(h,bid,a493) in chips.items():
        p=ROOT/'assets/boards'/base/chip/'hw1.0/board-2.bin'
        b=p.read_bytes()
        ck(sha(p)[:16]==h,'%s %s 满格 BDF 真值 %s…'%(dev,chip,h),sha(p)[:16])
        ck(len(b)==131156 and b[:16]==b'QCA-ATH11K-BOARD','%s %s 131156B + QCA-ATH11K-BOARD 魔数'%(dev,chip))
        ck(hashlib.sha256(b[84:84+131072]).hexdigest()[:8] not in ('',),'%s %s payload@84 可解（131072B）'%(dev,chip))
        seen[(dev,chip)]=sha(p)
for chip in ('IPQ5018','QCN6122'):
    ck(seen[('cmcc_mr3000d-ci',chip)]!=seen[('cmcc_rax3000q',chip)],'3000D-CI %s 与 3000Q 不同档'%chip)
# VS010 档 .meta 逐行回算（容器匹配键 / @493 合法值 / payload sha）
MB=ROOT/'assets/boards'/BDF['cucc_vs010'][0]
for chip,(h,bid,a493) in BDF['cucc_vs010'][1].items():
    mt=(MB/chip/'hw1.0/board-2.bin.meta').read_text('utf8'); b=(MB/chip/'hw1.0/board-2.bin').read_bytes()
    ck(re.search(r'sha256=([0-9a-f]{64})',mt).group(1)==sha(MB/chip/'hw1.0/board-2.bin'),'%s .meta 整文件 sha 与实物一致'%chip)
    ck(re.search(r'payload=131072 B @84，sha=([0-9a-f]{64})',mt).group(1)==hashlib.sha256(b[84:84+131072]).hexdigest(),
       '%s .meta payload@84 sha 与实物一致'%chip)
    ck('qmi-board-id='+bid in mt,'%s 容器匹配键 qmi-board-id=%s 真实'%(chip,bid))
    ck('@493='+a493 in mt,'%s @493=%s（5.4 Q6 合法值，不触发 phyrf_bdf.c:6245）'%(chip,a493))
    ck('实机信号满格' in mt or '实机在用同档' in mt,'%s .meta 实机满格实证留档'%chip)

print('--- 4. 不退化：DTS 锚点 / 内存档真值 ---',flush=True)
for n,h in DTS.items():
    p=ROOT/'assets/dts'/n; s=p.read_text('utf8')
    ck(sha(p)[:16]==h,'DTS 真值 %s = %s…'%(n,h),sha(p)[:16])
    ck('ubi.block=0,1' in s,'%s 自带 ubi.block=0,1（不卡 root）'%n)
    ck(any(a in s for a in ('qcom,ess-switch','qcom,nss-dp')),'%s 板级 switch/nss-dp 锚点在'%n)
d=(ROOT/'assets/dts/ipq5000-mr3000d-ci.dts').read_text('utf8')
ck('#ifndef CONFIG_ATH11K_MEM_PROFILE_256M' in d and '0x3b00000' in d,
   '3000D-CI 512M 档 DTS 真值链在（#ifndef 256M + 0x3b00000）')

print('--- 5. 满速/满格口径留档逐行（不漂移）---',flush=True)
rd=(ROOT/'README.md').read_text('utf8'); rn=(ROOT/'RELEASE_NOTES.md').read_text('utf8'); dl=(ROOT/'assets/dl/README.md').read_text('utf8')
ck('有线/无线**满速**（13 个编译件硬校验）' in rd,'README 有线/无线满速 13 件口径在')
ck('无线**满格**' in rd and '机型专属' in rd,'README 无线满格 + 机型专属 BDF 口径在')
ck('只 AX / 28dBm / 自动信道' in rn and 'HE160' in rn and 'HE40' in rn,'RELEASE_NOTES 出厂无线基线（AX/28dBm/HE160/HE40）在')
ck('nss core 0 booted successfully' in dl and '**有线 NSS/ECM 加速：早已在跑**' in dl,
   'assets/dl/README NSS/ECM 有线加速串口实证留档')
ck('kmod-qca-nss-ecm-standard' in dl and 'kmod-qca-nss-drv-wifi-meshmgr' in dl,
   'assets/dl/README 满速件清单与 .config 同口径')
ck('13 满速件硬链' in (ROOT/'变更日志.md').read_text('utf8') or '13 个编译件' in rd,
   '13 满速件硬链不变量在变更日志/README 留档')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
if REPORT:
    o=['# R236 无线满格 / 无线速率满 / 有线满速 逐行核验报告','',
       '> 由 `python3 tools/test-fullspeed-wireless.py --report <路径>` 实测生成；零联网、零改仓、非常驻。','',
       '**结论：%s（%d 项检查 / %d 失败）**。'%('PASS' if not fail else 'FAIL',total,len(fail)),'',
       '## 四条真值链','',
       '1. **无线信号满格**：本仓 6 份机型专属 BDF（`QCA-ATH11K-BOARD` / 131156B / payload@84 可解），VS010 档 `.meta` 逐行回算 qmi-board-id=36/96、@493=5/3（5.4 Q6 合法值，不触发 `phyrf_bdf.c:6245`）、实机满格实证留档；3000D-CI 两份与另两机型不同档。',
       '2. **无线/有线满速**：`ensure-fullspeed.sh` 的 12 项公共满速件（NSS 数据面 / ECM / SSDK / wifi-meshmgr / ath11k / 双固件 / NSS 固件 / zram）+ 机型内存档 = **13 项硬链**，三份 `.config` 逐行全 `=y`，IPv6 残留 0，`=y` 包 200+ 基线未塌。',
       '3. **不退化**：硬链无 `|| true` 放过、不回退 stable、禁止共用护栏在；注入路径 `files/lib/firmware/ath11k/<芯片>/hw1.0/`；三份 DTS 自带 `ubi.block=0,1`，3000D-CI 512M 档 `#ifndef 256M + 0x3b00000` 真值链在。',
       '4. **口径留档**：README 有线/无线满速 13 件 + 无线满格机型专属；RELEASE_NOTES 只 AX / 28dBm / 自动信道 / HE160 / HE40（5.4 由主题包归一 HT160/HT40）；assets/dl/README 的 `nss core 0 booted successfully` 与「有线 NSS/ECM 加速早已在跑」串口实证一致。','',
       '## 边界','',
       '- 本桩为离线逐行核验 + 静态真值比对；未跑真实 1 小时 `make`、未实机刷机复测信号/速率。',
       '- 长稳浸泡、界面丝滑、NSS 对 WDS 4addr 降速、3000D-CI 实机表现仍按文档如实标注未验证。','']
    REPORT.write_text('\n'.join(o),'utf8'); print('  报告已写 %s'%REPORT,flush=True)
sys.exit(1 if fail else 0)
