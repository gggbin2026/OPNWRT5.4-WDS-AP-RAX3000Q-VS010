# Nwrt-2025-01-01 好固件 · 只读取证资产（🔴 不参与编译）

来源：`ATR文件/Nwrt-2025-01-01-openwrt-ipq50xx-ipq50xx_32-cucc_vs010-squashfs-nand-factory.bin`
35,127,296 B · UBI image v1 · 268 PEB × 131072 B · LEB 126976 B ·
vol0 = kernel FIT（31 LEB）· vol1 = rootfs SquashFS（235 LEB，1742 文件）

## 内核与栈（解包实证）

| 项 | 实测 |
|---|---|
| FIT 描述 | `ARM OpenWrt Linux-5.4.250` |
| 模块目录 | `lib/modules/5.4.250/` |
| 无线驱动 | **闭源 qca-wifi**：`wifi_3_0.ko` / `qca_ol.ko` / `ipq_cnss2.ko` / `ath_pktlog.ko` / `qca-mcs.ko` / `qca8k.ko` / `cfg80211.ko` |
| 无线包 | `kmod-qca-wifi-lowmem-profile` / `kmod-qca-cnss` / `CUCC-VS010-firmware` |
| 用户态 | `/lib/wifi/qcawifi.sh`、`qcawificfg80211.sh`、`qcawifi_countrycode.txt`（第 45 行 `CN 156`）、`/etc/ath/*.conf` |
| BDF 形态 | **2.5 布局裸档** `bdwlan.b10/b20/b21/b22/b23/b24/bin` + `qcn6122/b50/b60/b90/bb0/bin`，各 131072 B；`@493=0` |
| 配套固件 | `regdb.bin` 24278 B、`qdss_trace_config.bin`、`q6_fw.b00~b26` / `m3_fw.*`（非 `q6_fw.mdt` 格式） |
| 我们的 5.4.164 | 开源 ath11k + mac80211/cfg80211 backports、`board-2.bin`（2.7 布局，body `XOR=0xffff`、`@493=5/3`）、`IPQ5018/q6_fw.mdt`、`WLAN.HK.2.7.0.1-01744` |

## 🔴 为什么这些文件不能修 5.4.164 的信号

1. **内核版本不同**：5.4.250 / 5.4.213 的 `.ko` 带各自 vermagic，5.4.164 加载不了。
2. **驱动 ABI 不同**：闭源 `wifi_3_0` + `cnss2` 走 `wlanconfig` / `acfg`；开源 ath11k 走 `iw` / cfg80211，两套 BDF 解析路径完全不同。
3. **BDF 布局不同**：2.5 裸档 `@493=0` vs 2.7 容器档 `@493=5/3`，且 body 校验规则不同。
4. **Q6 固件不同**：`q6_fw.bXX` 与 `q6_fw.mdt` 是两套打包，且版本一老一新。

之前 `native` / `hybrid` / `oem-vs010-5.4`（含 checksum、`@493`、slot 全补齐）三次实机判负：
无限重启 / `Invalid regulatory domain` → `regd -22` → wlan1 不存在。
**所以本目录 8 份文件纯留档，不进 `files.manifest`、不进 rootfs、不进任何编译 step。**

## ✅ 真正搬出来并能落地的一条：`country CN`

- 本固件 `qcawifi_countrycode.txt` 第 45 行 `CN 156`
- 仓库 `nwrt/files{,.ap,.wds}/etc/config/wireless` 三份全写 `option country 'CN'` + `txpower '28'`
- 仓库 `nwrt/docs/修复日志-全量合并-R1-R79.md` R78.1：**「country 为空时上游 wifi-scripts 把 5G wifi-iface 置 `disabled=1`」**
- 5.4.164 定制层 `vs010-mode` / `vs010-wifi-bringup` **此前零处设置 country** → `country 00`(world) 把 5G 钳到 20 dBm 且 DFS 不可用

r29.65bm 已把 `option country 'CN'` 写进两处真源，并在 phy 注册后补一次 `iw reg set CN`。
**没有搬任何二进制，零新增包 / 零新增常驻 / 零 reload / 不碰 BDF / 不碰 `0:ART`。**

## 清单

`MANIFEST.sha256` 逐份 sha256 + 字节数。8 份资产：

| 文件 | 大小 | 说明 |
|---|---|---|
| `bdwlan.b10` | 131072 | OEM DTB `board_id 0x10` 槽，VS010 专属 |
| `bdwlan.b24` | 131072 | `bdwlan.bin` 同款通用槽（5.4.164 当前编译档 == RAX3000Q 此槽） |
| `qcn6122.bdwlan.b60` | 131072 | 5G 槽 `0x60` |
| `qcn6122.bdwlan.b90` | 131072 | 备用槽 |
| `regdb.bin` | 24278 | QCA 闭源栈法规数据库（开源 ath11k 不读此文件） |
| `qdss_trace_config.bin` | 2130 | 5.4.164 日志报缺的 trace 配置（只影响 dump，不影响信号） |
| `qcn6122.qdss_trace_config.bin` | 1632 | 5G 侧同上 |
| `qcn6122.regdb.bin` | 24278 | 5G 侧同上 |

