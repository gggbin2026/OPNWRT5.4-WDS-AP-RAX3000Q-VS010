#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R78.14 · 配置注入链路真跑回归（对照 5.4 老仓「注入两次 / 没注入 / 名字不对」）。

不是静态 grep：把 nwrt-apply-mode 的绝对路径重定向到临时根，用真实 /bin/sh
跑脚本，uci / wifi / logger / nwrt-devname 用 mock 命令，逐场景回读 UCI 最终值。

    python3 scripts/verify-bootchain.py   →  RESULT: PASS (N checks)
"""
import pathlib, json, os, re, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parents[1]
P = [] ; F = []
def ok(name, cond, detail=''):
    (P if cond else F).append(name)
    print(('  PASS  ' if cond else '  FAIL  ') + name + ('' if cond else ' | ' + str(detail)[:260].replace('\n',' ')))

# ── mock 命令 ────────────────────────────────────────────────────────
UCI = r'''#!/usr/bin/env python3
import json,os,sys
S=os.environ['NWRT_UCI_STATE']
d=json.load(open(S)) if os.path.exists(S) else {}
a=sys.argv[1:]
q=False
if a and a[0]=='-q': q=True; a=a[1:]
cmd=a[0] if a else ''
def save(): json.dump(d,open(S,'w'))
if cmd=='show':
    pkg=a[1] if len(a)>1 else ''
    for k,v in d.items():
        if k.startswith(pkg+'.'):
            t=v.get('_type')
            if t: print('%s=%s'%(k,t))
            for o,x in v.items():
                if o!='_type': print('%s.%s=%s'%(k,o,x))
elif cmd=='get':
    k=a[1] if len(a)>1 else ''
    sec,opt=(k.rsplit('.',1)+[None])[:2] if '.' in k else (k,None)
    v=d.get(k.split('.')[0]+'.'+k.split('.')[1],{}) if k.count('.')>=2 else {}
    key=k
    # 形如 wireless.radio0.band → 段 wireless.radio0 / option band
    parts=k.split('.')
    sec='.'.join(parts[:2]); opt='.'.join(parts[2:])
    v=d.get(sec,{}).get(opt)
    if v is None: sys.exit(1)
    print(v)
elif cmd in ('set','add_list','delete'):
    k=a[1] if len(a)>1 else ''
    parts=k.split('=',1)
    key=parts[0]; val=parts[1] if len(parts)>1 else None
    pp=key.split('.'); sec='.'.join(pp[:2]); opt='.'.join(pp[2:])
    if cmd=='delete':
        d.get(sec,{}).pop(opt,None)
    else:
        d.setdefault(sec,{})[opt]=val
        if cmd=='add_list':
            old=d[sec].get(opt)
            d[sec][opt]=(old+' '+val) if old else val
    save()
elif cmd=='commit':
    save()
sys.exit(0)
'''
WIFI = r'''#!/bin/sh
echo "wifi $*" >> "$NWRT_CALLS"
exit 0
'''
LOGGER = r'''#!/bin/sh
echo "logger $*" >> "$NWRT_CALLS"
exit 0
'''
DEVNAME = r'''#!/bin/sh
printf '%s\n' "${NWRT_DEVNAME:-WDS-Z}"
'''

def build_wireless(polluted=False, custom=False):
    """模拟上游 wifi config 产物：2 radio + 2 iface，5G country 空 / iface disabled=1"""
    ssid = 'ImmortalWrt' if polluted else ('MyNet' if custom else 'OpenWrt')
    return {
      'wireless.radio0': {'_type':'wifi-device','band':'2g','hwmode':'11axg',
                          'channel':'1','htmode':'HE20','country':'','disabled':'1'},
      'wireless.radio1': {'_type':'wifi-device','band':'5g','hwmode':'11axa',
                          'channel':'40','htmode':'HE80','country':'','disabled':'1'},
      'wireless.default_radio0': {'_type':'wifi-iface','device':'radio0','mode':'ap',
                          'network':'lan','ssid':ssid,'encryption':'psk2','disabled':'1'},
      'wireless.default_radio1': {'_type':'wifi-iface','device':'radio1','mode':'ap',
                          'network':'lan','ssid':ssid,'encryption':'psk2','disabled':'1'},
    }

def make_env(M, prof, dev, role='master', configured=None, wireless=None, empty_wireless=False):
    R = M/'root'; B = M/'bin'
    for d in ['etc/nwrt','etc/config','etc/init.d','proc/sys/kernel','tmp',
              'sys/class/ieee80211','sys/class/net/br-lan/brif']:
        (R/d).mkdir(parents=True, exist_ok=True)
    B.mkdir(parents=True, exist_ok=True)
    # user.cfg：与 inject-rootfs.sh 一致「公共 → 用途 → 机型」覆盖顺序
    shutil.copy2(ROOT/'files/etc/nwrt/user.cfg', R/'etc/nwrt/user.cfg')
    for src in [ROOT/('files.'+prof)/'etc/nwrt/user.cfg', ROOT/('files.'+dev)/'etc/nwrt/user.cfg']:
        if src.exists():
            for f in src.parent.rglob('*'):
                if f.is_file():
                    t = R/'etc/nwrt'/f.name
                    shutil.copy2(f, t)
    if role != 'master':
        s = (R/'etc/nwrt/user.cfg').read_text()
        s = re.sub(r'^role=.*$', 'role='+role, s, flags=re.M)
        (R/'etc/nwrt/user.cfg').write_text(s)
    (R/'etc/nwrt/profile').write_text(prof+'\n')
    (R/'etc/nwrt/cfg-rev').write_text('4\n')
    (R/'etc/nwrt/log-level').write_text('quiet\n')
    shutil.copy2(ROOT/'files/etc/nwrt/log.sh', R/'etc/nwrt/log.sh')
    (R/'sys/class/ieee80211'/'phy0').write_text('')
    for x in ['lan1','lan2','lan3','wan']:
        (R/'sys/class/net/br-lan/brif'/x).write_text('')
    (R/'etc/config/wireless').write_text('# mock\n')
    if configured is not None:
        (R/'etc/nwrt/.configured').write_text(configured)
    state = M/'uci.json'
    state.write_text(json.dumps({} if empty_wireless else (wireless or build_wireless())))
    calls = M/'calls.log'; calls.write_text('')
    # mock 命令
    for name, body in [('uci',UCI),('wifi',WIFI),('logger',LOGGER),('nwrt-devname',DEVNAME)]:
        q=B/name; q.write_text(body); q.chmod(0o755)
    # 路径重定向后的脚本
    # Windows 上 pathlib 的 str() 带反斜杠，直接插进 sh 脚本会被当转义符；
    # 而 C:/... 中的冒号又会被 sh 的 PATH 当分隔符，还会写出
    # 「C:Users...」垃圾文件并让 mock 命令失效。统一转成 MSYS/POSIX 路径。
    def shp(p):
        s=p.as_posix()
        return re.sub(r'^([A-Za-z]):', lambda m:'/'+m.group(1).lower(), s)
    BP=shp(B); RP=shp(R)
    # mock uci 的 shebang 是 env python3；本机回归要把当前 Python 目录也放进
    # sh 的 PATH，否则 Windows 上 env 找不到 python3，uci 静默变空输出。
    PYBIN=shp(pathlib.Path(sys.executable).parent)
    src=(ROOT/'files/usr/sbin/nwrt-apply-mode').read_text()
    src=(src.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
                     'PATH='+PYBIN+':'+BP+':/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
            .replace('/etc/', RP+'/etc/')
            .replace('/proc/sys/kernel/hostname', shp(R/'proc/sys/kernel/hostname'))
            .replace('/sys/class/ieee80211', shp(R/'sys/class/ieee80211'))
            .replace('/tmp/luci-', shp(R/'tmp/luci-'))
            .replace('/usr/sbin/nwrt-devname', shp(B/'nwrt-devname')))
    sc=M/'apply-mode.sh'; sc.write_text(src); sc.chmod(0o755)
    env=os.environ.copy()
    env.update(NWRT_UCI_STATE=str(state), NWRT_CALLS=str(calls),
               NWRT_DEVNAME={'wds':'WDS-Z' if role=='master' else 'WDS-K','ap':'AP-241'}[prof],
               PATH=PYBIN+':'+BP+':'+os.environ.get('PATH','/usr/bin:/bin'))
    return env, state, calls, R, sc

def run_case(name, prof, dev='vs010', role='master', configured=None,
             wireless=None, empty_wireless=False, expect=None):
    M=pathlib.Path(tempfile.mkdtemp(prefix='nwrt-boot-'))
    try:
        env,state,calls,R,sc=make_env(M,prof,dev,role,configured,wireless,empty_wireless)
        r=subprocess.run(['sh',str(sc),'boot'],env=env,capture_output=True,text=True,timeout=90)
        ok(name+'：脚本 rc=0',r.returncode==0,(r.stdout+r.stderr)[-300:])
        d=json.loads(state.read_text())
        g=lambda sec,opt: d.get(sec,{}).get(opt)
        if expect:
            for label,cond,detail in expect(d,g,calls,R):
                ok(name+'：'+label,cond,detail)
    finally:
        shutil.rmtree(M,ignore_errors=True)

# ── 场景 1：WDS 首启（最关键：user.cfg 必须全量进 UCI） ─────────────
def e_first(d,g,calls,R):
    cfg=(R/'etc/nwrt/user.cfg').read_text()
    v=dict(re.findall(r'^([a-z0-9_]+)=(.*)$',cfg,re.M))
    calls_txt=calls.read_text()
    return [
      ('5G 信道 = user.cfg ch5g',g('wireless.radio1','channel')==v.get('ch5g','auto'),g('wireless.radio1','channel')),
      ('5G 频宽 = user.cfg htmode',g('wireless.radio1','htmode')==v.get('htmode','HE160'),g('wireless.radio1','htmode')),
      ('5G 功率 = user.cfg txpower',g('wireless.radio1','txpower')==v.get('txpower','20'),g('wireless.radio1','txpower')),
      ('5G country=CN',g('wireless.radio1','country')=='CN',g('wireless.radio1','country')),
      ('5G disabled=0',g('wireless.radio1','disabled')=='0',g('wireless.radio1','disabled')),
      ('5G SSID = WDS-Z',g('wireless.default_radio1','ssid')=='WDS-Z',g('wireless.default_radio1','ssid')),
      ('5G mode=ap + wds=1',g('wireless.default_radio1','mode')=='ap' and g('wireless.default_radio1','wds')=='1',''),
      ('5G iface disabled=0',g('wireless.default_radio1','disabled')=='0',g('wireless.default_radio1','disabled')),
      ('2.4G radio disabled=1',g('wireless.radio0','disabled')=='1',g('wireless.radio0','disabled')),
      ('2.4G iface disabled=1',g('wireless.default_radio0','disabled')=='1',g('wireless.default_radio0','disabled')),
      ('wifi up 被调用','wifi up' in calls_txt,calls_txt),
      ('wifi down radio0 被调用','wifi down radio0' in calls_txt,calls_txt),
      ('.configured 只写纯 4',(R/'etc/nwrt/.configured').read_text().strip()=='4',(R/'etc/nwrt/.configured').read_text()),
    ]

# ── 场景 2：升级保持（KEEP=1 不碰用户自定义） ────────────────────────
custom=build_wireless(custom=True)
custom['wireless.radio1'].update({'channel':'36','htmode':'HE160','txpower':'17','country':'CN','disabled':'0'})
custom['wireless.radio0'].update({'disabled':'0','country':'CN'})
custom['wireless.default_radio1'].update({'ssid':'MyNet','disabled':'0','wds':'1','mode':'ap'})
custom['wireless.default_radio0'].update({'ssid':'MyNet','disabled':'0','mode':'ap'})
def e_keep(d,g,calls,R):
    return [
      ('用户自定义 channel=36 保留',g('wireless.radio1','channel')=='36',g('wireless.radio1','channel')),
      ('用户自定义 HE160 保留',g('wireless.radio1','htmode')=='HE160',g('wireless.radio1','htmode')),
      ('用户自定义功率 17 保留',g('wireless.radio1','txpower')=='17',g('wireless.radio1','txpower')),
      ('用户自定义 SSID MyNet 保留',g('wireless.default_radio1','ssid')=='MyNet',g('wireless.default_radio1','ssid')),
      ('country 仍 CN',g('wireless.radio1','country')=='CN',g('wireless.radio1','country')),
      ('WDS 2.4G 总闸仍关',g('wireless.radio0','disabled')=='1',g('wireless.radio0','disabled')),
      ('.configured 未被改写',(R/'etc/nwrt/.configured').read_text().strip()=='4',''),
    ]

# ── 场景 3：升级污染（旧 overlay 带 ImmortalWrt，只修名字） ──────────
polluted=build_wireless(polluted=True)
polluted['wireless.radio1'].update({'channel':'36','htmode':'HE160','country':'CN','disabled':'0'})
polluted['wireless.radio0'].update({'disabled':'0','country':'CN'})
polluted['wireless.default_radio1'].update({'disabled':'0','mode':'ap'})
polluted['wireless.default_radio0'].update({'disabled':'0','mode':'ap'})
def e_polluted(d,g,calls,R):
    return [
      ('污染 SSID 被修回 WDS-Z',g('wireless.default_radio1','ssid')=='WDS-Z',g('wireless.default_radio1','ssid')),
      ('用户 channel=36 不被碰',g('wireless.radio1','channel')=='36',g('wireless.radio1','channel')),
      ('WARN 摘要可见','R78.14 出厂名兜底' in calls.read_text(),calls.read_text()),
    ]

# ── 场景 4：phy 晚到（绝不提前写标记） ───────────────────────────────
def e_late(d,g,calls,R):
    return [('radio 未生成时不写 .configured',not (R/'etc/nwrt/.configured').exists(),'')]

# ── 场景 5：AP 首启（双频开 / AP-WIFI / 弱信号真下发） ────────────────
def e_ap(d,g,calls,R):
    return [
      ('5G channel=auto / HE160 / 28dBm',(g('wireless.radio1','channel'),g('wireless.radio1','htmode'),g('wireless.radio1','txpower'))==('auto','HE160','28'),
       (g('wireless.radio1','channel'),g('wireless.radio1','htmode'),g('wireless.radio1','txpower'))),
      ('2.4G disabled=0（AP 双频）',g('wireless.radio0','disabled')=='0',g('wireless.radio0','disabled')),
      ('双频 SSID=AP-WIFI',g('wireless.default_radio0','ssid')=='AP-WIFI' and g('wireless.default_radio1','ssid')=='AP-WIFI',''),
      ('弱信号 -95 下发',g('wireless.radio1','rssi_reject_assoc_rssi')=='-95',g('wireless.radio1','rssi_reject_assoc_rssi')),
      ('disassoc_low_ack=0 下发',g('wireless.radio1','disassoc_low_ack')=='0',g('wireless.radio1','disassoc_low_ack')),
      ('不调用 wifi down','wifi down' not in calls.read_text(),''),
      ('.configured=4',(R/'etc/nwrt/.configured').read_text().strip()=='4',''),
    ]

# ── 场景 6：WDS 客户端（STA + peer_ssid=WDS-Z） ──────────────────────
def e_client(d,g,calls,R):
    return [
      ('5G mode=sta',g('wireless.default_radio1','mode')=='sta',g('wireless.default_radio1','mode')),
      ('关联名 = peer_ssid WDS-Z',g('wireless.default_radio1','ssid')=='WDS-Z',g('wireless.default_radio1','ssid')),
      ('4addr wds=1',g('wireless.default_radio1','wds')=='1',''),
    ]

print('=== R78.14 配置注入链路真跑回归（mock uci/wifi + 真实 /bin/sh）===')
for dev in ['vs010','rax3000q','mr3000d-ci']:
    run_case(f'[{dev}/wds] 首启', 'wds', dev, expect=e_first)
    run_case(f'[{dev}/ap] 首启',  'ap',  dev, expect=e_ap)
run_case('[升级保持] KEEP=1', 'wds', configured='4', wireless=custom, expect=e_keep)
run_case('[升级污染] 旧 overlay 名', 'wds', configured='4', wireless=polluted, expect=e_polluted)
run_case('[phy 晚到] 不写标记', 'wds', empty_wireless=True, expect=e_late)
run_case('[WDS 客户端] STA+4addr', 'wds', role='client', expect=e_client)

# ── 静态红线（同类根因防复发） ───────────────────────────────────────
am=(ROOT/'files/usr/sbin/nwrt-apply-mode').read_text()
ok('静态：.configured 全仓唯一写入点',am.count('> /etc/nwrt/.configured')==1,am.count('> /etc/nwrt/.configured'))
ok('静态：射频参数读 user.cfg（R109 默认 auto/HE160）','cfg ch5g' in am and 'CH5=auto' in am and 'HT5=HE160' in am)
ok('静态：出厂名兜底体检在 KEEP=0/1 都跑','出厂名兜底' in am and am.find('KEEP=0/1')>0)
_bad=[p.name for p in (ROOT/'files/etc/init.d').glob('*')
      if p.is_file() and p.read_text(errors='ignore').splitlines()[0].strip()!='#!/bin/sh /etc/rc.common']
ok('静态：全部 init.d 首行合法 shebang',not _bad,_bad)
man=[x.strip() for x in (ROOT/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
act=[p.relative_to(ROOT/'files').as_posix() for p in (ROOT/'files').rglob('*') if p.is_file()]
ok('静态：manifest 与 files/ 集合一致（0 漏注入）',set(man)==set(act),sorted(set(man)^set(act))[:6])
appends=[]
for p in (ROOT/'files').rglob('*'):
    if p.is_file() and p.stat().st_size<200000:
        for i,l in enumerate(p.read_text(errors='ignore').splitlines(),1):
            if re.search(r'>>\s*/etc/config/|uci\s+add\s+network',l): appends.append(f'{p.name}:{i}')
ok('静态：无追加式写 UCI / 无 uci add network（防多个 br-lan）',not appends,appends[:5])
inj=(ROOT/'scripts/ci/inject-rootfs.sh').read_text()
wf=(ROOT/'.github/workflows/build.yml').read_text()
ok('静态：cfg-rev=4 四处一致',
   "printf '4\\n' > openwrt/files/etc/nwrt/cfg-rev" in inj
   and 'cfg-rev' in wf and "chkg etc/nwrt/cfg-rev '4'" in wf
   and "CFG_REV=4" in am and "printf '4\\n'" in inj)
cfgs=[(ROOT/f).read_text() for f in ['files/etc/nwrt/user.cfg','files.wds/etc/nwrt/user.cfg','files.ap/etc/nwrt/user.cfg']]
ok('静态：三份 user.cfg 出厂 auto/HE160/28 一致',
   all('ch5g=auto' in c and 'htmode=HE160' in c and 'txpower=28' in c for c in cfgs))
ok('静态：R99 IP 直达 index_page=index.html',
   "option index_page\t'index.html'" in (ROOT/'files/etc/config/uhttpd').read_text())
ok('静态：R99 自研界面左侧竖排菜单 + 24h',
   'class="side"' in (ROOT/'files/www/index.html').read_text() and
   'r97tick' in (ROOT/'files/www/index.html').read_text())
ok('静态：R99 UBNT 主题 + S99 守卫在 manifest',
   'R99-UBNT' in (ROOT/'files/www/luci-static/ubnt/ubnt-dark.css').read_text() and
   'etc/init.d/nwrt-entry-guard' in (ROOT/'files.manifest').read_text())
ok('静态：R100 LED 清残留 + 首启提前接管',
   'clear_all' in (ROOT/'files/etc/init.d/nwrt-led-color').read_text() and
   (ROOT/'files/etc/uci-defaults/99-nwrt-firstboot').read_text().find('LED 接管') <
   (ROOT/'files/etc/uci-defaults/99-nwrt-firstboot').read_text().find('等待双 phy'))
print()
if F:
    print('RESULT: FAIL (%d/%d 项)：'%(len(F),len(P)+len(F))+', '.join(F[:6])); sys.exit(1)
print('RESULT: PASS (%d checks) — 配置注入链路真跑 + 静态红线全过'%len(P))
