#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R417 · 修 #43「包体 sha256 与清单不符」的缓存串档自愈护栏（离线桩，零联网）。

线上实证：主题仓 v1.0.63 发布时，清单已追到权威 tag，期望 sha
4bf4504b86e32434… = 该 tag AP ipk 的 release digest（68.5 KB），而 CI 下载到
0eec796d4bbf2627d… 的另一份字节流 —— 资产 URL 无 no-cache/ts，命中发版瞬间的
CDN 老内容；旧逻辑「首个 HTTP 200 即认定包体」直接拿去比新清单 sha 而停编。

本桩用 ZTJM_DL_FIXTURE_DIR 注入 cand1..3 模拟候选响应，逐场景真跑 fetch-mode-theme.sh：
  · 正例：候选1 命中 → tag-direct
  · 自愈：候选1 旧包 → 候选2 命中 → latest-url
  · 破缓存：候选1/2 旧 → 候选3 命中 → tag-direct-nocache
  · 负例：三候选全旧 → 判红且诊断完整、绝不静默降级
"""
import sys, os, json, pathlib, tempfile, shutil, subprocess, importlib.util
ROOT = pathlib.Path(__file__).resolve().parents[1]
FETCH = ROOT / 'tools/fetch-mode-theme.sh'
spec = importlib.util.spec_from_file_location('r405', ROOT / 'tools/test-r405-mode.py')
M = importlib.util.module_from_spec(spec); spec.loader.exec_module(M)
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:300]) if (extra and not c) else ''), flush=True)

def run(mode, man, fixture, timeout=90):
    td = pathlib.Path(tempfile.mkdtemp(prefix='r416-'))
    ml = td / 'man.json'; ml.write_text(json.dumps(man, ensure_ascii=False), 'utf8')
    env = os.environ.copy()
    env.update({'GITHUB_WORKSPACE': str(td), 'ZTJM_MANIFEST_LOCAL': str(ml),
                'ZTJM_API_TAG': man['tag'], 'ZTJM_DL_FIXTURE_DIR': str(fixture),
                'ZTJM_REPO': 'http://127.0.0.1:9'})  # 失败交叉诊断不联网、不拖 30s
    r = subprocess.run(['sh', str(FETCH), mode], capture_output=True, text=True, env=env, timeout=timeout)
    return r, td / 'openwrt/files'

def fixture_of(good, old, root):
    d = pathlib.Path(root) / 'fx'; d.mkdir(parents=True, exist_ok=True)
    for i, b in enumerate(old + [good], 1):
        (d / ('cand%d' % i)).write_bytes(b)
    return d

def main():
    print('--- R417 资产缓存串档自愈护栏（#43 实证修复）---', flush=True)
    mode = 'WDS-Z'   # 与 #43 失败 job 同模式（cmcc_rax3000q / WDS-Z）
    pkg = M.MODES[mode][0]
    good = M.build_pkg(mode)
    old1 = M.build_pkg(mode)          # 合法 ipk 容器、不同字节流（模拟 CDN 老包体）
    old2 = M.build_pkg(mode)
    man = M.manifest({m: good for m in M.MODES})
    want = man['assets']['ipk'][pkg]['sha256']
    ck(want != M.hashlib.sha256(old1).hexdigest(), '桩前置：老包体与清单 sha 确实不同')

    # 1) 正例：候选1 命中
    d = fixture_of(good, [], tempfile.mkdtemp(prefix='r416-p-'))
    r, tree = run(mode, man, d)
    ck(r.returncode == 0, '正例：候选1 sha 命中，拉包链 exit 0', r.stdout[-500:]+r.stderr[-300:])
    if r.returncode == 0:
        st = (tree/'etc/ztjm-pkgs-release').read_text('utf8', 'ignore')
        ck('ZTJM_DL_SOURCE=tag-direct' in st, '正例：版本戳留痕命中 tag-direct')
        ck('候选1(tag-direct) sha 与清单一致' in r.stdout, '正例：日志明示候选1 命中')
        ck(all((tree/k).is_file() for k in M.key_paths(mode)), '正例：11 项装机映射齐')
    shutil.rmtree(str(d.parent), ignore_errors=True)

    # 2) 自愈：候选1 是 CDN 老包体，候选2 命中
    d = fixture_of(good, [old1], tempfile.mkdtemp(prefix='r416-h-'))
    r, tree = run(mode, man, d)
    ck(r.returncode == 0, '自愈：候选1 缓存串档后自动采用候选2，exit 0', r.stdout[-600:]+r.stderr[-300:])
    if r.returncode == 0:
        st = (tree/'etc/ztjm-pkgs-release').read_text('utf8', 'ignore')
        ck('ZTJM_DL_SOURCE=latest-url' in st, '自愈：版本戳留痕命中 latest-url')
        ck('候选1(tag-direct) sha 不符' in r.stdout and '候选2(latest-url) sha 与清单一致' in r.stdout,
           '自愈：日志逐候选留痕（先判不符、再判命中）')
        ck('ZTJM_SHA256=' + want in st, '自愈：采用的包体 sha 仍等于清单 sha（不放宽校验）')
        ck(all((tree/k).stat().st_mode & 0o111 for k in ('www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry')),
           '自愈：R415 CGI 可执行链零回归')
    shutil.rmtree(str(d.parent), ignore_errors=True)

    # 3) 换 query key 破缓存：候选1/2 旧，候选3 命中
    d = fixture_of(good, [old1, old2], tempfile.mkdtemp(prefix='r416-n-'))
    r, tree = run(mode, man, d)
    ck(r.returncode == 0, '破缓存：第三候选命中，exit 0', r.stdout[-500:]+r.stderr[-300:])
    if r.returncode == 0:
        ck('ZTJM_DL_SOURCE=tag-direct-nocache' in (tree/'etc/ztjm-pkgs-release').read_text('utf8','ignore'),
           '破缓存：版本戳留痕 tag-direct-nocache')
    shutil.rmtree(str(d.parent), ignore_errors=True)

    # 4) 负例：三候选全不符 → 判红 + 诊断完整 + 不降级
    d = fixture_of(good, [old1, old2], tempfile.mkdtemp(prefix='r416-x-'))
    (d/'cand3').write_bytes(M.build_pkg(mode))
    r, tree = run(mode, man, d)
    ck(r.returncode != 0, '负例：三候选全不符判红（拒用未核验包体继续编译）')
    ck('包体 sha256 与清单不符' in r.stdout and '候选诊断' in r.stdout,
       '负例：保留原错误串并给候选明细诊断')
    ck('全部候选均未命中' in r.stdout, '负例：明确不静默降级')
    ck(not (tree/'etc/ztjm-pkgs-release').exists(), '负例：不落版本戳、不进解包')
    shutil.rmtree(str(d.parent), ignore_errors=True)

    # 5) 源码真值断言
    s = FETCH.read_text('utf8')
    for k, why in [('Cache-Control: no-cache', '资产下载带 no-cache'),
                   ('Pragma: no-cache', '资产下载带 Pragma'),
                   ('?ts=$TS', '具体 tag 直链唯一 ts'),
                   ('?nocache=${TS}c', '换 query key 破 CDN 同 URL 缓存'),
                   ('for C in "$C1" "$C2" "$C3"', '候选链三路径'),
                   ('[ "$TRY_SHA" = "$WANT_SHA" ]', '逐候选 sha 校验'),
                   ('SHA256SUMS.txt', '失败时与 Release sums 交叉诊断'),
                   ('$WANT_NAME.sha256', '失败时与伴生 sha 文件交叉诊断'),
                   ('ZTJM_DL_SOURCE=%s', '版本戳留痕真实命中来源'),
                   ('ZTJM_DL_FIXTURE_DIR', '离线桩注入通道（生产不走）')]:
        ck(k in s, '拉包链含 ' + why)
    import re
    ck(not re.search(r'v1\.0\.\d+|1\.0\.\d+-r1', s), '拉包链源码 0 具体版本字面量（不锁版本）')
    ck(s.count('curl -fsSL --retry 3 --max-time 300') == 1, '下载动作只有候选链一处（无旧单路径残留）')
    # 6) 口径：命名与大小标识不动（合并上一问）
    rd = (ROOT/'README.md').read_text('utf8')
    ck('R417' in rd and 'R406 六段式' in rd and '+<大小标识>' in rd,
       'R417 不改 R406 固件产物名；交付包 +大小标识 按 R415 命名补记现行口径')
    ck('不带大小标识' in rd and '两个域' in rd,
       '固件产物不带 / 交付包带 两个域互不套用（合并上一问口径）')
    for f in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('R417' in (ROOT/f).read_text('utf8'), '%s 有 R417 现行口径章节' % f)
    ck('## 十五、R417' in (ROOT/'交付/最新配置清单与日志.md').read_text('utf8'),
       '交付清单 §十五 记录 #43 实证与修复')
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__ == '__main__': sys.exit(main())
