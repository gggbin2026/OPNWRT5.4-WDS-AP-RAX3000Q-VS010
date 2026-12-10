#!/usr/bin/env python3
# R78.13 · 注入唯一性回归（对照 5.4 老仓「配置注入两次 → 多个 br-lan」）
#
#   python3 scripts/verify-inject-once.py   →   RESULT: PASS (N checks)
#
# 只查四件事，不碰编译期配置：
#   ① manifest 全覆盖（有没有漏注入）
#   ② 全仓禁止追加式写 UCI / 追加式生成配置（有没有重复注入）
#   ③ 出厂 network 里 br-lan 定义唯一（有没有多个桥）
#   ④ 按真实顺序模拟 4 组合注入，验证每个路径最终只有 1 份、且内容符合 profile
# 另附界面精简与 bridge-netfix 幂等性检查。
import pathlib, re, shutil, sys, tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
F = []
N = [0]
def ck(name, cond, detail=''):
    N[0] += 1
    if cond:
        print('  PASS ', name)
    else:
        print('  FAIL ', name, '|', str(detail)[:240].replace('\n', ' '))
        F.append(name)

# ── ① manifest 全覆盖 ────────────────────────────────────────────
man = [l.strip() for l in (ROOT/'files.manifest').read_text().splitlines()
       if l.strip() and not l.strip().startswith('#')]
actual = [p.relative_to(ROOT/'files').as_posix()
          for p in (ROOT/'files').rglob('*') if p.is_file()]
ck('manifest 有但 files/ 缺（会拷空）', not (set(man)-set(actual)), sorted(set(man)-set(actual)))
ck('files/ 有但 manifest 未登记（★漏注入）', not (set(actual)-set(man)), sorted(set(actual)-set(man)))
ck('manifest 无重复条目', len(man)==len(set(man)), len(man)-len(set(man)))

# ── ② 禁止追加式写配置 ───────────────────────────────────────────
bad_append = []
for p in (ROOT/'files').rglob('*'):
    if not p.is_file(): continue
    for i, l in enumerate(p.read_text(errors='ignore').splitlines(), 1):
        if re.search(r'>>\s*/etc/config/|cat\s+.*>>.*config|uci\s+add\s+network\.', l):
            bad_append.append(f'{p.relative_to(ROOT)}:{i}')
ck('无追加式写 UCI / 无 uci add network（防重复段）', not bad_append, bad_append[:4])
inj = (ROOT/'scripts/ci/inject-rootfs.sh').read_text()
ck('注入脚本只用 install / cp -a / printf >（覆盖，不是 >>）',
   '>> "$GITHUB_STEP_SUMMARY"' in inj and not re.search(r'>>\s*openwrt/files/etc/config', inj))
# R79：兼容老仓（files.$P）与新仓 nwrt/ 命名空间（nwrt/files.$P）两种布局
_ppos = inj.find('cp -a "nwrt/files.$P/."'); _dpos = inj.find('cp -a "nwrt/files.$D/."')
if _ppos < 0:
    _ppos = inj.find('cp -a "files.$P/."'); _dpos = inj.find('cp -a "files.$D/."')
ck('注入脚本按 用途 → 机型 顺序覆盖且顺序固定（R79 双布局兼容）',
   0 <= _ppos < _dpos, (_ppos, _dpos))

# ── ③ 出厂 network 段唯一 ────────────────────────────────────────
for f in ['files/etc/config/network', 'files.ap/etc/config/network']:
    s = (ROOT/f).read_text()
    dev = len(re.findall(r"^\s*config device\b", s, re.M))
    lan = len(re.findall(r"^\s*config interface 'lan'", s, re.M))
    br  = len(re.findall(r"^\s*option name 'br-lan'", s, re.M))
    ck(f'{f}：device/lan/br-lan 各恰好 1 个', (dev, lan, br)==(1,1,1), (dev,lan,br))
bn = (ROOT/'files/etc/init.d/bridge-netfix').read_text()
ck('bridge-netfix 首行仍是合法 shebang', bn.splitlines()[0]=='#!/bin/sh /etc/rc.common')
ck('bridge-netfix 有旧 overlay 段唯一化（DUPSEC）', 'DUPSEC=' in bn and "uci -q delete \"network.$s\"" in bn)
ck('bridge-netfix 端口枚举单循环 + SEEN 显式去重',
   'SEEN=' in bn and bn.count('uci add_list network.br_lan.ports')==1)

# ── ④ 6 组合真实顺序模拟（3 机型 × 2 用途） ─────────────────────────────────────────
# 与 inject-rootfs.sh 一致：manifest 逐文件 → files.$P → files.$D → 编译期 printf
_KEEP = []   # 保持 TemporaryDirectory 引用到脚本结束，避免提前清理
def simulate(profile, device):
    td = tempfile.TemporaryDirectory(prefix='nwrt-inj-')
    _KEEP.append(td)
    out = pathlib.Path(td.name)
    for rel in man:
        src = ROOT/'files'/rel
        dst = out/rel
        dst.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(src, dst)
    for d in (f'files.{profile}', f'files.{device}'):
        src = ROOT/d
        if not src.is_dir(): continue
        for p in src.rglob('*'):
            if p.is_file():
                dst = out/p.relative_to(src)
                dst.parent.mkdir(parents=True, exist_ok=True)
                shutil.copyfile(p, dst)
    (out/'etc/nwrt/profile').write_text(profile+'\n')
    (out/'etc/nwrt/cfg-rev').write_text('3\n')
    return out

for prof in ('wds','ap'):
    for dev in ('vs010','rax3000q','mr3000d-ci'):
        tag=f'{dev}/{prof}'
        tree = simulate(prof, dev)
        net = tree/'etc/config/network'
        s = net.read_text()
        ck(f'{tag}: etc/config/network 最终只有 1 份',
           net.is_file() and len(list((tree/'etc/config').glob('network*')))==1)
        ck(f'{tag}: br-lan 定义唯一', s.count("option name 'br-lan'")==1
           and len(re.findall(r"^\s*config device\b",s,re.M))==1)
        ck(f'{tag}: {"static" if prof=="wds" else "dhcp"} 与 profile 一致',
           ("option proto 'static'" in s) if prof=='wds' else ("option proto 'dhcp'" in s))
        cfg = (tree/'etc/nwrt/user.cfg').read_text()
        ck(f'{tag}: user.cfg lan_proto 与 profile 一致',
           ('lan_proto=static' in cfg) if prof=='wds' else ('lan_proto=dhcp' in cfg))
        sysc = (tree/'etc/config/system').read_text()
        ck(f'{tag}: 机型覆盖未丢 zonename / log_size',
           "zonename 'Asia/Shanghai'" in sysc and "log_size '64'" in sysc)
        htm = (tree/'usr/lib/lua/luci/view/admin_nwrt/setup.htm').read_text()
        other = 'AP 接入点' if prof=='wds' else 'WDS 网桥'
        ck(f'{tag}: 界面不含另一模式文案', f'常用设置 · {other}固件' not in htm)
        ck(f'{tag}: 只读工具区已删', '只读工具</div>' not in htm and 'data-act="rf"' not in htm)
        ck(f'{tag}: nwOut 仍在（保存回执不空指针）', 'id="nwOut"' in htm)
        ck(f'{tag}: 流量卡 MB/s 仍在', 'data-nwrt-traffic' in htm)

# ── ⑤ 运行状态页精简 ─────────────────────────────────────────────
st = (ROOT/'files/usr/lib/lua/luci/view/admin_nwrt/status.htm').read_text()
ck('运行状态页删掉射频 phy / 接口 / LED / rc.d 自启四行',
   all(k not in st for k in ['{"射频 phy"','{"接口"','{"LED"','{"rc.d 自启"']))
ck('运行状态页保留 MemAvailable / NSS 固件 / 流量卡',
   '{"MemAvailable"' in st and '{"NSS 固件"' in st and 'data-nwrt-traffic' in st)

print()
if F:
    print(f'RESULT: FAIL ({len(F)}/{N[0]} 项): '+', '.join(F[:5])); sys.exit(1)
print(f'RESULT: PASS ({N[0]} checks) — 注入唯一性 + 界面精简全部通过')
sys.exit(0)
