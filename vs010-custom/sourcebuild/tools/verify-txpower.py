#!/usr/bin/env python3
# r29.65ax · O 组护栏：发射功率 28 dBm 默认 / 全档下拉 / 用户值不回退
# 只读 + 临时目录真跑（不联网 / 不改仓库 / 跑完删临时目录）
import hashlib, json, os, pathlib, re, shutil, subprocess, sys, tempfile
S = pathlib.Path(__file__).resolve().parent.parent          # sourcebuild
R = S.parent.parent                                        # 仓库根
F = S/'files'
bad = []
def ck(c, m):
    if not c: bad.append(m)

JS = (F/'www/vs010-setup.js').read_text(encoding='utf-8')
AC = (F/'usr/sbin/vs010-apply-config').read_text(encoding='utf-8')
MD = (F/'etc/init.d/vs010-mode').read_text(encoding='utf-8')
TK = (F/'usr/sbin/vs010-tick').read_text(encoding='utf-8')
BR = (F/'www/cgi-bin/bridge').read_text(encoding='utf-8')
VS = (F/'www/cgi-bin/vs010').read_text(encoding='utf-8')
AP = (F/'www/cgi-bin/apstatus').read_text(encoding='utf-8')
UB = (S/'variant/ubnt-index.html').read_text(encoding='utf-8')   # r29.65cu 合一后根页即 UBNT 界面

# ── O1 设置台：1–30 全档 + auto 下拉，出厂 28，旧文本框已撤 ──
for k in ['var TX_OPTS=', "for(var i=1;i<=30;i++)", "['auto','auto · 驱动默认(20 dBm)']",
          "i+' dBm'+(i===28?'（出厂默认）':'')", "selLabels('txpower','发射功率'",
          '1–30 dBm 全档 + auto', 'HT20/HT80 是频宽不是功率',
          "if(!hit && val!=='' && val!=null)"]:
    ck(k in JS, 'O1 设置台缺 ' + k)
ck("f('txpower','发射功率'" not in JS, 'O1 旧文本框未撤')
ck("txpower:'28'" in JS, 'O1 前端出厂默认不是 28')
ck("['HT160','HT80','HT40']" in JS and "ht24:'HT40'" in JS, 'O1 频宽下拉被误改')
ck("'htmode','ht24','txpower'" in JS, 'O1 字段清单被误改')

# ── O2 五条链路同口径：user.cfg 真源 / 28 出厂 / 1–30 / auto ──
for name, t in [('apply-config', AC), ('vs010-mode', MD), ('vs010-tick', TK),
                ('cgi-bin/bridge', BR), ('cgi-bin/vs010', VS), ('cgi-bin/apstatus', AP)]:
    ck('txpower=' in t, 'O2 ' + name + ' 未读 user.cfg 的 txpower')
    ck('28' in t, 'O2 ' + name + ' 缺 28 dBm 出厂默认')
for k in ['apply_txpower(){', '  apply_txpower', 'case "$TX" in auto) uci -q delete',
          "printf '\"txpower\":\"%s\",'", '1–30 dBm 或 auto']:
    ck(k in AC, 'O2 apply-config 缺 ' + k)
ck('apply_txpower(){' in AC, 'O2 apply_txpower 未定义')
ck('\n  apply_txpower\n' in AC, 'O2 ④ 段未调用 apply_txpower')
for k in ['case "$TXU" in auto) return 0', 'TXU=$(sed -n', 'case "$tp" in \'\'|0)']:
    ck(k in TK, 'O2 tick 补洞缺 ' + k)
ck('uci -q set "wireless.$x.txpower=28"' not in TK, 'O2 tick 仍写死补 28（会覆盖用户值）')
for k in ['RF_TXPOWER="$TXU"', 'get_conf RF_TXPOWER']:
    ck(k in BR, 'O2 cgi-bin/bridge 缺 ' + k)
ck('"txpower":"%s"' in VS and 'TXCUR' in VS, 'O2 状态 CGI 未回传功率')
# ★ r29.65ay P0 防回归：iwinfo 硬件实际功率不得覆盖「设定值」TXPWR
ck('TXPWR="$t"' not in BR and 'TXPWR="$TX_HW"' not in BR,
   'O8 网桥 CGI 又把硬件实测功率覆盖了设定值（会显示成 20）')
ck('TX_HW=' in BR and '"txpower_hw": $TX_HW' in BR, 'O8 硬件实际功率未单独取证')
for pg in ['ap.html','bridge.html','site/ap/index.html','site/bridge/index.html']:
    t=(R/'vs010-custom/demo'/pg).read_text(encoding='utf-8')
    ck('var TX_OPTS=' in t and "selLabels('txpower'" in t,
       'O9 demo 预览页未同步全档下拉 '+pg)
    ck("f('txpower','发射功率'" not in t, 'O9 demo 预览页残留旧文本框 '+pg)
ck("esc(r.txpower||'28')+' dBm" in (R/'vs010-custom/demo/ubnt-预览.html').read_text(encoding='utf-8'),
   'O9 ubnt 预览页功率仍显示 auto / 无单位')
ck('\\"txpower\\":\\"$(jesc "$TXCUR")\\"' in AP, 'O2 apstatus 射频列表缺功率')
ck("set('r1-tx',(D.r1_tx?D.r1_tx+' dBm':'—')" in UB and 'esc(r.txpower||TP)' not in UB,
   'O2 根界面功率未走 CGI 真值 / 仍写死 28 / auto')

# ── O3 sh -n / node --check ──
for rel in ['usr/sbin/vs010-apply-config', 'etc/init.d/vs010-mode', 'usr/sbin/vs010-tick',
            'www/cgi-bin/bridge', 'www/cgi-bin/vs010', 'www/cgi-bin/apstatus']:
    p = subprocess.run(['sh', '-n', str(F/rel)], capture_output=True, text=True)
    ck(p.returncode == 0, 'O3 sh -n 失败 ' + rel + ' ' + p.stderr[:100])
node = shutil.which('node')
if node:
    p = subprocess.run([node, '--check', str(F/'www/vs010-setup.js')], capture_output=True, text=True)
    ck(p.returncode == 0, 'O3 node --check 失败 ' + p.stderr[:120])

# ── O4 真跑 A：面板保存立即写 uci（fake uci 记录调用）──
base = pathlib.Path(tempfile.mkdtemp(prefix='vs010-tx-'))
b = base/'bin'; d = base/'d'; b.mkdir(parents=True); d.mkdir(parents=True)
(d/'mode').write_text('wds\n'); (d/'role').write_text('ap\n')
(b/'uci').write_text('''#!/bin/sh
LOG="$UCI_LOG"; [ -n "$LOG" ] || LOG=/dev/null
printf '%s\\n' "$*" >> "$LOG"
case "$*" in
  *"show wireless"*) echo 'wireless.radio0=wifi-device'; echo 'wireless.radio1=wifi-device'; echo 'wireless.w0=wifi-iface'; exit 0 ;;
esac
case "$*" in
  *"get network.lan.ipaddr"*) echo 172.10.10.241; exit 0 ;;
  *"get network.lan.netmask"*) echo 255.255.252.0; exit 0 ;;
  *"get "*txpower*) printf '%s\\n' "${UCI_TX:-}"; exit 0 ;;
esac
exit 0
''')
for n in ('wifi', 'vs010-role', 'vs010-wds-pair', 'logger', 'uhttpd', 'ip', 'iw', 'sync'):
    (b/n).write_text('#!/bin/sh\nexit 0\n')
for f in b.iterdir(): f.chmod(0o755)
env = dict(os.environ, VS010_DIR=str(d), VS010_PATH=str(b)+':/usr/sbin:/usr/bin:/sbin:/bin',
           UCI_LOG=str(base/'uci.log'))

def run(args, fields=None):
    (base/'uci.log').write_text('')
    cmd = ['sh', str(F/'usr/sbin/vs010-apply-config')] + list(args)
    if fields is not None:
        (base/'in.txt').write_text(fields); cmd.append(str(base/'in.txt'))
    p = subprocess.run(cmd, env=env, capture_output=True, text=True, timeout=30, cwd=str(S))
    return p.returncode, p.stdout.strip(), (base/'uci.log').read_text()

def saved(d): return (d/'user.cfg').read_text() if (d/'user.cfg').is_file() else ''

# ① 从未保存 → 出厂 28 立即写进两个 radio
(d/'user.cfg').unlink(missing_ok=True)
rc, out, log = run(['apply'], 'ap_ssid=Test\n')
ck(rc == 0 and '"ok":1' in out, 'O4 空配置 apply 失败 ' + out[:120])
ck('set wireless.radio0.txpower=28' in log and 'set wireless.radio1.txpower=28' in log,
   'O4 出厂默认未立即写 28 dBm')
print('  真跑 A① 出厂默认 → uci 立即写 28 dBm ✅')
# ② 用户改 20（user.cfg 预置）→ 补 20 而不是 28
(d/'user.cfg').write_text('txpower=20\n')
rc, out, log = run(['apply'], 'ap_ssid=Test\n')
ck('set wireless.radio0.txpower=20' in log and 'set wireless.radio1.txpower=20' in log,
   'O4 用户 20 dBm 被回退')
ck('set wireless.radio0.txpower=28' not in log, 'O4 用户 20 被写回 28')
ck('txpower=20' in saved(d), 'O4 user.cfg 丢了用户 20')
print('  真跑 A② 用户改 20 → 保存即写 20、不回退 28 ✅')
# ③ 面板改成 23 → user.cfg + uci 同时 23
rc, out, log = run(['apply'], 'txpower=23\n')
ck('txpower=23' in saved(d) and 'set wireless.radio0.txpower=23' in log, 'O4 改 23 未生效')
print('  真跑 A③ 面板改 23 → user.cfg + uci 同时 23 ✅')
# ④ 面板改成 28
rc, out, log = run(['apply'], 'txpower=28\n')
ck('txpower=28' in saved(d) and 'set wireless.radio0.txpower=28' in log, 'O4 改 28 未生效')
# ⑤ auto = 显式恢复驱动默认 → 删 option，不写数值
rc, out, log = run(['apply'], 'txpower=auto\n')
ck('delete wireless.radio0.txpower' in log, 'O4 auto 未删 uci option')
ck('set wireless.radio0.txpower=' not in log, 'O4 auto 仍写了数值')
print('  真跑 A⑤ auto → 删 uci option（驱动默认），不偷改回 28 ✅')
# ⑥ 非法值仍拒绝
rc, out, log = run(['apply'], 'txpower=99\n')
ck('"ok":0' in out, 'O4 99 dBm 未被拒绝')
# ⑦ get 回显：空配置 → 28；用户 20 → 20
(d/'user.cfg').unlink(missing_ok=True)
rc, out, _ = run(['get'])
try: ck(json.loads(out)['txpower'] == '28', 'O4 get 空配置未回显 28')
except Exception: ck(False, 'O4 get 输出非 JSON ' + out[:100])
(d/'user.cfg').write_text('txpower=20\n')
rc, out, _ = run(['get'])
try: ck(json.loads(out)['txpower'] == '20', 'O4 get 未跟随用户 20')
except Exception: ck(False, 'O4 get 输出非 JSON ' + out[:100])
print('  真跑 A⑦ get 回显：空→28 / 用户 20→20 ✅')

# ── O5 真跑 B：tick 补洞逻辑（从真实脚本抽取 tx_check 原样执行）──
m = re.search(r'\ntx_check\(\)\{(.*?)\n\}', TK, re.S)
ck(bool(m), 'O5 抽不到 tx_check 函数')
if m:
    body = m.group(0)
    tw = base/'wireless'; tw.write_text('fake\n')
    body = body.replace('/etc/config/wireless', str(tw))
    body = body.replace('/etc/vs010/user.cfg', str(base/'user.cfg'))
    ucifile = b/'uci2'
    ucifile.write_text('''#!/bin/sh
LOG="$TICK_UCI_LOG"; [ -n "$LOG" ] || LOG=/dev/null
printf '%s\\n' "$*" >> "$LOG"
case "$*" in
  *"show wireless"*) echo 'wireless.radio0=wifi-device'; echo 'wireless.radio1=wifi-device'; exit 0 ;;
  *"get "*txpower*) printf '%s\\n' "${TICK_CUR:-}"; exit 0 ;;
esac
exit 0
''')
    ucifile.chmod(0o755)
    def tick(user, cur=''):
        (base/'user.cfg').write_text(user)
        lg = base/'tick.log'; lg.write_text('')
        sh = '#!/bin/sh\nPATH="%s:$PATH"\nexport PATH\nuci() { command uci2 "$@"; }\nlog() { echo "$*" >> "%s"; }\n%s\ntx_check\n' % (b, lg, body)
        e = dict(os.environ, TICK_UCI_LOG=str(base/'tick_uci.log'),
                 TICK_CUR=cur, PATH=str(b)+':'+os.environ.get('PATH',''))
        (base/'tick_uci.log').write_text('')
        p = subprocess.run(['sh', '-c', sh], env=e, capture_output=True, text=True, timeout=20)
        return (base/'tick_uci.log').read_text(), p.stdout + p.stderr
    l, _ = tick('txpower=20\n')                 # 用户 20，wireless 被清空 → 补 20
    ck('set wireless.radio0.txpower=20' in l and '=28' not in l, 'O5 用户 20 被补成 28')
    l, _ = tick('')                              # 从未设置 → 补 28
    ck('set wireless.radio0.txpower=28' in l, 'O5 出厂默认未补 28')
    l, _ = tick('txpower=auto\n')                # 用户选 auto → 不补
    ck('set wireless' not in l, 'O5 auto 被偷偷补了数值')
    l, _ = tick('txpower=20\n', cur='20')       # 已是用户值 → 零写
    ck('set wireless' not in l, 'O5 已生效仍重复写（会累积日志）')
    print('  真跑 B tick 补洞：用户 20→补 20 / 空→补 28 / auto→不补 / 已是数值→零写 ✅')

shutil.rmtree(base, ignore_errors=True)

# ── O6 文档 / 护栏挂载 ──
ck((R/'VS010-5.4-r29.65ax-配置设置界面清单.md').is_file()
   and '| **O1**' in (R/'VS010-5.4-r29.65ax-配置设置界面清单.md').read_text(encoding='utf-8'),
   'O6 O 组清单缺')
ck((R/'VS010-5.4-r29.65ax-发射功率28dBm与不回退.md').is_file(), 'O6 ax 说明文档缺')
ck('verify-txpower.py' in (S/'tools/check-all.sh').read_text(encoding='utf-8'), 'O6 check-all.sh 未挂 O 组')

print('TXPOWER-GUARANTEE: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
for x in bad: print('  🔴 ' + x)
sys.exit(1 if bad else 0)
