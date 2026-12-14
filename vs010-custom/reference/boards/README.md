# 🗂️ 三机型板级资产备份库（VS010 · RAX3000Q · MR3000D-CI）

> **r29.65u 真拉取入库**：DTS / BDF / Device 定义 / caldata 共 **23 份**，
> 已按 commit 锁定并逐份算好 sha256 → `MANIFEST.sha256`。
> 🔴 **文件已经在仓库里，将来直接用，不用再下载。**
> 🔴 **这是只读备份，不参与编译**：不进 `files.manifest` 63 项、不改 FROZEN54 12 项、
> 不动 `.config` / DTS / BDF / workflow 一字。

## 四条源（commit 锁死，可长期复现）

| 代号 | 仓库 / 分支 | commit | 线 |
|---|---|---|---|
| `r1` | `FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e` | `ec46e0e179bc…` | **直系编译源 · 5.4 QSDK / ipq50xx / 32-bit arm** |
| `openwrt` | `openwrt/openwrt @ main` | `60c7bca644dd…` | 官方 6.x / qualcommax / arm64（**参考线**） |
| `fqca` | `openwrt/firmware_qca-wireless` | `4b7ccdeadfc0…`（2026-02-17 合入 MR3000D-CI BDF） | 官方 BDF 仓库 |
| `magic` | `FlyFish-go/H3C-Magic-NSS @ h3c-magic` | `1ccf836b4a64…` | 6.x fork，**VS010 / 3000Q 专属 BDF 在这里** |

🔴 注意 `H3C-Magic-NSS` 默认分支是 **`h3c-magic` 不是 `main`** —— 上一轮按 `main` 找
VS010 DTS 全部 404，这次才找到真身。

## 三机型 × 两条线

| 机型 | 5.4 编译线（真正进固件） | 官方/6.x 参考线（本轮新备份） |
|---|---|---|
| **CUCC VS010** | `vs010/5.4-line/`：实机 FDT 定制层 `ipq5000-vs010.dts`（FROZEN54）+ 一对 5.4 BDF | `vs010/official-6.x/`：`ipq5018-cucc-vs010.dts` + **`CUCC-VS010` 专属 BDF ×2** |
| **CMCC RAX3000Q** | `rax3000q/5.4-line/`：直系上游 `ipq5000-rax3000q.dts`（10465 B，逐字节一致）+ image Makefile + 一对 5.4 BDF | `rax3000q/official-6.x/`：OpenWrt main 与 Magic-NSS 两份 DTS + **`CMCC-RAX3000Q` 专属 BDF ×2** |
| **CMCC MR3000D-CI** | ⚠️ 5.4 编译链**暂无专属**，仍复用 3000Q BDF（实验档，FROZEN54） | `mr3000d-ci/official-6.x/`：`ipq5018-mr3000d-ci.dts` + **`CMCC-MR3000D-CI` 官方 BDF ×2**（131188 B，完整 sha 已核实） |

## 🔴 本次横向比对挖出的关键事实

把 10 个 BDF 逐份算 sha + 抽 `variant` 字符串，结果：

| 线 | 2.4G / 5G BDF | 大小 | variant |
|---|---|---|---|
| **5.4 编译线** | VS010 与 RAX3000Q **同一对文件**（sha 完全相同 `d5e813cd…` / `b6cbcddc…`） | 131156 B | `board-id=36mmm` / `96mmm`（靠**本机 ART** 区分机器） |
| **6.x 官方线** | 三机型**各有专属 BDF**，互不相同 | 131188 / 131240 / 131244 B | `CMCC-MR3000D-CI` / `CUCC-VS010` / `CMCC-RAX3000Q` |

✅ 官方 MR3000D-CI 两个 BDF 的完整 sha 已核实：
`61d81cce410dcc113aee2088bf8c46f481dc1533ec89f93df5c528c4b2360b1a`（2.4G）、
`8f810c5ee16afe84…`（5G，完整值见 `MANIFEST.sha256`）——与上一轮给的截断值完全一致。

→ 所以「最新最全最优」指的是**6.x 官方线给每机型单独做了 variant BDF**；
我们 5.4 线是 QSDK 闭源栈共用 board-2.bin + 逐机 ART 校准，是**另一套机制**，不是缺文件。

🔴 **3000D-CI 编译链现在复用 3000Q BDF，按 FROZEN54 本轮仍不替换**。
理由：6.x qualcommax arm64 与 5.4 ipq50xx 32-bit 的 DSA/QSDK 交换、分区、NAND ECC、
内存预留都不同；且官方 BDF 的 `variant=CMCC-MR3000D-CI` 要配合对应 DTS 的
`qcom,ath11k-calibration-variant` 才生效 —— 单独换 BDF 反而可能让无线起不来。
要正式接入必须单独一轮：改 DTS + caldata + 注入脚本 + 实机验证，不能直接 cp。

## ⚠️ 「最新 / 最全 / 最优」的如实边界

- ✅ **最新**：锁定到 2026-12-05 能取到的四个源 HEAD；不是「永远最新」，
  将来上游更新了跑一次 `--refresh` 即可。
- ✅ **最全**：三机型 × 两条线 + Device 定义 + ipq-wifi Makefile + caldata；
  OpenWrt 官方**没有** `cucc_vs010` 机型（其 `qualcommax/dts` 32 份 ipq5018 DTS 里无 VS010），
  VS010 的 6.x 资产只存在于 `H3C-Magic-NSS` fork —— 这一条如实写明，不编。
- 🔴 **最优 ≠ 直接可编译**：6.x 的 DTS/BDF **不能塞进我们 5.4 编译链**
  （arm64 DSA ↔ 32-bit QSDK ess-switch、`qcom,smem-part` ↔ `ubi.mtd=rootfs`、
  ECC step-size 都不同）。真正编译用的是 `5.4-line/`，其余是长期备查/救砖/移植参考。
- 🔴 **BDF ≠ ART**：BDF 是板级通用数据；ART 是**逐机校准 + 本机 MAC**，
  只能从你自己机器 `0:art` 提取（`0x1000`/`0x26800` 各 `0x20000`；MAC `0x0/0x6/0xc/0x12`）。
  **BDF 补不了丢失的 ART**，前一轮两份实机备份各自留好。

## 将来怎么用

```bash
# 平时：什么都不用做，文件就在仓库里
python3 vs010-custom/reference/boards/fetch-board-assets.py --check
#   → 离线逐份校 sha256 + 大小，23 项全一致即 PASS，不联网、不下载

# 只有想跟进上游新版本时：
python3 vs010-custom/reference/boards/fetch-board-assets.py --refresh
#   → 按锁定 commit 重拉 14 项；有变更会打印新旧 sha，人工核对后再更新 MANIFEST
```

🔴 `--refresh` 只写本目录，**绝不改编译链**。若要把新版板级文件接入固件，
必须单独一轮走 `check-upstream-before-build.py` → FROZEN54 核验 → 实机验证。

## 目录

```
vs010-custom/reference/boards/
├── README.md  MANIFEST.sha256  fetch-board-assets.py
├── vs010/{5.4-line,official-6.x}/README.md
├── rax3000q/{5.4-line,official-6.x}/README.md
├── mr3000d-ci/official-6.x/README.md
└── common/    # ipq-wifi Makefile / ipq50xx.mk Device 定义 / 两份 caldata
```

🟢 编译链零改动：238 包 / FROZEN54 12 项 / manifest 63 / build 23 step /
6 job·12 份 / workflow 全文一字未动。


---

## 🧩 VS010-5.4 r29.65v · 官方专属 BDF 编译期接入（三档开关 · 全容错 · 运行期诊断）

- **用户要求**：把 r29.65u 拉到的三机型专属 BDF「编译进新固件」，修完仓库文件后出包。
- **接入方式**：新增 workflow 输入 **`board_bdf`**，三档
  `stable`（零改动 / 一键回退）/ **`ported-3000d-5.4`（r29.65x 默认 · 5.4 移植版）** /
    `official-3000d`（6.x 原文件实验档）/ `official-all`。
  编译期 `apply-official-bdf.py` 内联在 `DIY part 2` 末尾（**不新增 step，build 仍 23**），
  从 **`vs010-custom/reference/boards/` 唯一备份源**读二进制 cp 进
  `package/firmware/ipq-wifi/board-*`，🔴 **不进 `files.manifest` 63 项、
  不在 sourcebuild 留第二份副本** → 满足「注入配置不重复」。
- 🔴 **默认只给 3000D-CI 换**：VS010 / RAX3000Q 的 5.4 共用 BDF + 本机 ART 校准
  已实机验证无线能起，换 6.x variant 反可能起不来；3000D-CI 本来就是
  「复用 3000Q BDF 的实验档」，最该换、风险面最小。`official-all` 留给想全试的人。
- 🛡 **保证「编译不因这次改动判红」**：脚本先备份源码树 6 份现有 BDF，
  预检（头 `QCA-ATH11K-BOARD` / 131188·131240·131244 B / variant）或落位任一异常
  → **自动还原 stable + `::warning::` + exit 0**；顶层再兜一层。
  ⚠️ 这保证的是「CI 不挂」，**不是替真实 `make` 打包票**（沙盒没跑 make）。
- 🆕 **运行期 `vs010-bdf-check`**（编译期装入 `usr/sbin/`）：
  只读打印 6 份 `board-2.bin` 的 sha/头/variant、`/sys/class/ieee80211`、
  `MemAvailable`/`SUnreclaim`/`Slab`、`logread` 的 oom/panic/board data 失败、
  `accelerated_count`、`retry_pct`；🔴 **不 reload、不写 uci、不跑 WDS/STA 口 `iw link`**
  （上游 Issue #11 自旋死机）。
- 🔴 **如实边界（必须看）**：官方 BDF 属 **6.x qualcommax 线**，5.4 QSDK 闭源 wifi 栈
  是否识别 `variant=CMCC-MR3000D-CI` **未实机验证**；
  **长时间不卡不死机、速度快无法保证**，只能靠 7 天浸泡（每 6h 采
  `MemAvailable` / `SUnreclaim` / `loadavg` / 零 oom / `accelerated_count` 随打流增长 /
  `retry_pct` 不飘）。刷前 **TTL 115200n8 3.3V** 在手边，U-Boot `netpower`。
  无线起不来 → Actions 重编 `board_bdf=stable` → `sysupgrade -c` 回退。
- 📝 根 README / 入口 / 总日志 / 下载页简介同步：档位表、刷后诊断、回退方法、
  **BDF ≠ ART**（逐机校准 + 本机 MAC 仍从 `0:art` 取，前一轮实机备份各自留好）。
- 🔴 网口 ping 不通排查按大原则标红保留（静态 `172.10.10.10` / `255.255.252.0`、
  换口、`echo 0 > /etc/vs010/lan4` 回退）。
- 🟢 既有资产一字未动：26 份板级备份 / 238 包 / FROZEN54 12 项 / manifest 63 /
  6 job·12 份 / 三套仿 UBNT 界面 / 出厂 AX / 上游净化三护栏 / 留档 sha `781df06c…`。


---

## 🧩 VS010-5.4 r29.65w · 做出「MR3000D-CI 专用 5.4 内核 BDF」并入库

- **用户要求**：参考 6.x 官方 BDF 等文件，做一个 **3000D 专用 + 5.4 内核能用** 的 BDF 放仓库。
- 🔴 **不是改名复制**。真解析 `board-2.bin` 容器（`QCA-ATH11K-BOARD`，
  `u32@0x18` 低 16 位 = 头长度）后确认：
  | 线 | 头 | 匹配键 | 板数据区 |
  |---|---|---|---|
  | 5.4 | `0x38` → data@`0x50` | `qmi-board-id=36`/`96`，**单 entry、无 variant** | 131076 B |
  | 官方 6.x 3000D | `0x58` → data@`0x70` | `qmi-board-id=255` **+** `variant=CMCC-MR3000D-CI` | 131076 B |
  5.4 QSDK 闭源 ath11k **既不认 255、也不读 DTS 的 `qcom,ath11k-calibration-variant`**
  → 直接塞官方原文件会「找不到板数据」。这正是 65v `official-3000d` 档必须标红的根因。
- ✅ **移植做法**：`5.4 已验证容器头 [0x00:0x50]` + `官方 3000D payload [0x70:]`（131076 B
  **逐字节保留**，独立 FEM / 功率表）= **131156 B**，与 5.4 线大小完全一致；
  匹配键回到 `board-id=36`/`96`，**不依赖任何 DTS 属性**。
- ✅ 顺带实证：官方 6.x **RAX3000Q** 的 ipq5018 payload sha `e9254b38…`
  与 5.4 共用 BDF **完全相同** → 「6.x 专属」主要靠 `variant=` 选条目；
  但 **3000D payload sha 确实不同**（`07960d4e…`/`9b04a498…`），是真专属数据。
- 🆕 `mr3000d-ci/5.4-line/`：`board-cmcc_mr3000d-ci.{ipq5018,qcn6122}` 两份 +
  `build-3000d-5.4-bdf.py`（`--check` 离线逐字节校验 / `--build` 幂等重生成，**不联网**）
  + `README.md`。加入 boards 备份库 MANIFEST（30 份）。
- 🆕 Actions `board_bdf` 第 4 档 **`ported-3000d-5.4`**（**r29.65x 起已设为默认**）：
  只给 3000D-CI 换移植版，VS010 / 3000Q 完全不动；下载页加档位表与原理说明。
- 🔴 **如实边界**：**未实机验证** —— 5.4 栈是否按 36/96 找到条目、是否接受 6.x payload
  的结构，只能刷机确认；沿用 36/96 的依据是 5.4 编译链本来就用 3000Q BDF 给 3000D 用。
  **BDF ≠ ART**，逐机校准仍从本机 `0:art` 取，前一轮实机备份各自留好。
  刷前 TTL `115200n8 · 3.3V` 在手边；无线起不来 → 重编 `board_bdf=stable` 回退。
- 🔴 网口 ping 不通排查按大原则标红保留（静态 `172.10.10.10` / `255.255.252.0`、
  换口、`echo 0 > /etc/vs010/lan4` 回退）。
- 🟢 既有链路一字未动：65v 三档行为 / 26 份备份 / 238 包 / FROZEN54 12 项 /
  manifest 63 / build 23 step / 6 job·12 份 / 出厂 AX / 留档 sha `781df06c…`。


## r29.65z · 逐机 ART 备份（独立于本备份库）

`vs010-custom/reference/art-backups/` 存放 3000D-CI 与第二台 VS010 的本机 ART
（**逐机唯一、含 MAC、只读、不参与编译**），另有自己的 `MANIFEST.sha256` 与
`verify-art-backups.py`。本目录 `MANIFEST.sha256` 仍是 **30 份板级资产**，不混入 ART，
避免 `fetch-board-assets.py --check` 与 65w/65x 断言连锁判红。
