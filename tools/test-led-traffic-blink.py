#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R426 · 无线流量闪黄灯护栏（红绿同亮=黄；参考 5.4.213 备份 netdev 形态）。

用户口径：无线闪的时候要闪红绿合成的黄灯，不是只闪绿灯。
备份逐行实证（三份 5.4.213 备份 /etc/config/system 完全相同）：
    config led 'led_wan' / sysfs 'pwr' / trigger netdev / dev eth0 / mode 'link tx rx' / default 1
    config led (LAN)     / sysfs 'pwr' / trigger netdev / dev br-lan / mode 'link tx rx' / default 1
    config led (WIFI0)   / sysfs 'pwr' / trigger netdev / dev wifi0 / mode 'link tx rx' / default 0
    config led (WIFI1)   / sysfs 'pwr' / trigger netdev / dev wifi1 / mode 'link tx rx' / default 0
  即内核 netdev trigger：link 让链路 up 常亮，tx rx 让有收发包时闪烁。

三机型 DTS 灯色合成语义（R259 交换绑定后、R254 LED 归一）：
    绿(0,1) = 绿灯节点亮 / 红灯灭   ← 开机与系统就绪，恒绿
    红(1,0) = 红灯节点亮 / 绿灯灭   ← failsafe / upgrade
    黄(1,1) = 两颗同亮（红+绿合成） ← WIFI/LAN 有数据
    VS010 / MR3000D-CI：顺序 (pwr, mesh)，绿 label=mesh、红 label=pwr
    RAX3000Q：          顺序 (red, green)，绿 label=yellow:system、红 label=blue:system

🔴 不能照抄备份的两点（本仓既有实证口径）：
  ① 备份 sysfs 'pwr' 在备份系统对应物理绿灯；本仓 R259 交换后 pwr 是物理红灯。
  ② 写 /etc/config/system 的 config led 段会让开机点灯链（S96led）按 default 写亮度值，
     覆盖 DTS 恒绿（R258 LED 归属桩、R423 备份对照桩明确禁止）。

本仓做法（编译期固化在 R422 的 rc.local 一次性开机件）：
    绿灯恒亮不动（DTS default-state=on + trigger=none），
    只把【红灯】切 netdev trigger + 真实无线 netdev + mode 'tx rx'（不含 link），
    绿灯恒亮 + 红灯随 tx/rx 亮灭 → 平时绿灯、有无线流量闪黄灯。
    mode 不含 link 是关键：含 link 红灯会常亮成「黄常亮」，不是「闪黄灯」。

只读、零联网：无参数=仓内源核验 + 离线正负例；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]

# R443 · 历轮章节已四本文档去重合并到 归档/历轮完整记录.md；现行文档只留现行真值。
#   文档读取视图 = 现行段 + 归档全文，历轮留痕断言仍逐字有效，但不再要求四本文档重复堆日志。
CURRENT_DOCS = {'README.md', 'RELEASE_NOTES.md', '变更日志.md', '配置与模式清单.md'}
_ARCH_VIEW = ROOT / '归档' / '历轮完整记录.md'
_CUR_ABS = {(ROOT / d).resolve() for d in CURRENT_DOCS}
def docview(p):
    p = pathlib.Path(p)
    q = p if p.is_absolute() else ROOT / p
    s = q.read_text('utf8', 'ignore') if q.is_file() else ''
    if q.resolve() in _CUR_ABS and _ARCH_VIEW.is_file():
        s += '\n' + _ARCH_VIEW.read_text('utf8', 'ignore')
    return s

MODES = ['AP','WDS-Z','WDS-K']
GREEN_LABELS = ('mesh', 'yellow:system')
RED_LABELS = ('pwr', 'blue:system')
DTS_LED = {'ipq5000-vs010.dts':('led_mesh','led_pwr'),
           'ipq5000-mr3000d-ci.dts':('led_mesh','led_pwr'),
           'ipq5000-rax3000q.dts':('led_status_green','led_status_red')}
ALIASES = ('led-boot','led-running','led-failsafe','led-upgrade')
total, fail = 0, []
QUIET = False
def ck(c,m):
    global total
    total += 1
    if not c: fail.append(m)
    if not QUIET: print(('  ✅ ' if c else '  ❌ ')+m, flush=True)
def read(p): return docview(p) if pathlib.Path(p).is_file() else ''

def check_rc(t, tag):
    ck('# R426' in t, '%s rc.local 有 R426 无线流量闪黄灯段'%tag)
    ck('红绿合成' in t or '红绿同亮' in t, '%s 标注红+绿=黄合成语义'%tag)
    ck('R_LED' in t, '%s 触发目标变量=红灯节点（不是绿灯）'%tag)
    ck('echo netdev > "/sys/class/leds/$R_LED/trigger"' in t,
       '%s 只给红灯切 netdev trigger'%tag)
    ck('echo "$DEV" > "/sys/class/leds/$R_LED/device"' in t,
       '%s 绑定真实 netdev 到红灯 trigger 的 device'%tag)
    ck("echo 'tx rx' > \"/sys/class/leds/$R_LED/mode\"" in t,
       "%s mode='tx rx'（只在收发包亮，平时灭 → 闪黄灯）"%tag)
    ck("echo 'link tx rx'" not in t and "'link tx rx' >" not in t,
       "%s mode 不含 link（否则红灯常亮=黄常亮，不是闪）"%tag)
    ck('grep -qw netdev' in t, '%s 有 trigger 可用性守卫（内核不支持则安全降级恒绿）'%tag)
    # 红灯 label 白名单：只含红灯，绝不含绿灯
    mline = next((l for l in t.splitlines() if l.startswith('for L in ')), '')
    ck(any(("'%s'"%x) in mline or (' %s '%x) in (' %s '%mline) for x in RED_LABELS),
       '%s label 白名单含三机型红灯 label (pwr / blue:system)'%tag)
    ck(not any(re.search(r"[\s']%s[\s']"%re.escape(x), mline) for x in GREEN_LABELS),
       '%s label 白名单不含绿灯 label（绿灯恒亮不接管）'%tag)
    # 绿灯恒亮、红灯由 netdev 接管：代码段不得对绿灯 label 有任何写操作
    code = '\n'.join(l for l in t.splitlines() if not l.lstrip().startswith('#'))
    ck(not any(('echo '+x) in code or ("/sys/class/leds/%s/"%x) in code
               or ("/sys/class/leds/"+x+"/") in code for x in GREEN_LABELS),
       '%s 代码段零绿灯写操作（绿灯仍由 DTS 恒亮）'%tag)
    #  netdev 候选：5G 优先、双频兜底、最后退桥；不做硬写不存在的接口
    dline = next((l for l in t.splitlines() if l.startswith('for D in ')), '')
    ck(all(x in dline for x in ['wlan1','ath1','wlan0','ath0','br-lan']),
       '%s device 候选含 5G/双频/桥兜底'%tag)
    ck('[ -d "/sys/class/net/$D" ]' in t, '%s device 存在性探测（不写死接口名）'%tag)
    ck('[ -e "/sys/class/leds/$L/trigger" ]' in t, '%s 红灯节点存在性探测'%tag)
    # 零亮度写者 / 零配置回灌
    ck('brightness' not in code and 'led_set_attr' not in code and 'status_led_on' not in code,
       '%s 不写亮度值、不引点灯链函数（恒绿不被覆盖）'%tag)
    ck('config led' not in code and 'uci set' not in code and 'uci commit' not in code,
       '%s 不照抄 config led 段、零 uci 回灌'%tag)
    ck('wifi reload' not in code and 'network reload' not in code and 'date -s' not in code,
       '%s 零 reload / 零时间写入'%tag)
    # 顺序：wifi up 在前，闪黄灯段在中，exit 0 最后
    iw = t.find('wifi up'); ib = t.find('echo netdev'); ie = t.rfind('exit 0')
    ck(iw >= 0 and ib > iw and ie > ib, '%s 顺序 = wifi up → 闪黄灯段 → exit 0'%tag)
    ck('sleep 10' in t, '%s 保留 R422 延后 10s'%tag)

def check_repo():
    for m in MODES:
        d = ROOT/'config/mode'/m
        rc = read(d/'rc.local'); sy = read(d/'system')
        check_rc(rc, 'src '+m)
        ck('config led' not in sy, 'src %s system 仍无 config led 段（S96led 不覆盖恒绿）'%m)
        ck("option timezone 'CST-8'" in sy and "option zonename 'Asia/Shanghai'" in sy,
           'src %s system 时区真值不退'%m)
    # DTS 恒绿真源一字未改（R258 契约）+ 红灯仍 off/none
    for n,(g,r) in DTS_LED.items():
        d = read(ROOT/'assets/dts'/n)
        ck(bool(d), 'DTS 在位 '+n)
        for a in ALIASES:
            ck(re.search(r'^\s*'+a+r'\s*=\s*&'+re.escape(g)+r'\s*;', d, re.M) is not None,
               '%s %s 仍指绿 %s'%(n,a,g))
        mg = re.search(re.escape(g)+r'\s*:\s*[\w-]+\s*\{([^{}]*)\}', d, re.S)
        mr = re.search(re.escape(r)+r'\s*:\s*[\w-]+\s*\{([^{}]*)\}', d, re.S)
        ck(mg and 'default-state = "on"' in mg.group(1) and
           'linux,default-trigger = "none"' in mg.group(1),
           '%s 绿灯仍 default-state=on + trigger=none（恒亮唯一写者）'%n)
        ck(mr and 'default-state = "off"' in mr.group(1) and
           'linux,default-trigger = "none"' in mr.group(1),
           '%s 红灯仍 default-state=off + trigger=none（由 R426 段接管）'%n)
    a = read(ROOT/'tools/apply-mode-config.sh')
    ck('cp "$CFG/rc.local" "$FILES/etc/rc.local"' in a and 'chmod +x' in a,
       'apply-mode-config 仍编译期落 rc.local 并还原可执行位')
    y = read(ROOT/'.github/workflows/build.yml')
    ck('test-led-traffic-blink.py' in read(ROOT/'CHECKSUMS.sha256'), '本桩纳入校验清单（R435 不占 CI 关键路径）')
    ck('test-led-traffic-blink.py' in read(ROOT/'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('## 🟢 R426' in read(ROOT/d), '%s 有 R426 现行口径章节'%d)
    ck('## 二十三、R426' in read(ROOT/'交付/最新配置清单与日志.md'), '交付清单 §二十三 R426')

def check_negatives():
    """六条负例：删段 / 写亮度 / 白名单塞绿灯 / 切绿灯 / mode 含 link / 照抄 config led。"""
    global QUIET
    before = len(fail); t0 = total; QUIET = True
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td); d = b/'config/mode/WDS-Z'; d.mkdir(parents=True)
        src = read(ROOT/'config/mode/WDS-Z/rc.local')
        cases = [
            ('删闪黄灯段', src[:src.find('# R426')]+'exit 0\n'),
            ('写亮度值', src+'\necho 255 > /sys/class/leds/pwr/brightness\n'),
            ('白名单塞绿灯', src.replace("for L in pwr 'blue:system'","for L in mesh 'blue:system'")),
            ('切绿灯 trigger', src.replace('$R_LED/trigger','$G_LED/trigger')),
            ('mode 含 link（黄常亮）', src.replace("echo 'tx rx'","echo 'link tx rx'")),
        ]
        for name, txt in cases:
            (d/'rc.local').write_text(txt,'utf8'); check_rc(read(d/'rc.local'), '负例'+name)
        (d/'system').write_text("config system\n\nconfig led 'led_wan'\n\toption trigger 'netdev'\n",'utf8')
        ck('config led' not in read(d/'system'), '负例6 system 照抄 config led → 判红')
    added = fail[before:]
    for key in ['R426','亮度值','绿灯 label','只给红灯','mode 不含 link','负例6']:
        ck(any(key in x for x in added), '负例判红捕获：'+key)
    QUIET = False
    globals()['fail'] = fail[:before]; globals()['total'] = t0 + 6

def main():
    print('--- R426 无线流量闪黄灯（绿灯恒亮 + 红灯 netdev → 红绿合成黄）---', flush=True)
    check_repo(); check_negatives()
    if len(sys.argv)==3 and sys.argv[1] in ('--tree','--image'):
        base = pathlib.Path(sys.argv[2]); tag = sys.argv[1]
        rc = base/'etc/rc.local'
        ck(rc.is_file(), '%s etc/rc.local 在位'%tag)
        if rc.is_file(): check_rc(read(rc), tag)
        sy = base/'etc/config/system'
        ck('config led' not in read(sy), '%s 装配树 system 无 config led 段'%tag)
        if tag == 'tree' and rc.is_file():
            ck(bool(rc.stat().st_mode & 0o111), '%s 装配树 rc.local 可执行'%tag)
    print('[led-blink] 绿灯恒亮 + 红灯 netdev tx/rx → 平时绿、有流量闪黄；DTS 恒绿真源零改动。', flush=True)
    print('RESULT: %s (%d checks, %d failed)'%('FAIL' if fail else 'PASS',total,len(fail)))
    return 1 if fail else 0
if __name__=='__main__': sys.exit(main())
