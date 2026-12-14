#!/usr/bin/env python3
# r29.65aw · N 组护栏：三台各自专用 5.4 DTS/BDF 默认档 + 开机绿灯
# 只读 / 离线 / 不改文件；含一次最小源码树真跑（跑完即删临时目录）。
import pathlib, re, shutil, subprocess, sys, tempfile
S = pathlib.Path(__file__).resolve().parent.parent       # sourcebuild
R = S.parent.parent                                     # 仓库根
BB = R/'vs010-custom/reference/boards'
bad = []
def ck(c, m):
    if not c: bad.append(m)

W = (R/'.github/workflows/vs010-build.yml').read_text(encoding='utf-8')
A = (S/'tools/apply-official-bdf.py').read_text(encoding='utf-8')

# ── N1 默认档：三台专用成为默认，旧断言锚点全部保留 ──
# ★ r29.65az：实机无限重启判负后，默认必须回退 false（稳定优先）
ck("github.event.inputs.vs010_signal_bdf || 'false'" in W, 'N1 默认档没回退到 false')
ck("github.event.inputs.vs010_signal_bdf || 'false'" in W, 'N1 调用 fallback 没同步')
ck("default: 'per-board-5.4'" not in W and "      vs010_signal_bdf:" not in W, 'N1 又把判负档设成了默认')
ck('无限重启' in W, 'N1 发布页缺实机判负说明')
ck(W.count("github.event.inputs.board_bdf || 'ported-3000d-5.4'") == 2, 'N1 旧断言锚点被破')
ck(W.count("default: 'ported-3000d-5.4'") == 1, 'N1 旧默认档被改')
ck("options: ['stable', 'official-3000d', 'official-all', 'ported-3000d-5.4']" in W, 'N1 旧 options 被改')
ck(W.count('        body: |') == 1 and W.count('body_path:') == 0, 'N1 body 结构被破')

# ── N2 注入脚本：三台目标都在，且全部指向 5.4 资产 ──
for k in ["'cmcc_rax3000q-native'", "'cmcc_mr3000d-ci-native'", "'cucc_vs010-hybrid'",
          '5.4-native/mr3000d-hybrid.ipq5018', 'rax3000q/5.4-line/board-cmcc_rax3000q.ipq5018',
          'vs010/5.4-native/vs010-hybrid.ipq5018']:
    ck(k in A, 'N2 注入脚本缺 ' + k)
ck("'per-board-5.4':['cucc_vs010-hybrid','cmcc_rax3000q-native','cmcc_mr3000d-ci-native']" in A,
   'N2 per-board-5.4 未含三台')
ck('5.4-line-ported' not in A, 'N2 注入脚本仍引用 6.x 移植档')
ck(not (BB/'vs010/5.4-line-ported').exists(), 'N2 6.x 移植目录未删净')

# ── N3 三台 BDF：互不相同 / @493 全合法 / 全部 131156 B ──
V2 = (BB/'vs010/5.4-native/vs010-hybrid.ipq5018').read_bytes()
V5 = (BB/'vs010/5.4-native/vs010-hybrid.qcn6122').read_bytes()
Q2 = (BB/'rax3000q/5.4-line/board-cmcc_rax3000q.ipq5018').read_bytes()
Q5 = (BB/'rax3000q/5.4-line/board-cmcc_rax3000q.qcn6122').read_bytes()
D2 = (BB/'mr3000d-ci/5.4-native/mr3000d-hybrid.ipq5018').read_bytes()
D5 = (BB/'mr3000d-ci/5.4-native/mr3000d-hybrid.qcn6122').read_bytes()
for lab, a, b in [('2.4G', V2, Q2), ('2.4G', V2, D2), ('2.4G', Q2, D2),
                  ('5G', V5, Q5), ('5G', V5, D5), ('5G', Q5, D5)]:
    ck(a[-131072:] != b[-131072:], 'N3 三台 %s 功率表段未互异' % lab)
for lab, b, legal in [('VS010 2.4G', V2, 5), ('VS010 5G', V5, 3),
                      ('3000Q 2.4G', Q2, 5), ('3000Q 5G', Q5, 3),
                      ('3000D 2.4G', D2, 5), ('3000D 5G', D5, 3)]:
    ck(len(b) == 131156 and b[:16] == b'QCA-ATH11K-BOARD' and b[84+493] == legal,
       'N3 %s 头/长度/@493 不合法' % lab)

# ── N4 真跑：默认档把 6 份全落位到各自专属 5.4 源 ──
T = pathlib.Path(tempfile.mkdtemp(prefix='awN_'))
FW = T/'package/firmware/ipq-wifi'
FW.mkdir(parents=True)
NAMES = ['board-cucc_vs010.ipq5018', 'board-cucc_vs010.qcn6122',
         'board-cmcc_rax3000q.ipq5018', 'board-cmcc_rax3000q.qcn6122',
         'board-cmcc_mr3000d-ci.ipq5018', 'board-cmcc_mr3000d-ci.qcn6122']
for i, n in enumerate(NAMES):
    (FW/n).write_bytes(b'QCA-ATH11K-BOARD' + bytes([i+21])*131139)
(FW/'Makefile').write_text('\tcmcc_rax3000q \\\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')
mk = T/'m.txt'
r = subprocess.run([sys.executable, str(S/'tools/apply-official-bdf.py'), str(T),
                    '--mode', 'per-board-5.4', '--boards', str(BB), '--marker', str(mk)],
                   capture_output=True, text=True)
ck(r.returncode == 0, 'N4 默认档真跑 rc=%d' % r.returncode)
ck(mk.is_file() and mk.read_text().strip() == 'per-board-5.4', 'N4 档位 marker 不对')
EXPECT = {'board-cucc_vs010.ipq5018': V2, 'board-cucc_vs010.qcn6122': V5,
          'board-cmcc_rax3000q.ipq5018': Q2, 'board-cmcc_rax3000q.qcn6122': Q5,
          'board-cmcc_mr3000d-ci.ipq5018': D2, 'board-cmcc_mr3000d-ci.qcn6122': D5}
for n, e in EXPECT.items():
    ck((FW/n).read_bytes() == e, 'N4 ' + n + ' 未落位到本机专属 5.4 源')
shutil.rmtree(T, ignore_errors=True)

# ── N6 r29.65az：默认 false 真跑 → VS010 / RAX3000Q 的 BDF 一个字节都不动 ──
T6 = pathlib.Path(tempfile.mkdtemp(prefix='azN6_'))
FW6 = T6/'package/firmware/ipq-wifi'; FW6.mkdir(parents=True)
for i,n in enumerate(NAMES):
    (FW6/n).write_bytes(b'QCA-ATH11K-BOARD' + bytes([i+21])*131139)
(FW6/'Makefile').write_text('\tcmcc_rax3000q \\\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')
mk6 = T6/'m.txt'
r6 = subprocess.run([sys.executable, str(S/'tools/apply-official-bdf.py'), str(T6),
                     '--mode','ported-3000d-5.4','--boards',str(BB),
                     '--marker',str(mk6),'--signal-boost','false'],
                    capture_output=True, text=True)
ck(r6.returncode == 0, 'N6 默认 false 真跑 rc=%d'%r6.returncode)
ck(mk6.is_file() and mk6.read_text().strip()=='ported-3000d-5.4', 'N6 档位 marker 不对')
for n in NAMES[:4]:   # VS010 / RAX3000Q 四份保持源码树原档
    ck((FW6/n).read_bytes() == b'QCA-ATH11K-BOARD'+bytes([NAMES.index(n)+21])*131139,
       'N6 默认 false 却改了 '+n)
print('  N6 默认 false：VS010 / RAX3000Q 四份 BDF 零落位 ✅')
shutil.rmtree(T6, ignore_errors=True)

# ── N5 开机绿：四份 DTS 静态 + 三台真跑脚本 + 运行期诊断 ──
for f, g, red in [('ipq5000-vs010.dts', 'led_mesh', 'led_pwr'),
                  ('ipq5000-mr3000d-ci.dts', 'led_mesh', 'led_pwr'),
                  ('ipq5000-mr3000d-ci-oem.dts', 'led_mesh', 'led_pwr'),
                  ('ipq5000-rax3000q.dts', 'led_status_green', 'led_status_red')]:
    t = (S/'target/ipq50xx'/f).read_text(encoding='utf-8')
    ck('led-boot = &'+g+';' in t and 'led-running = &'+g+';' in t, f+' boot/running 未指绿')
    m = re.search(g+r':\s*'+g+r'\s*\{(.*?)\n\s*\};', t, re.S)
    m2 = re.search(red+r':\s*'+red+r'\s*\{(.*?)\n\s*\};', t, re.S)
    ck(bool(m) and 'default-state = "on"' in m.group(1), f+' 绿灯未 on')
    ck(bool(m2) and 'default-state = "off"' in m2.group(1), f+' 红灯未 off')
    print('  %-36s 开机绿 DTS ✅' % f)
LR = (S/'tools/verify-led-runtime.py').read_text(encoding='utf-8')
for k in ["run_case('mesh','pwr','VS010')", "run_case('mesh','pwr','MR3000D-CI')",
          "run_case('yellow:system','blue:system','RAX3000Q')", '开机绿 DTS']:
    ck(k in LR, 'N5 LED 真跑缺 ' + k)
ck('开机绿灯只读核验' in (S/'tools/vs010-bdf-check').read_text(encoding='utf-8'), 'N5 运行期诊断缺')
ck('| **N1**' in (R/'VS010-5.4-r29.65aw-配置设置界面清单.md').read_text(encoding='utf-8'), 'N 组清单缺')

print('N-GUARANTEE: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
for x in bad: print('  🔴 ' + x)
sys.exit(1 if bad else 0)
