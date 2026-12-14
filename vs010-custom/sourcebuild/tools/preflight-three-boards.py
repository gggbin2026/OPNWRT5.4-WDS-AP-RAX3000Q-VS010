#!/usr/bin/env python3
"""VS010-5.4 r29.65q · 三机型 × 双模式 = 6 build / 12 份，一次出齐的编译前准入。

只读核查，默认 warning 不判红；--strict 才 exit 1。
用法（cwd=openwrt 源码树，第二参数为 sourcebuild 目录）：
  preflight-three-boards.py . <sourcebuild目录> [--strict]
"""
import sys,pathlib,re
DEVICES=['cmcc_rax3000q','cucc_vs010','cmcc_mr3000d-ci']
CFG={'cmcc_rax3000q':'.config.rax3000q','cucc_vs010':'.config.vs010',
     'cmcc_mr3000d-ci':'.config.3000d-ci'}
# 上游 R1 树里三个注入脚本依赖的锚点（r29.65q 实证全部存在）
ANCHORS=[('target/linux/ipq50xx/image/Makefile','$(eval $(call BuildImage))'),
         ('target/linux/ipq50xx/base-files/etc/board.d/02_network','\tcmcc,rax3000q)'),
         ('package/firmware/ipq-wifi/Makefile','\tcmcc_rax3000q \\\n'),
         ('package/firmware/ipq-wifi/Makefile',
          '$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))')]

def main():
    root=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else '.')
    sb=pathlib.Path(sys.argv[2] if len(sys.argv)>2 else 'sourcebuild')
    strict='--strict' in sys.argv
    bad=[]
    print('[3boards] 机型：'+' / '.join(DEVICES)+' · 模式 ap/wds → 6 build / 12 份')
    for d in DEVICES:
        p=sb/CFG[d]
        if not p.is_file(): bad.append(f'缺 {CFG[d]}'); continue
        n=len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',p.read_text(errors='replace'),re.M))
        ok=(n==238)
        print(f'  {"✅" if ok else "❌"} {d:<22} {CFG[d]:<22} {n} 个 =y 包')
        if not ok: bad.append(f'{CFG[d]} 不是 238 包（{n}）')
    for rel,needle in ANCHORS:
        p=root/rel
        ok=p.is_file() and needle in p.read_text(errors='replace')
        print(f'  {"✅" if ok else "❌"} 上游锚点 {rel} :: {needle[:46]!r}')
        if not ok: bad.append(f'上游锚点缺失 {rel}')
    for rel in ['target/linux/ipq50xx/dts/ipq5000-rax3000q.dts',
                'package/firmware/ipq-wifi/board-cmcc_rax3000q.ipq5018',
                'package/firmware/ipq-wifi/board-cmcc_rax3000q.qcn6122']:
        ok=(root/rel).is_file(); print(f'  {"✅" if ok else "❌"} 3000Q 上游原档 {rel}')
        if not ok: bad.append('上游原档缺 '+rel)
    # 三机型定制层 DTS/BDF 注入源
    for rel in ['target/ipq50xx/ipq5000-vs010.dts','target/ipq50xx/ipq5000-mr3000d-ci.dts',
                'target/inject-vs010.py','target/inject-3000d-ci.py',
                'package/ipq-wifi/board-cucc_vs010.ipq5018']:
        ok=(sb/rel).is_file(); print(f'  {"✅" if ok else "❌"} 定制层 {rel}')
        if not ok: bad.append('定制层缺 '+rel)
    if bad:
        for b in bad: print('::warning::[3boards] '+b)
        print(f'[3boards] ⚠ {len(bad)} 项不齐；'+('strict → 判红' if strict else '仅告警，编译继续'))
        return 1 if strict else 0
    print('[3boards] ✅ 三机型 × 双模式一次出齐准入通过（238 包 / 4 锚点 / 原档 / 定制层全在）')
    return 0

if __name__=='__main__': sys.exit(main())
