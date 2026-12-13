#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65cj / r29.65ck · 信号候选档 A/B 接入护栏（只读 / 不联网 / 不改文件；check-all.sh 挂载）

r29.65cj：r29.65ch 重新研究出的 8 份整份 100% 自洽 VS010 板级 BDF 做成编译期可选档。
r29.65ck：补齐 MR3000D-CI 单独档（不共用 3000Q 文件修无线），2 份 3000D 本机 ART 功率表档。
两路都默认 false，产物逐字节不变。

护栏守：
  ① 两个输入存在、默认 false、choice 齐、fallback 稳定
  ② step 17 内调用顺序：oem54 < candidate(VS010) < mr3000d < MODE_TXT（marker 能被 bdf_mode 读到）
  ③ 两路脚本存在且 false 档零动作（mock 真跑）；8+2 份候选档 sha 与各自 MANIFEST 逐份一致
  ④ 续行符后不跟注释（与 verify-workflow-continuation.py 同口径，防 #33 exit 127）
  ⑤ 负例真跑：默认漂移 / 删调用 / boards 指错 / 候选 sha 被改 / 3000D 默认漂移 / 删 3000D 调用
"""
import hashlib, json, pathlib, re, shutil, struct, subprocess, sys, tempfile

R = pathlib.Path(__file__).resolve().parents[3]
S = R / 'vs010-custom/sourcebuild'
WF = R / '.github/workflows/vs010-build.yml'
TOOL = S / 'tools/apply-candidate-bdf.py'
DTOOL = S / 'tools/apply-mr3000d-bdf.py'
ASSET = R / 'vs010-custom/reference/boards/vs010/candidates-r29.65ch'
DASSET = R / 'vs010-custom/reference/boards/mr3000d-ci/candidates-r29.65ck'
STEP = '- name: Load custom configuration + DIY part 2'


def xor16(d):
    x = 0
    for i in range(0, len(d) - 1, 2): x ^= struct.unpack_from('<H', d, i)[0]
    return x


def bad_of(wf_text, asset, dasset, tool_text, dtool_text):
    bad = []
    def ck(c, m):
        if not c: bad.append(m)

    # ① 输入
    for key, opts in [('vs010_candidate_bdf', ['mtd19-clamp', 'mtd19-native', 'rootfs-clamp', 'rootfs-native']),
                      ('mr3000d_signal_bdf', ['native-5.4'])]:
        ck(key + ':' in wf_text, 'workflow 缺 ' + key + ' 输入')
        i = wf_text.find(key + ':')
        # 只取本输入块（到下一个 6 空格缩进的输入名为止），避免把邻块的 default 误当本块
        nxt = re.search(r'\n      [a-z_0-9]+:', wf_text[i + len(key) + 1:]) if i >= 0 else None
        end = i + len(key) + 1 + nxt.start() if nxt else (i + 1200 if i >= 0 else 0)
        seg = wf_text[i:end] if i >= 0 else ''
        ck("default: 'false'" in seg, key + ' 默认不是 false（产物会漂移）')
        for opt in opts: ck("'" + opt + "'" in seg, key + ' 缺档位 ' + opt)
    ck(wf_text.count("|| 'false'") >= 2, '缺稳定 fallback')

    # ② step 17 顺序
    ck(STEP in wf_text, 'step 17 缺')
    j = wf_text.find(STEP)
    k = wf_text.find('- name:', j + len(STEP))
    b = wf_text[j:k if k > 0 else len(wf_text)]
    ck('apply-candidate-bdf.py' in b, 'step 17 缺 VS010 候选档调用')
    ck('candidates-r29.65ch' in b, 'VS010 boards 路径不对')
    ck('apply-mr3000d-bdf.py' in b, 'step 17 缺 3000D 单独档调用')
    ck('candidates-r29.65ck' in b, '3000D boards 路径不对')
    o, c, d, m = (b.find('apply-vs010-oem54-bdf.py'), b.find('apply-candidate-bdf.py'),
                  b.find('apply-mr3000d-bdf.py'), b.find('MODE_TXT='))
    ck(o >= 0 and c > o and d > c and m > d,
       '调用顺序错：应 oem54 < VS010候选 < 3000D < MODE_TXT')
    lines = b.splitlines()
    for n, l in enumerate(lines):
        if l.rstrip().endswith('\\') and n + 1 < len(lines) and lines[n + 1].strip().startswith('#'):
            bad.append('续行符后紧跟注释（exit 127 风险）第 %d 行' % (n + 1))

    # ③ 脚本 / 资产
    ck(TOOL.is_file(), '缺 apply-candidate-bdf.py')
    ck(DTOOL.is_file(), '缺 apply-mr3000d-bdf.py')
    ck('false' in tool_text and 'PROFILES' in tool_text, 'VS010 接入脚本口径不对')
    ck('false' in dtool_text and 'PROFILES' in dtool_text, '3000D 接入脚本口径不对')
    # 3000D 只动自己的两份，绝不碰 3000Q / VS010 目标名
    ck('board-cmcc_mr3000d-ci.ipq5018' in dtool_text and 'board-cmcc_mr3000d-ci.qcn6122' in dtool_text,
       '3000D 脚本目标名缺')
    ck('board-cmcc_rax3000q' not in dtool_text and 'board-cucc_vs010' not in dtool_text,
       '3000D 脚本误碰别的机型 BDF（共用 3000Q 文件回潮）')
    for mani, adir, cnt in [((ASSET / 'MANIFEST.json'), asset, 8),
                            ((DASSET / 'MANIFEST.json'), dasset, 2)]:
        ck(mani.is_file(), '缺候选档 MANIFEST.json ' + str(mani))
        if not mani.is_file(): continue
        rows = json.loads(mani.read_text('utf-8'))
        ck(len(rows) == cnt, 'MANIFEST 应 %d 档，实际 %d' % (cnt, len(rows)))
        for r in rows:
            p = adir / r['file']
            ck(p.is_file(), '候选档缺 ' + r['file'])
            if not p.is_file(): continue
            dd = p.read_bytes()
            ck(len(dd) == r['bytes'] and hashlib.sha256(dd).hexdigest() == r['sha256'],
               '候选档 sha/长度不符 ' + r['file'])
            ck(dd[:16] == b'QCA-ATH11K-BOARD' and dd[84 + 493] in (5, 3, 6, 0),
               '候选档头/@493 异常 ' + r['file'])
            if 'checksum' in r: ck(xor16(dd[84:]) == 0xffff, 'checksum 未重算 ' + r['file'])
    return bad


def negative():
    """回潮必须在临时副本上被拦；不碰真实仓库。"""
    out = []
    wf = WF.read_text('utf-8')
    tool, dtool = TOOL.read_text('utf-8'), DTOOL.read_text('utf-8')
    with tempfile.TemporaryDirectory() as td:
        T = pathlib.Path(td)
        A, DA = T / 'assets', T / 'dassets'
        A.mkdir(); DA.mkdir()
        for p in ASSET.iterdir():
            if p.is_file(): shutil.copyfile(p, A / p.name)
        for p in DASSET.iterdir():
            if p.is_file(): shutil.copyfile(p, DA / p.name)
        cases = []
        # VS010 默认漂移
        i = wf.find('vs010_candidate_bdf:')
        cases.append(('VS010 默认漂移成 mtd19-clamp',
                      wf[:i] + wf[i:].replace("default: 'false'", "default: 'mtd19-clamp'", 1)))
        # 删 VS010 调用（4 行块）
        lines = wf.splitlines(True)
        drop = [n for n, l in enumerate(lines) if 'apply-candidate-bdf.py' in l]
        if drop:
            d = drop[0]; cases.append(('删 VS010 接入调用', ''.join(lines[:d] + lines[d + 4:])))
        cases.append(('VS010 boards 路径指错', wf.replace('candidates-r29.65ch', 'candidates-r29.65XX')))
        # 3000D 默认漂移
        i2 = wf.find('mr3000d_signal_bdf:')
        cases.append(('3000D 默认漂移成 native-5.4',
                      wf[:i2] + wf[i2:].replace("default: 'false'", "default: 'native-5.4'", 1)))
        drop2 = [n for n, l in enumerate(lines) if 'apply-mr3000d-bdf.py' in l]
        if drop2:
            d2 = drop2[0]; cases.append(('删 3000D 接入调用', ''.join(lines[:d2] + lines[d2 + 4:])))
        cases.append(('3000D boards 路径指错', wf.replace('candidates-r29.65ck', 'candidates-r29.65YY')))
        for name, txt in cases:
            out.append((name, len(bad_of(txt, A, DA, tool, dtool)) > 0))
        # 候选档 sha 被改
        p = A / 'board-cucc_vs010.ipq5018.mtd19-clamp'
        b = bytearray(p.read_bytes()); b[-1] ^= 1; p.write_bytes(bytes(b))
        q = DA / 'board-cmcc_mr3000d-ci.ipq5018.native-5.4'
        b2 = bytearray(q.read_bytes()); b2[-1] ^= 1; q.write_bytes(bytes(b2))
        out.append(('两路候选 sha 被改', len(bad_of(wf, A, DA, tool, dtool)) > 0))
        # 合法态放行
        for p in ASSET.iterdir():
            if p.is_file(): shutil.copyfile(p, A / p.name)
        for p in DASSET.iterdir():
            if p.is_file(): shutil.copyfile(p, DA / p.name)
        out.append(('合法态应放行', not bad_of(wf, A, DA, tool, dtool)))
    # 两路 false 档零动作真跑
    for script, asset, tag in [(TOOL, ASSET, 'VS010'), (DTOOL, DASSET, '3000D')]:
        with tempfile.TemporaryDirectory() as td:
            T = pathlib.Path(td)
            (T / 'openwrt/package/firmware/ipq-wifi').mkdir(parents=True)
            (T / 'marker').write_text('stable\n')
            r = subprocess.run([sys.executable, str(script), str(T / 'openwrt'),
                                '--profile', 'false', '--boards', str(asset),
                                '--marker', str(T / 'marker')], capture_output=True, text=True)
            out.append((tag + ' false 档零动作真跑',
                        r.returncode == 0 and (T / 'marker').read_text() == 'stable\n' and
                        not list((T / 'openwrt/package/firmware/ipq-wifi').iterdir())))
    # 3000D native-5.4 预检真跑
    with tempfile.TemporaryDirectory() as td:
        T = pathlib.Path(td); (T / 'openwrt/package/firmware/ipq-wifi').mkdir(parents=True)
        r = subprocess.run([sys.executable, str(DTOOL), str(T / 'openwrt'),
                            '--profile', 'native-5.4', '--boards', str(DASSET),
                            '--marker', str(T / 'marker'), '--check'], capture_output=True, text=True)
        out.append(('3000D native-5.4 预检真跑', r.returncode == 0 and 'OK 预检通过' in r.stdout))
    return out


def main():
    wf = WF.read_text('utf-8') if WF.is_file() else ''
    tool = TOOL.read_text('utf-8') if TOOL.is_file() else ''
    dtool = DTOOL.read_text('utf-8') if DTOOL.is_file() else ''
    bad = bad_of(wf, ASSET, DASSET, tool, dtool)
    print('CANDIDATE-BDF: %s / %d FAIL' % ('PASS' if not bad else 'FAIL', len(bad)))
    for x in bad: print('  🔴', x)
    if not bad:
        for name, ok in negative():
            if not ok: bad.append('护栏用例未通过：' + name)
            word = '通过 ✅' if any(k in name for k in ('放行', '真跑', '预检')) else '已拦 ✅'
            print('  用例 %-30s → %s' % (name, word if ok else '未通过 🔴'))
        print('  8+2 档逐份 sha / 两路默认 false / step17 顺序 / 续行 / marker 全绿')
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    sys.exit(main())
