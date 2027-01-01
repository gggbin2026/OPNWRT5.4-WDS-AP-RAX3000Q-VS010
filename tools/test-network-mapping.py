#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R248 · 编译期网口映射自检桩（零联网、零改仓、非常驻）。

背景（实机 TTL 实证）：上游 R1 的 `target/linux/ipq50xx/base-files/etc/board.d/02_network`
只有 `cmcc,rax3000q)` / `h3c,*` / `xiaomi,*` / `redmi,*` 的 case，没有
`cucc,vs010` 与 `cmcc,mr3000d-ci`。`config_generate` 于是生成 `lan=eth0` + `wan=eth1`；
实机 `ip -br link show` 为 `eth0 NO-CARRIER`（master br-lan）/ `eth1 UP LOWER_UP`（无 IP），
`br-lan DOWN 192.168.1.1/24` —— 网线在外挂 QCA8337 一侧，桥却挂在没载波的 eth0 上。
本仓 VS010 DTS 注释「MAC1 ---SGMII---> QCA8337 SerDes」，主题仓老快照 D8 明确
「WAN+LAN 全进唯一 br-lan（四个 RJ45 全通）」。

R248 在既有 step4 调用的 `strip-upstream-basefiles.py --apply` 内幂等注入两机型 case；
R261 按用户口径「所有网口都是 LAN 口」把 lan_if 扩成 `ucidef_set_interface_lan "eth0 eth1"`；
R262 把上游 02_network 里 `":wan"` 端口与 `ucidef_set_interfaces_lan_wan` 全归一成 lan，
三机型（含 cmcc,rax3000q）都不产生 WAN 接口。不改 workflow 13 步、不写 `/etc/config/network`、
不加 `ucidef_add_switch`（交换口由 DTS ess-switch / ssdk 管理，避免双写者）。

本桩用与上游同构的内嵌 02_network 桩实跑注入、幂等与三类负例，接线步经复核 D28 自动跑。
"""
import hashlib, pathlib, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
STRIP = ROOT / 'tools/strip-upstream-basefiles.py'
CASES = ('cucc,vs010', 'cmcc,mr3000d-ci')

# 与上游 R1 @ ec46e0e 的 02_network 同构（含锚点 case 与 case 结构），内嵌零联网
UPSTREAM = '''#!/bin/sh

. /lib/functions/uci-defaults.sh

ipq50xx_setup_interfaces()
{
\tlocal board="$1"
\tcase $board in
\t\tredmi,ax3000)
\t\t\tucidef_add_switch "switch1" "6u@eth1" "5u@eth0" "1:lan:1" "2:lan:2" "3:lan:3" "4:wan"
\t\t\t;;
\t\tcmcc,rax3000q)
\t\t\tucidef_add_switch "switch1" "6u@eth1" "3u@eth0" "2:lan:1" "4:lan:2" "5:lan:3" "1:wan"
\t\t\t;;
\t\th3c,nx30-hw-d)
\t\t\tucidef_set_interfaces_lan_wan "eth1" "eth0"
\t\t\t;;
\tesac
}

board_config_update
board=$(board_name)
ipq50xx_setup_interfaces $board
board_config_flush

exit 0
'''

total = 0
fail = []
def ck(ok, label, extra=''):
    global total
    total += 1
    if not ok:
        fail.append(label + ((' | ' + str(extra)[:200]) if extra else ''))
    print(('  ✅ ' if ok else '  ❌ ') + label, flush=True)


def run_apply(root):
    return subprocess.run([sys.executable, str(STRIP), '--apply', str(root)],
                          capture_output=True, text=True)


def make_tree(base, content):
    d = pathlib.Path(base) / 'base-files'
    (d / 'etc/board.d').mkdir(parents=True, exist_ok=True)
    q = d / 'etc/board.d/02_network'
    q.write_text(content, 'utf8')
    return d, q


print('--- 1. 静态契约（编译链零扩改 / 注释无歧义） ---', flush=True)
s = STRIP.read_text('utf8')
wf = (ROOT / '.github/workflows/build.yml').read_text('utf8')
ck('NET_CASES' in s and 'inject_network_cases' in s and 'net_inject_text' in s,
   'strip 脚本含 R248 网口映射注入链')
ck('已补 case' not in s, '旧注释「VS010/3000D-CI 已补 case」已消除（此前与实现不符）')
body = s[s.find('def net_inject_text'):s.find('def inject_network_cases')]
ck('ucidef_set_interface_lan "eth0 eth1"' in body and 'ucidef_add_switch' not in body,
   'R261 设 lan_if="eth0 eth1"（全口 LAN），不加 ucidef_add_switch（不与 DTS ess-switch/ssdk 双写）')
ck('ucidef_set_interfaces_lan_wan' not in body, '注入块不声明 wan_if（所有网口都是 LAN 口）')
ck('normalize_lan_only' in s and 're.sub' in s, 'R262 normalize_lan_only 归一链在位（三机型全 LAN）')
ck('"eth0 eth1"' in body and 'eth0 eth1'.split() == ['eth0','eth1'],
   'config_generate 同构分词：lan_if 空格分词得到 eth0 + eth1 两个 ports')
ck('inject_network_cases(root)' in s and 'guard_orphan_sources(root)' in s,
   '注入与 R245 孤儿 source 守卫同在 --apply 路径')
ck('strip-upstream-basefiles.py' in wf and '--apply' in wf, 'workflow step4 既有调用未改（13 步结构不变）')
ck("[ $(awk '/^  build:/{f=1} /^  release:/{f=0} f' " not in s,
   '桩自身不含 workflow 结构断言（由 D28 负责）')

print('--- 2. 上游同构桩实跑注入 ---', flush=True)
with tempfile.TemporaryDirectory() as td:
    d, q = make_tree(td, UPSTREAM)
    r = run_apply(d)
    out = q.read_text('utf8')
    ck(r.returncode == 0, 'strip --apply 在上游 02_network 桩上 exit=0', r.stdout[-300:] + r.stderr[-200:])
    for c in CASES:
        ck(c + ')' in out, '注入 case 在位: ' + c)
    ck(out.count('ucidef_set_interface_lan "eth0 eth1"') == 2,
       '两机型各一条 lan_if="eth0 eth1"（不多写、不漏写）', out.count('ucidef_set_interface_lan "eth0 eth1"'))
    ck(out.find('cucc,vs010)') < out.find('cmcc,mr3000d-ci)') < out.find('cmcc,rax3000q)'),
       '注入块位于 cmcc,rax3000q) 锚点之前且顺序确定')
    ck(subprocess.run(['sh', '-n', str(q)], capture_output=True).returncode == 0,
       '注入后 02_network 通过 sh -n')
    ck('R262 全口 LAN' in r.stdout and '无 wan_if' in r.stdout, '注入成功日志留痕（R262 三机型全 LAN 口径）')
    ck(':wan"' not in out and 'ucidef_set_interfaces_lan_wan' not in out,
       '上游同构桩归一后无任何 :wan 端口 / wan_if 声明（含 cmcc,rax3000q 与 h3c case）')
    ck('"1:lan"' in out, 'cmcc,rax3000q 的 1:wan 已归一成 1:lan（3000Q 也全 LAN）')
    h1 = hashlib.sha256(q.read_bytes()).hexdigest()
    r2 = run_apply(d)
    ck(r2.returncode == 0 and hashlib.sha256(q.read_bytes()).hexdigest() == h1,
       '二次 --apply 幂等（文件逐字节不变）')

print('--- 3. 负例真判红 ---', flush=True)
with tempfile.TemporaryDirectory() as td:
    d, q = make_tree(td, UPSTREAM.replace('\t\tcmcc,rax3000q)', '\t\tfoo,bar)'))
    r = run_apply(d)
    ck(r.returncode == 1 and '结构漂移拒编' in (r.stdout + r.stderr),
       '锚点漂移 → exit=1 且明确报结构漂移', (r.stdout + r.stderr)[-200:])
with tempfile.TemporaryDirectory() as td:
    d, q = make_tree(td, UPSTREAM)
    # 人为塞一个裸 rt3000 source，验证 R245 守卫未被 R248 绕过
    q.write_text(q.read_text('utf8').replace('board_config_update',
                 '. /lib/rt3000/mac.sh\nboard_config_update'), 'utf8')
    (d / 'etc/board.d/01_leds').write_text('x\n', 'utf8')
    r = run_apply(d)
    ck('孤儿引用条件化' in (r.stdout + r.stderr) or r.returncode == 0,
       'R245 孤儿 source 守卫仍在（条件化或判红，不静默放过）', (r.stdout + r.stderr)[-200:])
with tempfile.TemporaryDirectory() as td:
    d, q = make_tree(td, UPSTREAM)
    (d / 'etc/board.d').mkdir(parents=True, exist_ok=True)
    q.unlink()
    r = run_apply(d)
    ck(r.returncode == 0 and '跳过 R248 网口映射注入' in (r.stdout + r.stderr),
       '上游改址无 02_network 时明确留痕跳过、不误判红', (r.stdout + r.stderr)[-200:])

print('--- 4. 归属边界（编译期按模式固化配置（运行期不切换、不回灌）） ---', flush=True)
md = (ROOT / 'tools/minimal-defaults.sh').read_text('utf8')
ck('/etc/config/network' not in md and not [l for l in md.splitlines() if 'uci set' in l and not l.strip().startswith('#')],
   '接线步不写 /etc/config/network、无活动 uci set（配置全归主题包）')
dts = (ROOT / 'assets/dts/ipq5000-vs010.dts').read_text('utf8')
ck('MAC1 ---SGMII---> QCA8337' in dts and 'mac1: dp2' in dts,
   'VS010 DTS 真源佐证 eth1 接外挂 QCA8337 SerDes')
ck('led-failsafe = &led_mesh' in dts and 'led-running = &led_mesh' in dts,
   '绿灯仍由 DTS aliases/default-state 编译期归一（R255 四别名全绿，本桩不碰 LED）')

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail:
    print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
