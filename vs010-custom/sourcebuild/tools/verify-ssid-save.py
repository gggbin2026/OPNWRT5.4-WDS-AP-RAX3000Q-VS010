#!/usr/bin/env python3
# r29.65bc · R 组护栏：WIFI 名字手动改能保存 / 独立双频即时生效 / 开机不回退
# 只读 + 临时目录 sh 真跑（完整跑 vs010-apply-config apply，stub uci 记录写入）
import pathlib, re, shutil, subprocess, sys, tempfile, os, json
S = pathlib.Path(__file__).resolve().parent.parent
R = S.parent.parent
F = S/'files'
bad=[]
def ck(c,m):
    if not c: bad.append(m)

AC = (F/'usr/sbin/vs010-apply-config').read_text(encoding='utf-8')
CT = (F/'usr/lib/lua/luci/controller/admin/vs010_setup.lua').read_text(encoding='utf-8')
MD = (F/'etc/init.d/vs010-mode').read_text(encoding='utf-8')
WP = (F/'usr/sbin/vs010-wds-pair').read_text(encoding='utf-8')
JS = (F/'www/vs010-setup.js').read_text(encoding='utf-8')
CKA= (S/'tools/check-all.sh').read_text(encoding='utf-8')
SAFE=(F/'usr/sbin/vs010-wifi-safe-reload.sh').read_text(encoding='utf-8')

# ── R1 前端 / 后端 / 回显 三处字段齐 ──
for k in ['ap_ssid','ap_key','ap2_ssid','ap2_key','ap5_ssid','ap5_key',
          'wds_ssid','wds_key','peer_ssid','peer_key','ht24','mgmt_proto']:
    ck("'"+k+"'" in JS, 'R1 前端 K 缺 '+k)
    ck('"'+k+'"' in CT, 'R1 LuCI KEYS 缺 '+k)
    ck(k in AC, 'R1 apply-config 缺 '+k)
ck('get_json(){' in AC, 'R1 get_json 不存在')
ck('"defaults":{' in AC, 'R1 出厂 defaults 不存在')

# ── R2 独立双频 SSID 保存即时生效（本轮核心修复） ──
ck('A2=$(cfg_get ap2_ssid); A5=$(cfg_get ap5_ssid)' in AC, 'R2 保存时未读独立 SSID')
ck('K2=$(cfg_get ap2_key);  K5=$(cfg_get ap5_key)' in AC, 'R2 保存时未读独立密码')
ck('_ss=$AS; _kk=$AK' in AC, 'R2 缺少回落统一值')
ck('[ -n "$A5" ] && _ss=$A5' in AC and '[ -n "$A2" ] && _ss=$A2' in AC,
   'R2 未按 radio 分流独立 SSID')
ck('uci -q set "wireless.$sec.ssid=$_ss"' in AC, 'R2 uci 仍写死 $AS')
ck('uci -q set "wireless.$sec.ssid=$AS"' not in AC, 'R2 旧覆盖写法未撤')
ck('S5=$(cfg_get ap5_ssid)' in MD and '[ -n "$S5" ] && _ss=$S5' in MD,
   'R2 开机 set_ap_ssid 分频逻辑被改坏')
ck('US=$(cfg_get ap_ssid); [ -n "$US" ] && SSID=$US' in MD,
   'R2 开机用户 SSID 优先被改坏')

# ── R3 WDS 侧 SSID 用户值优先 / 不被跟随覆盖 ──
ck('a=$(cfg_get wds_ssid); [ -n "$a" ] || a=WDS-Z' in WP, 'R3 WDS 主端 SSID 未读 user.cfg')
ck('p=$(cfg_get peer_ssid); [ -n "$p" ] && a=$p' in WP, 'R3 客户端目标 SSID 未读 user.cfg')
ck('uci -q set "wireless.$primary.ssid=$WDS_SSID"' in WP, 'R3 converge 未写 SSID')
_fo = re.search(r'^follow_peer\(\)\{.*?^\}', WP, re.S|re.M)
ck(bool(_fo) and 'ssid' not in _fo.group(0), 'R3 follow_peer 碰了 SSID（会覆盖用户改名）')
ck('follow_peer' in WP and 'converge >/dev/null 2>&1' in WP, 'R3 跟随链路缺失')

# ── R4 不改坏既有红线 ──
ck('eval "V_$k=$v"' not in AC, 'R4 重新引入 eval 注入面')
ck('VS010_NO_NET_RELOAD' in SAFE, 'R4 safe-reload no-reload 保证被改')
ck('/sbin/wifi reload' not in WP, 'R4 wds-pair 出现裸 reload')
ck("uci -q set wireless.$D2.disabled='1'" in (S/'tools/strip-protocols.sh').read_text(),
   'R4 WDS 2.4G 关闭被改')
ck('verify-ssid-save.py' in CKA, 'R4 R 组未挂 check-all.sh')

# ── R5 sh 真跑：完整跑 apply-config apply（AP 模式） ──
UCI_STUB = r"""#!/bin/sh
echo "uci $*" >> "$MOCK_LOG"
case "$*" in
  *"show wireless"*) echo "wireless.radio0=wifi-device"; echo "wireless.radio1=wifi-device"
                      echo "wireless.w0=wifi-iface"; echo "wireless.w1=wifi-iface" ;;
  *"get wireless.radio0.hwmode"*) echo 11axg ;;
  *"get wireless.radio1.hwmode"*) echo 11axa ;;
  *"get wireless.w0.device"*) echo radio0 ;;
  *"get wireless.w1.device"*) echo radio1 ;;
  *"get network.lan.ipaddr"*) echo 172.10.10.241 ;;
esac
exit 0
"""

def scenario(name, fields, expect_uci, expect_cfg):
    T = pathlib.Path(tempfile.mkdtemp(prefix='bcR_'))
    b=T/'bin'; d=T/'d'; log=T/'uci.log'
    b.mkdir(); d.mkdir()
    (d/'mode').write_text('ap\n'); (d/'role').write_text('ap\n')
    (b/'uci').write_text(UCI_STUB)
    for n in ('wifi','vs010-role','vs010-wds-pair','logger','ip'):
        (b/n).write_text('#!/bin/sh\necho "'+n+' $*" >> "$MOCK_LOG"\nexit 0\n')
    for f in b.iterdir(): f.chmod(0o755)
    inp=T/'in.txt'; inp.write_text(fields)
    env=dict(os.environ, VS010_DIR=str(d), VS010_PATH=str(b)+':/usr/sbin:/usr/bin:/sbin:/bin',
             MOCK_LOG=str(log))
    p=subprocess.run(['sh',str(F/'usr/sbin/vs010-apply-config'),'apply',str(inp)],
                     env=env,capture_output=True,text=True,timeout=30)
    ck(p.returncode==0, 'R5 %s：apply rc=%s %s'%(name,p.returncode,p.stderr[:120]))
    try: ok=json.loads(p.stdout.strip())['ok']==1
    except Exception: ok=False
    ck(ok, 'R5 %s：apply 未返回 ok=1（%s）'%(name,p.stdout[:160]))
    ulog=log.read_text() if log.exists() else ''
    cfg=(d/'user.cfg').read_text() if (d/'user.cfg').exists() else ''
    for kv in expect_uci:
        ck('uci -q set wireless.'+kv in ulog or 'uci -q set "wireless.'+kv in ulog,
           'R5 %s：uci 未写 %s'%(name,kv))
    for kv in expect_cfg:
        ck(kv in cfg, 'R5 %s：user.cfg 缺 %s'%(name,kv))
    shutil.rmtree(T,ignore_errors=True)

# a) 只改统一 SSID → 双频都写用户值
scenario('统一SSID=MyHome', 'mode=ap\nap_ssid=MyHome\nap_key=Pass8888\n',
         ['w0.ssid=MyHome','w1.ssid=MyHome'], ['ap_ssid=MyHome'])
# b) 独立双频 SSID（核心修复点）→ 2.4G/5G 各写各的
scenario('独立双频', 'mode=ap\nap_ssid=MyHome\nap_key=Pass8888\n'
         'ap2_ssid=Guest-2G\nap2_key=GuestPass8\nap5_ssid=Office-5G\nap5_key=OfficePass8\n',
         ['w0.ssid=Guest-2G','w1.ssid=Office-5G','w0.key=GuestPass8','w1.key=OfficePass8'],
         ['ap2_ssid=Guest-2G','ap5_ssid=Office-5G'])
# c) 中文 SSID（safe() 只挡 shell 元字符/控制字符，不挡 UTF-8）
scenario('中文SSID', 'mode=ap\nap_ssid=我家WiFi\nap_key=Pass8888\n',
         ['w0.ssid=我家WiFi','w1.ssid=我家WiFi'], ['ap_ssid=我家WiFi'])
# d) 只填 5G 独立 → 2.4G 回落统一值
scenario('仅5G独立', 'mode=ap\nap_ssid=MyHome\nap_key=Pass8888\nap5_ssid=Only5\n',
         ['w0.ssid=MyHome','w1.ssid=Only5'], ['ap5_ssid=Only5'])
# e) 顺带验证 ht24 / mgmt_proto 能落盘（controller KEYS 已补）
scenario('ht24+mgmt_proto', 'mode=ap\nap_ssid=MyHome\nht24=HT20\nmgmt_proto=dhcp\n',
         [], ['ht24=HT20','mgmt_proto=dhcp'])
print('  R5 sh 真跑 5 场景完成（统一 / 独立双频 / 中文 / 单频回落 / ht24+mgmt_proto）')

# ── R6 抽 set_ap_ssid 函数体真跑：开机用户值不回退 ──
m=re.search(r'^set_ap_ssid\(\)\{.*?^\}', MD, re.S|re.M)
ck(bool(m), 'R6 抽不到 set_ap_ssid')
if m:
    stub=r"""#!/bin/sh
D="$1"; export D
cfg_get(){ sed -n "s/^$1=//p" "$D/user.cfg" 2>/dev/null | head -n1; }
uci(){ [ "$1" = -q ] && shift; echo "$*" >> "$D/uci.log"; case "$*" in
  *"show wireless"*) echo "wireless.radio0=wifi-device"; echo "wireless.radio1=wifi-device"
                      echo "wireless.w0=wifi-iface"; echo "wireless.w1=wifi-iface" ;;
  *"get wireless.radio0.hwmode"*) echo 11axg ;;
  *"get wireless.radio1.hwmode"*) echo 11axa ;;
  *"get wireless.w0.device"*) echo radio0 ;;
  *"get wireless.w1.device"*) echo radio1 ;;
esac; return 0; }
log(){ :; }
"""
    T=pathlib.Path(tempfile.mkdtemp(prefix='bcR6_'))
    (T/'user.cfg').write_text('ap_ssid=MyHome\nap_key=Pass8888\nap2_ssid=Guest-2G\nap5_ssid=Office-5G\n')
    (T/'run.sh').write_text(stub+'\n'+m.group(0)+'\nset_ap_ssid\n')
    r=subprocess.run(['sh',str(T/'run.sh'),str(T)],capture_output=True,text=True,timeout=20)
    ulog=(T/'uci.log').read_text() if (T/'uci.log').exists() else ''
    ck(r.returncode==0 and 'wireless.w0.ssid=Guest-2G' in ulog
       and 'wireless.w1.ssid=Office-5G' in ulog and 'wireless.w0.ssid=AP' not in ulog,
       'R6 开机把用户 SSID 改回出厂 AP（rc=%s %s）'%(r.returncode,r.stderr[:100]))
    shutil.rmtree(T,ignore_errors=True)
    print('  R6 set_ap_ssid 真跑：开机用户 SSID / 独立双频均不回退')

print('R-GUARANTEE: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for x in bad: print('  🔴 '+x)
sys.exit(1 if bad else 0)
