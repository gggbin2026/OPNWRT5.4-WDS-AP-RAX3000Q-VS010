#!/usr/bin/env python3
# VS010-5.4 r29.65v · BDF 编译期接入（四档开关 / 全容错 / 幂等）
# r29.65x：默认档 = ported-3000d-5.4（5.4 原生匹配键），三机型全部走 5.4 口径
#
# 🔴 二进制【唯一来源】= vs010-custom/reference/boards/{机型}/official-6.x/
#    本脚本只在编译期 cp 进源码树 package/firmware/ipq-wifi/，不复制进 files.manifest、
#    不在 sourcebuild 里留第二份 → 满足「注入到固件里的配置不要重复」。
#
# 档位（workflow input board_bdf）：
#   stable          → 全用 5.4 已实机验证的共用 BDF（零改动，一键回退）
#   official-3000d  → 只给 3000D-CI 换 6.x 官方原文件（🔴 依赖 variant，r29.65x 起不再默认）
#   official-all    → 三机型全换官方专属 BDF（最激进，🔴 未实机验证）
#   ported-3000d-5.4 → r29.65w：只给 3000D-CI 换「5.4 容器头 + 官方专属 payload」
#                      的移植版（不依赖 DTS variant，🔴 同样未实机验证）
#
# 🔴 全容错：任何预检/落位异常 → 还原备份 + ::warning:: + exit 0，绝不判红。
#    「保证编译成功」能保证的是【这次改动不会让 CI 挂】，不是替真实 make 打包票。
import argparse,hashlib,pathlib,shutil,sys,tempfile

# (源码树目标名, 备份源相对路径, 期望大小, 期望匹配键)
#   6.x 官方档是 variant=；5.4 移植档是 qmi-board-id=（都在容器头里校验）
TARGETS={
 'cucc_vs010':[
   ('board-cucc_vs010.ipq5018','vs010/official-6.x/board-cucc_vs010.ipq5018',131240,b'CUCC-VS010'),
   ('board-cucc_vs010.qcn6122','vs010/official-6.x/board-cucc_vs010.qcn6122',131240,b'CUCC-VS010')],
 'cmcc_rax3000q':[
   ('board-cmcc_rax3000q.ipq5018','rax3000q/official-6.x/board-cmcc_rax3000q.ipq5018',131244,b'CMCC-RAX3000Q'),
   ('board-cmcc_rax3000q.qcn6122','rax3000q/official-6.x/board-cmcc_rax3000q.qcn6122',131244,b'CMCC-RAX3000Q')],
 'cmcc_mr3000d-ci':[
   ('board-cmcc_mr3000d-ci.ipq5018','mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.ipq5018',131188,b'CMCC-MR3000D-CI'),
   ('board-cmcc_mr3000d-ci.qcn6122','mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.qcn6122',131188,b'CMCC-MR3000D-CI')],
 # r29.65w：5.4 移植版。第 4 项在这里复用为「期望出现在容器头里的匹配键」，
 #   因为 5.4 版【故意没有 variant】，改为校验 qmi-board-id=36 / 96。
 'cmcc_mr3000d-ci-ported':[
   ('board-cmcc_mr3000d-ci.ipq5018','mr3000d-ci/5.4-line/board-cmcc_mr3000d-ci.ipq5018',131156,b'qmi-board-id=36'),
   ('board-cmcc_mr3000d-ci.qcn6122','mr3000d-ci/5.4-line/board-cmcc_mr3000d-ci.qcn6122',131156,b'qmi-board-id=96')],
 'cucc_vs010-native':[
   ('board-cucc_vs010.ipq5018','vs010/5.4-native/vs010-native.ipq5018',131156,b'qmi-board-id=36'),
   ('board-cucc_vs010.qcn6122','vs010/5.4-native/vs010-native.qcn6122',131156,b'qmi-board-id=96')],
 'cucc_vs010-hybrid':[
   ('board-cucc_vs010.ipq5018','vs010/5.4-native/vs010-hybrid.ipq5018',131156,b'qmi-board-id=36'),
   ('board-cucc_vs010.qcn6122','vs010/5.4-native/vs010-hybrid.qcn6122',131156,b'qmi-board-id=96')],
 # r29.65aw：三台各自专属，全部 5.4 资产、零 6.x payload
 'cmcc_rax3000q-native':[
   ('board-cmcc_rax3000q.ipq5018','rax3000q/5.4-line/board-cmcc_rax3000q.ipq5018',131156,b'qmi-board-id=36'),
   ('board-cmcc_rax3000q.qcn6122','rax3000q/5.4-line/board-cmcc_rax3000q.qcn6122',131156,b'qmi-board-id=96')],
 'cmcc_mr3000d-ci-native':[
   ('board-cmcc_mr3000d-ci.ipq5018','mr3000d-ci/5.4-native/mr3000d-hybrid.ipq5018',131156,b'qmi-board-id=36'),
   ('board-cmcc_mr3000d-ci.qcn6122','mr3000d-ci/5.4-native/mr3000d-hybrid.qcn6122',131156,b'qmi-board-id=96')],
}
MODE_MAP={
 'stable':[],
 'official-3000d':['cmcc_mr3000d-ci'],
 'official-all':['cucc_vs010','cmcc_rax3000q','cmcc_mr3000d-ci'],
 # r29.65w：只给 3000D-CI 换「5.4 容器头 + 官方专属 payload」的移植版
 'ported-3000d-5.4':['cmcc_mr3000d-ci-ported'],
 # r29.65aw 信号优先：三档全部来自仓库已有的 5.4 VS010 资产，零 6.x
 #   native = 整份 5.4 VS010 本机 ART 档；hybrid = 3000Q 合法结构区 + VS010 功率表段
 'native-vs010-5.4':['cucc_vs010-native'],
 'hybrid-vs010-5.4':['cucc_vs010-hybrid'],
 'per-board-5.4':['cucc_vs010-hybrid','cmcc_rax3000q-native','cmcc_mr3000d-ci-native'],
}

def warn(s): print('::warning::[bdf] '+s)
def note(s): print('[bdf] '+s)

def precheck(boards_root,devs):
    """只读预检：头 / 大小 / 匹配键 / 文件齐备。失败抛异常由 main 兜底回退。"""
    for d in devs:
        for _name,rel,size,variant in TARGETS[d]:
            p=boards_root/rel
            if not p.is_file(): raise RuntimeError('备份缺 '+rel)
            b=p.read_bytes()
            if b[:16]!=b'QCA-ATH11K-BOARD': raise RuntimeError('BDF 头不对 '+rel)
            if len(b)!=size: raise RuntimeError('BDF 大小 %d≠%d %s'%(len(b),size,rel))
            if variant not in b: raise RuntimeError('匹配键缺 %s in %s'%(variant.decode(),rel))
    return True

def ensure_3000d_registered(fw):
    """若 inject-3000d-ci.py 尚未跑（调用顺序不定），补齐 3000D-CI 包注册锚点。幂等。"""
    mk=fw/'Makefile'
    if not mk.is_file(): raise RuntimeError('ipq-wifi/Makefile 不存在')
    s=mk.read_text()
    if 'cmcc_mr3000d-ci' not in s:
        a='\tcmcc_rax3000q \\\n'
        if a not in s: raise RuntimeError('ALLWIFIBOARDS 缺 cmcc_rax3000q 锚点')
        s=s.replace(a,a+'\tcmcc_mr3000d-ci \\\n',1)
        g='$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))'
        if g not in s: raise RuntimeError('generate 列表缺锚点')
        s=s.replace(g,g+'\n$(eval $(call generate-ipq-wifi-package,cmcc_mr3000d-ci,CMCC MR3000D-CI))',1)
        mk.write_text(s)
        note('补注册 ipq-wifi-cmcc_mr3000d-ci（inject 脚本未先行）')

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('root',help='openwrt 源码树根')
    ap.add_argument('--mode',default='stable',choices=list(MODE_MAP))
    ap.add_argument('--boards',default='vs010-custom/reference/boards')
    ap.add_argument('--check',action='store_true',help='只预检不落位')
    ap.add_argument('--signal-boost',default='false',
                    choices=['false','native-vs010-5.4','hybrid-vs010-5.4','per-board-5.4'],
                    help='r29.65aw 三台各自专用：非 false 时覆盖 --mode（默认 per-board-5.4）')
    ap.add_argument('--marker',default='/tmp/vs010-bdf-mode.txt')
    a=ap.parse_args()
    R=pathlib.Path(a.root); BR=pathlib.Path(a.boards)
    fw=R/'package/firmware/ipq-wifi'
    if a.signal_boost!='false':
        a.mode=a.signal_boost
        note('信号优先覆盖 → 实际档位 '+a.mode)
    devs=MODE_MAP[a.mode]
    note('档位 %s → 接入机型：%s'%(a.mode,', '.join(devs) if devs else '无（stable 零改动）'))
    try:
        precheck(BR,devs)
    except Exception as e:
        warn('预检失败：%s → 自动回退 stable，编译照常'%e)
        pathlib.Path(a.marker).write_text('stable (precheck-fallback)\n')
        return 0
    if a.check:
        note('✅ 预检通过（头 / 大小 / 匹配键全对），未落位')
        return 0
    if not devs:
        pathlib.Path(a.marker).write_text('stable\n')
        note('stable：源码树 BDF 一个字节不动（5.4 已验证档）')
        return 0
    if not fw.is_dir(): raise RuntimeError('缺 '+str(fw))
    # 备份源码树里全部现有 BDF（去重后 6 个，含 stable 原档），任何失败可完整还原
    TMP=pathlib.Path(tempfile.mkdtemp(prefix='vs010_bdf_bak_'))
    names=sorted({t[0] for d in TARGETS for t in TARGETS[d]})  # r29.65x：去重，6 份不重复备份/回滚
    for n in names:
        p=fw/n
        if p.is_file(): shutil.copy2(p,TMP/n)
    try:
        if any('mr3000d-ci' in d for d in devs): ensure_3000d_registered(fw)
        for d in devs:
            for name,rel,_sz,_v in TARGETS[d]:
                data=(BR/rel).read_bytes()
                (fw/name).write_bytes(data)
                note('落位 %-38s %d B  sha=%s'%(name,len(data),hashlib.sha256(data).hexdigest()[:16]))
        # 落位后复核：源码树里的字节必须等于备份源
        for d in devs:
            for name,rel,_sz,_v in TARGETS[d]:
                if (fw/name).read_bytes()!=(BR/rel).read_bytes():
                    raise RuntimeError('落位复核不符 '+name)
        pathlib.Path(a.marker).write_text(a.mode+'\n')
        note('✅ BDF 档位 %s 已编入本轮源码树（6 份中 %d 份被替换，其余保持 5.4 验证档）'%(a.mode,2*len(devs)))
        shutil.rmtree(TMP,ignore_errors=True)
        return 0
    except Exception as e:
        warn('落位异常：%s → 自动还原 stable 原档，编译照常'%e)
        for n in names:
            bak=TMP/n
            if bak.is_file(): shutil.copy2(bak,fw/n)
            elif (fw/n).is_file(): (fw/n).unlink()
        # Makefile 注册不还原（多注册一个包不影响编译，且不能二次 defconfig）
        shutil.rmtree(TMP,ignore_errors=True)
        pathlib.Path(a.marker).write_text('stable (apply-fallback)\n')
        return 0

if __name__=='__main__':
    try: sys.exit(main())
    except Exception as e:
        warn('顶层异常：%s → 按 stable 继续，绝不判红'%e)
        sys.exit(0)
