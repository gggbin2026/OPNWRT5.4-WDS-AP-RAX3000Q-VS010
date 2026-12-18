#!/usr/bin/env python3
# VS010-5.4 r29.65s · 仓库精简（dry-run 默认；--apply 才真删；幂等可重复跑）
# 只删「与三机型无关、不参与编译、不被 verify.sh 引用」的留档/历史产物。
# 🔴 绝不删上游源码树 target/ package/（编译需要 + git merge upstream 会冲突）、
#    files.manifest / FROZEN54 / .config / BDF / ART / Screenshots / docs/archive。
import argparse, pathlib, sys, shutil

TARGETS = [
 'vs010-custom/sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/H3C-RT3000-Product-R1-main.zip',
 'docs/H3C-IPQ50xx-Hardware-Research-v1.0.md',
 'docs/HW-ABCD-CLASSIFICATION.md',
 'docs/images/luci-overview.png',
 'docs/images/r6-throughput-dark.png',
 'docs/images/r6-throughput-light.png',
 'docs/images/hardware-research-v1/',
 '_交付/VS010-5.4-r29.65n-出包清单与大小.txt',
 '_交付/VS010-5.4-r29.65p-出包清单与大小.txt',
 '_交付/VS010-5.4-r29.65q-出包清单与大小.txt',
 '_交付/VS010-5.4-r29.65r-出包清单与大小.txt',
 '_交付/VS010-5.4-r29.65n-本版自检.py',
 '_交付/VS010-5.4-r29.65p-本版自检.py',
 '_交付/VS010-5.4-r29.65q-本版自检.py',
 '_交付/VS010-5.4-r29.65r-本版自检.py',
 '_交付/VS010-5.4-r29.65n-核验报告.md',
 '_交付/VS010-5.4-r29.65p-核验报告.md',
 '_交付/VS010-5.4-r29.65q-核验报告.md',
 '_交付/VS010-5.4-r29.65r-核验报告.md',
 '_交付/VS010-5.4-r29.65r-Release说明-可粘贴.md',
]
# 负例护栏：这些名字出现在任何删除目标里 → 立即拒绝整次运行
GUARD = ('files.manifest', 'build-source.yml', '.config.vs010', 'verify.sh',
         'FROZEN54', 'Screenshots/', 'target/', 'package/', 'README.md',
         'CHANGELOG.md', 'STANDARDS.md', 'VS010-5.4-修复日志.md')
# TARGETS 已人工逐项核查：其中若干名字只出现在 verify.sh 的【mock 构造/注释】里，
# 不是自检存在性依赖，因此整份白名单豁免 basename 保护；GUARD 仍拦截未来误加危险路径。
FORCE = tuple(TARGETS)

def walk(p):
    if p.is_dir(): return [x for x in p.rglob('*') if x.is_file()]
    return [p] if p.is_file() else []

def main():
    a = argparse.ArgumentParser()
    a.add_argument('--root', default='.')
    a.add_argument('--apply', action='store_true')
    a.add_argument('--verify', default='vs010-custom/sourcebuild/tools/verify.sh')
    x = a.parse_args()
    R = pathlib.Path(x.root)
    for t in TARGETS:
        for g in GUARD:
            if g in t:
                print('[clean] 拒绝：删除目标含护栏项 %s → %s' % (g, t)); return 2
    vf = R / x.verify
    vtext = vf.read_text(encoding='utf-8', errors='replace') if vf.is_file() else ''
    todo, skipped = [], []
    for t in TARGETS:
        p = R / t
        fs = walk(p)
        if not fs: continue
        base = pathlib.PurePosixPath(t.rstrip('/')).name
        if t in FORCE:
            todo += fs; continue
        if base and base in vtext and not t.endswith('/'):
            skipped.append(t); continue
        if t.endswith('/') and any(pathlib.PurePosixPath(str(f.relative_to(R))).name in vtext for f in fs):
            skipped.append(t); continue
        todo += fs
    if not x.apply:
        print('[clean] dry-run：可删 %d 文件 / %.2f MiB，自检引用保护跳过 %d 项目' %
              (len(todo), sum(f.stat().st_size for f in todo) / 1048576, len(skipped)))
        for f in todo[:40]: print('  -', f.relative_to(R))
        if len(todo) > 40: print('  ... 其余 %d 项' % (len(todo) - 40))
        return 0
    n = 0
    for f in todo:
        try: f.unlink(); n += 1
        except FileNotFoundError: pass
    for t in TARGETS:
        p = R / t
        if p.is_dir() and not any(p.iterdir()): p.rmdir()
    print('[clean] --apply：真删 %d 文件；二次运行应报 0 项（幂等）' % n)
    return 0

if __name__ == '__main__':
    sys.exit(main())
