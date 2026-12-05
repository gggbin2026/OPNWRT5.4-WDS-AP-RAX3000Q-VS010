#!/usr/bin/env python3
# VS010-5.4 r29.65w · 「MR3000D-CI 专用 5.4 BDF」可复现生成 / 离线校验
#
# 🔴 这不是简单 cp 官方 BDF！官方 6.x BDF 的匹配键是
#      bus=ahb,qmi-chip-id=0,qmi-board-id=255  +  variant=CMCC-MR3000D-CI
#    5.4 QSDK 闭源 ath11k 栈既不认 board-id=255，也不认 DTS 的
#    qcom,ath11k-calibration-variant → 直接塞原文件会「找不到板数据」。
#
# 做法（字节级移植）：
#   容器头 = 5.4 已验证档（rax3000q/5.4-line/）前 0x50 字节
#            → 单 entry name = bus=ahb,qmi-chip-id=0,qmi-board-id=36(2.4G) / 96(5G)
#            → u32@0x18 = 0x00020038（header 长度 56），无 variant、不依赖 DTS
#   payload = 官方 6.x MR3000D-CI BDF 的 [0x70:] 共 131076 B
#            → 这才是「3000D 专用」：独立 FEM / 功率表 / 板型参数，逐字节保留
#   输出大小 = 0x50 + 131076 = 131156 B，与 5.4 线 BDF 完全一致
#
# 用法：
#   python3 build-3000d-5.4-bdf.py --check   # 离线校验现成两份（默认，不联网）
#   python3 build-3000d-5.4-bdf.py --build   # 从 boards 库重生成（幂等，不联网）
import argparse,hashlib,pathlib,struct,sys
MAGIC=b'QCA-ATH11K-BOARD'
HERE=pathlib.Path(__file__).resolve().parent
ROOT=HERE.parent.parent            # vs010-custom/reference/boards/
PAIRS=[('ipq5018',b'36'),('qcn6122',b'96')]

def hdr(b):
    assert b[:16]==MAGIC,'magic 不对'
    u=struct.unpack_from('<I',b,0x18)[0]
    return u,(0x18+(u&0xffff))

def expected(ext,bid):
    tpl=(ROOT/('rax3000q/5.4-line/board-cmcc_rax3000q.'+ext)).read_bytes()
    off=(ROOT/('mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.'+ext)).read_bytes()
    u,ds_t=hdr(tpl); u2,ds_o=hdr(off)
    assert ds_t==0x50 and u==0x00020038,'5.4 模板头结构变了'
    assert ds_o==0x70,'官方 3000D 头结构变了（commit 锁定，正常不会变）'
    head=tpl[:0x50]; payload=off[0x70:]
    assert ('qmi-board-id='+bid.decode()).encode() in head
    assert b'variant=' not in head and len(payload)==131076
    return head+payload

def check():
    bad=[]
    for ext,bid in PAIRS:
        p=HERE/('board-cmcc_mr3000d-ci.'+ext)
        if not p.is_file(): bad.append((p.name,'缺失')); continue
        b=p.read_bytes(); exp=expected(ext,bid)
        if b!=exp: bad.append((p.name,'与可复现生成结果不一致')); continue
        assert b[:16]==MAGIC and len(b)==131156
        assert struct.unpack_from('<I',b,0x18)[0]==0x00020038
        assert hdr(b)[1]==0x50
        assert b'variant=' not in b[:0x50] and b'board-id=255' not in b[:0x50]
        print('  ✅ %-38s %d B  sha256=%s'%(p.name,len(b),hashlib.sha256(b).hexdigest()))
        print('     匹配键: bus=ahb,qmi-chip-id=0,qmi-board-id=%s  (5.4 风格，无 variant)'%bid.decode())
        print('     payload: 官方 6.x MR3000D-CI 数据 131076 B，逐字节一致')
    print('[3000d-5.4] --check：%d 项异常'%len(bad))
    for n,e in bad: print('  ✗',n,e)
    return 1 if bad else 0

def build():
    for ext,bid in PAIRS:
        p=HERE/('board-cmcc_mr3000d-ci.'+ext)
        data=expected(ext,bid)
        if p.is_file() and p.read_bytes()==data:
            print('  SAME %s（幂等跳过）'%p.name)
        else:
            p.write_bytes(data); print('  BUILD %s  %d B  sha256=%s'%(p.name,len(data),hashlib.sha256(data).hexdigest()[:16]))
    print('[3000d-5.4] ✅ 生成完成；🔴 未实机验证，默认不接入编译链')
    return 0

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--check',action='store_true'); ap.add_argument('--build',action='store_true')
    a=ap.parse_args()
    return build() if a.build else check()

if __name__=='__main__': sys.exit(main())
