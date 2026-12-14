#!/usr/bin/env python3
"""
VS010-5.4.164 专属 BDF 生成器（离线可复现）
用法: python3 build-5.4-bdf.py --source <6.18仓 nwrt/board/cucc_vs010/bdf> [--out .]

背景（实机日志实证）：
  ath11k c000000.wifi      : chip_family 0x4 board_id 0x24 (=36)  IPQ5018
  ath11k soc:wifi1@c000000: chip_family 0x4 board_id 0x60 (=96)  QCN6122
  两次 "qmi caldata downloaded: type: 2" → 5.4 QSDK 走 qmi-board-id 匹配，
  不认 6.x 的 board-id=255 + variant=，也不认 ucode/HE160 那套。

移植三处（只改容器与一个结构字段，板数据主体不动）：
  ① 容器名 → bus=ahb,qmi-chip-id=0,qmi-board-id=<36|96>（无 variant、不依赖 DTS）
  ② payload = 6.18 仓官方 VS010 专属板数据末 131072 B，逐字节保留
  ③ payload[493] 6 → 5：5.4 Q6 的 phyrf_bdf.c 合法值 5/3，官方 6.x 是 6，
     不改会触发 phyrf_bdf.c:6245 断言（本仓 vs010-bdf-check ⑦ 已标红该字段）

🔴 这是「移植版、未实机验证」。5.4 实机日志已证明 QCN6122 缺 board-2.bin
   时 5G 靠 caldata_1.bin(ART) 也能起，所以本文件是补齐资产 + 抬功率的前提，
   **不是**修「5G 落 N/40MHz」的那把钥匙（那是 radio1 配置，见 vs010-apply-wireless-preset）。
   起不来立刻回退：Actions board_bdf=stable → sysupgrade -c。
🔴 BDF 补不了 ART：逐机校准仍从本机 0:ART 取，BDF 替代不了丢失的 ART。
"""
import argparse, hashlib, pathlib, struct

MAGIC = b'QCA-ATH11K-BOARD'
PAYLOAD_LEN = 131072
OFF_493 = 493

SPECS = [
    ('QCN6122', 'board-cucc_vs010.qcn6122', 'bus=ahb,qmi-chip-id=0,qmi-board-id=96', 96),
    ('IPQ5018', 'board-cucc_vs010.ipq5018', 'bus=ahb,qmi-chip-id=0,qmi-board-id=36', 36),
]

def build_one(src: pathlib.Path, name: str, dst: pathlib.Path):
    b = src.read_bytes()
    assert b[:16] == MAGIC, f'{src} 不是 QCA-ATH11K-BOARD 容器'
    payload = bytearray(b[-PAYLOAD_LEN:])
    assert len(payload) == PAYLOAD_LEN
    old = payload[OFF_493]
    if old == 6:
        payload[OFF_493] = 5          # 5.4 Q6 phyrf_bdf.c 合法值
    elif old not in (3, 5):
        raise SystemExit(f'{src}: @493={old} 非 5/3/6，拒绝生成（防串 6.x 结构）')
    out = (MAGIC + struct.pack('<I', len(name)) + name.encode()
           + struct.pack('<I', len(payload)) + bytes(payload))
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_bytes(out)
    # R150 · 带机型/档位名的区分标识（board-2.bin 是驱动固定名，靠 meta 区分）
    meta = dst.with_name('board-2.bin.meta')
    meta.write_text(
        '机型=CUCC VS010 (ipq5018-cucc_vs010)\n'
        '档位名=cucc_vs010-VS010专属-5.4.164移植档\n'
        f'总线={name.split("qmi-board-id=")[-1]}\n'
        f'容器匹配键={name}\n'
        f'size={len(out)}\nsha256={hashlib.sha256(out).hexdigest()}\n'
        f'payload 来源=6.18 仓 nwrt/board/cucc_vs010/bdf/ 的 VS010 专属板数据末 {PAYLOAD_LEN} B\n'
        f'@493={old}->{payload[OFF_493]}（5.4 Q6 合法值 5/3）\n'
        '状态=实验档，未实机验证，默认不替换实机在用的 ported-3000d-5.4 档\n')
    return dict(bus=name, size=len(out), sha=hashlib.sha256(out).hexdigest(),
                payload_sha=hashlib.sha256(bytes(payload)).hexdigest(),
                at493=f'{old}->{payload[OFF_493]}', path=dst)

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--source', required=True)
    ap.add_argument('--out', default='.')
    a = ap.parse_args()
    S, O = pathlib.Path(a.source), pathlib.Path(a.out)
    rows = []
    for bus, fn, name, bid in SPECS:
        rows.append(build_one(S/fn, name, O/bus/'hw1.0'/'board-2.bin'))
    for r in rows:
        print(f"{r['path']}  size={r['size']}  sha256={r['sha'][:24]}…  @493={r['at493']}")
    # 登记目录内全部文件（含 meta 与本工具链），便于总包 CHECKSUMS 自洽
    entries = [p for p in O.rglob('*') if p.is_file() and p.name != 'CHECKSUMS.sha256']
    (O/'CHECKSUMS.sha256').write_text(''.join(
        f"{hashlib.sha256(p.read_bytes()).hexdigest()}  {p.relative_to(O).as_posix()}\n"
        for p in sorted(entries, key=lambda x: x.relative_to(O).as_posix())))

if __name__ == '__main__':
    main()
