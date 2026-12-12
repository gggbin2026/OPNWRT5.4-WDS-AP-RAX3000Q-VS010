# VS010 5.4.164 专用 BDF · 编译交付包

**编译好了，但先别刷。** 这一句必须放最前面：你这个仓库自己的 workflow 已经把「换 VS010 专用功率表」这条路**实机判负并默认回退**了（r29.65bk），原因是刷后 5G 注册失败。包里 A/B/C 三组文件全部齐备、全部可离线复现校验，但用途不同，别拿错。

---

## 1. 一句话结论

| 组 | 是什么 | 能不能刷 |
|---|---|---|
| **A · 默认回退档** | 5.4.164 编译链现在真正在用的 `board-2.bin`（`d5e813cd` / `b6cbcddc`），双 radio 全 up | ✅ 当前默认，信号一般但不崩 |
| **B · 好固件源** | 用 `Nwrt-QSDK12.2-2024-04-16...factory.bin`（5.4.213 闭源 cnss2）rootfs 里的 VS010 BDF 编译的 8 份，仓库 `xorfix-oem-54/` 原样产物 | 🔴 仓库 r29.65bk 实机判负，**仅留取证，勿选** |
| **C · MTD19 源** | **你点名的 `ATR文件/wifi_fw/VS010-mtd19-wifi_fw.bin`** 现场解包后编译出来的 4 份 | 🔴 未实机验证、风险最高，**仅留取证** |

**B 组判负原文**（`.github/workflows/vs010-build.yml` 第 49 行）：

> `r29.65bk 实机判负订正：默认已回退 false。bj 的 oem-vs010-5.4 刷机后 5G(qcn6122) 报 Invalid regulatory domain detected / regd update -22 / failed register the radio with mac80211，wlan1 不存在，WDS 完全无法桥接；换功率表这条路在 5.4 Q6 上判负。下面两档仅留作取证，勿选`

---

## 2. 三条线为什么不能混（这是整件事的关键）

| 来源 | 文件 | 固件栈 / Q6 | `@493` | 判定 |
|---|---|---|---|---|
| **5.4.164 编译基底** | `boards/vs010/5.4-line/board-cucc_vs010.*` | 开源 ath11k + `WLAN.HK.2.7.0.1` | **5 / 3** | ✅ 5.4 壳合法值 |
| **好固件 rootfs** | `Nwrt-QSDK12.2-2024-04-16-...-cucc_vs010-factory.bin` | 5.4.213 闭源 cnss2 + `qca_ol` | **0** | B 组功率表源 |
| **你的 MTD19 卷** | `ATR文件/wifi_fw/VS010-mtd19-wifi_fw.bin` | `WLAN.HK.2.5.r4-00745`（`fw_version.txt` 实测） | **6** | C 组功率表源 |

仓库 `ATR文件/` 里确有两份 VS010 好固件：`Nwrt-QSDK12.2-2024-04-16-...-cucc_vs010-factory.bin`（B 组源，5.4.213 闭源 cnss2 线）和 `Nwrt-2025-01-01-...-cucc_vs010-factory.bin`（QSDK 12.5 / 5.4.250 线）；`reference/oem-20250101/` 是后者的 wifi_fw 提取件。`ATR文件/wifi_fw/` 下另两份是 3000D 的 mtd18、RAX3000Q 的 mtd20 卷，**不是 VS010 的**。真正属于 VS010 的 mtd19 就是本包 C 组用的这一份。

实测数据（本包离线复算）：

```
mtd19/bdwlan.b10          sha d7b80fd8a5f0776a  @493=6  XOR=0xffff
mtd19/qcn6122/bdwlan.b60  sha 6828f0d986aa867b  @493=6  XOR=0xffff
好固件 rootfs bdwlan.b10  sha e467a62c28eff2db  @493=0  XOR=0xffff
5.4 基底 ipq5018          sha d5e813cd0e523fff  @493=5  XOR=0xffff
5.4 基底 qcn6122          sha b6cbcddc3395d0f5  @493=3  XOR=0xffff
```

🔴 **MTD19 里那份 `bdwlan.b10` 的 sha `d7b80fd8`，正是仓库 r29.65aw / r29.58 判「6.x 官方 VS010 BDF 不搬」的同一份**：2.5 布局、`@493=6`。直接改名成 `board-2.bin` 塞进 5.4.164，Q6 2.7 解析天线链段会触发

```
phyrf_bdf.c:6245 Assertion axis_value == ANTENNACHAIN_AXIS_Z failed
→ remoteproc crash → BUG() → Kernel panic → 3 秒重启循环
```

所以「编译」不是改名、也不是格式转换那么简单，而是**只取它的功率表段，套进 5.4 已验证壳**。

---

## 3. 编译规则（B/C 两组都按这个生成，离线可复现）

```
1. 5.4 容器头 84 B（QCA-ATH11K-BOARD + qmi-board-id=36/96）→ 原样保留
2. body 前 1024 B 结构区、@493（ipq=5 / qcn=3）、MAC 占位 0xe–0x13 → 100% 保持 5.4 原值
3. body[1024:] 板级/功率表段 → 换成来源 BDF
     partial：只缝长度 ≤2 B 的散点差异（风险最低）
     full   ：整段替换（最接近源固件，风险略高）
4. body[0xa] 的 16-bit 校验 → 重算 C = XOR(其余所有 16-bit little-endian words) ^ 0xffff
5. 输出 131156 B，且 XOR(body) == 0xffff
```

第 4 步最容易漏：仓库 r29.32 / r29.44 的 `hybrid` 档就是换了功率表没重算 checksum 才无限重启。

**本次复现实证**：

- 跑仓库 `build-vs010-oem-bdf.py --emit` → `--check`：**PASS**，8/8 产物与线上 `xorfix-oem-54/` **逐字节一致**。
- `VS010-mtd19-wifi_fw.bin` 是 SquashFS 4.0 xz，`unsquashfs` 解出 52 个文件；`bdwlan.b10` / `bdwlan.b24` / `qcn6122/bdwlan.b60` / `qcn6122/bdwlan.bin` 四份原始体已留档在 `D_源码与工具/mtd19-原始BDF/`。
- C 组 4 份按同一规则现场生成，`@493=5/3`、`XOR=0xffff`、不带入本机 MAC。

---

## 4. 文件清单

```
A_默认回退档_5.4已验证/
  board-cucc_vs010.ipq5018      2.4G，sha d5e813cd…
  board-cucc_vs010.qcn6122      5G，  sha b6cbcddc…

B_编译产物_好固件源_仓库8份/
  board-cucc_vs010.{ipq5018,qcn6122}.{b10,b24}.{partial,full}   ← 8 份全档
  可直接落位_oem-vs010-5.4/        ← 2.4G=b24.partial + 5G=b10.partial
  可直接落位_oem-vs010-5.4-full/   ← 2.4G=b24.full    + 5G=b10.full

C_编译产物_MTD19源/
  board-cucc_vs010.{ipq5018,qcn6122}.mtd19.{partial,full}       ← 4 份全档
  可直接落位_mtd19-partial/        ← 用 bdwlan.b10 + qcn6122/bdwlan.b60
  可直接落位_mtd19-full/

D_源码与工具/
  build-vs010-oem-bdf.py          仓库生成器（B 组）
  apply-vs010-oem54-bdf.py       编译期落位脚本（只动 VS010 两份）
  vs010-bdf-check                 刷后诊断
  mtd19-原始BDF/                  从 MTD19 卷解出的 4 份裸 BDF
verify-bdf.py                     本包独立离线校验
SHA256SUMS
```

「可直接落位」目录里的两个文件名就是 `ipq-wifi` 包要的名字，覆盖到源码树 `package/firmware/ipq-wifi/` 即可。

---

## 5. 怎么接进 5.4.164 编译链

**B 组**（仓库已接好，但不建议选）：Actions → `VS010-5.4 · Build 5.4 firmware`

| 输入 | 值 |
|---|---|
| `device` | `cucc_vs010` |
| `vs010_signal_bdf` | `oem-vs010-5.4` 或 `oem-vs010-5.4-full` |
| `board_bdf` | 默认不动 |

落位由 `apply-vs010-oem54-bdf.py` 完成，只替换 VS010 两份，3000Q / 3000D 零影响，预检失败自动回退 stable。

**C 组**（仓库没有对应 profile，需手动）：

```sh
cp C_编译产物_MTD19源/可直接落位_mtd19-partial/*.bin \
   <openwrt源码树>/package/firmware/ipq-wifi/
# 或直接跑落位脚本（把 ASSETS 里路径换成 C 组文件后再编）
python3 D_源码与工具/apply-vs010-oem54-bdf.py <openwrt源码树> --check
```

**一键回退**（任何异常都要能退回去）：

```
vs010_signal_bdf=false 重编 → sysupgrade -c 保配置
产物与基线逐字节一致（A 组）
```

---

## 6. 刷后只读核验与判负症状

```sh
vs010-bdf-check
iw dev | grep txpower
iw reg get | head -6
dmesg | grep -iE 'board|bdf|caldata|phyrf|panic|assert|qmi|regd|Invalid regulatory'
```

**判「好了」**：同位置同客户端 RSSI ≥ +3 dBm、`iw dev` 实际 txpower 不再被压在 20 dBm 附近、iperf3 不劣化、双 radio 全 up、7 天 MemAvailable 不爬升。

**立刻回退**（出现任一条）：
`Invalid regulatory domain detected` / `regd update -22` / `failed register the radio with mac80211` / `wlan1 不存在` / `phyrf_bdf.c` / `Assertion` / `board data download failed` / 少一个 radio / 卡顿死机。

### 先做零风险那一步，别急着换 BDF

```sh
iw reg get          # 若 country 00 / US
iw reg set CN       # 再看 iw dev wlan1 info 的真实 txpower
```

仓库 r29.65bg 明确写过：法规域钳制常是「界面显示 28 dBm、硬件实际 20 dBm」的一大半原因。这一步不碰 BDF、不重编、不刷机。

---

## 7. 如实边界

- **B 组已被仓库实机判负**，C 组连实机都没上过。本包只保证：源数据真实、编译规则可复现、格式五项（头 / 长度 / 匹配键 / `@493` / XOR）全对，**不保证信号变好、不保证不崩**。
- **BDF ≠ ART**。逐机校准与本机 MAC 仍由 `12-vs010-caldata` 从**你自己这台** `0:art` 的 `@0x1000` / `@0x26800` 各 `0x20000` 提取（`qmi caldata downloaded: type: 2` ×2 为实证）。BDF 补不了 ART，别拿别人的 ART 整包刷。
- **6.x 官方 DTS/BDF 不能塞进 5.4 编译链**；`board_bdf=official-*` 那几档是实验，不是本包内容。
- mtd19 卷与 5.4.213 好固件 rootfs 里的 BDF **不是同一份**（前文 sha 对照），别混着当「同一个 VS010 专用 BDF」。
- 首次试刷 **TTL 串口在手边**（115200n8 · 3.3V，别接 1.8V），先单台 `device=cucc_vs010` A/B。
- 沙盒只做了离线提取与编译，**没有实机刷入**；2.5→2.7 字段兼容性、2022 年 Q6 是否接受这些功率数值，只能这台机器定。
