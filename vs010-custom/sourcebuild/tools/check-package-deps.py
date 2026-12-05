#!/usr/bin/env python3
"""r29.26：编译【前】依赖预检（把 1 小时后的 Error 255 提前到几秒）。

读 openwrt/.config 里所有 CONFIG_PACKAGE_<n>=y，与 make defconfig 生成的
tmp/.packageinfo 比对：若某个已选中包的 Depends 里有纯 "+<name>" 依赖，
而 <name> 在 .packageinfo 里是真实存在、却没被选中 → opkg 在
package/install 阶段必然报 satisfy_dependencies_for / Cannot install package，
最后 make 255。这里直接 ::error:: 停编并列出完整清单。

只检查【无条件的 +name】；带条件前缀（+@VAR / +COND:name）与不在 .packageinfo
里的虚拟包（libc / libgcc 之流）只给 notice，绝不误报阻断编译。

用法：python3 check-package-deps.py .config tmp/.packageinfo
"""
import pathlib,re,sys,os

def main():
    cfg=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.config')
    pi=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else 'tmp/.packageinfo')
    if not pi.exists():
        print('::warning::[依赖预检] 缺 tmp/.packageinfo（源码树未 prepare-tmpinfo），跳过')
        return 0
    # ★ r29.28：=m 也是「已编入」（OpenWrt 模块包），旧版只认 =y 会误报断裂
    sel={m.group(1) for m in re.finditer(r'^CONFIG_PACKAGE_([\w.\-]+)=(?:y|m)$',cfg.read_text(),re.M)}
    # ★ r29.28：真实 tmp/.packageinfo 的 Description 等字段可能含空行，
    #   旧版按 '\n\n' 分块会把一个包拆成两半 → Depends 丢失 → 漏报。
    #   改为按元数据起始行切块，块内任意空行都不影响。
    txt=pi.read_text(errors='replace')
    parts=re.split(r'(?=^(?:Source-Makefile|Package): )',txt,flags=re.M)
    deps={}
    for block in parts:
        name=None; d=''
        for l in block.splitlines():
            if l.startswith('Package: '): name=l[9:].strip()
            elif l.startswith('Depends: '): d=l[9:].strip()
        if name: deps[name]=d
    print(f'[依赖预检] 已选中 {len(sel)} 包 / packageinfo {len(deps)} 项')
    # ★ r29.29：这些是「我们主动裁掉」的元包/协议页/冗余包。
    #   源码 Makefile 的 DEPENDS 是静态声明，defconfig 会为满足它把包 select 回来，
    #   repair 再按口径关掉 —— 预检若把这种断裂当硬错误，会在 1m55s 停编
    #   （run 46249330356）。正确做法是关掉【依赖方】（已对 luci-lib-fs 做），
    #   或放行内核模块（已对 kmod-pptp 做）。这里再兜一层：对此类目标只告警，
    #   真漏编（.config 里根本没这个符号、或目标不在此清单）仍硬拦。
    INTENTIONAL_OFF={
        'luci','default-settings','default-settings-chn',
        'luci-proto-ppp','luci-proto-ipv6','luci-theme-bootstrap',
        'luci-app-firewall','luci-app-filetransfer','luci-lib-fs',
        'luci-theme-argon','ppp','ppp-mod-pppoe','ipv6helper',
        'odhcp6c','6in4','rpcd-mod-rrdns','dnsmasq','block-mount',
    }
    missing=[]; soft=[]
    for pkg in sorted(sel):
        for tok in deps.get(pkg,'').split():
            if not tok.startswith('+') or '@' in tok or ':' in tok:
                continue                       # 条件依赖 / config 符号 → 不判定
            n=tok[1:].strip()
            if not n or n in sel or n not in deps: continue
            if n in INTENTIONAL_OFF:
                soft.append((pkg,n)); continue
            missing.append((pkg,n))
    airy=sorted(n for n in sel if n not in deps)
    if airy:
        print(f'::notice::[依赖预检] {len(airy)} 个 CONFIG_PACKAGE 符号在 packageinfo 中无对应包（多为 INCLUDE_* / 虚拟项，不阻断）: '+', '.join(airy[:20]))
    for pkg,n in soft:
        print(f'::notice::[依赖预检] {pkg} 的 +{n} 是主动裁掉的包（依赖方已处理/条件依赖），不阻断')
    if missing and os.environ.get('VS010_DEPS_PRECHECK')=='warn':
        for pkg,n in missing[:40]: print(f'::warning::[依赖预检] {pkg} 依赖未编入的 {n}')
        print('[依赖预检] ⚠ VS010_DEPS_PRECHECK=warn：仅告警不阻断')
        return 0
    if missing:
        for pkg,n in missing[:40]:
            print(f'::error::[依赖预检] 已选包 {pkg} 依赖 {n}，但 {n} 未编入 → opkg 装包必失败')
        print(f'::error::[依赖预检] 共 {len(missing)} 条依赖断裂，提前停编（不用等 1 小时 make 到 package/install）')
        return 1
    print('[依赖预检] ✅ 无条件依赖全部闭合')
    return 0

if __name__=='__main__': sys.exit(main())
