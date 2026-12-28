#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R239 · device 注入位置自检桩（修 #20「[art] 未找到任何 factory(UBOOT) 产物」）。

用【结构同构的桩 Makefile】+ GNU make 真解析，实证：
  上游 image/Makefile 末行 `$(eval $(call BuildImage))` 在【读到该行时立即展开】
  `$(foreach device,$(TARGET_DEVICES),...)`；设备块必须插在锚点之前才会被实例化，
  否则 make success 但 bin/targets 一个 factory 都没有（#20 两台机型的现象）。
零联网、零改仓、零编译、非常驻。
"""
import pathlib, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SCRIPT = ROOT/'tools/stage-local-devices.py'
ANCHOR = '$(eval $(call BuildImage))'
DEVICES = ('cucc_vs010', 'cmcc_mr3000d-ci')
fail=[]; total=0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + extra) if (extra and not c) else ''), flush=True)

def stub():
    # 与上游 image/Makefile 同构：Device/Default 锚点 + 原生设备 + 末行 BuildImage
    return '''include $(TOPDIR)/rules.mk
include $(INCLUDE_DIR)/image.mk

all:
	@true

define Device/Default
  DEVICE_DTS_DIR := ../dts
  DEVICE_DTS = $$(SOC)-$(lastword $(subst _, ,$(1)))
endef

define Device/cmcc_rax3000q
  $(call Device/FitImage)
  $(call Device/UbiFit)
  SOC := ipq5000
  IMAGES := nand-factory.ubi release.json
  IMAGE/release.json := rt3000-release-manifest
endef
TARGET_DEVICES += cmcc_rax3000q

define BuildImage
$(info AT_BUILDIMAGE=[$(TARGET_DEVICES)])
endef
$(eval $(call BuildImage))
'''

def setup(td):
    T = pathlib.Path(td)
    (T/'target/linux/ipq50xx/image').mkdir(parents=True)
    (T/'include').mkdir()
    (T/'rules.mk').write_text('', 'utf8')
    (T/'include/image.mk').write_text('', 'utf8')
    p = T/'target/linux/ipq50xx/image/Makefile'
    p.write_text(stub(), 'utf8')
    return T, p

def at_buildimage(T, p):
    r = subprocess.run(['make', '-f', str(p), '-s', 'TOPDIR='+str(T),
                        'INCLUDE_DIR='+str(T/'include')], capture_output=True, text=True)
    got = [l for l in r.stdout.splitlines() if l.startswith('AT_BUILDIMAGE=')]
    return r.returncode, (got[-1] if got else ''), r.stderr[-200:]

def inject(T, args=None):
    return subprocess.run([sys.executable, str(SCRIPT), str(T)] + (args or []),
                          capture_output=True, text=True)

print('--- 1. #20 负例：设备块追加在 BuildImage 之后 → 不被实例化 ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r239-old-') as td:
    T, p = setup(td)
    txt = p.read_text('utf8')
    add = ''.join('\n# R231 · 本仓机型（由 tools/stage-local-devices.py 幂等注入；上游 R1 无此定义）\n'
                  'define Device/%s\nendef\nTARGET_DEVICES += %s\n' % (d, d) for d in DEVICES)
    p.write_text(txt.rstrip('\n') + '\n' + add, 'utf8')   # 旧口径：末尾追加
    rc, line, err = at_buildimage(T, p)
    ck(rc == 0, '旧口径 GNU make 解析成功（make 不报错，正是 #20 的隐蔽处）', err)
    ck(all(d not in line for d in DEVICES),
       '旧口径 AT_BUILDIMAGE 不含本仓 2 机型 → 不产生 factory 产物（根因复现）', line)

print('--- 2. R239 正例：注入锚点之前 → 两机型被 make 实例化 ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r239-new-') as td:
    T, p = setup(td)
    r = inject(T)
    ck(r.returncode == 0, 'stage-local-devices.py exit=0', r.stdout[-300:] + r.stderr[-200:])
    lines = p.read_text('utf8').splitlines()
    ai = next(i for i, l in enumerate(lines) if l.strip() == ANCHOR)
    for d in DEVICES:
        di = next((i for i, l in enumerate(lines) if l.strip() == 'define Device/' + d), None)
        ti = next((i for i, l in enumerate(lines) if l.strip() == 'TARGET_DEVICES += ' + d), None)
        ck(di is not None and ti is not None and di < ti < ai,
           '%s define / TARGET_DEVICES 严格在 BuildImage 之前 (define=%s target=%s anchor=%s)' % (d, di, ti, ai))
    rc, line, err = at_buildimage(T, p)
    ck(rc == 0 and all(d in line for d in DEVICES),
       'GNU make 真解析 AT_BUILDIMAGE 含本仓 2 机型 → 会出 factory 产物', line + err)
    ck('cmcc_rax3000q' in line, '上游原生 cmcc_rax3000q 未受影响')
    # R411：上游原生设备也必须归一出 sysupgrade.bin（否则 rax3000q 三 job 出货判红）
    bt = p.read_text('utf8')
    bi = bt.find('define Device/cmcc_rax3000q'); be = bt.find('endef', bi)
    b = bt[bi:be]
    ck('IMAGES := nand-factory.ubi release.json sysupgrade.bin' in b,
       'R411 归一上游原生 IMAGES 含 sysupgrade.bin')
    ck('IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata' in b,
       'R411 上游原生补 sysupgrade-tar 容器定义（与 h3c_* 同款）')
    ck('IMAGE/release.json := rt3000-release-manifest' in b,
       'R411 保留上游 release.json 生成链（manifest 宏不遍历 IMAGES）')

    print('--- 3. 幂等 + 历史误位修复 ---', flush=True)
    before = p.read_text('utf8')
    r2 = inject(T)
    ck(r2.returncode == 0 and p.read_text('utf8') == before, '二次注入逐字节幂等（0 改动）')
    ck(all(sum(1 for l in before.splitlines() if l.strip() == 'define Device/' + d) == 1
           for d in DEVICES), '无重复 device 定义')
    # 模拟历史误位：把块挪到锚点之后，再注入应自动修复
    ls = before.splitlines()
    blocks = [l for l in ls if l.startswith('# R231')]
    start = next(i for i, l in enumerate(ls) if l.startswith('# R231'))
    end = max(i for i, l in enumerate(ls) if l.strip().startswith('TARGET_DEVICES += ') and
              l.strip().removeprefix('TARGET_DEVICES += ') in DEVICES)
    moved = ls[:start] + ls[end+1:]
    ai2 = next(i for i, l in enumerate(moved) if l.strip() == ANCHOR)
    p.write_text('\n'.join(moved[:ai2+1] + ls[start:end+1] + moved[ai2+1:]) + '\n', 'utf8')
    r3 = inject(T)
    lines = p.read_text('utf8').splitlines()
    ai3 = next(i for i, l in enumerate(lines) if l.strip() == ANCHOR)
    ck(r3.returncode == 0 and all(
        next((i for i, l in enumerate(lines) if l.strip() == 'TARGET_DEVICES += ' + d), 10**9) < ai3
        for d in DEVICES), '历史误位块被剥离重插到锚点前（可修复旧树）')
    rc, line, err = at_buildimage(T, p)
    ck(rc == 0 and all(d in line for d in DEVICES), '修复后 GNU make 重新实例化两机型', line + err)

print('--- 4. 护栏与 --check ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r239-check-') as td:
    T, p = setup(td)
    s = stub()
    r = inject(T, ['--check'])
    ck(r.returncode == 0 and '位于 BuildImage 之前' in r.stdout, '--check 不写文件仍给正确位置诊断')
    ck(p.read_text('utf8') == s, '--check 不改动 Makefile')
with tempfile.TemporaryDirectory(prefix='r239-guard-') as td:
    T, p = setup(td)
    p.write_text(stub().replace(ANCHOR, '# anchor removed'), 'utf8')
    r = inject(T)
    ck(r.returncode != 0 and 'BuildImage 锚点' in r.stdout,
       '缺 BuildImage 锚点 → 明确判红拒注入（不静默追加）', r.stdout[-200:])
    p.write_text(stub().replace('define Device/cmcc_rax3000q', 'define Device/other'), 'utf8')
    r = inject(T)
    ck(r.returncode != 0 and '树结构漂移' in r.stdout, '上游结构漂移判红', r.stdout[-200:])

print('--- 5. 接线与改名脚本诊断 ---', flush=True)
ck(subprocess.run([sys.executable, '-m', 'py_compile', str(SCRIPT)]).returncode == 0,
   'stage-local-devices.py py_compile OK')
rename = (ROOT/'tools/rename-uboot-sys.sh').read_text('utf8')
ck('BuildImage' in rename and 'stage-local-devices.py' in rename,
   '改名脚本无产物时给出注入位置诊断（防下次含糊报错）')
wf = (ROOT/'.github/workflows/build.yml').read_text('utf8')
ck('stage-local-devices.py' in wf, 'workflow defconfig 前仍调用注入脚本（位置未动）')

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail: print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
