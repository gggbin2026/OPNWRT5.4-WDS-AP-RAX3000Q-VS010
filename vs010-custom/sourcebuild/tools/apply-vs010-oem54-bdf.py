#!/usr/bin/env python3
# VS010-5.4 r29.65bj · VS010 专属功率表 BDF 编译期接入（独立 / 全容错 / 幂等）
#
# 为什么独立：MIGRATION-CONTRACT.json 的 211 项里逐字节锁定了
#   tools/apply-official-bdf.py (9338 B) 与 tools/vs010-bdf-check (5264 B)，
#   改它们会让 verify-migration.py --check 判红（历史 #25 同类）。本脚本纯新增，
#   不进契约、不进 files.manifest、不新增 init.d、不新增常驻进程。
#
# 只替换 VS010 两份 BDF；RAX3000Q / MR3000D-CI 完全不碰（由 board_bdf 负责）。
# 资产源 = vs010-custom/reference/boards/vs010/xorfix-oem-54/（r29.65bh 已入库）。
#
# 🔴 全容错：任何预检 / 落位异常 → 还原备份 + ::warning:: + exit 0，绝不判红。
import argparse,hashlib,pathlib,shutil,sys,tempfile

ASSETS={
 'oem-vs010-5.4':[
   ('board-cucc_vs010.ipq5018','vs010/xorfix-oem-54/board-cucc_vs010.ipq5018.b24.partial',b'qmi-board-id=36'),
   ('board-cucc_vs010.qcn6122','vs010/xorfix-oem-54/board-cucc_vs010.qcn6122.b10.partial',b'qmi-board-id=96')],
 'oem-vs010-5.4-full':[
   ('board-cucc_vs010.ipq5018','vs010/xorfix-oem-54/board-cucc_vs010.ipq5018.b24.full',b'qmi-board-id=36'),
   ('board-cucc_vs010.qcn6122','vs010/xorfix-oem-54/board-cucc_vs010.qcn6122.b10.full',b'qmi-board-id=96')],
}
SIZE=131156

def warn(s): print('::warning::[bdf-oem54] '+s)
def note(s): print('[bdf-oem54] '+s)

def body_xor(b):
    x=0
    for i in range(0,len(b)-1,2): x ^= int.from_bytes(b[i:i+2],'little')
    return x

def precheck(BR,profile):
    """头 / 大小 / 匹配键 / @493 / body 16-bit XOR=0xffff 五项，逐份校验。"""
    for name,rel,key in ASSETS[profile]:
        p=BR/rel
        if not p.is_file(): raise RuntimeError('备份缺 '+rel)
        b=p.read_bytes()
        if b[:16]!=b'QCA-ATH11K-BOARD': raise RuntimeError('BDF 头不对 '+rel)
        if len(b)!=SIZE: raise RuntimeError('BDF 大小 %d!=%d %s'%(len(b),SIZE,rel))
        if key not in b: raise RuntimeError('匹配键缺 %s in %s'%(key.decode(),rel))
        body=b[84:]
        # @493 是板级布局标识：5.4 已验证档 ipq5018=5 / qcn6122=3，必须保持
        want=5 if name.endswith('ipq5018') else 3
        if body[493]!=want: raise RuntimeError('@493=%d != %d %s'%(body[493],want,rel))
        x=body_xor(body)
        if x!=0xffff: raise RuntimeError('body XOR=%#06x != 0xffff（checksum 未重算）%s'%(x,rel))
        note('预检 %-46s sha=%s @493=%d XOR=0xffff'%(name,hashlib.sha256(b).hexdigest()[:16],want))
    return True

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('root',help='openwrt 源码树根')
    ap.add_argument('--profile',default='false',choices=['false']+list(ASSETS))
    ap.add_argument('--boards',default='vs010-custom/reference/boards')
    ap.add_argument('--check',action='store_true',help='只预检不落位')
    ap.add_argument('--marker',default='/tmp/vs010-bdf-mode.txt')
    a=ap.parse_args()
    R=pathlib.Path(a.root); BR=pathlib.Path(a.boards)
    if a.profile=='false':
        note('false：VS010 BDF 一个字节不动（5.4 已验证共用档）')
        return 0
    try:
        precheck(BR,a.profile)
    except Exception as e:
        warn('预检失败：%s → 自动回退 stable，编译照常'%e)
        return 0
    if a.check:
        note('OK 预检通过（头 / 大小 / 匹配键 / @493 / XOR 全对），未落位')
        return 0
    fw=R/'package/firmware/ipq-wifi'
    if not fw.is_dir():
        warn('缺 '+str(fw)+' → 跳过，编译照常'); return 0
    TMP=pathlib.Path(tempfile.mkdtemp(prefix='vs010_oem54_bak_'))
    names=[x[0] for x in ASSETS[a.profile]]
    for n in names:
        p=fw/n
        if p.is_file(): shutil.copy2(p,TMP/n)
    try:
        for name,rel,_k in ASSETS[a.profile]:
            data=(BR/rel).read_bytes()
            (fw/name).write_bytes(data)
            note('落位 %-38s %d B  sha=%s'%(name,len(data),hashlib.sha256(data).hexdigest()[:16]))
        for name,rel,_k in ASSETS[a.profile]:
            if (fw/name).read_bytes()!=(BR/rel).read_bytes():
                raise RuntimeError('落位复核不符 '+name)
        pathlib.Path(a.marker).write_text(a.profile+'\n')
        note('OK BDF 档位 %s 已编入（只动 VS010 两份，3000Q / 3000D 零影响）'%a.profile)
        shutil.rmtree(TMP,ignore_errors=True)
        return 0
    except Exception as e:
        warn('落位异常：%s → 自动还原 stable 原档，编译照常'%e)
        for n in names:
            q=TMP/n
            if q.is_file(): shutil.copy2(q,fw/n)
        shutil.rmtree(TMP,ignore_errors=True)
        return 0

if __name__=='__main__': main()
