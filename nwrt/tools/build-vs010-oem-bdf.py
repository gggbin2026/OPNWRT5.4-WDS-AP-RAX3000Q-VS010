#!/usr/bin/env python3
# r29.65bh · VS010 好固件 BDF → 5.4.164 / Q6 2.7 布局 转换生成器（只读，不参与默认编译）
#   python3 tools/build-vs010-oem-bdf.py --check
#   python3 tools/build-vs010-oem-bdf.py --emit
#
# ── 为什么有这一版（r29.65bh 认错）──
#   此前 be/bf/bg 各轮把 `vs010-oem/bdwlan.b10`（sha e7795d7ebeb1）
#   当成「好固件 BDF」。离线核验：它其实是本机 `0:ART` 分区 @0x1000 的
#   131072 B 裸切片（与 4 份 ART 备份逐字节相等），不是好固件实际下载的板数据。
#   2026-12-10 用户上传 `Nwrt-QSDK12.2-2024-04-16-...-cucc_vs010-...factory.bin`
#   （UBI 27,394,048 B，卷 kernel/rootfs/rootfs_data），解出 rootfs 后
#   在 /lib/firmware/ 找到好固件真正的 BDF，并由 `ATR文件/VS010文件.txt`
#   实机日志第 60/82 行坐实：
#     Downloading BDF: IPQ5018/bdwlan.b10, size: 131072
#     Downloading BDF: qcn6122/bdwlan.b60, size: 131072
#   两者 sha = e467a62c28ef / 43d4689a5887，@493=0，XOR=0xffff。
#   ⇒ 源修正：全部转换档必须改用这两份（或同 rootfs 的 b24 变体）。
#   ⇒ bg 的 xorfix-54-power、bf 的 partial-54-power、be 的 seam-618、aw 的 hybrid
#     全部作废（功率表源不对），勿混用。
#
# ── 5.4 壳的两项硬约束（离线可证）──
#   ① body[493] 保持 5.4 已验证值 5(ipq5018) / 3(qcn6122)；
#      注意 @493 是板级参数：VS010 好固件=0、3000Q=6/3、3000D=3/6，
#      不是「Q6 固定合法值」，直接用 0/6 到 5.4 Q6 上有断言风险。
#   ② body 全部 16-bit words XOR == 0xffff，checksum 固定在 body offset 0xa。
#      换功率段后必须重算 C = XOR(其余) ^ 0xffff（hybrid 当年就漏了这步）。
#
# ── 构造 ──
#   5.4 容器头(84B) + 前 1KiB 结构区 + @493 + MAC 占位区 → 100% 保持 5.4 原值
#   [1024:] 板级段 → 换好固件 VS010 值（full 整段 / partial 只缝 1-2B 散点）
#   body[0xa] → 重算
#   🔴 仍属实验档：2.5→2.7 字段兼容性与 2022 Q6 接受度只能 TTL 实机 A/B。
import pathlib,struct,hashlib,argparse,sys
R=pathlib.Path(__file__).resolve().parents[3]
RAW=R/'vs010-custom/reference/boards/vs010/oem-bdf-extracted/'
CUR=R/'vs010-custom/sourcebuild/package/ipq-wifi/board-cucc_vs010.'
DST=R/'vs010-custom/reference/boards/vs010/xorfix-oem-54/board-cucc_vs010.'
SLOTS={'b10':('IPQ5018.bdwlan.b10','qcn6122.bdwlan.b60'),
       'b24':('IPQ5018.bdwlan.b24','qcn6122.bdwlan.b60')}
def xor16(d):
    x=0
    for i in range(0,len(d)-1,2): x^=struct.unpack_from('<H',d,i)[0]
    return x
def build(slot,prof,band):
    name=SLOTS[slot][0 if band=='ipq5018' else 1]
    o=(RAW/(name+'.bin')).read_bytes()
    W=pathlib.Path(str(CUR)+band).read_bytes()
    assert len(o)==131072 and len(W)==131156 and W[:16]==b'QCA-ATH11K-BOARD'
    c=W[84:84+131072]
    assert xor16(c)==0xffff
    b=bytearray(c)
    if prof=='full':
        b[1024:]=o[1024:]
    else:
        runs=[];s=None
        for i in range(1024,131072):
            if o[i]!=c[i] and s is None: s=i
            elif o[i]==c[i] and s is not None: runs.append((s,i)); s=None
        if s is not None: runs.append((s,131072))
        for a,e in runs:
            if e-a<=2: b[a:e]=o[a:e]
    assert b[493]==c[493] and b[0xe:0x14]==c[0xe:0x14] and b[:1024]==c[:1024]
    struct.pack_into('<H',b,0xa,0)
    C=xor16(bytes(b))^0xffff
    struct.pack_into('<H',b,0xa,C)
    body=bytes(b); out=W[:84]+body
    assert len(out)==131156 and xor16(body)==0xffff and body[493]==c[493]
    return out,C
ap=argparse.ArgumentParser(); ap.add_argument('--check',action='store_true'); ap.add_argument('--emit',action='store_true')
a=ap.parse_args()
if not a.check and not a.emit: a.check=True
bad=[]
for slot in SLOTS:
    for prof in ['partial','full']:
        for band in ['ipq5018','qcn6122']:
            try: out,C=build(slot,prof,band)
            except Exception as e: bad.append('%s/%s/%s: %s'%(slot,prof,band,e)); continue
            n=pathlib.Path(str(DST)+'%s.%s.%s'%(band,slot,prof))
            print('  %-4s %-8s %-9s %dB sha=%s @493=%d XOR=0xffff C=0x%04x'%(
                slot,prof,band,len(out),hashlib.sha256(out).hexdigest()[:16],out[84+493],C))
            if a.check and (not n.is_file() or n.read_bytes()!=out): bad.append('%s 落位不一致'%n.name)
            if a.emit:
                n.parent.mkdir(parents=True,exist_ok=True); n.write_bytes(out)
if bad:
    print('OEM-BDF-54: FAIL / %d'%len(bad)); [print('  🔴 '+x) for x in bad]; sys.exit(1)
print('OEM-BDF-54: PASS（源=好固件 rootfs 实证 BDF；5.4 壳/@493/XOR/MAC 全部保持）')
