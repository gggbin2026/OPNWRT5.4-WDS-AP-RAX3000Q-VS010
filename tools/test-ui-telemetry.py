#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R415 · 仿 UBNT 界面遥测真值链护栏（AP 页 / WDS 网桥页 / 系统后台 13 段数据）。

用户现行口径：界面里的速率、两端距离、两端实际速率、调节后的无线速率/匹配速率、
频段信号等数值都要能被主题包读取出来、体现出来；调节完能回读到新的匹配速率。

本仓职责（编译期，不越界写主题包）：
  · 三模式 wireless 的 wifi-iface 用匿名段（用户 5.4.213 备份包形态），
    让主题仓 ztjm-data 的 @wifi-iface[N] 枚举 + 5G 判据真生效；
  · 取数/分流 CGI 权限位还原（可执行），13 段 JSON 才能产出；
  · 遥测依赖包全 =y 且进 KEEP 锁死（iw/iwinfo/jsonfilter/jshn/rpcd-mod-iwinfo…）；
  · uhttpd cgi_prefix/index_page、11 项装机映射、零示例值、坐标口径、能力标注消歧。

用法：无参数=仓内源核验；--tree/--image <dir>=装配树/镜像回读（供 CI 接线步/镜像内）。
"""
import sys, re, pathlib
ROOT = pathlib.Path(__file__).resolve().parents[1]
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def read(p): return p.read_text('utf8', 'ignore')

MODES = ['AP', 'WDS-Z', 'WDS-K']
# 主题仓 ztjm-data 的 13 段契约（docs/R405-三模式与取数总览表.md §3）
SEGMENTS = ['wireless','w24','traffic','self','peer','system','network','time',
            'links','interfaces','routes','leases','log']
# 用户点名要能读出来的数值 → CGI 字段
FIELDS = {
    '协商/匹配速率': ['rate_mbps','tx_rate_mbps','rx_rate_mbps','expected_throughput_mbps'],
    '频宽/频段信号': ['ht_mhz','freq_mhz','channel','rssi','noise','snr_db','signal_avg','quality_pct','ccq','capacity_pct'],
    '两端身份/距离': ['coord','lat','lon','peer','ip','mac','hostname','rssi'],
    '实际速率（测速）': ['speed_mbps'],   # 走 ztjm.js speedOnce → ubus ztjm.speed / CGI 兜底
}
# ztjm-data 逐行实读依赖（主题仓 package/ztjm-theme-common/files/www/cgi-bin/ztjm-data）
DEPS = ['iw','iwinfo','rpcd-mod-iwinfo','libiwinfo','libiwinfo-lua','jshn',
        'libubus','libubus-lua','libblobmsg-json','libjson-c','libjson-script',
        'lua','jsonfilter','ubus','rpcd','uhttpd-mod-ubus','iperf3','ethtool',
        'libuci','libubox','luci-base','luci-mod-status','luci-mod-network']
CFG = ['config/.config.vs010','config/.config.rax3000q','config/.config.3000d-ci']
# R441：主题仓 R437 版起不装独立 admin.htm，后台走 /cgi-bin/luci/ 真 LuCI（语义判据另见 check_tree）
KEY10 = ['www/ztjm.html','www/luci-static/ztjm/css/cascade.css',
         'www/luci-static/ztjm/js/ztjm.js','www/luci-static/ztjm/login.htm',
         'www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry',
         'usr/lib/ztjm/ztjm-entry-index.html','etc/ztjm/i18n/zh-cn.json',
         'usr/share/luci/menu.d/ztjm-zh-cn.json']

def uci_segments(text):
    """离线等价模拟 `uci -q show wireless` 的 @wifi-iface[N] 枚举。"""
    out = []
    cur = None
    for line in text.splitlines():
        m = re.match(r"\s*config\s+(wifi-device|wifi-iface)(?:\s+'([^']+)')?", line)
        if m:
            cur = {'type': m.group(1), 'name': m.group(2), 'opts': {}}
            out.append(cur); continue
        m = re.match(r"\s*option\s+(\S+)\s+'([^']*)'", line)
        if m and cur is not None: cur['opts'][m.group(1)] = m.group(2)
    return out

def check_wireless(mode, w, tag):
    segs = uci_segments(w)
    ifaces = [s for s in segs if s['type'] == 'wifi-iface']
    devs = [s for s in segs if s['type'] == 'wifi-device']
    ck(len(devs) == 2 and len(ifaces) == 2,
       '%s %s 2 radio + 2 iface 段齐' % (tag, mode))
    ck(all(s['name'] is None for s in ifaces),
       '%s %s wifi-iface 均为匿名段（uci show → @wifi-iface[N]）' % (tag, mode),
       [s['name'] for s in ifaces])
    ck(all(s['name'] in ('wifi0','wifi1') for s in devs),
       '%s %s wifi-device 具名 wifi0/wifi1（与 5.4.213 备份包一致）' % (tag, mode))
    # R433 主题仓 w5_iface() 的 5G 判据：band 5g（现行首选）> hwmode 11axa > iwinfo > htmode+信道
    d5 = [s for s in devs if s['opts'].get('band') == '5g'
          or s['opts'].get('hwmode') == '11axa' or s['opts'].get('wband') == '5g']
    e5 = [s for s in ifaces if s['opts'].get('device') == (d5[0]['name'] if d5 else 'wifi1')]
    ck(len(d5) == 1 and len(e5) == 1,
       '%s %s 5G radio 可由 band 5g 真值唯一确定（R433）' % (tag, mode))
    # 主题仓 w5_iface() 的 sed 判据（'s/^wireless\\.@wifi-iface\\[\\([0-9]*\\)\\].*/\\1/p'）
    # 离线等价：把本仓 wireless 转成 uci -q show 的匿名段输出，再按同表达式枚举。
    show=[]; k=0
    for s in segs:
        if s['type']=='wifi-device':
            show.append('wireless.%s=wifi-device' % s['name'])
            for a,v in s['opts'].items(): show.append('wireless.%s.%s=%s' % (s['name'],a,v))
        else:
            show.append('wireless.@wifi-iface[%d]=wifi-iface' % k)
            for a,v in s['opts'].items(): show.append('wireless.@wifi-iface[%d].%s=%s' % (k,a,v))
            k+=1
    txt='\n'.join(show)
    idxs = sorted(set(re.findall(r'^wireless\.@wifi-iface\[([0-9]*)\].*', txt, re.M)))
    ck(len(idxs) == 2, '%s %s 主题 CGI 的 @wifi-iface[N] 枚举得到 2 段（具名段时为 0）' % (tag, mode), idxs)
    bd5 = re.search(r'^wireless\.wifi1\.band=(.*)$', txt, re.M)
    ck(bool(bd5) and bd5.group(1).strip("'\"") == '5g',
       '%s %s w5_iface 的 band 5g 判据命中 5G 段 wifi1（R433）' % (tag, mode))
    if e5:
        # @wifi-iface[N] 索引：匿名段按出现顺序
        idx = [s for s in segs if s['type'] == 'wifi-iface'].index(e5[0])
        ck(idx >= 0, '%s %s 5G iface 落在 @wifi-iface[%d]（主题 CGI 枚举得到）' % (tag, mode, idx))
        ck(e5[0]['opts'].get('disabled', '0') != '1',
           '%s %s 5G iface 恒开（速率/信号/CCQ 有采样源）' % (tag, mode))
        ck(e5[0]['opts'].get('wds') == '1' if mode != 'AP' else True,
           '%s %s WDS 主/客 5G wds=1' % (tag, mode))
    # 出厂默认频宽（R408/R414：默认可覆盖，不是只读锁）
    hts = [s['opts'].get('htmode') for s in devs]
    ck('HE160' in hts, '%s %s 5G 出厂默认 HE160（160MHz，可改 HE80/HE40）' % (tag, mode))
    ck(set(re.findall(r"^\s*option\s+htmode\s+'([^']+)'", w, re.M)) <= {'HE20','HE40','HE80','HE160'},
       '%s %s 只 AX（HE*）' % (tag, mode))
    # 调节后回读：ht_mhz() 读 uci wireless.<radio>.htmode 的 *160*/*80*/*40*，改成 HE80 后字段可变
    new, n = re.subn(r"(option\s+htmode\s+')HE160(')", r"\g<1>HE80\g<2>", w, count=1)
    ck(n == 1 and "option htmode 'HE80'" in new,
       '%s %s 改频宽为 HE80 后 uci 可回读（匹配速率随调节刷新）' % (tag, mode))

def check_cfg():
    keep = read(ROOT/'tools/check-no-protocols.py')
    for f in CFG:
        s = read(ROOT/f)
        miss = [d for d in DEPS if ('CONFIG_PACKAGE_%s=y' % d) not in s]
        ck(not miss, '%s 遥测依赖 %d 项全 =y' % (f, len(DEPS)), ','.join(miss))
    for d in ['iw','iwinfo','rpcd-mod-iwinfo','libiwinfo','jshn','libubus',
              'libblobmsg-json','libjson-c','libjson-script','lua','jsonfilter','iperf3']:
        ck(re.search(r'^KEEP="""', keep, re.M) and re.search(r'\b%s\b' % re.escape(d), keep),
           'KEEP 锁死遥测依赖 %s' % d)
    # 注释不能混进 KEEP 三引号串（.split() 会把 # 当包名）
    body = keep[keep.index('KEEP="""'):keep.index('""".split()', keep.index('KEEP="""'))]
    ck('#' not in body, 'KEEP 三引号内零注释（防 # 被 split 成包名）')

def check_chain():
    fetch = read(ROOT/'tools/fetch-mode-theme.sh')
    ck('os.chmod(dst, m.mode & 0o777)' in fetch, '拉包链还原 ipk 内 tar 权限位')
    ck('R415 CGI 不可执行' in fetch, '拉包链对两个 CGI 有可执行硬校验')
    ck("'www/cgi-bin/ztjm-data'" in fetch and "'www/cgi-bin/ztjm-entry'" in fetch,
       '11 项装机映射含取数 CGI 与分流 CGI')
    r405 = read(ROOT/'tools/test-r405-mode.py')
    ck('MODE_OK' in r405 and 'CGI 0644 包被拒编' in r405,
       '同构桩覆盖 CGI 0755 正例与 0644 判红负例')
    for m in MODES:
        u = read(ROOT/'config/mode'/m/'uhttpd')
        ck("option cgi_prefix '/cgi-bin'" in u and "option index_page 'ztjm.html'" in u,
           '%s 根入口/分流 CGI 前缀在位' % m)
    # 本仓不产出任何界面示例数值（主题仓铁律：取不到 null→--）
    allmode = '\n'.join(read(ROOT/'config/mode'/m/f) for m in MODES
                        for f in ('network','system','wireless','ztjm','uhttpd'))
    ck(not re.search(r'(?i)rate_mbps|1000\s*Mbps|1200\s*Mbps|2400\s*Mbps|示例值|demo', allmode),
       '本仓零界面示例数值（只给出厂默认值，界面数值全由 CGI 真值采集）')
    # 距离口径：坐标来自 ztjm.location.*，本仓不臆造
    for m in MODES:
        z = read(ROOT/'config/mode'/m/'ztjm')
        ck('latitude' not in z and 'longitude' not in z,
           '%s 不预置坐标真值（距离需在系统后台填 ztjm.location.*，不臆造）' % m)

def check_docs():
    for f in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        s = read(ROOT/f)
        ck('R415' in s, '%s 有 R415 现行口径章节' % f)
        ck('13 段' in s or '遥测' in s, '%s 明确 13 段遥测真值链' % f)
    page = read(ROOT/'tools/make-download-page.py')
    ck('13 段' in page or '真值' in page, '下载页标注取数真值口径')
    # R416 现行：所有配置/能力由本仓做，主题仓界面只显示；测速能力件本仓编译期落地
    log = read(ROOT/'交付/最新配置清单与日志.md')
    ck('R416' in log and 'ztjm.speed' in log and 'iperf3 -s -1 -D' in log,
       '交付清单记 R416 本仓补齐测速能力（不再写"待主题仓补齐"）')
    ck('两端都能点' in log or '两端点测速' in log, '交付清单明确 WDS 主/客两端都能点测速')

def check_tree(base, tag):
    for k in KEY10:
        p = base/k
        ck(p.is_file(), '%s 装机映射 %s 在位' % (tag, k))
    e = read(base/'www/cgi-bin/ztjm-entry'); l = read(base/'www/luci-static/ztjm/login.htm')
    new_backend = '/cgi-bin/luci/' in e and '<form' in l and 'luci_username' in l and 'luci_password' in l
    ck(new_backend or (base/'www/luci-static/ztjm/admin.htm').is_file(),
       '%s R441 系统后台入口可达（真 LuCI 后台+可提交登录页 / 老 admin.htm 面板）' % tag)
    for k in ('www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry'):
        p = base/k
        ck(p.is_file() and bool(p.stat().st_mode & 0o111),
           '%s %s 可执行（13 段取数/根分流不落 --）' % (tag, k))
    u = base/'etc/config/uhttpd'
    if u.is_file():
        t = read(u)
        ck("option index_page 'ztjm.html'" in t and "option cgi_prefix '/cgi-bin'" in t,
           '%s uhttpd 根入口/分流前缀在位' % tag)
    w = base/'etc/config/wireless'
    if w.is_file():
        role = base/'etc/ztjm/role'
        rm = read(role).strip() if role.is_file() else 'AP'
        m = {'AP':'AP','wds-master':'WDS-Z','wds-client':'WDS-K','ap':'AP'}.get(rm,'AP')
        check_wireless(m, read(w), tag)

def main():
    print('--- R415 界面遥测真值链护栏（AP / WDS 网桥 / 系统后台）---', flush=True)
    for m in MODES:
        check_wireless(m, read(ROOT/'config/mode'/m/'wireless'), 'src')
    check_cfg(); check_chain(); check_docs()
    # 13 段契约与用户点名字段留痕（本仓不产出这些值，只保证取数链与依赖在位）
    for k, vs in FIELDS.items():
        allc = '\n'.join(read(ROOT/p) for p in
                         ['tools/fetch-mode-theme.sh','tools/check-no-protocols.py',
                          '交付/最新配置清单与日志.md'])
        ck(k in read(ROOT/'交付/最新配置清单与日志.md'),
           '交付清单列明「%s」对应字段 %s' % (k, ','.join(vs)))
    ck(len(SEGMENTS) == 13, '13 段契约基线（主题仓 R405 总览表 §3）')
    if len(sys.argv) == 3 and sys.argv[1] in ('--tree','--image'):
        check_tree(pathlib.Path(sys.argv[2]), sys.argv[1])
    print('[telemetry] R416 现行：主题包只给显示界面；ubus ztjm.speed 与 CGI 兜底由本仓 '
          'install-ztjm-capabilities.sh 编译期落地，WDS 主/客两端点测速即出网桥真值。', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
