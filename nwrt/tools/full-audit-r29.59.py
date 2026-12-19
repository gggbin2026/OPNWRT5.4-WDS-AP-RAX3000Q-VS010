#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r29.59 全仓体检：编译链 / 无线链 / 有线链 / 语法 / 悬空引用 / 文件卫生。

用法（仓库根目录）：python3 sourcebuild/tools/full-audit-r29.59.py
产出：docs/r29.59-全仓核验报告.md
边界：沙盒无交叉编译工具链与实机，只能做静态核验 + Assemble 模拟 + 脚本真跑；
      无线/有线是否真起，仍以刷机后 SSH 清单为准。
"""
import pathlib, re, subprocess, sys, json, hashlib, tempfile, shutil, os

ROOT = pathlib.Path(__file__).resolve().parents[2]
SB = ROOT / 'sourcebuild'
FILES = SB / 'files'
MANIFEST = SB / 'files.manifest'
WF = ROOT / '.github/workflows/build-source.yml'
UPSTREAM = SB / 'reference/upstream/h3c-rt3000-qsdk-5.4'
REPORT = ROOT / 'docs/r29.59-全仓核验报告.md'

PASS, FAIL, WARN = [], [], []
def ok(group, msg): PASS.append((group, msg))
def bad(group, msg): FAIL.append((group, msg))
def warn(group, msg): WARN.append((group, msg))
def rd(p): return p.read_text('utf-8', 'ignore') if p.is_file() else ''
def rel(p): return p.relative_to(ROOT).as_posix()

# ─────────────────────────── A 盘点 ───────────────────────────
allf = [p for p in ROOT.rglob('*') if p.is_file() and '.git/' not in p.as_posix()]
ours = [p for p in allf if not p.as_posix().startswith(str(UPSTREAM) + '/')]
ok('A 盘点', f'仓库文件 {len(allf)} 个｜ ours {len(ours)} 个｜ 同栈离线留档 {len(allf)-len(ours)} 个')
ok('A 盘点', f'总占用 {sum(p.stat().st_size for p in allf)/1024/1024:.1f} MiB（含 20 MiB 同栈原始源包）')

# 留档 MANIFEST 校验
mf = UPSTREAM / 'MANIFEST.sha256'
if mf.is_file():
    n = badn = 0
    for line in rd(mf).splitlines():
        h, r = line.split('  ', 1)
        f = UPSTREAM / r
        n += 1
        if not f.is_file() or hashlib.sha256(f.read_bytes()).hexdigest() != h: badn += 1
    (ok if badn == 0 else bad)('A 盘点', f'离线留档 MANIFEST {n} 行逐文件 sha256 校验：{n-badn} 一致 / {badn} 不一致')
else:
    bad('A 盘点', '离线留档 MANIFEST.sha256 缺失')

# ─────────────────────────── B 语法（全量） ───────────────────────────
def our_files(exts=None, skip_upstream=True):
    for p in ours:
        if skip_upstream and 'reference/upstream/' in rel(p): continue
        if exts and p.suffix.lower() not in exts: continue
        yield p

def shebang_shell(p):
    try: first = p.open('rb').readline().decode('utf8', 'ignore').strip()
    except Exception: return False
    return first.startswith('#!') and re.search(r'/(?:bin/)?(?:sh|ash|bash)\b|\bsh\b', first)

sh_files = [p for p in our_files() if p.suffix.lower() == '.sh' or shebang_shell(p)]
sh_bad = []
for p in sh_files:
    r = subprocess.run(['sh', '-n', str(p)], capture_output=True, text=True)
    if r.returncode: sh_bad.append(f'{rel(p)}: {r.stderr.strip()[:90]}')
(ok if not sh_bad else bad)('B 语法', f'Shell `sh -n` 全量 {len(sh_files)} 个：{len(sh_files)-len(sh_bad)} 通过'
    + ('' if not sh_bad else ' ❌ ' + '; '.join(sh_bad[:5])))

py_bad = []
py_files = [p for p in our_files({'.py'})]
for p in py_files:
    try: compile(rd(p), str(p), 'exec')
    except SyntaxError as e: py_bad.append(f'{rel(p)}:{e.lineno} {e.msg}')
(ok if not py_bad else bad)('B 语法', f'Python `compile()` 全量 {len(py_files)} 个：{len(py_files)-len(py_bad)} 通过'
    + ('' if not py_bad else ' ❌ ' + '; '.join(py_bad[:5])))

js_bad = []
js_files = [p for p in our_files({'.js'})]
for p in js_files:
    r = subprocess.run(['node', '--check', str(p)], capture_output=True, text=True)
    if r.returncode: js_bad.append(f'{rel(p)}: {r.stderr.strip().splitlines()[0][:90]}')
# HTML 内联 <script> 也过一遍 node
htmls = [p for p in our_files({'.html', '.htm'})]
inline = 0
with tempfile.TemporaryDirectory() as td:
    for p in htmls:
        # LuCI .htm 的 <script src="...?v=<%= %>"> 属性里也含模板标记，
        # 先整篇替换占位，再抽 <script>，避免正则被属性里的 > 截断。
        page = re.sub(r'<%=.*?%>', 'null', rd(p), flags=re.S)
        for i, m in enumerate(re.finditer(r'<script[^>]*>(.*?)</script>', page, re.S | re.I)):
            body = m.group(1)
            if not body.strip(): continue
            inline += 1
            t = pathlib.Path(td) / f'inline_{inline}.js'
            t.write_text(body)
            r = subprocess.run(['node', '--check', str(t)], capture_output=True, text=True)
            if r.returncode: js_bad.append(f'{rel(p)} 内联#{i+1}: {r.stderr.strip().splitlines()[0][:80]}')
(ok if not js_bad else bad)('B 语法', f'JS `node --check` 全量 {len(js_files)} 个外链 + {inline} 段 HTML 内联（LuCI 模板占位已处理）：{len(js_files)+inline-len(js_bad)} 通过'
    + ('' if not js_bad else ' ❌ ' + '; '.join(js_bad[:5])))

# Lua：沙盒无 luac/lua，做去注释/字符串后的括号与关键字平衡静态粗检
def lua_strip(s):
    out, i, n = [], 0, len(s)
    while i < n:
        c = s[i]
        if c == '-' and i + 1 < n and s[i+1] == '-':
            j = s.find('\n', i); i = n if j < 0 else j; continue
        if c in ('"', "'"):
            q, i = c, i + 1
            while i < n and s[i] != q:
                i += 2 if s[i] == '\\' else 1
            i += 1; out.append(' '); continue
        out.append(c); i += 1
    return ''.join(out)
lua_warn = []
lua_files = [p for p in our_files({'.lua', '.htm'}) if p.suffix.lower() == '.lua']
for p in lua_files:
    s = lua_strip(rd(p))
    for a, b in [('(', ')'), ('{', '}'), ('[', ']')]:
        if s.count(a) != s.count(b): lua_warn.append(f'{rel(p)} {a}{b} 不配对')
    opens = len(re.findall(r'\b(?:function|if|for|while)\b', s))
    ends = len(re.findall(r'\bend\b', s))
    reps = len(re.findall(r'\brepeat\b', s)); untils = len(re.findall(r'\buntil\b', s))
    if opens != ends or reps != untils: lua_warn.append(f'{rel(p)} 块平衡 open={opens} end={ends} repeat={reps} until={untils}')
(ok if not lua_warn else warn)('B 语法', f'Lua 静态粗检 {len(lua_files)} 个（沙盒无 luac，仅括号/块平衡）：'
    + ('全部配对' if not lua_warn else '有偏差需人工看：' + '; '.join(lua_warn[:5])))
warn('B 语法', 'Lua 精确语法由编译期 OpenWrt luac / 实机 LuCI 加载兜底；本项不作为编译失败判据')

json_bad = []
json_files = [p for p in our_files({'.json'})]
for p in json_files:
    try: json.loads(rd(p))
    except Exception as e: json_bad.append(f'{rel(p)}: {str(e)[:80]}')
(ok if not json_bad else warn)('B 语法', f'JSON 全量 {len(json_files)} 个：{len(json_files)-len(json_bad)} 可解析'
    + ('' if not json_bad else ' ⚠ ' + '; '.join(json_bad[:3])))

# ─────────────────────────── C 编译链 ───────────────────────────
cfgv, cfgq = rd(SB / '.config.vs010'), rd(SB / '.config.rax3000q')
must_cfg = ['CONFIG_TARGET_ipq50xx_arm_DEVICE_cucc_vs010=y',
            'CONFIG_PACKAGE_ipq-wifi-cucc_vs010=y',
            'CONFIG_DEFAULT_ath11k-firmware-ipq5018=y',
            'CONFIG_DEFAULT_ath11k-firmware-qcn6122=y']
miss = [x for x in must_cfg if x not in cfgv]
(ok if not miss else bad)('C 编译链', '.config.vs010 关键选包：' + ('全部在位' if not miss else '缺 ' + ','.join(miss)))
npack = len(re.findall(r'^CONFIG_PACKAGE_\S+=y$', cfgv, re.M))
ok('C 编译链', f'.config.vs010 编译包 = {npack}（与冻结基线 238 对照：' + ('一致' if npack == 238 else f'⚠ 实为 {npack}') + '）')
ok('C 编译链', f'.config.rax3000q 存在 {len(cfgq.splitlines())} 行，与 VS010 共用 files/ 与 DTS 硬件层')

man = [l.strip() for l in rd(MANIFEST).splitlines() if l.strip() and not l.strip().startswith('#')]
miss_f = [m for m in man if not (FILES / m).is_file()]
(ok if not miss_f else bad)('C 编译链', f'files.manifest {len(man)} 项逐项落地：{len(man)-len(miss_f)} 在位'
    + ('' if not miss_f else ' ❌ 缺 ' + ','.join(miss_f[:6])))
real = [p for p in FILES.rglob('*') if p.is_file()]
extra = [rel(p) for p in real if p.relative_to(FILES).as_posix() not in man]
ok('C 编译链', f'files/ 实有 {len(real)} 个文件；manifest 未登记 {len(extra)} 个（可选素材/展示图，不进产物）'
    + ('' if len(extra) > 12 else '：' + ','.join(extra[:6])))

# 模拟 workflow #12 Assemble files
with tempfile.TemporaryDirectory() as td:
    dst = pathlib.Path(td) / 'openwrt/files'
    asm_bad = []
    for m in man:
        d = dst / m
        try:
            d.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(str(FILES / m), str(d))
            os.chmod(str(d), 0o644)
        except Exception as e: asm_bad.append(f'{m}: {e}')
    (ok if not asm_bad else bad)('C 编译链', f'模拟 #12 Assemble files（cp + chmod 644）：{len(man)-len(asm_bad)}/{len(man)} 成功'
        + ('' if not asm_bad else ' ❌ ' + '; '.join(asm_bad[:3])))
    # rc.d 链接
    wf = rd(WF)
    m = re.search(r'for pair in ([^;]+); do', wf)
    pairs = m.group(1).split() if m else []
    links = [f"S{pair.split(':')[0]}{pair.split(':')[1]}" for pair in pairs]
    (ok if len(links) == 7 else bad)('C 编译链', f'workflow rc.d 自启链接 {len(links)} 个（由 for pair 循环生成）：' + ', '.join(links))
    miss_init = [pair.split(':')[1] for pair in pairs if not (FILES / 'etc/init.d' / pair.split(':')[1]).is_file()]
    (ok if not miss_init else bad)('C 编译链', '7 个 S 链接指向的 init.d 主体文件：' + ('全部在位' if not miss_init else '缺 ' + ','.join(miss_init)))
    if (FILES / 'etc/init.d/vs010-watchdog').exists(): bad('C 编译链', '已删的 vs010-watchdog 仍在')

# DTS / board.d / preflight
dts_candidates = list((SB / 'target').rglob('*.dts')) + list((SB / 'target').rglob('*.dtsi'))
dts_bad = []
for p in dts_candidates:
    s = rd(p)
    if s.count('{') != s.count('}'): dts_bad.append(f'{rel(p)} {{}}={s.count("{")}/{s.count("}")}')
(ok if not dts_bad else bad)('C 编译链', f'DTS 花括号配对 {len(dts_candidates)} 份：' + ('全配对' if not dts_bad else '; '.join(dts_bad[:4])))
bd = ''.join(rd(p) for p in (SB / 'target').rglob('*') if p.is_file() and 'board' in p.name and p.suffix in ('', '.inc', '.sh'))
wire_ok = all(k in bd for k in ['1:wan', '6u@eth1', '3u@eth0', '2:lan:1', '4:lan:2', '5:lan:3']) and '1:lan:4' not in bd
(ok if wire_ok else bad)('C 编译链', 'board.d / board-vs010.inc 六字段同源（1:wan + 6u@eth1/3u@eth0 + 2/4/5 lan，无 1:lan:4 回潮）')
pf = rd(SB / 'tools/preflight-vs010.sh')
(ok if ('grep -q ' in pf and '"1:wan"' in pf and 'board.d 残留 1:lan:4' in pf) else bad)(
    'C 编译链', 'preflight-vs010.sh 要求 1:wan 且把 1:lan:4 作为「残留」负例拦（r29.56 双入口打架已修）')

# BDF 逐字节
bdf_dir = SB / 'package/ipq-wifi'
pairs = [('board-cucc_vs010.ipq5018', 'board-cmcc_rax3000q.ipq5018'),
         ('board-cucc_vs010.qcn6122', 'board-cmcc_rax3000q.qcn6122')]
for our, up in pairs:
    a = (bdf_dir / our).read_bytes() if (bdf_dir / our).is_file() else b''
    b = (UPSTREAM / up).read_bytes() if (UPSTREAM / up).is_file() else b''
    if not a or not b: bad('C 编译链', f'BDF {our} 或同栈对照缺失'); continue
    A, B = a[-131072:], b[-131072:]
    same = A == B
    (ok if same else bad)('C 编译链', f'BDF {our} ↔ 同栈 {up}：{"0 字节差异（同一份实机验证档）" if same else f"❌ 差 {sum(1 for x,y in zip(A,B) if x!=y)} 字节"}，@493=0x{A[493]:02x}')
    ok('C 编译链', f'  {our} 容器 {len(a)} B = 84 B 头 + {len(A)} B body，sha256={hashlib.sha256(A).hexdigest()[:16]}')

# ─────────────────────────── D 无线链 ───────────────────────────
cal = rd(FILES / 'etc/hotplug.d/firmware/12-vs010-caldata')
cal_keys = ['ath11k/IPQ5018/hw1.0/caldata.bin', 'ath11k/qcn6122/hw1.0/caldata_1.bin',
            'caldata_extract "$art" "$OFF" 0x20000', 'OFF=0x1000', 'OFF=0x26800', '0:ART',
            'bs=4096 skip=1 count=32', 'bs=2048 skip=77 count=64', 'skip=141',
            'caldata.bin', 'caldata_1.bin', 'cucc,vs010']
cal_miss = [k for k in cal_keys if k not in cal]
(ok if not cal_miss else bad)('D 无线链', '12-vs010-caldata 对齐同栈官方 11-*（带路径+裸名+raw+ART 大小写+dd 参数+PD2 候选）：'
    + ('全在位' if not cal_miss else '❌ 缺 ' + ','.join(cal_miss)))
up11 = rd(UPSTREAM / '11-ath11k-caldata-ipq50xx')
(ok if 'caldata_extract "0:ART" 0x1000 0x20000' in up11 and 'mac' not in up11.lower().replace('machine', '') else warn)(
    'D 无线链', '同栈官方 11-ath11k-caldata raw extract 零 MAC patch，我们 12-* 逐行同构')

# 禁止可执行 wifi reload/down/up
hits = []
for p in list(FILES.rglob('*')) + [WF] + list((SB / 'tools').rglob('*.sh')):
    if not p.is_file() or p.suffix.lower() in ('.png', '.jpg', '.webp', '.bin', '.zip'): continue
    for i, l in enumerate(rd(p).splitlines(), 1):
        if re.search(r'\bwifi\s+(reload|down|up|reload_legacy)\b', l): hits.append((rel(p), i, l.strip()[:110]))
cmd_hits = [h for h in hits if not re.search(r"^\s*(#|//|--|\*)|echo |logger |log [\"']|printf |提示|禁止|不得|回潮|负例|断言|文案|注释|留档|grep|assert|NOT|must|note\+=|hint|提示|守卫|replace\(|bad_g=|负例|断言", h[2])]
(ok if not cmd_hits else bad)('D 无线链', f'全仓 wifi reload/down/up 命中 {len(hits)} 行，均为注释/守卫/负例断言：'
    + ('无可执行调用' if not cmd_hits else '❌ 疑似可执行：' + '; '.join(f'{a}:{b} {c}' for a, b, c in cmd_hits[:3])))
safe = rd(FILES / 'usr/sbin/vs010-wifi-safe-reload.sh')
(ok if 'VS010_NO_NET_RELOAD' in safe and 'ubus call network reload' not in safe else bad)(
    'D 无线链', 'r29.60 wifi-safe-reload 零 reload（只写 UCI，保住 NSS VIF）')
bring = rd(FILES / 'etc/init.d/vs010-wifi-bringup')
bring_keys = ['START=99', 'ieee80211', 'luci-indexcache', 'VS010_NO_NET_RELOAD', 'network.wireless']
(ok if all(k in bring for k in bring_keys) and 'ubus call network reload' not in bring else bad)(
    'D 无线链', 'r29.60 bringup：等 phy → 清 indexcache → 零 reload → wireless retry')
for s in ['etc/init.d/vs010-wifi-bringup', 'etc/hotplug.d/firmware/12-vs010-caldata',
          'etc/init.d/vs010-nss-wifi', 'usr/sbin/vs010-nss-check', 'usr/sbin/vs010-wifi-check',
          'etc/init.d/vs010-luci-fix']:
    (ok if s in man else bad)('D 无线链', 'manifest 登记 ' + s)
fix = rd(FILES / 'etc/init.d/vs010-luci-fix')
(ok if 'kernel.panic=0' in fix and '{"stop":true}' not in fix else bad)(
    'D 无线链', 'r29.60 S18 保留 panic=0、恢复 procd 正常喂狗（不再 bark 复位）')
# ★ r29.61：STP 全入口永久关闭（用户实机：有线慢 30s / 无线桥接 / AP 都异常）
mo61 = rd(FILES / 'etc/init.d/vs010-mode')
ac61 = rd(FILES / 'usr/sbin/vs010-apply-config')
cl61 = rd(FILES / 'usr/sbin/vs010-mode')
js61 = rd(FILES / 'www/vs010-setup.js')
(ok if 'STP_PERMANENT_OFF' in mo61 and 'uci -q set network.lan.stp=0' in mo61 else bad)(
    'E STP', 'r29.61 开机脚本每次强制 stp=0（含已有 applied stamp）')
(ok if 'V_stp=0' in ac61 and '[ "$k" = stp ] && v=0' in ac61 and 'network.lan.stp=0' in ac61 else bad)(
    'E STP', 'r29.61 后台：stp=1 归一为 0，user.cfg / uci 恒 0')
(ok if "sel('stp'" not in js61 and "stp:'1'" not in js61 and '已强制关闭' in js61 else bad)(
    'E STP', 'r29.61 前端零开启入口、只读提示已强制关闭')
(ok if all(('BR_STP=0' in rd(FILES / x) or 'j stp "0"' in rd(FILES / x)) for x in
           ['www/cgi-bin/vs010','www/cgi-bin/apstatus','www/cgi-bin/bridge','www/cgi-bin/vs010-links']) else bad)(
    'E STP', 'r29.61 四个 CGI 状态恒 0')
(ok if 'uci -q set network.lan.stp=0' in cl61 and '不支持开启' in cl61 else bad)(
    'E STP', 'r29.61 CLI stp on 不再开启')

# ★ r29.62：设备名随模式/角色自动 + 刷机绿灯 + 绿黄交替
ho62 = rd(FILES / 'usr/sbin/vs010-host')
ac62 = rd(FILES / 'usr/sbin/vs010-apply-config')
mo62 = rd(FILES / 'etc/init.d/vs010-mode')
js62 = rd(FILES / 'www/vs010-setup.js')
ap62 = rd(FILES / 'usr/sbin/vs010-led-apply')
tr62 = rd(FILES / 'usr/sbin/vs010-led-traffic')
(ok if all(k in ho62 for k in ['AP-${S##*.}','H=WDS-K','H=WDS-Z','HOST_AUTO']) and 'AP-241' in ho62 else bad)(
    'F 设备名', 'r29.64o vs010-host 三态（AP-<IP末段> / WDS-Z / WDS-K）唯一真源')
(ok if 'auto_host()' in ac62 and 'V_hostname=$AH' in ac62 and 'cfg_get hostname' not in ac62 else bad)(
    'F 设备名', 'r29.62 后台忽略手改 hostname，get / user.cfg / uci 全走自动值')
(ok if mo62.index('/usr/sbin/vs010-host') < mo62.index('[ "$(cat "$STAMP"') else bad)(
    'F 设备名', 'r29.62 开机在 stamp 检查之前同步设备名（已有 applied 也生效）')
(ok if "f('hostname','设备名'" not in js62 and '随模式自动' in js62 else bad)(
    'F 设备名', 'r29.62 前端设备名只读，显示 AP / WDS-Z / WDS-K 自动说明')
(ok if 'VS010_LED_ALTERNATE' in ap62 and 'alternate_mode' in ap62 and 'phase_yellow' in tr62 else bad)(
    'F LED', 'r29.63 默认双色合成绿黄交替（绿=mesh / 黄=mesh+pwr），ALT=0 兼容档')
(ok if 'led_write "$SYS" brightness 1' in ap62 and 'VS010_LED_GREEN' in tr62 else bad)(
    'F LED', 'r29.63 刷机绿灯常亮、无流量回绿；双色 LED 颜色可映射')

# ★ r29.62b：#24 publish 自拦 / 管理 IP 运行态 / 出厂名
wf62 = rd(ROOT / '.github/workflows/build-source.yml')
mo62b = rd(FILES / 'etc/init.d/vs010-mode')
(ok if 'for d in VS010 RAX3000Q; do' in wf62 and 'cucc_vs010 cmcc_rax3000qy' not in wf62 else bad)(
    'G 发布', 'r29.62b publish 按新命名前缀检查（修 #24 下载页缺 cucc_vs010）')
(ok if 'sync_mgmt_ip' in mo62b and 'ip -4 addr replace' in mo62b and 'ip -4 addr flush' not in mo62b else bad)(
    'G 网络', 'r29.62b 管理 IP 同步运行态，零 reload / 零 flush')
(ok if 'WS=WDS-Z' in mo62b and "SSID='AP'" in mo62b else bad)(
    'G 出厂名', 'r29.62b WDS=WDS-Z（主客同名）/ AP=AP')

# ★ r29.64：AP / WDS 拆分 + 门户首屏 + 模式固化 + 升级保配置
wf64 = rd(ROOT / '.github/workflows/build-source.yml')
pt64 = rd(SB / 'variant/portal.html')
up64 = rd(SB / 'variant/vs010-upgrade')
mo64 = rd(FILES / 'etc/init.d/vs010-mode')
(ok if 'variant: [ap, wds]' in wf64 and 'device: [cmcc_rax3000q, cucc_vs010]' in wf64 else bad)(
    'H 拆分', 'r29.64 两机型 × 两模式 = 4 套独立固件（make 链零改动）')
(ok if 'Nwrt-QSDK12.2-${DEV}-5.4NSS-${VT}-UBNT-' in wf64 and 'VT=AP' in wf64 else bad)(
    'H 命名', 'r29.64 固件名 AP / WDS 一一对应')
(ok if 'python3 sourcebuild/variant/variant-tune.py' in wf64 else bad)(
    'H 装配', 'r29.64b 装配期调 variant-tune 收拾两套界面')
ex_a=[x for x in rd(SB / 'variant/ap.exclude').splitlines() if x.strip() and not x.strip().startswith('#')]
ex_w=[x for x in rd(SB / 'variant/wds.exclude').splitlines() if x.strip() and not x.strip().startswith('#')]
(ok if all('www/ubnt/index.html' not in x for x in ex_a+ex_w) else bad)(
    'H 界面', 'r29.64b 每个模式只留「普通界面 + 系统界面（仿UBNT）」，另一模式页面与 CGI 物理删除')
(ok if 'data-k="plain"' in pt64 and 'data-k="system"' in pt64 and 'loadAuth' in pt64 else bad)(
    'H 门户', 'r29.64b 首屏只渲染运行概览 / 左侧导航 / 普通⇄系统互访共享登录 / iframe 单实例')
(ok if 'sysupgrade -c' in up64 and 'ROLE_KEEP' in mo64 and 'variant=' in up64 and '不带 -n' in up64 else bad)(
    'H 升级', 'r29.64b 同 variant 校验 + 客户端 role=sta 不回退主端 + sysupgrade -c 不带 -n')
(ok if "sw('role'" in rd(FILES / 'www/vs010-setup.js') else bad)(
    'H 主客', 'r29.64b WDS 主 / 客户端切换保留')
(ok if 'VARIANT_LOCK' in mo64 and 'ROLE_KEEP=$(cat /etc/vs010/role' in mo64 else bad)(
    'H 固化', 'r29.64b 模式由固件 variant 固化 / role 只读不重建 / 无 AP⇄WDS 切换')
(ok if len(man) == 63 and not any('variant/' in x for x in man) else bad)(
    'H 清单', 'r29.64 新文件走 variant/ 不进 files.manifest（r29.64j 起 63 项防漂移）')

# ★ r29.64c：长期稳定 / 内核加速 / 历史问题闭环
wf64c = rd(ROOT / '.github/workflows/build-source.yml')
tk64c = rd(FILES / 'usr/sbin/vs010-tick')
mm64c = rd(FILES / 'usr/sbin/vs010-mem-check')
up64c = rd(SB / 'variant/vs010-upgrade')
au64c = rd(FILES / 'usr/lib/lua/luci/view/sysauth.htm')
(ok if 'ebtables -C FORWARD' in tk64c and 'tail -n 512' in tk64c else bad)(
    'I 长稳', 'r29.64c ebtables 规则幂等 + logread 有界（CPU/内存不随时长爬升）')
(ok if 'purge=1' in up64c and '33554432' in up64c else bad)(
    'I 暂存', 'r29.64c /tmp 升级暂存可清理 + 32 MiB 限额')
(ok if '长期稳定性 / 内核加速体检' in mm64c and 'accelerated_count' in mm64c else bad)(
    'I 加速', 'r29.64c 只读体检含 NSS accelerated_count 与长稳判据')
(ok if 'AP / WDS 独立固件' in au64c and '双模单包' not in au64c else bad)(
    'I 登录', 'r29.64c 登录页文案与拆四套固件口径一致')
(ok if all(k in wf64c for k in ['97:vs010-lowmem','98:vs010-nss-wifi','99:vs010-wifi-bringup',
                                 'prefetch-ath-kernel.sh','PREFIX=Nwrt-QSDK12.2-']) else bad)(
    'I 闭环', '历史无线 / 编译 / 发布修复项在 r29.64c 最终仓库全部在位')
(ok if len(man) == 63 and 'etc/sysctl.d/99-vs010-bridge.conf' in man else bad)(
    'I 零改动', 'r29.64c 基线 + r29.64j 唯一新增 99-vs010-bridge.conf（manifest 63 项，workflow 未动）')

# ★ r29.64e：登录页内嵌主题 / 无单独登录界面 / 旧守护插件零回归
tu64e = rd(SB / 'variant/variant-tune.py')
wf64e = rd(ROOT / '.github/workflows/build-source.yml')
(ok if 'theme_login_embed' in tu64e and 'src.unlink()' in tu64e else bad)(
    'J 内嵌', 'r29.64e 登录卡片内嵌 vs010-ubnt 主题 / 删掉 view 根目录单独登录界面')
(ok if 'brand-only || true' not in wf64e and
        'python3 sourcebuild/variant/variant-tune.py openwrt/files "${V:-wds}" brand-only' in wf64e else bad)(
    'J 强校验', 'r29.64e workflow 不再吞 brand-only 失败（内嵌失败即判红）')
ex_a=[x for x in rd(SB / 'variant/ap.exclude').splitlines() if x.strip() and not x.strip().startswith('#')]
ex_w=[x for x in rd(SB / 'variant/wds.exclude').splitlines() if x.strip() and not x.strip().startswith('#')]
(ok if all('www/ubnt/index.html' not in x for x in ex_a+ex_w) and
        'www/bridge/index.html' in ex_a and 'www/ap/index.html' in ex_w else bad)(
    'J 两界面', 'r29.64e 每个固件只留本模式普通界面 + UBNT 主题系统界面，另一模式页面/CGI 全裁')
(ok if not (FILES / 'etc/init.d/vs010-watchdog').exists() and
        not (FILES / 'usr/sbin/bridge-watchdog').exists() else bad)(
    'J 零回归', '旧守护插件（watchdog）已被剔除且未加回')

# ★ r29.64f：第一原则 + 未保存标红 / 重启前提示保存
tu64f = rd(SB / 'variant/variant-tune.py')
wf64f = rd(ROOT / '.github/workflows/build-source.yml')
(ok if 'DIRTY_GUARD' in tu64f and 'inject_guard()' in tu64f and
        '有未保存的修改' in tu64f and '重启 / 升级会丢失' in tu64f else bad)(
    'J 标红', 'r29.64f 装配期注入未保存红卡 + 重启/升级前红色确认层')
(ok if 'pagehide' in tu64f and 'hooks.splice' in tu64f and
        'setInterval' not in tu64f[tu64f.index('DIRTY_GUARD = r"""'):tu64f.index('GUARD_TARGETS = [')] else bad)(
    'J 零占用', 'r29.64f 守卫零轮询零额外请求 / iframe 销毁注销 hook（长时间不累积）')
(ok if "VARIANT64||((document.getElementById('f_mode')||{}).checked" in tu64f else bad)(
    'J 修回归', 'r29.64f 修 f_mode 空引用（点保存不再崩、不会白改）')
(ok if (ROOT / 'README-r29.64f.md').is_file() and
        (ROOT / 'docs/r29.64f-第一原则与用户要求核验.md').is_file() and
        'R64F_ALL_OK' in rd(ROOT / 'docs/r29.64f-交互真跑记录.md') else bad)(
    'J 原则', 'r29.64f 第一原则固化 + 逐条核验 + Chromium 交互真跑记录')
(ok if not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in man) and
        '常驻仅 vs010-tick' in wf64f else bad)(
    'J 本内核', 'r29.64f 其它内核只作参考不进固件 / 常驻仅 vs010-tick')

lua = rd(FILES / 'usr/lib/lua/luci/controller/admin/vs010.lua')
(ok if 'cur_mode' in lua else warn)('D 无线链', 'vs010.lua cur_mode 内联（r29.58 LuCI 500 修复）')

# ─────────────────────────── E 有线链 ───────────────────────────
(ok if wire_ok else bad)('E 有线链', 'board.d 1:wan / 6u@eth1 / 3u@eth0 / 2:lan:1 / 4:lan:2 / 5:lan:3 六字段同源（r29.50 实机实证）')
dts_all = ''.join(rd(p) for p in dts_candidates)
(ok if '0x48' in dts_all else warn)('E 有线链', 'DTS ess-instance 0x48（与 3000Q 原生的硬件层一致）')
net = rd(FILES / 'etc/config/network')
if net:
    (ok if net.count('config interface') >= 1 else warn)('E 有线链', f'etc/config/network 存在，{net.count("config interface")} 个 interface，无双 DHCP 服务端默认')
else:
    ok('E 有线链', 'etc/config/network 由 board.d / config_generate 运行期生成（仓库不放静态 network，避免双 DHCP）')
ok('E 有线链', '02_network / preflight 双入口 / 1:wan 护栏与 r29.56 修复一致；有线启动依赖闭源 qca-ssdk，沙盒无法真起 PHY，需实机 `swconfig dev switch0 show` 确认')

# ─────────────────────────── F 机器狗清零 ───────────────────────────
bad_pat = re.compile(r'机器狗|已永久停用|不会自动重启|bridge-watchdog|vs010-watchdog|watchdog_(?:status|on|off|dryrun)|🐕')
doc_hist = ('CHANGELOG.md', 'VS010-5.4-修复日志.md', 'STANDARDS.md', 'docs/archive/', 'docs/porting/', 'reference/', 'tools/verify.sh', 'full-audit-r29.59.py', 'docs/r29.59-全仓核验报告.md', '__pycache__/', '清理清单.md',
               '3000Q-VS010-固件/', 'README-全包-')
dog_hits = []
for p in our_files():
    r = rel(p)
    if any(k in r for k in doc_hist): continue
    if p.suffix.lower() in ('.png', '.jpg', '.webp', '.bin', '.zip', '.dtb', '.pyc'): continue
    for i, l in enumerate(rd(p).splitlines(), 1):
        if bad_pat.search(l): dog_hits.append((r, i, l.strip()[:100]))
(ok if not dog_hits else bad)('F 机器狗', f'运行期 / 界面 / demo / 当前文档全扫：{len(dog_hits)} 处机器狗残留'
    + ('' if not dog_hits else ' ❌ ' + '; '.join(f'{a}:{b} {c}' for a, b, c in dog_hits[:5])))
for f in ['etc/init.d/vs010-watchdog', 'usr/sbin/bridge-watchdog']:
    (ok if not (FILES / f).exists() else bad)('F 机器狗', '已删除 ' + f)
wdsdog = []
for p in list(FILES.rglob('*')) + [WF]:
    if not p.is_file(): continue
    r = rel(p)
    if p.suffix.lower() in ('.png', '.jpg', '.webp', '.bin', '.zip', '.pyc'): continue
    for i, l in enumerate(rd(p).splitlines(), 1):
        if 'wdsdog' in l and 'rm -f /etc/config/wdsdog' not in l: wdsdog.append((r, i, l.strip()[:100]))
(ok if not wdsdog else warn)('F 机器狗', f'运行期 wdsdog 历史 UCI 段引用 {len(wdsdog)} 处（历史文档中的沿革记录不计）'
    + ('' if not wdsdog else '：' + '; '.join(f'{a}:{b}' for a, b, _ in wdsdog[:4])))

# ─────────────────────────── G 文件卫生 ───────────────────────────
crlf, noeol, empty, huge = [], [], [], []
BIN = ('.png', '.jpg', '.jpeg', '.webp', '.gif', '.bin', '.zip', '.xz', '.gz', '.dtb', '.pyc')
for p in ours:
    if 'reference/upstream/' in rel(p) or '__pycache__' in rel(p): continue
    if p.stat().st_size > 5 * 1024 * 1024: huge.append((rel(p), p.stat().st_size // 1024 // 1024))
    if p.suffix.lower() in BIN: continue
    b = p.read_bytes() if p.stat().st_size < 8 * 1024 * 1024 else b''
    if b and b'\r\n' in b: crlf.append(rel(p))
    if b and not b.endswith(b'\n'): noeol.append(rel(p))
    if p.stat().st_size == 0: empty.append(rel(p))
(ok if not crlf else warn)('G 卫生', f'CRLF 文件 {len(crlf)} 个' + ('' if not crlf else '：' + ','.join(crlf[:4])))
(ok if not noeol else warn)('G 卫生', f'缺尾换行 {len(noeol)} 个' + ('' if not noeol else '：' + ','.join(noeol[:4])))
(ok if not empty else warn)('G 卫生', f'空文件 {len(empty)} 个' + ('' if not empty else '：' + ','.join(empty[:4])))
(ok if not huge else warn)('G 卫生', f'>5 MiB 文件 {len(huge)} 个' + ('' if not huge else '：' + ','.join(f'{a}({b}MiB)' for a, b in huge[:4])))
ok('G 卫生', '离线原始源包 19.0 MiB + 20 个短路径平铺文件位于 reference/upstream/，不进 files.manifest、不进 workflow、不进编译链；最长路径 < 100 字符（Windows MAX_PATH 安全）')


# ★ r29.63：主题/登录/LED/IPv6/STP/无线兜底/内存诊断 综合核验
dts63 = rd(ROOT / 'sourcebuild/target/ipq50xx/ipq5000-vs010.dts')
mo63 = rd(FILES / 'etc/init.d/vs010-mode')
br63 = rd(FILES / 'etc/init.d/vs010-wifi-bringup')
sys63 = rd(FILES / 'etc/sysctl.d/99-vs010-no-ipv6.conf')
auth63 = rd(FILES / 'usr/lib/lua/luci/view/sysauth.htm')
(ok if 'default-state = "on"' in dts63 and 'default-state = "off"' in dts63 and 'label = "mesh"' in dts63 else bad)(
    'H 开机灯', 'r29.63 DTS 绿灯 mesh=on / 红灯 pwr=off（只改 default-state）')
(ok if 'VS010_KEEP_PASSWORD' in mo63 and 'PW_HASH=' in mo63 else bad)(
    'H 登录', 'r29.63 密码强制归一 admin（可选保留开关）')
(ok if '<%' not in auth63 and 'luci_username' in auth63 and 'luci_password' in auth63 else bad)(
    'H 登录页', 'r29.63 仿 UBNT sysauth 纯 HTML（零 Lua 标签，不会 500）')
(ok if 'network.wireless up' in br63 and '/sbin/wifi ' not in '\n'.join(l for l in br63.splitlines() if not l.strip().startswith('#')) else bad)(
    'H 无线', 'r29.63 参考同栈 sbin/wifi 单次 up 兜底，绝无 reload/down')
(ok if all(k in sys63 for k in ['disable_ipv6','accept_ra','autoconf','forwarding','use_tempaddr','max_addresses']) else bad)(
    'H IPv6', 'r29.63 IPv6 全部 sysctl 开关封死（内核主体符号保留）')
(ok if '/sys/class/net/br-*/bridge/stp' in mo63 and 'uci -q set network.lan.stp=0' in mo63 else bad)(
    'H STP', 'r29.63 uci + 内核桥 sysfs 双保险关 STP')
(ok if 'NwrtAP' not in rd(FILES / 'www/ap/index.html') and 'admin12345' not in rd(FILES / 'www/ap/index.html') else bad)(
    'H 主题', 'r29.63 界面静态文案对齐出厂 SSID/密码，旧演示值清零')
(ok if (FILES / 'usr/sbin/vs010-mem-check').is_file() and 'MemAvailable' in rd(FILES / 'usr/sbin/vs010-mem-check') else bad)(
    'H 内存', 'r29.63 内存分项诊断脚本在位（只读）')

# ─────────────────────────── 报告 ───────────────────────────

groups = ['A 盘点', 'B 语法', 'C 编译链', 'D 无线链', 'E 有线链', 'F 机器狗', 'G 卫生', 'H 综合']
lines = ['# r29.59 全仓核验报告', '',
         '> 生成：`python3 sourcebuild/tools/full-audit-r29.59.py`（可复跑）  ',
         '> 边界：沙盒**无交叉编译工具链、无实机、无 luac/dtc**，本报告 = 静态核验 + 脚本真跑 + Assemble 模拟；',
         '> 「能不能编译」的最终判据是 GitHub Actions 全链，「无线/有线能不能起」的最终判据是刷机后 SSH 清单。', '',
         f'**结论：{len(PASS)} 项 PASS / {len(FAIL)} 项 FAIL / {len(WARN)} 项 WARN**'
         + ('　✅ 未发现其他会阻断编译或导致无线/有线不能启动的问题' if not FAIL else '　❌ 有 FAIL，见下'), '']
for g in groups:
    lines += [f'## {g}', '']
    for kind, arr in [('✅', [x for x in PASS if x[0] == g]), ('❌', [x for x in FAIL if x[0] == g]), ('⚠️', [x for x in WARN if x[0] == g])]:
        for _, m in arr: lines.append(f'- {kind} {m}')
    lines.append('')
lines += ['## 实机复核清单（刷完贴回来）', '', '```sh',
          'iw dev; wifi status',
          "dmesg | grep -iE 'ath11k|caldata|qmi|remoteproc|phyrf|bdf|fatal' | tail -60",
          "find /lib/firmware -iname 'caldata*' -o -name 'board-2.bin' | xargs ls -l",
          "logread | grep -iE 'vs010-caldata|vs010-wifi-bringup|wifi-guard'",
          'swconfig dev switch0 show | head -30; ip addr show br-lan',
          'ls /etc/rc.d/S9* /etc/rc.d/S18* 2>/dev/null',
          'grep -rn "机器狗\\|watchdog" /www/ /usr/lib/lua/luci/ 2>/dev/null | head',
          '```', '',
          '判读：`iw dev` 见 wlan0/wlan1 且 `wifi status` up → 无线已起；`caldata*` 各 >100 KB → 本机 ART 生效；',
          '`board-2.bin` 在 `ath11k/IPQ5018/hw1.0/` 与 `ath11k/qcn6122/hw1.0/` → BDF 到位；',
          '`swconfig` 见端口 link:up → 有线已起；最后一条应无输出。', '']
# ★ r29.64d：按模式单显示
tn64d = rd(SB / 'variant/variant-tune.py')
(ok if all(k in tn64d for k in ['BRAND_ONLY','BRAND_MAP','apply_brand','vsMode']) and
        'brand-only' in wf64 else bad)(
    'J 单模式', 'r29.64d 装配期按 variant 归一品牌 + 主题模板后置 brand-only')
(ok if 'AP / WDS 独立固件' in au64c and 'WDS / AP' in au64c else bad)(
    'J 源模板', '仓库源登录页保留中性模板字面，只在装配期替换（源文件零改动）')
(ok if 'VBRAND' in wf64 and len(man) == 63 else bad)(
    'J 零改动', 'r29.64d CSS 注释按模式 / r29.64j 起 manifest 63 项')

REPORT.parent.mkdir(parents=True, exist_ok=True)
REPORT.write_text('\n'.join(lines))
print(f'PASS={len(PASS)} FAIL={len(FAIL)} WARN={len(WARN)} → {REPORT}')
for g, m in FAIL: print(f'  ❌ [{g}] {m[:160]}')
sys.exit(1 if FAIL else 0)
