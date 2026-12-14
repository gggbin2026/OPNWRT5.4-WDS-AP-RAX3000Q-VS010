# CMCC MR3000D-CI · 板级资产（512 MiB）

## official-6.x（OpenWrt 官方，本轮真拉取，完整 sha 已核实）
| 文件 | 大小 | sha256（完整） | 说明 |
|---|---|---|---|
| `ipq5018-mr3000d-ci.dts` | 7367 | `7347864091d12c3d…` | `openwrt/openwrt @ 60c7bca6`，`target/linux/qualcommax/dts/` |
| `board-cmcc_mr3000d-ci.ipq5018` | 131188 | **`61d81cce410dcc113aee2088bf8c46f481dc1533ec89f93df5c528c4b2360b1a`** | 2.4G（IPQ5018 内置），头 `QCA-ATH11K-BOARD`，`variant=CMCC-MR3000D-CI` |
| `board-cmcc_mr3000d-ci.qcn6122` | 131188 | **`8f810c5ee16afe84…`** | 5G（实物 QCN6102，ath11k 走 QCN6122 路径），同 variant |

✅ 这两串与你给的 `61d81cce…c4b2360b1a` / `8f810c5e…620b934` **前缀全部吻合**，
上一轮 65t 标「截断值待补」现已核实；二进制**已真正入库**，不再是空槽位。

## 5.4 编译链现状（如实）
⚠️ **没有专属 5.4 DTS / BDF**：当前仍复用 3000Q 板级 + 那对 131156 B 的共用 BDF
（实验档，FROZEN54 冻结）。本轮**不替换**——单独换 BDF 而不改
`qcom,ath11k-calibration-variant` 与 DTS，反而可能让无线起不来。
要正式接入须单独一轮：DTS + caldata + 注入脚本 + 实机验证。

## 硬件与刷机（官方 `3a39f682` 板级提交印证）
IPQ5018 / **512 MiB DDR3L** / 128 MiB GD5F1GQ5 SPI-NAND / QCN6102 / QCA8337 /
4×GE / 21 分区双 rootfs / U-Boot 密码 `netpower` / TTL **115200n8 · 3.3V**。

🔴 首次试刷必须 TTL 在手边，先看 `DRAM:` / `mtd` / `Memory:` 三行。
🔴 官方 25.12.6 有 ipq50xx 以太网驱动异常导致网口零收发的案例。
🔴 别拿 CIq（MT7981 / RTL8198D）的 BDF 混用；别把 `QCN6122/hw1.0` 改成 `QCN6102`。

## ipq-wifi 映射（来自 `common/ipq-wifi.Makefile.openwrt`）
```
.ipq5018  → /lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
.qcn6122  → /lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin
```
正常刷官方 `factory.ubi` / `sysupgrade.bin` 镜像已带两份 `board-2.bin`，
**不用手动替换**；本备份只给自制固件 / 救砖 / 换 BDF 调参备用。

🔴 **BDF ≠ ART**：校准仍 `caldata_extract "0:art" 0x1000 0x20000` /
`0x26800 0x20000`，MAC `0x0/0x6/0xc/0x12`；BDF 补不了丢失的 ART，实机备份各自留好。


## r29.65z · 本机 ART 实证

见 [`art/README.md`](art/README.md)：1 MiB、两段 caldata 偏移与 `12-vs010-caldata`
一致、MAC 槽一致、尾标 `18040003` 与 3000Q 同系。二进制唯一源在
`vs010-custom/reference/art-backups/3000D-CI_ART.bin`，**不进编译链**。
