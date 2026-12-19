#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65cq · 内存口径一致性护栏（只读 / 不联网 / 不改文件；check-all.sh 挂载）

用户诉求：「界面上显示的可用内存和后台里面那个实际可用内存好像不一致，
修改修复一下，去抓取一下」。

根因（抓 upstream 源码实证）：
  · 仿 UBNT 界面 apstatus / bridge / 门户 vs010 取 /proc/meminfo MemAvailable
  · 高级后台是 LuCI 21.02 的 view/status/include/20_memory.js：
      Total Available = mem.available（procd 不上报时退化 free+buffered）
      Used            = mem.total - mem.free（把页缓存全算已用）
    → 同一台机两套口径；再加 MB/MiB 标签、整数/一位/两位小数、采样时刻差，
      「界面可用内存」与「后台实际可用内存」看起来对不上。

修复口径（本护栏锁死）：
  ① 唯一真源 = /proc/meminfo 的 MemAvailable / MemTotal kB 原值
  ② 高级后台由 vs010-luci-fix 开机幂等覆盖 20_memory.js，读 /cgi-bin/vs010
     的 mem_avail_kb / mem_total_kb，Used = Total - Available
  ③ 三套界面与后台统一 MiB 两位小数，界面卡片带 MiB
  ④ 零新增包 / 零新增 files 项 / 零新增常驻 / 编译链零改动
"""
import hashlib
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile

S = pathlib.Path(__file__).resolve().parent.parent          # sourcebuild/
R = S.parent.parent                                         # 仓库根

FILES = {
    'apstatus': S / 'files/www/cgi-bin/apstatus',
    'bridge': S / 'files/www/cgi-bin/bridge',
    'vs010': S / 'files/www/cgi-bin/vs010',
    'luci_fix': S / 'files/etc/init.d/vs010-luci-fix',
    'ap_html': S / 'files/www/ap/index.html',
    'br_html': S / 'files/www/bridge/index.html',
}

MEMINFO_SAMPLE = """MemTotal:         199680 kB
MemFree:           38420 kB
MemAvailable:     112480 kB
Buffers:            8192 kB
Cached:            61200 kB
SReclaimable:      12288 kB
SUnreclaim:         8800 kB
Shmem:              2048 kB
SwapTotal:         93180 kB
SwapFree:          91000 kB
"""


def texts(root):
    s = root / 'vs010-custom/sourcebuild'
    return {k: (s / rel).read_text('utf-8', errors='replace') if (s / rel).is_file() else ''
            for k, rel in {
                'apstatus': 'files/www/cgi-bin/apstatus',
                'bridge': 'files/www/cgi-bin/bridge',
                'vs010': 'files/www/cgi-bin/vs010',
                'luci_fix': 'files/etc/init.d/vs010-luci-fix',
                'ap_html': 'files/www/ap/index.html',
                'br_html': 'files/www/bridge/index.html',
                'check_all': 'tools/check-all.sh',
            }.items()}


def check(root, quiet=False):
    bad = []
    def ck(c, m):
        if not c:
            bad.append(m)

    t = texts(root)
    js = ''
    m = re.search(r"cat > \"\$TMP\" <<'VSMEMJS'\n(.*?)\nVSMEMJS", t['luci_fix'], re.S)
    if m:
        js = m.group(1)

    # ① 三处界面真源
    ck('/^MemAvailable:/' in t['apstatus'] and '/^MemTotal:/' in t['apstatus'],
       'apstatus 丢了 MemAvailable 真源')
    ck('/^MemAvailable:/' in t['bridge'] and '/^MemTotal:/' in t['bridge'],
       'bridge CGI 丢了 MemAvailable 真源')
    ck("awk '/^MemAvailable:/{print $2}'" in t['vs010'],
       '门户 vs010 丢了 MemAvailable kB 原值')
    ck('mem_avail_kb' in t['vs010'] and 'mem_total_kb' in t['vs010'],
       '门户 vs010 未回传 kB 原值（后台无法字节级同源）')

    # ② 后台分片：真源 / 公式 / 注入
    ck(bool(js), 'vs010-luci-fix 缺 20_memory.js 内嵌分片')
    ck("fetch('/cgi-bin/vs010'" in js, '后台分片未回读同源 CGI')
    ck('s.mem_avail_kb' in js and 's.mem_total_kb' in js,
       '后台分片未用 kB 原值')
    ck('(total > avail) ? (total - avail) : 0' in js,
       '后台 Used 不再是 Total - Available')
    ck('mem.free' not in js and 'free+buffered' not in js,
       '后台分片残留 free+buffered 退化口径')
    ck("'MiB" not in js and '%1024.2mB' in js, '后台分片单位格式不是 MiB 两位小数')
    ck('mem_parity' in t['luci_fix'] and '  mem_parity\n}' in t['luci_fix']
       and "start(){ panic_guard; luci_fix; }" in t['luci_fix'],
       'mem_parity 未挂开机 luci_fix 流程')
    ck('DIR=/www/luci-static/resources/view/status/include' in t['luci_fix']
       and 'DST="$DIR/20_memory.js"' in t['luci_fix'],
       '覆盖目标不是 LuCI 状态页内存分片')

    # ③ 单位与精度统一
    ck('%.2f %.2f %.2f' in t['apstatus'] and '%.2f %.2f %.2f' in t['bridge'],
       'apstatus/bridge 未统一两位小数')
    ck('"${M_AVAIL_H} MiB"' in t['apstatus'] and '${M_AVAIL_H} MiB' in t['bridge'],
       'apstatus/bridge 未统一 MiB 标签')
    ck('%.2f",k/1024' in t['vs010'], '门户 MiB 未统一两位小数')
    for k in ['ap_html', 'br_html']:
        ck("sys.mem+' MiB'" in t[k], k + ' 可用内存卡片缺 MiB')

    # ④ 护栏自身必须挂在 check-all.sh
    ck('verify-memory-parity.py' in t['check_all'], 'check-all.sh 未挂内存口径护栏')

    # ⑤ mock 真跑：同一份 /proc/meminfo 下四处数值必须一致
    numbers = {}
    try:
        with tempfile.TemporaryDirectory(prefix='vs010-mem-') as td:
            d = pathlib.Path(td)
            (d / 'meminfo').write_text(MEMINFO_SAMPLE, 'utf-8')
            # 5.4 界面 awk（apstatus / bridge 同一段）
            awkm = re.search(r"MEM_LINE=\$\(awk '\n(.*?)\n  \}' /proc/meminfo", t['apstatus'], re.S)
            ck(bool(awkm), 'apstatus awk 段无法抽取')
            if awkm:
                script = "awk '" + awkm.group(1) + "\n  }' " + str(d / 'meminfo')
                out = subprocess.run(['sh', '-c', script], capture_output=True, text=True, timeout=10)
                ck(out.returncode == 0, '界面 awk 真跑 rc≠0')
                parts = out.stdout.strip().split()
                ck(len(parts) == 9, '界面 awk 真跑字段数≠9')
                if len(parts) == 9:
                    numbers['界面 total_kb'] = int(parts[0])
                    numbers['界面 avail_kb'] = int(parts[1])
                    numbers['界面 used_kb'] = int(parts[2])
                    numbers['界面 total_MiB'] = float(parts[6])
                    numbers['界面 avail_MiB'] = float(parts[7])
            # 门户 kB 原值 + 两位小数
            out2 = subprocess.run(
                ['sh', '-c', "awk '/^MemAvailable:/{print $2}' %s | head -1" % (d / 'meminfo')],
                capture_output=True, text=True, timeout=10)
            numbers['门户 avail_kb'] = int(out2.stdout.strip() or 0)
            numbers['门户 avail_MiB'] = round(numbers['门户 avail_kb'] / 1024, 2)
            out3 = subprocess.run(
                ['sh', '-c', "awk '/^MemTotal:/{print $2}' %s | head -1" % (d / 'meminfo')],
                capture_output=True, text=True, timeout=10)
            numbers['门户 total_kb'] = int(out3.stdout.strip() or 0)
            numbers['门户 total_MiB'] = round(numbers['门户 total_kb'] / 1024, 2)
            # 后台 js 口径（Python 等价模拟）
            numbers['后台 avail_B'] = numbers['门户 avail_kb'] * 1024
            numbers['后台 total_B'] = numbers['门户 total_kb'] * 1024
            numbers['后台 used_B'] = numbers['后台 total_B'] - numbers['后台 avail_B']

            ck(numbers.get('界面 avail_kb') == numbers['门户 avail_kb'],
               '界面 / 门户可用 kB 不一致')
            ck(abs(numbers.get('界面 avail_MiB', -1) - numbers['门户 avail_MiB']) < 0.005,
               '界面 / 门户可用 MiB 不一致')
            ck(numbers.get('界面 used_kb') * 1024 == numbers['后台 used_B'],
               '界面已用 与 后台 Used 字节不一致')
            ck(numbers.get('界面 total_MiB', -1) == numbers['门户 total_MiB'],
               '界面 / 门户总量 MiB 不一致')
    except Exception as e:
        ck(False, 'mock 真跑异常：%s' % e)

    if not quiet:
        print('[MEMORY-PARITY] 同一份 /proc/meminfo 下四处真跑：')
        for k in sorted(numbers):
            print('   %-18s %s' % (k, numbers[k]))
        print('[MEMORY-PARITY] %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    return bad


def negative():
    """负例真跑：三种回灌都必须判红。"""
    cases = []
    with tempfile.TemporaryDirectory(prefix='vs010-mem-neg-') as td:
        root = pathlib.Path(td)
        shutil.copytree(R, root / 'tree', symlinks=True, ignore=shutil.ignore_patterns('__pycache__'))
        base = root / 'tree'
        lf = base / 'vs010-custom/sourcebuild/files/etc/init.d/vs010-luci-fix'
        ap = base / 'vs010-custom/sourcebuild/files/www/cgi-bin/apstatus'
        vs = base / 'vs010-custom/sourcebuild/files/www/cgi-bin/vs010'

        # ① 后台 Used 退回 total-free
        s = lf.read_text('utf-8')
        lf.write_text(s.replace('(total > avail) ? (total - avail) : 0',
                                '(total - Number(s.mem_free_kb || 0) * 1024)'), 'utf-8')
        cases.append(('后台 Used 回灌 total-free', len(check(base, True)) > 0))
        lf.write_text(s, 'utf-8')

        # ② 界面单位回灌 MB
        a = ap.read_text('utf-8')
        ap.write_text(a.replace('${M_AVAIL_H} MiB', '${M_AVAIL_H} MB'), 'utf-8')
        cases.append(('界面单位回灌 MB', len(check(base, True)) > 0))
        ap.write_text(a, 'utf-8')

        # ③ 门户丢 kB 原值
        v = vs.read_text('utf-8')
        vs.write_text(v.replace('"mem_avail_kb":%s,"mem_total_kb":%s,', ''), 'utf-8')
        cases.append(('门户丢 kB 原值', len(check(base, True)) > 0))
        vs.write_text(v, 'utf-8')

        # ④ 摘掉护栏挂载
        ca = base / 'vs010-custom/sourcebuild/tools/check-all.sh'
        c = ca.read_text('utf-8')
        ca.write_text(c.replace('python3 tools/verify-memory-parity.py ||', '#'), 'utf-8')
        cases.append(('摘掉 check-all 挂载', len(check(base, True)) > 0))
    return cases


if __name__ == '__main__':
    bad = check(R)
    for x in bad:
        print('   ❌', x)
    if '--check' in sys.argv or True:
        cases = negative()
        for name, ok in cases:
            print('   %s 负例：%s' % ('✓' if ok else '❌', name))
            if not ok:
                bad.append('负例未拦：' + name)
    print('MEMORY-PARITY: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    sys.exit(1 if bad else 0)
