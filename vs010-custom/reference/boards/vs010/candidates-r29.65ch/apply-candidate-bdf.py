#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r29.65ch 候选档编译期接入（纯新增 / 全容错 / 幂等 / 不改默认档）
在 workflow 现有 apply-vs010-oem54-bdf.py 那一行【之后】追加一行即可：
  python3 "$GITHUB_WORKSPACE/sourcebuild/tools/apply-candidate-bdf.py" \
    "$GITHUB_WORKSPACE/openwrt" --profile mtd19-clamp \
    --boards "$GITHUB_WORKSPACE/vs010-custom/reference/boards/vs010/candidates-r29.65ch" \
    --marker /tmp/vs010-bdf-mode.txt
🔴 默认 --profile false 时零动作；任何异常 → warning + exit 0，绝不判红。
"""
import argparse, hashlib, pathlib, shutil, sys, tempfile
PROFILES={
 'false':None,
 'mtd19-native':[('board-cucc_vs010.ipq5018','board-cucc_vs010.ipq5018.mtd19-native',b'qmi-board-id=36'),
                 ('board-cucc_vs010.qcn6122','board-cucc_vs010.qcn6122.mtd19-native',b'qmi-board-id=96')],
 'mtd19-clamp': [('board-cucc_vs010.ipq5018','board-cucc_vs010.ipq5018.mtd19-clamp',b'qmi-board-id=36'),
                 ('board-cucc_vs010.qcn6122','board-cucc_vs010.qcn6122.mtd19-clamp',b'qmi-board-id=96')],
 'rootfs-native':[('board-cucc_vs010.ipq5018','board-cucc_vs010.ipq5018.rootfs-native',b'qmi-board-id=36'),
                 ('board-cucc_vs010.qcn6122','board-cucc_vs010.qcn6122.rootfs-native',b'qmi-board-id=96')],
 'rootfs-clamp': [('board-cucc_vs010.ipq5018','board-cucc_vs010.ipq5018.rootfs-clamp',b'qmi-board-id=36'),
                 ('board-cucc_vs010.qcn6122','board-cucc_vs010.qcn6122.rootfs-clamp',b'qmi-board-id=96')],
}
def warn(s): print('::warning::[bdf-candidate] '+s)
def note(s): print('[bdf-candidate] '+s)
def xor16(d):
    x=0
    for i in range(0,len(d)-1,2): x ^= int.from_bytes(d[i:i+2],'little')
    return x
def precheck(BR,entries):
    for name,rel,key in entries:
        p=BR/rel
        if not p.is_file(): raise RuntimeError('候选档缺 '+rel)
        b=p.read_bytes()
        if b[:16]!=b'QCA-ATH11K-BOARD' or len(b)!=131156: raise RuntimeError('头/大小不对 '+rel)
        if key not in b: raise RuntimeError('匹配键缺 '+rel)
        if xor16(b[84:])!=0xffff: raise RuntimeError('XOR≠0xffff '+rel)
        note('预检 %-46s sha=%s @493=%d XOR=0xffff'%(rel,hashlib.sha256(b).hexdigest()[:16],b[84+493]))
def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('root'); ap.add_argument('--profile',default='false',choices=list(PROFILES))
    ap.add_argument('--boards',default='.'); ap.add_argument('--check',action='store_true')
    ap.add_argument('--marker',default='/tmp/vs010-bdf-mode.txt')
    a=ap.parse_args(); R=pathlib.Path(a.root); BR=pathlib.Path(a.boards)
    if a.profile=='false': note('false：零动作'); return 0
    try: precheck(BR,PROFILES[a.profile])
    except Exception as e: warn('预检失败：%s → 跳过，编译照常'%e); return 0
    if a.check: note('OK 预检通过，未落位'); return 0
    fw=R/'package/firmware/ipq-wifi'
    if not fw.is_dir(): warn('缺 '+str(fw)+' → 跳过'); return 0
    TMP=pathlib.Path(tempfile.mkdtemp(prefix='vs010_cand_bak_'))
    for n,_,_ in PROFILES[a.profile]:
        p=fw/n
        if p.is_file(): shutil.copy2(p,TMP/n)
    try:
        for n,rel,_ in PROFILES[a.profile]:
            (fw/n).write_bytes((BR/rel).read_bytes())
            note('落位 %-38s sha=%s'%(n,hashlib.sha256((fw/n).read_bytes()).hexdigest()[:16]))
        for n,rel,_ in PROFILES[a.profile]:
            if (fw/n).read_bytes()!=(BR/rel).read_bytes(): raise RuntimeError('落位复核不符 '+n)
        pathlib.Path(a.marker).write_text('candidate-'+a.profile+'\n')
        note('OK 候选档 %s 已编入（只动 VS010 两份）'%a.profile)
        shutil.rmtree(TMP,ignore_errors=True); return 0
    except Exception as e:
        warn('落位异常：%s → 还原备份，编译照常'%e)
        for n,_,_ in PROFILES[a.profile]:
            q=TMP/n
            if q.is_file(): shutil.copy2(q,fw/n)
        shutil.rmtree(TMP,ignore_errors=True); return 0
if __name__=='__main__': sys.exit(main())
