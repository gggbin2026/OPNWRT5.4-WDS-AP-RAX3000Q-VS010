#!/usr/bin/env python3
"""生成 VS010 的 ipq-wifi board-2.bin 容器。

用法（r29.44 起）：
  # 【默认 · r29.44】同栈实机验证档：整份对齐 kkstone/ByteArray0 的 cmcc_rax3000q BDF
  python3 tools/make-vs010-bdf.py
  # 回退 r29.32 通用 VS010 档（whmzsu 适配线）
  python3 tools/make-vs010-bdf.py --generic
  # 仓库归档的 VS010 原厂裸 BDF（bdwlan.b10 / qcn6122_bdwlan.b60）
  python3 tools/make-vs010-bdf.py --oem
  # 本机 0:ART 分区 dump（每台专属校准）
  python3 tools/make-vs010-bdf.py --art /tmp/VS010-smem_0-ART.bin

🔴 r29.44 为什么整份换成 cmcc 档（实机闭环，不再是试验）：
  用户把 ByteArray0/Actions-OpenWrt-RAX3000Q 的固件刷进 VS010 设备后，
  `iw dev` 实证 phy#0 wlan0(2.4G ch1 HE20, 25 dBm) + phy#1 wlan1
  (5G ch40 80MHz, 24 dBm) 两个 AP 全部 up，`wifi status` radio0.up=true；
  dmesg 中 Q6 固件 `fw_version 0x270206d0` / `WLAN.HK.2.7.0.1-01744-
  QCAHKSWPL_SILICONZ-1` / `2022-08-04 13:28` 与本编译线**逐字相同**，
  board_id 0x24 / 0x60 与容器头 qmi-board-id=36 / 96 一致。
  → 同 Q6 固件、同 ath11k 栈下这份 BDF body 在 VS010 硬件上无线完全可用。
  而 VS010 自编译固件用 OEM/ART 裸档或 whmzsu 通用档都崩在同一条
  `phyrf_bdf.c:6245 Assertion axis_value == ANTENNACHAIN_AXIS_Z failed`，
  根因 100% 在 VS010 自身 BDF body，不在 Q6 固件版本、不在内核、不在 DTS。

  84 B 容器头两机型本就逐字节相同（沿用 kkstone 3000Q 样本），
  qmi-board-id 36/96 不变，VS010 DTS 的 board_id 0x24/0x60 正好匹配。
  代价：功率表/板级校准按 RAX3000Q 板子（实机 txpower 正常、双 radio up），
  不再是每台专属 ART 校准 —— 用户已明确「能起来就行」。

  取证见 reference/trial/BDF-同栈实机验证.json 与
  根 `VS010-5.4-修复日志.md` r29.44 节。

ART 偏移（QSDK 5.4 线，来自 VS010 原厂分区表）：
  2.4G BDF  @ 0x1000   长 0x20000 (131072 B)
  5G  BDF  @ 0x26800  长 0x20000 (131072 B)
"""
import argparse,pathlib,hashlib,sys
ROOT=pathlib.Path(__file__).resolve().parent.parent
REF=ROOT/'reference/upstream/kkstone'
VS =ROOT/'reference/upstream/whmzsu-vs010'
TR =ROOT/'reference/trial/BDF-同栈实机验证.json'
OUT=ROOT/'package/ipq-wifi'

def build(template, body, out, bid=None):
    t=pathlib.Path(template).read_bytes()
    assert len(t)==131156 and t[:17]==b'QCA-ATH11K-BOARD\0', '模板格式不对'
    head=bytearray(t[:84])
    if bid is not None:
        name=f'bus=ahb,qmi-chip-id=0,qmi-board-id={bid}'.encode()
        assert len(name)==37
        head[36:73]=name
    b=pathlib.Path(body).read_bytes() if isinstance(body,(str,pathlib.Path)) else body
    assert len(b)==131072, f'板数据必须 131072 B，实际 {len(b)}'
    d=bytes(head)+b
    assert len(d)==131156
    pathlib.Path(out).write_bytes(d)
    print(f'  {pathlib.Path(out).name}: {head[36:73].decode().rstrip("m")}  sha256={hashlib.sha256(d).hexdigest()[:16]}')

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--art',help='本机 0:ART 分区 dump（1 MiB）')
    ap.add_argument('--id24',type=int,default=36,help='2.4G qmi-board-id（默认 36，备选 16）')
    ap.add_argument('--id5',type=int,default=96,help='5G qmi-board-id（默认 96）')
    ap.add_argument('--oem',action='store_true',help='用仓库归档的 VS010 原厂裸 BDF（r24 口径）')
    ap.add_argument('--generic',action='store_true',help='回退 r29.32 通用 VS010 BDF（whmzsu）')
    a=ap.parse_args()
    t24=REF/'board-cmcc_rax3000q.ipq5018'
    t5 =REF/'board-cmcc_rax3000q.qcn6122'
    if a.oem:
        OE=ROOT.parent/'reference/vs010-oem'
        b24=(OE/'bdwlan.b10').read_bytes(); b5=(OE/'qcn6122_bdwlan.b60').read_bytes()
        print('  用仓库归档的 VS010 原厂裸 BDF（--oem，r24 口径）')
    elif a.art:
        art=pathlib.Path(a.art).read_bytes()
        if len(art)<0x26800+0x20000: sys.exit('ART 文件太短')
        b24=art[0x1000:0x1000+0x20000]; b5=art[0x26800:0x26800+0x20000]
        print(f'  用本机 ART：{a.art}（2.4G sha={hashlib.sha256(b24).hexdigest()[:12]} / 5G sha={hashlib.sha256(b5).hexdigest()[:12]}）')
    elif a.generic:
        b24=(VS/'bdwlan.bin').read_bytes(); b5=(VS/'qcn6102_bdwlan.bin').read_bytes()
        print('  【回退】r29.32 通用 VS010 BDF（whmzsu 适配线）')
    else:
        assert TR.is_file(), '缺同栈实机验证取证 JSON'
        b24=t24.read_bytes()[84:]; b5=t5.read_bytes()[84:]
        print('  【默认 · r29.44】同栈实机验证档：整份对齐 kkstone/ByteArray0 cmcc_rax3000q BDF（iw dev 双 radio up 实证）')
    OUT.mkdir(parents=True,exist_ok=True)
    build(t24,b24,OUT/'board-cucc_vs010.ipq5018',a.id24)
    build(t5, b5, OUT/'board-cucc_vs010.qcn6122',a.id5)
    print('  ✅ 完成。回退：--generic / --oem / --art；重跑后 push 即可，不用改 workflow。')

if __name__=='__main__': main()
