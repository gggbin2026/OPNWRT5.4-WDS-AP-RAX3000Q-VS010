#!/usr/bin/env python3
# VS010-5.4 r29.65s · 每次修复/编译前先和直系上游比对（零依赖、绝不阻断编译）
# 规则：只从 FlyFish-go/H3C-RT3000-Product-R1(main) 拉；白名单内修复列入"待接入"，
#       板级/DTS/BDF/config/base-files 一律只报告不自动接入（保护 FROZEN54 冻结项）。
import argparse, json, pathlib, subprocess, sys, re

SAFE = re.compile(r'^(target/linux/ipq50xx/patches[^/]*/|'
                  r'package/kernel/mac80211/patches/|'
                  r'package/firmware/(ipq-wifi|ath11k-firmware)/.*\.patch$)')
FROZEN = re.compile(r'(^|/)(ipq5000-.*\.dts|board-.*\.inc|files\.manifest|\.config|'
                    r'base-files/|uci-defaults/|11-ath11k-caldata|board-.*\.(ipq5018|qcn6122))')

def sh(*a):
    try:
        r = subprocess.run(a, capture_output=True, text=True, timeout=90)
        return r.returncode, r.stdout.strip(), r.stderr.strip()
    except Exception as e:
        return 1, '', str(e)

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--upstream', default='https://github.com/FlyFish-go/H3C-RT3000-Product-R1.git')
    p.add_argument('--locked', required=True)
    p.add_argument('--branch', default='main')
    p.add_argument('--out', required=True)
    p.add_argument('--report', required=True)
    p.add_argument('--offline-diff', default='')   # 真跑自检用：直接给 diff 文件清单
    a = p.parse_args()
    rc, head, err = sh('git', 'ls-remote', a.upstream, 'refs/heads/' + a.branch)
    if rc != 0 or not head:
        head = ''
        summary = '⚠️ 上游比对未能连接（%s），本次按锁定 commit 编译，不影响固件' % (err[:60] or 'network')
        changed = []
    else:
        head = head.split()[0]
        if head == a.locked or head.startswith(a.locked):
            summary = '✅ 上游 HEAD 与锁定 commit 一致，**0 条新提交**；本次无需接入新修复'
            changed = []
        else:
            if a.offline_diff:
                changed = [x for x in pathlib.Path(a.offline_diff).read_text().splitlines() if x.strip()]
            else:
                rc2, _, _ = sh('git', 'fetch', '--depth=200', a.upstream, a.branch)
                rc3, diff, _ = sh('git', 'diff', '--name-only', a.locked + '..FETCH_HEAD')
                changed = diff.splitlines() if rc3 == 0 else []
            safe = [x for x in changed if SAFE.search(x)]
            frozen = [x for x in changed if FROZEN.search(x)]
            other = [x for x in changed if x not in safe and x not in frozen]
            summary = ('🔎 上游 HEAD `%s` 比锁定 `%s` 新：%d 个变更文件 / '
                       '%d 项内核·驱动修复待接入 / %d 项板级改动仅报告 / %d 项其它'
                       % (head[:8], a.locked[:8], len(changed), len(safe), len(frozen), len(other)))
    rep = ['# VS010-5.4 · 编译前上游比对报告', '',
           '- 上游：`%s`（`%s`）' % (a.upstream, a.branch),
           '- 本仓库锁定：`%s`' % a.locked,
           '- 上游 HEAD：`%s`' % (head[:12] or '未取得'),
           '- **结论**：' + summary, '',
           '## 接入规则（以后每次修复/编译前都按这个走）', '',
           '1. ✅ **白名单**（`target/linux/ipq50xx/patches-*`、`mac80211/patches`、固件 patch）：'
           '转成 `.patch` 放进 `vs010-custom/sourcebuild/patches/`，下一轮出包接入。',
           '2. 🔴 **板级 / DTS / BDF / `.config` / base-files / uci-defaults**：'
           '**只报告不自动接入**，必须人工核对 FROZEN54 冻结表后再单独出包。',
           '3. 🔴 **绝不**从 6.x / 25.12 / 第三方仓库 cp 板级文件或整份 DTS。',
           '4. 比对失败 / 网络不通：**容错跳过**，按锁定 commit 继续编译，绝不判红。', '']
    if changed:
        rep += ['## 本次差异分类', '']
        for title, group in [('可接入（内核/驱动修复）', safe),
                             ('仅报告（板级冻结项）', frozen),
                             ('其它（人工判定）', other)]:
            rep += ['### ' + title + '（%d）' % len(group), '']
            rep += ['- `' + x + '`' for x in group] or ['- 无']
            rep += ['']
    else:
        rep += ['## 本次差异', '', '- 无（上游与锁定 commit 一致，或未取得差异）', '']
    pathlib.Path(a.report).write_text('\n'.join(rep) + '\n', encoding='utf-8')
    # ★ r29.65aj · run #9 两个 error 的根因：
    #   旧代码写【无末尾换行】的 summary；meta 用 cat 把它并进 GITHUB_OUTPUT 的
    #   heredoc 多行 output 时，结束分隔符 VS010_UP_EOF 会与摘要粘在同一行 →
    #   runner 报 'Invalid value. Matching delimiter not found VS010_UP_EOF'
    #   + 'Unable to process file command output successfully'，meta outputs 全失效、
    #   6 个 build job 0/6 不启动。补末尾换行是最底层双保险。
    pathlib.Path(a.out).write_text(summary.rstrip('\n') + '\n', encoding='utf-8')
    print('[upstream] ' + summary)
    return 0

if __name__ == '__main__':
    sys.exit(main())
