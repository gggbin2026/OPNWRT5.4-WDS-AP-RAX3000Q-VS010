#!/usr/bin/env python3
"""VS010-5.4.164 专属 BDF 离线校验（刷前先跑，纯只读）
检查：magic / 容器名匹配键 / 无 variant / payload 长度 / @493 合法值 / sha256
"""
import hashlib, pathlib, struct, sys
R = pathlib.Path(__file__).parent
P = 0; F = 0
def ok(s): global P; P += 1; print('  ✅', s)
def no(s): global F; F += 1; print('  🔴', s)
print('===== 5.4.164 BDF 离线校验 =====')
lines = [l.split(None,1) for l in (R/'CHECKSUMS.sha256').read_text().splitlines() if l.strip()]
# 只把 board-2.bin 当 BDF 做结构校验；meta / 工具脚本只核 sha，不套 magic
for h, rel in lines:
    p = R/rel.strip()
    if not p.is_file(): no(f'缺 {rel}'); continue
    b = p.read_bytes()
    if hashlib.sha256(b).hexdigest() != h: no(f'{rel} sha 不符'); continue
    ok(f'{rel} sha256 一致（size={len(b)}）')
    if not rel.strip().endswith('board-2.bin'): continue
    if b[:16] != b'QCA-ATH11K-BOARD': no(f'{rel} magic 错'); continue
    off = 16
    nl = struct.unpack('<I', b[off:off+4])[0]; off += 4
    name = b[off:off+nl].decode(); off += nl
    dl = struct.unpack('<I', b[off:off+4])[0]; off += 4
    payload = b[off:off+dl]
    if 'qmi-board-id=' in name and 'variant=' not in name: ok(f'5.4 匹配键：{name}')
    else: no(f'容器名不是 5.4 口径：{name}')
    if dl == 131072 and len(payload) == 131072: ok('payload 131072 B 完整')
    else: no(f'payload 长度异常 {dl}/{len(payload)}')
    v = payload[493]
    if v in (3,5): ok(f'@493={v}（5.4 Q6 合法值，不会触发 phyrf_bdf.c:6245）')
    else: no(f'@493={v} → 6.x 结构，5.4 Q6 会断言')
print(f'===== PASS={P} FAIL={F} =====')
print('RESULT:', 'PASS' if F == 0 else 'FAIL')
sys.exit(1 if F else 0)
