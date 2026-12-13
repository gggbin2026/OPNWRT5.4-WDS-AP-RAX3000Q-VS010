#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65by · 日志合并护栏（只读 / 不联网 / 不改文件；check-all.sh 挂载）

背景：r29.31 / r29.65ad 的散落报告自愈只覆盖 vs010-custom/*.md，
仓库根目录一直是防膨胀真空区 → 27 份 md 里堆了 11 份版本专项报告。
本轮把 11 份原文逐字节归档到 vs010-custom/docs/archive/r29.65at-bx/，
以「唯一汇总入口 VS010-5.4-修复日志.md」的 r29.65by 索引节为唯一目录，
根目录只保留 8 份基础文档 + 8 份护栏硬引用活文档。

校验：
  ① 归档 11 份齐备、sha 与汇总索引表逐项一致
  ② 根目录 md 精确白名单（16 份），无散件、无超限
  ③ 权威日志 / README 资料索引指向合并索引
  ④ MANIFEST.sha256 无旧根路径、已登记项指向归档且 sha 一致
  ⑤ 负例真跑：缺一份归档 / 根目录注回一份散件 / 索引 sha 被改 → 可拦
"""
import hashlib
import os
import pathlib
import re
import shutil
import sys
import tempfile

S = pathlib.Path(__file__).resolve().parent.parent      # sourcebuild/
R = S.parent.parent                                     # 仓库根

ARCH_REL = 'vs010-custom/docs/archive/r29.65at-bx'
ARCHIVED = [
    'VS010-5.4-r29.65at-串口日志判读.md',
    'VS010-5.4-r29.65at-配置设置界面清单.md',
    'VS010-5.4-r29.65aw-三机型专用DTS-BDF与开机绿灯.md',
    'VS010-5.4-r29.65ay-仓库体检报告.md',
    'VS010-5.4-r29.65az-无限重启差异核验报告.md',
    'VS010-5.4-r29.65ba-AP-WDS信道自动对账单.md',
    'VS010-5.4-r29.65bb-WDS自动跟随主端信道对账单.md',
    'VS010-5.4-r29.65bd-实机五症修复对账单.md',
    'VS010-5.4-r29.65bg-wifi_fw线索核验与checksum修复对账单.md',
    'VS010-5.4-r29.65bh-好固件与三台wifi_fw提取核验对账单.md',
    'VS010-6.18-R106-三机全修好说明.md',
]
ROOT_KEEP = {
    'README.md', 'README-VS010.md', 'README_EN.md', 'README.wds-ap.md',
    'UPSTREAM-SYNC.md', 'VS010-定制总日志.md', 'VS010-迁移说明.md', '增量包说明.md',
    'VS010-5.4-r29.65aw-串口日志判读.md',
    'VS010-5.4-r29.65aw-信号回归根因与修复.md',
    'VS010-5.4-r29.65aw-配置设置界面清单.md',
    'VS010-5.4-r29.65ax-发射功率28dBm与不回退.md',
    'VS010-5.4-r29.65ax-配置设置界面清单.md',
    'VS010-5.4-r29.65bc-上传核查与SSID保存对账单.md',
    'VS010-54-需求配置界面基准清单.md',
    'VS010-6.18-R104-需求配置界面基准清单.md',
}
SCATTER_RE = re.compile(r'(核验|报告|说明|日志|清单|对账单|判读)')
# ★ r29.65cl：workflow 的「Bridge vs010-custom to build root」会在仓库根建
#   6 份 .md 软链（CI 同口径）。r29.65cc 已修 verify.sh / verify-doc-hygiene.py，
#   本脚本漏同步 → 带软链跑 check-all.sh 会误判「根目录又堆散件」（#32 同款）。
#   只统计真实文件；软链按合法名单 + 必须指向 vs010-custom/ 校验，非法软链仍判红。
BRIDGE_ALLOW = {
    'CHANGELOG.md', 'STANDARDS.md', 'VS010-5.4-修复日志.md',
    'VS010-r29-使用说明.md', 'VS010-从好机器导出BDF.md', 'README-r29.64f.md',
}


def check(root, quiet=False):
    """对一棵树执行全部检查，返回问题列表（空 = PASS）。"""
    bad = []
    def ck(c, m):
        if not c:
            bad.append(m)

    arc = root / ARCH_REL
    ck(arc.is_dir(), '归档目录不存在')
    # ① 归档 11 份 + 索引 sha
    summary = root / 'vs010-custom/VS010-5.4-修复日志.md'
    ck(summary.is_file(), '缺唯一汇总入口')
    txt = summary.read_text('utf-8') if summary.is_file() else ''
    ck('r29.65by · 根目录专项报告合并索引' in txt, '汇总入口缺合并索引节')
    for n in ARCHIVED:
        f = arc / n
        ck(f.is_file(), '归档缺 ' + n)
        if not f.is_file():
            continue
        h = hashlib.sha256(f.read_bytes()).hexdigest()
        ck('`' + h[:12] + '`' in txt, '索引 sha 不符/缺失 ' + n)
        ck('`vs010-custom/docs/archive/r29.65at-bx/' + n + '`' in txt,
           '索引缺归档路径 ' + n)
        ck(not (root / n).is_file(), '根目录仍有未清理的归档原件 ' + n)
    # ② 根目录白名单（只数真实文件；CI 桥接软链单独校验，不算散件）
    links = sorted(p.name for p in root.glob('*.md') if p.is_symlink())
    for n in links:
        p = root / n
        ck(n in BRIDGE_ALLOW, '根目录出现非法 md 软链：' + n)
        if n in BRIDGE_ALLOW:
            tgt = os.readlink(p)
            ck(tgt.startswith('vs010-custom/'), '桥接软链目标不在定制层：' + n + ' -> ' + tgt)
    docs = sorted(p.name for p in root.glob('*.md') if not p.is_symlink())
    ck(len(docs) <= len(ROOT_KEEP), '根目录 md 超上限：%d > %d' % (len(docs), len(ROOT_KEEP)))
    extra = [n for n in docs if n not in ROOT_KEEP]
    ck(not extra, '根目录出现白名单外散件：' + ', '.join(extra))
    ck(not [n for n in docs if SCATTER_RE.search(n) and n not in ROOT_KEEP],
       '根目录又堆专项日志')
    # ③ 文档指向
    log = root / 'VS010-定制总日志.md'
    ck(log.is_file() and 'r29.65by' in log.read_text('utf-8'), '唯一权威日志未指向合并索引')
    readme = root / 'README.md'
    ck(readme.is_file() and '合并索引' in readme.read_text('utf-8'), 'README 资料索引缺合并索引行')
    # ④ MANIFEST 路径
    mf = root / 'MANIFEST.sha256'
    ck(mf.is_file(), '缺 MANIFEST.sha256')
    if mf.is_file():
        rows = [l for l in mf.read_text('utf-8').splitlines() if '  ' in l]
        for n in ARCHIVED:
            ck(not any(l.rstrip().endswith('  ' + n) for l in rows),
               'MANIFEST 仍记根目录旧路径 ' + n)
        for l in rows:
            h, _, path = l.partition('  ')
            path = path.strip()
            if path.startswith(ARCH_REL + '/'):
                f = root / path
                ck(f.is_file() and hashlib.sha256(f.read_bytes()).hexdigest() == h.strip(),
                   'MANIFEST 归档项 sha 不符 ' + path)
    return bad


def negative(root):
    """负例真跑：在临时副本上破坏三种状态，护栏必须能拦。"""
    results = []
    with tempfile.TemporaryDirectory() as td:
        base = pathlib.Path(td) / 'tree'
        # 只复制检查所需的最小集合（归档 / 索引 / 根目录文档 / MANIFEST）
        (base / ARCH_REL).mkdir(parents=True)
        for n in ARCHIVED:
            shutil.copy2(root / ARCH_REL / n, base / ARCH_REL / n)
        for n in ['vs010-custom/VS010-5.4-修复日志.md', 'VS010-定制总日志.md',
                  'README.md', 'MANIFEST.sha256']:
            q = base / n
            q.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(root / n, q)
        for n in ROOT_KEEP:
            f = root / n
            if f.is_file():
                shutil.copy2(f, base / n)
        # ① 缺一份归档
        (base / ARCH_REL / ARCHIVED[0]).unlink()
        results.append(('缺一份归档', any('归档缺 ' in x for x in check(base))))
        shutil.copy2(root / ARCH_REL / ARCHIVED[0], base / ARCH_REL / ARCHIVED[0])
        # ② 根目录注回一份散件
        (base / ARCHIVED[3]).write_text('# 注回的散件\n', 'utf-8')
        results.append(('注回根目录散件', any('白名单外散件' in x or '超限' in x for x in check(base))))
        (base / ARCHIVED[3]).unlink()
        # ②b 非法 md 软链（伪装成桥接件绕过白名单）
        (base / 'r29.65cz-新修复对账单.md').symlink_to('vs010-custom/docs/配置优化清单.md')
        results.append(('非法 md 软链', any('非法 md 软链' in x for x in check(base))))
        (base / 'r29.65cz-新修复对账单.md').unlink()
        # ②c 合法桥接软链应放行（CI 同口径）
        (base / 'CHANGELOG.md').symlink_to('vs010-custom/CHANGELOG.md')
        results.append(('CI 桥接软链放行', not any('非法 md 软链' in x or '白名单外散件' in x
                                              for x in check(base))))
        (base / 'CHANGELOG.md').unlink()
        # ③ 索引 sha 被改坏
        q = base / 'vs010-custom/VS010-5.4-修复日志.md'
        t = q.read_text('utf-8')
        first = hashlib.sha256((root / ARCH_REL / ARCHIVED[0]).read_bytes()).hexdigest()[:12]
        q.write_text(t.replace('`' + first + '`', '`000000000000`', 1), 'utf-8')
        results.append(('索引 sha 被改', any('索引 sha' in x for x in check(base))))
    return results


def main():
    bad = check(R)
    print('LOG-MERGE: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    for b in bad:
        print('  🔴', b)
    if not bad:
        neg = negative(R)
        for name, ok in neg:
            if not ok:
                bad.append('负例未拦住：' + name)
            word = '放行 ✅' if '放行' in name else '已拦 ✅'
            print('  负例 %-14s → %s' % (name, word if ok else '未通过 🔴'))
        print('  归档 %d 份 / 根目录白名单 %d 份 / 索引 sha 逐项核对 OK'
              % (len(ARCHIVED), len(ROOT_KEEP)))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    sys.exit(main())
