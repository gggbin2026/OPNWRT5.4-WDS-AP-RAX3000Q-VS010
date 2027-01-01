#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R233/R236 · TTL 紫色框 + 口令三态自检桩（零联网；模拟真实值验证「显示都是真实值」）。

R236 用户口径：
  · 默认口令没改之前：状态行显示默认口令 admin，且每次登录都提示修改密码；
  · 用户改完以后：不显示任何密码/口令行、不再提示改密（banner 静态框也不含密码字面值）；
  · 口令状态通过命令读 /etc/shadow 与出厂真值 hash 比对判定，不打印 hash。
覆盖：紫色继续显示 / 框线逐行等宽 / 出厂基准真实值 / 实机 IP 从 br-lan 真实读取（含 .242 客机）/
口令三态 / 每次登录老提示 / 改完静默 / 只读零配置写入 / 接线步落位。
"""
import os, pathlib, re, shutil, subprocess, sys, tempfile, unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
AS = ROOT / 'assets/ttl-banner'
BANNER = AS / 'banner'
PROF = AS / '10-ztjm-ttl-info.sh'
WIRE = ROOT / 'tools/minimal-defaults.sh'
# 主题仓真实出厂配置（实读 package/ztjm-role/files/etc/config/ztjm + resources-5.4/login.htm）
REAL = {'ip_master':'172.10.10.241','ip_client':'172.10.10.242','ip_ap':'172.10.10.241',
        'mask':'255.255.252.0','extra_ip':'172.10.10.254','user':'root','pwd':'admin'}
H0 = '$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.'   # 编译期固化出厂默认口令 admin 的真值 hash
CHANGED = 'root:$1$user$abcdefghijklmnop/abc.:0:0:99999:7:::\n'   # 用户自设口令形态（桩注入）

fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)
def wc(s): return sum(2 if unicodedata.east_asian_width(c) in 'WF' else 1 for c in s.replace('\x1b[38;5;141m','').replace('\x1b[0m',''))

def run_prof(ip='', shadow='root:'+H0+':0:0:99999:7:::\n', cfg=''):
    """在受控环境实跑 profile.d：ip/uci stub + 注入真实形态的 shadow/ztjm cfg。"""
    with tempfile.TemporaryDirectory(prefix='r236-ttl-') as td:
        W=pathlib.Path(td); (W/'bin').mkdir(); (W/'etc/config').mkdir(parents=True,exist_ok=True)
        line = ('2: br-lan    inet ' + ip + '/22') if ip else ''
        (W/'bin/ip').write_text('#!/bin/sh\n[ "$1" = "-4" ] && printf \'%s\\n\' "' + line + '"\n', 'utf8')
        (W/'bin/uci').write_text('#!/bin/sh\nexit 1\n','utf8')
        for x in ('ip','uci'): (W/'bin'/x).chmod(0o755)
        sh=(W/'etc/shadow'); sh.write_text(shadow,'utf8')
        cf=(W/'etc/config/ztjm'); cf.write_text(cfg or '\toption ip_master \'%s\'\n'%REAL['ip_master'],'utf8')
        env=dict(os.environ, PATH=str(W/'bin')+':'+os.environ['PATH'],
                 ZTJM_TTL_SHADOW=str(sh), ZTJM_TTL_CFG=str(cf))
        r=subprocess.run(['sh',str(PROF)],capture_output=True,text=True,env=env)
        return r

b=BANNER.read_text('utf8'); pr=PROF.read_text('utf8'); w=WIRE.read_text('utf8')
print('--- 1. 紫色框「继续显示」+ 框线逐行等宽 ---',flush=True)
ck('\033[38;5;141m' in b and '\033[0m' in b,'banner 紫色 + 复位（#a371f7 → ANSI 141）')
ck('38;5;141' in pr and "Z='\\033[0m'" in pr,'profile.d 同源紫色、每次登录继续显示')
ck(all(c in b for c in '┌─┐│└─┘├┤'),'banner 是框框（Unicode 框线）','框线缺')
ck(all(c in pr for c in ('┌','└','│')),'profile.d 状态行也是同款框')
ws=[wc(l) for l in b.splitlines() if l.startswith('│')]
ck(len(set(ws))==1 and ws[0]==wc(b.splitlines()[0]),'banner 逐行框线等宽 %d 列'%ws[0],str(ws))

print('--- 2. 出厂基准全部真实值（静态框不含任何密码字面值）---',flush=True)
for k in ('ip_master','ip_client','mask','extra_ip','user'):
    ck(REAL[k] in b,'banner 含真实 %s=%s'%(k,REAL[k]))
ck('admin' not in b and '口令' not in b and '密码' not in b and 'passwd' not in b,
   'banner 不含 admin / 口令 / 密码 / passwd 字面值（改完也不会泄露）')
ck('请及时修改登录密码' not in b,'banner 无固定改密提示（提示归动态状态行，改完即静默）')
ck('115200n8' in b and '1.8V' in b and '电平转换' in b,'banner 串口/1.8V 口径真实（与 R232 一致）')
ck('255.255.252.0' in b and '/22' in b,'掩码真实 /22')
ck('192.168.1.1' not in b and '192.168.10.1' not in b,'banner 不写任何假管理 IP')

print('--- 3. 口令三态（命令读 shadow 判定；改完静默）---',flush=True)
cmdlines = '\n'.join(l for l in pr.splitlines() if not l.lstrip().startswith('#'))
ck(not re.search(r'^\s*(uci\s+set|passwd|chpasswd|sed\s+-i)', cmdlines, re.M) and 'ZTJM_TTL_SHADOW' in pr,
   'profile.d 只读：无 uci set / 无写 shadow（桩可注入真实路径）')
ck("DEFAULT_HASH='%s'"%H0 in pr and "awk -F: '$1==\"root\"{print $2;exit}'" in pr,
   '口令状态由命令读 /etc/shadow 与出厂真值 hash 比对，不打印 hash')
ck('WARN=1' in pr and 'WARN=0' in pr and "PW=''" in pr,'三态分支齐：未改提示 / 已改静默')
# ① 默认未改（生产首启形态）
r=run_prof(ip='172.10.10.241')
s=r.stdout
ck(r.returncode==0 and r.stderr=='','默认未改态 exit=0 / stderr 为空',r.stderr)
ck('http://172.10.10.241' in s,'br-lan 真实 IP 172.10.10.241 显示',s)
ck('登录账号    : root' in s,'账号 root 显示')
ck('默认口令 admin（出厂，尚未修改）' in s,'未改态显示默认口令 admin（明确告诉用户）')
ck('请及时修改登录密码' in s and 'passwd' in s and '管理权' in s,'未改态每次登录老提示改密 + 两个入口')
ck('\033[38;5;141m' in s and '\033[0m' in s and '\\\\033' not in s,'运行时输出真实紫色 ESC 与复位（不是字面 \\033）')
pws=[wc(l) for l in s.splitlines() if l.startswith(('│','┌','└'))]
ck(len(set(pws))==1 and pws[0]==66,'默认未改态框线逐行等宽 66 列',str(pws))
# ② 每次登录都提示（老提示：连跑两次）
r_again=run_prof(ip='172.10.10.241')
ck('请及时修改登录密码' in r_again.stdout and 'admin' in r_again.stdout,'再登录一次仍提示改密仍显示 admin（老提示）')
# ③ 用户已改：不显示密码、不显示口令行、不再提示
r3=run_prof(ip='172.10.10.241',shadow=CHANGED)
s3=r3.stdout
ck(r3.returncode==0 and r3.stderr=='','已改态 exit=0 / stderr 为空',r3.stderr)
ck('admin' not in s3 and '默认口令' not in s3 and '密码' not in s3 and '口令' not in s3,
   '已改态完全不出现 admin / 默认口令 / 密码 / 口令 字样',s3)
ck('当前口令' not in s3 and '请及时修改登录密码' not in s3 and 'passwd' not in s3,
   '已改态不显示口令行、不再提示改密（尽量不显示）')
ck('http://172.10.10.241' in s3 and '登录账号    : root' in s3,'已改态仍显示真实 IP 与账号')
pws3=[wc(l) for l in s3.splitlines() if l.startswith(('│','┌','└'))]
ck(len(set(pws3))==1 and pws3[0]==66,'已改态框线逐行等宽 66 列',str(pws3))
# ④ 空口令（仅桩形态，生产由编译期 shadow 固化排除）
r6=run_prof(ip='172.10.10.241',shadow='root::0:0:99999:7:::\n')
ck('未设置（首次登录请设置）' in r6.stdout and '请及时修改登录密码' in r6.stdout and r6.stderr=='',
   '空口令桩形态如实显示未设置 + 提示改密，零报错')
# ⑤ IP 真实来源
r2=run_prof(ip='172.10.10.242')
ck('http://172.10.10.242' in r2.stdout,'WDS 客真实 IP .242 如实显示（不硬写 .241）',r2.stdout)
ck('172.10.10.241' not in r2.stdout.replace('172.10.10.242',''),'客机状态行不混写主端 IP')
r4=run_prof(ip='',cfg="\toption ip_master '172.10.10.241'\n")
ck('http://172.10.10.241' in r4.stdout,'br-lan 无地址 → 回落主题仓真实 ip_master',r4.stdout)
r5=run_prof(ip='',cfg='')
ck('http://172.10.10.241' in r5.stdout,'全无配置 → 回落主题仓出厂基准（唯一真实基准）',r5.stdout)

print('--- 4. 接线步落位与零配置写入 ---',flush=True)
with tempfile.TemporaryDirectory(prefix='r236-wire-') as td:
    W=pathlib.Path(td); (W/'openwrt/files/etc/config').mkdir(parents=True); (W/'assets').mkdir()
    shutil.copytree(AS,W/'assets/ttl-banner')
    # R409 现行：不造 init.d/ztjm-role；按现行形态落最小编译期配置真值
    f0=W/'openwrt/files'; (f0/'etc/ztjm').mkdir(parents=True, exist_ok=True)
    for _f,_v in (('network',"config interface 'lan'\n"),('wireless',"config wifi-device 'wifi1'\n"),('uhttpd',"config uhttpd 'main'\n")):
        (f0/'etc/config'/_f).write_text(_v,'utf8')
    (f0/'etc/ztjm/role').write_text('ap\n','utf8'); (f0/'etc/ztjm-pkgs-release').write_text('ZTJM_TAG=v1.0.62\n','utf8')
    r=subprocess.run(['sh',str(WIRE)],capture_output=True,text=True,env=dict(os.environ,GITHUB_WORKSPACE=str(W)))
    ck(r.returncode==0 and 'TTL 紫色框' in r.stdout,'接线步生成紫色显示层',r.stdout+r.stderr)
    f=W/'openwrt/files'
    ck((f/'etc/banner').read_bytes()==BANNER.read_bytes(),'/etc/banner 逐字节来自本仓资产')
    ck((f/'etc/profile.d/10-ztjm-ttl-info.sh').read_bytes()==PROF.read_bytes(),'/etc/profile.d/10-ztjm-ttl-info.sh 逐字节来自本仓资产')
    ck(not (f/'etc/rc.d/S96ztjm-role').exists() and (f/'www/index.html').is_file(),
       'R409：无 S96 接线链（已退役）；根跳转页仍在')
    ck('按模式固化配置' in r.stdout and '显示层' in r.stdout,'按模式固化配置口径 + 显示层声明')
    tree=''.join(x.read_text('utf8','ignore') for x in f.rglob('*') if x.is_file())
    ck('admin' not in (f/'etc/banner').read_text('utf8','ignore') and
       'admin' not in (f/'www/index.html').read_text('utf8','ignore'),
       '接线后静态显示文件(banner/根跳转)不含任何 admin 字面值；admin 仅存在于 profile.d 的未改态分支')
    ck('admin' in (f/'etc/profile.d/10-ztjm-ttl-info.sh').read_text('utf8','ignore'),
       'profile.d 仅在「默认未改」分支保留 admin 字面，改完态不输出（已由三态桩实证）')
    wcmd = '\n'.join(l for l in w.splitlines() if not l.lstrip().startswith('#'))
    ck(not re.search(r'^\s*(uci\s+set|passwd|chpasswd)', wcmd, re.M) and 'ztjm.global' not in wcmd,
       '接线脚本零 uci set / 零回灌')
print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
