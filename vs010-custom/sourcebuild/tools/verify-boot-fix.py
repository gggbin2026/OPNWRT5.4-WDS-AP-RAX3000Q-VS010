#!/usr/bin/env python3
# r29.65bd · S 组护栏：实机五症修复（红灯 / 无线起+AX / 第二口 / 裸页）
# 静态断言 + sh 真跑（抽 bringup 三个新函数，stub uci/ip/logger）
import pathlib, re, subprocess, sys, tempfile, shutil
S=pathlib.Path(__file__).resolve().parent.parent
R=S.parent.parent
F=S/'files'
bad=[]
def ck(c,m):
    if not c: bad.append(m)

STR=(S/'tools/strip-protocols.sh').read_text(encoding='utf-8')
LED=(F/'usr/sbin/vs010-led-apply').read_text(encoding='utf-8')
BR =(F/'etc/init.d/vs010-wifi-bringup').read_text(encoding='utf-8')
TK =(F/'usr/sbin/vs010-tick').read_text(encoding='utf-8')
HTM=(F/'usr/lib/lua/luci/view/vs010_setup.htm').read_text(encoding='utf-8')
CKA=(S/'tools/check-all.sh').read_text(encoding='utf-8')
SAFE=(F/'usr/sbin/vs010-wifi-safe-reload.sh').read_text(encoding='utf-8')
MAN=(S/'files.manifest').read_text(encoding='utf-8')

# ── S1 红灯：link 不再让红灯常亮 ──
ck("mode='link tx rx'" not in STR, 'S1 zfinalize LED 仍带 link')
ck("mode='tx rx'" in STR, 'S1 zfinalize LED 未改成 tx rx')
ck('led_write "$TRAFFIC" link 0' in LED, 'S1 native_mode 仍 link 1')
ck('led_write "$TRAFFIC" link 1' not in LED, 'S1 残留 link 1')
ck('system_ready' in LED.split('  stop)')[1][:200], 'S1 stop 分支缺绿灯复位')
ck('if [ ! -d "$SYS" ]' in LED, 'S1 LED 名探测兜底缺')
ck('uci -q set system.vs010_green.default=\'1\'' in STR, 'S1 绿灯默认被改')

# ── S2 无线：phy 后归一 + 真起来判据 + 二层自愈 ──
for k in ['wifi_ax_ensure(){','wifi_is_up(){','wifi_l2_heal(){','wifi_ax_ensure','wifi_is_up','wifi_l2_heal']:
    ck(k in BR, 'S2 bringup 缺 '+k)
ck('*axa*|*ac*|*a) I5=1' in BR, 'S2 5G 判据缺')
ck('wireless.$r.hwmode=11axa' in BR and 'wireless.$r.htmode=HT160' in BR, 'S2 未归一 AX/160')
ck('wireless.$r.txpower=$TX' in BR, 'S2 未补 txpower')
ck('operstate' in BR and 'brif/$n' in BR, 'S2 判据未看 operstate/入桥')
ck('wlan 接口已存在($vif)，零动作' in BR, 'S2 旧断言字面串被删（verify.sh 会判红）')
ck('network.wireless up' in BR, 'S2 缺 ubus up')
BR_EXEC='\n'.join(l for l in BR.splitlines() if not l.strip().startswith('#'))
ck('/sbin/wifi ' not in BR_EXEC and 'wifi down' not in BR_EXEC and 'ubus call network reload' not in BR_EXEC,
   'S2 非注释行出现 reload/down 红线（与 verify.sh 同口径）')
ck('VS010_NO_NET_RELOAD' in BR and 'VS010_NO_NET_RELOAD' in SAFE, 'S2 no-reload 保证被删')
ck('luci-indexcache' in BR, 'S2 清菜单缓存被删')
ck('99:vs010-wifi-bringup' in (R/'.github/workflows/vs010-build.yml').read_text(encoding='utf-8'),
   'S2 S99 链接被删')

# ── S3 第二口：桥成员幂等巡检 ──
ck('port_link_heal(){' in TK, 'S3 缺 port_link_heal')
ck('port_link_heal             #' in TK, 'S3 未挂 60s 主循环')
ck('port_link_heal || true' in TK, 'S3 缺首轮巡检')
ck('br-lan/brif' in TK.split('port_link_heal(){')[1].split('\n}')[0], 'S3 未遍历桥成员')
ck(TK.count('while :;')==1, 'S3 新增了常驻循环')

# ── S4 裸页：去框架 / 入口带 bare / 旧断言全保留 ──
ck('<% if bare then %>' in HTM and '<% else %><%+header%><% end %>' in HTM, 'S4 bare 分支缺')
ck('body.vs010-bare' in HTM and 'body.vs010-bare .vs010Nav{display:none}' in HTM, 'S4 裸页 CSS 缺')
ck('<%+header%>' in HTM and '<%+footer%>' in HTM, 'S4 原 LuCI 框架版被删')
for k in ['data-mode="auto"','class="vs010Back"','border-radius:999px','已登录 · 退出',
          '/ubnt/','/bridge/','/ap/','/cgi-bin/luci/','/cgi-bin/luci/admin/status/vs010_setup',
          '/cgi-bin/luci/admin/logout']:
    ck(k in HTM, 'S4 setup.htm 缺旧断言字面串 '+k)
# 入口文件：至少 6 个带 ?bare=1，且 /probe 未被污染
bare_hits=0
for rel in ['www/index.html','www/ubnt/index.html','www/vs010-ubnt-skin.js',
            'usr/lib/lua/luci/view/vs010_bridge.htm','usr/lib/lua/luci/view/vs010_ap.htm',
            'usr/lib/lua/luci/view/vs010_console.htm','usr/lib/lua/luci/view/vs010_ports.htm',
            'usr/lib/lua/luci/view/vs010_role.htm']:
    t=(F/rel).read_text(encoding='utf-8')
    if 'vs010_setup?bare=1' in t: bare_hits+=1
ck(bare_hits>=6, 'S4 带 bare 的入口不足 %d'%bare_hits)
for rel in ['www/index.html','www/ubnt/index.html']:
    t=(F/rel).read_text(encoding='utf-8')
    ck('vs010_setup/probe' in t, 'S4 '+rel+' 的 probe 被误改')
ck("var BASE='/cgi-bin/luci/admin/status/vs010_setup';" in (F/'www/vs010-setup.js').read_text(encoding='utf-8'),
   'S4 BASE 被误加 bare（/save /state /probe 会全断）')
ck('verify-boot-fix.py' in CKA, 'S4 S 组未挂 check-all.sh')

# ── S5 红线不动 ──
ck("uci -q set wireless.$D2.disabled='1'" in STR, 'S5 WDS 2.4G 关闭被改')
_l2=BR.split('wifi_l2_heal(){')[1].split('\n}')[0]
ck('uci -q set' not in _l2 or 'disabled' not in [_l for _l in _l2.splitlines() if 'uci -q set' in _l and 'disabled' in _l],
   'S5 二层自愈写了 disabled')
ck(len([x for x in MAN.splitlines() if x.strip() and not x.startswith('#')])==63,
   'S5 files.manifest 63 项被改')
ck('r29.65bc' in (R/'VS010-5.4-r29.65bc-上传核查与SSID保存对账单.md').read_text(encoding='utf-8'),
   'S5 bc 前序修复丢失')

# ── S6 sh 真跑：wifi_ax_ensure 三种场景 ──
bodies=[]
for fn in ['wifi_ax_ensure','wifi_is_up','wifi_l2_heal']:
    m=re.search(r'^'+fn+r'\(\)\{.*?^\}', BR, re.S|re.M)
    ck(bool(m), 'S6 抽不到 '+fn)
    if m: bodies.append(m.group(0))
STUB = r"""#!/bin/sh
ROOT="$1"; export ROOT
WCFG="$ROOT/wireless"; export WCFG
: > "$WCFG"
uci(){
  [ "$1" = -q ] && shift
  cmd="$1"; shift
  case "$cmd" in
    show) cat "$ROOT/wireless.show" 2>/dev/null ;;
    get)  awk -F= -v k="$1" '$1==k{print $2}' "$ROOT/wireless.kv" 2>/dev/null ;;
    set)  echo "$1" >> "$ROOT/uci.set"; printf '%s\n' "$1" >> "$ROOT/wireless.kv" ;;
    commit) echo commit >> "$ROOT/uci.set" ;;
  esac
  return 0
}
ip(){ echo "ip $*" >> "$ROOT/ip.log"; return 0; }
brctl(){ echo "brctl $*" >> "$ROOT/ip.log"; return 0; }
logger(){ echo "log $*" >> "$ROOT/log.log"; }
"""
def scen(name, kv, show, expect_set, expect_no):
    T=pathlib.Path(tempfile.mkdtemp(prefix='bdS_'))
    (T/'wireless.kv').write_text(kv)
    (T/'wireless.show').write_text(show)
    (T/'user.cfg').write_text('txpower=28\n')
    (T/'run.sh').write_text(STUB+'\n'+'\n'.join(bodies)+'\nwifi_ax_ensure\n')
    r=subprocess.run(['sh',str(T/'run.sh'),str(T)],capture_output=True,text=True,timeout=20)
    setv=(T/'uci.set').read_text() if (T/'uci.set').exists() else ''
    ck(r.returncode==0, 'S6 %s rc=%s %s'%(name,r.returncode,r.stderr[:120]))
    for k in expect_set: ck(k in setv, 'S6 %s 缺 %s（set=%s）'%(name,k,setv[:200]))
    for k in expect_no: ck(k not in setv, 'S6 %s 不该写 %s'%(name,k))
    shutil.rmtree(T,ignore_errors=True)

scen('N→AX', 'wireless.radio1.hwmode=11na\nwireless.radio1.htmode=HT20\nwireless.radio1.channel=\nwireless.radio1.txpower=\n',
     'wireless.radio1=wifi-device\n',
     ['wireless.radio1.hwmode=11axa','wireless.radio1.htmode=HT160',
      'wireless.radio1.channel=auto','wireless.radio1.txpower=28'], [])
scen('已是AX只补功率', 'wireless.radio1.hwmode=11axa\nwireless.radio1.htmode=HT160\nwireless.radio1.channel=auto\nwireless.radio1.txpower=\n',
     'wireless.radio1=wifi-device\n', ['wireless.radio1.txpower=28'],
     ['wireless.radio1.hwmode=11axa'])
scen('用户AC保留', 'wireless.radio1.hwmode=11ac\nwireless.radio1.htmode=HT80\nwireless.radio1.channel=44\nwireless.radio1.txpower=20\n',
     'wireless.radio1=wifi-device\n', [],
     ['wireless.radio1.hwmode=11axa','wireless.radio1.htmode=HT160','wireless.radio1.txpower=28'])
print('  S6 sh 真跑 3 场景完成（N→AX / 已AX补功率 / 用户AC保留）')

print('S-GUARANTEE: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for x in bad: print('  🔴 '+x)
sys.exit(1 if bad else 0)
