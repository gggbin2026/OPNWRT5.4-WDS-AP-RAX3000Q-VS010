#!/usr/bin/env python3
"""VS010-5.4 r29.65af · 依赖闭合兜底（只补不删、幂等、永远 exit 0）。

放在 restore-package-baseline.py 之后、check-package-deps.py 之前。
万一 make defconfig 没把某个无条件依赖拉成 =y（上游 feed 差异 / 条件依赖
解析差异），这里按 tmp/.packageinfo 的真实 Depends 递归补齐，避免 1 小时后
在 package/install 阶段以 Error 255 炸出来。

硬约束：
  · 只补「源码树里有 Package 定义」的无条件 +name；条件依赖 / 虚拟包不动
  · FORBIDDEN（主动裁掉的协议 / 元包）绝不补回，避免 check-no-protocols 硬拦
  · 只改 openwrt/.config 编译期副本，不写仓库三份 .config.*、不改固件行为
  · 幂等（二次运行 0 改动）、packageinfo 缺失直接跳过、永远 exit 0

用法：python3 close-deps.py .config tmp/.packageinfo
"""
import pathlib,re,sys

FORBIDDEN = set("""ppp ppp-mod-pppoe luci-proto-ppp ipv6helper luci-proto-ipv6 odhcp6c 6in4
rpcd-mod-rrdns luci-theme-argon luci-lib-fs dnsmasq luci default-settings default-settings-chn
luci-theme-bootstrap luci-app-firewall luci-app-filetransfer luci-i18n-filetransfer-zh-cn
block-mount""".split())

def load_deps(pi):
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

def main():
    cfg=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.config')
    pi=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else 'tmp/.packageinfo')
    if not cfg.is_file(): print('[close-deps] .config 不存在，跳过'); return 0
    if not pi.is_file():
        print('::notice::[close-deps] 缺 tmp/.packageinfo，跳过依赖补全（绝不判红）'); return 0
    deps=load_deps(pi)
    s=cfg.read_text(errors='replace')
    sel=set(re.findall(r'^CONFIG_PACKAGE_([\w.\-]+)=(?:y|m)$',s,re.M))
    if not deps or not sel:
        print('[close-deps] 无可解析依赖 / 无已选包，跳过'); return 0
    need=set(); q=list(sel)
    while q:
        p=q.pop()
        for n in deps.get(p,[]):
            if n not in deps or n in FORBIDDEN or n in sel or n in need: continue
            need.add(n); q.append(n)
    if not need:
        print('[close-deps] 依赖闭包已完整，零改动'); return 0
    out=[]; seen=set()
    for l in s.splitlines():
        m=re.match(r'^(?:# )?CONFIG_PACKAGE_([\w.\-]+)(?:=(?:y|m)| is not set)?$',l)
        if m and m.group(1) in need:
            n=m.group(1); seen.add(n)
            nl=f'CONFIG_PACKAGE_{n}=y'
            if nl!=l: out.append(nl)
            else: out.append(l)
        else: out.append(l)
    for n in sorted(need-seen): out.append(f'CONFIG_PACKAGE_{n}=y')
    cfg.write_text('\n'.join(out)+'\n')
    print(f'::notice::[close-deps] 补齐 {len(need)} 个无条件依赖（只补不删 / 协议包绝不留回）：'+', '.join(sorted(need)[:20]))
    print(f'[close-deps] 依赖闭包补全完成（238 基线 .config.* 一字未动）')
    return 0

if __name__=='__main__': sys.exit(main())
