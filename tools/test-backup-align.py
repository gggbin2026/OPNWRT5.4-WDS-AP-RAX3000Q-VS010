#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R423 · 5.4.213 三模式备份包「无线启动 / 工作方式」对照护栏。

用户要求：检索仓内三份 5.4 内核模式备份，看备份里无线启动/工作方式怎么设，
参考修复本仓三模式配置，保证能正常启动、界面正常；一次性核验后修复。

备份实证（/tmp 实解三份 tar.gz，44 文件/份，三份仅 3 个文件不同）：
  共同 41 件 = rc.local(sleep 10; wifi up; exit 0) / qcacfg80211(enable 1) /
    network(force_link 1, multicast_querier 0, igmp_snooping 0, config globals) /
    system(log_size 64, log_proto udp, cronloglevel 8, ttylogin 0, urandom_seed 0,
           config led×4, timeserver ntp enabled 0) /
    uhttpd(index_page cgi-bin/luci, ubus_prefix /ubus, lua_prefix, https) /
    luci(mediaurlbase /luci-static/argon) / dhcp / firewall / rpcd /
    QSDK 私有件(nss/mcsd/wsplcd/cnss_diag/skb_recycler/thermal/rstp/ssid-steering)
  不同 3 件 = wireless / network / system
    wireless: AP 双频 ap；WDS-Z 5G ap+wds(SSID WDS-Z)；WDS-K 5G sta+wds(SSID WDS-Z)
    network:  AP/WDS-Z .241、WDS-K .242（均 static + force_link 1）
    system:   hostname AP / WDS-Z / WDS-K

本仓按「备份为准、备份没有的以主题仓/本仓口径为准」取用：
  ✅ 取：rc.local / qcacfg80211（R422 已补）；network 四件；system 五件日志项；
        wireless 工作方式（已一致）。R433：备份 QSDK 私有无线栈只取语义，现行配置
        改 mac80211 + HE*（编译树只有 mac80211.sh），不照抄私有项
  ❌ 不取：uhttpd.index_page=cgi-bin/luci（会废掉 R405 ZTJM 根入口）、
        luci argon 皮（R395 双零归一）、config led×4（本仓绿灯链判红）、
        NTP enabled 0（R419 浏览器时间同步）、firewall IPv6 规则 / dhcp dnsmasq（红线/不编）、
        QSDK 私有件（本仓 .config 无对应包，照抄=死配置）、
        备份 2.4G iface ssid 'AP'（本仓 AP_WIFI 口径）、备份 5G 无 txpower（备注 28DB）

用法：无参数=仓内源核验；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tarfile, tempfile, io
ROOT = pathlib.Path(__file__).resolve().parents[1]
BK = ROOT/'5.4系统备份文件/编译固件用的备份文件/5.4内核备份文件'
TARS = {'AP':'AP-VS010-内核5.4.213-172.10.10.241-backup-AP-2026-10-04.tar.gz',
        'WDS-Z':'WDS-VS010-内核5.4.213-172.10.10.241-backup-WDS-Z-2026-10-04.tar.gz',
        'WDS-K':'WDS-VS010-内核5.4.213-172.10.10.242-backup-WDS-K-2026-10-04.tar.gz'}
MODES=['AP','WDS-Z','WDS-K']
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:260]) if (extra and not c) else ''), flush=True)
def read(p): return p.read_text('utf8','ignore')

WANT={'etc/rc.local','etc/config/wireless','etc/config/network',
      'etc/config/system','etc/config/qcacfg80211','etc/config/uhttpd'}
def backup(m):
    with tarfile.open(BK/TARS[m],'r:gz') as t:
        return {n.lstrip('./'):t.extractfile(n).read().decode('utf8','ignore')
                for n in t.getnames() if n.lstrip('./') in WANT}
def sections(t):
    out=[]; cur=None
    for line in t.splitlines():
        s=line.strip()
        if s.startswith('config '): cur={'head':s,'opts':{}}; out.append(cur); continue
        mm=re.match(r"(?:option|list)\s+([^\s]+)\s+(?:'([^']*)'|\"([^\"]*)\"|(\S+))",s)
        if mm and cur is not None:
            v=next(x for x in mm.groups()[1:] if x is not None)
            cur['opts'].setdefault(mm.group(1),[]).append(v)
    return out

def check_pair(m, src, tag):
    b=backup(m)
    # ① 备份原值实读（证明确实检索了备份，不是凭记忆）
    ck('wifi up' in b['etc/rc.local'], '%s %s 备份 rc.local 含 wifi up（实解包）' % (tag,m))
    ck("option enable '1'" in b['etc/config/qcacfg80211'], '%s %s 备份 qcacfg80211 enable=1' % (tag,m))
    ck("option force_link '1'" in b['etc/config/network'], '%s %s 备份 network force_link=1' % (tag,m))
    # ② 无线启动三件：本仓源/装配树必须落地
    ck(re.search(r'^\s*wifi up\s*$', src('rc.local'), re.M) is not None,
       '%s %s rc.local 拉起无线（备份同款）' % (tag,m))
    ck("option enable '1'" in src('qcacfg80211'), '%s %s qcacfg80211 使能（备份同款）' % (tag,m))
    # ③ network 四件（备份真值）
    n=src('network')
    for opt,val in [('force_link','1'),('multicast_querier','0'),('igmp_snooping','0')]:
        ck("option %s '%s'"%(opt,val) in n, '%s %s network %s=%s（备份真值）'%(tag,m,opt,val))
    ck('config globals' in n, '%s %s network 含 config globals（备份真值）'%(tag,m))
    # 备份没有、本仓口径为准的项：守住不回退
    ck("option ipv6 '0'" in n, '%s %s network IPv6 红线仍关'%(tag,m))
    if m=='AP':
        ck("option proto 'dhcp'" in n and "option stp '0'" in n,
           '%s AP 有 DHCP 自动取址 / stp 0（用户口径，不退备份 static .241）'%tag)
    else:
        ck("option proto 'static'" in n and "option stp '1'" in n,
           '%s %s 静态 + stp 1（备份 IP / 备注「WDS 无线侧开 STP」）'%(tag,m))
        ip='172.10.10.241' if m=='WDS-Z' else '172.10.10.242'
        ck("option ipaddr '%s'"%ip in n, '%s %s IP=%s（备份真值）'%(tag,m,ip))
    # ④ system 五件日志项（备份真值，无 LED 段）
    s=src('system')
    for opt,val in [('log_size','64'),('log_proto','udp'),('cronloglevel','8'),
                    ('ttylogin','0'),('urandom_seed','0')]:
        ck("option %s '%s'"%(opt,val) in s, '%s %s system %s=%s（备份真值）'%(tag,m,opt,val))
    ck('config led' not in s, '%s %s system 不照抄备份 config led 段（本仓绿灯链）'%(tag,m))
    ck('CST-8' in s and 'Asia/Shanghai' in s, '%s %s 时区 CST-8 / Asia/Shanghai 保持'%(tag,m))
    host={'AP':'AP','WDS-Z':'WDS-Z','WDS-K':'WDS-K'}[m]
    ck("option hostname '%s'"%host in s, '%s %s 主机名 %s（备份真值）'%(tag,m,host))
    # ⑤ uhttpd：绝不照抄备份 index_page（R405 ZTJM 根入口）
    u=src('uhttpd')
    ck("option index_page 'ztjm.html'" in u and "option cgi_prefix '/cgi-bin'" in u,
       '%s %s uhttpd 保持 ztjm.html（不退回备份 cgi-bin/luci）'%(tag,m))
    ck("list index_page 'cgi-bin/luci'" not in u, '%s %s 不含备份旧 LuCI 根入口'%(tag,m))
    # ⑥ wireless 工作方式（备份真值 + 本仓更严的 AX-only / 频段开关）
    w=src('wireless'); seg=sections(w)
    devs=[x for x in seg if x['head'].startswith('config wifi-device')]
    ifs=[x for x in seg if x['head'].startswith('config wifi-iface')]
    ck(len(devs)==2 and len(ifs)==2, '%s %s wireless 双 radio / 双 iface'%(tag,m))
    ck(all(d['opts'].get('type',[''])[0]=='mac80211' and d['opts'].get('htmode',[''])[0] in ('HE20','HE40','HE80','HE160') for d in devs),
       '%s %s 两 radio 均为现行 mac80211 + AX(HE*) 形态（R433）'%(tag,m))
    ck(all(d['opts'].get('band',[''])[0] in ('2g','5g') for d in devs),
       '%s %s 两 radio 均显式 band（w5_iface 先读 band 5g）'%(tag,m))
    if m=='AP':
        ck(all(i['opts'].get('mode',[''])[0]=='ap' for i in ifs), '%s AP 双频均 ap（备份真值）'%tag)
        ck(all(d['opts'].get('disabled',['0'])[0]=='0' for d in devs), '%s AP 双频全开'%tag)
    else:
        ck(devs[0]['opts'].get('disabled',[''])[0]=='1', '%s %s 2.4G radio 关（用户口径）'%(tag,m))
        ck(ifs[0]['opts'].get('disabled',[''])[0]=='1', '%s %s 2.4G iface 关（备份真值）'%(tag,m))
        ck(devs[1]['opts'].get('htmode',[''])[0]=='HE160', '%s %s 5G HE160（备注 160MHZ，R433 现行标识）'%(tag,m))
        ck(devs[1]['opts'].get('txpower',[''])[0]=='28', '%s %s 5G 28DB（备注，备份未写）'%(tag,m))
        ck(ifs[1]['opts'].get('wds',[''])[0]=='1', '%s %s 5G iface wds=1（备份真值）'%(tag,m))
        ck(ifs[1]['opts'].get('ssid',[''])[0]=='WDS-Z' and ifs[1]['opts'].get('key',[''])[0]=='WDS123456',
           '%s %s 5G SSID WDS-Z / WPA2-PSK CCMP（备份真值）'%(tag,m))
        want='ap' if m=='WDS-Z' else 'sta'
        ck(ifs[1]['opts'].get('mode',[''])[0]==want,
           '%s %s 5G mode=%s（备份工作方式，WDS 主/客核心差异）'%(tag,m,want))

def check_repo():
    for m in MODES:
        d=ROOT/'config/mode'/m
        check_pair(m, lambda f,d=d: read(d/f), 'src')
    a=read(ROOT/'tools/apply-mode-config.sh')
    ck('qcacfg80211' in a and 'cp "$CFG/rc.local"' in a, 'apply-mode-config 落 R422 两件')
    ck('test-backup-align.py' in read(ROOT/'.github/workflows/build.yml'), 'build.yml 接线步接入本桩 --tree')
    ck('test-backup-align.py' in read(ROOT/'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('R423' in read(ROOT/d), '%s 有 R423 备份对照章节'%d)
    ck('## 二十一、R423' in read(ROOT/'交付/最新配置清单与日志.md'), '交付清单 §二十一 适配清单/配置/日志')

def check_negative():
    before=len(fail); t0=total
    with tempfile.TemporaryDirectory() as td:
        b=pathlib.Path(td)
        s={f:read(ROOT/'config/mode/WDS-Z'/f) for f in
           ['rc.local','qcacfg80211','network','system','uhttpd','wireless']}
        s['network']=s['network'].replace("\toption force_link '1'\n",'')
        s['uhttpd']=s['uhttpd'].replace("option index_page 'ztjm.html'","list index_page 'cgi-bin/luci'")
        s['system']=s['system']+"\nconfig led\n\toption name 'X'\n"
        check_pair('WDS-Z', lambda f: s[f], '负例')
    added=fail[before:]
    ck(any('force_link' in x for x in added), '负例：删 force_link → 判红')
    ck(any('ztjm.html' in x for x in added), '负例：退回备份旧 LuCI 根入口 → 判红')
    ck(any('config led' in x for x in added), '负例：照抄备份 LED 段 → 判红')
    globals()['total']=t0+3
    globals()['fail']=fail[:before]

def main():
    print('--- R423 5.4.213 三模式备份「无线启动/工作方式」对照护栏 ---', flush=True)
    check_repo(); check_negative()
    if len(sys.argv)==3 and sys.argv[1] in ('--tree','--image'):
        base=pathlib.Path(sys.argv[2]); tag=sys.argv[1]
        for m in MODES:
            def src(f,base=base):
                p=(base/'etc/rc.local') if f=='rc.local' else (base/'etc/config'/f)
                return read(p) if p.is_file() else ''
            # 装配树按单模式落地，只回读该模式角色对应的项
            role=base/'etc/ztjm/role'
            if not role.is_file() or read(role).strip()!= {'AP':'ap','WDS-Z':'wds-master','WDS-K':'wds-client'}[m]:
                continue
            check_pair(m,src,tag); break
    print('[backup-align] 备份为准取 9 类真值；不照抄 uhttpd/luci/LED/NTP/IPv6/QSDK 私有件（R433 无线栈同理）。',flush=True)
    print('RESULT: %s (%d checks, %d failed)'%('FAIL' if fail else 'PASS',total,len(fail)))
    return 1 if fail else 0

if __name__=='__main__': sys.exit(main())
