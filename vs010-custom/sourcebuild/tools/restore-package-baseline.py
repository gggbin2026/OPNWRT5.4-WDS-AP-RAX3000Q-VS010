#!/usr/bin/env python3
"""VS010-5.4 r29.65af · defconfig 后把包集收敛回 238 包基线【保留依赖闭包】。

r29.65q 原版把「不在三份基线 .config 里的 CONFIG_PACKAGE_*=y」一刀切复位。
切直系上游 R1 后，make defconfig 会自动把已选包的 Depends 拉成 =y
（libpcre / libcurl / kmod-br-netfilter …），这些是编译期必需依赖，
却被当成「上游 DEFAULT_PACKAGES 冗余」一起删掉 → 下一步 check-package-deps.py
精确报 3 条依赖断裂、6 个 job 全在 Download package 提前停编
（Actions run 47589677325 / head f723b8415d）。

r29.65af 修复：复位前先读 tmp/.packageinfo 计算「无条件 +name 依赖闭包」，
并保留 ensure-deps.sh 在 defconfig 之前钉死的编译期依赖；
只复位真正的上游冗余。MUST_OFF / INTENTIONAL_OFF 协议包绝不因依赖闭包留回。

沿用 r29.15 模式：defconfig 之后修 .config、【绝不再跑二次 defconfig】。
只改 openwrt/.config 编译期副本，不写仓库三份 .config.*；永远 exit 0。

用法（cwd=openwrt 源码树）：
  restore-package-baseline.py .config <sourcebuild目录> [tmp/.packageinfo]
"""
import sys,pathlib,re

# 与 check-no-protocols.py 的 MUST + check-package-deps.py 的 INTENTIONAL_OFF 合并。
# 这些是主动裁掉的元包 / 协议页，绝不能被依赖闭包重新留回来（否则复核硬拦）。
FORBIDDEN = set("""ppp ppp-mod-pppoe luci-proto-ppp ipv6helper luci-proto-ipv6 odhcp6c 6in4
rpcd-mod-rrdns luci-theme-argon luci-lib-fs dnsmasq luci default-settings default-settings-chn
luci-theme-bootstrap luci-app-firewall luci-app-filetransfer luci-i18n-filetransfer-zh-cn
block-mount""".split())

# ensure-deps.sh 在 defconfig 之前无条件钉死的编译期依赖（DEPS + PIN_ON）。
# 删掉它们会让 .config 与 tmp/.packagedeps 失配 → package/install Error 255（r29.24 教训）。
PROTECT = set("""firewall ip6tables ip6tables-mod-nat libip6tc kmod-ip6tables kmod-ipt-nat6
kmod-nf-conntrack6 kmod-nf-ipt6 kmod-nf-nat6 kmod-nf-reject6
kmod-ppp kmod-pppoe kmod-pppox kmod-pptp""".split())

def yset(text):
    return set(re.findall(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',text,re.M))

def load_deps(pi):
    """解析 tmp/.packageinfo → {pkg: [无条件 +name 依赖]}（与 check-package-deps.py 同口径）。"""
    txt=pi.read_text(errors='replace')
    parts=re.split(r'(?=^(?:Source-Makefile|Package): )',txt,flags=re.M)
    deps={}
    for block in parts:
        name=None; d=''
        for l in block.splitlines():
            if l.startswith('Package: '): name=l[9:].strip()
            elif l.startswith('Depends: '): d=l[9:].strip()
        if name:
            toks=[]
            for t in d.split():
                if not t.startswith('+') or '@' in t or ':' in t: continue
                n=t[1:].strip()
                if n: toks.append(n)
            deps[name]=toks
    return deps

def dep_closure(sel,deps):
    """从所有已选包出发做 BFS，返回「必须保留」的依赖闭包（排除协议包 / 无定义包）。"""
    out=set(); q=list(sel)
    while q:
        p=q.pop()
        for n in deps.get(p,[]):
            if n not in deps or n in FORBIDDEN or n in out: continue
            out.add(n); q.append(n)
    return out

def main():
    cfg=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.config')
    sb=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else 'sourcebuild')
    pi=pathlib.Path(sys.argv[3] if len(sys.argv)>3 else 'tmp/.packageinfo')
    if not cfg.is_file(): print('[baseline] .config 不存在，跳过'); return 0
    base=set()
    for name in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
        p=sb/name
        if p.is_file(): base |= yset(p.read_text(errors='replace'))
    if not base: print('[baseline] 三份基线均未读到，跳过（不判红）'); return 0
    s=cfg.read_text(errors='replace'); cur=yset(s)
    deps=load_deps(pi) if pi.is_file() else {}
    keep=dep_closure(cur,deps) if deps else set()
    if not deps:
        print('::warning::[baseline] 缺 tmp/.packageinfo，无法计算依赖闭包；仅复位基线外新增（建议由 close-deps.py 兜底）')
    extra=sorted(cur-base-keep-PROTECT)
    kept=sorted((cur-base) & (keep|PROTECT))
    if not extra:
        print(f'[baseline] ✅ defconfig 后包集 = 基线 {len(base)} 包，零新增（依赖闭包 {len(kept)} 项保留）'); return 0
    out=[]
    for l in s.splitlines():
        m=re.match(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',l)
        if m and m.group(1) in extra:
            out.append(f'# CONFIG_PACKAGE_{m.group(1)} is not set')
        else: out.append(l)
    cfg.write_text('\n'.join(out)+'\n')
    for n in extra: print(f'  RESET {n}')
    print(f'::notice::[baseline] 上游 DEFAULT_PACKAGES 冗余 {len(extra)} 包已复位；'
          f'保留 {len(kept)} 个 defconfig 依赖闭包 / ensure-deps 钉死项（r29.65af，绝不再跑 defconfig）')
    return 0

if __name__=='__main__': sys.exit(main())
