#!/usr/bin/env python3
"""
cucc_vs010-VS010实机满格档-5.4.164专用 · 离线校验（刷前先跑，纯只读）

校验口径全部来自实机日志与 5.4 档真实字节，不构造、不修补：
  magic=QCA-ATH11K-BOARD / size=131156 / @24=131128(=len-28) /
  @32 name_len=37 / name=bus=ahb,qmi-chip-id=0,qmi-board-id=<36|96> /
  @73..76=b'mmm' / @80 payload_len=131072 / payload@84=131072 B /
  @493 ∈ {5,3}（5.4 Q6 phyrf_bdf.c 合法值）
"""
import hashlib, pathlib, struct, sys
R = pathlib.Path(__file__).parent
WANT = {
 'IPQ5018/hw1.0/board-2.bin': ('d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b', 36, 5, '3535a9dc59285255c543b6bc'),
 'QCN6122/hw1.0/board-2.bin': ('b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090', 96, 3, '6d6ca70630436b0203a6c1fd'),
}
P=0; F=0
def ok(s): global P; P+=1; print('  ✅',s)
def no(s): global F; F+=1; print('  🔴',s)
print('===== VS010 实机满格专用 BDF 离线校验 =====')
lines=[l.split(None,1) for l in (R/'CHECKSUMS.sha256').read_text().splitlines() if l.strip()]
for h,rel in lines:
    p=R/rel.strip()
    if not p.is_file(): no(f'缺 {rel}'); continue
    b=p.read_bytes()
    if hashlib.sha256(b).hexdigest()!=h: no(f'{rel} sha 不符'); continue
    ok(f'{rel} sha256 一致（size={len(b)}）')
    if not rel.strip().endswith('board-2.bin'): continue
    w=WANT.get(rel.strip())
    if not w: no(f'{rel} 不是登记的两份实体'); continue
    sha,bid,v493,psha=w
    if b[:16]!=b'QCA-ATH11K-BOARD': no(f'{rel} magic 错'); continue
    ok('magic=QCA-ATH11K-BOARD（5.4 真实容器，非 R148 简版头）')
    if len(b)==131156: ok('size=131156 B（实机档同尺寸）')
    else: no(f'size={len(b)} ≠ 131156')
    rem=struct.unpack('<I',b[24:28])[0]
    if rem==len(b)-28: ok(f'@24 rem={rem}=len-28（28B QCA 头完整）')
    else: no(f'@24 rem={rem} 异常')
    nl=struct.unpack('<I',b[32:36])[0]; name=b[36:36+nl].decode('ascii','replace')
    if f'qmi-board-id={bid}' in name and 'variant=' not in name: ok(f'5.4 匹配键 {name}')
    else: no(f'容器名不是 5.4 口径：{name}')
    if b[73:76]==b'mmm': ok("@73..76='mmm'（实机档特征）")
    else: no(f"@73..76={b[73:76]!r} 非实机档")
    plen=struct.unpack('<I',b[80:84])[0]; payload=b[84:84+plen]
    if plen==131072 and len(payload)==131072: ok('payload 131072 B @84 完整')
    else: no(f'payload 长度异常 {plen}/{len(payload)}')
    if hashlib.sha256(payload).hexdigest().startswith(psha): ok(f'payload sha 一致（{psha}…）')
    else: no('payload sha 与实机档不符')
    v=payload[493]
    if v==v493 and v in (5,3): ok(f'@493={v}（5.4 Q6 合法值，与实机档一致）')
    else: no(f'@493={v} ≠ {v493}')
print(f'===== PASS={P} FAIL={F} =====')
print('RESULT:', 'PASS' if F==0 else 'FAIL')
sys.exit(1 if F else 0)
