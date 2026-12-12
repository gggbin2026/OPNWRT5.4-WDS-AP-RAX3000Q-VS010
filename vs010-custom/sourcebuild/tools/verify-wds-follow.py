#!/usr/bin/env python3
# r29.65bb · Q 组护栏：WDS 客户端自动跟随主端信道 / 默认 auto / 手选锁定 / 不 reload
# 只读 + 临时目录 sh 真跑（抽 wds-pair 原函数体，stub uci/cfg_get/scan/converge）
import pathlib, re, shutil, subprocess, sys, tempfile
S = pathlib.Path(__file__).resolve().parent.parent
R = S.parent.parent
F = S/'files'
bad=[]
def ck(c,m):
    if not c: bad.append(m)

WP = (F/'usr/sbin/vs010-wds-pair').read_text(encoding='utf-8')
MD = (F/'etc/init.d/vs010-mode').read_text(encoding='utf-8')
TK = (F/'usr/sbin/vs010-tick').read_text(encoding='utf-8')
AC = (F/'usr/sbin/vs010-apply-config').read_text(encoding='utf-8')
JS = (F/'www/vs010-setup.js').read_text(encoding='utf-8')
STR= (S/'tools/strip-protocols.sh').read_text(encoding='utf-8')
CKA= (S/'tools/check-all.sh').read_text(encoding='utf-8')
SAFE=(F/'usr/sbin/vs010-wifi-safe-reload.sh').read_text(encoding='utf-8')

# ── Q1 默认仍是 auto（AP / WDS 两套） ──
ck('"ch5g":"auto","ch24g":"auto"' in AC, 'Q1 出厂 defaults 不是双 auto')
ck("ch5g:'auto',ch24g:'auto'" in JS, 'Q1 设置台默认不是双 auto')
ck("uci -q set wireless.$D5.channel='auto'" in STR, 'Q1 编译期 5G 不是 auto')
ck("uci -q set wireless.$D2.channel='auto'" in STR, 'Q1 编译期 2.4G 不是 auto')
ck("C5=$(cfg_get ch5g); [ -n \"$C5\" ] || C5=auto" in MD, 'Q1 开机归一无 auto 兜底')

# ── Q2 三级优先级：用户显式 > follow_ch > auto ──
ck('FOLLOW=$D/wds.follow_ch' in WP, 'Q2 缺独立跟随状态文件')
ck('用户显式 ch5g > 跟随主端 follow_ch > 出厂 auto' in WP, 'Q2 优先级说明缺失')
ck("case \"$f\" in ''|*[!0-9]*) c=auto ;; *) c=$f ;; esac" in WP, 'Q2 resolve_wds 未读 follow')
ck('MODE_FILE:-/etc/vs010/mode' in MD and 'FOLLOW_FILE:-/etc/vs010/wds.follow_ch' in MD,
   'Q2 auto_channel 开机未保留跟随值')
ck('[ -f "$FOLLOW" ] && rm -f "$FOLLOW"' in WP, 'Q2 用户手选未清跟随残留')
ck('follow_peer(){' in WP and 'scan_ch(){' in WP and 'freq2ch(){' in WP, 'Q2 跟随三函数缺')

# ── Q3 扫码自动变 + 主端换也变 ──
ck("if(el){ el.value='auto'; }" in JS, 'Q3 扫码选用仍锁死具体信道')
ck('频段自动跟随主端：ch5g 保持 auto' in JS and '主端换信道也会跟着变' in JS, 'Q3 扫码提示缺自动跟随')
ck('WDS 客户端会自动跟随主端信道，手选则锁定该值' in JS, 'Q3 下拉提示缺口径')
ck("follow) follow_peer;" in WP, 'Q3 wds-pair 缺 follow 命令')
ck('vs010-wds-pair follow' in TK, 'Q3 tick 未挂 follow')
ck("[ -f \"$D/wds.manual\" ] || /usr/sbin/vs010-wds-pair once" in TK,
   'Q3 manual 角色仍跳过 follow（旧 bug）')
ck('vs010-wds-pair follow >/dev/null 2>&1 || true\n    /usr/sbin/vs010-wds-pair converge' in AC,
   'Q3 面板保存未先跟随')
ck('[ "$OLD" = "$P" ] && return 0' in WP, 'Q3 跟随不幂等（会反复写 overlay）')
ck('follow : $(cat "$FOLLOW"' in WP, 'Q3 status 缺跟随取证行')

# ── Q4 绝不 reload / WDS 2.4G 保持关闭 / 零新增常驻 ──
ck('/sbin/wifi reload' not in WP, 'Q4 wds-pair 出现真实 reload')
ck('VS010_NO_NET_RELOAD' in SAFE, 'Q4 safe-reload 的 no-reload 保证被改')
ck("uci -q set wireless.$D2.disabled='1'" in STR, 'Q4 编译期 WDS 2.4G 未关')
ck('uci -q set "wireless.$r.disabled=1"' in WP, 'Q4 converge 未关非 5G radio')
_fol = re.search(r'^follow_peer\(\)\{.*?^\}', WP, re.S|re.M)
ck(bool(_fol) and 'disabled' not in _fol.group(0), 'Q4 follow_peer 碰了 disabled')
ck(TK.count('while :;') == 1, 'Q4 新增了常驻循环')
ck('verify-wds-follow.py' in CKA, 'Q4 Q 组未挂 check-all.sh')

# ── Q5 sh 真跑：抽函数体 + stub ──
STUB = r"""#!/bin/sh
ROOT="$1"; D="$ROOT"; ROLE="$D/role"; PEER="$D/peer"; STATE="$D/wds.state"
FOLLOW="$D/wds.follow_ch"
export ROOT D ROLE PEER STATE FOLLOW
PATH="$ROOT/bin:$PATH"; export PATH
cfg_get(){ sed -n "s/^$1=//p" "$ROOT/user.cfg" 2>/dev/null | head -n1; }
vap(){ echo ath1; }
log(){ :; }
uci(){ [ "$1" = -q ] && shift; echo "$*" >> "$ROOT/uci.log"; return 0; }
converge(){ echo x >> "$ROOT/converge.count"; return 0; }
"""
fnames = ['freq2ch','scan_ch','resolve_wds','follow_peer']
bodies=[]
for fn in fnames:
    m = re.search(r'^'+fn+r'\(\)\{.*?^\}', WP, re.S|re.M)
    ck(bool(m), 'Q5 抽不到 '+fn)
    if m: bodies.append(m.group(0))

def scenario(name, cfg, role, scanout, iwout, follow_init, calls, expect):
    T = pathlib.Path(tempfile.mkdtemp(prefix='bbQ_'))
    (T/'bin').mkdir()
    for cmd,src in [('wlanconfig','scan.out'),('iw','iw.out')]:
        p=T/'bin'/cmd
        p.write_text('#!/bin/sh\ncat "$ROOT/'+src+'"\n')
        p.chmod(0o755)
    (T/'user.cfg').write_text(cfg)
    (T/'role').write_text(role+'\n')
    (T/'scan.out').write_text(scanout)
    (T/'iw.out').write_text(iwout)
    if follow_init is not None: (T/'wds.follow_ch').write_text(follow_init+'\n')
    run = STUB + '\n' + '\n'.join(bodies) + '\n' + calls + '\n'
    (T/'run.sh').write_text(run)
    r = subprocess.run(['sh',str(T/'run.sh'),str(T)],capture_output=True,text=True)
    out=r.stdout.strip()
    conv = len((T/'converge.count').read_text().splitlines()) if (T/'converge.count').exists() else 0
    fc = (T/'wds.follow_ch').read_text().strip() if (T/'wds.follow_ch').exists() else '<none>'
    for label, got, want in expect(out, fc, conv, r):
        ck(got==want, 'Q5 %s：%s 期望 %r，实得 %r (rc=%s %s)'%(
            name,label,want,got,r.returncode,r.stderr[:100]))
    shutil.rmtree(T,ignore_errors=True)

# a) freq2ch 全映射
for f,w in [('5180','36'),('5745','149'),('5825','165'),('2412','1'),('2437','6'),('2462','11'),('2484','14'),('abc','')]:
    scenario('freq2ch '+f,'','ap','','',None,'printf "%s\\n" "$(freq2ch '+f+')"',
             lambda o,fc,cv,r,w=w: [('freq2ch',o,w)])
# b) wlanconfig 按 BSSID 定向命中
scenario('wlanconfig BSSID','peer_bssid=aa:bb:cc:dd:ee:ff\n','sta',
 '  36  WDS-Z  aa:bb:cc:dd:ee:ff   -52\n  149 Other  11:22:33:44:55:66 -70\n','',None,
 'printf "%s\\n" "$(scan_ch)"', lambda o,fc,cv,r: [('scan_ch',o,'36')])
# c) iw freq 5745 + SSID 命中
scenario('iw freq 5745','','sta','',
 'BSS aa:bb:cc:dd:ee:ff(on ath1)\n\tfreq: 5745\n\tSSID: WDS-Z\n',None,
 'printf "%s\\n" "$(scan_ch)"', lambda o,fc,cv,r: [('scan_ch',o,'149')])
# d) resolve_wds：auto + follow=36 → 36
scenario('resolve follow=36','ch5g=auto\n','sta','','','36',
 'resolve_wds; printf "%s\\n" "$WDS_CH"', lambda o,fc,cv,r: [('WDS_CH',o,'36')])
# e) resolve_wds：用户手选 44 → 44（follow 让位）
scenario('resolve 用户锁44','ch5g=44\n','sta','','','36',
 'resolve_wds; printf "%s\\n" "$WDS_CH"', lambda o,fc,cv,r: [('WDS_CH',o,'44')])
# f) resolve_wds：无 follow → auto
scenario('resolve 无跟随','','sta','','',None,
 'resolve_wds; printf "%s\\n" "$WDS_CH"', lambda o,fc,cv,r: [('WDS_CH',o,'auto')])
# g) follow：auto + 扫到 149 → 写 149 + converge 一次
scenario('follow 首跟149','ch5g=auto\n','sta','',
 'BSS aa:bb:cc:dd:ee:ff(on ath1)\n\tfreq: 5745\n\tSSID: WDS-Z\n',None,
 'follow_peer; printf "%s\\n" "$(cat "$FOLLOW" 2>/dev/null)"',
 lambda o,fc,cv,r: [('follow_ch',fc,'149'),('converge次数',str(cv),'1')])
# h) follow：同值幂等 → converge 零新增
scenario('follow 同值幂等','ch5g=auto\n','sta','',
 'BSS aa:bb:cc:dd:ee:ff(on ath1)\n\tfreq: 5745\n\tSSID: WDS-Z\n','149',
 'follow_peer; printf "%s\\n" "$(cat "$FOLLOW" 2>/dev/null)"',
 lambda o,fc,cv,r: [('follow_ch',fc,'149'),('converge次数',str(cv),'0')])
# i) follow：主端换到 36 → 自动跟着变
scenario('follow 主端换36','ch5g=auto\n','sta','',
 'BSS aa:bb:cc:dd:ee:ff(on ath1)\n\tfreq: 5180\n\tSSID: WDS-Z\n','149',
 'follow_peer; printf "%s\\n" "$(cat "$FOLLOW" 2>/dev/null)"',
 lambda o,fc,cv,r: [('follow_ch',fc,'36'),('converge次数',str(cv),'1')])
# j) follow：用户手锁 44 → 清跟随、不 converge
scenario('follow 用户锁定','ch5g=44\n','sta','',
 'BSS aa:bb:cc:dd:ee:ff(on ath1)\n\tfreq: 5745\n\tSSID: WDS-Z\n','149',
 'follow_peer; printf "%s\\n" "$(cat "$FOLLOW" 2>/dev/null || echo gone)"',
 lambda o,fc,cv,r: [('follow_ch',fc,'<none>'),('converge次数',str(cv),'0')])
# k) follow：WDS 主端不跟随
scenario('follow 主端不跟','ch5g=auto\n','ap','',
 'BSS aa:bb:cc:dd:ee:ff(on ath1)\n\tfreq: 5745\n\tSSID: WDS-Z\n',None,
 'follow_peer; printf "%s\\n" "$(cat "$FOLLOW" 2>/dev/null || echo none)"',
 lambda o,fc,cv,r: [('follow_ch',fc,'<none>'),('converge次数',str(cv),'0')])
print('  Q5 sh 真跑 11+ 场景完成（freq 映射 / 双解析 / 三级优先级 / 跟随 / 幂等 / 锁定 / 主端）')

print('Q-GUARANTEE: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for x in bad: print('  🔴 '+x)
sys.exit(1 if bad else 0)
