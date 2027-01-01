#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R435 · 编译关键路径精简护栏：只留「落地 + 装配树/镜像回读」，防再次堆回一堆桩。

实证：接线步曾塞 22 个自检调用（9 个纯离线自桩、13 个 --tree 回读），
  28 个桩里嵌着「build.yml 必须出现我」的断言 → 桩在守护自己的调用点而不是产品真值，
  任一过时断言都能让 9 个并发 job 整批挂掉（#40/#44/#48 的 exit 1/128 同型）。
R435 精简：接线步 = 2 个落地脚本 + 3 个装配树只读回读；出货步 2 个 --image 回读；
  其余护栏降为本地 verify-full-repo.py 的全仓核验素材，不占 CI 关键路径。
  13 步 build / 5 步 release + meta 2 步结构、编译必需动作、配置真值全部不动。
用法：无参数=仓内核验 + 离线正负例（零改仓、零联网）。
"""
import re, pathlib, tempfile, sys
ROOT = pathlib.Path(__file__).resolve().parents[1]
WF = '.github/workflows/build.yml'
LAND = ['tools/minimal-defaults.sh', 'tools/install-ztjm-capabilities.sh',
        'tools/fix-theme-ui-runtime.sh']
READ = ['tools/test-ztjm-capabilities.py', 'tools/test-r405-mode.py',
        'tools/test-session-wireless-chain.py']
MUST = ['git clone --depth 1', 'strip-upstream-basefiles.py', 'patch-uhttpd-ubus-cve.py',
        'scripts/feeds install -a', 'slim-config.sh', 'pin-target-profile.py',
        'fetch-mode-theme.sh', 'apply-mode-config.sh', 'ensure-fullspeed.sh',
        'apply-led-dts-mode.py', 'make -j$(nproc)', 'rename-uboot-sys.sh',
        'fix-theme-ui-runtime.sh',
        'upload-artifact', 'test-release-bundle.py', 'make-download-page.py']
total, fail = 0, []


def ck(c, m, extra=''):
    global total
    total += 1
    if not c:
        fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)


def wire(y):
    a = y.index('      - name: 接线（')
    b = y.index('      - name: 编译依赖预置')
    return y[a:b]


def calls(y):
    w = wire(y)
    return re.findall(r'^\s*(?:sh|python3)\s+"?\$GITHUB_WORKSPACE/(tools/[\w.-]+)"?', w, re.M)


def check(y, tag):
    w = wire(y)
    c = calls(y)
    ck(c == LAND + READ, '%s 接线步调用恰为 3 落地 + 3 装配树回读（顺序固定）' % tag, c)
    py = re.findall(r'^\s*python3\s+"?\$GITHUB_WORKSPACE/(tools/[\w.-]+)"?', w, re.M)
    ck(py == READ, '%s 接线步不跑任何离线自桩/重复回读桩' % tag, py)
    ck('check-theme-r322-align.sh' not in w, '%s 定版复核不占 CI 关键路径' % tag)
    ck(w.count('--tree') == 3, '%s 3 个回读全带 --tree（真读装配树，不是自造树）' % tag)
    names = re.findall(r'^      - name:', y, re.M)
    nb = len(re.findall(r'^      - name:', y[y.index('  build:'):y.index('  release:')], re.M))
    ck(len(names) == 20 and nb == 13, '%s build 13 步 / release 5 步（meta 2 步）结构不变' % tag, (len(names), nb))
    ck('ZTJM_BUILD_STAMP: ${{ needs.meta.outputs.build_stamp }}' in w and '--stamp "$ZTJM_BUILD_STAMP"' in w,
       '%s 接线步仍接收批次并传给落地脚本' % tag)
    for k in MUST:
        ck(k in y, '%s 编译必需动作 %s 在位' % (tag, k))
    img = y[y.index('      - name: 编译固件'):]
    ck(img.count('--image "$ROOTFS"') == 2, '%s 出货步 2 个 --image 镜像级回读' % tag)
    ck(img.count('test-release-bundle.py') >= 2, '%s 发布闸/下载页内容校验在位' % tag)
    v = (ROOT / 'tools/verify-full-repo.py').read_text('utf8')
    ck(v.count('test-') >= 49, '%s 降级护栏仍全部收录于全仓核验（不丢能力）' % tag)


def main():
    print('--- R435 编译关键路径精简护栏 ---', flush=True)
    y = (ROOT / WF).read_text('utf8')
    check(y, '仓内')
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td) / 'build.yml'
        cases = [
            ('接线步塞回离线自桩', lambda t: t.replace(
                '          sh "$GITHUB_WORKSPACE/tools/install-ztjm-capabilities.sh"',
                '          sh "$GITHUB_WORKSPACE/tools/install-ztjm-capabilities.sh"\n'
                '          python3 "$GITHUB_WORKSPACE/tools/test-three-mode.py"')),
            ('缺落地脚本', lambda t: t.replace(
                '          sh "$GITHUB_WORKSPACE/tools/install-ztjm-capabilities.sh"\n', '')),
            ('缺 --image 回读', lambda t: t.replace(' --image "$ROOTFS"', '', 1)),
            ('缺必需编译动作', lambda t: t.replace('fetch-mode-theme.sh', 'no-theme.sh')),
        ]
        for name, mutate in cases:
            b.write_text(mutate(y), 'utf8')
            n0 = len(fail)
            check(b.read_text('utf8'), '负例:' + name)
            ck(len(fail) > n0, '负例判红：' + name)
        globals()['fail'] = [f for f in fail if '负例' not in f]
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0


if __name__ == '__main__':
    sys.exit(main())
