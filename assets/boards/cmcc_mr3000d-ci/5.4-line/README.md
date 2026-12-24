# MR3000D-CI · 专用 5.4 内核 BDF（本仓编译用真源）

> 🔴 这两份**只给 `cmcc_mr3000d-ci` 编译用**，VS010 / RAX3000Q 一份不碰。
> 不是把官方 6.x 文件改名复制，而是「5.4 容器头 + 官方 3000D 专属板数据 payload」的字节级移植档。

| 芯片 | 文件 | 大小 | sha256（前16） |
|---|---|---|---|
| IPQ5018（2.4G 内置） | `IPQ5018/hw1.0/board-2.bin` | 131156 B | `76194d62979742c2` |
| QCN6122（5G，实物 QCN6102 走 QCN6122 固件路径） | `QCN6122/hw1.0/board-2.bin` | 131156 B | `56ef3da4f28f94a6` |

完整 sha256：`76194d62979742c20e4addcbcd0e90b51092e6a2ae0986f59ccb1e316e2cd240` /
`56ef3da4f28f94a6d77b5a037e09827c876a152f27ef14edbfd97abb9367ed6b`

## 来源与为什么不能直接拿官方 6.x 原文件

- 官方源：`openwrt/firmware_qca-wireless @ 4b7ccdeadfc0`（2026-02-17，
  `ipq5018: add BDFs for CMCC MR3000D-CI`），两份 **131188 B**、variant `CMCC-MR3000D-CI`，
  头长度 `0x58`、匹配键 `qmi-board-id=255 + variant`。
- 🔴 5.4 QSDK 闭源 ath11k **不认 board-id=255，也不读 DTS 的
  `qcom,ath11k-calibration-variant`** → 官方 6.x 原文件塞进 5.4 会「找不到板数据 / 无线起不来」。
- 移植做法（r29.65w，可复现）：`[0x00..0x50)` 取 5.4 已验证容器头（头长 0x38、
  匹配键 `qmi-board-id=36`(2.4G) / `96`(5G)、无 variant），
  `[0x50..)` 取官方 3000D 板数据 `[0x70:]` 共 131076 B **逐字节不改** → 131156 B。
- 官方 3000D payload sha 与 5.4 共用档**确实不同**（独立 FEM / 功率表），
  所以「3000D-CI 专用」是真差异，不是命名差异。官方 RAX3000Q 6.x payload 反倒与 5.4 共用档相同。

## 编译期接线

`tools/ensure-fullspeed.sh --device cmcc_mr3000d-ci` 硬校验上面两份 sha/尺寸后，
逐字节注入 `files/lib/firmware/ath11k/<芯片>/hw1.0/board-2.bin`；
护栏强制 3000D-CI 专属 sha ≠ VS010/RAX3000Q 共用档 sha，防「共用」悄悄回来。
workflow 第 10 步按 `${{ matrix.device }}` 传参，三机型各自编不同的包。

## 如实边界

1. **未实机验证**：5.4 QSDK ath11k 是否按 `qmi-board-id=36/96` 接受这份 payload，
   只能实机确认；沿用 36/96 是与现状一致的最小改动。
2. payload 来自 6.x 线，与 5.4 闭源栈 board data 解析是否 100% 兼容无公开证据。
3. **BDF ≠ ART**：逐机校准 + 本机 MAC 仍只能从本机 `0:art` 提取，BDF 补不了丢失的 ART。
4. 3000D-CI 仍是实验板级（21 分区 / 双 rootfs / GD5F1GQ5 NAND / U-Boot `netpower`），
   首次试刷 TTL 在手边。
5. 别把 `QCN6122/hw1.0` 改成 `QCN6102`；官方 6.x 原文件**只留档不接入 5.4 编译**。
