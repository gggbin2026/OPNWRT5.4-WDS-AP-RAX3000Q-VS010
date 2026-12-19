#!/bin/sh
# r29.5：保守裁剪内核网络协议符号。
# ★ r29.22 根因修复（run 46158686724）：CONFIG_VLAN_8021Q 绝不能裁！
#   上游 target/linux/generic/config-5.4 里原本是 CONFIG_VLAN_8021Q=y；
#   QSDK 的 qca-ssdk / NSS 驱动编译期直接 include 内核私有头
#   net/8021q/vlan.h，用到 struct net_device.vlan_info 与 vlan_dev_priv()。
#   r29.5 误把 VLAN_8021Q 列进黑名单 → 两个 job 全挂在
#     ./include/linux/../../net/8021q/vlan.h:86:61: error:
#     'struct net_device' has no member named 'vlan_info'  (-Werror)
#     ./include/linux/../../net/8021q/vlan.h:136:30: error:
#     implicit declaration of function 'vlan_dev_priv'  [-Werror=implicit-function-declaration]
#   现在不仅不裁，还把被改成 "is not set" 的 CONFIG_VLAN_8021Q 主动修回 =y。
# 🔴 白名单式：只关【明确与 QSDK NSS / ath11k / bridge / netfilter / VLAN 无关】的 L3 特性。
#    绝不碰 CONFIG_IPV6 / CONFIG_BRIDGE / CONFIG_STP / CONFIG_NF_* / CONFIG_NETFILTER*
#    / CONFIG_MAC80211* / CONFIG_ATH11K* / CONFIG_VLAN_8021Q —— 这些是无线与有线加速的编译期依赖。
#    文件不存在或符号被 Kconfig 拉回时只给 notice，不阻断编译。
set -eu
# ★ r29.22：VLAN_8021Q / NET_IPGRE / NET_IPIP / NET_FOU / IP_SCTP / IP_DCCP
#   已从黑名单移除（它们在 generic/config-5.4 里本来就是 "is not set"，裁了也白裁；
#   但上游哪天改成 =y 时，误裁会再次炸 QSDK 驱动，干脆全部移出）。
BLACK="IP_MROUTE IP_PIMSM_V1 IP_PIMSM_V2 IPV6_MROUTE IPV6_PIMSM_V2 IPV6_MULTIPLE_TABLES IPV6_SUBTREES IPV6_SEG6_LWTUNNEL NAMESPACES"
python3 - "$BLACK" <<'PYSLIM'
import sys,pathlib,re
black=set(sys.argv[1].split())
files=list(pathlib.Path('target/linux').rglob('config-5.4*'))
# 🔴 护栏：绝不出现在黑名单里的依赖符号
FORBID_EXACT={'IPV6','VLAN_8021Q'}
FORBID_PREFIX=('BRIDGE','STP','NF_','NETFILTER','MAC80211','ATH11K','QCA','NSS','VLAN_')
for b in black:
    assert b not in FORBID_EXACT, f'危险主体符号 {b}'
    assert not b.startswith(FORBID_PREFIX), f'危险前缀符号 {b}'
# ★ QSDK NSS/SSDK 编译期硬依赖：必须 =y，发现被关掉就修回
KEEP_EXACT={'VLAN_8021Q'}
if not files:
    print('::notice::[slim] 未找到 target/linux/config-5.4*，跳过内核裁剪'); sys.exit(0)
n=0; kept=0
for f in files:
    try: s=f.read_text()
    except (UnicodeDecodeError,OSError): continue
    out=[]
    for l in s.splitlines():
        # ① 只关白名单之外的、明确无害的 L3 子特性
        m=re.match(r'^CONFIG_([A-Z0-9_]+)=y$',l)
        if m and m.group(1) in black:
            out.append(f'# CONFIG_{m.group(1)} is not set'); n+=1; continue
        # ② KEEP 符号：=y 保持；is not set 强制修回 =y
        mk=re.match(r'^(?:# )?CONFIG_([A-Z0-9_]+)(?: is not set|=y)?$',l)
        if mk and mk.group(1) in KEEP_EXACT:
            out.append(f'CONFIG_{mk.group(1)}=y'); kept+=1; continue
        out.append(l)
    ns='\n'.join(out)+'\n'
    if ns!=s: f.write_text(ns)
# 总兜底：万一上游把 generic/config-5.4 里的 VLAN_8021Q 整行删了
if kept==0:
    g=pathlib.Path('target/linux/generic/config-5.4')
    if g.is_file():
        s=g.read_text()
        if 'CONFIG_VLAN_8021Q' not in s:
            g.write_text(s.rstrip('\n')+'\nCONFIG_VLAN_8021Q=y\n')
            print('::notice::[slim] generic/config-5.4 缺 VLAN_8021Q，已补 =y（QSDK NSS/SSDK 依赖）')
print(f'[slim] ✅ 内核符号关闭 {n} 行；VLAN_8021Q 强制保留/修回 {kept} 处（QSDK NSS/SSDK 编译期依赖）')
print('[slim] ✅ NSS / bridge / netfilter / VLAN / IPV6 主体一字未动')
PYSLIM
