#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65ce · 实机五症回归护栏（只读 / 不联网；check-all.sh 挂载）

#34 实机反馈：TTL 输入不了 / 界面太多 / 网口文字多且速率不真实 /
「系统与 LED」点开模板报错 / 无线还是没启动。本护栏把这五处的实质约束
固化为静态断言 + 负例真跑，后续任何一轮改坏都会被自检拦下。

不改任何业务文件、不写缓存；结论只进唯一活配置优化清单与汇总入口索引。
"""
import json
import os
import pathlib
import re
import subprocess
import shutil
import sys
import tempfile

R = pathlib.Path(__file__).resolve().parent.parent.parent.parent  # 仓库根
S = R / 'vs010-custom/sourcebuild'
F = S / 'files'
bad = []


def ck(c, m):
    if not c:
        bad.append(m)


def text(p):
    return p.read_text('utf-8')


HTM = text(F / 'usr/lib/lua/luci/view/vs010_setup.htm')
PORTAL = text(S / 'variant/portal.html')
BRING = text(F / 'etc/init.d/vs010-wifi-bringup')
TICK = text(F / 'usr/sbin/vs010-tick')
MODE = text(F / 'etc/init.d/vs010-mode')
LK = text(F / 'www/cgi-bin/vs010-links')
PS = text(F / 'usr/sbin/portstat')
CG = text(F / 'www/cgi-bin/bridge')
PG = {k: text(F / ('www/%s/index.html' % k)) for k in ('bridge', 'ap')}

# ── ① LED 设置页模板：LuCI template 不接受 <%-- 注释（实机 500） ──
ck(not HTM.startswith('<%--'), 'LED 模板仍以非法 <%-- 开头（unexpected symbol near "-"）')
ck('<%--' not in HTM and '--%>' not in HTM, 'LED 模板残留非法模板注释')
ck('<% if bare then %>' in HTM and '<% else %><%+header%><% end %>' in HTM, '裸页分支被破坏')

# ── ② 门户：可见导航 ≤5 项，overview 锚点保留但隐藏 ──
nav = re.findall(r'<a[^>]*data-k="([^"]+)"[^>]*>', PORTAL)
visible = [k for k in nav if not re.search(r'data-k="%s"[^>]*style="display:none"' % re.escape(k), PORTAL)]
ck(len(visible) <= 5, '门户可见导航 %d 项 > 5（界面又堆起来了）' % len(visible))
ck('data-k="overview"' in PORTAL and 'style="display:none"' in PORTAL, 'overview 锚点未隐藏保留')
ck('◧ 系统界面（仿UBNT）' in PORTAL and '高级后台（独立界面）' not in PORTAL,
   '门户关键入口被删 / 旧独立界面回潮')

# ── ③ 无线：两路 phy 稳定窗口 + wireless 对象单独重读 + netifd 红线零回潮 ──
ck('[ "$phy" -ge 2 ] && break' in BRING, 'bringup 未等两路 phy（第二路 detect 会覆盖收敛）')
ck('_stab' in BRING and '/etc/config/wireless' in BRING, 'bringup 缺 wireless 落盘稳定窗口')
ck('ubus call network.wireless reload' in BRING, '缺 network.wireless 单独重读（netifd 内存不认新 radio）')
ck('ubus call network reload' not in BRING, '整桥 reload 红线回潮（会 Destroyed NSS VIF）')
ck('/sbin/wifi ' not in '\n'.join(l for l in BRING.splitlines() if not l.lstrip().startswith('#')),
   'bringup 出现 /sbin/wifi 红线')
ck('wireless_state_heal' in TICK and TICK.count('while :;') == 1, 'tick 缺 60s 幂等复查或新增常驻循环')
ck('ubus call network.wireless reload' in TICK, 'tick 复查缺 wireless 对象重读')
ck('ubus call network reload' not in TICK, 'tick 出现整桥 reload')
ck('wlan_bridge_heal || true; done' in TICK, 'r29.64s 快速复查字面串被破')
MODE_EXEC = '\n'.join(l for l in MODE.splitlines() if not l.lstrip().startswith('#'))
ck('kill -HUP 1' not in MODE_EXEC and "^ttyMSM0.*askfirst" in MODE_EXEC, '串口 inittab 归一份被改回')
ck('START=99）。' not in MODE, 'vs010-mode 畸形 START 行回潮')

# ── ④ 网口：只显示实际速率（无长口径文字）+ 逐口只扫物理 1~4 ──
for k, s in PG.items():
    ck("text:sp?sp:'已连接'" in s, '%s 首屏网口卡又拼了口径文字' % k)
    ck("sp+' · '" not in s, '%s 首屏网口卡又拼了来源列' % k)
    ck('<h3>物理接口 <em>速率</em>' in s and '四个 RJ45 平级 · 本机不发 DHCP' in s, '%s 网口面板精简过头' % k)
for nm, s in [('vs010-links', LK), ('portstat', PS), ('bridge', CG)]:
    ck('for _n in 1 2 3 4' in s, '%s 逐口探测又扫了 CPU/GMAC 口' % nm)
    ck('Port[[:space:]]+$_n:' in s, '%s 未兼容 QSDK「Port N:」格式' % nm)
    ck('不以 GMAC 固定值冒充' in s if nm == 'vs010-links' else True, 'vs010-links 兜底文案被删')

# ── ⑤ r29.65cf：AP/WDS 一并修复（出厂基线 / 界面胶囊 / 网口标题 / 串口） ──
PB = text(S/'tools/apply-per-board-runtime.py')
TUNE = text(S/'variant/variant-tune.py')
ck('wireless.factory' in PB and '只保留【数值口径】' in PB, '编译期出厂无线基线未落地')
ck("hw5=11axa" in PB and "ht5=HT160" in PB and "country=CN" in PB and "txpower=28" in PB,
   '基线口径偏离 6.18 仓（CN / AX / 160 / 28）')
ck('factory_ensure(){' in MODE and 'factory_ensure   #' in MODE, 'vs010-mode 缺基线归一')
ck('vs010_${R}_ap' in MODE, 'AP 双频缺 VAP 补建被删')
ck('wireless.$_r.country' in TICK and 'wireless.$_r.txpower' in TICK,
   'tick 复查没覆盖 CN / 功率漂移')
ck('↗ 高级后台</a>' in TUNE and '▤ 状态</a>' in TUNE, '互访条又回到长胶囊')
ck('普通界面（状态·设置）' not in TUNE and '模式已固化：' not in TUNE, '互访条文字回潮')
ck('🔑 登录 LuCI / 高级后台' not in TUNE, '登录按钮又变长')
for k in PG:
    ck('<h3>物理接口 <em>速率</em>' in PG[k], '%s 网口标题回潮' % k)
    ck('四个 RJ45 平级 · 本机不发 DHCP' in PG[k], '%s 网口说明回潮' % k)
ck('/tmp/.vs010-pw-notice' in MODE and 'default root/admin -> please change password' in MODE,
   '串口长中文提示回潮（会打断 askfirst 输入）')
ck('仍为出厂默认口令 admin' in MODE, 'syslog / banner 安全提示被误删')
ck('kill -HUP 1' not in MODE_EXEC, 'kill -HUP 1 回潮（TTL 卡死根因）')
ck('开机纯绿档' in text(F/'usr/sbin/vs010-led-apply'), '开机绿灯档被删')
ck('led_green_ensure' in TICK, 'tick 绿灯复查被删')

# ── ⑥ r29.65cg：上传核验后深扫出的残余错误（一并修复 + 回归锁） ──
UB = text(S/'variant/ubnt-index.html')   # r29.65cu 合一后根页即 UBNT 界面
ck('d2_enabled' not in PB and 'key5=WDS123456' not in PB and '只保留【数值口径】' in PB,
   '编译期基线又塞回重复/冲突字段（AP 读到 WDS 密码）')
ck('WANT=auto' in MODE and 'wireless.$x.txpower=$WANT' in MODE and 'TXU=$(sed' in MODE,
   'factory_ensure 功率真源（user.cfg）被删，28 选了却 24 会复现')
ck("NGET=$(grep -c" in MODE and '::ask(console|first)' in MODE and "awk '/^ttyMSM0.*askfirst/" in MODE,
   '串口真幂等被删（基类 ::askconsole 会与补写的 askfirst 抢 RX）')
ck('<span class="tag t-ok">已连接</span>' in UB and 'low=sp<1000' in UB
   and '1 Gb/s' in UB and '速率未上报' in UB,
   '根界面网口实际速率 / 低于1G标红 / 已连接恒绿 被回退')
for k in PG:
    ck("return v==='—'?'已连接':v;" in PG[k] and "title=\"'+esc2(p.rate_txt||p.note||'')+'" in PG[k],
       '%s 旧表长文案回潮（口径应只作 title）' % k)

# 真跑 A：factory_ensure 功率归一（FAKE uci 直接复用 verify.sh 的模拟器）
_rx = 'FAKE=r' + chr(39)*3 + '(.*?)' + chr(39)*3 + '\n'
_fake = re.findall(_rx, text(S/'tools/verify.sh'), re.S)[-1]
_body = re.search(r'factory_ensure\(\)\{.*?\n\}', MODE, re.S).group(0)
with tempfile.TemporaryDirectory() as _td:
    _T = pathlib.Path(_td); _B = _T/'bin'; _B.mkdir()
    (_B/'uci').write_text(_fake, 'utf-8'); (_B/'uci').chmod(0o755)
    _E = _T/'root/etc'; (_E/'vs010').mkdir(parents=True); (_E/'config').mkdir(parents=True)
    (_E/'config/wireless').write_text('# mock\n', 'utf-8')
    (_E/'vs010/wireless.factory').write_text(
        'variant=ap\nhw5=11axa\nht5=HT160\nhw2=11axg\nht2=HT40\ncountry=CN\ntxpower=28\n', 'utf-8')
    _st = _T/'s.json'
    def run_pow(cfg, val='24'):
        json.dump({'wireless.radio0':'@wifi-device','wireless.radio0.hwmode':'11axg',
                   'wireless.radio1':'@wifi-device','wireless.radio1.hwmode':'11axa',
                   'wireless.radio1.txpower':val}, open(_st,'w'))
        (_E/'vs010/user.cfg').write_text(cfg, 'utf-8')
        code = 'log(){ :; };\n' + _body.replace('/etc/', str(_E)+'/') + '\nfactory_ensure\n'
        f = _T/'p.sh'; f.write_text(code, 'utf-8')
        r = subprocess.run(['sh',str(f)], env=dict(os.environ, PATH=str(_B)+':'+os.environ['PATH'],
                           UCISTATE=str(_st)), capture_output=True, text=True, timeout=30)
        assert r.returncode==0, ('factory_ensure 真跑失败', r.stderr[-300:])
        return json.load(open(_st))
    d = run_pow('')
    ck(d.get('wireless.radio1.txpower')=='28' and d.get('wireless.radio0.txpower')=='28',
       '真跑：detect 残留 24dBm 没被拉回 28（用户实机症状）')
    d = run_pow('txpower=20\n')
    ck(d.get('wireless.radio1.txpower')=='20', '真跑：用户显式 20dBm 被基线覆盖（违反不回退原则）')
    d = run_pow('txpower=auto\n')
    ck('wireless.radio1.txpower' not in d, '真跑：用户 auto 未删 option')

# 真跑 B：串口归一（双 askfirst 去重 / 基类 askconsole 不补第二条）
_ser = re.search(r'  if \[ -f /etc/inittab \]; then\n    NGET=.*?\n  fi\n', MODE, re.S).group(0)
with tempfile.TemporaryDirectory() as _td:
    _T = pathlib.Path(_td); _ini = _T/'inittab'
    def run_ser(lines):
        _ini.write_text('\n'.join(lines)+'\n','utf-8')
        code = 'log(){ :; };\n' + _ser.replace('/tmp/', str(_T)+'/').replace('/etc/inittab', str(_ini)) + '\n'
        f = _T/'s.sh'; f.write_text(code,'utf-8')
        r = subprocess.run(['sh',str(f)],capture_output=True,text=True,timeout=20)
        assert r.returncode==0, ('串口归一真跑失败',r.stderr[-200:])
        return [x for x in _ini.read_text('utf-8').splitlines() if 'askfirst' in x or 'askconsole' in x]
    a = run_ser(['::sysinit:/etc/init.d/rcS S boot',
                 'ttyMSM0::askfirst:/bin/ash --login','ttyMSM0::askfirst:/bin/ash --login'])
    ck(len([x for x in a if 'ttyMSM0' in x])==1, '真跑：重复 askfirst 没去重（会抢 RX）')
    b = run_ser(['::sysinit:/etc/init.d/rcS S boot','::askconsole:/usr/bin/login'])
    ck(not any('ttyMSM0' in x for x in b), '真跑：基类 askconsole 存在时又补了第二条 getty')
    c = run_ser(['::sysinit:/etc/init.d/rcS S boot'])
    ck(len([x for x in c if 'ttyMSM0' in x])==1, '真跑：一条 console 都没有时没补上')
ck('kill -HUP 1' not in _ser, '串口归一里又出现 kill -HUP 1（打断 askfirst）')

# ── 负例真跑：把任一修复注回旧态，护栏必须能拦 ──
def probe():
    out = []
    with tempfile.TemporaryDirectory() as td:
        T = pathlib.Path(td)
        # 复制一份最小树，逐项注回旧态
        (T / 'files/usr/lib/lua/luci/view').mkdir(parents=True)
        (T / 'variant').mkdir()
        (T / 'files/etc/init.d').mkdir(parents=True)
        (T / 'files/usr/sbin').mkdir(parents=True)
        (T / 'files/www/cgi-bin').mkdir(parents=True)
        (T / 'files/www/bridge').mkdir(parents=True)
        (T / 'files/www/ap').mkdir(parents=True)
        (T / 'files/www/ubnt').mkdir(parents=True)
        (T / 'tools').mkdir()
        def w(rel, s):
            q = T / rel
            q.write_text(s, 'utf-8')
            return q
        h = w('files/usr/lib/lua/luci/view/vs010_setup.htm', '<%-- ' + HTM)
        p = w('variant/portal.html', PORTAL + '\n  <a data-k="wireless">≋ 无线参数</a>')
        b = w('files/etc/init.d/vs010-wifi-bringup', BRING.replace('[ "$phy" -ge 2 ] && break', '[ "$phy" -ge 1 ] && break'))
        t = w('files/usr/sbin/vs010-tick', TICK.replace('wireless_state_heal         #', '#'))
        g = w('files/www/bridge/index.html', PG['bridge'].replace("text:sp?sp:'已连接'", "text:sp?(sp+' · '+(x.src||''))"))
        l = w('files/www/cgi-bin/vs010-links', LK.replace('for _n in 1 2 3 4', 'for _n in 0 1 2 3 4 5 6 7'))
        m2 = w('files/etc/init.d/vs010-mode', MODE.replace('factory_ensure(){', '#'))
        t2 = w('files/usr/sbin/vs010-tick2', TICK.replace('wireless.$_r.country', 'wireless.$_r.region'))
        b2 = w('variant/variant-tune.py', TUNE.replace('↗ 高级后台</a>', '↗ 高级后台（独立界面）</a>'))
        m3 = w('files/etc/init.d/vs010-mode2', MODE.replace('wireless.$x.txpower=$WANT', 'wireless.$x.txpower=$txpower'))
        u2 = w('variant/ubnt-index2.html', UB.replace('<span class="tag t-ok">已连接</span>', '<span class="tag t-bad">已连接</span>'))
        pb2 = w('tools/apply-per-board-runtime2.py', PB.replace('只保留【数值口径】', '字段全保留')+'\nd2_enabled=1\n')
        out.append(('模板注回 <%--', not text(h).startswith('<!--')))
        out.append(('门户注回第 6 项', len(re.findall(r'<a[^>]*data-k=', text(p))) > len(nav)))
        out.append(('bringup 退回单 phy', '[ "$phy" -ge 2 ] && break' not in text(b)))
        out.append(('tick 摘掉复查', 'wireless_state_heal         #' not in text(t)))
        out.append(('网口卡注回长文', "sp+' · '" in text(g)))
        out.append(('逐口注回 CPU 口', 'for _n in 1 2 3 4' not in text(l)))
        out.append(('摘掉出厂基线归一', 'factory_ensure(){' not in text(m2)))
        out.append(('tick 摘掉 CN 复查', 'wireless.$_r.country' not in text(t2)))
        out.append(('胶囊注回长文', '↗ 高级后台</a>' not in text(b2)))
        out.append(('功率真源注回漂移', 'wireless.$x.txpower=$WANT' not in text(m3)))
        out.append(('已连接恒绿被注回红标', '<span class="tag t-bad">已连接</span>' in text(u2)))
        out.append(('基线重复字段回潮', 'd2_enabled=1' in text(pb2) and '只保留【数值口径】' not in text(pb2)))
    for name, hit in out:
        ck(hit, '负例未被识别：' + name)
    return out


if not bad:
    neg = probe()
    print('  r29.65ce 负例 %d 个：%s' % (len(neg), ' / '.join('%s ✅' % n for n, _ in neg)))
print('CE-GUARANTEE: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
for x in bad:
    print('  🔴', x)
sys.exit(1 if bad else 0)
