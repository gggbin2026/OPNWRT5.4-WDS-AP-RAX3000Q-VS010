#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R437 · 更新日志分层：主仓/下载页只显示最近两次，完整历史单独随 Release 包发布。

用法（CI release 步）：
  python3 tools/roll-update-log.py --updates 交付/更新速览.md \
      --history 变更日志.md --out release/完整更新历史.md
无参数：仓内形态核验 + 临时树自桩（零联网、零改仓、零常驻），打印 RESULT: PASS。

口径：
  ① 数据源 = 交付/更新速览.md，必须恰好「本次更新」「上一次更新」两段，
     每段 1~4 条、每条一行且 <=120 字（言简意赅硬约束，超了判红）；
  ② 输出 = 变更日志.md 全文（历轮完整归档）+ 本包追加的「本次更新」条目；
     不改写仓内任何文件，只产出 release/ 下随包发布的单独文件；
  ③ 每次编译成功都重新生成一次 → Release 包里的完整历史永远是最新的。
"""
import argparse, pathlib, re, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
SECT = re.compile(r'^## (本次更新|上一次更新)(（[^）]*）)?\s*$')


def parse_updates(text):
    """返回 [(标签, 日期尾串, [条目...]), ...]；形态不符直接抛错（不静默装）。"""
    secs, cur = [], None
    for line in text.splitlines():
        m = SECT.match(line.strip())
        if m:
            cur = (m.group(1), (m.group(2) or '').strip(), [])
            secs.append(cur)
        elif cur and line.startswith('- '):
            cur[2].append(line[2:].strip())
    labels = [s[0] for s in secs]
    if labels != ['本次更新', '上一次更新']:
        raise SystemExit('速览必须恰好两段：本次更新 → 上一次更新，实得 %s' % labels)
    for tag, tail, items in secs:
        if not (1 <= len(items) <= 4):
            raise SystemExit('%s 条目数 %d 不在 1~4（言简意赅硬约束）' % (tag, len(items)))
        for it in items:
            if not it or len(it) > 120:
                raise SystemExit('%s 条目超长/空（%d 字）：%s' % (tag, len(it), it[:40]))
    return secs


def render(history_text, secs):
    tag, tail, items = secs[0]
    out = [
        '# 完整更新历史（随本 Release 包发布）', '',
        '> 本文件收全部历轮日志（四本文档曾逐字重复，现合并为一份），不占主页 / 下载页版面；主页与下载页只显示 `交付/更新速览.md` 的最近两次更新。', '',
        '## 本次随包追加', '',
        '**%s%s**' % (tag, tail), '',
    ]
    out += ['- ' + x for x in items]
    out += ['', '---', '', '## 历轮完整归档（去重合并后的唯一一份，非现行口径）', '', history_text.rstrip(), '']
    return '\n'.join(out)


def selfcheck():
    total, fail = 0, []

    def ck(c, m):
        nonlocal total
        total += 1
        if not c:
            fail.append(m)
        print(('  OK   ' if c else '  FAIL ') + m, flush=True)

    p = ROOT / '交付/更新速览.md'
    ck(p.is_file(), '速览文件在位')
    secs = parse_updates(p.read_text('utf8'))
    ck(len(secs) == 2 and secs[0][0] == '本次更新' and secs[1][0] == '上一次更新', '恰好本次 + 上一次两段')
    ck(all(1 <= len(s[2]) <= 4 for s in secs), '每段 1~4 条，言简意赅')
    ck(all(len(x) <= 120 for s in secs for x in s[2]), '每条 <=120 字')
    hist = (ROOT / '归档' / '历轮完整记录.md').read_text('utf8')
    doc = render(hist, secs)
    ck('完整归档' in doc and '本次随包追加' in doc, '输出含归档全文与本次追加')
    ck(all(x in doc for x in secs[0][2]), '本次条目全部进入包内历史文件')
    # 负例：段数/条数/长度不合规必须判红
    cases = [
        ('少一段', p.read_text('utf8').split('## 上一次更新')[0]),
        ('本次超 4 条', p.read_text('utf8').replace('## 上一次更新', '- 多出来的第四条\n- 多出来的第五条\n\n## 上一次更新', 1)),
        # 动态替换「本次」段第一条，避免速览滚动后固定文案失配导致负例假绿
        ('条目超长', re.sub(r'(?m)^- .+$', '- ' + '长' * 130, p.read_text('utf8'), count=1)),
    ]
    for name, bad in cases:
        try:
            parse_updates(bad)
            ok = False
        except SystemExit:
            ok = True
        ck(ok, '负例判红：' + name)
    # 临时树实跑一次生成（不改仓）
    with tempfile.TemporaryDirectory(prefix='r437-log-') as td:
        q = pathlib.Path(td) / '完整更新历史.md'
        q.write_text(render(hist, secs), 'utf8')
        ck(q.stat().st_size > len(hist.encode('utf8')), '生成文件比归档全文大（本次条目已追加）')
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)), flush=True)
    return 1 if fail else 0


def main():
    if len(sys.argv) == 1:
        return selfcheck()
    ap = argparse.ArgumentParser()
    ap.add_argument('--updates', required=True)
    ap.add_argument('--history', required=True)
    ap.add_argument('--out', required=True)
    a = ap.parse_args()
    secs = parse_updates(pathlib.Path(a.updates).read_text('utf8'))
    hist_path = pathlib.Path(a.history)
    # R443：历轮章节已合并去重到归档，完整历史用归档全文（不再用精简后的变更日志.md）
    arch = ROOT / '归档' / '历轮完整记录.md'
    hist = (arch.read_text('utf8') if arch.is_file() else hist_path.read_text('utf8'))
    out = pathlib.Path(a.out)
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(render(hist, secs), 'utf8')
    print('[r437-log] ✅ 完整更新历史已随包更新：%s（本次 %d 条 / 上次 %d 条）'
          % (out, len(secs[0][2]), len(secs[1][2])))
    return 0


if __name__ == '__main__':
    sys.exit(main())
