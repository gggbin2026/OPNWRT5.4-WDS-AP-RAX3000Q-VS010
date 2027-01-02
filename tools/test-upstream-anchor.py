#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R429 · 上游更新归属与锚点护栏（零联网、零改仓、常驻无关）。

背景（线上逐行实证，2026-12-30）：
  · 本仓 fork 自 FlyFish-go/H3C-RT3000-Product-R1（GitHub 网页 parentRepo 实证），
    main HEAD = ec46e0e179bc（2026-11-13），tag r14^{} 同 sha → **与本仓 REPO_REF 完全一致，零新提交**。
  · 该上游 gh-pages 分支 2026-12-05 有 2 次更新（EasyTier 2.6.4 / ua3f 3.7.0 /
    UAmask 0.4.3 / h3c-campus），是 **运行期 opkg 插件源站内容**，不是源码树；
    本仓 B06 只保留 4 个官方 feed、不接 extra 源，故不适用（不升 PIN、不并入包）。
  · 6.18 仓的 fork 上游 FlyFish-go/H3C-Magic-NSS@h3c-magic 在 12-21~12-27 确实大更新
    （Merge OpenWrt main 12-21 / Merge kuncy7 openwrt-nss-edma through 10dc2e86d3 /
      pre.9 feeds / uclient 长头补丁上游化 / nat46 MAP-T / ipq-wifi 校准等），
    属对方仓，只给意见、本仓零越界。

本桩钉死「上游更新不会悄悄改变本仓编译」的契约：
  ① env 锚：REPO_URL / BRANCH / REF / FALLBACK_* 一字不改（锁 PIN）；
  ② B04 语义：clone --depth 1 → HEAD≠REF 时 fetch REF + checkout FETCH_HEAD →
     upstream-first.py --check 预检 → 仅在预检失败时回退 kkstone → 打印真实 source-commit；
  ③ 不接 extra 源：feeds 步仍是 4 个官方 feed，workflow/三份 .config 不含 gh-pages 新包名；
  ④ upstream-first.py 的编译框架硬检查 / 8 条同线修复 / --dedup 口径不退；
  ⑤ 文档与交付清单留 R429 章节（防「上游更新了要不要跟」反复扯皮）。

离线负例：改 PIN / 删 checkout 判据 / 接 extra 源 / .config 混入 gh-pages 新包，均判红。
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
        print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)
def read(p): return docview(p)

YML = ROOT/'.github/workflows/build.yml'
PIN = 'ec46e0e179bc1f8577c77cf311365f46aabe810f'
FALLBACK_PIN = 'e1ea5628d486979252a5dd7e507f335381b3ed59'
# 上游 gh-pages 12-05 两次 extra 更新引入的运行期包名（不进本仓编译期 .config）
GH_PAGES_EXTRA = ('easytier', 'ua3f', 'uamask', 'h3c-campus', 'sing-box')
CONFIGS = ('config/.config.vs010','config/.config.rax3000q','config/.config.3000d-ci')

def check_repo(root=ROOT):
    w = read(root/YML.relative_to(ROOT)) if root == ROOT else read(root/'.github/workflows/build.yml')
    # ① env 锚
    ck('REPO_URL: https://github.com/FlyFish-go/H3C-RT3000-Product-R1' in w,
       'R429 直系上游 URL 锚（fork parentRepo 实证）')
    ck('REPO_BRANCH: main' in w, 'R429 上游分支锚 main')
    ck('REPO_REF: '+PIN in w, 'R429 上游 PIN 锚 ec46e0e（= main HEAD / tag r14^{}）')
    ck('FALLBACK_URL: https://github.com/kkstone/immortalwrt-ipq50xx' in w and
       'FALLBACK_BRANCH: openwrt-21.02' in w and 'FALLBACK_REF: '+FALLBACK_PIN in w,
       'R429 回退基线锚不动（仅预检失败才切树）')
    ck('ZTJM_REPO: https://github.com/gggbin2026/AP-WDS-ZTJM' in w, 'R429 主题仓地址锚不动')
    ck(re.search(r'^  TZ: Asia/Shanghai', w, re.M) is not None, 'R429 北京时间锚不动')
    # ② B04 顺序语义（锁 PIN，不因上游 main 移动而自动跟随）
    ck('git clone --depth 1 "$REPO_URL" -b "$REPO_BRANCH" openwrt' in w,
       'B04 先按分支浅克隆上游')
    ck('if [ "$(git rev-parse HEAD)" != "$REPO_REF" ]; then' in w and
       'git fetch --depth 1 origin "$REPO_REF"' in w and 'git checkout -q FETCH_HEAD' in w,
       'B04 HEAD≠PIN 时取回 PIN 并 checkout（上游更新不会自动进编译）')
    ck('tools/upstream-first.py" --check .' in w and '预检不通过 → 回退 kkstone 基线' in w,
       'B04 上游预检 + 仅预检失败才回退 kkstone')
    ck('git rev-parse HEAD | tee "$GITHUB_WORKSPACE/source-commit.txt"' in w,
       'B04 打印真实 source-commit 留痕')
    ck('tools/strip-upstream-basefiles.py" --apply' in w, 'B05 上游 base-files 净化仍在（R248/R261 链）')
    # ③ 不接 extra 插件源 / 不混入 gh-pages 新包
    ck('仅保留 4 个官方 feed' in w and 'len(keep)==4' in w,
       'B06 仅 4 个官方 feed（不接上游 gh-pages extra 源）')
    ck(not re.search(r'(distfeeds|gh-pages|extra[-_]packages|/packages/.*\.ipk)', w, re.I),
       'workflow 不含 extra 插件源 URL')
    for c in CONFIGS:
        s = read(root/c)
        bad = [p for p in GH_PAGES_EXTRA if re.search(r'CONFIG_PACKAGE_[\w-]*'+re.escape(p)+r'[\w-]*=y', s, re.I)]
        ck(not bad, '%s 不含 gh-pages extra 运行期包（%s）' % (c, ','.join(GH_PAGES_EXTRA)), ','.join(bad))
    # ④ upstream-first 口径
    u = read(root/'tools/upstream-first.py')
    ck('KERNEL_PATCHVER:=5.4' in u and 'd5fcb18e5420670c8734c6a659873e73adab6dac' in u,
       'upstream-first 编译框架硬检查（5.4 / 内核锚）不退')
    ck(u.count("'target/linux/ipq50xx/patches") >= 1 and 'UPSTREAM_FIXES' in u and
       u.count('.patch') >= 8,
       'upstream-first r14 同线 8 条修复清单在位')
    ck('--dedup' in u and 'sourcebuild/patches' in u, 'upstream-first --dedup 口径不退')
    ck('缺项 exit 1（由 workflow 自动回退' in u, 'upstream-first --check 永不直接判红（只切树）')
    # ⑤ 文档与清单
    for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
        ck('## 🟢 R429' in read(root/d), '%s 有 R429 上游更新归属章节' % d)
    ck('## 二十四、R429' in read(root/'交付/最新配置清单与日志.md'), '交付清单 §二十四 上游核验与意见')
    if root == ROOT:  # 仓内源核验专属；负例临时树无需重复这两条
        ck('test-upstream-anchor.py' in read(root/'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
        ck('tools/test-upstream-anchor.py' in read(root/'CHECKSUMS.sha256'), '本桩纳入 CHECKSUMS 核心清单')

def check_negative():
    global QUIET
    QUIET = True
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        (b/'.github/workflows').mkdir(parents=True)
        (b/'config').mkdir(); (b/'tools').mkdir(); (b/'交付').mkdir()
        for c in CONFIGS: shutil.copyfile(ROOT/c, b/c)
        for t in ('upstream-first.py','verify-full-repo.py'):
            shutil.copyfile(ROOT/'tools'/t, b/'tools'/t)
        shutil.copyfile(ROOT/'CHECKSUMS.sha256', b/'CHECKSUMS.sha256')
        for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
            (b/d).write_text('## 🟢 R429\n','utf8')
        (b/'交付/最新配置清单与日志.md').write_text('## 二十四、R429\n','utf8')
        src = read(YML)
        cases = [
            ('改 PIN', src.replace('REPO_REF: '+PIN, 'REPO_REF: '+'a'*40)),
            ('删 checkout 判据', src.replace('git checkout -q FETCH_HEAD', '# no checkout')),
            ('接 extra 源', src.replace('len(keep)==4', 'len(keep)==5')),
        ]
        for name, txt in cases:
            (b/'.github/workflows/build.yml').write_text(txt,'utf8')
            before, t0 = len(fail), total
            check_repo(b)
            red = len(fail) > before
            globals()['fail'] = fail[:before]; globals()['total'] = t0
            QUIET = False
            ck(red, '负例判红：'+name)
            QUIET = True
        # .config 混入 gh-pages 新包
        (b/'.github/workflows/build.yml').write_text(src,'utf8')
        (b/'config/.config.vs010').write_text(
            read(b/'config/.config.vs010')+'\nCONFIG_PACKAGE_luci-app-easytier=y\n','utf8')
        before, t0 = len(fail), total
        check_repo(b)
        red = len(fail) > before
        globals()['fail'] = fail[:before]; globals()['total'] = t0
        QUIET = False
        ck(red, '负例判红：.config 混入 gh-pages extra 包')
    QUIET = False

def main():
    print('--- R429 上游更新归属与锚点护栏（零联网）---', flush=True)
    check_repo(); check_negative()
    print('[upstream-anchor] 本仓 PIN 已是直系上游 main HEAD；gh-pages 插件源不适用；'
          '6.18 侧更新属对方仓，只给意见。', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0
if __name__ == '__main__': sys.exit(main())
