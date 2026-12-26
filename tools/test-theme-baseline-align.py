#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R263 · 主题仓现行基线对齐护栏（零联网、零改仓、只读 + 临时文本负例）。

主题仓 R384 把出厂 SSID / 配置 / 清单 / 日志一次性对齐到 5.4.213 三份实机备份；
本桩把这些**真值**钉成本仓唯一验收口径，防止下次修复又拿着 R383 前的旧值改错，
也防止「文档写新、桩/下载页还写旧」把 CI 接线步判红。

真值来源（逐行实读，见四份文档 R263 节）：
  AP-WDS-ZTJM HEAD 389f0bfe / Release v1.0.54 / R384；
  package/ztjm-role/files/etc/config/ztjm + usr/sbin/ztjm-role 的 D_* 常量；
  firmware-integration/最新配置与设置清单-R384.md、备份配置差异对照-R384.md、修改日志.md。
"""
import pathlib, re, sys, hashlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
DOCS = ('README.md', 'RELEASE_NOTES.md', '配置与模式清单.md', '变更日志.md')
CFG = ('config/.config.vs010', 'config/.config.rax3000q', 'config/.config.3000d-ci')

# ---- R384 现行真值（唯一口径） ----
TRUTH = {
    'version': 'v1.0.54', 'revision': 'R384', 'head': '389f0bfe',
    'ip_ap': '172.10.10.241', 'ip_master': '172.10.10.241', 'ip_client': '172.10.10.242',
    'mask': '255.255.252.0', 'ntp': '172.10.10.254', 'extra_ip': '172.10.10.254',
    'ssid_ap': 'AP_WIFI', 'ssid_5g': 'WDS-Z',
    'key_ap': '12345678', 'key_5g': 'WDS123456', 'encryption': 'psk2+ccmp',
    'hostname': ('AP', 'WDS-Z', 'WDS-K'),
    'lan_proto': 'static', 'd_lan_proto': 'D_LAN_PROTO=static',
    'htmode': ('HE160', 'HE40', 'HT160', 'HT40'),
    'txpower': '28', 'channel': 'auto',
}
# R383 前的旧值：只允许出现在「历史归档 / 离线桩形态」语境
OLD = ('dhcp_fallback', 'WDS_AP', 'v1.0.49', 'R373', 'option lan_proto \'dhcp_fallback\'')

total = 0
fail = []
def ck(ok, label, extra=''):
    global total
    total += 1
    if not ok:
        fail.append(label + ((' | ' + str(extra)[:180]) if extra else ''))
    print(('  OK  ' if ok else '  FAIL ') + label, flush=True)

def text(p): return (ROOT / p).read_text('utf8')

print('--- 1. 主题仓 R384 现行真值在四份文档与权威清单在位 ---', flush=True)
for d in DOCS:
    s = text(d)
    ck('## 🔵 R263' in s, '[%s] R263 现行口径节在位' % d)
    for k in ('version', 'revision'):
        ck(TRUTH[k] in s, '[%s] 现行 %s = %s' % (d, k, TRUTH[k]))
    for k in ('ssid_ap', 'ssid_5g', 'key_ap', 'key_5g', 'encryption', 'lan_proto', 'ntp'):
        ck(TRUTH[k] in s, '[%s] R384 真值 %s = %s' % (d, k, TRUTH[k]))
    ck(all(h in s for h in TRUTH['hostname']), '[%s] 三角色主机名 AP / WDS-Z / WDS-K 在位' % d)
    ck('R263-3 历史归档对照' in s and 'R263-5 刷机后一次定死' in s,
       '[%s] 历史归档对照 + 验收命令串在位' % d)
    ck('R383 前' in s or 'R383 及之前' in s, '[%s] 旧值明确标注为历史归档（不歧义）' % d)
    ck('现行 v1.0.49' not in s and '主题仓现行真值' not in s and 'R373 现行' not in s,
       '[%s] 旧版不再被称作现行' % d)

print('--- 2. 下载页 / 首页 / 清单 / 日志真值逐项对齐 ---', flush=True)
page = text('tools/make-download-page.py')
for k in ('version', 'revision', 'ssid_ap', 'ssid_5g', 'key_ap', 'key_5g', 'encryption', 'ntp'):
    ck(TRUTH[k] in page, '下载页生成器含现行真值 %s=%s' % (k, TRUTH[k]))
for k in ('lan_proto=static', "option lan_proto 'static'", 'D_LAN_PROTO=static', 'psk2+ccmp', 'AP_WIFI', 'WDS-Z'):
    ck(k in page, '下载页生成器含 R384 键/值 ' + k)
ck('dhcp_fallback' in page and '已退役' in page, '下载页把 dhcp_fallback 明确标为已退役历史链（不歧义）')
ck('WDS_AP' not in page and '`AP` / `12345678`' not in page,
   '下载页模式表无 R383 前 SSID 残留')
ck('实际管理地址落地链' in page, '下载页仍保留实际管理地址落地链标题（旧桩契约）')
cl = text('配置与模式清单.md')
ck('R263' in cl and '本仓唯一权威清单' in cl, '配置清单标题与现行口径一致')
ck('| 主机名（R384） | `WDS-Z` | `WDS-K` | `AP` |' in cl, '配置清单三模式矩阵主机名已回正')
ck('| 5G SSID / 密码（R384） | `WDS-Z`' in cl, '配置清单三模式矩阵 SSID 已回正')
ck("option lan_proto 'static'" in cl and 'D_LAN_PROTO=static' in cl,
   '配置清单同时登记 conffile 与引擎常量真值')
ck('229' in cl and '238' in cl, '配置清单兼记现行 229 与历史 238 包数（不锁死）')

print('--- 3. 编译门禁与离线桩形态同步（防接线步判红） ---', flush=True)
rt = text('tools/test-runtime-contract.py')
ck("option lan_proto 'static'" in rt and "option lan_proto 'dhcp_fallback'" not in rt,
   '运行期契约桩对装配树的 lan_proto 断言 = static（v1.0.54 真包不会被判红）')
ck("option ntp '172.10.10.254'" in rt, '运行期契约桩 NTP .254 结案口径未动')
dp = text('tools/test-download-page.py')
ck("'lan_proto=static' in h" in dp and "'WDS-Z' in m" in dp and "'AP_WIFI' in m" in dp,
   '下载页自检桩按 R384 真值断言')
dc = text('tools/test-doc-consistency.py')
ck("'v1.0.54' in s and 'R384' in s" in dc, '文档一致性桩现行口径 = v1.0.54/R384')
al = text('tools/check-theme-r322-align.sh')
ck('v1.0.54/R384 现行' in al, '复核脚本输出串/自指断言同步 R384')
fv = text('tools/test-firmware-version.py')
ck('现行 v1.0.54 / R384' in fv and "v1.0.38" in fv,
   '版本桩：现行口径 v1.0.54/R384 + v1.0.38 仅作离线桩形态')

print('--- 4. 本仓真实数值（不锁死桩数，按真源计算） ---', flush=True)
counts = [len(re.findall(r'^CONFIG_PACKAGE_.*=y$', text(c), re.M)) for c in CFG]
ck(len(set(counts)) == 1 and counts[0] == 229,
   '三份 .config 现行 =y 包数一致且为 229（R262 后）', counts)
wf = text('.github/workflows/build.yml')
ck(len(re.findall(r'^      - name:', wf[wf.find('  build:'):wf.find('  release:')], re.M)) == 13,
   'build 仍 13 步')
ck(len(re.findall(r'^      - name:', wf[wf.find('  release:'):], re.M)) == 4,
   'release 仍 4 步')
ck(len([p for p in (ROOT).glob('*.md')]) == 4, '根目录 md 恰好 4 份（防说明文件污染）')
man = [l for l in text('CHECKSUMS.sha256').splitlines() if l.strip()]
ck(all(hashlib.sha256((ROOT / l.split('  ', 1)[1].strip().removeprefix('./')).read_bytes()).hexdigest()
       == l.split('  ', 1)[0] for l in man), 'CHECKSUMS 逐行 sha256 与文件一致（%d 行）' % len(man))
vf = text('tools/verify-full-repo.py')
m = re.search(r'SELFTESTS\s*=\s*\[(.*?)\]', vf, re.S)
stubs = re.findall(r"'test-[^']+\.py'", m.group(1)) if m else []
ck("'test-theme-baseline-align.py'" in stubs, '本桩已接进全仓核验 SELFTESTS')
ck(len(stubs) >= 28, '自检桩数 >= 28（按 SELFTESTS 真值，不锁死）', len(stubs))
for d in DOCS:
    ck(('%d 自检桩' % len(stubs)) in text(d) or ('%d 个自检桩' % len(stubs)) in text(d),
       '[%s] 现行自检桩 %d 个口径与 SELFTESTS 真值一致' % (d, len(stubs)))
ck("'nwrt/scripts/ci/'" not in wf, '本仓 workflow 零引用 nwrt/ 接入层（R384「两仓各 1 文件」不适用）')
ck("tools/fetch-ztjm-clean.sh" in wf, '真解包器仍是 fetch-ztjm-clean.sh')

print('--- 4b. 主题仓「两仓唯一必要动作」在本仓为空操作（编译链接线零改动）---', flush=True)
ck(not (ROOT / 'nwrt/scripts/ci/ztjm-install-suite.sh').is_file(), '本仓无 nwrt/ 接入层主件（无文件可同步）')
ck(not (ROOT / 'nwrt').is_dir(), '本仓无 nwrt/ 目录')
ck("! grep -q 'nwrt/scripts/ci/'" in al, '复核 D9 硬断言禁止编译链引用 nwrt/ 留档层')
fetch = text('tools/fetch-ztjm-clean.sh')
ck('[ -s "$FILES/$p" ]' in fetch and "'etc/config/ztjm'" in fetch,
   '拉包最小断言仍是 11 项关键件存在性（不做内容断言）')
for old in ("option ssid_5g 'WDS_AP'", "option lan_proto 'dhcp_fallback'", 'hn="WDS_Z-', 'hn="WDS_C-'):
    ck(old not in fetch, '解包器无 R383 前旧值内容断言（不会被新包误判红）→ ' + old[:34])
ck('releases/latest/download/latest-release.json' in fetch and 'AUTH_TAG' in fetch,
   'step7 走 /releases/latest + API/atom 权威 tag（重编自动拉新包）')
ck("option lan_proto 'static'" in rt, '运行期契约桩 lan_proto=static 断言在位（R263 等价动作已落地）')
ck('nwrt/scripts/ci/' not in wf, 'workflow 零引用 nwrt/ 接入层（本轮仍未动编译链）')
for d in DOCS:
    ck('R263-6 主题仓「两仓唯一必要动作」' in text(d), '[%s] R263-6 落地判定留档在位' % d)

print('--- 5. 负例：旧口径文本必判红（临时字符串，零改仓） ---', flush=True)
def truth_ok(s):
    return all(x in s for x in ('v1.0.54', 'R384', 'AP_WIFI', 'WDS-Z', 'static', 'psk2+ccmp'))
ck(truth_ok('v1.0.54 R384 AP_WIFI WDS-Z static psk2+ccmp'), '正例：现行真值文本通过')
for old in ('v1.0.49 R373 AP WDS_AP dhcp_fallback psk2',
            'v1.0.54 R384 AP WDS_AP static psk2+ccmp',
            'v1.0.54 R384 AP_WIFI WDS-Z dhcp_fallback psk2+ccmp'):
    ck(not truth_ok(old), '负例：含旧值的文本必判红 → ' + old[:44])

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail:
    print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
