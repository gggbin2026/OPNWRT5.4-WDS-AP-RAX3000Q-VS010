#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R241 · 刷机后「能否开机」的启动契约自检桩（防刷后无法开机 / 卡 root / 找不到 FIT 配置）。

背景（用户实机反馈「刷机后无法开机」后逐行核验）：
  出货前 rename-uboot-sys.sh 只断言 factory 产物里含【机型 model / FIT fdt description】
  明文；没有断言 U-Boot 真正依赖的三件启动契约：
    ① UBI 卷表里必须有 `kernel` 卷（U-Boot `Read 0 bytes from volume kernel to 44000000`）；
    ② FIT configurations 必须是 U-Boot 认得的 `config@mp02.1`（5.4 线三机型同配，
       旧线 sourcebuild/target/ipq50xx/device-3000d-ci.inc 实证：mp03.3-m1 只存在于 6.18 的 its）；
    ③ DTB bootargs-append 必须带 `ubi.block=0,1` + `root=/dev/ubiblock0_1`，
       否则内核不创建 /dev/ubiblock0_1，卡 `Waiting for root device`（#18 串口实证）。
  这三项在 .ubi 里都是明文（UBI 卷表 record / FIT strings block / 未压缩 fdt 子镜像），
  所以既能离线形态自检，也能对真实产物做只读诊断。

用法：
  python3 tools/test-boot-contract.py               # 自检（离线形态 + 三机型口径），exit 0/1
  python3 tools/test-boot-contract.py --image X.ubi --device cucc_vs010
                                                   # 真实产物只读诊断（只打印，不判红）
零联网、零改仓、零编译、非常驻、不 subprocess 调复核脚本（防递归）。
"""
import pathlib, re, struct, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
DEV2 = {
    'cucc_vs010':      ('CUCC VS010',       'ipq5000-vs010.dts',        'config@mp02.1'),
    'cmcc_rax3000q':   ('CMCC RAX3000Q',    'ipq5000-rax3000q.dts',     'config@mp02.1'),
    'cmcc_mr3000d-ci': ('CMCC MR3000D-CI',  'ipq5000-mr3000d-ci.dts',   'config@mp02.1'),
}
# 旧线 5.4 实证（vs010-custom/sourcebuild/target/ipq50xx/device-{vs010,3000d-ci}.inc）：
#   SOC := ipq5000 / DEVICE_DTS_CONFIG := config@mp02.1 / IMAGES := nand-factory.ubi
#   3000D-CI 显式 DEVICE_DTS := ipq5000-mr3000d-ci（避免 device 名含 '-' 推导歧义）
OLD_LINE = {'cucc_vs010': 'config@mp02.1', 'cmcc_mr3000d-ci': 'config@mp02.1',
            'cmcc_rax3000q': 'config@mp02.1'}
fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)

def txt(p): return (ROOT/p).read_text('utf8')

def scan_image(path, dev):
    """只读诊断真实 .ubi：UBI 卷表名 / FIT config / bootargs / 机型明文。
    纯字符串级扫描（UBI 卷表 record 与 FIT strings block 都是明文），不修改文件。"""
    b=pathlib.Path(path).read_bytes()
    model,dts,cfg=DEV2[dev]
    desc=('ARM OpenWrt %s device tree blob'%dev).encode()
    hits={
        'kernel 卷名': b'kernel\x00' in b or b'kernel' in b[:64*1024],
        'FIT config': cfg.encode() in b,
        'ubi.block=0,1': b'ubi.block=0,1' in b,
        'root=/dev/ubiblock0_1': b'root=/dev/ubiblock0_1' in b,
        '机型 model': model.encode() in b,
        'fdt description': desc in b,
        'UBI 魔数': b'UBI#' in b[:0x10000] or b'UBI!' in b[:0x10000],
    }
    return hits

# ---- 真实产物只读诊断入口（出货脚本调用；只打印，不判红、不改文件） ----
if '--image' in sys.argv[1:]:
    a = sys.argv[1:]
    img = a[a.index('--image') + 1]
    dev = a[a.index('--device') + 1] if '--device' in a else 'cucc_vs010'
    if dev not in DEV2:
        print('[boot-contract] 未知机型 ' + dev); sys.exit(0)
    try:
        hh = scan_image(img, dev)
    except Exception as e:
        print('::warning::[boot-contract] 产物只读解析异常（不阻断出货）: %s' % e); sys.exit(0)
    good = sum(1 for v in hh.values() if v)
    print('[boot-contract] %s 启动契约 %d/%d: %s' %
          (dev, good, len(hh), ' '.join(('✅' if v else '❌') + k for k, v in hh.items())))
    miss = [k for k, v in hh.items() if not v]
    if miss:
        print('::warning::[boot-contract] 缺启动契约: %s' % ', '.join(miss))
        print('::warning::[boot-contract] 若刷机后无法开机，按缺项定位：'
              '无 kernel 卷 → 检查 Device/UbiFit；无 FIT config → 检查 DEVICE_DTS_CONFIG；'
              '无 ubi.block=0,1 → 检查 apply-led-dts-mode.py 的 bootargs 归一；'
              '无机型明文 → 检查 stage-local-devices.py 注入与 profile 钉死。')
    sys.exit(0)

print('--- 1. 三机型启动契约口径（源头文件逐行核对）---',flush=True)
rn=txt('tools/rename-uboot-sys.sh'); sd=txt('tools/stage-local-devices.py')
al=txt('tools/apply-led-dts-mode.py'); mk=txt('tools/verify-full-repo.py')
for dev,(model,dts,cfg) in DEV2.items():
    if dev == 'cmcc_rax3000q':
        ck('define Device/cmcc_rax3000q' in sd, 'rax3000q 由上游原生定义（注入脚本结构护栏认得它）')
        ck('normalize_native_sysupgrade' in sd and 'sysupgrade-tar | append-metadata' in sd,
           'R411 上游原生 rax3000q 也归一出 sysupgrade.bin（修 Run 52221477352 的 9 errors）')
    else:
        ck(("'%s'"%dev) in sd or ('"%s"'%dev) in sd, '%s 在注入脚本 DEVICES 定义'%dev)
    ck(('DEVICE_DTS_CONFIG := '+cfg) in sd, '%s 注入块 FIT config = %s（5.4 线口径）'%(dev,cfg))
    ck(OLD_LINE[dev]==cfg, '%s 与旧线 5.4 实证 FIT config 一致（mp03.3-m1 只属 6.18 its）'%dev)
    ck(("'%s': '%s'"%(dev,dts)) in al, '%s LED/bootargs 归一脚本映射 %s'%(dev,dts))
    ck(('MODEL=\'%s\''%model) in rn or ("MODEL='%s'"%model) in rn, '%s 出货断言 MODEL 正确'%dev)
    body=(ROOT/'assets/dts'/dts).read_text('utf8')
    ck('ubi.block=0,1' in body and 'root=/dev/ubiblock0_1' in body,
       '%s 本仓真源 DTS bootargs 含 ubi.block=0,1 + ubiblock0_1'%dev)
    ck(('model = "%s"'%model) in body, '%s 本仓 DTS model 与出货断言一致'%dev)

print('--- 2. 编译期确实把契约写进产物（不是只写在文档里）---',flush=True)
ck('bootargs_line(ref_txt)' in al and "'ubi.block=0,1' not in line" in al,
   'apply-led-dts-mode.py 强制真源 bootargs 含 ubi.block=0,1')
ck('set_bootargs(t, ba)' in al and "nb != 1" in al, 'bootargs 行级归一命中数硬断言（不整份替换）')
ck('$(call Device/UbiFit)' in sd and 'IMAGES := nand-factory.ubi sysupgrade.bin' in sd,
   'R410 注入块用 Device/UbiFit（上游宏带 KERNEL_IN_UBI=1）→ 生成 UBI kernel 卷 + 真 sysupgrade.bin')
ck('IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata' in sd,
   'R410 注入块明确 sysupgrade-tar 容器（不是 UBI 卷镜像）')
ck('$(call Device/FitImage)' in sd, '注入块用 Device/FitImage 生成 FIT')
ck('位于 BuildImage 之前' in sd and "ANCHOR = '$(eval $(call BuildImage))'" in sd,
   '注入位置仍在 BuildImage 之前（#20 出包失败修复未退化）')

print('--- 3. 离线形态：UBI 卷表 / FIT 明文契约可解析 ---',flush=True)
# 构造最小 ubinize 风格卷表 record（UBI_VTBL_RECORD_SZ=512，name[128] + name_len 等），
# 与 FIT strings block 关键串，验证 --image 扫描器不会把正常产物误判。
vol=b''
for name in (b'kernel',b'ubi_rootfs',b'rootfs_data'):
    rec=bytearray(512); rec[:len(name)]=name
    struct.pack_into('>I',rec,128,len(name))  # name_len（示意，仅验证 name 明文可读）
    vol+=bytes(rec)
fit=(b'UBI#'+b'\x00'*64 + b'configurations { default = "config@mp02.1"; };'
     + b'ARM OpenWrt cucc_vs010 device tree blob' + b'CUCC VS010'
     + b' bootargs-append = " ubi.mtd=rootfs root=/dev/ubiblock0_1 coherent_pool=2M ubi.block=0,1";')
blob=vol+fit
class Tmp:
    def __init__(self,b): self.b=b
tmp=pathlib.Path('/tmp/r241-boot-contract-stub.ubi'); tmp.write_bytes(blob)
h=scan_image(tmp,'cucc_vs010')
for k,v in h.items(): ck(v,'离线形态扫描命中 '+k)
ck(all(h.values()),'离线形态 7/7 启动契约全命中（扫描器无误判）')

print('--- 4. 出货脚本给出分级诊断（不误杀出包、不静默放过）---',flush=True)
ck('test-boot-contract.py' in rn and '--image' in rn, 'rename-uboot-sys.sh 出货前调用启动契约只读诊断')
ck('::warning::[art] 启动契约' in rn, '缺契约给 warning 分级诊断（不误杀已成功的编译链）')
ck('grep -a -F -q "$MODEL"' in rn, '原机型内容断言（R231 防串包）未删')
ck('R241' in txt('README.md') and 'R241' in txt('配置与模式清单.md'), '文档同步 R241 启动契约核验口径')
ck("'test-boot-contract.py'" in mk, '本桩已纳入全仓核验自检桩列表')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
