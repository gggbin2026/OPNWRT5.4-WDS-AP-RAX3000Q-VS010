#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R238 · 编译条目自动清理（移植 6.18 仓 meta job 的「只留 5 条」模式）。

为什么 6.18 能自动清、5.4 之前清不了（用户点名核验）：
  · 6.18 仓 .github/workflows/build.yml 顶层 permissions: actions: write，
    第一个 job `meta`「编译时只留5条编译条目」带 continue-on-error: true，
    GH_TOKEN=${{ secrets.GITHUB_TOKEN }}（CI 自带写权限），按【仓库级 /actions/runs】
    全局统计（R205 口径：不止当前 workflow 的条目），保留最新 KEEP 条（含当前 run）。
    workflow 注释写明「参考 5.4 仓 r29.65a：清理放第一个 job（总在跑）」。
  · 5.4 干净版仓之前只有独立脚本 tools/cleanup-actions-runs.sh，
    需要用户手头有 admin PAT 才会执行 → 一直停在 dry-run，页面 19 条没变。
  → R238 把清理接进本仓 workflow 第一个 job，用 CI 自带 GITHUB_TOKEN 自动执行。

护栏：只删 status=completed 的历史条目；当前 run、任何进行中/排队中的 run、
      最新 KEEP 条一律不动；删除失败忽略（404/权限不足都算成功），永不阻断编译；
      只清 runs，不动 Release / artifacts 之外的任何资源（删 run 连带删 artifact 是
      GitHub 固有行为，旧线救援固件需先下载，见 README）。
用法：KEEP5_FIXTURE=<json> KEEP5_DRY=1 python3 tools/keep-five-runs.py  # 离线自检
"""
import json, os, sys, urllib.request

REPO = os.environ.get('GITHUB_REPOSITORY', 'gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010')
KEEP = int(os.environ.get('KEEP_RUNS', os.environ.get('KEEP', '5')) or 5)
CUR = str(os.environ.get('GITHUB_RUN_ID', '') or '')
TOKEN = os.environ.get('GH_TOKEN') or os.environ.get('GITHUB_TOKEN') or ''
FIXTURE = os.environ.get('KEEP5_FIXTURE', '')
DRY = os.environ.get('KEEP5_DRY', '') == '1'
BASE = 'https://api.github.com'
H = {'Accept': 'application/vnd.github+json', 'X-GitHub-Api-Version': '2022-11-28',
     'User-Agent': 'r238-keep-five-runs'}
if TOKEN: H['Authorization'] = 'Bearer ' + TOKEN


def api(path, method='GET'):
    req = urllib.request.Request(BASE + path, headers=H, method=method)
    with urllib.request.urlopen(req, timeout=30) as r:
        return json.loads(r.read().decode() or '{}') if r.status != 204 else {}


def all_runs():
    if FIXTURE:
        d = json.loads(open(FIXTURE, encoding='utf8').read())
        return d['workflow_runs'] if isinstance(d, dict) else d
    out, page = [], 1
    while page <= 10:
        d = api('/repos/%s/actions/runs?per_page=100&page=%d' % (REPO, page))
        rows = d.get('workflow_runs', []) if isinstance(d, dict) else []
        out += rows
        if len(rows) < 100: break
        page += 1
    return out


def main():
    if not FIXTURE and not TOKEN:
        print('[keep5] 无 GH_TOKEN/GITHUB_TOKEN，跳过（不阻断编译）'); return 0
    runs = [r for r in all_runs() if isinstance(r, dict) and r.get('id')]
    runs.sort(key=lambda r: r.get('created_at', ''), reverse=True)
    keep_ids = {str(r['id']) for r in runs[:max(0, KEEP)]}
    # 当前 run 必须留在保留集合：不在最新 KEEP 里就把它换进来（6.18 keep-five.sh 同款）
    if CUR and CUR not in keep_ids:
        keep_ids.add(CUR)
        for r in runs[:KEEP]:
            if str(r['id']) != CUR and str(r['id']) in keep_ids:
                keep_ids.discard(str(r['id'])); break
    drop = [r for r in runs if str(r['id']) not in keep_ids and str(r['id']) != CUR]
    deleted = failed = skipped = 0
    for r in drop:
        i = str(r['id'])
        if r.get('status') != 'completed':   # 进行中/排队中不删
            skipped += 1; continue
        tag = '#%s (%s)' % (r.get('run_number', '?'), i)
        if FIXTURE and DRY:
            print('[keep5] 拟删 %s %s' % (tag, r.get('created_at', ''))); deleted += 1; continue
        try:
            api('/repos/%s/actions/runs/%s' % (REPO, i), 'DELETE')
            print('[keep5] 已删 %s' % tag); deleted += 1
        except Exception as e:
            failed += 1
            print('[keep5] 删除失败忽略 %s: %s' % (tag, str(e)[:100]))
    print('[keep5] 仓库 %s · 线上 %d 条 / 保留 %d 条（含当前 run %s）/ 删除 %d / 失败忽略 %d / 进行中跳过 %d；'
          '只清编译条目，不动 Release' % (REPO, len(runs), len(keep_ids), CUR or '-', deleted, failed, skipped))
    return 0   # 清理永不阻断编译


if __name__ == '__main__':
    sys.exit(main())
