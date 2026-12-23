# 可选真值档（默认不接入编译）

`ipq5000-mr3000d-ci-oem.dts`（14782 B）是 **MR3000D-CI 专属 OEM 真值 DTS**，来自老仓
`vs010-custom/sourcebuild/target/ipq50xx/`，字段取自 OpenWrt main 正式
`ipq5018-mr3000d-ci.dts`（6.x 线），但保留 5.4 QSDK 的 ess-switch / Q6 / nss-dp 语法。
与本仓现行 `assets/dts/ipq5000-mr3000d-ci.dts`（14303 B，R231 后）的差异：
LED GPIO 30/46 高有效、按键 27/38、QCA8337 reset 39、MAC ART 0x0/0x6/0xc/0x12。

🔴 **默认不启用**：老仓标注「未实机验证，仅由 `apply-3000d-ci-oem.py` 显式开关启用」。
擅自替换会让开机绿灯 / 按键 / 交换 reset 的 GPIO 全变，故只作留档与以后实机确认用。
`stage-local-board-assets.py` 只认 `assets/dts/` 根下 3 份主 DTS，本目录不参与兜底落位，
也不参与 `apply-led-dts-mode.py` 的 LED 归一。

## 现行三机型 DTS 本来就各自独立（编译不同的 DTS）

| 机型 | 主 DTS（编译树真源） | 说明 |
|---|---|---|
| cucc_vs010 | `assets/dts/ipq5000-vs010.dts` | CUCC VS010，16 分区 UBI 档 |
| cmcc_rax3000q | `assets/dts/ipq5000-rax3000q.dts` | CMCC RAX3000Q，绿灯 label `led_status_green` |
| cmcc_mr3000d-ci | `assets/dts/ipq5000-mr3000d-ci.dts` | CMCC MR3000D-CI，ART 偏移与 6.18 fork 一致、不写死 memory@ |

三份 model / compatible / GPIO / 分区注释互不相同，护栏强制 sha 两两不同（防谁把三份统一成一份）。
机型专属 BDF 在 `assets/boards/<机型>/5.4-line/`，与 DTS 分开管理。

## 用户提到的 mtd / ART 文件在哪

老仓 `ATR文件/` 下是**分区转储备份，不是 DTS 也不是 BDF，不进编译**：
- `ATR文件/wifi_fw/3000d-ci-mtd18_wifi_fw.bin`（3000D-CI 的 mtd18）
- `ATR文件/wifi_fw/VS010-mtd19-wifi_fw.bin`（**mtd19 是 VS010 的**）
- `ATR文件/wifi_fw/RAX3000Q-mtd20-wifi_fw`（3000Q 的 mtd20）
- `vs010-custom/reference/art-backups/3000D-CI_ART.bin` / `3000D-CI(IPQ5000)_ART.bin` 是 1 MiB ART 分区备份（逐机校准 + MAC）
- 老仓 BDF 真源在 `vs010-custom/reference/boards/mr3000d-ci/5.4-line/`（5.4 移植专属档），
  官方 6.x 原文件在同目录 `official-6.x/`（131188 B，只留档不接 5.4 编译）
