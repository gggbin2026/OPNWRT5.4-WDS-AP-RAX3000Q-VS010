#!/usr/bin/env python3
"""VS010-5.4 r29.65ae · defconfig 后清理「源码树无定义」的孤儿 CONFIG_PACKAGE_*=y。

直系上游 R1 的 feeds.conf.default 用官方 git.openwrt.org/project/luci.git
（commit e98243e），不含 ImmortalWrt 特有的 luci-app-turboacc /
luci-i18n-turboacc-zh-cn。kkstone 时代留在三份 .config 里的这两个 =y，
在 make defconfig 之后变成悬空符号；check-no-protocols.py 的 KEEP 硬护栏
会因此误报「缺 luci-app-turboacc」（run 47535718512 / 6 个 job 全红）。

本脚本：
  · 只处理显式白名单 ORPHAN_OK，白名单外一个字节不动（238 基线核心包绝不误删）
  · 若上游哪天真的提供了该包（tmp/.packageinfo 里有定义）→ 自动保留 =y，
    check-no-protocols.py 的硬校验随之自动恢复
  · 只改 openwrt/.config 编译期副本，绝不写仓库 sourcebuild/.config.*
  · 永远 exit 0、幂等、tmp/.packageinfo 缺失时直接跳过（绝不判红）

用法（cwd=openwrt 源码树根）：
  adapt-upstream-packages.py .config tmp/.packageinfo
"""
import pathlib,re,sys

ORPHAN_OK={'luci-app-turboacc','luci-i18n-turboacc-zh-cn'}

def main():
    cfg=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.config')
    pi=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else 'tmp/.packageinfo')
    if not cfg.is_file():
        print('[adapt] ℹ .config 不存在，跳过'); return 0
    if not pi.is_file():
        print('::notice::[adapt] tmp/.packageinfo 不存在（尚未 defconfig），跳过清理，绝不判红'); return 0
    have=set(re.findall(r'^Package:\s*(\S+)',pi.read_text(errors='replace'),re.M))
    s=cfg.read_text(errors='replace'); out=[]; n=0
    for l in s.splitlines():
        m=re.match(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',l)
        if m and m.group(1) in ORPHAN_OK and m.group(1) not in have:
            out.append(f'# CONFIG_PACKAGE_{m.group(1)} is not set'); n+=1
            print(f'::notice::[r29.65ae] 上游官方 luci feed 不含 {m.group(1)}（ImmortalWrt 特有 UI 页），编译期 .config 已降级；LuCI 后台 / NSS 加速 / 管理通道由 luci-base + luci-mod-* + qca-nss-* 保证')
            continue
        out.append(l)
    if n:
        cfg.write_text('\n'.join(out)+'\n')
        print(f'[adapt] ✅ {n} 个孤儿符号已降级（仅白名单；238 基线核心包一字未动）')
    else:
        print('[adapt] ✅ 无孤儿符号（上游已提供或已降级），零改动')
    return 0

if __name__=='__main__': sys.exit(main())
