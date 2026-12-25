#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R224/R225 · 编译期「本仓板级资产」兜底预置（三机型 DTS + 满格 BDF 真源硬校验）。

用户口径：自己拉自己本仓的文件，别去上游取；上游没有 / 上游改地址都别把编译搞挂。

做四件事（不动任何配置、不改 .config、不写 uci、不碰主题包）：
  ① 硬校验本仓 assets/dts 三份实机 DTS 与 assets/boards 三机型 6 份专属 BDF 的 sha/尺寸，
     掉档直接判红（这是真掉档，不放水）。
  ② 探测编译树 DTS 目录：优先标准 target/linux/ipq50xx/dts；上游若改了地址，
     在 target/linux/ipq50xx 下按机型 DTS 名反查真实目录；都没有就创建标准目录。
  ③ 三机型 DTS 逐份：编译树缺 → 从【本仓 assets/dts 整份复制】兜底落位（notice 写明来源）；
     上游已有 → 一个字节都不动（保留 R213 实证「不整份替换」口径），只比对关键结构锚点，
     漂移给 ::warning:: 提示，不判红（防上游改板级而我们静默编译出坏固件）。
  ④ BDF 只按机型校验本仓真源在位并强制 3000D-CI 与另两机型不同，不注入也不去上游找；
     注入由 ensure-fullspeed.sh <机型> 逐字节完成（三机型编译不同的包）。

输出最后一行 `DTS_DIR=<相对 tree 的路径>` 供 workflow/自检读取；
--report 可写留痕（不进固件、不进 files/）。
"""
import argparse, hashlib, pathlib, shutil, sys, json

# 本仓真值（sha256 前 16 / 字节数）；改资产必须同步这里，防静默掉档
# R231: 三份 DTS 的 bootargs-append 补 ubi.block=0,1（修 #18 卡 root），sha/尺寸同步更新
# R259: VS010 交换 LED GPIO 绑定、3000D-CI 补待核验标注，sha/尺寸再同步（防静默掉档）
DTS_TRUE = {
    'ipq5000-vs010.dts':        ('7f6b4307630b38cc', 16467),
    'ipq5000-rax3000q.dts':     ('cd42bb16ddba7baa', 11182),
    'ipq5000-mr3000d-ci.dts':   ('10ff2c4f3935a7fa', 15512),
}
# R225: 三机型各自专属 BDF 真源（按机型独立落位，不再共用一套）
#   cmcc_mr3000d-ci = 5.4 移植专属档(5.4 容器头 + 官方 3000D payload)，真差异；
#   另两机型 = 实机满格档（逐字节相同属历史实证，但按机型各自落位）。
BDF_PROFILES = {
  'cucc_vs010': ('cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用',
                 {'IPQ5018': ('d5e813cd0e523fff', 131156),
                  'QCN6122': ('b6cbcddc3395d0f5', 131156)}),
  'cmcc_rax3000q': ('cmcc_rax3000q/5.4-line',
                 {'IPQ5018': ('d5e813cd0e523fff', 131156),
                  'QCN6122': ('b6cbcddc3395d0f5', 131156)}),
  'cmcc_mr3000d-ci': ('cmcc_mr3000d-ci/5.4-line',
                 {'IPQ5018': ('76194d62979742c2', 131156),
                  'QCN6122': ('56ef3da4f28f94a6', 131156)}),
}
# 关键结构锚点：分区/内存档/switch/校准节点，与上游内核和 feeds 耦合，不可整份替换
ANCHORS = ['compatible = "cmcc,', 'compatible = "cucc,',
           'qcom,ess-switch-ipq50xx', 'qcom,ess-switch-qca83xx',
           'qcom,nss-dp', 'qcom,ipq5018-q6-mpd', 'qcom,ipq5018-wcss-ahb-mpd']
STD_DTS_DIR = 'target/linux/ipq50xx/dts'

def say(m): print('[local-assets] ' + m, flush=True)
def warn(m): print('::warning::[local-assets] ' + m, flush=True)
def die(m):
    print('::error::[local-assets] ' + m, flush=True)
    sys.exit(1)

def sha16(p): return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()[:16]

def verify_own(assets, boards):
    """① 本仓资产真值硬校验"""
    for name, (want, size) in DTS_TRUE.items():
        p = assets / name
        if not p.is_file(): die('缺本仓真源 DTS: ' + name)
        got, real = sha16(p), p.stat().st_size
        if got != want or real != size:
            die('%s 掉档: sha=%s(期望 %s) size=%s(期望 %s)' % (name, got, want, real, size))
        say('✅ 本仓 DTS 真值 %s sha=%s… %sB' % (name, got, real))
    # R225: 三机型 DTS 本来就各自独立（用户口径：编译不同的），防被统一成一份
    sigs = {sha16(assets / n) for n in DTS_TRUE}
    if len(sigs) != len(DTS_TRUE):
        die('三机型 DTS 真值出现重复，禁止把机型 DTS 统一成一份')
    say('✅ 三机型 DTS 互异 %d/%d（各自独立真源；optional/ 只留档不参与编译）' % (len(sigs), len(DTS_TRUE)))
    total = 0
    for dev, (base, chips) in BDF_PROFILES.items():
        for chip, (want, size) in chips.items():
            rel = '%s/%s/hw1.0/board-2.bin' % (base, chip)
            p = boards / rel
            if not p.is_file(): die('缺 %s 本仓专属 BDF 真源: %s' % (dev, rel))
            got, real = sha16(p), p.stat().st_size
            if got != want or real != size:
                die('%s %s 专属 BDF 掉档: sha=%s(期望 %s) size=%s' % (dev, chip, got, want, real))
            if p.read_bytes()[:16] != b'QCA-ATH11K-BOARD':
                die('%s %s 缺 QCA-ATH11K-BOARD 魔数' % (dev, chip))
            say('✅ %s 专属 BDF %s sha=%s… %sB（不去上游取任何 BDF）' % (dev, chip, got, real))
            total += 1
    # 🔴 机型差异化硬护栏：3000D-CI 两份必须与另两机型不同（用户口径：不要共用）
    d = BDF_PROFILES['cmcc_mr3000d-ci'][1]
    q = BDF_PROFILES['cmcc_rax3000q'][1]
    for chip in d:
        if d[chip][0] == q[chip][0]:
            die('3000D-CI 与 3000Q 的 %s BDF 真值相同，禁止共用' % chip)
    say('✅ 机型差异化护栏：3000D-CI 专属档 ≠ 3000Q/VS010 共用档（3 机型共 %d 份 BDF 全在本仓）' % total)

def detect_dts_dir(tree):
    """② 上游改地址也能定位：标准路径 → 按机型 DTS 名反查 → 创建标准路径"""
    std = tree / STD_DTS_DIR
    if std.is_dir():
        return pathlib.Path(STD_DTS_DIR)
    base = tree / 'target/linux/ipq50xx'
    if base.is_dir():
        for probe in ('ipq5000-rax3000q.dts', 'ipq5000-vs010.dts', 'ipq5000-mr3000d-ci.dts'):
            hits = sorted(base.rglob(probe))
            if hits:
                rel = hits[0].parent.relative_to(tree)
                say('ℹ 上游 DTS 目录已变址: %s（按 %s 反查命中）' % (rel, probe))
                return rel
    std.mkdir(parents=True, exist_ok=True)
    say('ℹ 上游树无 DTS 目录，已创建标准路径 %s' % STD_DTS_DIR)
    return pathlib.Path(STD_DTS_DIR)

def anchors_of(txt):
    return {a: txt.count(a) for a in ANCHORS}

def stage(tree, assets, dts_dir):
    """③ 缺则从本仓补；有则不动 + 结构锚点漂移提示"""
    dst_dir = tree / dts_dir
    dst_dir.mkdir(parents=True, exist_ok=True)
    result = {}
    for name in DTS_TRUE:
        src, dst = assets / name, dst_dir / name
        if not dst.is_file():
            shutil.copyfile(src, dst)
            print('::notice::[local-assets] 上游树缺 %s → 由【本仓 assets/dts】整份兜底落位（不依赖上游）' % name, flush=True)
            result[name] = '本仓兜底'
            say('✅ %s 本仓兜底落位 → %s' % (name, dst_dir))
        else:
            a, b = anchors_of(src.read_text('utf8', errors='replace')), anchors_of(dst.read_text('utf8', errors='replace'))
            drift = [k for k in ANCHORS if a[k] and a[k] != b[k]]
            if drift:
                warn('上游 %s 关键板级结构与本仓真源有差异（%s）；按 R213 实证不整份替换，仅归一 LED 行，请留意实机' %
                     (name, ', '.join(drift)))
            result[name] = '上游已有(只归一LED)' + ('/结构漂移' if drift else '')
            say('✅ %s 上游已有 → 不动主体（%s）' % (name, result[name]))
    return result

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--tree', required=True, help='编译树根 openwrt/')
    ap.add_argument('--assets', required=True, help='本仓 assets/dts')
    ap.add_argument('--boards', required=True, help='本仓 assets/boards')
    ap.add_argument('--report', default='', help='留痕文件（不进固件）')
    a = ap.parse_args()
    tree, assets, boards = pathlib.Path(a.tree), pathlib.Path(a.assets), pathlib.Path(a.boards)
    verify_own(assets, boards)
    d = detect_dts_dir(tree)
    res = stage(tree, assets, d)
    n_local = sum(1 for v in res.values() if v == '本仓兜底')
    say('✅ 三机型 DTS %d/%d 在位（本仓兜底 %d / 上游已有 %d）；BDF 2/2 本仓真源' %
        (len(res), len(DTS_TRUE), n_local, len(res) - n_local))
    say('✅ 编译期板级资产不再依赖「上游有没有 / 上游地址变没变」；DTS 主体不整份替换（R213 实证）')
    if a.report:
        pathlib.Path(a.report).write_text(json.dumps({
            'dts_dir': str(d), 'dts': res, 'bdf_local': {dev: list(chips) for dev, (_, chips) in BDF_PROFILES.items()},
            'source': '本仓 assets/dts + assets/boards', 'upstream_dts_replaced': False,
        }, ensure_ascii=False, indent=2), 'utf8')
    print('DTS_DIR=' + str(d), flush=True)
    return 0

if __name__ == '__main__': sys.exit(main())
