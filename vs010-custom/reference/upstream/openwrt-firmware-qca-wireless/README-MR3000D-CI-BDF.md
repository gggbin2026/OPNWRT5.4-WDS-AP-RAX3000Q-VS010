# MR3000D-CI 官方 BDF 留档（只留档 · 不接入编译链）

> 🔴 **一句话**：这是**官方但非直系编译源**的板级数据，按本仓库
> 「板级 / DTS / BDF / `.config` / base-files **只报告不自动接入**（保护 FROZEN54）」规则，
> 本轮**只做留档与文档订正，不改任何编译产物、不替换 3000Q BDF、不进 `files.manifest`**。

## 来源（已核实）

| 项 | 值 |
|---|---|
| 仓库 / 分支 | `openwrt/firmware_qca-wireless` · `main` |
| 提交 | `4b7ccdeadfc0eb65c5459234a6d17432052f47f2` |
| 标题 / 日期 / 作者 | `ipq5018: add BDFs for CMCC MR3000D-CI` · **2026-02-17** · Mikhail Zhilkin |
| OpenWrt 主仓库同步 | `f5a63c9edad10648338db456f277c50fdb8d53ee`「ipq-wifi: update to Git HEAD (2026-02-17)」，把 `PKG_SOURCE_VERSION` 切到 `4b7ccdeadfc0…` |
| 同批板级提交 | `3a39f682df5d064ffe2d56cf21bdf77abe2bd301`「qualcommax: ipq50xx: add support for CMCC MR3000D-CI」（2026-02-17） |

🔴 注意区分两个「上游」：本仓库**直系编译源**是
`FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e`（r14 / 5.4 QSDK / ipq50xx），
`openwrt/firmware_qca-wireless` 是 **OpenWrt main / qualcommax 6.x 线**的官方固件仓库。
历史日志里「❌ 上游树无此机型」指的是**直系 5.4 编译源**，不是 OpenWrt main。

## 两个文件（按你提供的资料原样记录）

| 文件 | 对应射频 | 大小 | 头部 | variant | SHA256（你给的截断值） |
|---|---|---|---|---|---|
| `board-cmcc_mr3000d-ci.ipq5018` | 2.4G（IPQ5018 内置） | 131188 B | `QCA-ATH11K-BOARD` | `CMCC-MR3000D-CI` | `61d81cce…c4b2360b1a` |
| `board-cmcc_mr3000d-ci.qcn6122` | 5G（实物 QCN6102，BDF 走 QCN6122 路径） | 131188 B | `QCA-ATH11K-BOARD` | `CMCC-MR3000D-CI` | `8f810c5e…620b934` |

⚠️ 上面两串 SHA 是**截断值**（第二串尾部仅 7 位），完整 64 位待补；
本轮**不假装校验过**——`MR3000D-CI_BDF.zip` 本体没落到沙盒，对话里只有文字，
两个 131188 字节二进制未入库。槽位留好，见下。

## 装到哪儿（ipq-wifi Makefile 映射写死）

```
.ipq5018  → /lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
.qcn6122  → /lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin
```

zip 里已按目标命名放了 `IPQ5018_hw1.0_board-2.bin` / `QCN6122_hw1.0_board-2.bin` 两份副本：

```sh
scp IPQ5018_hw1.0_board-2.bin root@172.10.10.241:/lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
scp QCN6122_hw1.0_board-2.bin root@172.10.10.241:/lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin
sha256sum /lib/firmware/ath11k/{IPQ5018,QCN6122}/hw1.0/board-2.bin
```

🔴 **正常刷 `factory.ubi` / `sysupgrade.bin` 时镜像里已经带这两个 `board-2.bin`，
不用手动替换**。这份只给**自制固件、救砖、换 BDF 调参**时备用。

## 🔴 BDF ≠ ART（最关键）

- **BDF**：板级通用数据（板型 / 前端 / 功率表），**同型号所有机器共用**，可以从官方源拿。
- **ART**：**逐机校准 + 本机 MAC**，每台机器唯一，**只能从你自己机器里提取**。

校准仍由本机 `0:art` 提取，偏移不变：

```
caldata_extract "0:art" 0x1000  0x20000   # 2.4G
caldata_extract "0:art" 0x26800 0x20000   # 5G
```

MAC 在 `0:art` 的 `0x0`（WAN/label）/ `0x6`（LAN）/ `0xc`（2.4G）/ `0x12`（5G）。

🔴 **BDF 补不了丢失的 ART**。前一轮那两份实机备份**还是得各自留好**，
别因为「拿到官方 BDF」就把备份清了。

## 三个坑

1. 🔴 **别把 `QCN6122/hw1.0` 改成 `QCN6102`**：IPQ5018 上 ath11k 走的就是 QCN6122 固件路径
   （Q6 / multi-PD 架构，QCN6122 是 companion chip，不单独出 Q6 固件 blob）。
2. 🔴 **别拿 CIq 的 BDF 混用**：那是 MT7981 / RTL8198D，分区完全不同。
3. 🔴 **官方 25.12.6 有 ipq50xx 以太网驱动异常导致网口零收发的案例**：动手前备好
   USB-TTL（**115200n8、3.3V**，U-Boot 密码 `netpower`）。本仓库 3000D-CI 仍是实验板级
   （21 分区 / 双 rootfs / GD5F1GQ5 NAND），首次试刷 TTL 必须在手边。

## 本仓库怎么处置（按实际）

| 动作 | 结论 |
|---|---|
| 接入 `inject-3000d-ci.py` 替换 3000Q BDF | ❌ **不做**（FROZEN54 冻结项） |
| 放进 `files.manifest` 63 项 | ❌ **不做** |
| 改 `.config.3000d-ci` / DTS / ipq-wifi 包注册 | ❌ **不做** |
| 写进 Release 下载页 | ❌ **不做**（这是备用资料，不是下载内容） |
| 只读留档 + 订正文档口径 + 上游比对规则闭环 | ✅ **本轮只做这个** |

理由三条：① 你自己说了正常刷机镜像已带、只作备用；
② 上一轮 65s 刚固化「板级 / BDF 只报告不自动接入」；
③ `openwrt/firmware_qca-wireless` 是官方但**非直系编译源**，且属 6.x qualcommax 线，
   不是咱 5.4 QSDK / ipq50xx target —— 按「绝不从 6.x / 25.12 cp 板级文件」不搬。

`check-upstream-before-build.py` 的 `FROZEN` 正则天然覆盖
`board-.*\.(ipq5018|qcn6122)`：这两个文件名一旦出现在上游差异里，
会**自动落到「仅报告（板级冻结项）」**分类，不会误进「可接入」白名单 —— 规则闭环，零改脚本。

## 槽位（把 zip 里两个二进制放这里）

```
vs010-custom/reference/upstream/openwrt-firmware-qca-wireless/
├── README-MR3000D-CI-BDF.md        ← 本文件
├── verify-bdf.py                    ← 槽位自检
├── board-cmcc_mr3000d-ci.ipq5018    ← 待放入（131188 B）
└── board-cmcc_mr3000d-ci.qcn6122    ← 待放入（131188 B）
```

```sh
python3 vs010-custom/reference/upstream/openwrt-firmware-qca-wireless/verify-bdf.py
```

未放入时只提示、**不判红**；放入后校验大小 / 头部 / variant，并打印实际 `sha256sum`
供你补全上表两串截断值。🔴 这两个文件属**只读留档**，不参与编译。


---

## ✅ r29.65u 补记（二进制已真正入库）

上一轮 65t 说「`MR3000D-CI_BDF.zip` 本体没落到沙盒、两个二进制未入库、截断 SHA 待补」——
**那是当时的状态，现已全部补齐**：本轮直连 `openwrt/firmware_qca-wireless @ 4b7ccdeadfc0`
把两个 131188 字节文件真拉下来，逐份校过头、大小、variant：

| 文件 | 完整 sha256 |
|---|---|
| `board-cmcc_mr3000d-ci.ipq5018` | `61d81cce410dcc113aee2088bf8c46f481dc1533ec89f93df5c528c4b2360b1a` |
| `board-cmcc_mr3000d-ci.qcn6122` | `8f810c5ee16afe84…`（完整值见 `reference/boards/MANIFEST.sha256`） |

二进制现存放于 **`vs010-custom/reference/boards/mr3000d-ci/official-6.x/`**，
连同 VS010 / RAX3000Q 的 DTS + BDF 一起做成三机型统一备份库（23 份、MANIFEST.sha256、
`fetch-board-assets.py --check` 离线校验）。本文件仍作「BDF ≠ ART / 三个坑」的说明留档，
两份说明不冲突：这里讲**原理与坑**，那边是**资产库**。

🔴 处置口径不变：**只读留档，不接编译链**（FROZEN54）。
