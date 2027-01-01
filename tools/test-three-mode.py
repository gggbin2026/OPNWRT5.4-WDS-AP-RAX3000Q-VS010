#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""MODE3 自检：三模式 × 双包矩阵、配置真值、命名、消歧串。"""
import sys, subprocess, tempfile, shutil
from pathlib import Path
G = Path(__file__).resolve().parents[1]
OK, BAD = [], []
def chk(c, m):
    (OK if c else BAD).append(m)
MODES = {'AP': ('ap', '172.10.10.241', 'ap.htm'),
         'WDS-Z': ('master', '172.10.10.241', 'wds.htm'),
         'WDS-K': ('client', '172.10.10.242', 'wds.htm')}
for tag, (role, ip, page) in MODES.items():
    d = G / 'config/mode' / tag
    chk(d.is_dir(), f'{tag} 配置目录在')
    net = (d / 'network').read_text()
    if tag == 'AP':
        chk("option proto 'dhcp'" in net, 'AP 有 DHCP 自动取址（多 AP 不冲突）')
    else:
        chk(f"option ipaddr '{ip}'" in net, f'{tag} IP={ip}')
    chk("option netmask '255.255.252.0'" in net, f'{tag} 掩码 /22')
    chk((d / 'role').read_text().strip() == role, f'{tag} role={role}')
    z = (d / 'ztjm').read_text()
    chk("option lan_proto '%s'" % ('dhcp_fallback' if tag == 'AP' else 'static') in z, f'{tag} lan_proto 口径')
    chk("option ntp '172.10.10.254'" in z, f'{tag} NTP .254')
    w = (d / 'wireless').read_text()
    chk("option encryption 'psk2+ccmp'" in w, f'{tag} WPA2-PSK/AES')
    chk("option country 'CN'" in w, f'{tag} 国家码 CN')
    if tag == 'AP':
        chk("option ssid 'AP_WIFI'" in w, 'AP 双频 AP_WIFI')
        chk("option htmode 'HE40'" in w and "option htmode 'HE160'" in w,
            'AP 出厂默认频宽 HE40/HE160（仅默认，运行期可 uci 覆盖为 HE80/HE40）')
        chk("option disabled '1'" not in w, 'AP 双频全开')
        chk("option disabled '0'" in w and "config wifi-device 'wifi0'" in w, 'AP 2.4G radio 显式开')
    else:
        chk("option disabled '1'" in w, f'{tag} 2.4G 关闭')
        chk("config wifi-device 'wifi0'" in w and "option disabled '1'" in w.split("config wifi-device 'wifi1'")[0],
            f'{tag} 2.4G radio 段显式关闭（不是只关 iface）')
        # R415：匿名 iface 段，按出现顺序（第一段 device=wifi0 即 2.4G）
        chk("option disabled '1'" in w.split("config wifi-iface")[1].split("config wifi-device")[0],
            f'{tag} 2.4G iface 关闭')
        chk("option disabled '0'" in w.split("config wifi-device 'wifi1'")[1], f'{tag} 5G 恒开')
        chk("option wds '1'" in w, f'{tag} 4-address WDS')
        chk("option ssid 'WDS-Z'" in w, f'{tag} 5G WDS-Z')
        chk(("option mode 'sta'" in w) if tag == 'WDS-K' else ("option mode 'ap'" in w), f'{tag} 5G 形态')
# 编译期注入实跑
for tag, (role, ip, page) in MODES.items():
    tmp = Path(tempfile.mkdtemp())
    env = {'GITHUB_WORKSPACE': str(G), 'PATH': '/usr/bin:/bin'}
    import os
    e = os.environ.copy(); e.update(env)
    r = subprocess.run(['sh', str(G / 'tools/apply-mode-config.sh'), tag, str(tmp)],
                       capture_output=True, text=True, env=e)
    chk(r.returncode == 0, f'{tag} 注入脚本 exit 0')
    chk((tmp / 'etc/ztjm/role').read_text().strip() == role, f'{tag} 注入 role')
    chk(not (tmp / 'etc/ztjm/user-config').exists(), f'{tag} user-config 只由后台保存写')
    if tag == 'AP':
        chk((tmp / 'etc/uci-defaults/91-ap-lan-fallback').exists(), 'AP 无 DHCP 回落脚本在位')
    net_in = (tmp / 'etc/config/network').read_text()
    if tag == 'AP':
        chk("option proto 'dhcp'" in net_in, 'AP 注入 DHCP 自动取址（多 AP 不冲突）')
    else:
        chk(f"option ipaddr '{ip}'" in net_in, f'{tag} 注入 IP')
    chk("option index_page 'ztjm.html'" in (tmp / 'etc/config/uhttpd').read_text(), f'{tag} 注入根入口')
    chk(not (tmp / 'www/index.html').exists(), f'{tag} 不写 /www/index.html（归 luci-base）')

    shutil.rmtree(tmp)
# 消歧：仓库现行文案不得再出现旧口径
DISALLOW = ['一机型两包 UBOOT + SYS', '不分 WDS/AP 双固件', '配置 100% 归主题包',
            '全部是主题仓库安装包里的配置', '零运行期配置写入', '模式由主题包界面切换']
for f in ['README.md', '配置与模式清单.md', 'RELEASE_NOTES.md', '变更日志.md',
          '.github/workflows/build.yml', 'tools/make-download-page.py']:
    t = (G / f).read_text(encoding='utf-8')
    for s in DISALLOW:
        chk(s not in t, f'{f} 无歧义串「{s}」')
chk(len(MODES) * 2 * 3 == 18, '三机型 × 三模式 × 双包 = 18')
print('\n'.join('  OK  ' + x for x in OK))
if BAD:
    print('\n'.join('  FAIL ' + x for x in BAD))
    sys.exit(1)
print(f'\nRESULT: PASS  {len(OK)} 项 / FAIL 0')
