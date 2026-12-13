#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65cj / r29.65ck / r29.65cl / r29.65cp · 信号候选档接入护栏（只读 / 不联网 / 不改文件；check-all.sh 挂载）

r29.65cj：r29.65ch 重新研究出的 8 份整份 100% 自洽 VS010 板级 BDF 做成编译期可选档。
r29.65ck：补齐 MR3000D-CI 单独档（不共用 3000Q 文件修无线），2 份 3000D 本机 ART 功率表档。
r29.65cl：修 Actions #36（6 build 全在 step17 exit 2，根因 = 13 个候选档文件未上传，
          python3 找不到脚本）；把实验档输入从 Run 表单移走、固定稳定 fallback，
          并给两路调用加文件存在性容错包装，缺资产只 warning 不再毁整轮编译。

护栏守：
  ① 表单只留 device / variant / board_bdf；实验档输入不得回灌
  ② 三路调用 fallback 全稳定（signal / candidate / mr3000d 均 || 'false'）
  ③ step 17 顺序：oem54 < candidate(VS010) < mr3000d < MODE_TXT；两路容错包装在位
  ④ 续行符后不跟注释（与 verify-workflow-continuation.py 同口径，防 #33 exit 127）
  ⑤ 两路脚本存在且 false 档零动作（mock 真跑）；8+2 份候选档 sha 与 MANIFEST 逐份一致
  ⑥ 负例真跑：fallback 漂移 / 输入回灌表单 / 删容错 / 路径指错 / sha 被改 / 合法态放行

r29.65cp：#41 实机判负回退。出厂 MTD19 整份替身档让 2022 Q6 抛 phyrf_bdf.c:6245
          天线链轴断言 → SSR → kernel panic → 自动重启；默认档改回 false（三路全稳定），
          并加「默认档不得是任何整份替身档」断言，防止再漂回判负档。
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
EXPERIMENTAL = ['default_mode', 'vs010_experimental', 'repo_source', 'vs010_switch_oem',
                'vs010_signal_bdf', 'vs010_candidate_bdf', 'mr3000d_signal_bdf']


def xor16(d):
    x = 0
    for i in range(0, len(d) - 1, 2): x ^= struct.unpack_from('<H', d, i)[0]
    return x


def bad_of(wf_text, asset, dasset, tool_text, dtool_text):
    bad = []
    def ck(c, m):
        if not c: bad.append(m)

    # ① 表单收敛：只留 3 项，实验档不得回灌
    for key in EXPERIMENTAL:
        ck('      ' + key + ':' not in wf_text, '实验/废弃档位 ' + key + ' 又回到 Run 表单')
    for key, opts in [('device', ['cmcc_rax3000q', 'cucc_vs010', 'cmcc_mr3000d-ci', 'all']),
                      ('variant', ['ap', 'wds', 'both']),
                      ('board_bdf', ['stable', 'official-3000d', 'official-all', 'ported-3000d-5.4'])]:
        ck('      ' + key + ':' in wf_text, '表单缺常规输入 ' + key)
        i = wf_text.find('      ' + key + ':')
        nxt = re.search(r'\n      [a-z_0-9]+:', wf_text[i + len(key) + 7:]) if i >= 0 else None
        end = i + len(key) + 7 + nxt.start() if nxt else (i + 1200 if i >= 0 else 0)
        seg = wf_text[i:end] if i >= 0 else ''
        ck("default: '" in seg, key + ' 无默认值（用户得手动选）')
        for opt in opts: ck("'" + opt + "'" in seg or opt in seg, key + ' 缺档位 ' + opt)

    # ② 三路调用 fallback 全稳定（r29.65cp：出厂 MTD19 档实机判负，默认档回退）
    for key in ['vs010_signal_bdf', 'vs010_candidate_bdf', 'mr3000d_signal_bdf']:
        ck("github.event.inputs." + key + " || 'false'" in wf_text, key + ' 调用 fallback 非稳定档')
    ck(wf_text.count("|| 'false'") >= 3, '稳定 fallback 数量不足')
    ck("github.event.inputs.vs010_candidate_bdf || 'mtd19-clamp'" not in wf_text and
       "github.event.inputs.vs010_candidate_bdf || 'rootfs-clamp'" not in wf_text,
       '默认档又被设成整份替身档（#41 phyrf_bdf.c:6245 实机判负）')
    ck("default: 'per-board-5.4'" not in wf_text and "default: 'oem-vs010-5.4'" not in wf_text,
       '实机判负档被设成默认')
    ck("options: ['false', 'oem-vs010-5.4'" not in wf_text, '判负档 options 回灌')
    # EXP 输入移走后 VS010 两个 job 仍须放行
    ck(wf_text.count("github.event.inputs.vs010_experimental || 'true'") == 2,
       'EXP fallback 缺/漂移（删输入后 VS010 会被 Gate 关掉）')

    # ③ step 17 顺序 + 容错包装
    ck(STEP in wf_text, 'step 17 缺')
    j = wf_text.find(STEP)
    k = wf_text.find('- name:', j + len(STEP))
    b = wf_text[j:k if k > 0 else len(wf_text)]
    ck('apply-candidate-bdf.py' in b, 'step 17 缺 VS010 候选档调用')
    ck('candidates-r29.65ch' in b, 'VS010 boards 路径不对')
    ck('apply-mr3000d-bdf.py' in b, 'step 17 缺 3000D 单独档调用')
    ck('candidates-r29.65ck' in b, '3000D boards 路径不对')
    for wrap in ['if [ -f "$CAND" ]', 'if [ -f "$MRD" ]',
                 '::warning::[bdf-candidate]', '::warning::[bdf-3000d]']:
        ck(wrap in b, 'step 17 缺容错包装 ' + wrap)
    o, c, d, m = (b.find('apply-vs010-oem54-bdf.py'), b.find('apply-candidate-bdf.py'),
                  b.find('apply-mr3000d-bdf.py'), b.find('MODE_TXT='))
    ck(o >= 0 and c > o and d > c and m > d,
       '调用顺序错：应 oem54 < VS010候选 < 3000D < MODE_TXT')
    lines = b.splitlines()
    for n, l in enumerate(lines):
        if l.rstrip().endswith('\\') and n + 1 < len(lines) and lines[n + 1].strip().startswith('#'):
            bad.append('续行符后紧跟注释（exit 127 风险）第 %d 行' % (n + 1))

    # ④ 脚本 / 资产
    ck(TOOL.is_file(), '缺 apply-candidate-bdf.py')
    ck(DTOOL.is_file(), '缺 apply-mr3000d-bdf.py')
    ck('false' in tool_text and 'PROFILES' in tool_text, 'VS010 接入脚本口径不对')
    ck('false' in dtool_text and 'PROFILES' in dtool_text, '3000D 接入脚本口径不对')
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
        cases = [
            ('VS010 默认档漂到 MTD19 判负档', wf.replace("github.event.inputs.vs010_candidate_bdf || 'false'",
                                                    "github.event.inputs.vs010_candidate_bdf || 'mtd19-clamp'")),
            ('VS010 默认档漂到 rootfs 判负档', wf.replace("github.event.inputs.vs010_candidate_bdf || 'false'",
                                                     "github.event.inputs.vs010_candidate_bdf || 'rootfs-clamp'")),
            ('3000D fallback 漂到实验档', wf.replace("github.event.inputs.mr3000d_signal_bdf || 'false'",
                                                   "github.event.inputs.mr3000d_signal_bdf || 'native-5.4'")),
            ('判负档输入回到表单', wf.replace('      board_bdf:',
                                          "      vs010_signal_bdf:\n        default: 'false'\n      board_bdf:")),
            ('3000D 单独档输入回到表单', wf.replace('      board_bdf:',
                                                "      mr3000d_signal_bdf:\n        default: 'false'\n      board_bdf:")),
            ('删 VS010 容错包装', wf.replace('if [ -f "$CAND" ] && [ -d "$CAND_BR" ]; then',
                                          'if true; then')),
            ('删 3000D 容错包装', wf.replace('if [ -f "$MRD" ] && [ -d "$MRD_BR" ]; then',
                                           'if true; then')),
            ('VS010 boards 路径指错', wf.replace('candidates-r29.65ch', 'candidates-r29.65XX')),
            ('3000D boards 路径指错', wf.replace('candidates-r29.65ck', 'candidates-r29.65YY')),
            ('EXP fallback 被删', wf.replace("github.event.inputs.vs010_experimental || 'true'",
                                           'github.event.inputs.vs010_experimental')),
            ('续行符后插注释', wf.replace("          --marker /tmp/vs010-bdf-mode.txt \\\n          --signal-boost 'false'",
                                     "          --marker /tmp/vs010-bdf-mode.txt \\\n          # 续行中间注释\n          --signal-boost 'false'")),
        ]
        for name, txt in cases:
            out.append((name, len(bad_of(txt, A, DA, tool, dtool)) > 0))
        p = A / 'board-cucc_vs010.ipq5018.mtd19-clamp'
        b = bytearray(p.read_bytes()); b[-1] ^= 1; p.write_bytes(bytes(b))
        q = DA / 'board-cmcc_mr3000d-ci.ipq5018.native-5.4'
        b2 = bytearray(q.read_bytes()); b2[-1] ^= 1; q.write_bytes(bytes(b2))
        out.append(('两路候选 sha 被改', len(bad_of(wf, A, DA, tool, dtool)) > 0))
        for p in ASSET.iterdir():
            if p.is_file(): shutil.copyfile(p, A / p.name)
        for p in DASSET.iterdir():
            if p.is_file(): shutil.copyfile(p, DA / p.name)
        out.append(('合法态应放行', not bad_of(wf, A, DA, tool, dtool)))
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
    with tempfile.TemporaryDirectory() as td:
        T = pathlib.Path(td); fw = T / 'openwrt/package/firmware/ipq-wifi'; fw.mkdir(parents=True)
        r = subprocess.run([sys.executable, str(TOOL), str(T / 'openwrt'),
                            '--profile', 'mtd19-clamp', '--boards', str(ASSET),
                            '--marker', str(T / 'marker')], capture_output=True, text=True)
        out.append(('VS010 mtd19-clamp 落位真跑（仅取证，非默认）',
                    r.returncode == 0 and (T / 'marker').read_text() == 'candidate-mtd19-clamp\n' and
                    (fw / 'board-cucc_vs010.ipq5018').read_bytes() == (ASSET / 'board-cucc_vs010.ipq5018.mtd19-clamp').read_bytes() and
                    (fw / 'board-cucc_vs010.qcn6122').read_bytes() == (ASSET / 'board-cucc_vs010.qcn6122.mtd19-clamp').read_bytes()))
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
        print('  表单 3 项 / 三路稳定 fallback（#41 判负回退）/ step17 顺序+容错 / 8+2 档 sha 全绿')
    sys.exit(1 if bad else 0)


if __name__ == '__main__':
    sys.exit(main())
