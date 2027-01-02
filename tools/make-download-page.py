#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R406 · 下载页生成器（六段式命名 · 9 卡 / 18 直链）
本仓形态：3 机型 × 3 模式 = 9 组，每组恰好 2 包（UBOOT 首次刷 / SYS 系统内升级）→ 18 直链。
parse() 认 R406 六段式：<机型>-5.4-<AP|W-Z|W-K>-<版本号>-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>。
产出（全部进 --release-dir）：
  固件下载页.html      卡片页：每机型每模式一张卡，每卡两个 ⬇ 下载 按钮（releases/download 直链）
  release-body.md      GitHub Release 介绍页正文：表格里 [下载](直链) 可点
  step-summary.md      Actions 汇总页：表格里 [下载](直链) 可点
  sha256sums-all.txt   全部固件逐字节校验和
  download-summary.json 机器可读汇总
R437：--updates <交付/更新速览.md> 时，三处页面顶部只渲染「本次 / 上一次」两次更新，
      刷机必读与模式说明折进 <details>，不堆历轮日志；完整历史由 roll-update-log.py 单独随包发布。
铁律：只给【真实存在】的固件出直链；缺的如实标"本次未产出，不提供假链接"。
      固件仓只出固件；配置与根入口 100% 由固件仓编译期按模式固化，主题包只给该模式界面/后台/只读取数。
"""
import argparse, pathlib, html, hashlib, json, datetime, re
from urllib.parse import quote

DEVICES = {
    'rax3000q':    ('中国移动 RAX3000Q', 'ipq5018 / 256M · 5.4 QSDK'),
    'vs010':       ('中国联通 VS010',   'ipq5018 / 256M · 5.4 QSDK'),
    'mr3000d-ci':  ('中国移动 MR3000D-CI', 'ipq5018 / 256M · 5.4 QSDK（无实机验证）'),
}
ORDER = ['rax3000q', 'vs010', 'mr3000d-ci']
MODES = ['AP', 'W-Z', 'W-K']   # R406 六段式模式段
KINDS = [('UBOOT', 'UBOOT 首次刷机（UBI 卷）', 'U-Boot 救援页写进不用的系统槽（UBI 卷，不是 raw .bin）；别改扩展名、别整片写 mtd、别勾保留配置'),
         ('SYS',   'SYS 系统内升级',     '已进系统后 sysupgrade 升级用，可保留配置；按来源扩展名原样输出')]
REPO_URL_TPL = 'https://github.com/{repo}/releases/download/{tag}/'

CRITICAL = '''<div class="critical"><span class="big">🔴 刷机前必读：实际管理地址落地链（现行 = 编译期按模式固化，不是无条件 172.10.10.241）</span>
本仓只出<b>精简固件</b>：关 IPv6、有线无线满速、无线满格、开机绿灯（本仓 DTS/BDF）；<b>配置与根入口全部由本仓编译期按模式固化</b>（<code>config/mode/&lt;模式&gt;</code>），主题包只给该模式的界面 / 系统后台 / 只读取数 CGI。<br>
🔴 <b>现行管理地址</b>：AP 默认 <code>172.10.10.241/22</code>；上级有 DHCP 服务端时自动取址（多个 AP 不抢 .241），无有效 DHCP 才回落 <code>.241/22</code>（<code>dhcp_fallback</code> 三态）。WDS 主 <code>.241</code>、WDS 客 <code>.242</code> 静态（<code>option lan_proto 'static'</code> / <code>lan_proto=static</code>），掩码 <code>/22</code> 恒定。<b>刷机即定型，无需切换、不做模式切换</b>；IP、设备名、5G 频宽（出厂默认 160MHz，可改 80/40MHz）、信道、功率、SSID、密钥等<b>所有配置</b>均为出厂默认值、不是只读锁；系统后台改完 <code>cfgsave</code> 写 overlay、重启不回弹，<code>/etc/ztjm/user-config</code> 标记使开机不回灌。<b>系统时间可同步浏览器时间</b>（<code>/cgi-bin/ztjm-time-sync</code>，同步后写 <code>/etc/ztjm-time-synced</code> 标记，开机取最新 mtime、<b>不回弹编译当天</b>；出厂默认仍是编译当天、未同步过的机器不受影响）；界面 13 段遥测（协商/匹配速率、频宽/频段信号、两端身份、实时流量等）走 <code>/cgi-bin/ztjm-data</code> 只读取数，取不到显示 <code>--</code>、绝不编造；两端距离需在系统后台填 <code>ztjm.location.*</code> 坐标才有真值；「测速」按钮由<b>本仓编译期固化能力</b>：<code>iperf3</code> + <code>/cgi-bin/ztjm-role</code> + <code>ubus ztjm.speed</code> + ACL + 一次性服务端，WDS 网桥<b>主/客两端都能点</b>，点一下即出「这一端到那一端」的 3 秒单流桥接链路真值；文件传输插件 <code>luci-app-filebrowser</code> 与 <code>luci-app-opkg</code> 上传口已装进镜像、可正常使用。<br>
🔴 <b>出厂登录</b>：账号 <code>root</code>、口令 <code>admin</code>（<code>admin</code> 是密码、不是账号）；系统后台登录页账号栏默认已填 <code>root</code>。TTL 紫色框会显示「默认口令 admin（出厂，尚未修改）」，也可用 <code>awk -F: '$1=="root"{print $2}' /etc/shadow</code> 只读自查（与出厂真值 hash 相同即未改）；<code>passwd</code> 改过后写 overlay、重启不回弹，登录画面不再显示任何口令。<br>
🔴 <b>R384 为历史时点锚点（非现行版本）；R383 前历史归档（已退役，不作验收口径）</b>：由主题包 <code>ztjm-role</code> 引擎（<code>D_LAN_PROTO=static</code> / <code>lan_fallback_check()</code>）运行期回灌配置、按角色切 IP；R405 起主题包不下发配置、不装切换引擎、不写 uci。<br>
刷机后输入该模式 IP 即对应模式界面；本机不发 DHCP 服务端：电脑需手动设同段 <code>172.10.10.x / 255.255.252.0</code> 才 ping 得通。现行 SSID <code>AP_WIFI</code> / <code>WDS-Z</code>，主机名 <code>AP</code> / <code>WDS-Z</code> / <code>WDS-K</code>，加密 <code>psk2+ccmp</code>，NTP 客户端 <code>172.10.10.254</code>。<br>
🔴 <b>UBOOT 包是 UBI 卷镜像</b>（上游 <code>nand-factory.ubi</code>，<code>KERNEL_IN_UBI=1</code>）：U-Boot 救援页<b>写进不用的系统槽</b>，别改扩展名、别按 .bin 整片写 mtd；首次刷别勾「保留配置」。<b>SYS 包是 sysupgrade 容器</b>（<code>sysupgrade-tar | append-metadata</code>）：在系统内 <code>sysupgrade</code> 升级用，不是 UBI 卷镜像。</div>'''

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
.updates{background:var(--card);border:1px solid var(--line);border-left:4px solid var(--green);border-radius:10px;padding:14px 18px;margin:0 0 20px}
.updates h2{font-size:17px;margin:0 0 10px;border:0;padding:0}
.upd{margin:8px 0 0;font-size:13.5px;line-height:1.7}.upd b{color:var(--green)}
.upd ul{margin:4px 0 0;padding-left:20px}.upd li{margin:2px 0;color:var(--txt)}
details{margin:20px 0}details>summary{cursor:pointer;color:var(--amber);font-size:15px;font-weight:700;padding:10px 14px;background:var(--card2);border:1px solid var(--line);border-radius:8px}
details[open]>summary{border-radius:8px 8px 0 0}
.updates-md{margin:0 0 18px;font-size:13.5px;line-height:1.7}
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
| WDS 主 `master` | `172.10.10.241` | `WDS-Z` / `WDS123456` | 关（仅 5G） | 关 | 主机名 `WDS-Z`；5G `wds=1` 4addr 桥；STP 开；`psk2+ccmp` |
| WDS 客 `client` | `172.10.10.242` | `WDS-Z` / `WDS123456`（连主端） | 关（仅 5G） | 关 | 主机名 `WDS-K`；可锁 BSSID / 信道；下挂终端从上级 DHCP 拿 IP |
| AP `ap` | `172.10.10.241` | `AP_WIFI` / `12345678` | 开（双频同名同密码） | 关 | 主机名 `AP`；下发无线侧 DHCP Offer 拦截；STP 关 |
'''

MODE_TABLE_HTML = '''<h2>🔴 选模式后哪些配置会变</h2>
<p class="sub">三模式各出一套（UBOOT + SYS 两包），刷机后输入该模式 IP 即对应模式界面，<b>无需切换</b>；三模式 DHCP 服务端恒定关闭、NTP 客户端 / 24h / IPv6 关 / 开机绿灯恒定。<b>现行：「管理 IP」列即该模式出厂真值</b>——AP 默认 <code>.241/22</code>（上级有 DHCP 服务端自动取址、无 DHCP 回落 .241），WDS 主 <code>.241</code>、WDS 客 <code>.242</code> 静态（<code>lan_proto=static</code>）；AP 的 <code>dhcp_fallback</code> 三态由本仓 <code>91-ap-lan-fallback</code> 编译期落地。<b>不是无条件 172.10.10.241</b>。R383 前由主题包引擎运行期回灌的收敛链已退役。逐项见仓库 <code>配置与模式清单.md</code>。</p>
<table><tr><th>模式</th><th>管理 IP</th><th>5G SSID / 密码</th><th>2.4G</th><th>本机 DHCP 服务端</th></tr>
<tr><td>WDS 主</td><td><code>172.10.10.241</code></td><td><code>WDS-Z</code> / <code>WDS123456</code></td><td>关</td><td>关</td></tr>
<tr><td>WDS 客</td><td><code>172.10.10.242</code></td><td><code>WDS-Z</code> / <code>WDS123456</code></td><td>关</td><td>关</td></tr>
<tr><td>AP</td><td><code>172.10.10.241</code></td><td><code>AP_WIFI</code> / <code>12345678</code></td><td>开（双频）</td><td>关</td></tr></table>'''


def human(n):
    return '%.1f MB' % (n / 1048576.0) if n >= 1048576 else '%.1f KB' % (n / 1024.0)


def sha(b):
    return hashlib.sha256(b).hexdigest()


# ---------- R437 · 最近两次更新（唯一数据源 = 交付/更新速览.md）----------
UP_SECT = re.compile(r'^## (本次更新|上一次更新)(（[^）]*）)?\s*$')


def load_updates(path):
    """只读两段：本次 / 上一次；形态不对直接拒编（不静默装、不补假日志）。"""
    secs, cur = [], None
    for line in pathlib.Path(path).read_text('utf8').splitlines():
        m = UP_SECT.match(line.strip())
        if m:
            cur = (m.group(1), (m.group(2) or '').strip(), [])
            secs.append(cur)
        elif cur and line.startswith('- '):
            cur[2].append(line[2:].strip())
    if [s[0] for s in secs] != ['本次更新', '上一次更新']:
        raise SystemExit('[r437] 更新速览必须恰好两段：本次更新 → 上一次更新')
    for tag, _, items in secs:
        if not (1 <= len(items) <= 4) or any(not x or len(x) > 120 for x in items):
            raise SystemExit('[r437] %s 条目不合规（1~4 条、每条 <=120 字）' % tag)
    return secs


def updates_html(secs):
    """下载页顶部：一段「最近两次更新」，不含卡片/下载按钮，不干扰 9 卡 18 直链计数。"""
    if not secs: return ''
    o = ['<div class="updates"><h2>🟢 最近两次更新</h2>']
    for tag, tail, items in secs:
        o.append('<div class="upd"><b>%s%s</b><ul>%s</ul></div>'
                 % (html.escape(tag), html.escape(tail),
                    ''.join('<li>%s</li>' % html.escape(x) for x in items)))
    o.append('</div>')
    return '\n'.join(o)


def updates_md(secs):
    if not secs: return ''
    o = ['### 🟢 最近两次更新', '']
    for tag, tail, items in secs:
        o.append('**%s%s**' % (tag, tail))
        o += ['- ' + x for x in items]
        o.append('')
    return '\n'.join(o).rstrip()


R406_RE = re.compile(
    r'^(?P<dev>rax3000q|vs010|mr3000d-ci)-5\.4-(?P<mode>AP|W-Z|W-K)-'
    r'(?P<ver>[0-9][0-9.]+)-(?P<stamp>[0-9]{12})-(?P<kind>UBOOT|SYS)\.(?P<ext>ubi|bin)$')


def parse(name):
    """R406 六段式 → dict；不是六段式返回 None（不猜、不造假链接）。"""
    m = R406_RE.match(name)
    if not m or m.group('dev') not in DEVICES: return None
    if (m.group('kind'), m.group('ext')) not in (('UBOOT', 'ubi'), ('SYS', 'bin')): return None
    return m.groupdict()


def kind_of(name):
    q = parse(name)
    return q['kind'] if q else None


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
    ap.add_argument('--updates', default='')
    a = ap.parse_args()

    upd = load_updates(a.updates) if a.updates else []
    UH, UM = updates_html(upd), updates_md(upd)
    out = pathlib.Path(a.out_dir); rel = pathlib.Path(a.release_dir)
    out.mkdir(parents=True, exist_ok=True)      # 0 匹配不抛 FileNotFoundError
    rel.mkdir(parents=True, exist_ok=True)
    base = REPO_URL_TPL.format(repo=a.repo, tag=a.tag)
    now = datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')

    fw = []
    cand = sorted(set(out.glob('*.ubi')) | set(out.glob('*.bin')))
    for p in cand:
        q = parse(p.name)
        if not q: continue
        b = p.read_bytes()
        fw.append({'dev': q['dev'], 'mode': q['mode'], 'kind': q['kind'], 'name': p.name,
                   'size': len(b), 'sha256': sha(b), 'url': base + quote(p.name)})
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
         '<div class="kv"><b>🟢 现行速览（R433）· R441 定版现行值</b>：管理 172.10.10.241/22（客 .242）· 登录 root / admin（admin 是密码）· 无线 mac80211 AX（固定信道 6/36），5G HE160 · UBOOT 首次刷、SYS 升级，首次刷别勾保留配置。</div>',
         UH,
         '<div class="sub">一次编译、三台机器、<b>一个 Release 全找齐</b> · 仓库 <code>%s</code> · '
         'Run <code>%s</code> · <b>构建批次 <code>%s</code></b> · %s · 页面生成 %s</div>'
         % (html.escape(a.repo), html.escape(a.run_id), html.escape(a.build_stamp or '—'),
            html.escape(a.build_time), now),
         '<div class="kv"><span>系统版本 <b>24.10</b>（opkg / ipk / Lua LuCI 用户态口径）</span>'
         '<span>内核 <b>5.4 QSDK11.5（5.4.164）</b> + NSS 12.2-156</span><span>机型 <b>%d</b></span>'
         '<span>固件直链 <b>%d 个</b></span><span>Release <b>%s</b></span>'
         '<span>R406 六段式 · 时间 <b>%s</b> · 版本号 <b>5.4.213</b></span><span>主题包 <b>%s</b></span></div>'
         % (len(devs), fw_count, html.escape(a.tag), html.escape(a.build_stamp or '—'),
            html.escape(a.ztjm_version or '见版本戳')),
         '<h2>⬇ 按机型 × 模式下载（每组 UBOOT + 系统升级专用包 两份）</h2>', '<div class="grid">']
    if not fw:
        H.append('<div class="card"><div class="miss">⚠ 没有发现任何固件产物（如实提示，不提供假链接）</div></div>')
    for d in ORDER:                      # 三机型 × 三模式 = 9 张卡恒在，缺的如实标注
      for mode in MODES:
        title, desc = DEVICES[d]
        badge = '' if d in devs else '<div class="miss">⚠ 本次 Run 未产出该机型</div>'
        H.append('<div class="card"><h3>%s · %s</h3><div class="desc">%s · %s · R406 %s</div>%s'
                 % (html.escape(title), html.escape(mode), html.escape(d), html.escape(desc),
                    html.escape(mode), badge))
        for kind, label, hint in KINDS:
            one = [f for f in fw if f['dev'] == d and f['mode'] == mode and f['kind'] == kind]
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
    H += ['</div>',
          '<details><summary>🔴 刷机前必读与模式说明（点击展开，不占下载版面）</summary>',
          CRITICAL, MODE_TABLE_HTML, '</details>',
          '<div class="foot">本页由 <code>tools/make-download-page.py</code> 在 CI 汇总 job 生成；'
          '直链指向本 Release（<code>%s</code>）里的真实固件资产，逐字节校验见 '
          '<a style="color:var(--blue)" href="%s">sha256sums-all.txt</a>。</div>'
          % (html.escape(a.tag), html.escape(base + quote('sha256sums-all.txt'))),
          '</div></body></html>']
    (rel / '固件下载页.html').write_text('\n'.join(H) + '\n', encoding='utf-8')

    # ③ Release 介绍页正文（表格里 [下载](直链) 可点）
    M = ['## 5.4 干净版 · 3 机型 × 3 模式各 UBOOT + SYS 两包 · 本次产出 %d 份固件' % fw_count, '',
         '> 🟢 **现行速览（R433）· R441 定版现行值**：管理 172.10.10.241/22（客 .242）· 登录 root / admin（admin 是密码）· 无线 mac80211 AX（固定信道 6/36），5G HE160 · UBOOT 首次刷、SYS 升级，首次刷别勾保留配置。', '']
    if UM: M += [UM, '']
    M += ['| 机型 | 模式 | UBOOT 首次刷 | SYS 系统内升级 | 大小 | SHA256 |', '|---|---|---|---|---|---|']
    for d in (devs or ORDER):
      for mode in MODES:
        title = DEVICES[d][0]
        ub = [f for f in fw if f['dev'] == d and f['mode'] == mode and f['kind'] == 'UBOOT']
        sy = [f for f in fw if f['dev'] == d and f['mode'] == mode and f['kind'] == 'SYS']
        M.append('| %s | `%s` | %s | %s | %s | %s |' % (
            title, mode,
            '[⬇ 下载](%s)' % ub[0]['url'] if ub else '⚠ 本次未产出',
            '[⬇ 下载](%s)' % sy[0]['url'] if sy else '⚠ 本次未产出',
            human(ub[0]['size']) if ub else '—',
            '`%s…`' % ub[0]['sha256'][:16] if ub else '—'))
    M += ['', '每份文件名、大小、完整 SHA256 见 [`固件下载页.html`](%s) 与 [`sha256sums-all.txt`](%s)。'
          % (base + quote('固件下载页.html'), base + quote('sha256sums-all.txt')), '',
          '<details><summary>🔴 刷机必读与配置说明（点击展开，不占下载版面）</summary>', '',
          '> 🔴 **实际管理地址落地链**（现行 = 本仓编译期按模式固化，不是无条件 `.241/22`）：'
          'AP 默认 `.241/22`；上级有 DHCP 服务端时自动取址（多 AP 不冲突），无有效 DHCP 才回落 `.241/22`（`dhcp_fallback` 三态）。'
          'WDS 主 `.241`、WDS 客 `.242` 静态（`lan_proto=static`）；掩码 `255.255.252.0` 恒定。**刷机即定型，无需切换，不做模式切换**。'
          'R383 前由主题包 `ztjm-role` 引擎（`/etc/config/ztjm` / `D_LAN_PROTO=static`）运行期回灌的收敛链已退役，不作验收口径。',
          '> 本机不发 DHCP 服务端：电脑手动设同段 `172.10.10.x/22` 才 ping 得通；'
          '刷机后直接输该模式 IP 即对应界面；IP、设备名、5G 频宽（默认 160，可改 80/40）、信道、功率、SSID、密钥等所有配置均为出厂默认值、可改可保存（`cfgsave` → `/etc/ztjm/user-config`，开机不回灌）。界面数值走 13 段只读取数真值链，取不到 `--`；距离需填两端坐标；测速与文件传输能力由本仓编译期固化（R416），WDS 两端点测速即出真值。',
          '> 🔴 **UBOOT 是 UBI 卷镜像**（`nand-factory.ubi` / `KERNEL_IN_UBI=1`）：U-Boot 救援页写进不用的系统槽'
          '（UBI 卷，不是 raw .bin），别改扩展名、别整片写 mtd；首次刷别勾「保留配置」。'
          '**SYS 是 sysupgrade 容器**（`sysupgrade-tar | append-metadata`），系统内 `sysupgrade` 升级用，不是 UBI 卷镜像。', '',
          "> **出厂登录**：账号 `root`、口令 `admin`（`admin` 是密码、不是账号，别填进账号栏）。TTL 紫色框或 `awk -F: '$1==\"root\"{print $2}' /etc/shadow` 可查是否仍为出厂默认；`passwd` 改过后写 overlay、重启不回弹，登录画面不再显示口令。", '',
          '**怎么选**：先按机型，再按用途选 `UBOOT`（首次刷，别勾保留配置）或 `SYS`（系统内升级）。'
          '机型不能混刷；**三模式各出一个包，刷机后输入 IP 即该模式界面，无需切换**。', '',
          '### 🔴 选模式后哪些配置会变', '',
          '**三模式之间变化的项**：SSID（`AP_WIFI` / `WDS-Z`）、密码（`12345678` / `WDS123456`）、加密（三角色 `psk2+ccmp`）、'
          '2.4G 开关（AP 双频全开 / WDS 仅 5G，`disabled` 双层显式）、WDS、管理 IP（AP/主 `.241`、客 `.242`）、主机名（`AP` / `WDS-Z` / `WDS-K`）、STP（AP 关 / WDS 开）。'
          '**本机 DHCP 服务端三模式恒关；出厂 `lan_proto=static` 用于 WDS 主/客，AP 走 `dhcp_fallback` 三态**。'
          '每个包刷机即定型，模式不靠界面切换。', '', MODE_TABLE,
          '三模式共同：NTP 客户端 `.254` / 24 小时制 / IPv6 关 / 开机绿灯 / 防火墙关 / STP（AP 关、WDS 开） / 只 AX / 28dBm / 自动信道。'
          '逐项真值与"哪个键管哪一项"见仓库 [`配置与模式清单.md`](https://github.com/%s/blob/main/配置与模式清单.md)。'
          % a.repo, '',
          '> 主题包版本戳 `ZTJM_TAG` 见本次 Run 的 Summary 与固件内 `/etc/ztjm-pkgs-release`；'
          '本次装机主题包版本 **%s**（编译期按 GitHub API 权威 latest 动态追新，不锁任何版本号）；'
          '出厂无线只 AX（`11axa`/`11axg`）、28dBm、自动信道；NTP 客户端 `.254`；主题仓口径随最新 Release 走，下载页不写死版本。'
          % (a.ztjm_version or '见版本戳'), '',
          '</details>', '',
          '> 构建批次 `%s` · %s · 内核 5.4 QSDK11.5 · NSS 12.2-156 · Run `%s`。'
          % (a.build_stamp or '—', a.build_time, a.run_id)]
    (rel / 'release-body.md').write_text('\n'.join(M) + '\n', encoding='utf-8')

    # ④ Actions 汇总页（表格里 [下载](直链) 可点）
    S = ['## ✅ 固件下载页已生成（一个 Release · %d 个机型 / %d 个直链）' % (len(devs), fw_count), '',
         '🟢 **现行速览（R433）· R441 定版现行值**：管理 172.10.10.241/22（客 .242）· 登录 root / admin（admin 是密码）· 无线 mac80211 AX（固定信道 6/36），5G HE160 · UBOOT 首次刷、SYS 升级，首次刷别勾保留配置。', '']
    if UM: S += [UM, '']
    S += ['- Release tag：`%s` · [下载页 HTML](%s) · [全量校验和](%s)'
         % (a.tag, base + quote('固件下载页.html'), base + quote('sha256sums-all.txt')),
         '- 主题包版本戳：`%s` · 构建批次 `%s`' % (a.ztjm_version or '见版本戳', a.build_stamp or '—'), '',
         '| 机型 | 模式 | UBOOT 首次刷 | SYS 系统内升级 |', '|---|---|---|---|']
    for d in (devs or ORDER):
      for mode in MODES:
        def cell(k):
            fs = [f for f in fw if f['dev'] == d and f['mode'] == mode and f['kind'] == k]
            return '[⬇ 下载](%s)' % fs[0]['url'] if fs else '⚠ 未产出'
        S.append('| %s | `%s` | %s | %s |' % (DEVICES[d][0], mode, cell('UBOOT'), cell('SYS')))
    S += ['', '<details><summary>🔴 刷机必读与配置说明（点击展开，不占下载版面）</summary>', '',
          '🔴 **实际管理地址落地链（现行 = 编译期按模式固化）**：AP 默认 `.241/22`（上级有 DHCP 服务端自动取址、无 DHCP 回落 .241，`dhcp_fallback` 三态）；'
          'WDS 主 `.241`、WDS 客 `.242` 静态（`lan_proto=static`），掩码 `/22` 恒定。刷机即定型、无需切换；'
          'R383 前由主题包引擎运行期回灌的收敛链已退役，不作验收口径；固件内 `/etc/ztjm-pkgs-release` 记录本次 `ZTJM_TAG`。'
          '本机不发 DHCP 服务端，电脑手动设同段 `172.10.10.x/22`；首次刷别勾保留配置。',
          '🔴 **出厂登录**：账号 `root`、口令 `admin`（`admin` 是密码、不是账号）；TTL 紫色框与 `/etc/shadow` 只读自查，改密后写 overlay、重启不回弹。',
          '🔴 **UBOOT 是 UBI 卷镜像**：U-Boot 救援页写进不用的系统槽（UBI 卷，不是 raw .bin），别改扩展名、别整片写 mtd。', '',
          '选模式后 SSID（`AP_WIFI` / `WDS-Z`）/ 密码 / 2.4G / WDS / IP（仅 WDS 客 `.242`）会变，**本机 DHCP 服务端三模式恒关**。'
          '逐项与历史口径对照见仓库 `配置与模式清单.md` 的 R263 现行口径节。', '',
          '</details>']
    (rel / 'step-summary.md').write_text('\n'.join(S) + '\n', encoding='utf-8')

    # ⑤ 机器可读汇总
    (rel / 'download-summary.json').write_text(json.dumps({
        'repo': a.repo, 'run_id': a.run_id, 'tag': a.tag, 'kver': '5.4 QSDK11.5',
        'kver_full': '5.4.164 / QSDK 11.5.0.5', 'sys_version': '24.10',
        'version_tag': '5.4.213', 'version': '5.4.213', 'build_stamp': a.build_stamp,
        'name_scheme': '<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>',
        'generated_at': now, 'devices': devs, 'modes': MODES,
        'device_count': len(devs), 'firmware_count': fw_count,
        'build_stamp': a.build_stamp, 'build_time': a.build_time,
        'ztjm_version': a.ztjm_version,
        'firmware': [{'device': f['dev'], 'mode': f['mode'], 'kind': f['kind'], 'name': f['name'],
                      'size': f['size'], 'sha256': f['sha256'], 'url': f['url']} for f in fw],
    }, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print('[page] ✅ %d 机型 / %d 直链 / 4 份页面产物 → %s' % (len(devs), fw_count, rel))
    print('[page] 直链样例: %s' % (fw[0]['url'] if fw else '(无产物, 不造假链接)'))


if __name__ == '__main__':
    main()
