#!/usr/bin/env python3
# r29.65aw · MR3000D-CI 纯 5.4 专属 BDF 离线复现（--check / --build · 幂等 · 不联网）
# 唯一源：仓库已有 5.4 资产 —— rax3000q/5.4-line（合法结构区）
#        + reference/art-backups/3000D-CI_ART.bin（3000D 本机功率表段）
# 🔴 零 6.x：不读 official-6.x/，不用旧 5.4-line/ 移植档。
import argparse, hashlib, pathlib, sys
HERE = pathlib.Path(__file__).resolve().parent
BOARDS = HERE.parents[1]
ART = BOARDS.parent/'art-backups'/'3000D-CI_ART.bin'
KEEP = 1024
PAIRS = [("ipq5018", 0x1000, b"qmi-board-id=36", 5),
         ("qcn6122", 0x26800, b"qmi-board-id=96", 3)]
def make(ext, off, key, legal):
    q = (BOARDS/'rax3000q/5.4-line'/('board-cmcc_rax3000q.'+ext)).read_bytes()
    d = ART.read_bytes()[off:off+131072]
    assert len(q) == 131156 and len(d) == 131072 and key in q[:84], '源异常 '+ext
    assert q[84+493] == legal, '结构区 @493 异常 '+ext
    out = q[:84+KEEP] + d[KEEP:]
    assert len(out) == 131156 and out[84+493] == legal
    return out
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--check',action='store_true'); ap.add_argument('--build',action='store_true')
    a=ap.parse_args(); bad=[]
    for ext,off,key,legal in PAIRS:
        data=make(ext,off,key,legal); name='mr3000d-hybrid.'+ext; p=HERE/name
        if a.build:
            p.write_bytes(data); print('[build] %-26s %d B  @493=%d  sha=%s'%(
                name,len(data),data[84+493],hashlib.sha256(data).hexdigest()[:16]))
        else:
            ok=p.is_file() and p.read_bytes()==data
            print('[check] %-26s %s  @493=%d  body=%s'%(name,'OK' if ok else 'FAIL',
                data[84+493],hashlib.sha256(data[-131072:]).hexdigest()[:12]))
            if not ok: bad.append(name+' 与 5.4 资产重算不一致')
    print('MR3000D-5.4-NATIVE: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
    for x in bad: print('  🔴 '+x)
    return 1 if bad else 0
if __name__=='__main__': sys.exit(main())
