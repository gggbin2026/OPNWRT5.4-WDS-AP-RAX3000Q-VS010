#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R222-2 · 下载页生成器（对齐 6.18 仓 make-download-page.py 的"介绍页可点直链"体验）
本仓形态：3 机型 × 1 套 = 3 组，每组恰好 2 包（UBOOT 首次刷 / SYS 系统内升级）。
产出（全部进 --release-dir）：
  固件下载页.html      卡片页：每机型一张卡，每行一个 ⬇ 下载 按钮（releases/download 直链）
  release-body.md      GitHub Release 介绍页正文：表格里 [下载](直链) 可点
  step-summary.md      Actions 汇总页：表格里 [下载](直链) 可点
  sha256sums-all.txt   全部固件逐字节校验和
  download-summary.json 机器可读汇总
铁律：只给【真实存在】的固件出直链；缺的如实标"本次未产出，不提供假链接"。
      固件仓只出固件，配置 100% 由主题包安装文件决定；页面里写清这一点。
"""
import argparse, pathlib, html, hashlib, json, datetime
from urllib.parse import quote

DEVICES = {
    'rax3000q':    ('中国移动 RAX3000Q', 'ipq5018 / 256M · 5.4 QSDK'),
    'vs010':       ('中国联通 VS010',   'ipq5018 / 256M · 5.4 QSDK'),
    'mr3000d-ci':  ('中国移动 MR3000D-CI', 'ipq5018 / 256M · 5.4 QSDK（无实机验证）'),
}
ORDER = ['rax3000q', 'vs010', 'mr3000d-ci']
KINDS = [('UBOOT', 'UBOOT 首次刷机（UBI 卷）', 'U-Boot 救援页写进不用的系统槽（UBI 卷，不是 raw .bin）；别改扩展名、别整片写 mtd、别勾保留配置'),
         ('SYS',   'SYS 系统内升级',     '已进系统后 sysupgrade 升级用，可保留配置；按来源扩展名原样输出')]
REPO_URL_TPL = 'https://github.com/{repo}/releases/download/{tag}/'

CRITICAL = '''<div class="critical"><span class="big">🔴 刷机前必读：实际管理地址落地链（不是无条件 172.10.10.241）</span>
本仓只出<b>精简固件</b>：关 IPv6、有线无线满速、无线满格、开机绿灯（本仓 DTS/BDF）；<b>不写任何运行期配置</b>。<br>
管理 IP / 掩码 / NTP / SSID / 密码 / DHCP / 模式配置，<b>全部来自主题包 <code>ztjm-suite</code> 的 <code>/etc/config/ztjm</code></b>，由 <code>S96ztjm-role</code> 开机收敛写入。<br>
🔴 出厂 <code>option lan_proto 'dhcp_fallback'</code>、默认角色 <code>ap</code>：<b>AP 下 <code>network.lan.proto=dhcp</code>、不写 ipaddr</b>，上级有 DHCP 就从上级拿地址（此时按 <code>172.10.10.241</code> 找不到设备、<code>/etc/config/network</code> 没有 IP 是设计行为）；<b>上级无有效 IPv4 时 <code>lan_fallback_check()</code> 才回落 <code>172.10.10.241/22</code></b>；WDS 主/客强制 static（<code>.241</code> / <code>.242</code>）。<br>
上电瞬间仍是上游默认（常见 <code>192.168.1.1</code>），收敛后才变；<b>停在 192.168.1.1 登录页 = 主题包注入/收敛链没跑</b>。本机不发 DHCP 服务端：回落到 <code>.241/22</code> 后电脑需手动设同段 <code>172.10.10.x / 255.255.252.0</code> 才 ping 得通。<br>
🔴 <b>UBOOT 包是 UBI 卷镜像</b>（上游 <code>nand-factory.ubi</code>，<code>KERNEL_IN_UBI=1</code>）：U-Boot 救援页<b>写进不用的系统槽（UBI 卷，不是 raw .bin）</b>，别改扩展名、别按 .bin 整片写 mtd；首次刷别勾「保留配置」。</div>'''

CSS = '''
:root{--bg:#0e1116;--card:#171c24;--card2:#1d2430;--line:#2b3646;--txt:#e6edf5;--dim:#93a4b8;--blue:#3d9bff;--green:#3ecf8e;--amber:#ffc35a}
*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--txt);font:15px/1.65 -apple-system,BlinkMacSystemFont,"Segoe UI","WenQuanYi Micro Hei","Microsoft YaHei",sans-serif}
.wrap{max-width:1080px;margin:0 auto;padding:28px 20px 60px}h1{font-size:26px;margin:0 0 6px}h2{font-size:19px;margin:34px 0 12px;border-left:3px solid var(--blue);padding-left:10px}
.sub{color:var(--dim);font-size:13px;margin-bottom:22px}.kv{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0 20px}
.kv span{background:var(--card2);border:1px solid var(--line);border-radius:6px;padding:4px 10px;font-size:12.5px;color:var(--dim)}.kv b{color:var(--txt);font-weight:600}
.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:16px}
.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px}.card h3{margin:0 0 4px;font-size:18px}.card .desc{color:var(--dim);font-size:12.5px;margin-bottom:14px}
.row{border-top:1px solid var(--line);padding:13px 0 3px}.row:first-of-type{border-top:0}
.tag{display:inline-block;font-size:11px;border-radius:4px;padding:2px 7px;margin-right:6px;vertical-align:middle}
.t-uboot{background:#243d63;color:#9ec5ff}.t-sys{background:#1c4436;color:#8ee7bd}
a.btn{display:inline-block;background:var(--blue);color:#06101d;text-decoration:none;font-weight:700;border-radius:7px;padding:8px 14px;margin:8px 0 6px;font-size:13.5px}
a.btn.green{background:var(--green)}a.btn:hover{filter:brightness(1.12)}
.fn{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:11.5px;color:var(--dim);word-break:break-all}
.sha{font-family:ui-monospace,Consolas,monospace;font-size:10.5px;color:#7f93aa;word-break:break-all;margin:2px 0 0}
.miss{color:var(--amber);font-size:13px;padding:10px 0}
table{width:100%;border-collapse:collapse;font-size:13.5px}th,td{border:1px solid var(--line);padding:9px 11px;text-align:left;vertical-align:top}
th{background:var(--card2);color:var(--dim);font-weight:600}
.critical{background:#3a0d10;border:2px solid #ff4d4f;border-left:10px solid #ff4d4f;border-radius:10px;padding:16px 20px;margin:0 0 20px;color:#ffe3e3;font-size:14px;line-height:1.85}
.critical .big{display:block;font-size:20px;font-weight:900;color:#fff;margin-bottom:8px}.critical b{color:#fff}
.critical code{background:#5a171b;color:#ffd7d7;padding:1px 5px;border-radius:4px}
.foot{color:var(--dim);font-size:12px;margin-top:34px;border-top:1px solid var(--line);padding-top:16px}
@media(max-width:600px){.critical{font-size:13.5px;padding:13px 14px}}
'''

MODE_TABLE = '''| 模式 | 管理 IP | 5G SSID / 密码 | 2.4G | 本机 DHCP 服务端 | 其它 |
|---|---|---|---|---|---|
| WDS 主 `master` | `172.10.10.241` | `WDS_AP` / `WDS123456` | 关 | 关 | 5G `wds=1` 4addr 桥；STP 开 |
| WDS 客 `client` | `172.10.10.242` | `WDS_AP` / `WDS123456`（连主端） | 关 | 关 | 可锁 BSSID / 信道；下挂终端从上级 DHCP 拿 IP |
| AP `ap` | `172.10.10.241` | `AP` / `12345678` | 开（同名同密码） | 关 | 下发无线侧 DHCP Offer 拦截 |
'''

MODE_TABLE_HTML = '''<h2>🔴 选模式后哪些配置会变</h2>
<p class="sub">模式由主题包界面三按钮切换，不是两套固件；三模式 DHCP 服务端恒定关闭、NTP 客户端 / 24h / IPv6 关 / 开机绿灯恒定。<b>「管理 IP」列是回落/固化后的目标值，不是无条件出厂静态 IP</b>：出厂 <code>lan_proto=dhcp_fallback</code>、默认 ap 走 DHCP 客户端，上级无 DHCP 才回落。逐项见仓库 <code>配置与模式清单.md</code> §二十「实际管理地址落地链」。</p>
<table><tr><th>模式</th><th>管理 IP</th><th>5G SSID / 密码</th><th>2.4G</th><th>本机 DHCP 服务端</th></tr>
<tr><td>WDS 主</td><td><code>172.10.10.241</code></td><td><code>WDS_AP</code> / <code>WDS123456</code></td><td>关</td><td>关</td></tr>
<tr><td>WDS 客</td><td><code>172.10.10.242</code></td><td><code>WDS_AP</code> / <code>WDS123456</code></td><td>关</td><td>关</td></tr>
<tr><td>AP</td><td><code>172.10.10.241</code></td><td><code>AP</code> / <code>12345678</code></td><td>开</td><td>关</td></tr></table>'''


def human(n):
    return '%.1f MB' % (n / 1048576.0) if n >= 1048576 else '%.1f KB' % (n / 1024.0)


def sha(b):
    return hashlib.sha256(b).hexdigest()


def dev_of(name):
    """<机型>+5.4+<系统版本>+<定版号>+<大小>-UBOOT.ubi → 机型"""
    head = name.split('+', 1)[0]
    return head if head in DEVICES else None


def kind_of(name):
    if name.endswith('-UBOOT.ubi'): return 'UBOOT'
    # R242: SYS 按来源扩展名原样输出，不再一律 .ubi（防 sysupgrade-tar 冒充 UBI 卷）
    if name.endswith(('-SYS.ubi', '-SYS.bin', '-SYS.tar')): return 'SYS'
    return None


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out-dir', required=True)
    ap.add_argument('--release-dir', required=True)
    ap.add_argument('--repo', required=True)
    ap.add_argument('--run-id', required=True)
    ap.add_argument('--tag', required=True)
    ap.add_argument('--build-stamp', default='')
    ap.add_argument('--build-time', default='')
    ap.add_argument('--ztjm-version', default='')
    a = ap.parse_args()

    out = pathlib.Path(a.out_dir); rel = pathlib.Path(a.release_dir)
    out.mkdir(parents=True, exist_ok=True)      # 0 匹配不抛 FileNotFoundError
    rel.mkdir(parents=True, exist_ok=True)
    base = REPO_URL_TPL.format(repo=a.repo, tag=a.tag)
    now = datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')

    fw = []
    cand = sorted(set(out.glob('*.ubi')) | set(out.glob('*.bin')) | set(out.glob('*.tar')))
    for p in cand:
        d, k = dev_of(p.name), kind_of(p.name)
        if not d or not k: continue
        b = p.read_bytes()
        fw.append({'dev': d, 'kind': k, 'name': p.name, 'size': len(b),
                   'sha256': sha(b), 'url': base + quote(p.name, safe='+')})
    devs = [d for d in ORDER if any(f['dev'] == d for f in fw)]
    fw_count = len(fw)

    # ① 校验和
    (rel / 'sha256sums-all.txt').write_text(
        '\n'.join('%s  %s' % (f['sha256'], f['name']) for f in fw) + '\n', encoding='utf-8')

    # ② HTML 卡片页（唯一入口，⬇ 下载按钮 = releases/download 直链）
    H = ['<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">',
         '<meta name="viewport" content="width=device-width,initial-scale=1">',
         '<title>5.4 干净版 · 固件下载页 · %s</title>' % html.escape(a.build_stamp or a.run_id),
         '<style>%s</style></head><body><div class="wrap">' % CSS,
         '<h1>5.4 干净版 · 固件下载页</h1>',
         '<div class="sub">一次编译、三台机器、<b>一个 Release 全找齐</b> · 仓库 <code>%s</code> · '
         'Run <code>%s</code> · <b>构建批次 <code>%s</code></b> · %s · 页面生成 %s</div>'
         % (html.escape(a.repo), html.escape(a.run_id), html.escape(a.build_stamp or '—'),
            html.escape(a.build_time), now), CRITICAL,
         '<div class="kv"><span>系统版本 <b>24.10</b>（opkg / ipk / Lua LuCI 用户态口径）</span>'
         '<span>内核 <b>5.4 QSDK11.5（5.4.164）</b> + NSS 12.2-156</span><span>机型 <b>%d</b></span>'
         '<span>固件直链 <b>%d 个</b></span><span>Release <b>%s</b></span>'
         '<span>版本段 <b>24.10+%s</b></span><span>主题包 <b>%s</b></span></div>'
         % (len(devs), fw_count, html.escape(a.tag), html.escape(a.build_stamp or '—'),
            html.escape(a.ztjm_version or '见版本戳')),
         '<h2>⬇ 按机型下载（每机型 UBOOT + SYS 两份）</h2>', '<div class="grid">']
    if not fw:
        H.append('<div class="card"><div class="miss">⚠ 没有发现任何固件产物（如实提示，不提供假链接）</div></div>')
    for d in ORDER:                      # 三张卡恒在，缺的机型/格式如实标注，不造假链接
        title, desc = DEVICES[d]
        badge = '' if d in devs else '<div class="miss">⚠ 本次 Run 未产出该机型</div>'
        H.append('<div class="card"><h3>%s</h3><div class="desc">%s</div>%s' % (html.escape(title), html.escape(desc), badge))
        for kind, label, hint in KINDS:
            one = [f for f in fw if f['dev'] == d and f['kind'] == kind]
            if not one:
                H.append('<div class="row"><span class="tag t-%s">%s</span>'
                         '<div class="miss">⚠ 本次未产出该格式，不提供假链接</div></div>'
                         % (kind.lower(), html.escape(label)))
                continue
            f = one[0]
            H.append('<div class="row"><span class="tag t-%s">%s</span>'
                     '<div class="fn">%s</div>'
                     '<div class="sub" style="margin:3px 0 0">%s · SHA256 <span class="sha">%s</span></div>'
                     '<div style="color:var(--dim);font-size:12px;margin-top:4px">%s</div>'
                     '<a class="btn %s" href="%s">⬇ 下载 %s</a></div>'
                     % (kind.lower(), html.escape(label), html.escape(f['name']), human(f['size']),
                        f['sha256'], html.escape(hint), 'green' if kind == 'SYS' else '',
                        html.escape(f['url']), html.escape(label)))
        H.append('</div>')
    H += ['</div>', MODE_TABLE_HTML,
          '<div class="foot">本页由 <code>tools/make-download-page.py</code> 在 CI 汇总 job 生成；'
          '直链指向本 Release（<code>%s</code>）里的真实固件资产，逐字节校验见 '
          '<a style="color:var(--blue)" href="%s">sha256sums-all.txt</a>。</div>'
          % (html.escape(a.tag), html.escape(base + quote('sha256sums-all.txt'))),
          '</div></body></html>']
    (rel / '固件下载页.html').write_text('\n'.join(H) + '\n', encoding='utf-8')

    # ③ Release 介绍页正文（表格里 [下载](直链) 可点）
    M = ['## 5.4 干净版 · 3 机型各 UBOOT + SYS 两包 · 本次产出 %d 份固件' % fw_count, '',
         '> 🔴 **实际管理地址落地链**（与主题仓 `lan_proto=dhcp_fallback` 一致，不是无条件 `.241/22`）：'
         '出厂默认角色 `ap` → `network.lan.proto=dhcp`、**不写 ipaddr**，上级有 DHCP 就从上级拿地址；'
         '上级无有效 IPv4 时 `lan_fallback_check()` 才回落 `172.10.10.241/22`；WDS 主/客强制 static（`.241` / `.242`）。'
         '掩码 `255.255.252.0`，全部来自主题包 `/etc/config/ztjm`，本仓不写任何运行期配置。',
         '> 本机不发 DHCP 服务端：回落后电脑手动设同段 `172.10.10.x/22` 才 ping 得通；上电瞬间仍是上游默认'
         '（常见 `192.168.1.1`），`S96ztjm-role` 收敛后才变；停在 `192.168.1.1` 登录页 = 主题包注入/收敛链没跑。',
         '> 🔴 **UBOOT 是 UBI 卷镜像**（`nand-factory.ubi` / `KERNEL_IN_UBI=1`）：U-Boot 救援页写进不用的系统槽'
         '（UBI 卷，不是 raw .bin），别改扩展名、别整片写 mtd；首次刷别勾「保留配置」。', '',
         '**怎么选**：先按机型，再按用途选 `UBOOT`（首次刷，别勾保留配置）或 `SYS`（系统内升级）。'
         '机型不能混刷；**模式（WDS 主 / WDS 客 / AP）由主题包界面切换，不是两套固件**。', '',
         '| 机型 | UBOOT 首次刷 | SYS 系统内升级 | 大小 | SHA256 |', '|---|---|---|---|---|']
    for d in (devs or ORDER):
        title = DEVICES[d][0]
        ub = [f for f in fw if f['dev'] == d and f['kind'] == 'UBOOT']
        sy = [f for f in fw if f['dev'] == d and f['kind'] == 'SYS']
        M.append('| %s | %s | %s | %s | %s |' % (
            title,
            '[⬇ 下载](%s)' % ub[0]['url'] if ub else '⚠ 本次未产出',
            '[⬇ 下载](%s)' % sy[0]['url'] if sy else '⚠ 本次未产出',
            human(ub[0]['size']) if ub else '—',
            '`%s…`' % ub[0]['sha256'][:16] if ub else '—'))
    M += ['', '每份文件名、大小、完整 SHA256 见 [`固件下载页.html`](%s) 与 [`sha256sums-all.txt`](%s)。'
          % (base + quote('固件下载页.html'), base + quote('sha256sums-all.txt')), '',
          '### 🔴 选模式后哪些配置会变', '',
          '**SSID、密码、2.4G 开关、WDS、IP（仅 WDS 客 / 回落态）、主机名、DHCP Snooping 会变更；'
          '本机 DHCP 服务端三模式全部关闭且不随模式变。**', '', MODE_TABLE,
          '三模式共同：NTP 客户端 / 24 小时制 / IPv6 关 / 开机绿灯 / 防火墙关 / STP 开 / 只 AX / 28dBm / 自动信道。'
          '逐项真值与"哪个键管哪一项"见仓库 [`配置与模式清单.md`](https://github.com/%s/blob/main/配置与模式清单.md)。'
          % a.repo, '',
          '> 主题包版本戳 `ZTJM_TAG` 见本次 Run 的 Summary 与固件内 `/etc/ztjm-pkgs-release`；'
          '主题仓 R335 现行口径：NTP 服务端 `.254`（勘误回正）；出厂 `HE160/HE40` 由主题包按内核矩阵在 5.4 QSDK 归一 `HT160/HT40`（R334），固件仓不归一。', '',
          '> 构建批次 `%s` · %s · 内核 5.4 QSDK11.5 · NSS 12.2-156 · Run `%s`。'
          % (a.build_stamp or '—', a.build_time, a.run_id)]
    (rel / 'release-body.md').write_text('\n'.join(M) + '\n', encoding='utf-8')

    # ④ Actions 汇总页（表格里 [下载](直链) 可点）
    S = ['## ✅ 固件下载页已生成（一个 Release · %d 个机型 / %d 个直链）' % (len(devs), fw_count), '',
         '- Release tag：`%s` · [下载页 HTML](%s) · [全量校验和](%s)'
         % (a.tag, base + quote('固件下载页.html'), base + quote('sha256sums-all.txt')),
         '- 主题包版本戳：`%s` · 构建批次 `%s`' % (a.ztjm_version or '见版本戳', a.build_stamp or '—'), '',
         '| 机型 | UBOOT 首次刷 | SYS 系统内升级 |', '|---|---|---|']
    for d in (devs or ORDER):
        def cell(k):
            fs = [f for f in fw if f['dev'] == d and f['kind'] == k]
            return '[⬇ 下载](%s)' % fs[0]['url'] if fs else '⚠ 未产出'
        S.append('| %s | %s | %s |' % (DEVICES[d][0], cell('UBOOT'), cell('SYS')))
    S += ['', '🔴 **实际管理地址落地链**：出厂 `lan_proto=dhcp_fallback`、默认 ap 走 DHCP 客户端（无 ipaddr）；'
          '上级无 DHCP 才回落 `.241/22`，WDS 主/客强制 static（`.241`/`.242`，掩码 `/22`）。'
          '本机不发 DHCP 服务端，回落后电脑手动设同段 `172.10.10.x/22`；首次刷别勾保留配置。',
          '🔴 **UBOOT 是 UBI 卷镜像**：U-Boot 救援页写进不用的系统槽（UBI 卷，不是 raw .bin），别改扩展名、别整片写 mtd。', '',
          '选模式后 SSID / 密码 / 2.4G / WDS / IP（仅 WDS 客）会变，**本机 DHCP 服务端三模式恒关**。'
          '逐项见仓库 `配置与模式清单.md`。']
    (rel / 'step-summary.md').write_text('\n'.join(S) + '\n', encoding='utf-8')

    # ⑤ 机器可读汇总
    (rel / 'download-summary.json').write_text(json.dumps({
        'repo': a.repo, 'run_id': a.run_id, 'tag': a.tag, 'kver': '5.4 QSDK11.5',
        'kver_full': '5.4.164 / QSDK 11.5.0.5', 'sys_version': '24.10',
        'version_tag': '24.10+' + (a.build_stamp or '—'),
        'version': '24.10+' + (a.build_stamp or '—'), 'generated_at': now, 'devices': devs,
        'device_count': len(devs), 'firmware_count': fw_count,
        'build_stamp': a.build_stamp, 'build_time': a.build_time,
        'ztjm_version': a.ztjm_version,
        'firmware': [{'device': f['dev'], 'kind': f['kind'], 'name': f['name'],
                      'size': f['size'], 'sha256': f['sha256'], 'url': f['url']} for f in fw],
    }, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('[page] ✅ %d 机型 / %d 直链 / 4 份页面产物 → %s' % (len(devs), fw_count, rel))
    print('[page] 直链样例: %s' % (fw[0]['url'] if fw else '(无产物, 不造假链接)'))


if __name__ == '__main__':
    main()
