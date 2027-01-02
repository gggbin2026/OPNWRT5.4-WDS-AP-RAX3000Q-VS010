#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R267 · 编译期包策略自检桩（零联网、零改仓、只读 + 临时目录实跑）。

用户口径：
  · 「卸载（根本就不拉取）PPP、VPN 等这些插件」→ 不是刷机后 opkg remove，
    而是 defconfig 之前就钉死 not set，defconfig 拉回由 --repair 关掉、
    无参数复核再判红；用户态 PPP/VPN 全清单在 MUST_OFF。
  · R267：6 个隧道内核模块是 NSS 编译期依赖（run35 实证），=y 且在 KEEP。
  · 「添加一个文件传输插件」→ R270 改编官方 feed 真实包 luci-app-filebrowser（+luci-base）并进 KEEP；
    luci-app-filetransfer 是 ImmortalWrt 特有、官方 luci feed 全分支无定义，R262 起属空声明。
  · 「保留系统必要的插件」→ 4 项 ECM/NSS 满速内核硬依赖绝不误删。
  · 「所有机型都是 LAN 口，不要 WAN」→ strip 的 normalize_lan_only 全归一
    （网口实跑注入另由 test-network-mapping.py 负责）。

本桩对三份 .config、check-no-protocols.py、ensure-deps.sh、build.yml 逐行核验，
并在临时目录实跑 --repair 的两类负例（拉回 PPP/VPN → 判红关掉；删文件传输 → KEEP 判红）。
"""
import pathlib, re, shutil, subprocess, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
CFGS = ('config/.config.vs010', 'config/.config.rax3000q', 'config/.config.3000d-ci')
CP = ROOT / 'tools/check-no-protocols.py'
ED = ROOT / 'tools/ensure-deps.sh'
ST = ROOT / 'tools/strip-upstream-basefiles.py'
WF = ROOT / '.github/workflows/build.yml'

USERLAND_OFF = ('ppp', 'ppp-mod-pppoe', 'ppp-mod-pptp', 'ppp-mod-pppol2tp',
                'ppp-multilink', 'pppoe-discovery', 'pppdump', 'pppstats', 'pppossh',
                'pptpd', 'xl2tpd', 'openvpn-openssl', 'openvpn-mbedtls', 'openvpn-easy-rsa',
                'openfortivpn', 'vpnc', 'vpnc-scripts', 'strongswan', 'wireguard-tools',
                'zerotier', 'tailscale', 'tailscaled', 'tinyfecvpn', 'chaosvpn',
                'ShadowVPN', 'softethervpn-base', 'softethervpn5-client',
                'luci-app-openvpn', 'luci-app-wireguard', 'luci-app-zerotier',
                'luci-app-softethervpn', 'luci-app-ipsec-vpnd', 'luci-proto-gre',
                'luci-proto-wireguard', 'luci-proto-vpnc', 'luci-proto-openfortivpn',
                'luci-proto-pppossh', 'luci-app-pppoe-relay', 'luci-app-pppoe-server',
                'luci-app-vpn-policy-routing', 'luci-app-vpnbypass')
TUNNEL_ON = ('kmod-gre', 'kmod-iptunnel', 'kmod-iptunnel4', 'kmod-mppe',
             'kmod-pptp', 'kmod-tun')  # R267：NSS 编译期依赖，恢复 =y
ECM_ON = ('kmod-ppp', 'kmod-pppoe', 'kmod-pppox', 'kmod-qca-nss-drv-pppoe')
# R265：上游 qca-nss-ecm/Makefile:38 的编译期依赖链，缺一 defconfig 必丢弃 ECM（run34 根因）
ECM_DEPS = ('iptables', 'iptables-mod-extra', 'kmod-br-netfilter', 'kmod-ipt-extra', 'kmod-ipt-conntrack')
FILE_ON = ('luci-app-filebrowser',)  # R270：官方 feed 真实包；luci-app-filetransfer 是 ImmortalWrt 特有、feed 无定义

total = 0
fail = []
def ck(ok, label, extra=''):
    global total
    total += 1
    if not ok:
        fail.append(label + ((' | ' + str(extra)[:180]) if extra else ''))
    print(('  OK  ' if ok else '  FAIL ') + label, flush=True)

def on(s, n):
    return re.search(r'^CONFIG_PACKAGE_%s=y$' % re.escape(n), s, re.M) is not None
def off(s, n):
    return re.search(r'^# CONFIG_PACKAGE_%s is not set$' % re.escape(n), s, re.M) is not None

print('--- 1. 三份 .config 包策略真值（不锁死 =y 项数，只验口径） ---', flush=True)
counts = []
for c in CFGS:
    s = (ROOT / c).read_text('utf8')
    counts.append(len(re.findall(r'^CONFIG_PACKAGE_.*=y$', s, re.M)))
    bad = [n for n in USERLAND_OFF if not off(s, n)]
    ck(not bad, '[%s] PPP/VPN 用户态 %d 项全 not set' % (c, len(USERLAND_OFF)), bad[:5])
    bad2 = [n for n in ECM_ON + FILE_ON + TUNNEL_ON if not on(s, n)]
    ck(not bad2, '[%s] 4 项 ECM/NSS 硬依赖 + 2 项文件传输 + 6 项隧道编译期依赖全 =y' % c, bad2)
    ck(not any(on(s, n) for n in USERLAND_OFF), '[%s] 无任何 =y 的用户态 PPP/VPN 包' % c)
    ck(on(s, 'luci-base') and on(s, 'uhttpd') and on(s, 'dropbear') and on(s, 'ttyd'),
       '[%s] 系统必要插件（LuCI 后台/HTTP/SSH/TTYD）仍在' % c)
    ck(on(s, 'iperf3') and on(s, 'kmod-qca-nss-ecm-standard') and on(s, 'zram-swap'),
       '[%s] 满速/测速/低资源链（ECM + iperf3 + zram）仍在' % c)
    bad3 = [n for n in ECM_DEPS if not on(s, n)]
    ck(not bad3, '[%s] R265 ECM 编译期依赖链 5/5 在位（缺一 defconfig 丢弃 ECM）' % c, bad3)
ck(len(set(counts)) == 1, '三机型 =y 包数一致（现行 %d，不锁死数字）' % counts[0], counts)

print('--- 2. 护栏真值（根本不拉取 / 唯一文件传输白名单 / 满速硬链） ---', flush=True)
cp = CP.read_text('utf8')
must = re.search(r'MUST="""(.*?)""".split\(\)', cp, re.S)
best = re.search(r'BEST="""(.*?)""".split\(\)', cp, re.S)
keep = re.search(r'KEEP="""(.*?)""".split\(\)', cp, re.S)
ck(bool(must and best and keep), 'check-no-protocols.py 三个清单块可解析')
if must:
    m = set(must.group(1).split())
    ck(set(USERLAND_OFF) <= m, 'MUST_OFF 覆盖全部用户态 PPP/VPN 清单（%d 项）' % len(USERLAND_OFF),
       sorted(set(USERLAND_OFF) - m)[:5])
    ck(not (set(TUNNEL_ON) & m), 'R267：6 个隧道内核模块已移出 MUST_OFF（不再拉回又强关）', sorted(set(TUNNEL_ON) & m))
    ck('dnsmasq-full' in m and 'firewall' in m, 'R261 DNS/防火墙/DHCP 关闭口径未回潮')
if keep:
    k = set(keep.group(1).split())
    ck(set(FILE_ON) <= k, 'R270 文件传输页（官方 feed 真实包）进 KEEP（缺一拒出包）')
    ck('luci-app-filetransfer' not in k and 'luci-i18n-filetransfer-zh-cn' not in k,
       'R270：两个不存在的空声明已从 KEEP 移除（不再骗 defconfig）')
    ck(set(ECM_ON) <= k and set(TUNNEL_ON) <= k, 'R267：KEEP 含 4 项 ECM/NSS 硬依赖 + 6 项隧道编译期依赖')
    ck('kmod-qca-nss-ecm-standard' in k and 'iperf3' in k, '满速/测速 KEEP 基线未动')
    ck(set(ECM_DEPS) <= k, 'R265 五项 ECM 编译期依赖进 KEEP（缺一拒出包）')
    ck('iptables' not in m and 'iptables-mod-extra' not in m,
       'R265 两项 ECM 编译期依赖已移出 MUST_OFF（firewall / dnsmasq 仍全关）')
if best:
    ck('luci-app-filebrowser' not in best.group(1), 'R270 文件传输页不在 BEST（不再只给 notice）')
ck("UPSTREAM_OPTIONAL={'luci-app-turboacc','kmod-iptunnel4','luci-app-filebrowser'}" in CP.read_text('utf8'),
   'R274：3 项上游 defconfig 自动收敛形态显式软放行白名单（其余 KEEP 永远硬拦）')
ck('if n in UPSTREAM_OPTIONAL and HAVE:' in CP.read_text('utf8'),
   'R274：白名单判定不再要求「包定义不存在」（覆盖有定义但被依赖收敛丢弃的形态）')
ed = ED.read_text('utf8')
ck('PIN_ON="kmod-ppp kmod-pppoe kmod-pppox kmod-qca-nss-drv-pppoe"' in ed,
   'ensure-deps.sh PIN_ON 只钉 4 项满速硬依赖')
ck('PIN_OFF="luci luci-lib-fs"' in ed and not any(('kmod-' + n.split('kmod-')[-1]) in ed.split('PIN_OFF=')[1].split('\n')[0] for n in TUNNEL_ON),
   'R267：ensure-deps.sh PIN_OFF 只钉 luci/luci-lib-fs，6 项隧道依赖不再钉死')
wf = WF.read_text('utf8')
ck(wf.find('tools/ensure-deps.sh') < wf.find('make defconfig') < wf.find('tools/check-no-protocols.py" --repair'),
   'workflow 顺序：ensure-deps 钉死 → defconfig → --repair 兜底（根本不拉取链成立）')
ck(wf.find('tools/check-no-protocols.py" --repair') < wf.find('tools/check-no-protocols.py" .config'),
   'R270：--repair 之后接无参数硬校验（defconfig 后真 .config 的 KEEP 缺失当场判红）')
ck('luci-app-filebrowser=y' in (ROOT/'config/.config.vs010').read_text('utf8'),
   'R270：三份模板 .config 改编官方 feed 真实包 luci-app-filebrowser')
ck('feeds install -a' in wf, 'feeds install -a 只装包定义（不进固件），未粗暴删除依赖解析链')
ck(len(re.findall(r'^      - name:', wf[wf.find('  build:'):wf.find('  release:')], re.M)) == 13,
   'build 仍 13 步')
ck('normalize_lan_only' in ST.read_text('utf8'), 'strip 含 R262 三机型全 LAN 归一链')

print('--- 3. 临时目录实跑 --repair / 无参数复核（零改仓） ---', flush=True)
with tempfile.TemporaryDirectory(prefix='r262-') as td:
    cfg = pathlib.Path(td) / '.config'
    shutil.copyfile(ROOT / CFGS[0], cfg)

    def run(*args):
        return subprocess.run([sys.executable, str(CP), *args, str(cfg)],
                              capture_output=True, text=True)

    r = run()
    ck(r.returncode == 0 and 'MUST_OFF' in r.stdout, '正例：现行 .config 无参数复核 exit=0',
       r.stdout[-160:] + r.stderr[-160:])
    s = cfg.read_text('utf8')
    for n in ('ppp', 'openvpn-openssl', 'wireguard-tools', 'pptpd'):
        s = re.sub(r'^# CONFIG_PACKAGE_%s is not set$' % re.escape(n),
                   'CONFIG_PACKAGE_%s=y' % n, s, flags=re.M)
    cfg.write_text(s, 'utf8')
    r = run('--repair')
    ck(r.returncode == 0, '负例1：defconfig 拉回 PPP/VPN → --repair exit=0', r.stdout[-160:] + r.stderr[-160:])
    s2 = cfg.read_text('utf8')
    ck(all(off(s2, n) for n in ('ppp', 'openvpn-openssl', 'wireguard-tools', 'pptpd')),
       '负例1：拉回的 4 项用户态全被关回 not set（根本不拉取）')
    ck(all(on(s2, n) for n in TUNNEL_ON), 'R267 正例：--repair 不动 6 项隧道编译期依赖（闭包自洽）')
    r = run()
    ck(r.returncode == 0 and 'MUST_OFF' in r.stdout, '负例1：修复后无参数复核 exit=0')
    cfg.write_text('\n'.join(l for l in s2.splitlines()
                             if not l.startswith('CONFIG_PACKAGE_luci-app-filebrowser=')) + '\n', 'utf8')
    r = run()
    ck(r.returncode == 1 and 'luci-app-filebrowser' in (r.stdout + r.stderr),
       '负例2：删掉文件传输插件 → KEEP 缺失判红（离线无 HAVE、白名单不放行，历史行为零回归）', (r.stdout + r.stderr)[-160:])
    # R274 正/负例：造 tmp/.packageinfo 模拟 defconfig 真跑过，验证白名单 3 项放行、非白名单仍硬拦
    pk = pathlib.Path(td) / 'tmp' / '.packageinfo'
    pk.parent.mkdir(parents=True, exist_ok=True)
    pk.write_text('Package: kmod-iptunnel4\nPackage: luci-base\n', 'utf8')
    r = subprocess.run([sys.executable, str(CP), '.config'], cwd=td, capture_output=True, text=True)
    ck(r.returncode == 0 and '[r29.65ae/R274] luci-app-filebrowser' in (r.stdout + r.stderr)
       and '可选放行 1' in r.stdout,
       'R274 正例：HAVE 非空（defconfig 真跑过）+ 白名单项被收敛 → 软放行且不判红',
       (r.stdout + r.stderr)[-200:])
    # 负例3：非白名单 KEEP 项缺失，HAVE 非空也必须硬拦（白名单不放宽到任意 KEEP）
    s3 = cfg.read_text('utf8')
    s3 = re.sub(r'^CONFIG_PACKAGE_iperf3=y$', '# CONFIG_PACKAGE_iperf3 is not set', s3, flags=re.M)
    cfg.write_text(s3, 'utf8')
    r = subprocess.run([sys.executable, str(CP), '.config'], cwd=td, capture_output=True, text=True)
    ck(r.returncode == 1 and '[r29.5] 缺 iperf3' in (r.stdout + r.stderr),
       'R274 负例3：非白名单 KEEP 项（iperf3）缺失 → HAVE 非空仍判红（护栏未放宽）',
       (r.stdout + r.stderr)[-200:])

print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
for x in fail:
    print('  FAIL: ' + x)
sys.exit(1 if fail else 0)
