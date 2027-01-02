#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R260 · 系统时间 = 编译当天（北京时间，精确到年月日时分）逐行核验桩。

背景（用户实机反馈）：刷机后系统时间老是「之前的时间」，之前曾修成「编译当天」，
  现在这形态又退化。本板无 RTC（TTL 日志 `hctosys: unable to open rtc device (rtc0)`），
  开机时间靠上游 /etc/init.d/sysfixtime（S00sysfixtime）取 /etc 下最新文件 mtime 落地；
  只赌 SOURCE_DATE_EPOCH 归一全树 mtime 时，形态一漏就落回旧时间。
R260 修法（本仓编译期、零运行期写者）：
  meta 一次生成批次 YYYYMMDDHHmm（北京，与产物版本段同一个值）→ 接线步
  minimal-defaults.sh --stamp 把它写进 files/etc/ztjm-build-stamp，
  并把该文件 mtime 设成该时刻 → sysfixtime 开机取到编译当天当时；
  编译步 SOURCE_DATE_EPOCH=$(date -u +%s) 仍是编译时刻，双保险、同属当天。
  不写 date -s、不写 uci、不新增任何 init.d/rc.d 写者（R258/推倒口径不破）。

本桩：静态核 build.yml / 接线脚本 / 护栏 / 文档；正例实跑接线脚本到临时装配树，
  核 stamp 内容、mtime、入口页、S96 链；负例错格式 / 旧日期判红；
  --tree 模式由 CI 接线步对真实装配树做只读回读。零联网、零改仓、非常驻。
"""
import datetime, pathlib, re, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent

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

fail = []; total = 0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + str(extra)) if (extra and not c) else ''), flush=True)
def txt(rel): return docview(rel)

TREE = None
if '--tree' in sys.argv:
    i = sys.argv.index('--tree')
    if i + 1 < len(sys.argv): TREE = pathlib.Path(sys.argv[i+1])

TZ8 = datetime.timezone(datetime.timedelta(hours=8))
TODAY = datetime.datetime.now(TZ8).strftime('%Y%m%d')

B = txt('.github/workflows/build.yml')
M = txt('tools/minimal-defaults.sh')
V = txt('tools/verify-full-repo.py')
A = txt('tools/check-theme-r322-align.sh')

print('--- 1. 编译当天基准：meta 生成 / 接线步接收 / 编译步双保险 ---', flush=True)
ck("TZ: Asia/Shanghai" in B, 'build.yml 时区为北京时间')
ck("TZ=Asia/Shanghai date '+%Y%m%d%H%M'" in B, 'meta 生成 YYYYMMDDHHmm 批次（与产物版本段同一个值）')
ck('build_stamp: ${{ steps.stamp.outputs.stamp }}' in B, 'meta outputs 暴露 build_stamp')
ck('ZTJM_BUILD_STAMP: ${{ needs.meta.outputs.build_stamp }}' in B, '接线步 env 接收 meta 批次')
ck('minimal-defaults.sh" --stamp "$ZTJM_BUILD_STAMP"' in B, '接线步把批次传给接线脚本')
ck('test-build-time.py' in V, '时间基准桩纳入全仓核验（R435 不占 CI 关键路径）')
ck('BUILD_EPOCH=$(date -u +%s)' in B and 'export SOURCE_DATE_EPOCH="$BUILD_EPOCH"' in B,
   '编译步 SOURCE_DATE_EPOCH = 编译时刻（非固定旧 epoch）')
ck("KBUILD_BUILD_TIMESTAMP" in B and "TZ=Asia/Shanghai date" in B, '内核构建时间戳北京口径在位')
ck(not re.search(r'SOURCE_DATE_EPOCH\s*=\s*\d{9,}', B), '无写死的旧 epoch 常量')

print('--- 2. 接线脚本：格式校验 / mtime 落地 / 零运行期写者 ---', flush=True)
ck("case \"${1:-}\" in" in M and "--stamp) STAMP" in M, '接线脚本接收 --stamp 参数')
ck('[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9])' in M, '批次格式硬校验 YYYYMMDDHHmm')
ck('格式必须是 YYYYMMDDHHmm' in M, '错格式点名报错')
ck('date -u -d "$TS" +%s' in M and '+0800' in M, '按北京时刻换算 epoch')
ck('touch -d "$TS" "$FILES/etc/ztjm-build-stamp"' in M, '把标记文件 mtime 设成编译当天当时')
ck('ZTJM_BUILD_TIME=' in M and 'ZTJM_BUILD_EPOCH=' in M and 'ZTJM_BUILD_TZ=Asia/Shanghai' in M,
   '标记文件含批次 / 年月日时分 / epoch / 时区四项真值')
ck('S00sysfixtime' in M and '/etc 最新 mtime' in M, '留档 sysfixtime 消费链口径')
ck('不写 date -s' in M and '不写 uci' in M, '声明零运行期写者')
ck(not re.search(r'^\s*date\s+-s', M, re.M), '接线脚本无 date -s 运行期设时间')
ck(not re.search(r'^\s*uci\s+(set|commit|batch)', M, re.M), '接线脚本零 uci 写入')
ck('纯跳无登录态/业务页硬跳' in M and 'admin=1|cookie|session' in M,
   'R260 登录回环只读契约在位（闸与重定向归主题包 CGI）')
ck('ztjm-build-stamp' not in M.split('# ---- 接线 ②')[1].split('# ---- 显示层 ③')[0],
   '时间标记不混入入口页段（职责分离）')

print('--- 3. 护栏 / 文档 / 桩登记 ---', flush=True)
ck('D40. R260' in A and 'test-build-time.py' in A, '复核 D40 编译当天时间硬护栏在位')
ck("'test-build-time.py'" in V, '本桩纳入全仓核验自检桩列表')
ck('## 🔵 R260' in txt('README.md') and '## 🔵 R260' in txt('RELEASE_NOTES.md'),
   'README / RELEASE_NOTES 有 R260 章节')
ck('## 🔵 R260' in txt('配置与模式清单.md') and '## 🔵 R260' in txt('变更日志.md'),
   '配置清单 / 变更日志有 R260 章节')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
    ck('编译当天' in txt(d), '%s 写明系统时间 = 编译当天口径' % d)
ck('test-build-time.py' in txt('CHECKSUMS.sha256'), '本桩在核心交付清单内')

print('--- 4. 正例：实跑接线脚本到临时装配树 ---', flush=True)
def make_tree(root, stamp):
    ws = pathlib.Path(root)
    (ws/'assets/ttl-banner').mkdir(parents=True, exist_ok=True)
    for f in ('banner','10-ztjm-ttl-info.sh','shadow'):
        shutil.copy2(ROOT/'assets/ttl-banner'/f, ws/'assets/ttl-banner'/f)
    files = ws/'openwrt/files'
    # R409 现行：主题包不装 init.d / 切换引擎；本仓按模式配置真值由 apply-mode-config.sh 落地，
    # 此处按现行形态造最小装配树（五件编译期配置真值），不造 S96 链。
    (files/'etc/config').mkdir(parents=True, exist_ok=True)
    for _f, _v in (('network', "config interface 'lan'\n"), ('wireless', "config wifi-device 'wifi1'\n"),
                   ('uhttpd', "config uhttpd 'main'\n")):
        (files/'etc/config'/_f).write_text(_v, 'utf8')
    (files/'etc/ztjm').mkdir(parents=True, exist_ok=True)
    (files/'etc/ztjm/role').write_text('ap\n', 'utf8')
    (files/'etc/ztjm-pkgs-release').write_text('ZTJM_TAG=v1.0.62\n', 'utf8')
    env = dict(__import__('os').environ, GITHUB_WORKSPACE=str(ws))
    return subprocess.run(['sh', str(ROOT/'tools/minimal-defaults.sh'), '--stamp', stamp],
                          capture_output=True, text=True, env=env)

def parse_stamp(p):
    out = {}
    for line in p.read_text('utf8').splitlines():
        if line.startswith('#') or '=' not in line: continue
        k, v = line.split('=', 1); out[k.strip()] = v.strip()
    return out

with tempfile.TemporaryDirectory(prefix='r260-time-') as td:
    stamp = TODAY + '1610'
    r = make_tree(td, stamp)
    ck(r.returncode == 0, '正例接线脚本 exit=0', r.stderr[-300:])
    p = pathlib.Path(td)/'openwrt/files/etc/ztjm-build-stamp'
    ck(p.is_file(), '装配树落地 etc/ztjm-build-stamp')
    if p.is_file():
        o = parse_stamp(p)
        ck(o.get('ZTJM_BUILD_STAMP') == stamp, '标记批次 = meta 批次', o.get('ZTJM_BUILD_STAMP'))
        ck(o.get('ZTJM_BUILD_TIME','').startswith(TODAY[:4]+'-'+TODAY[4:6]+'-'+TODAY[6:8]+' 16:10'),
           '标记年月日时分 = 编译当天 16:10', o.get('ZTJM_BUILD_TIME'))
        ck(re.fullmatch(r'\d{10}', o.get('ZTJM_BUILD_EPOCH','') or '') is not None, 'epoch 为合法十位秒级时间戳')
        ck(int(p.stat().st_mtime) == int(o['ZTJM_BUILD_EPOCH']), 'mtime 与标记 epoch 逐秒一致（sysfixtime 取得到）',
           (int(p.stat().st_mtime), o.get('ZTJM_BUILD_EPOCH')))
        ck(o.get('ZTJM_BUILD_STAMP','').startswith(TODAY), '批次日期 = 当天（不落回旧时间）')
    idx = pathlib.Path(td)/'openwrt/files/www/index.html'
    ck(idx.is_file() and 'ztjm-entry' in idx.read_text('utf8'), '入口页仍纯跳 ztjm-entry')
    ck(not (pathlib.Path(td)/'openwrt/files/etc/rc.d/S96ztjm-role').exists(),
       'R409：装配树不产生 S96 接线链（配置全归编译期固化）')
    bad1 = make_tree(td, '20261225')
    ck(bad1.returncode != 0 and '格式必须是' in (bad1.stdout+bad1.stderr), '负例：错格式批次当场判红')
    yesterday = (datetime.datetime.now(TZ8) - datetime.timedelta(days=1)).strftime('%Y%m%d')
    bad2 = make_tree(td, yesterday + '1610')
    ck(bad2.returncode == 0, '负例旧日期脚本本身能跑（由桩与 CI 口径判红，不在脚本内锁死历史重编）')
    p2 = pathlib.Path(td)/'openwrt/files/etc/ztjm-build-stamp'
    ck(not parse_stamp(p2).get('ZTJM_BUILD_STAMP','').startswith(TODAY),
       '负例：旧批次日期不等于当天（能被时间基准判红）')

print('--- 5. --tree 装配树回读 ---', flush=True)
if TREE is not None:
    p = TREE/'etc/ztjm-build-stamp'
    ck(p.is_file(), '真实装配树含 etc/ztjm-build-stamp')
    if p.is_file():
        o = parse_stamp(p)
        ck(re.fullmatch(r'\d{12}', o.get('ZTJM_BUILD_STAMP','')) is not None, '装配树批次格式正确')
        ck(o.get('ZTJM_BUILD_STAMP','').startswith(TODAY), '装配树批次日期 = 编译当天', o.get('ZTJM_BUILD_STAMP'))
        ck(int(p.stat().st_mtime) == int(o['ZTJM_BUILD_EPOCH']), '装配树 mtime 与 epoch 一致')
        ck(o.get('ZTJM_BUILD_TZ') == 'Asia/Shanghai', '装配树时区为北京时间')
    idx = TREE/'www/index.html'
    ck(idx.is_file() and 'ztjm-entry' in idx.read_text('utf8'), '装配树入口页纯跳 ztjm-entry（无登录回环硬跳）')
    ck(not (TREE/'etc/init.d/ztjm-build-time').exists() and not (TREE/'etc/rc.d/S00ztjm-time').exists(),
       '装配树无新增运行期时间写者')
else:
    ck(True, '离线形态：跳过 --tree 回读（CI 接线步必传）')

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail: print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
