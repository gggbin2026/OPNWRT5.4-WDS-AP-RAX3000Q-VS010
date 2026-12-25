#!/bin/sh
# r29.30：新增「编译期包状态钉死」—— 见下方 ★ 注释。防 .config 网页上传漏传。
# r29.24：run 46221559140 的 package/install Error 255 根因修复（编译期依赖闭合）。
#
# 旧流程：strip-protocols.sh 把 firewall / ip6tables / kmod-nf-conntrack6 等
# BEST 依赖全关 → make defconfig 因依赖不满足，连带取消 luci / NSS 加速 /
# dropbear 等 10 个 KEEP 包 → --repair 在 defconfig 之后硬写回 =y 且不再解析
# 依赖 → .config 与 tmp/.packagedeps、staging_dir 包元数据不一致 → opkg 装包时
#   "Packages for luci/kmod-nf-conntrack found, but incompatible with the
#    architectures configured" / "satisfy_dependencies_for ... kmod-nf-conntrack6"
#   → package/install Error 255。
#
# 本脚本在【make defconfig 之前】做两件事：
#   ① 把 KEEP 包的编译期依赖补 =y（内核/库层；运行期由 kill_ipv6() +
#      kill_firewall() + sysctl 全关，绝不启用 v6/防火墙服务）；
#   ② 移除手写的 CONFIG_TARGET_ARCH_PACKAGES，让 defconfig 从源码树计算
#      唯一权威的包架构（避免 CPU_TYPE 的 "+" 与 ARCH_PACKAGES 的 "_" 不一致）。
set -eu
CFG="${1:-.config}"
DEPS="firewall ip6tables ip6tables-mod-nat libip6tc kmod-ip6tables kmod-ipt-nat6 \
      kmod-nf-conntrack6 kmod-nf-ipt6 kmod-nf-nat6 kmod-nf-reject6"
# ★ r29.30：编译期「包状态钉死」，不依赖仓库里 .config 是否上传成功。
#   run 46252359245（47s 挂）实证：网页上传时两份 282KB 的 .config 没覆盖上去，
#   线上仍是 r29.28 版（kmod-pptp 关 / luci-lib-fs 开），而脚本全是 r29.29 版，
#   两套口径打架 → 复核报「缺 kmod-pptp」+「luci-lib-fs 被拉回」+ 预检停编。
#   这里在 make defconfig【之前】无条件把这几个符号写成目标值：
#     · kmod-ppp/pppoe/pppox/pptp  =y   （ECM + nf-conntrack 的内核依赖，仅编入不拨号）
#     · luci / luci-lib-fs          =not set（不编元包，断依赖链）
#   🔴 都是【内核模块 / 元包开关】，defconfig 之前写才能让 .config 与
#      tmp/.packagedeps 自洽；绝不在 defconfig 之后硬写（r29.24 教训）。
#   即使用户只覆盖本脚本这一个 2KB 文件、两份 .config 完全没传，CI 也能自愈编过。
PIN_ON="kmod-ppp kmod-pppoe kmod-pppox kmod-qca-nss-drv-pppoe"
# R262：PPP/VPN 根本不拉取 —— defconfig 之前就钉死 not set（不是刷机后卸载）；
#   feeds install -a 只装包定义不进固件，defconfig 若拉回再由 --repair + 无参数复核判红。
PIN_OFF="luci luci-lib-fs kmod-gre kmod-iptunnel kmod-iptunnel4 kmod-mppe kmod-pptp kmod-tun"
python3 - "$CFG" $DEPS <<'PYDEPS'
import sys,pathlib,re
cfg=pathlib.Path(sys.argv[1]); deps=sys.argv[2:]
pin_on=set('kmod-ppp kmod-pppoe kmod-pppox kmod-qca-nss-drv-pppoe'.split())
pin_off=set('luci luci-lib-fs kmod-gre kmod-iptunnel kmod-iptunnel4 kmod-mppe kmod-pptp kmod-tun'.split())
s=cfg.read_text(); out=[]; seen=set(); notes=[]
for l in s.splitlines():
    if re.match(r'^CONFIG_TARGET_ARCH_PACKAGES=',l):
        notes.append('移除手写 CONFIG_TARGET_ARCH_PACKAGES（交给 defconfig 统一计算）')
        continue
    # CONFIG_DEFAULT_<n> 是 defconfig 的回流点，必须整行删掉
    d=re.match(r'^CONFIG_DEFAULT_([\w.\-]+)=y$',l)
    if d and (d.group(1) in pin_on or d.group(1) in pin_off):
        notes.append('移除回流点 CONFIG_DEFAULT_'+d.group(1)); continue
    m=re.match(r'^(?:# )?CONFIG_PACKAGE_([\w.\-]+)(?:=(?:y|m)| is not set)?$',l)
    if m:
        n=m.group(1)
        if n in deps:
            seen.add(n); nl=f'CONFIG_PACKAGE_{n}=y'
            if nl!=l: notes.append('补齐编译期依赖 '+n)
            out.append(nl); continue
        if n in pin_on:
            seen.add(n); nl=f'CONFIG_PACKAGE_{n}=y'
            if nl!=l: notes.append('[r29.30] 钉死内核模块 '+n+'=y（仅编入，不拨号）')
            out.append(nl); continue
        if n in pin_off:
            seen.add(n); nl=f'# CONFIG_PACKAGE_{n} is not set'
            if nl!=l: notes.append('[r29.30] 钉死关闭 '+n+'（不编元包 / 断依赖链）')
            out.append(nl); continue
    out.append(l)
for n in deps:
    if n not in seen:
        out.append(f'CONFIG_PACKAGE_{n}=y'); notes.append('追加编译期依赖 '+n)
for n in sorted(pin_on):
    if n not in seen:
        out.append(f'CONFIG_PACKAGE_{n}=y'); notes.append('[r29.30] 追加内核模块 '+n+'=y')
for n in sorted(pin_off):
    if n not in seen:
        out.append(f'# CONFIG_PACKAGE_{n} is not set'); notes.append('[r29.30] 追加关闭 '+n)
cfg.write_text('\n'.join(out)+'\n')
for n in notes: print('[deps] '+n)
print(f'[deps] ✅ 依赖 {len(deps)} 项 + 内核模块 {len(pin_on)} 项 + 关闭 {len(pin_off)} 项全部钉死；包架构交由 defconfig 统一计算')
PYDEPS
