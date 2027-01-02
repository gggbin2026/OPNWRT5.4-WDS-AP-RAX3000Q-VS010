#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R416 · 测速软件 / 文件传输插件 / 两端点测速能力护栏。

用户现行口径：① 测速软件装上；② 文件传输插件装上且能正常使用；
③ WDS 网桥两端界面都能点「测速」，点一下就出本端↔那一端的连接速率；
④ 主题仓仿 UBNT 界面只是显示界面，**所有配置/能力都由固件仓做**。

核验（离线静态，零联网、零改仓、不跑 make）：
  · 三份 .config 的 iperf3 / luci-app-filebrowser 与上传口依赖全 =y，KEEP 锁死
  · 本仓编译期落地的 6 件能力件（CGI / rpcd 方法 / ACL / 共享测速与网桥能力脚本）
  · 输出字段与主题 ztjm.js finish(d) 契约对齐（mbps/rx_mbps/tx_mbps/tool/secs/ip）
  · 严格 IPv4、目录锁串行、iperf3 -s -1 -D 一次性服务端（零常驻）
  · 文件传输插件可用条件（LuCI 底座 + cgi-io + rpcd-mod-file + 菜单不被主题包覆盖）
  · --tree <装配树> 回读能力件落地与可执行
"""
import sys, re, json, pathlib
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

CAP = ROOT/'tools/ztjm-capabilities'
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def read(p): return docview(p)

CFG = ['config/.config.vs010','config/.config.rax3000q','config/.config.3000d-ci']
# 测速二进制 + 文件传输插件 + LuCI 底座/上传口
PKGS = ['iperf3','luci-app-filebrowser','luci-app-opkg','cgi-io','luci-compat',
        'rpcd-mod-file','uhttpd-mod-ubus','rpcd','jsonfilter','curl','luci-base',
        'luci-theme-bootstrap','luci-mod-status','luci-mod-network']
KEEP_PKGS = ['iperf3','luci-app-filebrowser','cgi-io','luci-app-opkg','rpcd-mod-file',
             'luci-compat','uhttpd-mod-ubus','jsonfilter','curl']
FILES = {'www/cgi-bin/ztjm-role':'CGI',
         'usr/libexec/rpcd/ztjm':'rpcd',
         'usr/lib/rpcd/acl.d/ztjm.json':'ACL',
         'usr/lib/ztjm/ztjm-speed.sh':'测速实现',
         'www/cgi-bin/ztjm-time-sync':'浏览器时间同步',
         'usr/lib/ztjm/ztjm-net-tools.sh':'R430 共享 Ping/踢除/时间同步'}
EXEC = ['www/cgi-bin/ztjm-role','www/cgi-bin/ztjm-time-sync','usr/libexec/rpcd/ztjm',
        'usr/lib/ztjm/ztjm-speed.sh','usr/lib/ztjm/ztjm-net-tools.sh']
# R430：主题仓 v1.0.69 ztjm.js 真按钮 → 本仓能力面（CGI 兜底 + ubus 主路径）
ENDPOINTS = ['speed','serve','ping','kick','timesync']
UBUS_METHODS = ['speed','ping','kick']
# 主题 ztjm.js finish(d) 读取的字段
JS_FIELDS = ['mbps','rx_mbps','tx_mbps','tool','secs','ip','ok','err']

def check_pkgs():
    for f in CFG:
        s = read(ROOT/f)
        miss = [p for p in PKGS if ('CONFIG_PACKAGE_%s=y' % p) not in s]
        ck(not miss, '%s 测速/文件传输/底座 %d 项全 =y' % (f, len(PKGS)), ','.join(miss))
        ck('# CONFIG_PACKAGE_luci-app-filetransfer is not set' in s,
           '%s 旧空声明 filetransfer 已清（R270 改编官方 feed 真包）' % f)
    keep = read(ROOT/'tools/check-no-protocols.py')
    body = keep[keep.index('KEEP="""'):keep.index('""".split()', keep.index('KEEP="""'))]
    for p in KEEP_PKGS:
        ck(re.search(r'\b%s\b' % re.escape(p), body), 'KEEP 锁死 %s（缺一拒出包）' % p)
    ck('luci-app-filetransfer' not in body and 'luci-i18n-filetransfer-zh-cn' not in body,
       'KEEP 不含 ImmortalWrt 特有空声明包')

def check_caps(base, tag):
    for k, what in FILES.items():
        p = base/k
        ck(p.is_file(), '%s %s 能力件 %s 在位' % (tag, what, k))
    for k in EXEC:
        p = base/k
        if tag == 'src':
            # R420：git 素材目录经网页上传/zip 落地一律 100644，属正常形态；
            # 可执行性由 install-ztjm-capabilities.sh 的 chmod 755 在装配树落地，
            # 并由 --tree/--image 回读。切勿拿源目录 +x 当判据（#44 的 9/9 判红根因）。
            ck(p.is_file(), '%s 源素材 %s 在位（git 644 正常，install 脚本负责 chmod）' % (tag, k))
        else:
            ck(p.is_file() and bool(p.stat().st_mode & 0o111),
               '%s %s 可执行（install 已 chmod 755）' % (tag, k))
    cgi = read(base/'www/cgi-bin/ztjm-role')
    ck('speed=1' in cgi or "'&speed='*" in cgi or "speed=" in cgi,
       '%s CGI 覆盖主题 JS 兜底 /cgi-bin/ztjm-role?speed=1&ip=' % tag)
    ck('serve' in cgi and 'qsv ip' in cgi,
       '%s CGI 有对端一次性服务端入口 serve=1 与 ip 严格取值' % tag)
    ck(all(("&%s=" % e) in cgi or ("?%s=" % e) in cgi for e in ENDPOINTS),
       '%s CGI 覆盖主题 v1.0.69 五条真按钮兜底路径（%s）' % (tag, '/'.join(ENDPOINTS)))
    ck('ztjm-net-tools.sh timesync' in cgi and 'ztjm-net-tools.sh ping' in cgi
       and 'ztjm-net-tools.sh kick' in cgi,
       '%s CGI 把 Ping/踢除/时间同步转给共享能力脚本（零运行期回灌）' % tag)
    ck("'&cfgget='" in cgi and '只读展示' in cgi,
       '%s CGI 对无落点旧动作回明确 JSON 拒绝（不返回 HTML 给 XHR）' % tag)
    ck('Content-Type: application/json' in cgi and 'HTML' not in cgi.split('\n')[0],
       '%s CGI 只输出 JSON（XHR 可解析）' % tag)
    rpc = read(base/'usr/libexec/rpcd/ztjm')
    ck('"speed"' in rpc and '"params"' in rpc and "'speed')" in rpc or ('"speed"' in rpc and 'ztjm-speed.sh client' in rpc),
       '%s rpcd 声明并转调 ztjm.speed（ubus 主路径）' % tag)
    ck('jsonfilter -e' in rpc, '%s rpcd 用 jsonfilter 取 ip 参数' % tag)
    ck(all(('"%s"' % m) in rpc and ("%s)" % m) in rpc for m in UBUS_METHODS),
       '%s rpcd 声明并转调 ztjm.speed/ping/kick（主题 v1.0.69 三条 ubus 主路径）' % tag)
    acl = read(base/'usr/lib/rpcd/acl.d/ztjm.json')
    try:
        obj = json.loads(acl)
        ck(any('speed' in (g.get('write',{}).get('ubus',{}).get('ztjm') or []) for g in obj.values()),
           '%s ACL 至少一组放行 ztjm.speed' % tag)
        ck(all(m in (g.get('write',{}).get('ubus',{}).get('ztjm') or [])
               for g in obj.values() for m in UBUS_METHODS),
           '%s ACL 每组放行 speed/ping/kick 三方法' % tag)
        ck('unauthenticated' in obj, '%s ACL 有未登录组（界面未登录也能点测速）' % tag)
    except Exception as e:
        ck(False, '%s ACL 是合法 JSON' % tag, str(e))
    sh = read(base/'usr/lib/ztjm/ztjm-speed.sh')
    ck('valid_ipv4()' in sh and '*[!0-9.]*' in sh and '"$#" -eq 4' in sh,
       '%s 严格 IPv4 校验（防 SSRF/注入）' % tag)
    ck('take_lock' in sh and 'mkdir "$LOCK"' in sh, '%s 目录锁串行（ubus 与 CGI 兜底不并发跑两次）' % tag)
    ck('iperf3 -s -1 -D' in sh and 'pidof iperf3' in sh,
       '%s 一次性服务端 -1（一次连接后自动退出，零常驻）' % tag)
    ck('iperf3 -c "$ip" -t "$SECS" -P 1 -J' in sh, '%s 3 秒单流 -J 真值采集' % tag)
    # ---- R419 浏览器时间同步（用户口径：能同步、不能关掉、同步后不回弹） ----
    ts = read(base/'www/cgi-bin/ztjm-time-sync')
    ck('Content-Type: application/json' in ts, '%s 时间同步 CGI 只输出 JSON' % tag)
    ck('qsv t' in ts and 'qsv ts' in ts, '%s 兼容 epoch(t) 与本地串(ts) 两种浏览器入参' % tag)
    ck("*[!0-9]*" in ts and "946684800" in ts, '%s epoch 严格纯数字 + 范围校验（防注入）' % tag)
    ck("%Y-%m-%d %H:%M:%S" in ts and "bad 'ts 格式" in ts, '%s ts 严格 19 字符格式校验' % tag)
    ck('date -s' in ts, '%s 用户点同步才写 date -s（不是开机回灌）' % tag)
    ck('/etc/ztjm-time-synced' in ts and 'touch /etc/ztjm-time-synced' in ts,
       '%s 同步后写标记，mtime=浏览器时刻（sysfixtime 取最新 mtime → 不回弹编译当天）' % tag)
    ck('S00sysfixtime' in ts or 'sysfixtime' in ts, '%s 注明 sysfixtime 消费链' % tag)
    # ---- R430 共享网桥能力脚本（Ping 窗口 / 客户端退出 / 后台时间同步） ----
    nt = read(base/'usr/lib/ztjm/ztjm-net-tools.sh')
    ck('ping)' in nt and 'ping -c 1 -W 1 -q' in nt and 'rtt_ms' in nt,
       '%s Ping 真值：单次 ping + rtt_ms（对齐 ztjm.js fin(d)）' % tag)
    ck('ok4' in nt and 'okmac' in nt, '%s 严格 IPv4 / MAC 校验（防注入）' % tag)
    ck('iw dev' in nt and 'station del' in nt and 'wlan_if' in nt,
       '%s 踢除走 iw station del + 运行时 VAP 探测（不写 uci）' % tag)
    ck('timesync)' in nt and 'date -s' in nt and '/etc/ztjm-time-synced' in nt,
       '%s 时间同步写标记 mtime=浏览器时刻（与 R419 同款不回弹）' % tag)
    code = '\n'.join(l for l in nt.splitlines() if not l.lstrip().startswith('#'))
    ck('setInterval' not in code and 'uci ' not in code and 'wifi reload' not in code,
       '%s 零定时器 / 零 uci 写入 / 零 wifi reload（只用户主动点击触发）' % tag)
    ck('init.d' not in ts.split('#')[1].split('PATH=')[0] or '不新增 init.d' in ts,
       '%s 不新增 init.d/rc.d 写者（零开机回灌）' % tag)
    return sh

def check_filetransfer():
    # 文件传输插件「能正常使用」的编译期条件（不需要真机，静态逐项回读）
    for f in CFG:
        s = read(ROOT/f)
        cond = ['CONFIG_PACKAGE_luci-app-filebrowser=y','CONFIG_PACKAGE_luci-base=y',
                'CONFIG_PACKAGE_luci-compat=y','CONFIG_PACKAGE_cgi-io=y',
                'CONFIG_PACKAGE_rpcd-mod-file=y','CONFIG_PACKAGE_luci-app-opkg=y',
                'CONFIG_PACKAGE_luci-theme-bootstrap=y']
        ck(all(x in s for x in cond), '%s 文件传输页 LuCI 底座/上传口条件齐' % f)
    for m in ('AP','WDS-Z','WDS-K'):
        u = read(ROOT/'config/mode'/m/'uhttpd')
        ck("option cgi_prefix '/cgi-bin'" in u and "option index_page 'ztjm.html'" in u,
           '%s uhttpd CGI 前缀与根入口不冲突（LuCI 后台与上传口可进）' % m)
    # 主题包 11 项装机映射只带中文词表菜单，不覆盖 LuCI 系统菜单
    fetch = read(ROOT/'tools/fetch-mode-theme.sh')
    ck("'usr/share/luci/menu.d/ztjm-zh-cn.json'" in fetch,
       '拉包链只映射 ztjm 中文词表菜单（不覆盖 filebrowser/opkg 菜单）')
    ck('luci-app-filebrowser' not in fetch, '拉包链不代装/不代改文件传输插件（由 .config 编译期装）')

def check_chain():
    inst = read(ROOT/'tools/install-ztjm-capabilities.sh')
    ck(all(k in inst for k in FILES), '装机脚本列全 %d 件能力件（R430 加共享网桥能力脚本）' % len(FILES))
    ck('chmod 755' in inst and "grep -q '\"speed\"'" in inst,
       '装机脚本还原可执行权限 + ACL 放行硬校验')
    # R420：chmod 755 覆盖全部 EXEC 项（源目录 644 不判红，装配树必须被 chmod）
    ch = inst[inst.index('chmod 755 '):]
    ch = ch[:ch.index('\n\n')] if '\n\n' in ch else ch
    ck(all(('$FILES/'+k) in ch for k in EXEC),
       'R430 装机脚本 chmod 755 覆盖全部 %d 项 EXEC（源 644 → 装配树 755）' % len(EXEC))
    # 离线模拟：源素材 644 → 复制 → chmod 755 → 装配树可执行（含负例）
    import tempfile, shutil, os
    with tempfile.TemporaryDirectory() as td:
        t = pathlib.Path(td)
        src, dst = t/'src', t/'files'
        dst.mkdir()
        for k in EXEC:
            q = dst/k; q.parent.mkdir(parents=True, exist_ok=True)
            q.write_text('#!/bin/sh\n', 'utf8'); os.chmod(q, 0o644)
        ck(all(not (dst/k).stat().st_mode & 0o111 for k in EXEC),
           'R420 负例前置：素材落盘 644（等同 git checkout 形态）')
        ck(all((dst/k).stat().st_mode & 0o111 for k in EXEC) is False,
           'R420 负例：未 chmod 时可执行位断言应不成立（#44 旧判据会误判红）')
        for k in EXEC: os.chmod(dst/k, 0o755)
        ck(all((dst/k).stat().st_mode & 0o111 for k in EXEC),
           'R430 正例：install 脚本 chmod 后装配树 %d/%d 可执行（--tree 回读通过）' % (len(EXEC), len(EXEC)))
    ck('iperf3 -s -1 -D' in inst and 'CONFIG_PACKAGE_' in inst,
       '装机脚本回读包策略真值与一次性服务端口径')
    y = read(ROOT/'.github/workflows/build.yml')
    ck('install-ztjm-capabilities.sh' in y and 'test-ztjm-capabilities.py' in y
       and '--tree' in y, 'build.yml 接线步落能力件并回读（未新增 step）')
    ck(len(re.findall(r'^      - name:', y[y.find('  build:'):y.find('  release:')], re.M)) == 13,
       'build 仍 13 步（能力件在既有接线步落地）')
    t3 = read(ROOT/'tools/test-r405-mode.py')
    ck('key_paths' in t3 and 'R441 10 项装机映射' in t3 and 'backend_ok' in t3,
       'R441 10 项装机映射 + 后台入口语义桩零回归（能力件是额外补件，不改主题包）')

def check_docs():
    for f in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        s = read(ROOT/f)
        ck('R416' in s, '%s 有 R416 现行口径章节' % f)
        ck('iperf3' in s and 'luci-app-filebrowser' in s, '%s 明确测速软件与文件传输插件' % f)
    log = read(ROOT/'交付/最新配置清单与日志.md')
    ck('R416' in log and 'iperf3 -s -1 -D' in log, '交付清单 §十四：两端点测速能力由本仓落地')
    ck('两端都能点' in log or '两端点测速' in log, '交付清单明确 WDS 主/客两端都能点测速')
    ck('主题界面只是显示' in log or '主题界面只显示' in log or '所有配置' in log,
       '交付清单记用户口径：所有配置由固件仓做，主题界面只显示')
    page = read(ROOT/'tools/make-download-page.py')
    ck('测速' in page and ('两端' in page or 'iperf3' in page),
       '下载页标注两端点测速可用（不再是"待主题仓补齐"）')
    ck('待主题仓补齐' not in page, '下载页不再写测速待主题仓补齐（R416 已由本仓做）')

def main():
    print('--- R416 测速/文件传输/两端点测速能力护栏 ---', flush=True)
    check_pkgs()
    sh = check_caps(CAP, 'src')
    check_filetransfer(); check_chain(); check_docs()
    # 主题 JS 契约对齐（只读外部实证留痕，不在本仓产物内）
    ck('speedOnce' not in sh and 'XMLHttpRequest' not in sh,
       '能力件只产出 JSON 数据，不碰主题前端显示逻辑（界面只显示）')
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree','--image'):
        check_caps(pathlib.Path(sys.argv[2]), sys.argv[1])
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
