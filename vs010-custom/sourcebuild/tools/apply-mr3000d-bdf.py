#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r29.65ck · MR3000D-CI 专属 5.4 BDF 编译期 A/B 接入（纯新增 / 全容错 / 幂等）

用户要求：3000D-CI 单独修，不要共用 3000Q 的文件来修无线。
本脚本只替换【3000D-CI 两份】BDF；VS010 / RAX3000Q 一份不碰，
也不动 apply-official-bdf.py（契约 211 项逐字节锁定）与 ART。

工作流：在 step 17 的 apply-candidate-bdf.py 之后、MODE_TXT 之前追加：
  python3 "$GITHUB_WORKSPACE/sourcebuild/tools/apply-mr3000d-bdf.py" \
    "$GITHUB_WORKSPACE/openwrt" --profile '${{ github.event.inputs.mr3000d_signal_bdf || 'false' }}' \
    --boards "$GITHUB_WORKSPACE/vs010-custom/reference/boards/mr3000d-ci/candidates-r29.65ck" \
    --marker /tmp/vs010-bdf-mode.txt
🔴 默认 --profile false 时零动作；任何异常 → warning + exit 0，绝不判红。
"""
import argparse, hashlib, pathlib, shutil, struct, sys, tempfile

PROFILES = {
 'false': None,
 'native-5.4': [
   ('board-cmcc_mr3000d-ci.ipq5018', 'board-cmcc_mr3000d-ci.ipq5018.native-5.4', b'qmi-board-id=36', 5),
   ('board-cmcc_mr3000d-ci.qcn6122', 'board-cmcc_mr3000d-ci.qcn6122.native-5.4', b'qmi-board-id=96', 3)],
}


def warn(s): print('::warning::[bdf-3000d] ' + s)
def note(s): print('[bdf-3000d] ' + s)


def xor16(d):
    x = 0
    for i in range(0, len(d) - 1, 2): x ^= struct.unpack_from('<H', d, i)[0]
    return x


def precheck(BR, entries):
    for name, rel, key, at493 in entries:
        p = BR / rel
        if not p.is_file(): raise RuntimeError('候选档缺 ' + rel)
        b = p.read_bytes()
        if b[:16] != b'QCA-ATH11K-BOARD' or len(b) != 131156:
            raise RuntimeError('头/大小不对 ' + rel)
        if key not in b: raise RuntimeError('匹配键缺 ' + rel)
        body = b[84:]
        if body[493] != at493: raise RuntimeError('@493=%d != %d %s' % (body[493], at493, rel))
        if xor16(body) != 0xffff: raise RuntimeError('XOR≠0xffff（checksum 未重算）' + rel)
        note('预检 %-52s sha=%s @493=%d XOR=0xffff' % (rel, hashlib.sha256(b).hexdigest()[:16], at493))
    return True


def ensure_registered(fw):
    """3000D 包注册锚点由 apply-official-bdf.py 的 ensure_3000d_registered 负责；
       这里只复核，不改 Makefile（避免与既有脚本重复注入）。"""
    mk = fw / 'Makefile'
    if mk.is_file() and 'cmcc_mr3000d-ci' not in mk.read_text('utf-8'):
        raise RuntimeError('ipq-wifi/Makefile 缺 cmcc_mr3000d-ci 注册锚点（上游注入未到位）')


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('root')
    ap.add_argument('--profile', default='false', choices=list(PROFILES))
    ap.add_argument('--boards', default='.')
    ap.add_argument('--check', action='store_true')
    ap.add_argument('--marker', default='/tmp/vs010-bdf-mode.txt')
    a = ap.parse_args()
    R, BR = pathlib.Path(a.root), pathlib.Path(a.boards)
    if a.profile == 'false':
        note('false：零动作'); return 0
    try:
        precheck(BR, PROFILES[a.profile])
        fw = R / 'package/firmware/ipq-wifi'
        if not fw.is_dir(): raise RuntimeError('缺 ' + str(fw))
        ensure_registered(fw)
    except Exception as e:
        warn('预检失败：%s → 跳过，编译照常' % e); return 0
    if a.check:
        note('OK 预检通过，未落位'); return 0
    TMP = pathlib.Path(tempfile.mkdtemp(prefix='vs010_3000d_bak_'))
    for n, _, _, _ in PROFILES[a.profile]:
        p = fw / n
        if p.is_file(): shutil.copy2(p, TMP / n)
    try:
        for n, rel, _, _ in PROFILES[a.profile]:
            (fw / n).write_bytes((BR / rel).read_bytes())
            note('落位 %-38s sha=%s' % (n, hashlib.sha256((fw / n).read_bytes()).hexdigest()[:16]))
        for n, rel, _, _ in PROFILES[a.profile]:
            if (fw / n).read_bytes() != (BR / rel).read_bytes():
                raise RuntimeError('落位复核不符 ' + n)
        pathlib.Path(a.marker).write_text('mr3000d-' + a.profile + '\n')
        note('OK 3000D 专属档 %s 已编入（只动 3000D 两份）' % a.profile)
        shutil.rmtree(TMP, ignore_errors=True); return 0
    except Exception as e:
        warn('落位异常：%s → 还原备份，编译照常' % e)
        for n, _, _, _ in PROFILES[a.profile]:
            q = TMP / n
            if q.is_file(): shutil.copy2(q, fw / n)
        shutil.rmtree(TMP, ignore_errors=True); return 0


if __name__ == '__main__': sys.exit(main())
