#!/usr/bin/env python3
# VS010-5.4 r29.65aw · 5.4 原生 / 混合 BDF 离线复现（--check / --build · 幂等 · 不联网）
# 🔴 零 6.x：唯一源是仓库里【本来就有】的两份 5.4 资产：
#    A) reference/vs010-oem/board-cucc_vs010.*        （5.4 容器 + 本机 ART body）
#    B) reference/boards/vs010/5.4-line/board-*.      （当前编译档 = 3000Q 合法结构区）
# 生成物文件名刻意不以 "board-" 开头 → 不干扰 verify.sh 的「库共 12 个 BDF」计数。
import argparse, hashlib, pathlib, sys
HERE = pathlib.Path(__file__).resolve().parent
REF  = HERE.parents[2]                       # vs010-custom/reference
BOARDS = REF/'boards'
OEM    = REF/'vs010-oem'
KEEP   = 1024                                # 结构区：body 前 1 KiB，含 @493
PAIRS = [
    ("ipq5018", "board-cucc_vs010.ipq5018", b"qmi-board-id=36", 5),
    ("qcn6122", "board-cucc_vs010.qcn6122", b"qmi-board-id=96", 3),
]
def make(src, key, legal):
    q = (BOARDS/'vs010/5.4-line'/src).read_bytes()
    o = (OEM/src).read_bytes()
    assert len(q)==len(o)==131156 and q[:84]==o[:84] and key in q[:84], '5.4 资产异常 '+src
    assert o[84+493]==6 and q[84+493]==legal, '@493 结构字段异常 '+src
    native = o
    hybrid = q[:84+KEEP] + o[84+KEEP:]
    assert len(native)==len(hybrid)==131156
    assert hybrid[84+493]==legal, 'hybrid 把 @493 改坏了 '+src
    return native, hybrid
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--check',action='store_true'); ap.add_argument('--build',action='store_true')
    a=ap.parse_args(); bad=[]
    for ext,src,key,legal in PAIRS:
        native,hybrid=make(src,key,legal)
        for name,data in [('vs010-native.'+ext,native),('vs010-hybrid.'+ext,hybrid)]:
            p=HERE/name
            if a.build:
                p.write_bytes(data); print('[build] %-28s %d B  @493=%d  sha=%s'%(
                    name,len(data),data[84+493],hashlib.sha256(data).hexdigest()[:16]))
            else:
                ok=p.is_file() and p.read_bytes()==data
                print('[check] %-28s %s  @493=%d  body=%s'%(name,'OK' if ok else 'FAIL',
                    data[84+493],hashlib.sha256(data[-131072:]).hexdigest()[:12]))
                if not ok: bad.append(name+' 与 5.4 资产重算结果不一致')
    print('VS010-5.4-NATIVE: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
    for x in bad: print('  🔴 '+x)
    return 1 if bad else 0
if __name__=='__main__': sys.exit(main())
