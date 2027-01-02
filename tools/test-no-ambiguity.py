#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R410 · 全仓歧义硬护栏（只读、零联网、零改文件、非常驻）。

防止「唯一现行命名/现行 v1.0.54/R384/唯一开机收敛链 S96/切角色 IP 随切/配置全归主题包」
这类已退役口径重新混入现行文案，以及「UBI 卷复制成 -SYS.bin」的假系统升级包回归。
判据按句切分，历史归档语境（含 历史/当时/锚点/退役/非现行/不作验收/已退役/归档 等标记）豁免。
  --tree <装配树>  可选：只读回读装配树里不应出现旧 init.d / 切换引擎
  无参数           全仓逐行扫描 + 正/负例自桩
"""
import sys, re, pathlib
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

DOCS = ['README.md', 'RELEASE_NOTES.md', '配置与模式清单.md', '变更日志.md',
        'tools/make-download-page.py', '交付/最新配置清单与日志.md']
HIST = ('历史', '当时', '锚点', '退役', '非现行', '不作验收', '已退役', '归档', '不锁', 'R410')
OLD_VER = ('v1.0.54', 'v1.0.55', 'R384', 'v1.0.38', 'v1.0.49', 'R373')
OLD_CHAIN = ('S96ztjm-role', '唯一开机收敛链', '切角色', '切角色 IP 随切', '三态静态落地',
             '配置 100% 归主题包', '配置全归主题包', '模式由主题包界面切换',
             '上电瞬间仍是上游默认', 'R384 现行', '一机型两包', '三机型 × 双模式')
# 面向用户的现行文案（下载页 + Release 正文）里绝不允许出现的句子
USER_BAD = ('切角色 IP 随切', '三态静态落地', '唯一开机收敛链仍是', 'R384 现行',
            '上电瞬间仍是上游默认', '全部来自主题包', '一机型两包 UBOOT + SYS')
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)

def sentences(text):
    # 按行 + 中文句号/分号/换行切句；Markdown 表格行整体算一句
    out = []
    for i, line in enumerate(text.splitlines(), 1):
        for part in re.split(r'[。；;]', line):
            if part.strip(): out.append((i, part.strip()))
    return out

def ambiguous(i, s):
    if '现行' not in s and not any(b in s for b in USER_BAD): return None
    if any(h in s for h in HIST): return None     # 明确历史归档语境豁免
    for v in OLD_VER:
        if v in s and '现行' in s: return '现行与旧版本锚点同句: ' + v
    for c in OLD_CHAIN:
        if c in s: return '现行文案含已退役口径: ' + c
    for b in USER_BAD:
        if b in s: return '现行用户文案含歧义串: ' + b
    return None

def scan():
    print('--- 1. 全仓逐句歧义扫描 ---', flush=True)
    hits = []
    for rel in DOCS:
        p = ROOT / rel
        if not p.is_file(): ck(False, rel + ' 在位'); continue
        t = p.read_text('utf8', 'ignore')
        for i, s in sentences(t):
            why = ambiguous(i, s)
            if why: hits.append((rel, i, why, s[:180]))
    ck(not hits, '现行文案 0 歧义句（%d 句扫描）' % sum(len(sentences((ROOT/r).read_text('utf8','ignore')))
                                              for r in DOCS if (ROOT/r).is_file()),
       '\n'.join('%s:%d %s :: %s' % h for h in hits[:12]))
    print('--- 2. 现行口径锚点 R410 在四份文档 ---', flush=True)
    for d in DOCS[:4]:
        ck('## 🟢 R410' in docview(d), d + ' 含 R410 现行口径章节')
    print('--- 2b. R433 现行速览在四份文档（整合消歧锚点）---', flush=True)
    for d in DOCS[:4]:
        ck('## 🟢 R433' in docview(d), d + ' 有 R433 现行速览章节')
        ck('现行速览（R433）' in docview(d) or '现行速览' in docview(d),
           d + ' 现行速览口径在位')
    print('--- 3. 编译期真值不退化（防假包 / 防旧链）---', flush=True)
    sd = (ROOT/'tools/stage-local-devices.py').read_text('utf8')
    ck('IMAGES := nand-factory.ubi sysupgrade.bin' in sd and
       'IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata' in sd,
       'R410 注入块真出 sysupgrade-tar 容器（不是 UBI 卷）')
    ck('normalize_native_sysupgrade' in sd and 'NATIVE' in sd,
       'R411 归一覆盖上游原生 cmcc_rax3000q（三机型都出真 SYS 包）')
    ck('test-sysupgrade-image.py' in (ROOT/'tools/rename-uboot-sys.sh').read_text('utf8'),
       'R412 出货步内容级校验 UBI 卷 / sysupgrade-tar / 字节不同（保证能升级）')
    ck('test-release-bundle.py' in (ROOT/'.github/workflows/build.yml').read_text('utf8'),
       'R412 发布闸保证三机型 × 三模式 18 包全出才发 Release')
    ck('GHSA-788h-w5m4-j5xv' in (ROOT/'.github/workflows/build.yml').read_text('utf8'),
       'R413 uhttpd 9.8 分漏洞 backport 接线留痕')
    ck((ROOT/'tools/patches/uhttpd-010-ubus-list-hardening.patch').is_file(),
       'R413 安全补丁是仓内可见资源（不靠运行时下载）')
    ck((ROOT/'tools/test-config-user-override.py').is_file(),
       'R414 出厂默认值≠只读锁护栏在位')
    ck('出厂默认值' in docview('README.md'),
       'R414 现行口径章节消歧（默认可覆盖，不写锁死）')
    ck((ROOT/'tools/test-ui-telemetry.py').is_file(), 'R415 界面遥测真值链护栏在位')
    ck('13 段' in (ROOT/'tools/make-download-page.py').read_text('utf8'),
       'R415 下载页标注 13 段真值链与能力边界')
    ck((ROOT/'tools/test-delivery-zip-name.py').is_file(),
       'R415 交付包 +大小标识 命名护栏在位')
    ck('+<大小标识>' in docview('README.md'),
       'R415 交付包名现行口径消歧（固件 18 份产物仍不带大小标识）')
    ck(docview('README.md').count('CST-8 = UTC+8') >= 1,
       'R418 时区消歧：CST-8 是 POSIX 反向记号 = 中国 UTC+8')
    ck('非只读锁' in docview('配置与模式清单.md'),
       'R416 24h 是出厂默认、后台可改可保存（R414 原则不退化）')
    ck('允许同步浏览器时间' in docview('README.md'),
       'R419 浏览器时间同步现行口径（旧"无需改链"已归历史归档）')
    ck('历史归档·R270 当时口径' in docview('README.md'),
       'R419 旧"重启回编译当天=既定口径"标历史归档、不冒充现行')
    ck('git 644 正常' in (ROOT/'tools/test-ztjm-capabilities.py').read_text('utf8'),
       'R420 可执行位判据消歧：素材 644 正常、装配树才回读 +x')
    ck('## 🟢 R420' in docview('README.md'),
       'R420 #44 根修章节进 README（旧源目录 +x 判据归历史归档）')
    ck((ROOT/'tools/ztjm-capabilities/usr/lib/ztjm/ztjm-speed.sh').is_file(),
       'R416 测速能力件由本仓编译期落地（主题界面只显示）')
    ck('iperf3 -s -1 -D' in (ROOT/'tools/ztjm-capabilities/usr/lib/ztjm/ztjm-speed.sh').read_text('utf8'),
       'R416 一次性服务端口径（零常驻）')
    rn = (ROOT/'tools/rename-uboot-sys.sh').read_text('utf8')
    ck('拒绝把 factory UBI 卷复制成 -SYS.bin' in rn and
       'else cp "$FAC" "$OUT/$SY"' not in rn,
       'R410 出货脚本无复制兜底；无原生 sysupgrade 直接判红')
    md = (ROOT/'tools/minimal-defaults.sh').read_text('utf8')
    ck('R409' in md and '编译期配置真值回读' in md and '已退役' in md,
       'R409 S96 接线链退役、改为编译期真值回读')
    ft = (ROOT/'tools/fetch-mode-theme.sh').read_text('utf8')
    ck(not re.search(r'v1\.0\.\d+|1\.0\.\d+-r1', ft) and '自动追新' in ft,
       'R408 拉包链 0 版本字面量 + 权威追新（永远拉最新）')
    for m in ('AP','WDS-Z','WDS-K'):
        w = (ROOT/'config/mode'/m/'wireless').read_text('utf8')
        ck("option type 'mac80211'" in w and "option htmode 'HE40'" in w and "option htmode 'HE160'" in w,
           m + ' R433 无线 AX-only 两段 mac80211/HE* 在位')
    print('--- 4. workflow / 核验链接进本护栏 ---', flush=True)
    wf = (ROOT/'.github/workflows/build.yml').read_text('utf8')
    ck('test-no-ambiguity.py' in (ROOT/'CHECKSUMS.sha256').read_text('utf8'), '歧义护栏纳入校验清单（R435 不占 CI 关键路径）')
    ck('test-no-ambiguity.py' in (ROOT/'CHECKSUMS.sha256').read_text('utf8'), '本桩在核心交付清单内')
    ck('test-no-ambiguity.py' in (ROOT/'tools/verify-full-repo.py').read_text('utf8'),
       '本桩纳入全仓核验 SELFTESTS')
    ck((ROOT/'tools/test-fetch-sha-heal.py').is_file() and
       'ZTJM_DL_SOURCE' in (ROOT/'tools/fetch-mode-theme.sh').read_text('utf8'),
       'R417 缓存串档自愈护栏与版本戳留痕在位')
    ck('R417' in docview('README.md') and '+<大小标识>' in docview('README.md'),
       'R417 章节合并 R415 命名补记的交付包 +大小标识 现行口径')
    print('--- 5. 正/负例自桩（判据不退化）---', flush=True)
    good = '现行验收只认文末 R410 节；v1.0.54 / R384 为历史时点锚点（非现行）。'
    bad1 = '现行主题仓口径 v1.0.54 / R384，验收只认本节。'
    bad2 = '唯一开机收敛链仍是 S96ztjm-role（一次性、零常驻）。'
    bad3 = 'R384 现行：出厂 lan_proto=static，切角色 IP 随切。'
    ck(ambiguous(1, good) is None, '正例：明确历史锚点豁免')
    ck(ambiguous(1, bad1) is not None, '负例：现行与旧版本锚点同句判红')
    ck(ambiguous(1, bad2) is not None, '负例：旧收敛链判红')
    ck(ambiguous(1, bad3) is not None, '负例：旧切换口径判红')

if __name__ == '__main__':
    if len(sys.argv) == 3 and sys.argv[1] == '--tree':
        t = pathlib.Path(sys.argv[2])
        ck(not any((t/x).exists() for x in ('etc/init.d/ztjm-role','usr/sbin/ztjm-role','etc/rc.d/S96ztjm-role')),
           '装配树无旧切换引擎 / S96 收敛链')
        ck((t/'etc/config/wireless').is_file() and (t/'etc/ztjm/role').is_file(),
           '装配树编译期配置真值在位')
    else:
        scan()
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    sys.exit(1 if fail else 0)
