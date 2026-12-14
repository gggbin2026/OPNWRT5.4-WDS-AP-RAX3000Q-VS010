#!/usr/bin/env python3
# r29.65bg · VS010 专属功率表 → 5.4.164 / Q6 2.7 布局 合法 BDF 生成器（只读，不参与默认编译）
#   python3 tools/build-vs010-xorfix-power.py --check
#   python3 tools/build-vs010-xorfix-power.py --emit
#
# ── 决定性发现（解释此前所有「无限重启」）──
#   Q6 固件 WLAN.HK.2.7.0.1 对 board data 有两项硬约束，缺一即崩：
#     ① body[493] 必须是 5(ipq5018) / 3(qcn6122)，否则
#        phyrf_bdf.c:6245 Assertion axis_value == ANTENNACHAIN_AXIS_Z → 3 秒循环；
#     ② body 全部 16-bit words 的 XOR 必须 == 0xffff。
#        checksum 字段固定在 body offset 0xa（LE 16-bit），满足 C = XOR(其余) ^ 0xffff。
#        仓库 nwrt/.../安装说明.md 第 40-42 行早已写明此规则。
#   此前判负记录逐一对号：
#     native    = 整份好固件 2.5 裸档 → ② 合法，但 ① @493=6 → 崩；
#     hybrid    = 5.4 结构区 + 好固件功率表，@493 钳回 5/3 → ① 合法，
#                 但 checksum 仍留 5.4 的 0x027e/0x4842 → XOR=0x9fb1/0xcc0a ≠ 0xffff → 崩；
#     seam-618  / partial-54-power 同样只动了字节、从未重算 0xa → 同一问题。
#   ⇒ 必须【同时】钳 @493 + 重算 0xa。本生成器是第一次把两件事一起做对。
#
# ── 两个 profile ──
#   partial : 只缝 1-2 B per-rate 功率数值散点（最保守，257/792 B），>=3 B 连续块保持 5.4；
#   full    : 整段 [1024:] 换成好固件 VS010 专属表（714/2492 B，最接近好固件信号）。
#   两者都：容器头/前 1KiB/@493/MAC 占位区 100% 保持 5.4 原值，只改 0xa checksum。
#   🔴 仍属实验档：2.5→2.7 布局字段是否全兼容无实机证据，必须 TTL 单台 A/B。
import pathlib,struct,hashlib,argparse,sys
R=pathlib.Path(__file__).resolve().parents[3]
OEM=R/'vs010-custom/reference/vs010-oem/'
CUR=R/'vs010-custom/sourcebuild/package/ipq-wifi/board-cucc_vs010.'
DST=R/'vs010-custom/reference/boards/vs010/xorfix-54-power/board-cucc_vs010.'
def xor16(d):
    x=0
    for i in range(0,len(d)-1,2): x^=struct.unpack_from('<H',d,i)[0]
    return x
def build(band,profile):
    o=(OEM/('bdwlan.b10' if band=='ipq5018' else 'qcn6122_bdwlan.b60')).read_bytes()
    whole=pathlib.Path(str(CUR)+band).read_bytes()
    assert len(o)==131072 and len(whole)==131156 and whole[:16]==b'QCA-ATH11K-BOARD'
    c=whole[84:84+131072]
    assert xor16(c)==0xffff, '5.4 基底自身校验就不合法'
    b=bytearray(c)
    if profile=='full':
        b[1024:]=o[1024:]
    else:
        runs=[];s=None
        for i in range(1024,131072):
            if o[i]!=c[i] and s is None: s=i
            elif o[i]==c[i] and s is not None: runs.append((s,i)); s=None
        if s is not None: runs.append((s,131072))
        for a,e in runs:
            if e-a<=2: b[a:e]=o[a:e]
    assert b[493]==c[493], '@493 必须保持 5.4 合法值'
    assert b[0xe:0x14]==c[0xe:0x14], '不得带入本机 MAC'
    assert b[:1024]==c[:1024] or profile=='partial', '结构区被改'
    # ★ 重算 16-bit checksum（body offset 0xa）
    struct.pack_into('<H',b,0xa,0)
    C=xor16(bytes(b))^0xffff
    struct.pack_into('<H',b,0xa,C)
    body=bytes(b)
    assert xor16(body)==0xffff
    out=whole[:84]+body
    assert len(out)==131156
    return out,C
ap=argparse.ArgumentParser(); ap.add_argument('--check',action='store_true'); ap.add_argument('--emit',action='store_true')
a=ap.parse_args()
if not a.check and not a.emit: a.check=True
bad=[]
for profile in ['partial','full']:
    for band in ['ipq5018','qcn6122']:
        try: out,C=build(band,profile)
        except Exception as e: bad.append('%s/%s: %s'%(profile,band,e)); continue
        n=pathlib.Path(str(DST)+band+'.'+profile)
        print('  %-8s %-9s %dB sha=%s @493=%d XOR=0x%04x C@0xa=0x%04x'%(
            profile,band,len(out),hashlib.sha256(out).hexdigest()[:16],out[84+493],xor16(out[84:]),C))
        if a.check:
            if not n.is_file() or n.read_bytes()!=out: bad.append('%s/%s 落位不一致'%(profile,band))
        if a.emit:
            n.parent.mkdir(parents=True,exist_ok=True); n.write_bytes(out)
if bad:
    print('XORFIX-54: FAIL / %d'%len(bad)); [print('  🔴 '+x) for x in bad]; sys.exit(1)
print('XORFIX-54: PASS（@493 合法 + XOR=0xffff + 无本机 MAC / 容器头与前1KiB保持5.4）')
