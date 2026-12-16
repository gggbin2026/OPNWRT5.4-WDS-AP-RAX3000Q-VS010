#!/usr/bin/env python3
# VS010-5.4 r29.65z · 逐机 ART 备份离线校验（只读、不联网、不改文件）
import pathlib,hashlib,sys,argparse
D=pathlib.Path(__file__).resolve().parent
R=D.parents[2]
def sha(b): return hashlib.sha256(b).hexdigest()
def check():
    rows=[l for l in (D/'MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
    assert len(rows)==2,('MANIFEST 条目',len(rows))
    for l in rows:
        p=l.split(None,3); b=(D/p[2]).read_bytes()
        assert len(b)==int(p[1]) and sha(b)==p[0],p[2]
    b=(D/'3000D-CI_ART.bin').read_bytes()
    assert len(b)==1048576
    assert b[0x1000:0x1004]==bytes.fromhex('01000404') and b[0x26800:0x26804]==bytes.fromhex('01000404')
    for off in (0,6,12,18):
        m=b[off:off+6]
        assert m!=b'\xff'*6 and m!=b'\x00'*6 and (m[0]&1)==0,('MAC 槽异常',off,m.hex())
    assert b[0x100c:0x1010]==bytes.fromhex('18040003') and b[0x2680c:0x26810]==bytes.fromhex('18040003')
    q=R/'vs010-custom/reference/rax3000q-6.4-baseline/art/RAX3000Q-mtd13-0ART.bin'
    if q.is_file():
        assert q.read_bytes()[0x100c:0x1010]==bytes.fromhex('18040003'),'与 3000Q 同系尾标不符'
    v=R/'vs010-custom/reference/vs010-6.4-baseline/art/VS010-smem_0-ART.bin'
    if v.is_file():
        assert v.read_bytes()[0x100c:0x1010]==bytes.fromhex('18045895'),'VS010 尾标基准变化'
    print('[art] 2 份逐字节 sha / 3000D 偏移·MAC槽 / 3000Q 同系尾标 全部一致 ✅')
def layout():
    b=(D/'3000D-CI_ART.bin').read_bytes()
    print('ART 大小      :',len(b),'B (0x%x)'%len(b))
    for off in (0,6,12,18):
        m=b[off:off+6]; print('MAC 0x%-4x     : %s ..(脱敏)'%(off,':'.join('%02x'%x for x in m[:3])))
    for name,off in [('2.4G caldata',0x1000),('5G caldata',0x26800)]:
        print('%-13s : @0x%x len=0x20000 head=%s tail=%s'%(name,off,b[off:off+4].hex(),b[off+12:off+16].hex()))
a=argparse.ArgumentParser(); a.add_argument('--layout',action='store_true'); a.add_argument('--check',action='store_true')
x=a.parse_args()
if x.layout: layout()
else: check()
