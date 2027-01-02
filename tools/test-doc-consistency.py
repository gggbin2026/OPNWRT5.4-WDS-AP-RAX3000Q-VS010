#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R240 · 文档/日志/清单表述一致性自检桩（防歧义 / 防白屏 / 防死机）。

把 R240 核出的 4 类表述冲突做成硬断言，防止下次修改把旧口径写回来：
  ① 口令显示：R233 历史段曾写「框内显示账号密码 / 框内常驻改密提示」，与 R236
     现行三态（banner 不含任何口令字面值、改完不显示）打架；
  ② 版本段：「R237 起随轮次走」与固定 24.10+R237 冲突；
  ③ 过期数字当现行（62 文件 / 297 项 / 6 桩 / 31/0 / 217→231 项）；
  ④ 章节标题「现行口径（R222…）」与 CI 搜「R222 定版契约全过」过时。
另验白屏（mediaurlbase / index_page 单写者）与死机（危险语句扫描）护栏、
四份文档 R240 段、复核实际输出串与首页搜索串一致。
零联网、零改仓、零编译、非常驻。
"""
import pathlib, re, subprocess, sys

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

DOCS = ['README.md', 'RELEASE_NOTES.md', '配置与模式清单.md', '变更日志.md']
fail=[]; total=0
def ck(c, m, extra=''):
    global total; total += 1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ') + m + ((' | ' + extra) if (extra and not c) else ''), flush=True)
def txt(n): return docview(n)
def files(): return sorted(str(p.relative_to(ROOT)) for p in ROOT.rglob('*') if p.is_file() and '__pycache__' not in str(p))

# R259：自检桩数量按 SELFTESTS 真值动态取，不再锁死（每加一条护栏都会变）
vf_all=txt('tools/verify-full-repo.py')
_m=re.search(r'SELFTESTS\s*=\s*\[(.*?)\]', vf_all, re.S)
N_STUB=len(re.findall(r"'test-[^']+\.py'", _m.group(1))) if _m else -1

print('--- 1. 口令显示口径唯一（R236 三态，静态框不含任何口令字面值）---', flush=True)
for d in DOCS[:3]:
    s=txt(d)
    ck('默认口令 admin（出厂，尚未修改）' in s, '%s 含三态之"仍是默认"显示'%d)
    ck('不显示任何口令/密码行' in s or '不输出口令行' in s or '不显示口令行' in s or '不再显示' in s,
       '%s 含三态之"改完不显示"'%d)
    ck('不含 `admin`' in s or '不含任何口令字面值' in s or '删掉所有密码字面值' in s or '删掉任何口令字面值' in s,
       '%s 明确静态框不含口令字面值'%d)
# 冲突裸串禁止回潮（历史段必须带"历史"标注）
for d in DOCS[:3]:
    s=txt(d)
    ck('框内常驻提示。' not in s and '，框内常驻提示' not in s, '%s 无"框内常驻提示"现行口径'%d)
    ck('账号密码 / 改密提示' not in s.replace('账号（历史段 · 口令显示现行口径见 R236 三态）',''),
       '%s 标题不再宣称框内显示账号密码'%d)
    ck('出厂口令 `admin`' not in s.replace('出厂口令 `admin` 的来源','').replace('出厂口令 `admin` 的显示方式','').replace('曾写出厂口令 admin',''),
       '%s 不再把"出厂口令 admin"当作静态框内容'%d)
cfg=txt('配置与模式清单.md')
ck('⚠ 请及时修改登录密码：passwd 或 界面「系统 → 管理权」' in cfg, '配置清单仍在三态段给改密提示口径')
ck('静态框 = 出厂基准真实值' in cfg and '不含 `admin`' in cfg, '配置清单静态框口径已与三态一致')
banner=(ROOT/'assets/ttl-banner/banner').read_text('utf8')
ck(not any(k in banner for k in ('admin','口令','密码','passwd','请及时修改')), '实物 banner 无任何口令字面值（防白屏/泄露）')
info=(ROOT/'assets/ttl-banner/10-ztjm-ttl-info.sh').read_text('utf8')
ck('DEFAULT_HASH' in info and 'PW=' in info, '实物状态行按 shadow hash 三态判定')

print('--- 2. 版本段 = 构建批次（R252 起按生成时间，不再固定 R237）---', flush=True)
MARK = ('历史','虚假承诺','不再','不进文件名','统一','冲突','回正','曾写','过时','当时','删掉','无','口径','修掉','回潮','固定')
for d in DOCS:
    bad=[l for l in txt(d).splitlines() if ('起随轮次走' in l or '，随轮次走' in l) and not any(k in l for k in MARK)]
    ck(not bad, '%s 无裸"随轮次走"虚假承诺（历史描述须带标注）'%d, bad[0][:120] if bad else '')
ck('| **时间（六段式第五段）** | **`YYYYMMDDHHmm`**' in txt('README.md'), 'README 版本表为 R406 时间口径')
ck('- **时间（六段式第五段）**：**`YYYYMMDDHHmm`**' in txt('配置与模式清单.md'), '配置清单 §十五为 R406 时间口径')
rn=txt('tools/rename-uboot-sys.sh')
ck('MODE="${3:-AP}"' in rn and 'VER="${4:-5.4.213}"' in rn,
     'R406 改名脚本第 3 参数 = matrix.mode、版本号段 5.4.213')
ck('YYYYMMDDHHmm' in rn and '[0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]' in rn,
   '改名脚本硬校验批次格式（传固定号 R237 判红）')
wf = txt('.github/workflows/build.yml')
ck('build_stamp: ${{ steps.stamp.outputs.stamp }}' in wf and 'needs.meta.outputs.build_stamp' in wf,
   'meta 一次生成批次并传给三机型 + release（同一 run 不漂移）')
ck("'version': '5.4.213'" in txt('tools/make-download-page.py'), '下载页 JSON 版本号段 = 5.4.213（R406）')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
    ck('## 🔵 R252' in txt(d), '%s 有 R252 构建批次命名章节'%d)
    ck('YYYYMMDDHHmm' in txt(d), '%s 写明 R406 时间格式'%d)
ck('随轮次走' not in rn, '改名脚本注释无随轮次走')
ck('随轮次走' not in txt('tools/test-firmware-version.py'), '版本报告模板无随轮次走')
ck('随轮次走' not in txt('tools/make-download-page.py'), '下载页生成器无随轮次走')

print('--- 2b. R253 LuCI 主题兜底 / 开机 LED 归属 ---', flush=True)
for c in ('config/.config.vs010','config/.config.rax3000q','config/.config.3000d-ci'):
    ck('CONFIG_PACKAGE_luci-theme-bootstrap=y' in txt(c), '%s 编 luci-theme-bootstrap（修 dispatcher.lua:723）'%c)
ck('iperf3 luci-theme-bootstrap' in txt('tools/check-no-protocols.py'), 'KEEP 硬校验含 luci-theme-bootstrap')
ck('mediaurlbase' not in txt('tools/minimal-defaults.sh'), '接线层不写 mediaurlbase（白屏护栏）')
ck('led-failsafe = &led_pwr' not in txt('assets/dts/ipq5000-vs010.dts'), 'R255：failsafe 别名不再指红（diag.sh 曾点亮红灯）')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
    ck('## 🔵 R253' in txt(d), '%s 有 R253 章节'%d)
    ck('No valid theme found' in txt(d), '%s 留档 LuCI 500 根因'%d)

print('--- 2c. R254 开机绿灯 / 上电默认态 ---', flush=True)
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
  ck('## 🔵 R254' in txt(d), '%s 有 R254 章节'%d)
  ck('开机先是绿灯' in txt(d), '%s 回正 R253 误判（原厂开机先绿是基线）'%d)
ck('R254 回正（上一轮 R253 判断有误）' in txt('README.md'), 'README 明确认账上一轮误判')
ck("set_node(t, red, 'off', 'none')" in txt('tools/apply-led-dts-mode.py'), '归一脚本红 trigger=none')
ck('PINS_RE' in txt('tools/apply-led-dts-mode.py'), '归一脚本含 leds_pins 段归一')
ck('红 trigger=none' in txt('tools/test-per-device-assets.py'), '机型专用性桩红 trigger 口径回正')
ck("boot/running 全指绿" in txt('配置与模式清单.md') or '开机绿灯' in txt('配置与模式清单.md'), '配置清单开机绿灯口径同步')

print('--- 2c. R255 恒绿 0.1（四别名全指绿）---', flush=True)
for c in ('assets/dts/ipq5000-vs010.dts','assets/dts/ipq5000-mr3000d-ci.dts','assets/dts/ipq5000-rax3000q.dts'):
  ck('led-failsafe = &led_pwr' not in txt(c) and 'led-failsafe = &led_status_red' not in txt(c),
     '%s failsafe 不再指红'%c)
  ck(txt(c).count('led-upgrade = &') == 1, '%s upgrade 别名在'%c)
ck("BOOT_ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')" in txt('tools/apply-led-dts-mode.py'),
 '归一脚本四别名归一')
ck('test-led-always-green.py' in txt('tools/verify-full-repo.py'), '恒绿桩纳入全仓核验')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
  ck('## 🔵 R255' in txt(d), '%s 有 R255 恒绿章节'%d)
  ck('0.1' in txt(d), '%s 留档 0.1 绿编码'%d)

print('--- 3. 过时表述 / 过期数字不得当现行 ---', flush=True)
rd=(ROOT/'README.md').read_text('utf8')  # R443：本段只扫现行页，不掺归档全文
ck('## 现行口径（R243 · 以配置清单为准）' in rd, 'README 现行口径标题为 R242')
ck('## 现行口径（R222' not in rd, 'README 无 R222 章节标题（历史段提及须带标注）')
ck('`R243 定版契约全过`' in rd, 'README CI 搜索串与复核实际输出一致')
ci_line=[l for l in rd.splitlines() if l.startswith('**Actions →')][0]
ck('`R243 定版契约全过`' in ci_line and '`R222 定版契约全过`' not in ci_line, 'README 编译段 CI 搜索串为 R239（非 R222）')
for d in DOCS[:3]:
    s=txt(d)
    for old in ('62 文件、28844 行文本逐行核验', '62 文件 / 28844 行，297 项 0 失败',
                '自检 `tools/test-ttl-banner.py` 31 项', '31/0，接线步自动跑',
                '`tools/check-theme-r322-align.sh` 217→231 项'):
        ck(old not in s, '%s 无过期数字当现行: %s'%(d,old[:36]))
    # R245 教训：不锁死具体项数（每加一条护栏都会变），只验现行口径表述在位
    ck('全仓' in s and '0 失败' in s, '%s 现行全仓核验口径（不锁死项数）'%d)
    ck(('%d 个自检桩'%N_STUB) in s or ('%d 自检桩'%N_STUB) in s,
       '%s 现行自检桩 %d 个（按 SELFTESTS 真值，不锁死）'%(d,N_STUB))
    ck('v1.0.54' in s and 'R384' in s, '%s 保留 v1.0.54/R384 历史锚点（R263 当时口径；现行由 R408 追新）' % d)
    # R247 消歧：旧版本/旧数字不得再当现行；NTP 服务端 .254 口径必须在位
    ck('R347 现行' not in s and '现行 v1.0.38' not in s and '508 项 0 失败' not in s
       and '主题仓现行真值' not in s and '现行 v1.0.49' not in s,
       '%s 旧版本/旧数字不再当现行（R247 + R263 消歧）'%d)
    ck('## 🔵 R263' in s and 'R263-3 历史归档对照' in s and 'R263-5 刷机后一次定死' in s,
       '%s R263 现行口径节 + 历史归档对照 + 验收命令串在位'%d)
    ck('172.10.10.254' in s and 'NTP' in s, '%s NTP 服务端 172.10.10.254 口径在位'%d)
# 自检桩列表与文档口径一致
vf=txt('tools/verify-full-repo.py')
m=re.search(r'SELFTESTS\s*=\s*\[(.*?)\]', vf, re.S)
n_stub=len(re.findall(r"'test-[^']+\.py'", m.group(1))) if m else -1
ck(n_stub>=26, 'verify-full-repo.py 自检桩列表 >= 26（含 R256/R258/R259/R260 桩，按 SELFTESTS 真值不锁死）', str(n_stub))
ck(n_stub==N_STUB, 'SELFTESTS 真值与文档桩数一致', str((n_stub,N_STUB)))
ck('test-runtime-contract.py' in (m.group(1) if m else ''), 'R256 运行期收敛链桩已纳入全仓核验')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
    ck('## 🔵 R256' in txt(d), '%s 有 R256 借鉴 6.18 运行逻辑章节'%d)
ck('R409' in txt('tools/minimal-defaults.sh') and '三触发点链已退役' in txt('tools/minimal-defaults.sh'),
   '接线层 R409 明确三触发点链退役（配置全归编译期固化）')
ck('test-runtime-contract.py' in vf,
   '运行期契约桩纳入全仓核验（R435 降为离线素材，不占 CI 关键路径）')
ck('test-doc-consistency.py' in (m.group(1) if m else ''), '本桩已纳入全仓核验')
for d in ('README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md'):
    dd=txt(d)
    ck('## 🔵 R258' in dd, '%s 有 R258 LED 归属唯一口径章节'%d)
    ck('主题仓不再管' in dd and 'LED 全部由本仓' in dd, '%s LED 归属收归本仓（主题仓零责任）'%d)
    ck('历史归档口径' in dd, '%s 标注旧「归主题仓」表述作废（防归属歧义）'%d)
ck('test-led-ownership.py' in vf, 'R258 LED 归属桩接进全仓核验')
ck('test-led-ownership.py' in vf, 'LED 归属桩纳入全仓核验（R435 不占 CI 关键路径）')
ck('LED 恒绿契约唯一归属' in txt('tools/check-theme-r322-align.sh'), '复核 D38 LED 归属硬护栏在位')
ck('test-history-baseline.py' in (m.group(1) if m else ''), 'R246 修复前基线桩已纳入全仓核验')

print('--- 3b. R259 LED 物理灯色映射回正（实机亮度实验；主题仓不再管 LED）---', flush=True)
for d in DOCS:
    dd=txt(d)
    ck('## 🔵 R259' in dd, '%s 有 R259 物理映射回正章节'%d)
    ck('GPIO31' in dd and 'GPIO33' in dd, '%s 写明绿灯 GPIO31 / 红灯 GPIO33'%d)
    ck('主题仓不再管' in dd, '%s LED 归属仍收归本仓（R258 原则不退化）'%d)
ck('test-led-color-map.py' in (m.group(1) if m else ''), 'R259 实机亮度映射桩纳入全仓核验')
ck('LED 物理灯色映射' in txt('tools/check-theme-r322-align.sh'), '复核 D39 物理映射硬护栏在位')
ck('待实机核验' in txt('assets/dts/ipq5000-mr3000d-ci.dts'), '3000D-CI 不推定灯色（无实机证据不跟猜）')

print('--- 3c. R260 系统时间 = 编译当天（北京时间，精确到分）---', flush=True)
for d in DOCS:
    dd=txt(d)
    ck('## 🔵 R260' in dd, '%s 有 R260 编译当天时间章节'%d)
    ck('编译当天' in dd and 'sysfixtime' in dd, '%s 写明编译当天基准与 sysfixtime 消费链'%d)
    ck('登录回环' in dd or '登录循环' in dd, '%s 写明登录回环归属（闸与重定向归主题包，本仓零写者）'%d)
ck('test-build-time.py' in (m.group(1) if m else ''), 'R260 时间基准桩纳入全仓核验')
ck('D40. R260' in txt('tools/check-theme-r322-align.sh'), '复核 D40 编译当天时间硬护栏在位')
ck('ZTJM_BUILD_STAMP: ${{ needs.meta.outputs.build_stamp }}' in txt('.github/workflows/build.yml'),
   '接线步接收 meta 批次（与产物版本段同一个值）')
ck('test-build-time.py' in vf, '时间基准桩纳入全仓核验（R435 不占 CI 关键路径）')
ck('172.10.10.254' in txt('配置与模式清单.md'), 'NTP 服务端 172.10.10.254 口径不退化')


print('--- 4. 白屏 / 死机护栏在位 ---', flush=True)
al=txt('tools/check-theme-r322-align.sh')
ck('不写 mediaurlbase（主题仓 R292）' in al, '复核硬护栏：不写 mediaurlbase（白屏实证）')
ck('不动 etc/config/uhttpd（R193 实证' in al, '复核硬护栏：不动 index_page/uhttpd')
md=txt('tools/minimal-defaults.sh')
ck('mediaurlbase' not in md and 'uci set' not in md.split('# 不再生成')[0] if '# 不再生成' in md else 'mediaurlbase' not in md,
   '接线层不写 mediaurlbase')
ck('零 uci set' in md and '零常驻' in md, '接线层零配置写入 / 零常驻')
ck('危险' in vf or 'DANGER' in vf.upper(), '全仓核验含危险执行语句逐行扫描（不卡机不死机）')
ck('命中 0 条' in rd or '命中 0 条' in cfg, '文档如实记载危险语句命中 0')
ck('白屏' in cfg and '不白屏、不落 LuCI 登录页' in txt('配置与模式清单.md'), '清单含不白屏验收口径')

print('--- 5. 四文档 R240 段 + 复核输出串 ---', flush=True)
for d in DOCS:
    ck('R240' in txt(d), '%s 含 R240 一致性核验记录'%d)
# 防递归：复核 D19 与 verify-full-repo.py 都会内联跑本桩，故本桩默认【纯静态断言】，
# 不 subprocess 调复核脚本；--with-align 才单独实跑复核（供人工核验用）。
al=txt('tools/check-theme-r322-align.sh')
ck('echo "OK  R243 定版契约全过' in al, '复核脚本输出串为 R243 定版契约全过')
ck('R243 定版契约全过' in rd, 'README 搜索串 = 复核脚本输出串（防搜不到/歧义）')
if '--with-align' in sys.argv[1:]:
    out=subprocess.run(['sh','tools/check-theme-r322-align.sh'],cwd=ROOT,capture_output=True,text=True)
    last=[l for l in out.stdout.splitlines() if l.startswith('OK  ')][-1:] or ['']
    ck(out.returncode==0, '定版契约复核 exit=0', out.stdout[-300:])
    ck('R243 定版契约全过' in last[0], '复核实际输出含 R243 定版契约全过', last[0][:200])

print('--- 6. 交付层形态 ---', flush=True)
fs=files()
ck(len([f for f in fs if f.endswith('.md') and '/' not in f])==4, '根目录 md 恰好 4 份（不多不少防歧义）')
ck('tools/test-doc-consistency.py' in fs, '本桩在交付层')
ck(not any('__pycache__' in f or f.endswith('.pyc') for f in fs), '交付层无 pyc/缓存')

print('--- 7. R244 iperf3 测速二进制（主题包 R300 桥接链路测速）---', flush=True)
import re as _re
for c in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    cs=(ROOT/'config'/c).read_text('utf8')
    ck(len(_re.findall(r'^CONFIG_PACKAGE_iperf3=y$',cs,_re.M))==1,
       '%s iperf3=y 恰 1 行'%c)
    ck('# CONFIG_PACKAGE_iperf3 is not set' not in cs,'%s 无 not set 残留'%c)
    ck(not _re.search(r'^CONFIG_PACKAGE_(iperf|iperf3-ssl)=y$',cs,_re.M),'%s 精简：iperf / iperf3-ssl 仍不装'%c)
_kp=(ROOT/'tools/check-no-protocols.py').read_text('utf8')
_kp=_kp[_kp.find('KEEP="""'):_kp.find('""".split()',_kp.find('KEEP="""'))]
ck('iperf3' in _kp.split() and 'luci-theme-bootstrap' in _kp.split(),
   'KEEP 硬校验含 iperf3（缺一拒出包，防精简误砍；按块真值不锁死末尾形态）')
ck('CONFIG_PACKAGE_iperf3' not in (ROOT/'tools/slim-config.sh').read_text('utf8'),
   'slim-config.sh OFF 不误关 iperf3')
for d in ['配置与模式清单.md','README.md','RELEASE_NOTES.md','变更日志.md']:
    ck('R244' in txt(d),'%s 含 R244 测速口径'%d)
ck('iperf3 -s' in txt('配置与模式清单.md') and 'command -v iperf3' in txt('配置与模式清单.md'),
   '清单登记主题包 R300 测速调用真值（不编造 Mbps）')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
