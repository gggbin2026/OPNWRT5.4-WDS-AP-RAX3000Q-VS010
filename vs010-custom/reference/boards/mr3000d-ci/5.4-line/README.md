# 🧩 MR3000D-CI · 专用 5.4 内核 BDF（r29.65w 移植生成）

> **这一份才是「3000D 专用 + 5.4 能用」的 BDF**。不是把官方 6.x 文件改名复制，
> 而是**字节级移植**：5.4 容器头 + 官方 3000D 专属板数据 payload。

## 为什么不能直接拿官方 6.x BDF

真解析 `board-2.bin` 容器（`QCA-ATH11K-BOARD`，`u32@0x18` 低 16 位 = 头长度）：

| 文件 | 头长度 | 匹配键（name IE） | 板数据区 |
|---|---|---|---|
| **5.4 线**（3000Q / VS010） | `0x38` → data@`0x50` | `bus=ahb,qmi-chip-id=0,qmi-board-id=36`（2.4G）/ `96`（5G）**单 entry、无 variant** | 131076 B |
| **官方 6.x 3000D** | `0x58` → data@`0x70` | `qmi-board-id=255` **+** `variant=CMCC-MR3000D-CI` | 131076 B |
| 官方 6.x VS010 / 3000Q | `0x8c` / `0x90` | `board-id=255,variant=…` 与 `board-id=16/36,variant=…` 双 entry | 131076 B |

🔴 5.4 QSDK 闭源 ath11k 既**不认 `board-id=255`**，也**不读 DTS 的
`qcom,ath11k-calibration-variant`** → 直接把官方文件塞进 5.4 会
「找不到板数据 / 无线起不来」。这正是上一轮 `official-3000d` 档必须标红
「未实机验证」的根因。

✅ 顺带实证一个反直觉的事实：**官方 6.x RAX3000Q 的 ipq5018 板数据区 sha =
`e9254b38…`，与 5.4 共用 BDF 完全相同**。所以「6.x 专属」主要靠 `variant=` 选条目，
payload 未必每机型独有 —— 但 **3000D 的 payload sha 确实不同**
（`07960d4e…` / `9b04a498…`），是真正针对它独立 FEM / 功率表的专属数据。

## 移植做法（可复现）

```
[0x00..0x50)  5.4 已验证容器头   ← rax3000q/5.4-line/board-cmcc_rax3000q.{ipq5018,qcn6122}
              · magic QCA-ATH11K-BOARD
              · u32@0x18 = 0x00020038（头长度 56）
              · name = bus=ahb,qmi-chip-id=0,qmi-board-id=36 / 96
              · 无 variant、不依赖任何 DTS 属性
[0x50..     )  官方 3000D 板数据   ← official-6.x/board-cmcc_mr3000d-ci.* 的 [0x70:]
              · 131076 B 逐字节保留，未改一个字节
= 131156 B（与 5.4 线 BDF 大小完全一致）
```

| 输出 | 大小 | 匹配键 | payload 来源 |
|---|---|---|---|
| `board-cmcc_mr3000d-ci.ipq5018` | 131156 B | `qmi-board-id=36`（2.4G，IPQ5018 内置） | 官方 2.4G data |
| `board-cmcc_mr3000d-ci.qcn6122` | 131156 B | `qmi-board-id=96`（5G，QCN6102 走 QCN6122 路径） | 官方 5G data |

```bash
python3 vs010-custom/reference/boards/mr3000d-ci/5.4-line/build-3000d-5.4-bdf.py --check
#   → 离线逐字节校验两份；不联网、不下载
python3 vs010-custom/reference/boards/mr3000d-ci/5.4-line/build-3000d-5.4-bdf.py --build
#   → 从 boards 库重生成（幂等）；源变了才会重写
```

## 🔴 如实边界（不能打包票）

1. **未实机验证**。沙盒没跑真实 `make`、没刷机；5.4 QSDK ath11k 是否按
   `qmi-board-id=36/96` 找到条目、是否接受这份 payload 的结构，**只能实机确认**。
   沿用 36/96 的依据是：5.4 编译链本来就用 3000Q BDF 给 3000D 用，
   这是与现状一致的最小改动；若实机报的 board-id 不同，整个 3000D 实验档本来就要重做。
2. **payload 来自 6.x 线**，与 5.4 闭源栈的 board data 解析是否 100% 兼容，无公开证据。
   `data[:12]` 两条线完全相同、`data[12:16]` 不同（疑似内部长度/校验字段），
   本移植**不改动它**，保留官方原值。
3. **BDF ≠ ART**：逐机校准 + 本机 MAC 仍只能从你自己机器 `0:art` 提取
   （`caldata_extract "0:art" 0x1000 0x20000` / `0x26800 0x20000`；
   MAC `0x0/0x6/0xc/0x12`）。**BDF 补不了丢失的 ART**，前一轮实机备份各自留好。
4. 3000D-CI 仍是实验板级：21 分区 / 双 rootfs / GD5F1GQ5 NAND / U-Boot `netpower`，
   首次试刷 **TTL 115200n8 · 3.3V** 在手边，先看 `DRAM:` / `mtd` / `Memory:`。
5. 别把 `QCN6122/hw1.0` 改成 `QCN6102`；别拿 CIq（MT7981）BDF 混用。

## 怎么编进固件（**r29.65x 起默认启用**）

Actions 输入 `board_bdf` 新增 **`ported-3000d-5.4`** 档：只给 3000D-CI
换这两份移植 BDF，VS010 / 3000Q 完全不动。**r29.65x 起已设为默认档**
（原 `official-3000d` 降为 6.x 原文件实验档）。

| 档位 | 3000D-CI 用的 BDF | 依赖 DTS variant |
|---|---|---|
| `stable` | 5.4 共用（3000Q） | 否 |
| `official-3000d` | 官方 6.x 原文件 | 🔴 是，未验证 |
| **`ported-3000d-5.4` ✅ 默认** | **本目录移植版** | ✅ 否，5.4 原生匹配键 |
| `official-all` | 官方 6.x 原文件 | 🔴 是 |

刷后 `vs010-bdf-check` 看 `board-2.bin` 的 sha / variant / ieee80211 / 内存曲线。
🔴 无线起不来 → 重编 `board_bdf=stable` → `sysupgrade -c` 一键回退。

## 目录
```
mr3000d-ci/5.4-line/
├── README.md                              ← 本文件
├── build-3000d-5.4-bdf.py                 ← 可复现生成 / 离线校验
├── board-cmcc_mr3000d-ci.ipq5018          ← 131156 B 移植版
└── board-cmcc_mr3000d-ci.qcn6122          ← 131156 B 移植版
```
🔴 只读备份；不进 `files.manifest` 63 项、不改 FROZEN54。
