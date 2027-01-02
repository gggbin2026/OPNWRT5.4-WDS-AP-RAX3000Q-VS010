#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R231 · 编译→启动链自检桩（零联网，仿上游 R1 树 + 本仓真源 DTS/UBI 形态）。

修 #18「刷 vs010+...-UBOOT.ubi 卡 Waiting for root device」：
  上游 R1 image/Makefile 无 cucc_vs010 / cmcc_mr3000d-ci 定义 → defconfig 回落
  cmcc_rax3000q → 三 job 出货同一 rax3000q 镜像；且 rax3000q DTS 的
  bootargs-append 缺 ubi.block=0,1 → 内核不创建 /dev/ubiblock0_1。
覆盖：device 注入 / profile 钉死 / bootargs 归一 / 机型内容断言 / 串包判红 / 结构漂移判红。
"""
import pathlib, shutil, subprocess, tempfile, sys, os

ROOT = pathlib.Path(__file__).resolve().parent.parent
T = ROOT / 'tools'
DEV = ['cucc_vs010', 'cmcc_rax3000q', 'cmcc_mr3000d-ci']
MODEL = {'cucc_vs010':'CUCC VS010','cmcc_rax3000q':'CMCC RAX3000Q','cmcc_mr3000d-ci':'CMCC MR3000D-CI'}
M = {'cucc_vs010':'vs010','cmcc_rax3000q':'rax3000q','cmcc_mr3000d-ci':'mr3000d-ci'}

fail = []; total = 0
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + extra) if (extra and not c) else ''), flush=True)

def run(args, **kw):
    return subprocess.run(args, capture_output=True, text=True, **kw)

# 仿上游 R1 image/Makefile 的关键结构（DEVICE_DTS 规则 / cmcc_rax3000q 定义 / DEFAULT）
MK = '''include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/image.mk
define Device/Default
  PROFILES := Default
  DEVICE_DTS_DIR := ../dts
  DEVICE_DTS = $$(SOC)-$(lastword $(subst _, ,$(1)))
  IMAGES := sysupgrade.tar
endef
define Device/cmcc_rax3000q
  SOC := ipq5000
  DEVICE_VENDOR := CMCC
  DEVICE_MODEL := RAX3000Q
  DEVICE_DTS_CONFIG := config@mp02.1
  IMAGES := nand-factory.ubi release.json
endef
TARGET_DEVICES += cmcc_rax3000q

$(eval $(call BuildImage))
'''

def make_ubi(p, model, dev):
    d = b'\x00'*4096 + b'UBI!' + ('ARM OpenWrt %s device tree blob' % dev).encode() + model.encode() + b'\x00'*64
    d += b'\x00' * (16777216 - len(d))
    p.write_bytes(d)

with tempfile.TemporaryDirectory(prefix='r231-boot-') as td:
    W = pathlib.Path(td)
    tree = W / 'openwrt'
    img = tree / 'target/linux/ipq50xx/image'; img.mkdir(parents=True)
    dts = tree / 'target/linux/ipq50xx/dts'; dts.mkdir(parents=True)
    (img / 'Makefile').write_text(MK, 'utf8')

    print('--- 1. device 注入（上游 R1 无本仓两机型定义）---', flush=True)
    r = run([sys.executable, str(T/'stage-local-devices.py'), str(tree)])
    txt = (img/'Makefile').read_text('utf8')
    ck(r.returncode == 0 and all(('define Device/'+d) in txt and ('TARGET_DEVICES += '+d) in txt for d in DEV[:1]+DEV[2:]),
       'cucc_vs010 / cmcc_mr3000d-ci 定义幂等注入', r.stdout + r.stderr)
    r2 = run([sys.executable, str(T/'stage-local-devices.py'), str(tree)])
    ck(r2.returncode == 0 and (img/'Makefile').read_text('utf8') == txt, '二次注入幂等（0 字节变化）')
    ck('DEVICE_DTS = $$(SOC)-$(lastword $(subst _, ,$(1)))' in txt, '上游 DEVICE_DTS 生成规则仍在')

    print('--- 2. profile 钉死（defconfig 回落护栏）---', flush=True)
    cfg = W / 'defconfig-out.config'
    cfg.write_text('CONFIG_TARGET_PROFILE="DEVICE_cmcc_rax3000q"\n'
                   'CONFIG_TARGET_ipq50xx_arm_DEVICE_cmcc_rax3000q=y\n'
                   '# CONFIG_TARGET_ipq50xx_arm_DEVICE_cucc_vs010 is not set\n', 'utf8')
    r = run([sys.executable, str(T/'pin-target-profile.py'), '--device', 'cucc_vs010', str(cfg)])
    s = cfg.read_text('utf8')
    ck(r.returncode == 0 and 'CONFIG_TARGET_PROFILE="DEVICE_cucc_vs010"' in s, '回落到 rax3000q → 钉回 cucc_vs010', r.stdout+r.stderr)
    ck(s.count('CONFIG_TARGET_ipq50xx_arm_DEVICE_cucc_vs010=y') == 1 and
       '# CONFIG_TARGET_ipq50xx_arm_DEVICE_cmcc_rax3000q is not set' in s, '仅目标机型 1 个 DEVICE=y')
    r = run([sys.executable, str(T/'pin-target-profile.py'), '--device', 'cuake_x', str(cfg)])
    ck(r.returncode != 0, '未知机型判红')

    print('--- 3. bootargs 归一（ubi.block=0,1 进编译树 DTB）---', flush=True)
    # 仿上游已有 rax3000q DTS：bootargs 缺 ubi.block（#18 卡死根因），主体其它行不动
    upstream = (ROOT/'assets/dts/ipq5000-rax3000q.dts').read_text('utf8')
    old = upstream.replace('ubi.block=0,1', '').replace('panic=0 ', '').replace('swiotlb=1 ', '').replace('ubi.mtd=rootfs ', '')
    (dts/'ipq5000-rax3000q.dts').write_text(old, 'utf8')
    r = run([sys.executable, str(T/'apply-led-dts-mode.py'), '--device', 'cmcc_rax3000q', '--tree', str(tree),
             '--assets', str(ROOT/'assets/dts'), '--dts-dir', 'target/linux/ipq50xx/dts'])
    out = (dts/'ipq5000-rax3000q.dts').read_text('utf8')
    ck(r.returncode == 0 and 'ubi.block=0,1' in out and 'bootargs-append' in out,
       '上游已有 DTS 不整份替换、只归一 bootargs → 带 ubi.block=0,1', r.stdout+r.stderr)
    ck('model = "CMCC RAX3000Q"' in out and 'gpio-leds' in out, 'DTS 主体（model/LED 节点）未被整份替换')
    r = run([sys.executable, str(T/'apply-led-dts-mode.py'), '--check', '--device', 'cmcc_rax3000q', '--tree', str(tree),
             '--assets', str(ROOT/'assets/dts'), '--dts-dir', 'target/linux/ipq50xx/dts'])
    ck(r.returncode == 0, '归一幂等（--check 不改写仍通过）')
    for d in DEV:
        ck('ubi.block=0,1' in (ROOT/'assets/dts'/{'cucc_vs010':'ipq5000-vs010.dts','cmcc_rax3000q':'ipq5000-rax3000q.dts','cmcc_mr3000d-ci':'ipq5000-mr3000d-ci.dts'}[d]).read_text('utf8'),
           '本仓真源 DTS %s 带 ubi.block=0,1' % d)

    print('--- 4. 机型内容断言（rename-uboot-sys.sh）---', flush=True)
    bind = tree / 'bin/targets/ipq50xx/arm'; bind.mkdir(parents=True)
    (tree/'files/etc').mkdir(parents=True, exist_ok=True)
    for d in DEV:
        make_ubi(bind / ('openwrt-ipq50xx-arm-%s-squashfs-nand-factory.ubi' % d), MODEL[d], d)
        # R410/R412：真 sysupgrade-tar 容器（出货脚本内容级硬闸认它），不再复制 factory 兜底
        import io, tarfile
        buf = io.BytesIO()
        with tarfile.open(fileobj=buf, mode='w') as tf:
            for nm, data in [('sysupgrade-%s/CONTROL' % d, b'board=%s\n' % d.encode()),
                             ('sysupgrade-%s/kernel' % d, b'K'*512),
                             ('sysupgrade-%s/root' % d, b'R'*1024)]:
                ti = tarfile.TarInfo(nm); ti.size = len(data); tf.addfile(ti, io.BytesIO(data))
        (bind / ('openwrt-ipq50xx-arm-%s-squashfs-sysupgrade.bin' % d)).write_bytes(
            buf.getvalue() + b'\n# append-metadata\n')
    for d in DEV:
        env = dict(os.environ, GITHUB_WORKSPACE=str(W))
        r = run(['sh', str(T/'rename-uboot-sys.sh'), d], env=env)
        ck(r.returncode == 0 and ('内含 '+MODEL[d]) in r.stdout, '%s 正确产物出货' % d, r.stdout+r.stderr)
    # #18 串包回放：删 vs010 产物，只留 rax3000q，却按 cucc_vs010 改名
    (bind/'openwrt-ipq50xx-arm-cucc_vs010-squashfs-nand-factory.ubi').unlink()
    env = dict(os.environ, GITHUB_WORKSPACE=str(W))
    r = run(['sh', str(T/'rename-uboot-sys.sh'), 'cucc_vs010'], env=env)
    ck(r.returncode != 0 and '期望恰好 1 个含' in r.stdout and 'CONFIG_TARGET_PROFILE' in r.stdout,
       '#18 串包回放判红且诊断指向 profile/device 注入', r.stdout+r.stderr)
    # R410 负例：无原生 sysupgrade 产物 → 判红，不复制 factory UBI 卷冒充 -SYS.bin
    for p in bind.glob('*sysupgrade*'): p.unlink()
    env = dict(os.environ, GITHUB_WORKSPACE=str(W))
    r = run(['sh', str(T/'rename-uboot-sys.sh'), 'cmcc_rax3000q'], env=env)
    ck(r.returncode != 0 and '拒绝把 factory UBI 卷复制成 -SYS.bin' in r.stdout,
       'R410 无原生 sysupgrade 判红（不出假系统升级包）', r.stdout+r.stderr)

    print('--- 5. 结构漂移不放水 ---', flush=True)
    bad = W/'bad'; (bad/'target/linux/ipq50xx/image').mkdir(parents=True)
    (bad/'target/linux/ipq50xx/image/Makefile').write_text('define Device/Default\nendef\n', 'utf8')
    r = run([sys.executable, str(T/'stage-local-devices.py'), str(bad)])
    ck(r.returncode != 0 and 'DEVICE_DTS' in r.stdout, '上游 DEVICE_DTS 规则漂移判红', r.stdout+r.stderr)
    baddts = W/'baddts'; (baddts/'assets/dts').mkdir(parents=True)
    (baddts/'assets/dts/ipq5000-rax3000q.dts').write_text(old.replace('ubi.block=0,1','').replace('root=/dev/ubiblock0_1','root=/dev/mtdblock0'), 'utf8')
    r = run([sys.executable, str(T/'apply-led-dts-mode.py'), '--check', '--device', 'cmcc_rax3000q', '--tree', str(tree),
             '--assets', str(baddts/'assets/dts'), '--dts-dir', 'target/linux/ipq50xx/dts'])
    ck(r.returncode != 0, '本仓真源 DTS 缺 ubi.block 判红（不放水）')

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for f in fail: print('  FAIL: '+f)
sys.exit(1 if fail else 0)
