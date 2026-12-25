#!/bin/sh
# R214 · 干净版：编译期瘦身 .config（不进固件，只影响编什么包）
# 只做三件事：关 IPv6 编译项 / 关唯一诊断工具 htop / 关 IPv6 相关应用包。
# R261 起 dnsmasq-full / iptables 六项不再编（用户口径：卸载防火墙/DNS、关闭 DHCP）；
# 其余基线一字不动 —— #7 已实证这条基线能一小时编出固件，现行 =y 包数以实跑为准。
set -eu
CFG="${1:-.config}"
say(){ echo "[slim] $*"; }
python3 - "$CFG" <<'PY'
import sys,pathlib
p=pathlib.Path(sys.argv[1]); L=p.read_text('utf8').splitlines(True)
OFF=['CONFIG_IPV6','CONFIG_KERNEL_IPV6','CONFIG_KERNEL_IPV6_MULTIPLE_TABLES',
     'CONFIG_KERNEL_IPV6_SUBTREES','CONFIG_KERNEL_IPV6_MROUTE','CONFIG_KERNEL_IPV6_SEG6_LWTUNNEL',
     'CONFIG_KERNEL_IPV6_PIMSM_V2','CONFIG_BUSYBOX_DEFAULT_FEATURE_IPV6',
     'CONFIG_BUSYBOX_DEFAULT_FEATURE_IFUPDOWN_IPV6','CONFIG_PACKAGE_htop',
     'CONFIG_PACKAGE_ipv6helper','CONFIG_PACKAGE_odhcpd','CONFIG_PACKAGE_odhcpd-ipv6only',
     'CONFIG_PACKAGE_luci-proto-ipv6','CONFIG_PACKAGE_rpcd-mod-rrdns',
     'CONFIG_DEFAULT_luci-app-turboacc',
     # R232: TTL 串口要能完整显示 preinit/init 输出（关 stderr 抑制），defconfig 前再钉一次
     'CONFIG_TARGET_PREINIT_SUPPRESS_STDERR','CONFIG_TARGET_INIT_SUPPRESS_STDERR']
n=0
for i,l in enumerate(L):
    s=l.strip()
    for k in OFF:
        if s==k+'=y' or s==k+'=m': L[i]='# %s is not set\n'%k; n+=1; break
p.write_text(''.join(L),'utf8'); print('[slim] 关闭 %d 项(IPv6/诊断工具/冗余插件)'%n)
PY
say "核验: IPv6 =y 残留 $(grep -cE '^[A-Z_0-9]*(IPV6|ipv6)[A-Z_0-9]*=y' "$CFG" || true)"
say "核验: =y 包数 $(grep -c '^CONFIG_PACKAGE_.*=y' "$CFG") / NSS $(grep -c '^CONFIG_PACKAGE_kmod-qca-nss.*=y' "$CFG") / ath11k $(grep -c '^CONFIG_PACKAGE_kmod-ath11k=y' "$CFG") / zram $(grep -c '^CONFIG_PACKAGE_zram-swap=y' "$CFG")"
