#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R84 · 文件级上游同步（不用 git merge，零冲突）。

从上游 tarball / 目录读取全部文件，按黑名单跳过「我们的定制」，其余一律
以上游为准：新增就建、不同就覆盖。**只增/改，绝不删**——这样 nwrt/ 定制层、
被精简掉的其它平台目录、我们删掉的上游 workflow 都不会被带回来。

用法：
  python3 sync-files.py --upstream <tarball|dir> --tree <repo-or-build-tree> [--report <file>]
"""
import argparse, pathlib, sys, tarfile, shutil, time

NL = chr(10)
ap = argparse.ArgumentParser()
ap.add_argument('--upstream', required=True)
ap.add_argument('--tree', required=True)
ap.add_argument('--report', default='')
a = ap.parse_args()
T0 = time.time()
tree = pathlib.Path(a.tree).resolve()
if not tree.is_dir():
    sys.exit('::error::[sync-files] 目标树不存在：%s' % tree)

# ── 黑名单：上游永不覆盖 ──────────────────────────────────────────────
STATIC = (
    '.github/workflows/', '.github/ISSUE_TEMPLATE/', '.github/dependabot.yml',
    '.devcontainer/', '.vscode/', 'nwrt/',
    'README.md', 'README.wds-ap.md', 'README.upstream.md', 'README.ipq50xx.md',
    'SECURITY.md', 'UPSTREAM-SYNC.md', 'CHECKSUMS.sha256', 'BSDmakefile',
)
KEEP_TARGET = {'qualcommax', 'generic', 'feeds'}


def is_ours(rel):
    if any(rel == s or rel.startswith(s) for s in STATIC):
        return True
    # 精简掉的其它平台：上游带了也不写回来
    if rel.startswith('target/linux/'):
        parts = rel.split('/')
        if len(parts) >= 3 and parts[2] not in KEEP_TARGET:
            return True
    return False


# ── 读上游文件集合 ────────────────────────────────────────────────────
up = pathlib.Path(a.upstream)
files = {}
if up.is_file() and up.suffix in ('.gz', '.tgz', '.tar'):
    tf = tarfile.open(up)
    for m in tf.getmembers():
        if not m.isfile():
            continue
        name = m.name.split('/', 1)[1] if '/' in m.name else m.name
        files[name] = tf.extractfile(m).read()
elif up.is_dir():
    for p in up.rglob('*'):
        if p.is_file():
            files[str(p.relative_to(up))] = p.read_bytes()
else:
    sys.exit('::error::[sync-files] --upstream 不是 tarball 也不是目录')

added = changed = same = skipped = 0
for rel in sorted(files):
    if is_ours(rel):
        skipped += 1
        continue
    dst = tree / rel
    data = files[rel]
    if not dst.is_file():
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(data)
        added += 1
    elif dst.read_bytes() != data:
        dst.write_bytes(data)
        changed += 1
    else:
        same += 1

msg = ('[sync-files] 上游文件 %d ｜ 新增 %d ｜ 更新 %d ｜ 已一致 %d ｜ '
       '跳过定制/精简 %d ｜ %.1fs' % (len(files), added, changed, same, skipped, time.time() - T0))
print(msg, flush=True)
if changed or added:
    print('::notice::R84 上游修复已吸收：新增 %d / 更新 %d 个文件（本次编译生效）' % (added, changed), flush=True)
if a.report:
    pathlib.Path(a.report).write_text(msg + NL, encoding='utf-8')
