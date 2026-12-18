#!/usr/bin/env python3
# r29.65ba · P 组护栏：AP / WDS 出厂信道自动 / WDS 2.4G 保持关闭 / 用户值不回退
# 只读 + 临时目录 sh 真跑（抽出 auto_channel 原函数体，stub uci/cfg_get/log）
import pathlib, re, shutil, subprocess, sys, tempfile
S = pathlib.Path(__file__).resolve().parent.parent
R = S.parent.parent
F = S/'files'
bad=[]
def ck(c,m):
    if not c: bad.append(m)

MD = (F/'etc/init.d/vs010-mode').read_text(encoding='utf-8')
AC = (F/'usr/sbin/vs010-apply-config').read_text(encoding='utf-8')
JS = (F/'www/vs010-setup.js').read_text(encoding='utf-8')
WDS= (F/'usr/sbin/vs010-wds-pair').read_text(encoding='utf-8')
STR= (S/'tools/strip-protocols.sh').read_text(encoding='utf-8')
CKA= (S/'tools/check-all.sh').read_text(encoding='utf-8')

# ── P1 出厂默认：编译期 / 开机 / 面板 / 保存 四处都是 auto ──
ck("uci -q set wireless.$D5.channel='auto'" in STR, 'P1 编译期 5G 信道不是 auto')
ck("uci -q set wireless.$D2.channel='auto'" in STR, 'P1 编译期 2.4G 信道不是 auto')
ck('"ch5g":"auto","ch24g":"auto"' in AC, 'P1 出厂 defaults 不是双 auto')
ck("ch5g:'auto',ch24g:'auto'" in JS, 'P1 设置台默认不是双 auto')
ck("C5=$(cfg_get ch5g); [ -n \"$C5\" ] || C5=auto" in MD, 'P1 开机归一缺 ch5g=auto 兜底')
ck("C2=$(cfg_get ch24g); [ -n \"$C2\" ] || C2=auto" in MD, 'P1 开机归一缺 ch24g=auto 兜底')
ck("auto_channel" in MD.split('start()')[0], 'P1 scrub 未调用 auto_channel')
ck('WANT=$C5' in MD and 'WANT=$C2' in MD, 'P1 开机归一未按 user.cfg 分流 5G/2.4G')
ck("信道归一 auto（改" not in MD, 'P1 仍是旧版无脑归一 auto')
ck('信道归一：5G=' in MD, 'P1 新版归一日志缺失')

# ── P2 WDS 2.4G 保持不启用（三处 disabled 一字不动） ──
ck("uci -q set wireless.$D2.disabled='1'" in STR, 'P2 编译期 WDS 2.4G 未 disabled')
ck('uci -q set "wireless.$r.disabled=1"' in WDS, 'P2 wds-pair converge 未关非 5G radio')
ck('2.4G 已关闭（仅 5G 桥接）' in MD or '2.4G 关闭' in MD, 'P2 WDS 2.4G 关闭文案丢失')
ck("uci -q set \"wireless.$d.disabled=0\"" in WDS, 'P2 WDS 5G 回程未启用')
_ac = re.search(r'^auto_channel\(\)\{.*?^\}', MD, re.S|re.M)
ck('MODE_FILE:-/etc/vs010/mode' in MD, 'P1 开机归一未保留 WDS 跟随值')
ck(bool(_ac) and 'disabled' not in _ac.group(0),
   'P2 auto_channel 碰了 disabled（WDS 2.4G 可能被打开）')

# ── P3 护栏自身挂载 ──
ck('verify-channel-auto.py' in CKA, 'P3 P 组未挂进 check-all.sh')
ck('P 组（AP/WDS 信道自动' in CKA, 'P3 check-all 缺 P 组提示')

# ── P4 sh 真跑：抽出 auto_channel 原函数体，stub uci / cfg_get / log ──
m = re.search(r'^auto_channel\(\)\{.*?^\}', MD, re.S|re.M)
ck(bool(m), 'P4 抽不到 auto_channel 函数体')
if m:
    body = m.group(0)
    stub = (S/'tools/_channel_auto_stub.sh').read_text(encoding='utf-8')
    run = stub + '\n' + body + '\nauto_channel\n'
    def scenario(name, usercfg, radios, expect):
        T = pathlib.Path(tempfile.mkdtemp(prefix='baP_'))
        (T/'wireless').write_text('x')
        (T/'user.cfg').write_text(usercfg)
        for sec, kv in radios.items():
            (T/(sec+'.dev')).write_text('\n'.join('%s=%s'%(k,v) for k,v in kv.items())+'\n')
        p = T/'run.sh'; p.write_text(run)
        r = subprocess.run(['sh', str(p), str(T)], capture_output=True, text=True)
        ok = r.returncode==0
        got = {}
        for sec in radios:
            txt=(T/(sec+'.dev')).read_text()
            got[sec]={l.split('=',1)[0]:l.split('=',1)[1] for l in txt.splitlines() if '=' in l}
        for sec, key, want in expect:
            ck(ok and got.get(sec,{}).get(key)==want,
               'P4 %s：%s.%s 期望 %s，实得 %s (rc=%s %s)'%(
                 name,sec,key,want,got.get(sec,{}).get(key),r.returncode,r.stderr[:80]))
        shutil.rmtree(T, ignore_errors=True)

    # A 出厂默认（AP/WDS 同一份 uci 形态）：双 radio 都归一 auto，disabled 不动
    scenario('出厂默认→双 auto', '',
      {'radio0':{'hwmode':'11axg','channel':'6','disabled':'0'},
       'radio1':{'hwmode':'11axa','channel':'36','disabled':'0'}},
      [('radio0','channel','auto'),('radio1','channel','auto'),
       ('radio0','disabled','0'),('radio1','disabled','0')])
    # B WDS 扫描锁定 ch5g=36：开机保留 36，2.4G 仍 auto 且 disabled=1 不被打开
    scenario('WDS锁定36→不被改回', 'ch5g=36\n',
      {'radio0':{'hwmode':'11axg','channel':'auto','disabled':'1'},
       'radio1':{'hwmode':'11axa','channel':'36','disabled':'0'}},
      [('radio1','channel','36'),('radio0','channel','auto'),
       ('radio0','disabled','1'),('radio1','disabled','0')])
    # C AP 用户手选双信道：两个都保留
    scenario('AP手选44/6→都保留', 'ch5g=44\nch24g=6\n',
      {'radio0':{'hwmode':'11axg','channel':'1','disabled':'0'},
       'radio1':{'hwmode':'11axa','channel':'36','disabled':'0'}},
      [('radio0','channel','6'),('radio1','channel','44')])
    # D 已是 auto：零写（commit 次数由 n=0 保证，这里验值不变即等价）
    scenario('已auto→零漂移', '',
      {'radio0':{'hwmode':'11axg','channel':'auto','disabled':'1'},
       'radio1':{'hwmode':'11axa','channel':'auto','disabled':'0'}},
      [('radio0','channel','auto'),('radio1','channel','auto'),
       ('radio0','disabled','1')])
    # E WDS 显式设了 2.4G 信道也不影响「2.4G 不启用」
    scenario('WDS 2.4G仍不启用', 'ch5g=149\nch24g=11\n',
      {'radio0':{'hwmode':'11axg','channel':'auto','disabled':'1'},
       'radio1':{'hwmode':'11axa','channel':'36','disabled':'0'}},
      [('radio0','disabled','1'),('radio0','channel','11'),
       ('radio1','channel','149')])
    # F WDS 客户端跟随值（r29.65bb）：开机不被 auto_channel 写回 auto
    T = pathlib.Path(tempfile.mkdtemp(prefix='baP6_'))
    (T/'wireless').write_text('x'); (T/'user.cfg').write_text('')
    (T/'mode').write_text('wds\n'); (T/'wds.follow_ch').write_text('149\n')
    for sec,kv in {'radio0':{'hwmode':'11axg','channel':'auto','disabled':'1'},
                   'radio1':{'hwmode':'11axa','channel':'36','disabled':'0'}}.items():
        (T/(sec+'.dev')).write_text('\n'.join('%s=%s'%(k,v) for k,v in kv.items())+'\n')
    run6 = stub + '\nMODE_FILE="%s/mode"\nFOLLOW_FILE="%s/wds.follow_ch"\n'%(T,T) + body + '\nauto_channel\n'
    p6=T/'run.sh'; p6.write_text(run6)
    r6=subprocess.run(['sh',str(p6),str(T)],capture_output=True,text=True)
    g6={s:dict(l.split('=',1) for l in (T/(s+'.dev')).read_text().splitlines() if '=' in l)
        for s in ['radio0','radio1']}
    ck(r6.returncode==0 and g6['radio1']['channel']=='149' and g6['radio0']['disabled']=='1',
       'P4 WDS 跟随值开机被写回 auto / 或 2.4G 被打开（rc=%s）'%r6.returncode)
    shutil.rmtree(T,ignore_errors=True)
    print('  P4 sh 真跑 6 场景完成（出厂自动 / WDS 锁定 / AP 手选 / 零漂移 / 2.4G 不启用 / 跟随保留）')

print('P-GUARANTEE: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for x in bad: print('  🔴 '+x)
sys.exit(1 if bad else 0)
