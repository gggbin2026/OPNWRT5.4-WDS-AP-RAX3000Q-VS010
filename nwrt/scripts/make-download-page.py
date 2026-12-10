#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R83 · 把一次 Run 的 6 个分固件包（3 机型 × 2 用途）收进「一个固件下载页」。

模型（R67 起，R74 修正）：
  3 机型（VS010 / RAX3000Q / MR3000D-CI）× 2 用途 = **6 个固件包**
  每包 2 个文件（factory.ubi 首次刷 / sysupgrade.bin 系统内升级）= 12 个下载直链
  6 个 build job 各 1 份日志 `build-<device>-<profile>.log` → 合并成 1 份

🔴 R74 实证修复：旧版只按「2 机型 × 2 格式」建模、日志按机型合并，
   Collect 还把日志写成不带 profile 的 build-${D}.log → 同机型 WDS/AP
   两个 artifact 平铺时互相覆盖，下载页只剩 2 份日志。现已全部带 profile。

输出（一个 Release 全找齐）：
  固件下载页.html        ← 唯一入口：最多 6 张卡 / 12 个直链 / 共用-差异表 / 合并日志摘要
  固件构建日志.txt        ← 6 个 job 的日志全文首尾相接（按 机型+用途 分块）
  sha256sums-all.txt     ← 12 个固件 + 合并日志的校验和
  release-body.md / step-summary.md / download-summary.json
  Nwrt-*.ubi / *.bin     ← 6 个包的固件原样复制

不编造成功：缺产物如实标「未产出」，日志里的失败行原样展示。
"""
import argparse, pathlib, html, re, json, hashlib, shutil, datetime
from urllib.parse import quote

# ── 6 个分固件包（R83 起；3 机型 × 2 用途，AP⇄WDS 模式切换已删）──
DEVICES = {
    'vs010': ('联通 VS010', 'MP02.1 板 · WDS 静态 .241 / AP 自动获取'),
    'rax3000q': ('中国移动 RAX3000Q / QY', '同 SoC 同射频 · 机型专用 BDF 与 ART · WDS 静态 / AP 自动获取'),
    'mr3000d-ci': ('中国移动 MR3000D-CI', 'MP03.3-M1 板 · 上游自带 BDF · 网口 lan1~3 + wan 入桥 · WDS 静态 / AP 自动获取'),
}
PROFILES = {
    'wds': ('WDS 网桥', '只有网桥界面 + 系统界面（UBNT 主题）；管理 IP 172.10.10.241/22，主端 .241 / 客户端 .242，流量显示 MB/s'),
    'ap':  ('AP',      '只有 AP 界面 + 系统界面（UBNT 主题）；R77 LAN 自动获取（udhcpc 客户端，服务端开关已删），设备名 AP-<IP末段>，无 DHCP 回落 172.10.10.241/22，流量显示 MB/s'),
}
PACKAGES = [('vs010','wds'), ('vs010','ap'), ('rax3000q','wds'), ('rax3000q','ap'),
            ('mr3000d-ci','wds'), ('mr3000d-ci','ap')]

CSS = '\n:root{--bg:#0e1116;--card:#171c24;--card2:#1d2430;--line:#2b3646;--txt:#e6edf5;--dim:#93a4b8;--blue:#3d9bff;--green:#3ecf8e;--amber:#ffc35a}\n*{box-sizing:border-box}body{margin:0;background:var(--bg);color:var(--txt);font:15px/1.65 -apple-system,BlinkMacSystemFont,"Segoe UI","WenQuanYi Micro Hei","Microsoft YaHei",sans-serif}\n.wrap{max-width:1080px;margin:0 auto;padding:28px 20px 60px}\nh1{font-size:26px;margin:0 0 6px}h2{font-size:19px;margin:34px 0 12px;border-left:3px solid var(--blue);padding-left:10px}\n.sub{color:var(--dim);font-size:13px;margin-bottom:22px}\n.kv{display:flex;flex-wrap:wrap;gap:8px;margin:10px 0 20px}\n.kv span{background:var(--card2);border:1px solid var(--line);border-radius:6px;padding:4px 10px;font-size:12.5px;color:var(--dim)}\n.kv b{color:var(--txt);font-weight:600}\n.notice{background:#14243a;border:1px solid #26507d;border-radius:10px;padding:14px 18px;margin:16px 0}\n.notice b{color:var(--blue)}\n.grid{display:grid;grid-template-columns:repeat(auto-fit,minmax(320px,1fr));gap:16px}\n.card{background:var(--card);border:1px solid var(--line);border-radius:12px;padding:18px}\n.card h3{margin:0 0 4px;font-size:18px}.card .desc{color:var(--dim);font-size:12.5px;margin-bottom:14px}\n.row{border-top:1px solid var(--line);padding:13px 0 3px}\n.row:first-of-type{border-top:0}\n.tag{display:inline-block;font-size:11px;border-radius:4px;padding:2px 7px;margin-right:6px;vertical-align:middle}\n.t-factory{background:#243d63;color:#9ec5ff}.t-sys{background:#1c4436;color:#8ee7bd}.t-other{background:#3a3a3a;color:#ddd}\na.btn{display:inline-block;background:var(--blue);color:#06101d;text-decoration:none;font-weight:700;border-radius:7px;padding:8px 14px;margin:8px 0 6px;font-size:13.5px}\na.btn.green{background:var(--green)}\na.btn:hover{filter:brightness(1.12)}\n.fn{font-family:ui-monospace,SFMono-Regular,Consolas,monospace;font-size:11.5px;color:var(--dim);word-break:break-all}\n.sha{font-family:ui-monospace,Consolas,monospace;font-size:10.5px;color:#7f93aa;word-break:break-all;margin:2px 0 0}\n.miss{color:var(--amber);font-size:13px;padding:10px 0}\ntable{width:100%;border-collapse:collapse;font-size:13.5px}th,td{border:1px solid var(--line);padding:9px 11px;text-align:left;vertical-align:top}\nth{background:var(--card2);color:var(--dim);font-weight:600}td code{color:#9ec5ff}\ndetails{background:var(--card);border:1px solid var(--line);border-radius:9px;padding:10px 14px;margin:9px 0}\nsummary{cursor:pointer;color:var(--blue);font-size:13.5px}\npre{background:#0a0d12;border:1px solid var(--line);border-radius:7px;padding:11px;overflow:auto;max-height:340px;font:11.5px/1.5 ui-monospace,Consolas,monospace;color:#b9c8d9;white-space:pre-wrap;word-break:break-all}\n.foot{color:var(--dim);font-size:12px;margin-top:34px;border-top:1px solid var(--line);padding-top:16px}\nul{margin:8px 0 0 18px;padding:0}li{margin:5px 0}\n\n.critical{background:#3a0d10;border:2px solid #ff4d4f;border-left:10px solid #ff4d4f;border-radius:10px;\n  padding:16px 20px;margin:0 0 20px;color:#ffe3e3;font-size:15px;line-height:1.85;\n  box-shadow:0 0 0 3px rgba(255,77,79,.12),0 6px 22px rgba(255,77,79,.20)}\n.critical .big{display:block;font-size:21px;font-weight:900;letter-spacing:.5px;color:#fff;margin-bottom:8px}\n.critical b{color:#fff}\n.critical code{background:#5a171b;color:#ffd7d7;padding:1px 5px;border-radius:4px;font-size:12.5px}\n.critical a{color:#ffb3b3;font-weight:700}\n@media(max-width:600px){.critical{font-size:13.5px;padding:13px 14px}.critical .big{font-size:17px}}\n'
ARCH_HTML = '<div class="critical"><span class="big">🔴 本固件是 64 位（aarch64 / ARM64）· 必须先刷 64 位 U-Boot</span>\n<b>🔴 MR3000D-CI 是 config@mp03.3-m1，与 VS010 / RAX3000Q 的 mp02.1 U-Boot 不能混用；且该机暂无专用 BDF 实体文件、上游标注「无实机测试」，射频能否起来未验证</b>\n<b>刷固件之前，请到本仓库 <code>最新UBOOT-RAX3000Q-VS010X64/</code> 目录下载对应机型的 64 位 IPQ50XX-Uboot 并先刷入</b>：<br>\n联通 VS010 → <code>VS010/ipq5018_cucc_vs010.mbn</code> + <code>VS010/ipq5018_cucc_vs010-ram.uimg</code>；\n移动 RAX3000Q / QY → <code>RAX3000Q/ipq5018_cmcc_rax3000q.mbn</code> + <code>RAX3000Q/ipq5018_cmcc_rax3000q-ram.uimg</code>；\n刷法见目录内 <code>刷UBOOT教程.doc</code> 与 <code>中国移动 RAX3000Q - IPQ50XX-Uboot.pdf</code>。<br>\n<b>32 位原厂 U-Boot 引导不了 64 位内核</b>：会卡在 <code>Starting kernel ...</code> 不动、亮红灯、或反复回到 U-Boot —— 这不是固件坏了，是引导程序位数不对。<br>\n刷机串口 <b>1.8V 电平</b>（VS010），只有 3.3V 模块必须加电平转换、<b>禁止直连 TX/RX</b>。<br>\n<a href="__UBOOT_URL__">→ 打开仓库里的 64 位 U-Boot 目录</a> · <a href="__DOC_URL__">→ 64 位 U-Boot 必读（完整说明）</a></div>\n'
RELEASE_CRITICAL = '> # 🔴 刷之前必看：本固件是 **64 位（aarch64 / ARM64）**\n>\n> **必须先刷本仓库 `最新UBOOT-RAX3000Q-VS010X64/` 目录里的 64 位 U-Boot（IPQ50XX-Uboot），再刷本页固件。**\n> VS010 → `VS010/ipq5018_cucc_vs010.mbn`（+ `-ram.uimg`）；RAX3000Q → `RAX3000Q/ipq5018_cmcc_rax3000q.mbn`（+ `-ram.uimg`）；教程见目录内 `刷UBOOT教程.doc` / `中国移动 RAX3000Q - IPQ50XX-Uboot.pdf`。\n> **32 位原厂 U-Boot 引导不了 64 位内核**：会卡在 `Starting kernel ...` / 亮红灯 / 反复回 U-Boot，不是固件坏了。\n> 串口 **1.8V 电平**（VS010），3.3V 模块必须加电平转换、禁止直连。详见 [`docs/64位U-Boot必读.md`](https://github.com/gggbin2026/gggbin2026-vs010-rax3000q-6.18/blob/main/docs/64位U-Boot必读.md)。\n'
SUMMARY_CRITICAL = '> 🔴 **本固件是 64 位（aarch64）**：刷前必须刷本仓 `最新UBOOT-RAX3000Q-VS010X64/` 里对应机型的 **64 位 U-Boot**；32 位原厂 U-Boot 引导不了（卡 `Starting kernel` / 亮红灯）。VS010 串口 1.8V。详见 `docs/64位U-Boot必读.md`。'
# hotfix2 · 声明文件缺失时的兜底（只 warning 不停编，不给编译链新增失败点）
DISCLAIMER_FALLBACK = '本文件都来源于网络，编译固件为了自用和娱乐，没有用于商业行为，没有侵权的意思表示。'

PURPOSE = {
    'factory': ('UBOOT / TTL 首次刷机', 't-factory', 'green',
                '从原厂固件第一次刷、或救砖走 U-BOOT TTL + TFTP 用这个。别拿它做系统内升级。'),
    'sysupgrade': ('系统内升级', 't-sys', '',
                   '已在 OpenWrt 里用 LuCI / sysupgrade 升级用这个。别拿它去原厂 Web 刷。'),
    'other': ('其他产物', 't-other', '', '该基线额外产出的镜像文件，按日志说明使用。'),
}

def sha(b): return hashlib.sha256(b).hexdigest()
def human(n):
    n = float(n)
    for u in ('B','KB','MB','GB'):
        if n < 1024 or u == 'GB': return f'{n:.1f} {u}' if u != 'B' else f'{int(n)} B'
        n /= 1024.0

def purpose(name):
    if 'sysupgrade' in name: return 'sysupgrade'
    if 'factory' in name: return 'factory'
    return 'other'

def parse_pkg(name):
    """Nwrt-<VS010|RAX3000Q>-<WDS|AP>-UBNT-6.18NSS-... → (device, profile)"""
    low = name.lower()
    dev = ('mr3000d-ci' if ('mr3000d' in low) else
       'rax3000q' if 'rax3000q' in low else 'vs010' if 'vs010' in low else 'unknown')
    m = re.match(r'^Nwrt-[^-]+-(WDS|AP)-', name, re.I)
    prof = m.group(1).lower() if m else 'unknown'
    return dev, prof

def parse_log(p):
    """build-<device>-<profile>.log → (device, profile)；兼容旧不带 profile 的文件名。"""
    s = p.name.lower()
    dev = 'mr3000d-ci' if 'mr3000d' in s else 'rax3000q' if 'rax3000q' in s else 'vs010' if 'vs010' in s else 'unknown'
    m = re.search(r'-(wds|ap)(?:\.log|\.txt|-)', s)
    prof = m.group(1) if m else 'unknown'
    return dev, prof

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--out-dir', required=True, help='固件 + 日志 + meta 平铺目录')
    ap.add_argument('--logs-dir', required=True)
    ap.add_argument('--release-dir', required=True)
    ap.add_argument('--repo', required=True)
    ap.add_argument('--run-id', required=True)
    ap.add_argument('--tag', required=True)
    ap.add_argument('--baseline', default='')
    ap.add_argument('--mode', default='both', help='本次 Run 的用途范围（both / wds / ap）')
    ap.add_argument('--build-stamp', default='')
    ap.add_argument('--build-time', default='')
    ap.add_argument('--disclaimer', default='', help='本仓免责声明唯一真值文件（编译成功后随 Release 发布）')
    a = ap.parse_args()

    out = pathlib.Path(a.out_dir); logs = pathlib.Path(a.logs_dir)
    # 🔴 R75 · #24：download-artifact 0 匹配时不会创建 path 目录，
    #    旧版 out.iterdir() 直接 FileNotFoundError → 生成下载页 exit 1。
    #    这里兜底建目录，让「缺产物」变成页面上的如实提示，而不是一道 traceback。
    out.mkdir(parents=True, exist_ok=True)
    logs.mkdir(parents=True, exist_ok=True)
    rel = pathlib.Path(a.release_dir); rel.mkdir(parents=True, exist_ok=True)
    now = datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')
    # ── hotfix2 · 编译成功后的免责声明（唯一真值在本仓，生成器只负责带出去）──
    dp = pathlib.Path(a.disclaimer) if a.disclaimer else None
    if dp and dp.is_file():
        disclaimer = dp.read_text(encoding='utf-8').strip()
        print(f'[page] 免责声明已读取: {dp} ({len(disclaimer)} 字符)')
    else:
        disclaimer = DISCLAIMER_FALLBACK
        print('::warning::hotfix2 免责声明文件缺失，使用内置兜底短文本（不停编）')
    (rel / '免责声明.txt').write_text(
        disclaimer + f'\n\n—— 本声明随本次编译成功的固件一同发布 · Run {a.run_id} · {now} ——\n',
        encoding='utf-8')
    base_url = f'https://github.com/{a.repo}/releases/download/{a.tag}/'

    def norm_stamp(s):
        s = str(s or '').strip()
        m = re.fullmatch(r'(\d{8})-(\d{6})', s)
        if m:
            d, t = m.group(1), m.group(2)
            return s, f'{d[:4]}-{d[4:6]}-{d[6:8]} {t[:2]}:{t[2:4]}:{t[4:6]} CST'
        m = re.fullmatch(r'(\d{8})', s)
        if m:
            d = m.group(1)
            return s, f'{d[:4]}-{d[4:6]}-{d[6:8]}（历史批次，无时分秒）'
        return '', '—'

    # ① meta：按 (device, profile) 索引，6 个包互不覆盖
    metas = {}
    for p in sorted(out.glob('meta-*.json')):
        try:
            m = json.loads(p.read_text(encoding='utf-8'))
            if m.get('device'):
                key = (m['device'], m.get('profile') or 'unknown')
                metas[key] = m
        except Exception as e:
            print(f'[page] ::warning:: 元数据 {p.name} 解析失败: {e}')

    # ② 固件：重新 stat / 重算 SHA，不信任 meta
    fw = []
    for p in sorted(out.iterdir()):
        if not p.is_file() or not p.name.startswith('Nwrt-') or p.suffix not in ('.ubi','.bin'):
            continue
        b = p.read_bytes(); dev, prof = parse_pkg(p.name)
        fw.append({'name': p.name, 'dev': dev, 'profile': prof, 'key': (dev,prof),
                   'size': len(b), 'sha256': sha(b), 'purpose': purpose(p.name),
                   'url': base_url + quote(p.name)})
        shutil.copyfile(p, rel / p.name)
    if not fw:
        print('::warning::R75 out-all 里没有 Nwrt-* 固件：请检查 download-artifact 是否 0 匹配'
              f'（out={out} logs={logs}）；页面会如实标注「未产出」，不造假链接')
    found = sorted({f['key'] for f in fw} | set(metas.keys()))
    devs = sorted({k[0] for k in found if k[0] != 'unknown'})
    kver = next((m.get('kver') for m in metas.values() if m.get('kver')), '—')
    baseline = a.baseline or next((m.get('baseline') for m in metas.values() if m.get('baseline')), '—')
    commit = next((m.get('source_commit') for m in metas.values() if m.get('source_commit')), '—')
    meta_stamp = next((m.get('build_stamp') or m.get('stamp') for m in metas.values()
                       if m.get('build_stamp') or m.get('stamp')), '')
    file_stamp = ''
    for p in sorted(out.glob('Nwrt-*')):
        mm = re.search(r'-(\d{8}-\d{6})-', p.name) or re.search(r'-(\d{8})-', p.name)
        if mm: file_stamp = mm.group(1); break
    build_stamp, stamp_human = norm_stamp(a.build_stamp or meta_stamp or file_stamp)
    build_time = a.build_time or (stamp_human if build_stamp else '—')
    per_pkg_time = {f'{k[0]}/{k[1]}': str(m.get('generated_at','—')) for k,m in metas.items()}

    # ③ 日志：6 个 job 各 1 份，按 机型+用途 分块全文合并（绝不只留摘要）
    #    R74：日志文件名带 profile，同机型 WDS/AP 不再互相覆盖。
    logfiles = sorted({p for p in logs.rglob('*.log')}) if logs.is_dir() else []
    merged = [
        '# 6.18NSS 分固件构建日志（合并 · 本次 %d 个包一份）' % len(found),
        f'# 生成时间: {now}',
        f'# 仓库: {a.repo}  |  Run: {a.run_id}  |  Release tag: {a.tag}',
        f'# 构建批次: {build_stamp or "—"}  |  批次时间: {build_time}',
        f'# 基线: {baseline}  |  内核: {kver}  |  commit: {commit}',
        f'# 机型: {", ".join(devs) if devs else "（无）"}  |  固件包: {len(found)} 个  |  固件文件: {len(fw)} 个  |  日志片段: {len(logfiles)} 份',
        '# 模型: 最多 3 机型 × 2 用途（WDS / AP）= 6 个分固件包；本次产出 %d 个；AP⇄WDS 模式切换已删除，WDS 主/客切换保留' % len(found),
        '',
    ]
    log_blocks = []
    for p in logfiles:
        d, prof = parse_log(p)
        try: txt = p.read_text(encoding='utf-8', errors='replace')
        except Exception as e: txt = f'(日志读取失败: {e})'
        head = f'## 机型 {d} · 用途 {prof} · 来源 {p.name} · {len(txt.splitlines())} 行'
        merged += ['=' * 72, head, '=' * 72, txt.rstrip(), '']
        lines = txt.splitlines()
        tail = lines[-60:] if len(lines) > 60 else lines
        key = [l for l in lines if re.search(
            r'ERROR|Error [0-9]+|error:|fatal error|\*\*\*|Patch failed|编译失败|\[compile\]|\[name\]|defconfig OK|RESULT:', l)][-25:]
        log_blocks.append((d, prof, p.name, len(lines), key, tail))
    merged += ['=' * 72, '# 固件清单（SHA256 见 sha256sums-all.txt）', '=' * 72]
    for f in fw:
        merged.append(f"{f['sha256']}  {f['size']:>12}  {f['name']}")
    merged.append('')
    log_txt = '\n'.join(merged)
    (rel / '固件构建日志.txt').write_text(log_txt, encoding='utf-8')

    sums = [f"{f['sha256']}  {f['name']}" for f in fw]
    sums.append(f"{sha(log_txt.encode('utf-8'))}  固件构建日志.txt")
    (rel / 'sha256sums-all.txt').write_text('\n'.join(sums) + '\n', encoding='utf-8')

    # ④ 每个包 1 张卡（最多 6 张），内含 factory + sysupgrade
    def card(key, present=True):
        dev, prof = key
        title, desc = DEVICES.get(dev, (dev, '按机型区分'))
        ptitle, pdesc = PROFILES.get(prof, (prof, '按用途区分'))
        m = metas.get(key, {})
        rows = []
        fs = [f for f in fw if f['key'] == key]
        for kind in ('factory', 'sysupgrade', 'other'):
            one = [f for f in fs if f['purpose'] == kind]
            if not one:
                if kind == 'other': continue
                rows.append(f'<div class="row"><span class="tag {PURPOSE[kind][1]}">{PURPOSE[kind][0]}</span>'
                           f'<div class="miss">⚠ 本次未产出该格式（见下方合并日志），不提供假链接</div></div>')
                continue
            for f in one:
                label, cls, btncls, hint = PURPOSE[kind]
                rows.append(
                    f'<div class="row"><span class="tag {cls}">{label}</span>'
                    f'<div class="fn">{html.escape(f["name"])}</div>'
                    f'<div class="sub" style="margin:3px 0 0">{human(f["size"])} · SHA256 <span class="sha">{f["sha256"]}</span></div>'
                    f'<div style="color:var(--dim);font-size:12px;margin-top:4px">{hint}</div>'
                    f'<a class="btn {btncls}" href="{html.escape(f["url"])}">⬇ 下载 {label}</a></div>')
        badge = '' if present else '<div class="miss">⚠ 本次 Run 未产出该包</div>'
        return (f'<div class="card"><div style="color:#ff9a9a;font-size:12px;font-weight:700;margin-bottom:8px">'
                f'🔴 64 位 aarch64 · 先刷本机型 64 位 U-Boot（仓库 最新UBOOT-RAX3000Q-VS010X64/）'
                f'<br><b style="color:#ff9a9a">MR3000D-CI 的 FIT 配置是 config@mp03.3-m1，'
                f'与 VS010 / RAX3000Q 的 config@mp02.1 不同，U-Boot 不能混用；'
                f'且暂无专用 BDF 实体文件、无实机测试，射频未验证</b></div>'
                f'<h3>{html.escape(title)} · {html.escape(ptitle)}</h3>'
                f'<div class="desc">{html.escape(desc)} · {html.escape(pdesc)} · 固件标识 '
                f'<code>{html.escape(dev)}/{html.escape(prof)}</code></div>'
                f'<div class="kv"><span>内核 <b>{html.escape(str(m.get("kver", kver)))}</b></span>'
                f'<span>基线 <b>{html.escape(str(m.get("baseline", baseline)))}</b></span>'
                f'<span>本包文件 <b>{len(fs)} 个</b></span>'
                f'<span>批次 <b>{html.escape(build_stamp or "—")}</b></span>'
                f'<span>完成 <b>{html.escape(per_pkg_time.get(f"{dev}/{prof}", "—"))}</b></span></div>'
                + badge + ''.join(rows) + '</div>')

    # ⑤ 唯一入口 HTML
    H = []
    H.append('<!DOCTYPE html><html lang="zh-CN"><head><meta charset="utf-8">')
    H.append('<meta name="viewport" content="width=device-width,initial-scale=1">')
    H.append(f'<title>🔴 64位·必刷64位U-Boot · 固件下载页 · {html.escape(build_stamp or a.run_id)} · WDS / AP 分固件</title>')
    H.append(f'<style>{CSS}</style></head><body><div class="wrap">')
    H.append(ARCH_HTML.replace('__UBOOT_URL__', html.escape(f'https://github.com/{a.repo}/tree/main/最新UBOOT-RAX3000Q-VS010X64'))
             .replace('__DOC_URL__', html.escape(f'https://github.com/{a.repo}/blob/main/docs/64位U-Boot必读.md')))
    H.append('<h1>固件下载页 · WDS / AP 分固件（仿 UBNT）</h1>')
    H.append(f'<div class="sub">一次编译、三台机器、两种用途、一个页面找齐 · 仓库 <code>{html.escape(a.repo)}</code> · '
             f'Run <code>{html.escape(a.run_id)}</code> · <b>构建批次 <code>{html.escape(build_stamp or "—")}</code></b> · '
             f'{html.escape(build_time)} · 页面生成 {html.escape(now)}</div>')
    H.append('<div class="kv">'
             f'<span>基线 <b>{html.escape(str(baseline))}</b></span>'
             f'<span>内核 <b>{html.escape(str(kver))}</b></span>'
             f'<span>固件 <b>本次产出 {len(found)} 个包</b>（最多 3 机型 × 2 用途 = 6 个）</span>'
             f'<span>下载直链 <b>{len(fw)} 个</b></span>'
             f'<span>构建日志 <b>{len(logfiles)} 份合并成 1 份</b></span>'
             f'<span>源码 commit <b>{html.escape(str(commit))[:16]}</b></span>'
             f'<span>Release <b>{html.escape(a.tag)}</b></span>'
             f'<span>构建批次 <b>{html.escape(build_stamp or "—")}</b></span></div>')
    H.append('<div class="miss" style="border-left:4px solid #e5484d;background:#2a1416;'
             'padding:12px 14px;margin-bottom:16px"><b>⚠ 只刷本页（'
             + html.escape(a.tag) + '）里的固件，文件名带本轮批次戳 <code>' + html.escape(build_stamp or 'YYYYMMDD') + '</code>。</b><br>'
             '历史 <code>fw-*-dual</code> 是旧版（一个固件内置两种模式）的 Release，无本轮修复；'
             '<b>判新旧以 tag / 批次戳 / <code>sha256sums-all.txt</code> 为准</b>。'
             'WDS 刷完 ping 不通 <code>172.10.10.241</code> 先看 <code>docs/启动判别卡.md</code>；AP 自动获取，无 DHCP 时才回落 .241。</div>')
    H.append('<div class="notice"><b>怎么选文件：</b>先按机型（VS010 / RAX3000Q / MR3000D-CI）再按用途（WDS 网桥 / AP）选包；'
             '每包里 <code>factory.ubi</code> 用于 U-Boot/TTL 首次刷机与救砖、'
             '<code>sysupgrade.bin</code> 用于系统内升级，两者不是同一个文件，别互串。'
             '<b>AP 与 WDS 是两套独立固件，刷进去后不能互相切换</b>（要换用途就刷另一个包）。'
             'VS010 刷 VS010、RAX3000Q 刷 RAX3000Q、MR3000D-CI 刷 MR3000D-CI，机型不能混刷。</div>')
    H.append(f'<h2>① 固件包（{len(found)} 个产出 · 共 {len(fw)} 个下载）</h2><div class="grid">')
    for key in PACKAGES:
        H.append(card(key, present=key in found))
    for key in sorted(found):
        if key not in PACKAGES: H.append(card(key))
    if not fw:
        H.append('<div class="miss">⚠ 本次没有发现任何固件产物：请看下方合并日志与 Actions run 定位。</div>')
    H.append('</div>')
    H.append('<div class="notice"><b>同一天跑了多次编译，怎么区分：</b>'
             '文件名里带 <code>-' + html.escape(build_stamp or 'YYYYMMDD-HHMMSS') + '-</code> '
             '批次戳（精确到秒，UTC+8），由 <code>stamp</code> job 先算好，本批次各包前缀一致；'
             '页面标题 / 顶部 / 每张卡片 / Release 标题都显示同一戳。'
             '<b>早期 <code>fw-*-dual</code> 批次只有 <code>YYYYMMDD</code></b>，'
             '判新旧以 tag / <code>sha256sums-all.txt</code> 为准，不以有无时分秒为准。</div>')
    H.append('<h2>② 四个包共用什么、差什么</h2>')
    H.append('<table><tr><th>项目</th><th>是否一致</th><th>说明</th></tr>'
             '<tr><td><b>架构 / 引导程序</b></td><td>✅ 四包一致：<b>64 位 aarch64</b></td>'
             '<td><b>必须先刷仓库 <code>最新UBOOT-RAX3000Q-VS010X64/</code> 里对应机型的 64 位 U-Boot</b>；'
             '32 位原厂 U-Boot 引导不了。VS010 串口 <b>1.8V</b>。</td></tr>'
             '<tr><td>内核 / 基线 / NSS</td><td>✅ 四包一致</td>'
             '<td><code>flyfish-6.18-nss @ 1ccf836</code>，6.18 / NSS <b>12.2-156 + LOW</b>（256MB 长稳红线），'
             'zram、THP=never、logd 环形、零常驻收敛全一致</td></tr>'
             '<tr><td>插件 / 账号 / 管理 IP / 防火墙</td><td>✅ 四包一致</td>'
             '<td>只留 dropbear + TTYD + LuCI 底座/中文 + 内嵌仿 UBNT 主题；<code>root/admin</code>、'
             '<code>172.10.10.241/22</code>、IPv6 网络层全关、无线侧 DHCP 防护一致</td></tr>'
             '<tr><td><b>界面内容</b></td><td>❌ 按用途分</td>'
             '<td><b>WDS 包只有网桥运行界面 + 系统界面；AP 包只有 AP 运行界面 + 系统界面</b>。'
             '另一模式的界面文件根本不进 rootfs；AP⇄WDS 模式切换已删除，'
             '<b>WDS 主端 / 客户端切换保留</b>。仿 UBNT 是镶进 LuCI 的系统主题，没有单独登录页。</td></tr>'
             '<tr><td>板级 DTS / BDF / ART</td><td>❌ 唯一机型差异</td>'
             '<td>按机型注入 DTS 与 <code>ipq-wifi-&lt;机型&gt;</code> 的 board-2.bin；'
             'RAX3000Q 的 ART 原样加载（改 MAC 会 Q6 断言）</td></tr>'
             '<tr><td>升级行为</td><td>✅ 四包一致</td>'
             '<td>WEB 升级勾「保留配置」→ 角色与配置一字不动，客户端不会被打回主端；'
             '首次刷别勾保留配置</td></tr></table>')
    H.append(f'<h2>③ 构建日志（{len(logfiles)} 个 job 已合并成一份）</h2>')
    H.append(f'<div class="sub">完整内容在 <a style="color:var(--blue)" href="{html.escape(base_url + quote("固件构建日志.txt"))}">'
             '固件构建日志.txt</a>（Release 直链）；下面按「机型 + 用途」折叠最后 60 行与关键行。</div>')
    if not log_blocks:
        H.append('<div class="miss">⚠ 本次没有日志 artifact（可能 run 被跳过），请到 Actions 页面看对应 job。</div>')
    for d, prof, src, n, key, tail in log_blocks:
        H.append(f'<details><summary>机型 {html.escape(d)} · 用途 {html.escape(prof)} · {html.escape(src)} · 共 {n} 行</summary>')
        H.append('<div class="sub" style="margin-top:8px">关键行（最后 25 条）</div><pre>' + html.escape('\n'.join(key)) + '</pre>')
        H.append('<div class="sub">日志尾部（最后 60 行）</div><pre>' + html.escape('\n'.join(tail)) + '</pre></details>')
    H.append('<h2>④ 刷机前必读</h2><ul>'
             '<li>🔴 <b>本固件 64 位 aarch64：必须先刷本仓 <code>最新UBOOT-RAX3000Q-VS010X64/</code> 里对应机型的 64 位 U-Boot</b>；'
             '32 位原厂 U-Boot 引导不了（卡 <code>Starting kernel</code> / 亮红灯）。完整说明 <code>docs/64位U-Boot必读.md</code>。</li>'
             '<li>首次刷 <b>不要勾「保留配置」</b>：旧 overlay 的 <code>/etc/config/luci</code> 会盖掉编译期 named main → LuCI 427；'
             '之后 WEB 升级 <b>要勾</b>保留配置。</li>'
             '<li>建议先单跑 <code>device=vs010 / profile=wds</code> TTL 验证能起、射频 probe，再跑 <code>both</code>；'
             'RAX3000Q 板级未在 6.18NSS 基线实机验证。</li>'
             '<li>下载后用 <code>sha256sum -c sha256sums-all.txt</code> 核对，别刷半截包。</li>'
             '<li>刷完「亮红灯」先 <code>ping -c2 172.10.10.241</code>：不通就是没进系统，别做 LED 热修。</li>'
             '<li>别 <code>apk upgrade</code>（OpenWrt 官方明确会变砖）；保留另一个系统槽。</li></ul>')
    H.append('<h2>⑤ 免责声明</h2>'
              '<div class="critical"><span class="big">📄 编译成功后声明 · 请下载/刷机前阅读</span>'
              '<pre style="white-space:pre-wrap;font:inherit;line-height:1.7;margin:10px 0">'
              + html.escape(disclaimer) + '</pre>'
              '<div class="sub">独立声明文件：<a style="color:var(--blue)" href="'
              + html.escape(base_url + quote('免责声明.txt')) + '">免责声明.txt</a>'
              ' · 同一份声明也写入固件 <code>/etc/nwrt/DISCLAIMER.txt</code>、Release 正文与本次 Run 摘要。</div></div>')
    H.append('<div class="foot">本页由 <code>scripts/make-download-page.py</code> 在 CI 汇总 job 里生成；'
             '各 build job 的固件与日志合并到同一个 Release（<code>' + html.escape(a.tag) + '</code>）。'
             '历史 <code>fw-*-dual</code> 属旧版双模式时代，见 <code>docs/修复日志-全量合并-R1-R74.md</code>。</div>')
    H.append('</div></body></html>')
    (rel / '固件下载页.html').write_text('\n'.join(H) + '\n', encoding='utf-8')

    # ⑥ Release 正文
    M = [f'## WDS / AP 分固件 6.18NSS · 本次产出 {len(found)} 个包（最多 3 机型 × 2 用途 = 6 个）', '', RELEASE_CRITICAL,
         f'> 一次编译、三台机器、两种用途、**一个 Release 全找齐**。基线 `{baseline}` · 内核 `{kver}` · '
         f'本次用途范围 `{a.mode}` · commit `{commit}` · Run `{a.run_id}`。',
         f'> **构建批次 `{build_stamp or "—"}` · {build_time}**（同一天多次编译靠这个戳区分）。', '',
         '**怎么选**：先按机型（VS010 / RAX3000Q）再按用途（WDS 网桥 / AP）。'
         '每包 `factory.ubi` 用于 U-Boot/TTL 首次刷机、`sysupgrade.bin` 用于系统内升级；机型不能混刷，'
         '**AP 与 WDS 是两套独立固件，刷进去后不能互相切换**。', '',
         '| 机型 | 用途 | 文件 | 大小 | SHA256 |', '|---|---|---|---|---|']
    for key in PACKAGES + [k for k in sorted(found) if k not in PACKAGES]:
        dev, prof = key
        one = [f for f in fw if f['key'] == key]
        label = f'{DEVICES.get(dev,(dev,))[0]} · {PROFILES.get(prof,(prof,))[0]}'
        if not one:
            M.append(f'| {label} | — | ⚠ 本次未产出 | — | 见合并日志 |')
        for f in one:
            M.append(f'| {label} | [{PURPOSE[f["purpose"]][0]}]({f["url"]}) | '
                     f'`{f["name"]}` | {human(f["size"])} | `{f["sha256"][:16]}…` |')
    M += ['', '### 四个包共用什么、差什么', '',
          '共用同一份 `common.seed` / 基线 / 内核补丁 / 插件 / 账号 / 管理 IP / NSS 12.2+LOW 长稳配置；'
          '差异只有 **用途界面（WDS 包只有网桥界面、AP 包只有 AP 界面）** 与 **机型板级 DTS / BDF / ART**。'
          'AP⇄WDS 模式切换已删除，WDS 主/客切换保留。', '',
          '### 日志已合并', '',
          f'- {len(logfiles)} 个 build job 的日志合并成 [`固件构建日志.txt`]({base_url + quote("固件构建日志.txt")})',
          '- 离线版完整下载页：[`固件下载页.html`](%s)' % (base_url + quote('固件下载页.html')),
          '- 全量校验和：[`sha256sums-all.txt`](%s)' % (base_url + quote('sha256sums-all.txt')), '',
          '> ⚠ **只刷本页固件**。历史 `fw-*-dual` 是旧版双模式时代的 Release，'
          '判新旧以 tag / 批次戳 / `sha256sums-all.txt` 为准。', '',
          '> 刷机前读 `FLASHING.md`：VS010 TTL **1.8V**、首次别勾保留配置、别 `apk upgrade`。', '',
          '---', '', '### 📄 免责声明（编译成功后随本次固件发布）', '',
          '> ' + '\n> '.join(disclaimer.splitlines()), '',
          f'- 独立声明文件：[`免责声明.txt`]({base_url + quote("免责声明.txt")})',
          '- 同一份声明写入固件 `/etc/nwrt/DISCLAIMER.txt`、下载页与本次 Run 摘要。']
    (rel / 'release-body.md').write_text('\n'.join(M) + '\n', encoding='utf-8')

    # ⑦ Step Summary
    S = [f'## ✅ 固件下载页已生成（一个 Release · {len(found)} 个包 / {len(fw)} 个文件）', '',
         SUMMARY_CRITICAL, '',
         f'- Release tag：`{a.tag}` · [下载页 HTML]({base_url + quote("固件下载页.html")}) · [合并日志]({base_url + quote("固件构建日志.txt")})',
         f'- **构建批次 `{build_stamp or "—"}` · {build_time}**（同日多批次靠它区分）',
         f'- 基线 `{baseline}` / 内核 `{kver}` / 用途范围 `{a.mode}` / 机型 `{", ".join(devs)}`', '',
         '| 机型 | 用途 | UBOOT 首次刷 | 系统内升级 |', '|---|---|---|---|']
    for key in PACKAGES:
        dev, prof = key
        def cell(k):
            fs = [f for f in fw if f['key'] == key and f['purpose'] == k]
            return f'[下载]({fs[0]["url"]})' if fs else '⚠ 未产出'
        S.append(f'| {dev} | {PROFILES.get(prof,(prof,))[0]} | {cell("factory")} | {cell("sysupgrade")} |')
    S += ['', f'共 {len(fw)} 个固件、{len(logfiles)} 份日志已合并（按机型+用途分块）。', '',
          '### 📄 免责声明（编译成功后）', '',
          '> ' + '\n> '.join(disclaimer.splitlines()), '',
          f'- [`免责声明.txt`]({base_url + quote("免责声明.txt")}) · 固件内 `/etc/nwrt/DISCLAIMER.txt`']
    (rel / 'step-summary.md').write_text('\n'.join(S) + '\n', encoding='utf-8')

    # ⑧ 机器可读汇总
    (rel / 'download-summary.json').write_text(json.dumps({
        'repo': a.repo, 'run_id': a.run_id, 'tag': a.tag, 'baseline': baseline,
        'kver': kver, 'mode': a.mode, 'generated_at': now, 'devices': devs,
        'packages': [{'device': d, 'profile': p} for d,p in found],
        'package_count': len(found), 'build_stamp': build_stamp, 'build_time': build_time,
        'per_package_time': per_pkg_time, 'firmware_count': len(fw), 'log_count': len(logfiles),
        'arch': 'aarch64 (64-bit)',
        'disclaimer_file': '免责声明.txt',
        'disclaimer_sha256': sha(disclaimer.encode('utf-8')),
        'disclaimer_in_firmware': '/etc/nwrt/DISCLAIMER.txt',
        'uboot_required': '最新UBOOT-RAX3000Q-VS010X64/ (64-bit IPQ50XX-Uboot)',
        'firmware': [{'name': f['name'], 'device': f['dev'], 'profile': f['profile'],
                      'purpose': f['purpose'], 'size': f['size'], 'sha256': f['sha256']} for f in fw],
    }, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'[page] 包={len(found)} 固件={len(fw)} 日志={len(logfiles)} → {rel}')

if __name__ == '__main__':
    main()
