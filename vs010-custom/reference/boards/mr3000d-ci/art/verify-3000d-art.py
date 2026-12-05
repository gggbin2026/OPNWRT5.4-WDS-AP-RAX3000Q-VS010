#!/usr/bin/env python3
# VS010-5.4 r29.65z · 3000D 本机 ART 布局核验（只读）
import pathlib,sys,argparse,json
D=pathlib.Path(__file__).resolve().parent
A=(D/'../../../art-backups/3000D-CI_ART.bin').resolve()
J=json.loads((D/'ART-布局核验.json').read_text())
def check():
    assert A.is_file(),'缺唯一源 '+str(A)
    b=A.read_bytes()
    assert len(b)==J['bytes'] and __import__('hashlib').sha256(b).hexdigest()==J['sha256']
    assert b[0x1000:0x1004]==bytes.fromhex('01000404') and b[0x26800:0x26804]==bytes.fromhex('01000404')
    assert b[0x100c:0x1010]==bytes.fromhex('18040003') and b[0x2680c:0x26810]==bytes.fromhex('18040003')
    for off in (0,6,12,18):
        m=b[off:off+6]; assert m!=b'\xff'*6 and m!=b'\x00'*6 and (m[0]&1)==0
    assert J['into_firmware'] is False
    print('[3000d-art] 1 MiB / sha / 两段偏移 / MAC 槽 / 3000Q 同系尾标 / 不进固件 全部一致 ✅')
def layout():
    b=A.read_bytes(); print(json.dumps(J,ensure_ascii=False,indent=2))
a=argparse.ArgumentParser(); a.add_argument('--layout',action='store_true'); a.add_argument('--check',action='store_true'); x=a.parse_args()
layout() if x.layout else check()
