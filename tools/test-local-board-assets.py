#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R224/R228/R229 · 本仓板级资产兜底自检（临时树实桩，零联网、零编译）。
R229：桩 .config 模拟 make defconfig 之后的真实形态 —— 上游 R1 树无
ipq-wifi-cmcc_mr3000d-ci 包定义，该 CONFIG_PACKAGE_* 行按设计被丢弃。
真跑 stage-local-board-assets.py / apply-led-dts-mode.py / upstream-first.py /
ensure-fullspeed.sh，覆盖「上游有 / 上游缺 / 上游改地址 / 上游整个没有 / 真掉档」。
"""
import pathlib, subprocess, tempfile, shutil, sys, json, os, hashlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
A = ROOT / 'assets/dts'; B = ROOT / 'assets/boards'
STAGE = ROOT / 'tools/stage-local-board-assets.py'
APPLY = ROOT / 'tools/apply-led-dts-mode.py'
UP = ROOT / 'tools/upstream-first.py'
FULL = ROOT / 'tools/ensure-fullspeed.sh'
DEV2DTS = {'cucc_vs010': 'ipq5000-vs010.dts', 'cmcc_rax3000q': 'ipq5000-rax3000q.dts',
           'cmcc_mr3000d-ci': 'ipq5000-mr3000d-ci.dts'}
NEED = ['CONFIG_PACKAGE_kmod-qca-nss-drv','CONFIG_PACKAGE_kmod-qca-nss-dp','CONFIG_PACKAGE_kmod-qca-nss-ecm-standard',
        'CONFIG_PACKAGE_kmod-qca-nss-drv-wifi-meshmgr','CONFIG_PACKAGE_kmod-qca-ssdk-nohnat','CONFIG_PACKAGE_kmod-ath11k',
        'CONFIG_PACKAGE_ath11k-firmware-ipq5018','CONFIG_PACKAGE_ath11k-firmware-qcn6122','CONFIG_PACKAGE_qca-nss-fw-ipq50xx-retail',
        'CONFIG_ATH11K_NSS_SUPPORT','CONFIG_ATH11K_MEM_PROFILE_256M','CONFIG_PACKAGE_kmod-zram','CONFIG_PACKAGE_zram-swap',
         # R265：defconfig 后真实形态含 ECM 编译期依赖链 5 项（上游 qca-nss-ecm/Makefile:38），缺一 ②c 段判红
         'CONFIG_PACKAGE_kmod-ipt-conntrack','CONFIG_PACKAGE_iptables-mod-extra','CONFIG_PACKAGE_iptables',
         'CONFIG_PACKAGE_kmod-ipt-extra','CONFIG_PACKAGE_kmod-br-netfilter',
         # R266：defconfig 后 .config 必有 target 符号 + 被 + 依赖自动选中的四项，
         # 供 ②d 校验 ECM 的 @(TARGET_...) 目标条件与 iptables 链完整闭包
         'CONFIG_TARGET_ipq50xx','CONFIG_PACKAGE_kmod-pppoe','CONFIG_PACKAGE_kmod-ipt-core',
         'CONFIG_PACKAGE_libip4tc','CONFIG_PACKAGE_libxtables']
fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)

def run(cmd, env=None, cwd=None):
    return subprocess.run(cmd, env={**os.environ, **(env or {})}, cwd=cwd,
                          capture_output=True, text=True, timeout=120)
def stage(tree, report=None):
    cmd=['python3',str(STAGE),'--tree',str(tree),'--assets',str(A),'--boards',str(B)]
    if report: cmd+=['--report',str(report)]
    return run(cmd)
def apply(tree, dev, dts_dir=''):
    cmd=['python3',str(APPLY),'--device',dev,'--tree',str(tree),'--assets',str(A)]
    if dts_dir: cmd+=['--dts-dir',dts_dir]
    return run(cmd)
def dtsdir_from(log):
    return next((l.split('=',1)[1] for l in reversed(log.splitlines()) if l.startswith('DTS_DIR=')), 'target/linux/ipq50xx/dts')

def framework(tree, dev=None):
    """造最小上游编译框架（不含任何 DTS / ipq-wifi BDF）。
    R228：3000D-CI 是 512M 档机型（上游无 ATH11K_MEM_PROFILE 符号），桩 .config
    去掉 256M 档符号、补机型专属 ipq-wifi 包，并带上本仓 assets/dts 供 512M 档真值链核验。"""
    (tree/'target/linux/ipq50xx/image').mkdir(parents=True,exist_ok=True)
    (tree/'target/linux/ipq50xx/Makefile').write_text('BOARD:=ipq50xx\nKERNEL_PATCHVER:=5.4\nd5fcb18e5420670c8734c6a659873e73adab6dac\n','utf8')
    (tree/'target/linux/ipq50xx/image/Makefile').write_text('define Device/cmcc_rax3000q\nendef\n','utf8')
    (tree/'package/kernel/qca/qca-nss-drv').mkdir(parents=True,exist_ok=True)
    (tree/'package/kernel/qca/qca-nss-drv/Makefile').write_text('PKG_NAME:=qca-nss-drv\n','utf8')
    # R266：写编译现场的上游 ECM Makefile 原文片段（续行 / 条件依赖 / standard 变体同构），
    # 让 ensure-fullspeed.sh ②d 真的从 Makefile 动态解析 DEPENDS 反查 .config，不走内置兜底。
    (tree/'openwrt/package/kernel/qca/qca-nss-ecm').mkdir(parents=True,exist_ok=True)
    (tree/'openwrt/package/kernel/qca/qca-nss-ecm/Makefile').write_text('''define KernelPackage/qca-nss-ecm/Default
  SECTION:=kernel
  DEPENDS:=@(TARGET_ipq50xx||TARGET_ipq60xx||TARGET_ipq806x||TARGET_ipq807x) \\
\t+kmod-ipt-conntrack +iptables-mod-extra \\
\t+kmod-qca-nss-drv +kmod-br-netfilter \\
\t+kmod-pppoe \\
\t+PACKAGE_kmod-qca-ovsmgr:kmod-qca-ovsmgr
endef

define KernelPackage/qca-nss-ecm-standard
  $(call KernelPackage/qca-nss-ecm/Default)
  VARIANT:=standard
  DEPENDS+=+PACKAGE_kmod-qca-mcs:kmod-qca-mcs
endef
''','utf8')
    (tree/'openwrt/files').mkdir(parents=True,exist_ok=True)
    # R229：3000D-CI 桩 = defconfig 后形态（无 MEM_PROFILE 符号、无上游 ipq-wifi 包）
    need = NEED if dev != 'cmcc_mr3000d-ci' else \
        [k for k in NEED if k != 'CONFIG_ATH11K_MEM_PROFILE_256M']
    (tree/'openwrt/.config').write_text('\n'.join(k+'=y' for k in need)+'\n','utf8')
    # GITHUB_WORKSPACE 根就是本仓 checkout, assets/ 在位（ensure-fullspeed.sh 从此处取 BDF）
    shutil.copytree(B, tree/'assets/boards')
    if dev == 'cmcc_mr3000d-ci':
        shutil.copytree(A, tree/'assets/dts')

def upstream_dts(tree, rel, names, mutate=False):
    d=tree/rel; d.mkdir(parents=True,exist_ok=True)
    for n in names:
        s=(A/n).read_text('utf8')
        if mutate:  # 模拟上游 LED 口径不同 + 一个自定义主体标记
            s=s.replace('led-boot = &led_status_green;','led-boot = &led_status_red;')
            s=s.replace('led-boot = &led_mesh;','led-boot = &led_pwr;')
            s+='\n/* R224-UPSTREAM-BODY-MARKER */\n'
        (d/n).write_text(s,'utf8')
    return d

with tempfile.TemporaryDirectory(prefix='r224-assets-') as td:
    T=pathlib.Path(td)
    print('--- 场景 1：本仓资产真值硬校验 ---',flush=True)
    tree=T/'c1'; framework(tree)
    r=stage(tree)
    ck(r.returncode==0 and '三机型 DTS 3/3 在位' in r.stdout, '3 份 DTS + 6 份机型专属 BDF 本仓真值全过', r.stdout[-400:])
    ck('3 机型共 6 份 BDF' in r.stdout and '不去上游取任何 BDF' in r.stdout, 'BDF 口径写死本仓且为机型矩阵')
    ck('三机型 DTS 互异 3/3' in r.stdout, '三机型 DTS 各自独立（编译不同的 DTS）')
    ck('3000D-CI 专属档 ≠ 3000Q/VS010 共用档' in r.stdout, '机型差异化硬护栏生效')
    # 3000D 专属两份与另两机型逐字节不同
    for chip in ('IPQ5018','QCN6122'):
        d=(B/'cmcc_mr3000d-ci/5.4-line'/chip/'hw1.0/board-2.bin').read_bytes()
        q=(B/'cmcc_rax3000q/5.4-line'/chip/'hw1.0/board-2.bin').read_bytes()
        ck(d!=q and len(d)==len(q)==131156, '%s 3000D-CI 专属 payload ≠ 3000Q' % chip)
    # OEM 可选 DTS 留档在位，但不进编译树兜底
    oem=A/'optional/ipq5000-mr3000d-ci-oem.dts'
    ck(oem.is_file() and oem.stat().st_size==14782 and hashlib.sha256(oem.read_bytes()).hexdigest()[:16]=='b2d798bb67385a32',
       '3000D-CI 专属 OEM DTS 留档在位（默认不启用）')
    ck(not (tree/'target/linux/ipq50xx/dts/ipq5000-mr3000d-ci-oem.dts').exists(),
       'stage 不把 optional/ 落进编译树（默认不启用实证）')

    print('--- 场景 2：上游标准目录已有 3 份（不整份替换，只归一 LED）---',flush=True)
    tree=T/'c2'; framework(tree)
    upstream_dts(tree,'target/linux/ipq50xx/dts',list(DEV2DTS.values()),mutate=True)
    before={n:(tree/'target/linux/ipq50xx/dts'/n).read_bytes() for n in DEV2DTS.values()}
    r=stage(tree); dd=dtsdir_from(r.stdout)
    ck(r.returncode==0 and dd=='target/linux/ipq50xx/dts', '标准目录探测正确', r.stdout[-300:])
    ck(all((tree/dd/n).read_bytes()==before[n] for n in DEV2DTS.values()), 'stage 对上游已有 DTS 零改写')
    ok=True; logs=''
    for dev,n in DEV2DTS.items():
        a=apply(tree,dev,dd); ok &= a.returncode==0 and '编译树来源=编译树已有' in a.stdout; logs+=a.stdout+a.stderr
    ck(ok, '三机型 LED 归一 exit=0 且来源标注中性', logs[-500:])
    ck(all(b'R224-UPSTREAM-BODY-MARKER' in (tree/dd/n).read_bytes() for n in DEV2DTS.values()), '上游 DTS 主体标记仍在（不整份替换）')
    ck(all(b'led-boot = &led_pwr;' not in (tree/dd/n).read_bytes() for n in DEV2DTS.values()), '开机绿灯归一确实生效')
    a2=apply(tree,'cmcc_rax3000q',dd)
    ck(a2.returncode==0, '二次归一幂等')

    print('--- 场景 3：上游缺 1 份 DTS → 本仓兜底补齐 ---',flush=True)
    tree=T/'c3'; framework(tree)
    upstream_dts(tree,'target/linux/ipq50xx/dts',['ipq5000-vs010.dts','ipq5000-rax3000q.dts'])
    r=stage(tree); dd=dtsdir_from(r.stdout)
    ck(r.returncode==0 and '本仓兜底 1' in r.stdout, 'stage 报告本仓兜底 1 份', r.stdout[-400:])
    ck((tree/dd/'ipq5000-mr3000d-ci.dts').read_bytes()==(A/'ipq5000-mr3000d-ci.dts').read_bytes(), '缺的那份逐字节来自本仓')
    a=apply(tree,'cmcc_mr3000d-ci',dd)
    ck(a.returncode==0 and '编译树来源=编译树已有' in a.stdout, '补齐后 LED 归一不报错', a.stdout[-400:])
    ck('编译树缺 DTS' not in a.stdout+a.stderr, '不再出现旧的「上游树结构变了」判红')

    print('--- 场景 4：上游 DTS 目录整体改址 → 反查命中 ---',flush=True)
    tree=T/'c4'; framework(tree)
    upstream_dts(tree,'target/linux/ipq50xx/files/arch/arm64/boot/dts/qcom',['ipq5000-rax3000q.dts'])
    r=stage(tree); dd=dtsdir_from(r.stdout)
    ck(r.returncode==0 and '上游 DTS 目录已变址' in r.stdout, '反查命中并打印变址提示', r.stdout[-400:])
    ck(dd=='target/linux/ipq50xx/files/arch/arm64/boot/dts/qcom', 'DTS_DIR 输出真实目录', dd)
    ck(all((tree/dd/n).is_file() for n in DEV2DTS.values()), '变址目录下三机型 DTS 3/3 补齐')
    ok=True
    for dev in DEV2DTS: ok &= apply(tree,dev,dd).returncode==0
    ck(ok, '变址目录三机型 LED 归一全过')

    print('--- 场景 5：上游树完全没有 DTS 目录 → 创建标准路径 + 全量兜底 ---',flush=True)
    tree=T/'c5'; framework(tree)
    r=stage(tree); dd=dtsdir_from(r.stdout)
    ck(r.returncode==0 and '本仓兜底 3' in r.stdout and '已创建标准路径' in r.stdout, '3/3 本仓兜底', r.stdout[-400:])
    ok=True
    for dev in DEV2DTS: ok &= apply(tree,dev,dd).returncode==0
    ck(ok, '无上游树也能归一，编译不因「上游没有」停编')
    # 不跑 stage 直接 apply 也要能自兜底
    tree2=T/'c5b'; framework(tree2)
    a=apply(tree2,'cucc_vs010')
    ck(a.returncode==0 and '编译树来源=本仓兜底' in a.stdout, 'apply 单独跑也能本仓兜底（双保险）', a.stdout[-400:])

    print('--- 场景 6：上游预检不再因 DTS/BDF 缺失而切树 ---',flush=True)
    tree=T/'c6'; framework(tree)
    r=run(['python3',str(UP),'--check',str(tree)])
    ck(r.returncode==0, '框架齐、板级资产全缺 → 预检通过（不回退 kkstone）', r.stdout[-400:])
    ck('板级资产软提示' in r.stdout and '本仓 assets 兜底补位' in r.stdout, '软提示写明本仓兜底')
    (tree/'target/linux/ipq50xx/image/Makefile').unlink()
    r2=run(['python3',str(UP),'--check',str(tree)])
    ck(r2.returncode==1, '编译框架缺 → 仍正确回退（硬检查未退化）', r2.stdout[-300:])

    print('--- 场景 7：三机型各自注入不同 BDF（不依赖上游树任何 ipq-wifi 文件）---',flush=True)
    EXPECT={
      'cucc_vs010':      {'IPQ5018':'d5e813cd0e523fff','QCN6122':'b6cbcddc3395d0f5'},
      'cmcc_rax3000q':   {'IPQ5018':'d5e813cd0e523fff','QCN6122':'b6cbcddc3395d0f5'},
      'cmcc_mr3000d-ci': {'IPQ5018':'76194d62979742c2','QCN6122':'56ef3da4f28f94a6'},
    }
    for dev,wants in EXPECT.items():
        tree=T/('c7-'+dev); framework(tree, dev)
        ck(not (tree/'package/firmware/ipq-wifi').exists(), dev+' 桩树刻意无 ipq-wifi 目录')
        r=run(['sh',str(FULL),dev],env={'GITHUB_WORKSPACE':str(tree)})
        ck(r.returncode==0 and '满速编译件 13/13' in r.stdout,
           dev+' 满速底线 13/13 全过', r.stdout[-500:])
        ck(r.returncode==0 and '满速依赖闭包闭合' in r.stdout and '上游 Makefile 动态解析' in r.stdout,
           dev+' R266 满速闭包从上游 Makefile 动态反查闭合', r.stdout[-500:])
        for chip,want in wants.items():
            p=tree/'openwrt/files/lib/firmware/ath11k'/chip/'hw1.0/board-2.bin'
            ck(p.is_file() and hashlib.sha256(p.read_bytes()).hexdigest()[:16]==want and p.stat().st_size==131156,
               '%s %s 注入逐字节等于本仓机型专属档' % (dev,chip))
    # 3000D 专属 ≠ 另两机型（用户口径：不要共用）
    ck(EXPECT['cmcc_mr3000d-ci'] != EXPECT['cmcc_rax3000q'], '3000D-CI 专属档与 3000Q 真值不同')
    r=run(['sh',str(FULL),'未知道具'],env={'GITHUB_WORKSPACE':str(T/'c7-cucc_vs010')})
    ck(r.returncode==1 and '未知机型' in r.stdout+r.stderr, '未知机型拒编（不回退共用档）', (r.stdout+r.stderr)[-300:])

    print('--- 场景 7b：R266 ECM 依赖被关 → 闭包当场判红（不放水、不静默丢 ECM）---',flush=True)
    tree7b=T/'c7b'; framework(tree7b, 'cucc_vs010')
    cfg=tree7b/'openwrt/.config'
    cfg.write_text(cfg.read_text('utf8').replace('CONFIG_PACKAGE_iptables=y\n',
                                                 '# CONFIG_PACKAGE_iptables is not set\n'),'utf8')
    rb=run(['sh',str(FULL),'cucc_vs010'],env={'GITHUB_WORKSPACE':str(tree7b)})
    ck(rb.returncode==1 and 'iptables' in rb.stdout+rb.stderr,
       'R266 负例：关掉 iptables → ②c 依赖链当场判红并点名（防再出降速固件）', (rb.stdout+rb.stderr)[-400:])
    # 只关 ②d 内置闭包里的 kmod-ipt-core（不在 ②c 5 项、不在 13 满速件）→ 验证动态闭包独立生效
    cfg.write_text(cfg.read_text('utf8').replace('# CONFIG_PACKAGE_iptables is not set\n','CONFIG_PACKAGE_iptables=y\n')
                   .replace('CONFIG_PACKAGE_kmod-ipt-core=y\n','# CONFIG_PACKAGE_kmod-ipt-core is not set\n'),'utf8')
    rc=run(['sh',str(FULL),'cucc_vs010'],env={'GITHUB_WORKSPACE':str(tree7b)})
    ck(rc.returncode==1 and '满速依赖闭包缺口' in rc.stdout+rc.stderr and 'kmod-ipt-core' in rc.stdout+rc.stderr,
       'R266 负例：只缺 iptables 链上的 kmod-ipt-core → ②d 闭包独占判红并点名', (rc.stdout+rc.stderr)[-400:])

    print('--- 场景 8：本仓真源掉档 / 共用回归 → 真判红（不放水）---',flush=True)
    bad=T/'bad-assets'; shutil.copytree(A,bad)
    (bad/'ipq5000-vs010.dts').write_text('// 掉档\n','utf8')
    tree=T/'c8'; framework(tree)
    r=run(['python3',str(STAGE),'--tree',str(tree),'--assets',str(bad),'--boards',str(B)])
    ck(r.returncode==1 and '掉档' in r.stdout+r.stderr, '本仓 DTS 掉档判红', (r.stdout+r.stderr)[-300:])
    # 把 3000D 专属档替换成 3000Q 共用档 → stage 机型差异化护栏判红
    badb=T/'bad-boards'; shutil.copytree(B,badb)
    for chip in ('IPQ5018','QCN6122'):
        shutil.copyfile(B/'cmcc_rax3000q/5.4-line'/chip/'hw1.0/board-2.bin',
                        badb/'cmcc_mr3000d-ci/5.4-line'/chip/'hw1.0/board-2.bin')
    r2=run(['python3',str(STAGE),'--tree',str(T/'c8b'),'--assets',str(A),'--boards',str(badb)])
    ck(r2.returncode==1 and ('禁止共用' in r2.stdout+r2.stderr or '掉档' in r2.stdout+r2.stderr),
       '3000D 档被换成 3000Q 共用档 → 判红', (r2.stdout+r2.stderr)[-300:])
    # 只用环境变量传机型也能生效
    tree3=T/'c8c'; framework(tree3, 'cmcc_mr3000d-ci')
    r3=run(['sh',str(FULL)],env={'GITHUB_WORKSPACE':str(tree3),'ZTJM_DEVICE':'cmcc_mr3000d-ci'})
    ck(r3.returncode==0 and '机型 cmcc_mr3000d-ci' in r3.stdout and '512M 档' in r3.stdout
       and '不依赖上游 ipq-wifi 包' in r3.stdout,
       'ZTJM_DEVICE 环境变量传机型生效（3000D 走 512M 档 / defconfig 已丢上游包不判红）', r3.stdout[-400:])
    # R229 正例：上游树恰有该包定义（defconfig 保留）也只是软诊断，不判红
    (tree3/'openwrt/.config').write_text(
        (tree3/'openwrt/.config').read_text('utf8')+'CONFIG_PACKAGE_ipq-wifi-cmcc_mr3000d-ci=y\n','utf8')
    r3b=run(['sh',str(FULL)],env={'GITHUB_WORKSPACE':str(tree3),'ZTJM_DEVICE':'cmcc_mr3000d-ci'})
    ck(r3b.returncode==0 and 'defconfig 保留' in r3b.stdout and '13/13' in r3b.stdout,
       'R229 正例：上游树恰有 ipq-wifi 包定义也不判红（软诊断）', r3b.stdout[-400:])
    (tree3/'openwrt/.config').write_text(
        (tree3/'openwrt/.config').read_text('utf8').replace('CONFIG_PACKAGE_ipq-wifi-cmcc_mr3000d-ci=y\n',''),'utf8')
    # R228 负例：把 256M 档符号塞回 3000D 桩 → 分档硬护栏判红
    (tree3/'openwrt/.config').write_text((tree3/'openwrt/.config').read_text('utf8')+'CONFIG_ATH11K_MEM_PROFILE_256M=y\n','utf8')
    r4=run(['sh',str(FULL)],env={'GITHUB_WORKSPACE':str(tree3),'ZTJM_DEVICE':'cmcc_mr3000d-ci'})
    ck(r4.returncode==1 and '误带 256M 档符号' in r4.stdout+r4.stderr,
       'R228 负例：3000D 误带 256M 档符号判红', (r4.stdout+r4.stderr)[-300:])

print('\nRESULT: ' + ('PASS (%d checks)' % total if not fail else 'FAIL ' + str(fail)),flush=True)
sys.exit(1 if fail else 0)
