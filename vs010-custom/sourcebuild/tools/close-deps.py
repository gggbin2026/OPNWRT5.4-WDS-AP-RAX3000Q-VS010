#!/usr/bin/env python3
"""VS010-5.4 r29.65af · 依赖闭合兜底（只补不删、幂等、永远 exit 0）。

放在 restore-package-baseline.py 之后、check-package-deps.py 之前。
万一 make defconfig 没把某个无条件依赖拉成 =y（上游 feed 差异 / 条件依赖
解析差异），这里按 tmp/.packageinfo 的真实 Depends 递归补齐，避免 1 小时后
在 package/install 阶段以 Error 255 炸出来。

r29.65ag：与上游 packages@48242ee 的 net/curl/Makefile 逐行核对后，把
"+COND:name" 按 .config 的 CONFIG_<COND> 实际值也展开；并兼容 .packageinfo
把依赖写成裸包名的格式（allow_bare，仍要求源码树里有 Package 定义）。
这是 run #7 "libcurl missing dependencies" 的第二道兜底：即便前一步复位了
libnghttp2，这里也会只补不删地把它补回，绝不因此砍掉任何功能。

硬约束：
  · 只补「源码树里有 Package 定义」的依赖（无条件 / 条件展开 / 裸名）；虚拟包不动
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

def load_deps(pi,on,allow_bare=True):
    txt=pi.read_text(errors='replace')
    parts=re.split(r'(?=^(?:Source-Makefile|Package): )',txt,flags=re.M)
    deps={}
    for block in parts:
        name=None; d=''
        for l in block.splitlines():
            if l.startswith('Package: '): name=l[9:].strip()
            elif l.startswith('Depends: '): d=l[9:].strip()
        if name: deps[name]=dep_tokens(d,on,allow_bare)
    return deps


def enabled(text):
    """从 .config 提取所有 =y/=m 的 CONFIG_ 符号（条件依赖展开依据）。"""
    return {'CONFIG_'+m for m in re.findall(r'^CONFIG_([\w.\-]+)=(?:y|m)$',text,re.M)}

def dep_tokens(d,on,allow_bare=False):
    """把 OpenWrt DEPENDS 字符串展开成包名列表（r29.65ag）。

    · +name                    → 无条件依赖
    · +COND:name / +@COND:name  → 仅当 CONFIG_<COND>=y/=m 时生效
    · +!COND:name              → 仅当 CONFIG_<COND> 关闭时生效
    · 裸 name（allow_bare=True）→ .packageinfo 另一种写法，按是否有 Package 定义兜底

    上游 packages@48242ee 的 net/curl/Makefile 写 +LIBCURL_NGHTTP2:libnghttp2，
    Config.in 里 LIBCURL_NGHTTP2 default y；旧版一行 "':' in t: continue" 把它
    整条跳过 → defconfig 拉回的 libnghttp2 被当冗余复位 → run #7 编到
    package/install 报 "Package libcurl is missing dependencies"。
    """
    out=[]
    for t in d.split():
        t=t.strip().rstrip(',')
        if not t: continue
        if t.startswith('+'):
            body=t[1:]
            if ':' in body:
                cond,n=body.split(':',1)
                neg=cond.startswith('!')
                c=cond.lstrip('!@')
                hit=('CONFIG_'+c) in on if c else False
                if neg: hit=not hit
                if not hit: continue
            else:
                n=body
                if n.startswith('@'): continue
        else:
            if not allow_bare: continue
            n=t
            if n.startswith('@'): continue
        n=n.strip()
        if n: out.append(n)
    return out


def main():
    cfg=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.config')
    pi=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else 'tmp/.packageinfo')
    if not cfg.is_file(): print('[close-deps] .config 不存在，跳过'); return 0
    if not pi.is_file():
        print('::notice::[close-deps] 缺 tmp/.packageinfo，跳过依赖补全（绝不判红）'); return 0
    s=cfg.read_text(errors='replace'); on=enabled(s)
    deps=load_deps(pi,on)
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
    print(f'::notice::[close-deps] 补齐 {len(need)} 个依赖（无条件+条件展开 / 只补不删 / 协议包绝不留回）：'+', '.join(sorted(need)[:20]))
    print(f'[close-deps] 依赖闭包补全完成（238 基线 .config.* 一字未动）')
    return 0

if __name__=='__main__': sys.exit(main())
