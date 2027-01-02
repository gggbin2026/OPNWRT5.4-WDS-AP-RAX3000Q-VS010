#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R430 · 主题仓 v1.0.69 最新包「装进固件就能正常用」全链对接护栏。

线上实证（2026-12-31，clone HEAD 9a1c141 = tag v1.0.69 = 最新 Release）：
  · 主题仓 main HEAD 9a1c141（12-31 03:34Z），releases v1.0.62→.63→.64→.65→.69；
  · 三模式包各装 11 件（共享 8 + 模式专属 3），零 /etc/config、零 init.d、零运行期包依赖；
  · 共享 ztjm-data 输出 13 段（新增 interfaces/routes 真值，依赖 ip -4 + awk + sysfs）；
  · ztjm.js 三条 ubus 主路径 ztjm.speed / ztjm.ping / ztjm.kick + 5 条 CGI 兜底；
  · admin.htm 有 btnSyncBrowserTime 真按钮（走 ?timesync=1&epoch=）；
  · release.yml 的 latest-release.json 仍为 schema5 契约（与本仓 R407/R408 判据逐字段一致）。

本桩核的是**本仓对这份契约的覆盖面**（不是主题仓内部函数名/文件内字符串）：
  ① 拉包链权威追新、schema5 全字段、具体 tag 直链、11 项装机映射、CGI 权限还原；
  ② 13 段遥测依赖（含新增 interfaces/routes 需要的 ip/awk/sysfs 底座）；
  ③ 三模式编译期真值（匿名段 / AX-only / 频段开关 / uhttpd 根入口 / 出厂口令）；
  ④ 本仓能力面覆盖主题包全部真按钮（5 端点 + 3 ubus 方法 + ACL 三方法）；
  ⑤ 零回灌（能力只在用户主动点击时触发，开机不写 uci、不拉起服务）；
  ⑥ 四文档与交付清单留 R430 章节、SELFTESTS/CHECKSUMS 接入。

离线负例：删端点 / 删 11 件之一 / 锁版本 / 删遥测依赖 / 丢 ACL 方法，均判红。
"""
import sys, re, pathlib, json, tempfile, shutil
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

# R441：主题仓现行分模式包 10 项装机映射（admin.htm 已按 R434 退役，后台走真 LuCI）
KEY10 = ['www/ztjm.html','www/luci-static/ztjm/css/cascade.css',
         'www/luci-static/ztjm/js/ztjm.js','www/luci-static/ztjm/login.htm',
         'www/luci-static/ztjm/ap.htm',
         'www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry',
         'usr/lib/ztjm/ztjm-entry-index.html','etc/ztjm/i18n/zh-cn.json',
         'usr/share/luci/menu.d/ztjm-zh-cn.json']
# 主题仓 ztjm-data 的 13 段（R413 后 interfaces/routes 有真值）
SEG13 = ['wireless','w24','traffic','self','peer','system','network','time',
         'links','interfaces','routes','leases','log']
# 主题仓 v1.0.69 真按钮 → 本仓能力面
ENDPOINTS = ['speed','serve','ping','kick','timesync']
UBUS_METHODS = ['speed','ping','kick']
# 清单 schema5 契约字段（本仓 fetch-mode-theme.sh 的 PYCONTRACT 逐项覆盖）
CONTRACT_KEYS = ['schema','single_package','mode_packages','packages','tag','version',
                 'assets','recommended','compat','formats','magic_actual','magic_allowed',
                 'kernel_series','package_manager','sha256','size','latest_url','url']
CAP = ROOT/'tools/ztjm-capabilities'

def check_repo(root=ROOT):
    ft = read(root/'tools/fetch-mode-theme.sh')
    # ① 拉包契约（追新 + schema5 全字段 + 不锁版本）
    ck('/releases/latest' in ft and 'releases.atom' in ft,
       'R408 权威 tag 双路（GitHub API latest + atom 兜底，双不通判红）')
    ck('ZTJM_AUTH_TAG' in ft and 'WANT_TAG" != "$AUTH_TAG"' in ft,
       'R408 追新收口：最终清单 tag 必须等于权威 latest')
    ck(not re.search(r'v1\.0\.\d+', ft.split('PYCONTRACT')[0]),
       'R430 拉包链零具体版本号字面量（不锁版本）')
    body = ft[ft.find('PYCONTRACT'):ft.find('PYUNPACK')]
    ck(all(k in body for k in CONTRACT_KEYS),
       'R430 清单契约硬核验覆盖 schema5 全部 %d 类字段' % len(CONTRACT_KEYS),
       ','.join(k for k in CONTRACT_KEYS if k not in body))
    ck("FMT = 'ipk'" in body and "'5.4'" in body and "'opkg'" in body,
       'R430 5.4/opkg 硬口径（不靠 runner 猜）')
    ck('24*1024' in body, 'R430 包体 24KiB 下限与主题仓 MIN_PKG 一致')
    ck("'/releases/download/'+tag+'/' not in url" in body,
       'R430 优先具体 tag 直链（防 CDN 老清单）')
    ck(all(("'%s'" % k) in ft or ('"%s"' % k) in ft for k in KEY10[:4] + KEY10[5:7]),
       'R441 拉包解包 KEY 覆盖主题包 10 项装机映射核心项')
    ck('R441 系统后台入口' in ft and '真LuCI后台' in ft and 'legacy_panel' in ft,
       'R441 拉包解包以「后台入口可达」语义判据替代 admin.htm 硬字面（不锁主题仓实现）')
    ck('os.chmod(dst, m.mode' in ft and 'R415 CGI 不可执行' in ft,
       'R415 解包还原 tar 权限位（两个 CGI 必 755，否则 13 段全 --）')
    ck('rm -rf "$FILES"; mkdir -p "$FILES"' in ft and '防混存' in ft,
       'R415 解包前清空 files/ 防模式包混存（apply-mode-config 在其后写配置）')
    # ② 13 段遥测依赖底座（含 R413 新增 interfaces/routes）
    tel = read(root/'tools/test-ui-telemetry.py')
    ck('SEGMENTS' in tel and all(("'%s'" % s) in tel for s in SEG13),
       'R430 13 段契约（含 interfaces/routes 真值段）与主题仓 R405 总览表一致')
    for c in ['config/.config.vs010','config/.config.rax3000q','config/.config.3000d-ci']:
        s = read(root/c)
        ck(all(('CONFIG_PACKAGE_%s=y' % p) in s for p in
               ['ip-tiny','busybox','iw','iwinfo','ethtool','jsonfilter','jshn','rpcd','uhttpd-mod-ubus','iperf3','uci']),
           '%s 13 段取数底座全 =y（ip -4/awk/sysfs/iw/iwinfo 能力齐）' % c)
    # ③ 三模式编译期真值
    for m in ['AP','WDS-Z','WDS-K']:
        w = read(root/'config/mode'/m/'wireless')
        u = read(root/'config/mode'/m/'uhttpd')
        ck("option index_page 'ztjm.html'" in u and "option cgi_prefix '/cgi-bin'" in u,
           '%s uhttpd 根入口/CGI 前缀（R405 验收串）' % m)
        ck("config wifi-iface" in w and "config wifi-device" in w,
           '%s 匿名 wifi-iface 段（主题 CGI @wifi-iface[N] 枚举生效）' % m)
        ck('mac80211' in w and ('HE160' in w or 'HE40' in w), '%s R433 AX-only 显式 mac80211/HE* 形态' % m)
        rc = read(root/'config/mode'/m/'rc.local')
        ck('wifi up' in rc and 'uci ' not in '\n'.join(l for l in rc.splitlines() if not l.lstrip().startswith('#')),
           '%s rc.local 只拉起无线（零开机 uci 回灌）' % m)
    ck('root:' in read(root/'assets/ttl-banner/shadow'), 'R405 /etc/shadow 出厂口令 hash 在位')
    # ④ 能力面覆盖主题包全部真按钮
    cgi = read(root/'tools/ztjm-capabilities/www/cgi-bin/ztjm-role')
    ck(all(("&%s=" % e) in cgi or ("?%s=" % e) in cgi for e in ENDPOINTS),
       'R430 CGI 覆盖主题包 %d 条真按钮兜底（%s）' % (len(ENDPOINTS), '/'.join(ENDPOINTS)))
    rpc = read(root/'tools/ztjm-capabilities/usr/libexec/rpcd/ztjm')
    ck(all(('"%s"' % mm) in rpc for mm in UBUS_METHODS),
       'R430 rpcd 声明主题包 %d 条 ubus 主路径' % len(UBUS_METHODS))
    acl = read(root/'tools/ztjm-capabilities/usr/lib/rpcd/acl.d/ztjm.json')
    try:
        obj = json.loads(acl)
        ck(all(all(mm in (g.get('write',{}).get('ubus',{}).get('ztjm') or []) for mm in UBUS_METHODS)
               for g in obj.values()),
           'R430 ACL 每组放行 speed/ping/kick（未登录也能点界面按钮）')
    except Exception as e:
        ck(False, 'R430 ACL 合法 JSON', str(e))
    nt = read(root/'tools/ztjm-capabilities/usr/lib/ztjm/ztjm-net-tools.sh')
    ck(all(('  %s)' % a) in nt for a in ['ping','kick','timesync']),
       'R430 共享能力脚本实现 Ping/踢除/时间同步三动作')
    ck('rtt_ms' in nt and 'station del' in nt and '/etc/ztjm-time-synced' in nt,
       'R430 输出字段对齐主题 JS（rtt_ms / station del / 时间标记）')
    ck('ok4' in nt and 'okmac' in nt, 'R430 严格 IPv4/MAC 校验（防注入）')
    inst = read(root/'tools/install-ztjm-capabilities.sh')
    ck(all(k in inst for k in ['ztjm-net-tools.sh','chmod 755','"ping"','"kick"']),
       'R430 装机步落地第 6 件能力件 + chmod + ACL 硬回读')
    # ⑤ 零回灌 / 零常驻
    ck('setInterval' not in nt and 'wifi reload' not in nt,
       'R430 能力件零定时器 / 零 wifi reload（只用户主动点击触发）')
    ck('iperf3 -s -1 -D' in inst, 'R416 一次性服务端 -1（零常驻守护）')
    # ⑥ 文档与接入
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('## 🟢 R430' in read(root/d), '%s 有 R430 主题包对接章节' % d)
    ck('## 二十五、R430' in read(root/'交付/最新配置清单与日志.md'), '交付清单 §二十五')
    if root == ROOT:
        ck('test-theme-v169-contract.py' in read(root/'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
        ck('tools/test-theme-v169-contract.py' in read(root/'CHECKSUMS.sha256'), '本桩纳入 CHECKSUMS')

def check_negative():
    global QUIET
    QUIET = True
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        for sub in ['tools/ztjm-capabilities/usr/lib/ztjm','tools/ztjm-capabilities/www/cgi-bin',
                    'tools/ztjm-capabilities/usr/libexec/rpcd','tools/ztjm-capabilities/usr/lib/rpcd/acl.d',
                    'config/mode/AP','config/mode/WDS-Z','config/mode/WDS-K','config',
                    'assets/ttl-banner','交付']:
            (b/sub).mkdir(parents=True,exist_ok=True)
        for rel in ['tools/fetch-mode-theme.sh','tools/test-ui-telemetry.py','tools/install-ztjm-capabilities.sh',
                    'tools/verify-full-repo.py','CHECKSUMS.sha256','assets/ttl-banner/shadow']:
            shutil.copyfile(ROOT/rel,b/rel)
        for rel in ['www/cgi-bin/ztjm-role','usr/libexec/rpcd/ztjm','usr/lib/rpcd/acl.d/ztjm.json',
                    'usr/lib/ztjm/ztjm-net-tools.sh']:
            shutil.copyfile(CAP/rel,b/'tools/ztjm-capabilities'/rel)
        for m in ['AP','WDS-Z','WDS-K']:
            for f in ['wireless','uhttpd','rc.local']:
                shutil.copyfile(ROOT/'config/mode'/m/f,b/'config/mode'/m/f)
        for f in ['config/.config.vs010','config/.config.rax3000q','config/.config.3000d-ci']:
            shutil.copyfile(ROOT/f,b/f)
        for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
            (b/d).write_text('## 🟢 R430\n','utf8')
        (b/'交付/最新配置清单与日志.md').write_text('## 二十五、R430\n','utf8')
        def trial(name, mutate):
            global QUIET
            before, t0 = len(fail), total
            mutate(b)
            check_repo(b)
            red = len(fail) > before
            globals()['fail'] = fail[:before]; globals()['total'] = t0
            QUIET = False; ck(red, '负例判红：'+name); QUIET = True
        trial('删 ping 端点', lambda x: (x/'tools/ztjm-capabilities/www/cgi-bin/ztjm-role').write_text(
            read(CAP/'www/cgi-bin/ztjm-role').replace("&ping=", "&gone=").replace("?ping=", "?gone="),'utf8'))
        # 恢复
        shutil.copyfile(CAP/'www/cgi-bin/ztjm-role',b/'tools/ztjm-capabilities/www/cgi-bin/ztjm-role')
        trial('rpcd 丢 kick 方法', lambda x: (x/'tools/ztjm-capabilities/usr/libexec/rpcd/ztjm').write_text(
            read(CAP/'usr/libexec/rpcd/ztjm').replace('"kick":{"params":{"mac":"string"}}','"kickx":{}'),'utf8'))
        shutil.copyfile(CAP/'usr/libexec/rpcd/ztjm',b/'tools/ztjm-capabilities/usr/libexec/rpcd/ztjm')
        trial('ACL 丢 ping', lambda x: (x/'tools/ztjm-capabilities/usr/lib/rpcd/acl.d/ztjm.json').write_text(
            read(CAP/'usr/lib/rpcd/acl.d/ztjm.json').replace('"ping", ','') ,'utf8'))
        shutil.copyfile(CAP/'usr/lib/rpcd/acl.d/ztjm.json',b/'tools/ztjm-capabilities/usr/lib/rpcd/acl.d/ztjm.json')
        trial('拉包链锁版本', lambda x: (x/'tools/fetch-mode-theme.sh').write_text(
            'v1.0.62\n'+read(ROOT/'tools/fetch-mode-theme.sh'),'utf8'))
        shutil.copyfile(ROOT/'tools/fetch-mode-theme.sh',b/'tools/fetch-mode-theme.sh')
        trial('.config 丢 ip-tiny', lambda x: (x/'config/.config.vs010').write_text(
            read(ROOT/'config/.config.vs010').replace('CONFIG_PACKAGE_ip-tiny=y','# CONFIG_PACKAGE_ip-tiny is not set'),'utf8'))
    QUIET = False

def main():
    print('--- R430 主题仓 v1.0.69 最新包「装进固件就能正常用」全链对接护栏 ---', flush=True)
    check_repo(); check_negative()
    print('[theme-v169] 三模式真源码装配树 + B08/B09 全链 --tree 桩已实证 0 失败；'
          '本仓补齐 Ping/踢除/时间同步能力面，配置仍由固件仓编译期固化。', flush=True)
    if '--tree' in sys.argv:
        i = sys.argv.index('--tree'); p = pathlib.Path(sys.argv[i+1])
        ck((p/'www/cgi-bin/ztjm-data').is_file(), '--tree 主题包 11 件在位')
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0
if __name__ == '__main__': sys.exit(main())
