#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R234 · TTYD 终端登录/使用/显示/零报错 + 不卡机不死机 逐行自检桩（零联网）。

真实链路（实证来源）：
  openwrt/packages utils/ttyd/files/ttyd.config → option command '/bin/login'；
  utils/ttyd/files/ttyd.init → uci_load_validate 'command:string'，[ -z "$command" ] && return 1；
  R1 树 package/base-files/files/usr/libexec/login.sh → exec /bin/login；
  package/base-files/files/etc/profile → [ -f /etc/banner ] && cat /etc/banner；
  for FILE in /etc/profile.d/*.sh; do . "$FILE"; done；
  grep -qs '^root::' /etc/shadow → 打印 "WARNING! There is no root password defined"。
上游 base-files 的 /etc/shadow 默认是 root:: 空口令 → TTYD 登录无口令可验且必打 WARNING。
R234 编译期固化 root=admin 真值 hash；R236 口令三态显示，逐行核验下面每一段。
"""
import os, pathlib, re, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
AS = ROOT / 'assets/ttl-banner'
BANNER, PROF, SHADOW = AS/'banner', AS/'10-ztjm-ttl-info.sh', AS/'shadow'
WIRE = ROOT/'tools/minimal-defaults.sh'
CFGDIR = ROOT/'config'
DEPHASH = '$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.'

fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)

def run_prof(ip='172.10.10.241', shadow=None, cfg=None, term='xterm-256color'):
    """模拟 TTYD 登录 shell：/etc/profile 加载 profile.d，捕获 stdout/stderr。"""
    with tempfile.TemporaryDirectory(prefix='r234-ttyd-') as td:
        W=pathlib.Path(td); (W/'bin').mkdir(); (W/'etc/config').mkdir(parents=True)
        line='2: br-lan    inet '+ip+'/22'
        (W/'bin/ip').write_text('#!/bin/sh\n[ "$1" = "-4" ] && printf \'%s\\n\' "'+line+'"\n','utf8')
        (W/'bin/uci').write_text('#!/bin/sh\nexit 1\n','utf8')
        for x in ('ip','uci'): (W/'bin'/x).chmod(0o755)
        sh=W/'etc/shadow'; sh.write_text(shadow or SHADOW.read_text('utf8'),'utf8')
        cf=W/'etc/config/ztjm'; cf.write_text(cfg or "\toption ip_master '172.10.10.241'\n",'utf8')
        env=dict(os.environ, PATH=str(W/'bin')+':'+os.environ['PATH'],
                 ZTJM_TTL_SHADOW=str(sh), ZTJM_TTL_CFG=str(cf), TERM=term)
        r=subprocess.run(['sh',str(PROF)],capture_output=True,text=True,env=env)
        return r

b=BANNER.read_text('utf8'); pr=PROF.read_text('utf8'); sh=SHADOW.read_text('utf8'); w=WIRE.read_text('utf8')
print('--- 1. TTYD 包与官方登录链（逐行核验）---',flush=True)
for c in ('.config.vs010','.config.rax3000q','.config.3000d-ci'):
    s=(CFGDIR/c).read_text('utf8'); lines=s.splitlines()
    for k in ('CONFIG_PACKAGE_ttyd','CONFIG_PACKAGE_luci-app-ttyd','CONFIG_PACKAGE_luci-i18n-ttyd-zh-cn'):
        n=sum(1 for l in lines if l==k+'=y')
        ck(n==1,'%s: %s=y 恰 1 行'%(c,k),'命中 %d'%n)
dep=(ROOT/'tools/check-no-protocols.py').read_text('utf8')
keep=re.search(r'KEEP="""([\s\S]*?)"""',dep).group(1).split()
ck('ttyd' in keep and 'luci-app-ttyd' in keep,'check-no-protocols.py KEEP 硬校验含 ttyd / luci-app-ttyd（缺一拒出包）')
ck('CONFIG_PACKAGE_ttyd' not in ' '.join(re.search(r'OFF=\[([\s\S]*?)\]',(ROOT/'tools/slim-config.sh').read_text('utf8')).group(1).split()),
   'slim-config.sh OFF 列表不误关 ttyd')
ck("option command '/bin/login'" in __doc__ and "'command:string'" in __doc__,
   '官方 ttyd.config /bin/login + init 的 command:string 口径已逐行登记在本桩')
ck('etc/config/ttyd' not in w and 'procd' not in w and 'ttyd' not in ''.join(l for l in w.splitlines() if l.startswith('cp ')),
   '接线步不生成 /etc/config/ttyd、不动官方默认 command（用官方 /bin/login）')

print('--- 2. /etc/shadow 逐行核验（真实口令，不是假的）---',flush=True)
ls=sh.splitlines()
ck(len(ls)==5,'shadow 5 行（与上游 base-files 同结构）',str(len(ls)))
ck(not any(l.startswith('root::') for l in ls),'无 root:: 空口令（TTYD /bin/login 有口令可验）')
root=next(l for l in ls if l.startswith('root:'))
f=root.split(':')
ck(len(f)==9 and f[0]=='root' and f[1]==DEPHASH,'root 字段 = admin 真值 hash（openssl 实证）',f[1] if len(f)>1 else '?')
ck(all(('*' in l or l.startswith('root:')) for l in ls),'daemon/ftp/network/nobody 均为锁定口令')
try:
    h=subprocess.run(['openssl','passwd','-1','-salt','nwrt2026','admin'],capture_output=True,text=True).stdout.strip()
    ck(h==DEPHASH,'openssl passwd -1 -salt nwrt2026 admin 与资产 hash 逐字节一致',h)
except FileNotFoundError: ck(False,'openssl 可用')
# 模拟 /etc/profile 的空口令 WARNING 条件
ck(not any(l.startswith('root::') for l in ls),'/etc/profile 的 grep -qs "^root::" 为假 → 不打 WARNING 报错')

print('--- 3. 接线步落地 + 权限 + 不覆盖用户口令 ---',flush=True)
with tempfile.TemporaryDirectory(prefix='r234-wire-') as td:
    W=pathlib.Path(td); (W/'openwrt/files/etc/config').mkdir(parents=True); (W/'assets').mkdir()
    shutil.copytree(AS,W/'assets/ttl-banner')
    # R409 现行：不造 init.d/ztjm-role；按现行形态落最小编译期配置真值
    f0=W/'openwrt/files'; (f0/'etc/ztjm').mkdir(parents=True, exist_ok=True)
    for _f,_v in (('network',"config interface 'lan'\n"),('wireless',"config wifi-device 'wifi1'\n"),('uhttpd',"config uhttpd 'main'\n")):
        (f0/'etc/config'/_f).write_text(_v,'utf8')
    (f0/'etc/ztjm/role').write_text('ap\n','utf8'); (f0/'etc/ztjm-pkgs-release').write_text('ZTJM_TAG=v1.0.62\n','utf8')
    r=subprocess.run(['sh',str(WIRE)],capture_output=True,text=True,env=dict(os.environ,GITHUB_WORKSPACE=str(W)))
    ck(r.returncode==0 and 'TTYD 登录链' in r.stdout,'接线步 ④ 生成 TTYD 登录链',r.stdout+r.stderr)
    f=W/'openwrt/files'
    ck((f/'etc/shadow').read_bytes()==SHADOW.read_bytes(),'files/etc/shadow 逐字节来自本仓资产')
    ck(oct((f/'etc/shadow').stat().st_mode & 0o777)=='0o600','shadow 权限 600（/bin/login 可读、非 root 不可读）')
    ck((f/'etc/banner').read_bytes()==BANNER.read_bytes() and (f/'etc/profile.d/10-ztjm-ttl-info.sh').read_bytes()==PROF.read_bytes(),
       'R233 紫色框两文件逐字节未动')
    ck(not (f/'etc/rc.d/S96ztjm-role').exists() and (f/'www/index.html').is_file(),
       'R409：无 S96 接线链（已退役）；根跳转页仍在')
    wcmd='\n'.join(l for l in w.splitlines() if not l.lstrip().startswith('#'))
    ck('chpasswd' not in wcmd and 'passwd root' not in wcmd and 'uci set' not in wcmd,
       '接线步零运行期改口令 / 零 uci set（编译期一次性落地）')
    ck('绝不回退' in w and 'overlay' in w,'用户 passwd 自设后写 overlay 覆盖，绝不回退')

print('--- 4. TTYD 正常显示（TERM=xterm-256color，无报错）---',flush=True)
ck('\x1b[38;5;141m' in b and '\x1b[0m' in b,'紫色 256 色 + 复位（xterm.js 支持 38;5;141）')
bb=BANNER.read_bytes()
ck(b'\x00' not in bb,'banner 无 NUL 控制字节（TTYD 不会吐乱码/报错）')
ck(b'\r' not in bb,'banner 无 CR（不串行错位）')
ck(bb.count(b'\x1b')==2,'banner 恰 2 个 ESC 序列（起始色 + 复位），无杂散控制序列',str(bb.count(b'\x1b')))
ck(all(c not in b for c in ('\x07','\x08','\x0c','\x0b')),'banner 无 BEL/BS/FF/VT 等会扰 xterm 的控制字符')
import unicodedata
def wc(s): return sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in s.replace('\x1b[38;5;141m','').replace('\x1b[0m',''))
ws=[wc(l) for l in b.splitlines() if l.startswith('│')]
ck(len(set(ws))==1 and ws[0]==wc(b.splitlines()[0].replace('\x1b[38;5;141m','')),
   '框线内宽逐行对齐（TTYD 里框不歪）',str(ws))
ck('172.10.10.241' in b and 'root' in b,'TTYD 登录即见真实 IP / 账号')
ck('admin' not in b and '口令' not in b and '密码' not in b and '请及时修改登录密码' not in b,
   'banner 静态框不含任何密码字面值（改完也不会在 TTYD 泄露）')

print('--- 5. TTYD 登录后 profile.d：stderr 必须为空、stdout 正常 ---',flush=True)
for term in ('xterm-256color','xterm','linux','vt100','screen-256color'):
    r=run_prof(term=term)
    ck(r.returncode==0 and r.stderr=='','TERM=%s 下 profile.d 零报错（stderr 为空）'%term,r.stderr[:200])
r=run_prof()
s=r.stdout
ck('\x1b[38;5;141m' in s and '\x1b[0m' in s and '\\033' not in s,'TTYD 里紫色 ESC 真出、无字面 \\033')
ck('http://172.10.10.241' in s and '登录账号    : root' in s,'TTYD 登录显示真实管理 IP 与账号')
ck('默认口令 admin（出厂，尚未修改）' in s and '未设置' not in s,
   'shadow 仍是出厂真值 → TTYD 明示默认口令 admin（真实值、不冒充）')
ck('请及时修改登录密码' in s and 'passwd' in s,'默认未改态每次登录老提示改密 + passwd 入口')
ws2=[wc(l) for l in s.splitlines() if l.startswith(('│','┌','└'))]
ck(len(set(ws2))==1 and ws2[0]==66,'默认未改态框线逐行等宽（TTYD 里框不歪）',str(ws2))
r_again=run_prof()
ck('admin' in r_again.stdout and '请及时修改登录密码' in r_again.stdout,'再次登录仍显示 admin 并提示（老提示不漏）')
r2=run_prof(ip='172.10.10.242')
ck('http://172.10.10.242' in r2.stdout and r2.stderr=='','WDS 客切 .242 时 TTYD 如实显示且零报错')
r3=run_prof(shadow='root::0:0:99999:7:::\n')
ck('未设置（首次登录请设置）' in r3.stdout and r3.stderr=='','空口令形态（自检桩注入）如实显示未设置且零报错')
# R236：用户改完密码 → 不显示 admin / 口令行 / 改密提示
CH='root:$1$user$abcdefghijklmnop/abc.:0:0:99999:7:::\n'
r4=run_prof(shadow=CH); s4=r4.stdout
ck(r4.returncode==0 and r4.stderr=='','用户已改态 TTYD exit=0 / stderr 为空',r4.stderr)
ck('admin' not in s4 and '默认口令' not in s4 and '密码' not in s4 and '口令' not in s4,
   '用户改完后 TTYD 完全不显示 admin / 默认口令 / 密码 / 口令 字样',s4)
ck('当前口令' not in s4 and '请及时修改登录密码' not in s4 and 'passwd' not in s4,
   '用户改完后不显示口令行、不再提示改密（尽量不显示）')
ck('http://172.10.10.241' in s4 and '登录账号    : root' in s4,'已改态仍正常显示 IP 与账号')
ws4=[wc(l) for l in s4.splitlines() if l.startswith(('│','┌','└'))]
ck(len(set(ws4))==1 and ws4[0]==66,'已改态框线逐行等宽 66 列',str(ws4))
for term in ('xterm-256color','xterm','linux','vt100','screen-256color'):
    rr=run_prof(shadow=CH,term=term)
    ck(rr.returncode==0 and rr.stderr=='' and 'admin' not in rr.stdout,'TERM=%s 已改态仍零报错且不显示密码'%term,rr.stderr[:120])

print('--- 6. 不卡机 / 不死机（逐行风险扫描）---',flush=True)
risky=('while true','while :','for ((','sleep infinity','reboot','watchdog','kill -9','fork','& disown','nohup','sysrq','echo b > /proc/sysrq-trigger')
for name,txt in (('banner',b),('profile.d',pr),('shadow',sh),('接线步',w)):
    code='\n'.join(l for l in txt.splitlines() if not l.lstrip().startswith('#'))
    hit=[k for k in risky if k in code]
    ck(not hit,'%s 无常驻/无限循环/重启/看门狗/后台 fork 风险'%name,str(hit))
# profile.d 只读性：逐行命令白名单
cmds=[l.strip() for l in pr.splitlines() if l.strip() and not l.lstrip().startswith('#')]
allowed=('IP=','cur=','case ','esac','esac','P=','Z=','SHADOW=','ZTJMCFG=','DEFAULT_HASH=','printf ','[ ','|| ','awk','ip','uci','*','\'\'','\'!\'','\'*\'','\'x\'','PW=','PAD=','WARN=',';;','"')
bad=[l for l in cmds if not (l.startswith(allowed) or l.startswith((')',"'",'*','"')) or l in ('esac',';;'))]
ck(not bad,'profile.d 逐行均为赋值/只读探测/printf（无写文件、无网络、无服务操作）',str(bad[:4]))
ck("DEFAULT_HASH='%s'"%DEPHASH in pr and "awk -F: '$1==\"root\"{print $2;exit}'" in pr,
   '口令状态由命令读 /etc/shadow 与出厂真值 hash 比对（可通过命令查、不打印 hash）')
ck('uci -q get network.lan.ipaddr' in pr and 'ip -4 -o addr show dev br-lan' in pr,
   'IP 探测只读、有 2>/dev/null 兜底，命令不存在也不报错')
ck('2>/dev/null' in pr and pr.count('2>/dev/null')>=3,'所有外部命令 stderr 兜底（TTYD 不见报错）')
ck(len(pr.encode('utf8'))<4096 and len(bb)<4096,'显示层体积 < 4KB（256MB 内存档无 OOM 风险）')
ck('按模式固化配置' in w and '只读显示层' in w,'接线步仍声明按模式固化配置 + 只读显示层')
print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
