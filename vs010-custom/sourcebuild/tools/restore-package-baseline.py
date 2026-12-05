#!/usr/bin/env python3
"""VS010-5.4 r29.65q · defconfig 后把包集收敛回 238 包基线。

直系上游 R1 的 target/linux/ipq50xx/Makefile 有 DEFAULT_PACKAGES +=
(kmod-gpio-button-hotplug uboot-envtools kmod-qca-nss-dp swconfig ...)，
image/Makefile 的 H3C_QSDK_PACKAGES 又带 luci / luci-i18n-firewall-zh-cn /
kmod-qca-nss-ecm-standard / ATH11K_MEM_PROFILE_256M。make defconfig 会按
DEVICE_PACKAGES / select 规则把没在三份基线 .config 里的包写回 =y，破坏
「系统精简、238 包零新增」，还可能让 check-package-deps.py 判缺依赖。

沿用仓库既有 r29.15 模式：defconfig 之后修 .config、【绝不再跑 defconfig】
（workflow 注释里 run 46229602551 已实证二次 defconfig 会把关掉的协议写回）。
本脚本只把「基线之外新增的 CONFIG_PACKAGE_*=y」复位成 is not set，
不动 CONFIG_DEFAULT_* 派生标记、不动内核符号；永远 exit 0（不判红）。

用法（cwd=openwrt 源码树）：
  restore-package-baseline.py .config <sourcebuild目录>
"""
import sys,pathlib,re

def yset(text):
    return set(re.findall(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',text,re.M))

def main():
    cfg=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.config')
    sb=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else 'sourcebuild')
    if not cfg.is_file(): print('[baseline] ℹ .config 不存在，跳过'); return 0
    base=set()
    for name in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
        p=sb/name
        if p.is_file(): base |= yset(p.read_text(errors='replace'))
    if not base: print('[baseline] ⚠ 三份基线均未读到，跳过（不判红）'); return 0
    s=cfg.read_text(errors='replace'); cur=yset(s)
    extra=sorted(cur-base)
    if not extra:
        print(f'[baseline] ✅ defconfig 后包集 = 基线 {len(base)} 包，零新增'); return 0
    out=[]
    for l in s.splitlines():
        m=re.match(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',l)
        if m and m.group(1) in extra:
            out.append(f'# CONFIG_PACKAGE_{m.group(1)} is not set')
        else: out.append(l)
    cfg.write_text('\n'.join(out)+'\n')
    for n in extra: print(f'  RESET {n}')
    print(f'::notice::[baseline] 上游 DEFAULT_PACKAGES 新增 {len(extra)} 包已复位，'
          f'包集收敛回 238 基线（不再 defconfig）')
    return 0

if __name__=='__main__': sys.exit(main())
