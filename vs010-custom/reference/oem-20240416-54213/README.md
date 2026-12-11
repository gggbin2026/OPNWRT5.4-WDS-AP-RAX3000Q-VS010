# Nwrt-2024-04-16 好固件（5.4.213）· 只读取证资产（🔴 不参与编译）

来源：`ATR文件/Nwrt-QSDK12.2-2024-04-16-ipq50xx-ipq50xx_32-cucc_vs010-squashfs-nand-factory.bin`
27,394,048 B · UBI image v1 · 209 PEB × 131072 B · LEB 126976 B ·
vol0 = kernel FIT（32 LEB，`ARM OpenWrt Linux-5.4.213`）·
vol1 = rootfs SquashFS（175 LEB，解出 1155 文件）。

用户口径：**「这个固件的信号最好」**。本目录为验证该说法而做。

## 一、内核与栈

| 项 | 5.4.213（本份） | 5.4.250（2025-01-01） | 我们 5.4.164 |
|---|---|---|---|
| FIT 描述 | `ARM OpenWrt Linux-5.4.213` | `ARM OpenWrt Linux-5.4.250` | `Linux-5.4-qsdk-11.5.0.5` |
| 模块目录 | `lib/modules/5.4.213/` | `lib/modules/5.4.250/` | 开源 backports |
| 无线 `.ko` | `wifi_3_0.ko` `qca_ol.ko` `ipq_cnss2.ko` `ath_pktlog.ko` `qca8k.ko` `cfg80211.ko` | 同左 | `ath11k_ahb` / `ath11k` / `mac80211` |
| 用户态 | `/lib/wifi/qcawifi.sh` + `qcawificfg80211.sh` + `/etc/ath/*.conf` | 同左 + `qcawifi-legacy` | `mac80211.sh` + `iw` |
| BDF | 2.5 裸档 `bdwlan.b10~b24` / `qcn6122/b50~bb0`，各 131072 B，`@493=0` | 同左 | 2.7 容器 `board-2.bin`，`@493=5/3`，`XOR=0xffff` |
| Q6 | `q6_fw.b00~b26` / `m3_fw.*` | 同左 | `q6_fw.mdt` + `WLAN.HK.2.7.0.1-01744` |
| `/etc/config/wireless` | **不存在**（由 `qcawifi.sh` + `acfg` 生成） | 不存在 | `wifi-detect` 生成 |

## 二、🔴 核心结论：和 5.4.250 的无线资产**逐字节完全相同**

对本目录 8 份资产 + 全部 `q6_fw.*` / `m3_fw.*` 段做 sha256 对账：

| 文件 | 5.4.213 | 5.4.250 | 结论 |
|---|---|---|---|
| `IPQ5018/bdwlan.b10` | `e467a62c28ef…` | `e467a62c28ef…` | ✅ 同 |
| `IPQ5018/bdwlan.b24` | `8924ab503499…` | `8924ab503499…` | ✅ 同 |
| `IPQ5018/bdwlan.bin` | `09d1da0e71…` | `09d1da0e71…` | ✅ 同 |
| `qcn6122/bdwlan.b60` | `43d4689a5887…` | `43d4689a5887…` | ✅ 同 |
| `qcn6122/bdwlan.b90` | `02bb7ef962c0…` | `02bb7ef962c0…` | ✅ 同 |
| `qcn6122/bdwlan.bin` | `0ef4b68e80…` | `0ef4b68e80…` | ✅ 同 |
| `regdb.bin` ×2 | `82c00a62a487…` | `82c00a62a487…` | ✅ 同 |
| `qdss_trace_config.bin` ×2 | `feb01c5548…` / 同 | 同 | ✅ 同 |
| `fw_ini_cfg.bin` | `d72efafe6c…` | `d72efafe6c…` | ✅ 同 |
| `q6_fw.b00~b26` / `m3_fw.*` 全部 | — | — | ✅ 全部同 |

**所以「5.4.213 信号最好」不是因为它有一张 5.4.250 没有的独家功率表。**
两份好固件共用同一套 QCA 闭源无线资产；差别只在内核小版本（5.4.213 / 5.4.250）
和用户态脚本（`qcawifi.sh` 5.4.250 增加了 QCN6432 支持、`qcawifi-legacy`、
`wifi_fw_mount` 等），全是闭源栈内部逻辑。

`set_default_country()` 两份**逐字相同**：默认 `iwpriv setCountryID 840`（US），
走 QCA 私有 `regdb.bin`，**不是 cfg80211 法规域**——这条不能搬到开源 ath11k
（我们 r29.65bm 已按本仓 6.18 线口径写 `country CN`）。

## 三、「能否采纳」的确定答复

**没有新的可采纳项。** 上一轮（r29.65bm）已经从这套闭源栈搬出唯一能跨栈落地的
配置口径：`option country 'CN'` + `iw reg set CN`。本份 5.4.213 提供的是
**取证价值**：与 5.4.250 互证同一套资产，彻底排除「是不是 5.4.213 藏了一张
好功率表没提出来」这个假设。

三次跨栈搬运实机全判负（`native` 重启 / `hybrid` #23 无限重启 /
`oem-vs010-5.4` `Invalid regulatory domain` → `regd -22` → wlan1 不存在），
原因是 5.4.164 开源 ath11k + 2022 Q6 按整体一致性解析 2.7 布局 CTL/regdomain 区。
**BDF / regdb / q6_fw / `.ko` 一律不搬。**

真要复现这份信号，只能刷回它本身（5.4.213 内核 + 闭源 `wifi_3_0.ko` 全套 +
2.5 BDF + `regdb.bin` + QCA 私有 country 840），代价是整个 5.4 定制层
（UBNT 三界面 / WDS 桥 / 无线搜索 / 238 包 / 63 项注入 / 开机绿灯）全部没有。

## 四、清单

`MANIFEST.sha256` 逐份 sha256 + 字节数。8 份纯留档，
🔴 **不进 `files.manifest`、不进 rootfs、不进任何编译 step**。
