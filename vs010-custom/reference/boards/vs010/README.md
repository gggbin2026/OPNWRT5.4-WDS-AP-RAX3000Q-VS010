# CUCC VS010 · 板级资产

## 5.4-line（真正进固件，FROZEN54 冻结）
| 文件 | 大小 | sha256 | 说明 |
|---|---|---|---|
| `ipq5000-vs010.dts` | 13279 | `608eef6e…` | **实机 FDT 定制层**（r23 按实机 FDT 修回 wps34 / mesh33 / pwr31，补 `ubi.mtd=rootfs` + `panic=0`），编译期注入，逐字节冻结 |
| `board-cucc_vs010.ipq5018` | 131156 | `d5e813cd…` | 2.4G BDF，`board-id=36mmm` |
| `board-cucc_vs010.qcn6122` | 131156 | `b6cbcddc…` | 5G BDF，`board-id=96mmm` |

🔴 这一对 BDF 与 RAX3000Q 的 5.4 BDF **sha 完全相同** —— QSDK 5.4 线两机型共用
board-2.bin，靠**本机 ART 校准**区分，不是各有一份。

## official-6.x（`H3C-Magic-NSS @ h3c-magic 1ccf836b`，新备份）
| 文件 | 大小 | sha256 | 说明 |
|---|---|---|---|
| `ipq5018-cucc-vs010.dts` | 6315 | `f190e1be…` | 6.x qualcommax arm64 DTS |
| `board-cucc_vs010.ipq5018` | 131240 | `7cb91e9d…` | **`variant=CUCC-VS010` 专属 BDF** |
| `board-cucc_vs010.qcn6122` | 131240 | `79ac5367…` | 同上，5G 路径仍是 QCN6122 |

🔴 OpenWrt 官方 `openwrt/openwrt` 的 `qualcommax/dts` **没有 cucc_vs010**；
这份 fork 是 VS010 在 6.x 线上唯一的公开板级来源。

## 边界
- 🔴 6.x DTS/BDF **不能直接用于我们 5.4 ipq50xx 编译链**（架构 / 交换 / 分区 / ECC 全不同）。
- 🔴 ART 逐机校准只能从本机 `0:art` 取，`0x1000`/`0x26800` 各 `0x20000`；
  MAC `0x0/0x6/0xc/0x12`。BDF 补不了 ART。
- 🔴 网口 ping 不通排查：静态 `172.10.10.10` / `255.255.252.0`，换口，
  `echo 0 > /etc/vs010/lan4` 回退。
