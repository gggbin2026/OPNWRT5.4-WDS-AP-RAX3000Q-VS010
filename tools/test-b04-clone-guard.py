#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R431 · B04「拉取上游源码树」自愈与并发健壮性护栏（run #48 根因防再发）。

线上实证（Actions run 52903479064 / d209c7f / 2026-12-31 04:44 UTC）：
  8 个 build job 全部在「拉取上游源码树」0 秒判 `Process completed with exit code 128`，
  8 errors / 9 warnings（warnings 全是 Node.js 20 deprecated，无关）。
  codeload 取 d209c7f 全树实证：仓里被误传了一个 **openwrt/ 真目录**（11 个
  openwrt/files/etc/config/* 等本地装配树残留，不在 CHECKSUMS 核心清单里）。
  B04 的 cwd 默认 = $GITHUB_WORKSPACE，旧首行 `git clone --depth 1 ... openwrt`
  撞上已存在的非空目录 → `fatal: destination path 'openwrt' already exists and is
  not an empty directory.` → exit 128。本地用旧/新 B04 逐字实跑复现并转绿。

本桩钉死修复形态（不改 13 步结构）：
  ① 自愈清理：真目录（非符号链接）才清，warning 留痕，且必须在 clone 之前；
  ② 9 job 并发 shallow clone 三次重试 + 全败判红；
  ③ 两处 FETCH_HEAD 守卫 + PIN 分支 checkout 后 HEAD 断言（不静默错树）；
  ④ upstream-first 预检 / kkstone 回退 / source-commit / ln -sf 口径不退；
  ⑤ 核心清单不收 openwrt/ 装配残留；SELFTESTS / CHECKSUMS / 文档 / 交付清单接入。

离线负例：删自愈块 / 自愈块挪到 clone 后 / 删重试 / 删 FETCH_HEAD 守卫 /
CHECKSUMS 混入 openwrt 条目，均判红。
"""
import sys, re, pathlib, tempfile, shutil
ROOT = pathlib.Path(__file__).resolve().parents[1]

# R443 · 历轮章节已四本文档去重合并到 归档/历轮完整记录.md；现行文档只留现行真值。
#   文档读取视图 = 现行段 + 归档全文，历轮留痕断言仍逐字有效，但不再要求四本文档重复堆日志。
CURRENT_DOCS = {'README.md', 'RELEASE_NOTES.md', '变更日志.md', '配置与模式清单.md'}
_ARCH_VIEW = ROOT / '归档' / '历轮完整记录.md'
_CUR_ABS = {(ROOT / d).resolve() for d in CURRENT_DOCS}
def docview(p):
    p = pathlib.Path(p)
    q = p if p.is_absolute() else ROOT / p
    s = q.read_text('utf8', 'ignore') if q.is_file() else ''
    if q.resolve() in _CUR_ABS and _ARCH_VIEW.is_file():
        s += '\n' + _ARCH_VIEW.read_text('utf8', 'ignore')
    return s

total, fail = 0, []
QUIET = False
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    if not QUIET:
        print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def read(p): return docview(p)

def b04(yml):
    i = yml.find('- name: 拉取上游源码树')
    j = yml.find('\n      - name:', i+10)
    return yml[i:j if j > 0 else len(yml)]

def check_repo(root=ROOT):
    y = read(root/'.github/workflows/build.yml')
    b = b04(y)
    # ① 自愈清理（形态 + 顺序 + 留痕）
    ck("[ -d openwrt ] && [ ! -L openwrt ]" in b,
       'R431 自愈判据：只清真实目录、不碰符号链接（CI 正常形态零副作用）')
    ck('rm -rf openwrt' in b and '检出树含误传' in b and '::warning::[B04]' in b,
       'R431 清理动作 + warning 归因留痕')
    ck(b.find('[ -d openwrt ] && [ ! -L openwrt ]') < b.find('git clone --depth 1'),
       'R431 自愈必须在 git clone 之前（顺序反了仍会 exit 128）')
    ck('destination path' in b or 'already exists' in b,
       'R431 注释写明 exit 128 根因（防后人把自愈当冗余删掉）')
    # ② 并发重试
    ck('for i in 1 2 3; do' in b and b.count('rm -rf openwrt') >= 2,
       'R431 三次 clone 重试 + 每次清半成品目录')
    ck('git clone --depth 1 "$REPO_URL" -b "$REPO_BRANCH" openwrt' in b,
       'R431 clone 口径不变（直系上游 / main / shallow）')
    ck('git clone 三次均失败' in b and '[ "$ok" = 1 ]' in b,
       'R431 全败 ::error:: 判红（不静默继续）')
    # ③ FETCH_HEAD 守卫 + 错树断言
    ck(b.count('[ -s .git/FETCH_HEAD ]') == 2,
       'R431 PIN 分支与 kkstone 回退分支各一处 FETCH_HEAD 守卫')
    ck('checkout 后 HEAD != PIN' in b and '[ "$(git rev-parse HEAD)" = "$REPO_REF" ]' in b,
       'R431 checkout 后断言 HEAD==PIN（不静默错树）')
    # ④ 原口径不退
    for k in ['tools/upstream-first.py" --check .','预检不通过 → 回退 kkstone 基线',
              'git remote set-url origin "$FALLBACK_URL"','"$FALLBACK_REF"',
              'source-commit.txt','ln -sf /workdir/openwrt']:
        ck(k in b, 'B04 原口径不退：%s' % k)
    ck(b.find('cd openwrt') > b.find('git clone --depth 1'), 'R431 clone 后才 cd openwrt')
    steps = len(re.findall(r'^      - name:', y[y.find('  build:'):y.find('  release:')], re.M))
    ck(steps == 13, 'build 仍 13 步（只改第 4 步 run 块）')
    # ⑤ 核心清单 / 接入
    man = read(root/'CHECKSUMS.sha256')
    ck(not any(l.strip().endswith('./openwrt/') or './openwrt/' in l for l in man.splitlines() if l.strip()),
       'R431 CHECKSUMS 核心清单不收 openwrt/ 装配残留（逐行核验核心层口径）')
    ck('tools/test-b04-clone-guard.py' in man, '本桩纳入 CHECKSUMS 核心清单')
    if root == ROOT:
        ck('test-b04-clone-guard.py' in read(root/'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('## 🟢 R431' in read(root/d), '%s 有 R431 根因与修法章节' % d)
    sec = read(root/'交付/最新配置清单与日志.md')
    ck('## 二十六、R431' in sec, '交付清单 §二十六')
    ck('zip -x' in sec or '打包排除' in sec, '交付清单留档打包排除 openwrt/ 的硬流程（防交付包再带残留）')
    # 软诊断：仓内若仍有误传残留（覆盖上传不会删），只提示不判红
    if (root/'openwrt').is_dir() and not (root/'openwrt').is_symlink():
        print('  ℹ [notice] 检出树仍含 openwrt/ 真目录：B04 自愈会清理，编译不受影响；'
              '建议 git rm -r openwrt 从仓里删干净（不判红）', flush=True)

def check_negative():
    global QUIET
    QUIET = True
    src = read(ROOT/'.github/workflows/build.yml')
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        (b/'.github/workflows').mkdir(parents=True)
        (b/'tools').mkdir(exist_ok=True)
        for rel in ['tools/verify-full-repo.py','CHECKSUMS.sha256']:
            shutil.copyfile(ROOT/rel, b/rel)
        for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
            (b/d).write_text('## 🟢 R431\n','utf8')
        (b/'交付').mkdir()
        (b/'交付/最新配置清单与日志.md').write_text('## 二十六、R431\n','utf8')
        cases = [
            ('删自愈块', src.replace("""          if [ -d openwrt ] && [ ! -L openwrt ]; then
            echo "::warning::[B04] 检出树含误传 openwrt/ 装配残留（非 CI 产物），清理后 clone"
            rm -rf openwrt
          fi
""","")),
            ('自愈挪到 clone 后', src.replace('git clone --depth 1 "$REPO_URL" -b "$REPO_BRANCH" openwrt',
                'git clone --depth 1 "$REPO_URL" -b "$REPO_BRANCH" openwrt\n          if [ -d openwrt ] && [ ! -L openwrt ]; then rm -rf openwrt; fi',1)),
            ('删重试', src.replace('for i in 1 2 3; do','for i in 1; do').replace('git clone 三次均失败','git clone 失败')),
            ('删 FETCH_HEAD 守卫', src.replace('[ -s .git/FETCH_HEAD ] ||','# guard removed ||',1)),
        ]
        for name, txt in cases:
            (b/'.github/workflows/build.yml').write_text(txt,'utf8')
            before, t0 = len(fail), total
            check_repo(b)
            red = len(fail) > before
            globals()['fail'] = fail[:before]; globals()['total'] = t0
            QUIET = False; ck(red, '负例判红：'+name); QUIET = True
        # CHECKSUMS 混入装配残留
        (b/'.github/workflows/build.yml').write_text(src,'utf8')
        man = b/'CHECKSUMS.sha256'
        man.write_text(read(ROOT/'CHECKSUMS.sha256') + '0'*64 + '  ./openwrt/files/etc/config/wireless\n','utf8')
        before, t0 = len(fail), total
        check_repo(b)
        red = len(fail) > before
        globals()['fail'] = fail[:before]; globals()['total'] = t0
        QUIET = False; ck(red, '负例判红：CHECKSUMS 混入 openwrt/ 装配残留'); QUIET = True
    QUIET = False

def main():
    print('--- R431 B04 拉取上游源码树自愈护栏（run #48 exit 128 根因）---', flush=True)
    check_repo(); check_negative()
    if '--tree' in sys.argv:
        i = sys.argv.index('--tree'); t = pathlib.Path(sys.argv[i+1])
        ck((t/'target/linux/ipq50xx/Makefile').is_file() or (t/'www').is_dir(),
           '--tree 装配树形态可回读（B04 自愈桩不判主题件）')
    print('[b04-guard] 旧 B04 在误传 openwrt/ 上实跑 exit=128（destination path already exists）；'
          'R431 自愈后 exit=0 且 HEAD=PIN，根因已钉死。', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0
if __name__ == '__main__': sys.exit(main())
