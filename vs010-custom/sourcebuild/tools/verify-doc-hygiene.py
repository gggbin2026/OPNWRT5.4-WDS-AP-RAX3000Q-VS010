#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65ca · 文档卫生护栏（只读 / 不联网 / 不改文件；check-all.sh 挂载）

用户要求：「现在我仓库里日志太多了，能自动帮我整理合并优化吗？并按最新要求
出具配置优化清单（以后修复优化后，也是要按这个要求，不然日志太多了）」。

r29.65by 只堵住「仓库根目录」散件；`vs010-custom/docs/` 顶层每轮 +1 份
对账单，是第二个防膨胀真空区。本护栏把它堵死，并把「以后每轮」立成硬约束：

  ① 唯一活清单 = vs010-custom/docs/配置优化清单.md（每轮覆盖，禁止按轮次新建）
  ② 专项报告三件套：结论进唯一汇总入口索引 → 原文进 archive/r29.65XX-*/ 子目录
     → 索引登记 sha 前 12 位；根目录与 docs 顶层零散件
  ③ 归档目录逐份 sha 与索引一致；archive 12 / at-bx 11 / bi-ca 27 数量断言
  ④ check-all.sh 必须挂本护栏（防以后被摘掉）
  ⑤ 负例真跑：docs 顶层注回散件 / 按轮次新建清单 / 归档缺件 / 索引 sha 被改
"""
import hashlib
import pathlib
import re
import shutil
import sys
import tempfile

S = pathlib.Path(__file__).resolve().parent.parent          # sourcebuild/
R = S.parent.parent                                         # 仓库根
D = R / 'vs010-custom/docs'
SUMMARY = R / 'vs010-custom/VS010-5.4-修复日志.md'
LIVE = D / '配置优化清单.md'

# docs 顶层精确白名单（4 份 verify.sh 硬引用 + 唯一活清单）
TOP_KEEP = {
    '核验汇总.md',
    'r29.64f-第一原则与用户要求核验.md',
    'r29.64f-核验报告.md',
    'r29.64f-交互真跑记录.md',
    '配置优化清单.md',
}
# 根目录 16 份 md 白名单（与 verify.sh PYR31 / verify-log-merge.py 同口径）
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
ARCHIVES = {
    'archive': 12,
    'archive/r29.65at-bx': 11,
    'archive/r29.65bi-ca': 27,
}
SCATTER = re.compile(r'(核验|报告|说明|日志|清单|对账单|判读)')
ROUND_NEW = re.compile(r'^r29\.65[a-z]{2}-.*(清单|报告|对账单|日志|核验)')


def check(root, quiet=False):
    bad = []
    def ck(c, m):
        if not c:
            bad.append(m)

    d = root / 'vs010-custom/docs'
    summary = root / 'vs010-custom/VS010-5.4-修复日志.md'
    txt = summary.read_text('utf-8') if summary.is_file() else ''
    ck(summary.is_file(), '缺唯一汇总入口')
    ck('r29.65by · 根目录专项报告合并索引' in txt, '汇总入口缺 r29.65by 索引节')
    ck('r29.65ca · 历轮对账单合并索引 Ⅱ' in txt, '汇总入口缺 r29.65ca 索引节')
    ck('以后每轮修复优化的交付规矩' in txt, '汇总入口缺「以后每轮」规矩条款')

    # ⑤ 首页实机验证状态特别标注（用户更正：没有实机的是 3000D-CI）
    home = root / 'README.md'
    if home.is_file():
        ht = home.read_text('utf-8')
        ck('3000D-CI 无实机可测' in ht and '没有实机' in ht,
           '仓库首页缺实机验证状态特别标注（3000D-CI 无实机可测）')

    # ① 唯一活清单
    live = d / '配置优化清单.md'
    ck(live.is_file(), '缺唯一活清单 配置优化清单.md')
    if live.is_file():
        t = live.read_text('utf-8')
        for k in ['唯一活清单', '专项报告三件套', 'verify-doc-hygiene.py', 'check-all.sh']:
            ck(k in t, '唯一活清单缺条款 ' + k)
    # ② docs 顶层零散件 / 禁止按轮次新建清单
    tops = sorted(p.name for p in d.iterdir() if p.is_file() and p.suffix in {'.md', '.txt'})
    extra = [n for n in tops if n not in TOP_KEEP]
    ck(not extra, 'docs 顶层又堆散件（按三件套归位）：' + ', '.join(extra))
    ck(not [n for n in tops if ROUND_NEW.match(n)],
       '禁止按轮次新建清单/报告，请覆盖更新 配置优化清单.md')
    # ③ 根目录白名单（r29.65cc：排除 CI「Bridge」桥接软链，但要验软链合法）
    root_md = sorted(root.glob('*.md'))
    roots = sorted(x.name for x in root_md if not x.is_symlink())
    links = sorted(x.name for x in root_md if x.is_symlink())
    bridge_allow = {'CHANGELOG.md', 'STANDARDS.md', 'VS010-5.4-修复日志.md',
                    'VS010-r29-使用说明.md', 'VS010-从好机器导出BDF.md', 'README-r29.64f.md'}
    ck(not [n for n in links if n not in bridge_allow or
            not (root / n).resolve().is_relative_to((root / 'vs010-custom').resolve())],
       '根目录出现非法 md 软链（疑似绕过白名单）')
    ck(len(roots) <= len(ROOT_KEEP), '根目录 md 超白名单：%d > %d' % (len(roots), len(ROOT_KEEP)))
    ck(not [n for n in roots if n not in ROOT_KEEP], '根目录出现白名单外散件')
    # ④ 归档数量 + 索引 sha 逐项
    for rel, want in ARCHIVES.items():
        a = d / rel
        ck(a.is_dir(), '归档目录缺 ' + rel)
        if not a.is_dir():
            continue
        fs = sorted(p for p in a.iterdir() if p.is_file() and p.suffix in {'.md', '.txt'})
        ck(len(fs) == want, '%s 应 %d 份，实际 %d' % (rel, want, len(fs)))
        for p in fs:
            if rel == 'archive':
                # r29.31 老归档：汇总入口按「文件名列表」收录（verify.sh PYR31 同口径），
                # 当时没有 sha 表；只守数量与文件名，不把旧口径误判成缺失。
                ck(p.name in txt, 'r29.31 汇总漏收录 ' + p.name)
                continue
            h = hashlib.sha256(p.read_bytes()).hexdigest()
            ck('`' + h[:12] + '`' in txt, '索引缺/不符 sha：' + p.name)
            ck('`vs010-custom/docs/' + rel + '/' + p.name + '`' in txt,
               '索引缺归档路径：' + p.name)
    # ⑤ 全仓零编译缓存（本地跑护栏会再生成 .pyc，全包/交付树必须干净）
    caches = [q for q in root.rglob('*') if q.is_file() and
              (q.suffix == '.pyc' or '__pycache__' in q.parts) and '.git' not in q.parts]
    ck(not caches, '仓库内混入了编译缓存（打包前清 __pycache__）：' +
       ', '.join(q.relative_to(root).as_posix() for q in caches[:6]))

    # ⑤ 护栏自身挂载
    ca = root / 'vs010-custom/sourcebuild/tools/check-all.sh'
    ck(ca.is_file() and 'verify-doc-hygiene.py' in ca.read_text('utf-8'),
       'check-all.sh 未挂文档卫生护栏')
    return bad


def negative(root):
    """负例真跑：临时副本上破坏四种状态，护栏必须能拦。"""
    out = []
    with tempfile.TemporaryDirectory() as td:
        base = pathlib.Path(td) / 'tree'
        (base / 'vs010-custom/docs').mkdir(parents=True)
        (base / 'vs010-custom/sourcebuild/tools').mkdir(parents=True)
        # 最小集合
        shutil.copyfile(root / 'vs010-custom/VS010-5.4-修复日志.md',
                        base / 'vs010-custom/VS010-5.4-修复日志.md')
        for n in TOP_KEEP:
            f = root / 'vs010-custom/docs' / n
            if f.is_file():
                shutil.copyfile(f, base / 'vs010-custom/docs' / n)
        for rel in ARCHIVES:
            src = root / 'vs010-custom/docs' / rel
            dst = base / 'vs010-custom/docs' / rel
            dst.mkdir(parents=True, exist_ok=True)
            for p in src.iterdir():
                if p.is_file():
                    shutil.copyfile(p, dst / p.name)
        for n in ROOT_KEEP:
            f = root / n
            if f.is_file():
                shutil.copyfile(f, base / n)
        ca = root / 'vs010-custom/sourcebuild/tools/check-all.sh'
        shutil.copyfile(ca, base / 'vs010-custom/sourcebuild/tools/check-all.sh')

        # ① docs 顶层注回散件
        (base / 'vs010-custom/docs/r29.65cz-新修复对账单.md').write_text('# 散件\n', 'utf-8')
        b = check(base)
        out.append(('docs 顶层注回散件', any('docs 顶层又堆散件' in x for x in b)))
        (base / 'vs010-custom/docs/r29.65cz-新修复对账单.md').unlink()
        # ①b 非法 md 软链试图绕过根目录白名单
        ev = base / 'r29.65cc-伪装核验报告.md'
        (base / 'vs010-custom/docs/核验汇总.md').is_file() and ev.symlink_to('vs010-custom/docs/核验汇总.md')
        b = check(base)
        out.append(('非法 md 软链绕过白名单', any('非法 md 软链' in x for x in b)))
        ev.unlink(missing_ok=True)
        # ② 按轮次新建清单
        (base / 'vs010-custom/docs/r29.65cb-配置优化清单.md').write_text('# 轮次清单\n', 'utf-8')
        b = check(base)
        out.append(('按轮次新建清单', any('禁止按轮次新建' in x or 'docs 顶层又堆散件' in x for x in b)))
        (base / 'vs010-custom/docs/r29.65cb-配置优化清单.md').unlink()
        # ②b 注回编译缓存
        pc = base / 'vs010-custom/sourcebuild/tools/__pycache__/probe.cpython-312.pyc'
        pc.parent.mkdir(parents=True, exist_ok=True)
        pc.write_bytes(b'pyc')
        b = check(base)
        out.append(('注回编译缓存', any('编译缓存' in x for x in b)))
        pc.unlink(); pc.parent.rmdir()
        # ②c 首页抹掉实机验证标注
        q = base / 'README.md'
        t = q.read_text('utf-8').replace('3000D-CI 无实机可测', '3000D-CI 已实机验证')
        q.write_text(t, 'utf-8')
        b = check(base)
        out.append(('首页缺实机验证标注', any('首页缺实机验证状态' in x for x in b)))
        q.write_text(root.joinpath('README.md').read_text('utf-8'), 'utf-8')
        # ③ 归档缺件
        victim = next(iter(sorted((base / 'vs010-custom/docs/archive/r29.65bi-ca').glob('*.md'))))
        victim.unlink()
        b = check(base)
        out.append(('归档缺件', any('应 27 份' in x for x in b)))
        shutil.copyfile(root / 'vs010-custom/docs/archive/r29.65bi-ca' / victim.name, victim)
        # ④ 索引 sha 被改坏
        q = base / 'vs010-custom/VS010-5.4-修复日志.md'
        t = q.read_text('utf-8')
        first = hashlib.sha256(next(iter(sorted((root / 'vs010-custom/docs/archive/r29.65bi-ca').glob('*.md')))).read_bytes()).hexdigest()[:12]
        q.write_text(t.replace('`' + first + '`', '`000000000000`', 1), 'utf-8')
        b = check(base)
        out.append(('索引 sha 被改', any('索引缺/不符 sha' in x for x in b)))
    return out


def main():
    bad = check(R)
    print('DOC-HYGIENE: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    for x in bad:
        print('  🔴', x)
    if not bad:
        neg = negative(R)
        for name, ok in neg:
            if not ok:
                bad.append('负例未拦住：' + name)
            print('  负例 %-18s → %s' % (name, '已拦 ✅' if ok else '未拦 🔴'))
        print('  唯一活清单 1 份 / docs 顶层 %d 份 / 归档 %s / 根目录 16 份 OK'
              % (len(TOP_KEEP), ', '.join('%s=%d' % (k, v) for k, v in ARCHIVES.items())))
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    sys.exit(main())
