#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r29.65ch 重新研究 · 整份同布局替换候选档生成器（离线复现 / 不参与默认编译）
用法：python3 build-candidates.py --check   （逐字节复核已落位档）
      python3 build-candidates.py --emit    （重新落位）
基底 = 当前 5.4 编译档的 84B 容器头（qmi-board-id=36/96，逐字节不动）
body = VS010 专属板数据【整份】，不是缝 [1024:] 散点
约束 = MAC 占位区 0xe:0x14 保持 5.4 值（不带本机 MAC）/ body[0xa] 重算 / XOR=0xffff
      / -clamp 变体把 @493 钳回 3000Q 已验证值 5/3
🔴 实验档：必须 TTL 串口在手边单台 A/B，异常立刻回退 vs010_signal_bdf=false
"""
import argparse, hashlib, json, pathlib, struct, sys
R = pathlib.Path(__file__).resolve().parent          # 本包目录
REPO = R.parent.parent.parent                       # 仓库根（按实际放置调整）
def find(*names):
    for n in names:
        p = pathlib.Path(n)
        if p.is_file(): return p
    return None
CUR = {b: find('live_head/vs010-custom/reference/boards/vs010/5.4-line/board-cucc_vs010.'+b,
               str(REPO/'vs010-custom/reference/boards/vs010/5.4-line'/('board-cucc_vs010.'+b)))
       for b in ('ipq5018','qcn6122')}
def xor16(d):
    x=0
    for i in range(0,len(d)-1,2): x ^= struct.unpack_from('<H',d,i)[0]
    return x
def build(band, src, clamp):
    W=CUR[band].read_bytes(); hdr=W[:84]; c=W[84:]
    o=SRC[src][band].read_bytes()
    assert len(o)==131072 and len(c)==131072
    b=bytearray(o)
    b[0xe:0x14]=c[0xe:0x14]
    if clamp: b[493]=c[493]
    struct.pack_into('<H',b,0xa,0)
    C=xor16(bytes(b))^0xffff
    struct.pack_into('<H',b,0xa,C)
    out=hdr+bytes(b)
    assert len(out)==131156 and out[:16]==b'QCA-ATH11K-BOARD'
    assert xor16(out[84:])==0xffff and out[:84]==W[:84]
    assert out[84+0xe:84+0x14]==c[0xe:0x14]
    assert (b'qmi-board-id=36' in hdr) if band=='ipq5018' else (b'qmi-board-id=96' in hdr)
    return out,C
if __name__=='__main__':
    ap=argparse.ArgumentParser(); ap.add_argument('--check',action='store_true'); ap.add_argument('--emit',action='store_true')
    a=ap.parse_args()
    SRC={
      'mtd19': {'ipq5018':find('_sig_research/VS010_wifi_fw.bin/bdwlan.b24'),
                'qcn6122':find('_sig_research/VS010_wifi_fw.bin/qcn6122/bdwlan.b60')},
      'rootfs':{'ipq5018':find('live_head/vs010-custom/reference/boards/vs010/oem-bdf-extracted/IPQ5018.bdwlan.b10.bin'),
                'qcn6122':find('live_head/vs010-custom/reference/boards/vs010/oem-bdf-extracted/qcn6122.bdwlan.b60.bin')},
    }
    bad=[]; mf=[]
    for src in SRC:
      for clamp in (False,True):
        tag='%s-%s'%(src,'clamp' if clamp else 'native')
        for band in CUR:
            out,C=build(band,src,clamp)
            n=R/('board-cucc_vs010.%s.%s'%(band,tag))
            mf.append({'file':n.name,'sha256':hashlib.sha256(out).hexdigest(),'bytes':len(out),
                       'at493':out[84+493],'checksum':hex(C),'source':src,'clamp493':clamp,'band':band})
            print('  %-42s sha=%s @493=%d C=0x%04x'%(n.name,hashlib.sha256(out).hexdigest()[:16],out[84+493],C))
            if a.emit: n.write_bytes(out)
            if a.check or not a.emit:
                if not n.is_file() or n.read_bytes()!=out: bad.append(n.name+' 不一致')
    if a.emit: (R/'MANIFEST.json').write_text(json.dumps(mf,ensure_ascii=False,indent=2)+'\n','utf-8')
    if bad: print('FAIL',bad); sys.exit(1)
    print('CANDIDATES: PASS / %d 档逐字节复现'%len(mf))
