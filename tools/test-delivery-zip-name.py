#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R415 命名补记 · 交付包（补丁包 / 全包）「+大小标识」硬护栏。

用户现行口径（点名格式）：
    5.4固件仓-R415-界面遥测真值链修复包+大小标识.zip
即交付 zip 命名 = <仓名>-R<号>-<部件名>+<大小标识>.zip，
大小标识 = 包实际字节数换算 MB（一位小数，与旧 R252 的 16.0MB / 出货日志 %.1fMB 同款）。

**两个命名域互不套用**：
  · 交付包（补丁包/全包，仓库文件 .zip）：现行带 +<大小标识>
  · 固件产物（CI 编译出的 18 份）：仍 R406 六段式，不带大小标识（SIZETAG 已退役）
"""
import sys, re, os, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[1]
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def read(p): return p.read_text('utf8', 'ignore')

# 仓名 + 修订号 + 部件名 + '+' + 一位小数 MB + .zip
NAME = re.compile(r'^5\.4固件仓-R\d+-[^+]+\+\d+\.\d+MB\.zip$')

def size_tag(nbytes):
    return '%.1fMB' % (nbytes / 1048576.0)

def check_name(name, label):
    ck(bool(NAME.match(name)), label + '：交付包名符合 <仓名>-R<号>-<部件名>+<大小标识>.zip', name)
    ck('+' in name, label + '：用 + 接大小标识（仓内交付包分隔符惯例）', name)
    ck(name.endswith('.zip') and name.endswith('MB.zip'), label + '：.zip 收尾且大小标识带 MB 单位', name)
    ck(not re.search(r'MB-|UBOOT|SYS\.bin|\.ubi', name),
       label + '：交付包名不混入固件产物段（两域隔离）', name)

def doc_checks():
    for f in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        s = read(ROOT/f)
        ck('交付包' in s and '+<大小标识>' in s, '%s 写明交付包 +大小标识 现行口径' % f)
        ck('两个域' in s or '互不套用' in s, '%s 写明交付包名与固件产物名两个域' % f)
    # 固件产物名域不回退（R406 六段式 / SIZETAG 退役 / 18 名断言）
    rn = read(ROOT/'tools/rename-uboot-sys.sh')
    ck('SIZETAG' not in rn, '固件产物改名链仍无 SIZETAG（R406 不带大小标识未回退）')
    ck('TAG="${M}-5.4-${MCODE}-${VER}-${STAMP}"' in rn, '固件产物 TAG 仍六段式前缀')
    ct = read(ROOT/'tools/check-theme-r322-align.sh')
    ck("! grep -q 'SIZETAG'" in ct, '复核仍钉「R406 不带大小标识」（只管固件产物域）')
    fv = read(ROOT/'tools/test-firmware-version.py')
    ck("ck(not any('MB-' in x or '+' in x for x in fs)" in fv,
       '18 名固件产物仍禁 + / MB- 分隔（不因交付包名回口径）')
    vfr = read(ROOT/'tools/verify-full-repo.py')
    ck('test-delivery-zip-name.py' in vfr, '交付包命名护栏接入全仓核验')
    no = read(ROOT/'tools/test-no-ambiguity.py')
    ck('R415 交付包' in no, '消歧护栏钉住交付包 +大小标识 现行口径')
    cl = read(ROOT/'交付/最新配置清单与日志.md')
    ck('## 十四、R415' in cl, '交付清单 §十四 记命名补记与实测')

def check_zip(path):
    """--check <zip>：实算字节数与文件名大小标识比对（防贴假大小）。"""
    p = pathlib.Path(path)
    ck(p.is_file(), '交付包实物存在', str(p))
    if not p.is_file(): return
    n = p.name
    check_name(n, '实物')
    m = re.search(r'\+(\d+\.\d+)MB\.zip$', n)
    ck(bool(m), '实物名可解析出大小标识', n)
    if m:
        want = size_tag(p.stat().st_size)
        ck(m.group(1)+'MB' == want, '文件名大小标识 = 包实际字节换算（%.1f MB）' % (p.stat().st_size/1048576),
           '名=%s 实算=%s' % (m.group(1)+'MB', want))
    ck(p.stat().st_size > 1024*1024, '交付包体积 > 1MB（非半成品）', p.stat().st_size)

def main():
    print('--- R415 命名补记 · 交付包 +大小标识 护栏 ---', flush=True)
    # 正例：用户点名格式 / 补丁包 / 全包
    for n in ['5.4固件仓-R415-界面遥测真值链修复包+13.0MB.zip',
              '5.4固件仓-R416-默认值可覆盖补丁包+0.4MB.zip',
              '5.4固件仓-R243-全包+12.8MB.zip']:
        check_name(n, '正例 ' + n[:24])
    # 负例：不带大小标识 / 旧独立 <大小标识>.zip / 用 - 分隔 / 混入固件段 / 无单位
    for n in ['5.4固件仓-R415-界面遥测真值链修复包.zip',
              '13.0MB.zip',
              '5.4固件仓-R415-界面遥测真值链修复包-13.0MB.zip',
              '5.4固件仓-R415-界面遥测真值链修复包+16.0MB-UBOOT.ubi',
              '5.4固件仓-R415-界面遥测真值链修复包+13M.zip',
              '5.4固件仓-R415-界面遥测真值链修复包+13.0MB+全包.zip']:
        ck(not NAME.match(n), '负例判红：' + n)
    # 换算口径：一位小数 MB（二进制 MiB 口径，与出货日志 printf "%.1fMB" 同款）
    ck(size_tag(16*1048576) == '16.0MB', '16 MiB → 16.0MB（旧 R252 例同款）')
    ck(size_tag(int(13.4*1048576)) == '13.4MB', '一位小数换算不四舍五入到整数')
    doc_checks()
    if len(sys.argv) == 3 and sys.argv[1] == '--check':
        check_zip(sys.argv[2])
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
