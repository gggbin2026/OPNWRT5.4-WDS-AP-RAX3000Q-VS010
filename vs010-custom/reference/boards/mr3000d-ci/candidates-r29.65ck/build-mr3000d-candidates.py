#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r29.65ck · MR3000D-CI 专属 5.4 候选档生成器（离线复现 / 默认不参与编译）

源 = vs010-custom/reference/boards/mr3000d-ci/5.4-native/mr3000d-hybrid.{band}
     （3000Q 合法结构区 @493=5/3 + 3000D 本机 0:ART 功率表段，零 6.x）
加工 = 仅重算 body[0xa] 校验字使 16-bit XOR=0xffff（5.4 Q6 整体一致性口径，
       与 r29.65ch 的 VS010 8 档同做法）；84B 容器头 / @493 / MAC 占位 / 功率表全不动。
用法：python3 build-mr3000d-candidates.py --check   （逐字节复核落位档）
      python3 build-mr3000d-candidates.py --emit    （重新落位）
🔴 离线构造、未实机验证；必须 TTL 在手单台 A/B，异常立刻回 false。
"""
import argparse, hashlib, json, pathlib, struct, sys

R = pathlib.Path(__file__).resolve().parent
BOARDS = R.parent.parent                     # vs010-custom/reference/boards
HYBRID = BOARDS / 'mr3000d-ci/5.4-native'
NAMES = {'ipq5018': ('board-cmcc_mr3000d-ci.ipq5018.native-5.4', 5),
         'qcn6122': ('board-cmcc_mr3000d-ci.qcn6122.native-5.4', 3)}


def xor16(d):
    x = 0
    for i in range(0, len(d) - 1, 2): x ^= struct.unpack_from('<H', d, i)[0]
    return x


def build(band):
    src = (HYBRID / ('mr3000d-hybrid.' + band)).read_bytes()
    assert len(src) == 131156 and src[:16] == b'QCA-ATH11K-BOARD'
    hdr, body = src[:84], bytearray(src[84:])
    want_key = b'qmi-board-id=36' if band == 'ipq5018' else b'qmi-board-id=96'
    assert want_key in hdr, '容器头匹配键缺 ' + band
    assert body[493] == NAMES[band][1], '@493 不合法 ' + band
    struct.pack_into('<H', body, 0xa, 0)
    C = xor16(bytes(body)) ^ 0xffff
    struct.pack_into('<H', body, 0xa, C)
    out = hdr + bytes(body)
    assert len(out) == 131156 and xor16(out[84:]) == 0xffff
    assert out[84 + 493] == NAMES[band][1]
    return out, C


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--check', action='store_true'); ap.add_argument('--emit', action='store_true')
    a = ap.parse_args()
    bad, mf = [], []
    for band, (name, at493) in NAMES.items():
        out, C = build(band)
        p = R / name
        mf.append(dict(file=name, sha256=hashlib.sha256(out).hexdigest(), bytes=len(out),
                       at493=at493, checksum=hex(C), source='mr3000d-ci/5.4-native/mr3000d-hybrid.' + band))
        print('  %-52s sha=%s @493=%d C=0x%04x' % (name, hashlib.sha256(out).hexdigest()[:16], at493, C))
        if a.emit: p.write_bytes(out)
        if a.check or not a.emit:
            if not p.is_file() or p.read_bytes() != out: bad.append(name + ' 不一致')
    if a.emit: (R / 'MANIFEST.json').write_text(json.dumps(mf, ensure_ascii=False, indent=2) + '\n', 'utf-8')
    if bad: print('FAIL', bad); sys.exit(1)
    print('MR3000D-CANDIDATES: PASS / %d 档逐字节复现' % len(mf))
