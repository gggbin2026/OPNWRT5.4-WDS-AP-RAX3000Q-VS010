#!/usr/bin/env python3
# VS010 5.4.164 BDF 离线校验：头 / 长度 / 匹配键 / @493 / 16-bit XOR / MAC 占位
# 用法：python3 verify-bdf.py [目录，默认当前目录]
import pathlib, struct, sys, hashlib

SIZE = 131156
HEADER = b'QCA-ATH11K-BOARD'

def xor16(d):
    x = 0
    for i in range(0, len(d) - 1, 2):
        x ^= struct.unpack_from('<H', d, i)[0]
    return x

def check(p):
    b = p.read_bytes()
    errs = []
    if len(b) != SIZE:
        errs.append(f'长度 {len(b)} != {SIZE}')
    if b[:16] != HEADER:
        errs.append('容器头不是 QCA-ATH11K-BOARD')
    body = b[84:]
    band = 'ipq5018' if 'ipq5018' in p.name else 'qcn6122'
    key = b'qmi-board-id=36' if band == 'ipq5018' else b'qmi-board-id=96'
    if key not in b[:84]:
        errs.append(f'匹配键缺 {key.decode()}')
    want = 5 if band == 'ipq5018' else 3
    if body[493] != want:
        errs.append(f'@493={body[493]} != {want}（历史断言值）')
    x = xor16(body)
    if x != 0xffff:
        errs.append(f'body XOR=0x{x:04x} != 0xffff（checksum 未重算）')
    C = struct.unpack_from('<H', body, 0xa)[0]
    return errs, band, body[493], C, hashlib.sha256(b).hexdigest()[:16]

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
files = sorted(p for p in root.rglob('*') if p.is_file() and p.name.startswith('board-cucc_vs010.'))
if not files:
    print('未找到 BDF 文件'); sys.exit(1)
bad = 0
for p in files:
    errs, band, a493, C, sha = check(p)
    flag = 'OK  ' if not errs else 'FAIL'
    if errs: bad += 1
    print(f'{flag} {str(p.relative_to(root)):62s} {band:8s} @493={a493} C=0x{C:04x} sha={sha}')
    for e in errs: print('      🔴 ' + e)
print(f'\n合计 {len(files)} 份，FAIL {bad} 份')
sys.exit(1 if bad else 0)
