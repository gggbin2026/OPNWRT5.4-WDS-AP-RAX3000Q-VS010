# 3000D-CI（CMCC MR3000D-CI）· 板级核验留档

> VS010-5.4 r29.65p · **三机型一起核验**，但必须如实标出上游覆盖边界。

## 硬件（用户口述 + OpenWrt main 正式 DTS 交叉印证）

| 项 | 值 |
|---|---|
| SoC | IPQ5018 + QCN6102/QCN6122 |
| 内存 | **512 MiB DDR3L**（VS010 / 3000Q 是 256 MiB） |
| Flash | 128 MiB SPI-NAND（GD5F1GQ5 / DS35M1GA 系） |
| 交换 | QCA8337，4×RJ45 |
| 无线 | 11ax 双频，独立 FEM |

## 🔴 直系上游覆盖边界（最重要）

**直系上游 `FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e` 树里没有 3000D-CI，也没有 VS010**：
只有 `cmcc_rax3000q` 的 DTS + 2 个 BDF（`git ls-tree` 实证）。所以：

- 3000Q → DTS / BDF **与上游逐字节一致，0 差异**，无需修
- VS010 / 3000D-CI → 属**上游未覆盖的定制层**，其 DTS/BDF 只能来自实机 FDT / 上游系字段字典，
  不能写成「从直系上游拉取」。这是事实，不粉饰。

## 当前 5.4 档怎么来的（r29.65n）

`target/inject-3000d-ci.py` 把 6.x 线（`H3C-Magic-NSS` / OpenWrt main）的
`define Device/cmcc_mr3000d-ci` backport 成 5.4 QSDK 语法：
- DTS 复用 VS010 板级改 `model` / `compatible`（**LED 33/31、按键 34、reset 26 是 VS010 的，不是本机真值**）
- 2 个 BDF = `board-cmcc_rax3000q.{ipq5018,qcn6122}` 逐字节复制
  - 依据：6.x `11-ath11k-caldata` 里两机型 ART 偏移同为 `0x1000` / `0x26800`；用户口述硬件基本一致
  - 🔴 **未实机确证**：FEM / 功率表可能不同，必须备份本机 ART 才能定论
- 512M：`CONFIG_ATH11K_MEM_PROFILE_512M=y` + DTS `reserved-memory` `0x3b00000` 分支

## r29.65p 补的核验修复

| 缺口 | 处理 |
|---|---|
| DTS GPIO/LED/按键/reset 抄了 VS010 | 新增 **`ipq5000-mr3000d-ci-oem.dts`**（按 OpenWrt main 真值：LED 30/46 高有效、按键 27/38、QCA8337 reset 39、MAC ART `0x0/0x6/0xc/0x12`），由 `apply-3000d-ci-oem.py` **可选开关**启用；默认档不动，避免无 TTL 实机试刷变砖 |
| BDF 复用无确证 | 核验日志给出 sha256 对照 + caldata 偏移依据；`collect.sh` 采集本机 ART 后回填 |
| 上游无 `ATH11K_MEM_PROFILE` 符号 | 切上游后该符号不被识别 → 降级为注释，512M 由 DTS reserved-memory + 运行期 `mem-check` 自适应承担（都不判红） |
| 编译源不是上游 | r29.65p 起 `REPO_URL` 切直系上游 R1，锁 `ec46e0e` |

## 刷前必读

🔴 **3000D-CI 仍是实验档**：21 分区 / 双 rootfs / U-Boot 密码未适配，复用 3000Q 板级 + BDF；
首次试刷 TTL 串口在手边，只看 `DRAM:`（应 512 MiB）/ `mtd` / `Memory:` 三行。
🔴 **网口 ping 不通排查**：本机 DHCP 服务端全模式永久关 → 电脑静态 `172.10.10.10` /
`255.255.252.0` / 网关 `172.10.10.241`；不通先换口，再 `echo 0 > /etc/vs010/lan4` 一秒回退。


## r29.65z · 本机 ART 已备份并实证（只读，不改编译链）

用户已把 3000D-CI 本机 ART 上传，归档于
`vs010-custom/reference/art-backups/3000D-CI_ART.bin`（1 MiB，sha `14e696519cc1fb4c8033544e5f061029b6258328dd273b6d96393fd707c34794`）。

| 实测 | 结论 |
|---|---|
| 2.4G `@0x1000, 0x20000` / 5G `@0x26800, 0x20000`，头 `01000404` | 与 `12-vs010-caldata` 偏移**逐项一致**，无需改 caldata |
| MAC 槽 `0x0/0x6/0xc/0x12` 本机有效 | 与 OEM DTS 注释一致，无需改 MAC 提取 |
| 🔴 两段尾标 `18040003` = RAX3000Q；VS010 是 `18045895` | **3000D 校准属 3000Q 系，不是 VS010 系** → 更不该复用 VS010 的 GPIO/switch 私有参数；`ported-3000d-5.4` 方向合理但仍未实机验证 |

⚠️ **ART 验不了** 5.4 闭源栈是否接受 6.x payload BDF、FEM/功率表是否匹配、长稳。
**BDF ≠ ART**，逐机校准仍从本机 mtd 实时取；这份备份只作本机救砖，禁止跨机刷入。
分区表 / 512M / 双槽 rootfs 仍**待 3000D 实机串口 `cat /proc/mtd`**，不因 ART 到货而改档。
