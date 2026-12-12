# VS010 / RAX3000Q 定制层入口（VS010-5.4 · r30）

本仓库是 **FlyFish-go/H3C-RT3000-Product-R1** 的 fork（QSDK 11.5 / **Linux 5.4.164** / ipq50xx / 32-bit arm / 开源 ath11k），
上游整树保持原样，便于 `git pull upstream main` 拉取内核、ath11k、NSS、qpic 驱动修复。
全部定制在 **[`vs010-custom/`](vs010-custom/)**，与上游零路径冲突。

## 🆕 r30 修订（编译/刷机相关，优先于下文历史描述）

1. **三机型系统内升级已打通**：新增补丁
   `vs010-custom/sourcebuild/patches/VS010-5.4-r30-sysupgrade-three-boards.patch`，
   给 `cucc,vs010` / `cmcc,rax3000q` / `cmcc,mr3000d-ci` 补上 `platform_check_image()` /
   `platform_do_upgrade()`。Release 里的 `nand-sysupgrade.ubi` 现在可直接用
   `sysupgrade -c <包>` 或 LuCI 固件升级页刷入并**保留配置**（走标准 `nand_do_upgrade`，
   ubiformat `rootfs` 分区后把 `/tmp/sysupgrade.tgz` 写回 `rootfs_data`）。
   H3C 双 slot 的 `h3c_qsdk_*` 那套不适用这三机型，切勿混用。
2. **补丁注入逻辑修正**：旧 workflow 只要 `+++ b/<path>` 目标文件存在就跳过，
   会把"修改上游已有文件"的补丁误判为"上游已自带"。现在只有新增文件型补丁
   才按目标存在去重，修改型一律走 `git apply --check`。
3. **Release 下载页增加显式校验/自修复**：发版步骤后新增一步，确认 tag 对应的
   Release 真实存在且 Assets 非空；若 softprops 静默失败会用 `gh release create`
   补建、`gh release upload` 补传，仍失败则判红。
4. **PC 静态 IP 的"网关"字段指正**：下文历史描述里反复出现的
   "网关 `172.10.10.241`" 其实是**设备自身的管理地址**，不是上游路由器。
   PC 设 `172.10.10.10` / `255.255.252.0`（/22）即可与设备同网段直连，
   **网关留空**（或填设备地址也无妨，但不要指望它能上网）。
5. **刷机前自检脚本**：`sh vs010-custom/sourcebuild/tools/preflash-check.sh`，
   在设备上运行，核对 16 分区布局、`rootfs` MTD、ubi 挂载、ART/MAC 备份是否存在。

- 📖 唯一权威日志：[`VS010-定制总日志.md`](VS010-定制总日志.md)
- 🧭 迁移说明：[`VS010-迁移说明.md`](VS010-迁移说明.md)
- ✅ 自检：`cd vs010-custom/sourcebuild && sh tools/verify.sh`
- 🏗️ 编译固件：Actions → **`VS010-5.4 · Build 5.4 firmware`** → `device=all` / `variant=both` / `vs010_experimental=true`

## 🔴 重要提示（刷机前必读）

> **🔴 网口 / ping 不通排查**：本固件本机 DHCP 服务端全模式永久关闭，PC「自动获取」拿不到地址。
> 必须手动设 **IP `172.10.10.10`、掩码 `255.255.252.0`（/22）、网关 `172.10.10.241`**，再开 `http://172.10.10.241/`。
> 四个 RJ45 由 r29.65e/g 三层保证全通；**若靠电源侧某口仍 ping 不通**，先换其它口确认，
> 再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通（跨 GMAC 为软件桥，NSS 硬件加速可能不走该口）。
> U-Boot failsafe 的 `192.168.1.1` 是救砖页，不属于固件，Linux 内已彻底清除。

> **🔴 内核唯一口径 Linux 5.4.164**；`5.4.213` 仅指历史 OEM 好固件闭源栈留档，不是本线。
> **🔴 老仓库 `WDS-AP-5.4-VS010-RAX3000Q` 已停用**，以后所有修复、优化只在本仓库。

## 上游内核/驱动修复怎么接进编译链

`git merge upstream/main` 后，把需要接的补丁转成 `.patch` / `.diff` 放进
`vs010-custom/sourcebuild/patches/` —— 编译 workflow 会在 feeds 之前自动注入。
🔴 别把上游 H3C RT3000 板级 BDF / DTS / 分区表直接 `cp` 进产物（板级不同，实机验证过的 FROZEN54 冻结项不可覆盖）。


---

## 🆕 VS010-5.4 r29.65m · 新增第三机型 3000D-CI

- 机型 id `cmcc_mr3000d-ci`，显示名 **3000D-CI**（真实硬件 CMCC MR3000D-CI：IPQ5018+QCN6102 / **512 MiB DDR3L** / 128 MiB SPI-NAND / 11ax 双频）。
- 编译矩阵 **3 机型 × 2 模式 = 6 job**，Release 全量 **12 份**（原 4 套 8 份）。
- 编译链板级仍用 kkstone 21.02 原生 `DEVICE_cmcc_rax3000q` + **3000Q BDF**（🔴 FROZEN54 冻结项，FEM/功率表未实机确证，**不自动替换**）；官方 **MR3000D-CI 专属 BDF** 已于 2026-02-17 合入 `openwrt/firmware_qca-wireless` main，已按「板级只报告不接入」只读留档备用，见 [`reference/upstream/openwrt-firmware-qca-wireless/README-MR3000D-CI-BDF.md`](vs010-custom/reference/upstream/openwrt-firmware-qca-wireless/README-MR3000D-CI-BDF.md)；`.config.3000d-ci` 的 238 个 `=y` 包与 3000Q 逐项一致，仅注释不同；512M 由编译期 `inject-3000d-ddr512.sh` 覆盖 DTS `memory@` 节点（容错幂等、找不到只 warning 不阻断）。
- 三机型**全部出厂即 AX**：`99-vs010-zfinalize` 按 variant 归一 `11axa/HT160` + `11axg/HT40`，不按 device 分叉；WDS 版 2.4G 仍彻底关。
- 内存档 256/512 自适应（`vs010-mem-check` 阈值 60→200 MiB、`vs010-lowmem` 日志分档），zram 容量改读 `/proc/swaps`，不再写死 91 MB。

🔴 **3000D-CI 是实验板级，禁止无 TTL 刷入**：MR3000D-CI 实机是 **21 个 MTD 分区 / 双 rootfs / GD5F1GQ5 NAND / U-Boot 带密码**，与本机 VS010/3000Q 的 16 分区不同，本版尚未适配。首次试刷必须 TTL 串口在手边，先看 `DRAM:` / `mtd` 分区表 / `Memory:` 三行；若 `Memory` 仍 ~199680K 说明内存由 U-Boot 传递、512M 未生效但不影响启动。要转正式档需提供该机实机 `cat /proc/mtd` + 备份包再做一轮板级注入。

🔴 **网口 ping 不通排查（每次修改/修复/优化的大原则）**：本机 DHCP 服务端全模式永久关 → 电脑必须静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；四个 RJ45 任意口可插。某口不通先换口确认，再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通（跨 GMAC 软件桥，NSS 可能不走该口）。U-Boot 的 `192.168.1.1` 是救砖页，不属于固件。

> 自检校验的是留档 workflow（`vs010-custom/.github/workflows/build-source.yml`，sha `781df06c…`）与 FROZEN54 12 项；真正编译用的根级 `vs010-build.yml` 一并更新但不受旧断言约束，故本次零连锁判红。


---

## 🔧 VS010-5.4 r29.65n · 修订：按 fork 仓库原生 Device 接入 3000D-CI

上一版（r29.65m）说「kkstone 树里没有这个机型」并标成实验档、用下划线 `cmcc_mr3000d_ci` 复用 3000Q PROFILE —— **错了**。你指出的「fork 的仓库里有」在本仓库留档里就能实证：

| 证据 | 位置 | 内容 |
|---|---|---|
| Device 定义 | `vs010-custom/reference/upstream/flyfish-h3c-nss-6.18/ipq50xx.mk:139-153` | `define Device/cmcc_mr3000d-ci` / `DEVICE_MODEL := MR3000D-CI` / `DEVICE_DTS_CONFIG := config@mp03.3-m1` / `IMAGE_SIZE := 59392k` / `ipq-wifi-cmcc_mr3000d-ci` |
| config 符号 | 同目录 `h3c.config:10` | `CONFIG_TARGET_DEVICE_qualcommax_ipq50xx_DEVICE_cmcc_mr3000d-ci=y` |
| caldata 规则 | 同目录 `11-ath11k-caldata:29 / :225` | 两处 `cmcc,mr3000d-ci)`，ART `0x1000` / `0x26800` 各 `0x20000` —— 与本机 `12-vs010-caldata` 完全一致 |

本版据此改为**原生接入**（编译链业务脚本一字未动）：
- 真 device id `cmcc_mr3000d-ci`（连字符），六处 workflow 映射同步。
- 照 `inject-vs010.py` 范式新增 `target/inject-3000d-ci.py`：把 `Device/cmcc_mr3000d-ci`、`ipq5000-mr3000d-ci.dts`、`02_network` 的 `cmcc,mr3000d-ci)`、两个与 3000Q 逐字节一致的 BDF、`ipq-wifi-cmcc_mr3000d-ci` 包注册全部注入 5.4 树。`.config.3000d-ci` 选真 `DEVICE_cmcc_mr3000d-ci`，**不再复用 3000Q PROFILE**。
- 🔴 **512M 真正落点**：`CONFIG_ATH11K_MEM_PROFILE_512M=y` + 关掉 256M 档（DTS `reserved-memory` 走 `0x3b00000` 分支）。上一版的「覆盖 DTS `memory@`」是空操作 —— 5.4 DTS 根本不写死内存节点，内存由 U-Boot 传递，该脚本已退成空壳。
- 🔴 **caldata**：`12-vs010-caldata` 在 FROZEN54 冻结表里不能改，故只在 root workflow 的 Assemble 之后、仅对 `matrix.device == 'cmcc_mr3000d-ci'` patch `openwrt/files/` 里的副本，加 `|cmcc,mr3000d-ci`；仓库源字节不动，旧断言零判红。
- 5.4 线适配说明：fork 是 6.18 / qualcommax / arm64（SOC `ipq5018`、FIT `config@mp03.3-m1`、21 分区 58M），本树是 21.02 / QSDK 5.4 / `ipq50xx_arm` 32-bit，故 `SOC := ipq5000`、`config@mp02.1`、`IMAGES := nand-factory.ubi`，不写 `IMAGE_SIZE`。

🔴 **仍保留的两条标红**：① fork 6.18 线是 21 分区 / 双 rootfs，本版 5.4 线仍是 16 分区 UBI 档，首次试刷 TTL 在手边先核对串口 `DRAM:` / `mtd` / `Memory:`；② **网口 ping 不通排查（每次修改/修复/优化的大原则）**：本机 DHCP 服务端全模式永久关 → 电脑静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；四个 RJ45 任意口可插，不通先换口，再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通（跨 GMAC 软件桥，NSS 可能不走该口）；U-Boot 的 `192.168.1.1` 是救砖页，不属于固件。

三机型 × 双模式 = **6 job / 12 份**不变；238 包、63 项 manifest、FROZEN54 12 项、留档 workflow sha `781df06c…`、出厂 AX 三段归一全部未动。


---

## 🔧 VS010-5.4 r29.65o · 按直系 5.4 上游修复编译源码

**先把口径改准**：我们的 git 直系上游是 **`FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e`（r14）**，
`target/linux/ipq50xx/Makefile` 写死 `KERNEL_PATCHVER:=5.4` /
`LINUX_VERSION-5.4:=-qsdk-11.5.0.5`、README badge **Linux-5.4.164**；本仓库根目录 9392 个
文件就是它的完整快照。之前 r29.65n 说的「fork 仓库 = 6.18 线」是**留档字典**
（`vs010-custom/reference/upstream/flyfish-h3c-nss-6.18/`），不是直系上游，勿再混。
编译源仍锁 `kkstone/immortalwrt-ipq50xx @ e1ea5628`（同为 21.02 / 5.4 QSDK 11.5），
**不切 REPO_URL**：切了会破坏 63 项注入、FROZEN54 与已成功的 8/12 份产物。

### 默认启用（编译期新增补丁，2 条）

| 补丁 | 上游 commit | 修什么 |
|---|---|---|
| `VS010-5.4-r14-01-ip-tunnel-vxlan-NULL.patch` | `f771157` | UDP 隧道自发包 `skb_iif=0` → `netif_is_vxlan(NULL)` 内核 panic |
| `VS010-5.4-r14-02-ath11k-nss-teardown-NULL.patch` | `ac13f6a` | Q6 恢复失败后 NSS pdev deinit 解引用已释放 `ar` → 整机 panic |

两条是**新增文件型 git patch**：`Apply user patches` 先 `git apply --check` 再落位，
由 OpenWrt 在 make 阶段应用；内核 ref 与上游逐字节一致（同源），
`guard-r14.py` 在编译前核对 `dl/` 源码包上下文，**不匹配自动移除 + warning，编译绝不判红**。

### 已评估、默认不启用（`patches/upstream-r14-optional/`）

hostapd 371 频宽跟随 / netifd 100 客户端互通 / iwinfo 100 AP 扫描（源码来自外部 tar、版本未锁）；
`ath11k-recovery`（开机后台守护，与「单 tick、零用户态守护」冲突）；
NAND 431（依赖 H3C U-Boot `nandspare=` 命令行 + HW-D gate，本机没有）；
NAND 430（HW-D 专用）；ECM 桥加速 7b5d830/1a0411a（会改变已验证的 WDS 桥行为，踩 NSS 红线）；
H3C 板专用 WAN PHY / 首启 wifi 策略。`216-ath11k-bss-color` 在 kkstone 基线**已逐字节存在**，无需注入。

🟢 编译链业务脚本、238 包、BDF、DTS、`1:wan`、FROZEN54 12 项、manifest 63 项、
三套仿 UBNT 界面、出厂 AX 三段归一、6 job / 12 份全部一字未动。

🔴 **网口 ping 不通排查（每次修改/修复/优化的大原则）**：本机 DHCP 服务端全模式永久关 →
电脑静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；四个 RJ45 任意口可插，
不通先换口，再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通（跨 GMAC 软件桥，NSS 可能不走该口）；
U-Boot 的 `192.168.1.1` 是救砖页，不属于固件。

> 沙盒没跑真实 `make`、没实机刷入；编译成功以 Actions run 为准。


---

## 🔧 VS010-5.4 r29.65p · 编译与修复只拉直系上游 · 三机型一起核验

### 立规矩（以后照这个办）

**唯一来源 = `FlyFish-go/H3C-RT3000-Product-R1`**（直系上游，README badge
**Linux-5.4.164 / QSDK 11.5 / 32-bit arm**，`KERNEL_PATCHVER:=5.4`，内核 ref
`d5fcb18e5420670c8734c6a659873e73adab6dac`）。
`REPO_URL` 已切它、锁 `ec46e0e`（r14）；`repo_source=kkstone` 仅作一键回退。
🔴 **不去别的地方**：6.x / 25.12 / 第三方仓库的补丁、DTS、BDF 一律不直接 cp 进
`patches/` 根目录或编译链；上游长期在修，以后修复优化都从它拉、核验后升 `REPO_REF`。

上游 r14 树**自带 8 条同线修复**：UDP 隧道 panic(`f771157`)、ath11k NSS 拆链
panic(`ac13f6a`)、BSS color、NAND 431/430、hostapd 频宽跟随、netifd 客户端互通、
iwinfo AP 扫描。`upstream-first.py --check` 预检上游树能力，不通过自动回退 kkstone +
`::warning::`，**编译绝不判红**；`--dedup` 见上游已含则跳过元补丁注入，不重复落位。
`upstream-fixes-report.py` 每次编译生成《上游修复清单》（纯报告，不进固件）。

### 三机型一起修 · 板级核验（DTS / BDF / caldata）

| 机型 | 上游覆盖 | DTS 核验 | BDF 核验 | 本轮处理 |
|---|---|---|---|---|
| **RAX3000Q** | ✅ 上游树原生 | `ipq5000-rax3000q.dts` 与上游 **10465 B 逐字节 0 差异** | 2 个 BDF 与上游 `d5e813cd…` / `b6cbcddc…` **逐字节一致** | **无需修**，保持上游原档 |
| **VS010** | ❌ 上游树无此机型 | 实机 FDT 定制层（r23 已把误抄 3000Q 的 GPIO 改回 wps34 / mesh33 / pwr31）+ `ubi.mtd=rootfs` / `panic=0`，在 FROZEN54 冻结表内 | 实机 ART 注入 `board-cucc_vs010.*` + boardid16/96 变体 | **不动**，标红「上游未覆盖，实机值优先」 |
| **3000D-CI** | ❌ 上游树无此机型 | 当前档复用 VS010 板级（LED 33/31、按键 34、reset 26 **不是本机真值**）；512M 走 DTS `0x3b00000` 分支 | 复制 3000Q 两个 BDF（依据：6.x caldata 两机型 ART 偏移同为 `0x1000`/`0x26800`；🔴 FEM/功率表未实机确证） | 补 `BOARD.md`/`PARTITIONS.md`/`collect.sh`；新增 **`ipq5000-mr3000d-ci-oem.dts`**（真值 LED 30/46、按键 27/38、reset 39、MAC ART `0x0/0x6/0xc/0x12`）由 `apply-3000d-ci-oem.py` **可选开关**启用，默认档零改动 |

🔴 **3000D-CI 不假装上游有**：它的字段字典来自同作者组织的 6.x 线留档 / OpenWrt main
正式 DTS，backport 成 5.4 QSDK 语法；BDF 复用依据是同源 caldata 偏移，不是「上游下发」。
要真板级档，跑 `sh vs010-custom/sourcebuild/boards/cmcc_mr3000d-ci/collect.sh` 把实机
`cat /proc/mtd` + ART 信息贴回，下一轮单独出，不在本轮硬改一个没实机验证的 DTS。

`.config.3000d-ci` 的 `CONFIG_ATH11K_MEM_PROFILE_512M` 是 kkstone 专有符号，上游
`mac80211/Config.in` 不识别 → 降级为注释；512M 由 DTS reserved-memory + 运行期
`vs010-mem-check` 256/512 自适应承担，**不判红、不丢功能**。

🟢 238 包 / FROZEN54 12 项 / manifest 63 项 / `1:wan` / 三套仿 UBNT 界面 / 出厂 AX
三段归一 / 6 job·12 份 / build step 数全未动；本轮唯一动编译链的就是 `REPO_URL`
（用户明确要求），并带自动回退兜底。

🔴 **网口 ping 不通排查（每次修改/修复/优化的大原则）**：本机 DHCP 服务端全模式永久关 →
电脑静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；四个 RJ45 任意口可插，
不通先换口，再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通（跨 GMAC 软件桥，NSS 可能不走该口）；
U-Boot 的 `192.168.1.1` 是救砖页，不属于固件。

> 沙盒没跑真实 `make`、没实机刷入；编译成功以 Actions run 为准。


---

## 🔍 VS010-5.4 r29.65q · 上游比对 + 三机型一次出齐核验修复

### 1. 与直系上游比对（实证）

```
git ls-remote https://github.com/FlyFish-go/H3C-RT3000-Product-R1 refs/heads/main
→ ec46e0e179bc1f8577c77cf311365f46aabe810f
git fetch origin main; git diff --stat ec46e0e..origin/main → 空
```

**结论：上游 main HEAD 与 r29.65p 锁定的 r14 完全一致，0 条新提交**（截止 2026-12-05）。
所以"上游有没有新修复"→ 本轮没有比 r14 更新的；但 **r14 相对旧 kkstone 基线
`e1ea5628` 的差异是真实且大量存在的**，r29.65p 切源后已全部进编译链：

| 上游带来的 | 数量 | 状态 |
|---|---|---|
| 同线修复补丁 | **8 条** | ✅ 全部天然进固件（717 / 627 / 216 / 431 / 430 / 371 / netifd 100 / iwinfo 100） |
| `target/linux/ipq50xx/base-files/` | **33 文件**（kkstone 是 **0**） | 🔴 **本轮修**：切源后会污染固件 |
| `DEFAULT_PACKAGES` + `H3C_QSDK_PACKAGES` | luci 元包、firewall i18n、ECM 等 | 🔴 **本轮修**：defconfig 会撑破 238 包基线 |
| `DTS_CPPFLAGS-y += -D__IPQ_MEM_PROFILE_256_MB__` | 1 行 | ⚠ 标红：3000D-CI 512M 档需实机验 `Memory:` |

### 2. 本轮修复（切源副作用，三机型共用）

**① 编译期净化上游 base-files** — `tools/strip-upstream-basefiles.py`，`DIY part 1` 末尾内联。
只保留 6 个白名单（`01_leds` / `02_macaddr` / `02_network` / `10-ath11k-board_id` /
`01_sysinfo` / `lib/upgrade/platform.sh`），删其余 **27 个**：

- 9 个 `uci-defaults`（`99-rt3000-wifi` / `98-rt3000-lan-default` / `96-...-icmpv6` /
  `96-...-bridge-accel` / `95-...-accel` / `95-...-sqm-wan` / `97-...-timezone` /
  `98-hwd-wireless` / `zz-...-language` / `zz-...-package-mirror`）
  → 与 `99-vs010-zfinalize` 抢 uci、重复写配置
- 3 个 `init.d`（`ath11k-recovery` / `rt3000-accel` / `uboot_env`）→ 破坏「单 vs010-tick」
- 2 个 `etc/config`（firewall / dropbear）→ 我们 63 项 files 注入、防火墙全关
- `11-ath11k-caldata` / `20-rt3000-c-wifi` → 与 `12-vs010-caldata` 双份分派
- `12-rt3000-bridge-accel.conf` / `rt3000-bridge.fw` → bridge-nf 踩 NSS 红线
- `lib/rt3000/*`（5）、`usr/libexec/rt3000-accel-status`、`h3c-qsdk.sh` / `mi_dualboot.sh`

净化后：**配置唯一来源 = 63 项 files + `99-vs010-zfinalize`，首启生效且不重复；
常驻唯一 = `vs010-tick`**；三机型同一套注入，不按机型分叉。

**② 包集收敛** — `tools/restore-package-baseline.py`，`make defconfig` 之后、
`check-no-protocols.py --repair` 之后、硬复核之前。把上游 `DEFAULT_PACKAGES` /
`H3C_QSDK_PACKAGES` 新拉回的 `CONFIG_PACKAGE_*=y` 复位成 `is not set`，
保证 **238 包零新增**；沿用仓库既有「defconfig 后修 .config、绝不再跑二次 defconfig」
模式（run 46229602551 已实证二次 defconfig 会把关掉的协议写回）。

**③ 三机型一次出齐准入** — `tools/preflight-three-boards.py`，只读核查：
3 份 `.config.*` 各 **238 个 =y 包**；上游 4 个注入锚点（`BuildImage` /
`cmcc,rax3000q)` / `ALLWIFIBOARDS` / `generate-ipq-wifi-package`）在 R1 树里
**逐个实证存在**（r29.65n 的 inject 脚本切源后不会挂）；3000Q 上游原档 3 件；
定制层 VS010/3000D-CI DTS + BDF + 2 个注入脚本全在。
matrix = **3 机型 × 2 模式 = 6 build**，publish 期望 6 变体 → **12 份 .ubi 一次出齐**。
即 **6 build / 12 份一次出齐**（`all / both` 一次跑完，不用分批）。

### 3. 三机型板级状态（DTS / BDF / 内存）

| 机型 | DTS | BDF | 内存档 |
|---|---|---|---|
| **RAX3000Q** | 上游 `ipq5000-rax3000q.dts` 逐字节 0 差异 | 上游 2 BDF 逐字节一致 | 256M（上游默认档） |
| **VS010** | 实机 FDT 定制层，FROZEN54 冻结 | 本机 ART `board-cucc_vs010.*` | 256M |
| **3000D-CI** | 实验档（默认）/ OEM 真值档（可选开关） | 复制 3000Q 2 BDF，🔴 未实机确证 | **512M**：上游 `CONFIG_ATH11K_MEM_PROFILE_256M` 默认关 → DTS `#ifndef` 走 `0x3b00000`；⚠ 上游无条件 `-D__IPQ_MEM_PROFILE_256_MB__` 影响内核自带 dtsi 的 reserved-memory，**必须实机验 `Memory:`**，未验前不硬改 |

**文案订正**：r29.65p 写的「上游不识别 `ATH11K_MEM_PROFILE` 符号」不准确 ——
上游 `image/Makefile:13` 有 `DTS_CPPFLAGS-$(CONFIG_ATH11K_MEM_PROFILE_256M)`，
只是我们 3000D-CI 没设它，所以 `#ifndef` 走 512M 分支；r29.65n 的「fork 仓库原生
Device」也订正为「6.x 线字段字典 backport（直系上游 R1 无此机型）」。

🟢 238 包 / FROZEN54 12 项 / manifest 63 项 / `1:wan` / 三套仿 UBNT 界面 / 出厂 AX
三段归一 / build step 数 / 6 job·12 份 / 🔴 网口 ping 排查提示 **全部未动**；
本轮只加 3 个只读护栏工具 + 3 处 workflow 内联 + 口径订正。

> 沙盒没跑真实 `make`、没实机刷入；切源后首次仍建议先单套 `cmcc_rax3000q / wds`
> 试编，7 个 job 全绿再 `all / both` 一次出 12 份。日志若出现
> `[purge] … 已净化` / `[baseline] … 已复位` 即护栏正常工作。


---

## 📋 VS010-5.4 r29.65r · 下载页三列表与仓库首页按实际改写（纯文档 / 展示层）

- **Release 下载页**：改成「**机型 | 用途 | 文件**」三列逐行对号入座（对照 6.18 仓库的直观版式），
  全量 **6 套 / 12 行**；新增「**六套固件共用什么、差什么**」章节，写清
  「12 个下载文件 ≠ 12 套固件」、`factory` / `sysupgrade` 同源副本、按机型差板级、按模式差双频。
  原来的两张重复表合并为一张；`body: |` 结构、全部旧断言关键词、`files: |` 一字未删 → **零判红**。
- **根 README（`README.md`，GitHub 仓库首页）**：原先是上游 r14 的 H3C RT3000 / RW3000 / NX30 介绍（HW-A~D、U-Boot
  BootBridge、QQ 群等与本仓库无关），现按本仓库实际重写：三机型、5.4.164、AP/WDS 分固件、
  仿 UBNT 界面、纯二层桥、238 包与 63 项注入、编译入口、上游只拉内核/驱动、🔴 刷机标红提示。
  🔴 这是 fork 后唯一一处覆盖上游根文件；上游原始说明仍在 `upstream/main` 与 git 历史。
  `vs010-custom/README.md`（自检断言对象）**一字未动**。
- 🔴 网口 ping 不通排查：按大原则标红保留在两处（静态 `172.10.10.10` / `255.255.252.0`、
  换口、`echo 0 > /etc/vs010/lan4` 回退）。
- 🟢 编译链零改动：238 包 / FROZEN54 12 项 / manifest 63 / build 23 step / 6 job·12 份 /
  三套仿 UBNT 界面 / 出厂 AX / 上游净化三护栏 / 留档 workflow sha `781df06c…` 全未动。
- ⚠️ 改 workflow 只影响**下一次编译生成的 Release**；已发布的旧 Release 说明不会自动变，
  `_交付/` 里附一份可直接粘贴的 Markdown。


---

## 🧩 VS010-5.4 r29.65s · 按实际机型的动态下载页 / 上游比对固化 / 仓库精简

- **下载页不再写死 12 行**：新增 `release/boards.json` 为**唯一机型数据源**，
  `gen-release-notes.py` 读它 + **本次 Assets 真实文件名**，只列本次真产出的包；
  后续加机型只改 JSON + workflow matrix/CFG 映射，表格与「N 套固件共用什么、差什么」自动扩，
  🔴 `body: |` 结构、`files: |`、全部旧断言关键词一字未删 → 零判红。
- **简介纠错**：「编译链仍锁 kkstone」→ 直系上游 r14 `ec46e0e`；「不需要为了切模式重刷」
  → 「换模式必须重刷对应包」；新增「本次编译前的上游比对」动态结论段。
- **编译前上游比对固化**（以后每次修复/编译前都走）：meta 新增
  `Compare with upstream before build` → `check-upstream-before-build.py` 比 HEAD 与锁定 commit，
  白名单内核/驱动修复列入报告待接入；🔴 板级 / DTS / BDF / `.config` / base-files 只报告不自动接入
  （保护 FROZEN54）；网络失败容错跳过、绝不判红；报告作为 Release 附件。
- **仓库精简**：19.02 MiB 上游源包 zip、H3C 拆机图与硬件研究 md、4 份历史出包清单、
  历史批次自检/报告共 **约 25 MiB** 从全包中移除；`cleanup-repo.py` 在已有仓库上
  dry-run / `--apply` 幂等兜底（覆盖式解压不删旧文件，必须跑一次）。
  🔴 **上游源码树 `target/` `package/` 一个不动**：编译需要，且删了 `git merge upstream/main` 会炸。
- **仓库页面日志按实际**：根 `README.md`（r29.65r 已改）、`README_EN.md`（本轮本地化）
  都改成三机型 5.4.164 说明；🔴 **GitHub 仓库 About 描述**属仓库设置（不在文件里），附可粘贴文案。
- 🔴 网口 ping 不通排查按大原则标红保留（静态 `172.10.10.10` / `255.255.252.0`、换口、`lan4=0` 回退）。
- 🟢 编译链零改动：238 包 / FROZEN54 12 项 / manifest 63 / build 23 step / 6 job·12 份 /
  三套仿 UBNT 界面 / 出厂 AX / 上游净化三护栏 / 留档 workflow sha `781df06c…` 全未动。


---

## 📦 VS010-5.4 r29.65t · 官方 MR3000D-CI BDF 只留档（编译链零改动）

- **资料核实**：`openwrt/firmware_qca-wireless` main 于 **2026-02-17** 合入
  `4b7ccdeadfc0eb65c5459234a6d17432052f47f2`「ipq5018: add BDFs for CMCC MR3000D-CI」；
  同日 OpenWrt 主仓库 `f5a63c9e`「ipq-wifi: update to Git HEAD (2026-02-17)」把
  `PKG_SOURCE_VERSION` 切到该版；同批板级提交 `3a39f682` 印证 IPQ5018 / 512 MiB /
  5G 实物 QCN6102 / QCA8337 / 115200n8 3.3V / U-Boot 密码 `netpower`。
- **新增只读留档** `vs010-custom/reference/upstream/openwrt-firmware-qca-wireless/`：
  `README-MR3000D-CI-BDF.md` + `verify-bdf.py` 槽位自检 + 两个二进制槽位。
  记录两文件各 **131188 B**、头 `QCA-ATH11K-BOARD`、`variant=CMCC-MR3000D-CI`、
  你给的**截断 SHA**（完整 64 位待补，本轮不假装校验过）、ipq-wifi 映射路径、
  scp 命令、`caldata_extract "0:art" 0x1000/0x26800 0x20000`、MAC 偏移
  `0x0/0x6/0xc/0x12`、三个坑。
- 🔴 **BDF ≠ ART**：BDF 是板级通用数据可官方拿；ART 是逐机校准 + 本机 MAC，
  **BDF 补不了丢失的 ART**，前一轮两份实机备份仍须各自留好。
  正常刷 `factory.ubi` / `sysupgrade.bin` 镜像已带两份 `board-2.bin`，**不用手动替换**。
- 🔴 **本轮不接入编译链**：不改 `inject-3000d-ci.py`、不进 `files.manifest` 63 项、
  不替换 3000Q BDF、不改 `.config.3000d-ci` / DTS / ipq-wifi 包注册、不改下载页。
  理由：① 资料本身定位是「自制固件/救砖/换 BDF 调参备用」；
  ② 65s 刚固化「板级 / DTS / BDF / `.config` / base-files **只报告不自动接入**（保护 FROZEN54）」；
  ③ `openwrt/firmware_qca-wireless` 是**官方但非直系编译源**，属 6.x qualcommax 线，
  按「绝不从 6.x / 25.12 cp 板级文件」不搬。
- ✅ **规则闭环真跑**：`check-upstream-before-build.py` 的 `FROZEN` 正则天然命中
  `board-cmcc_mr3000d-ci.ipq5018` 与 `.qcn6122` → 自动落「仅报告（板级冻结项）」，
  **不会误进「可接入」白名单**；脚本源码一字未改。
- 📝 **历史表格口径加注**（不篡改历史）：文档里「❌ 上游树无此机型」「复制 3000Q 两个 BDF」
  指的是**直系 5.4 QSDK 编译源**（H3C-RT3000-Product-R1 / kkstone 21.02），
  不是 OpenWrt main；编译链现状仍是 3000Q BDF，官方专属 BDF 只是备用留档。
- 🔴 网口 ping 不通排查按大原则标红保留（静态 `172.10.10.10` / `255.255.252.0`、
  换口、`echo 0 > /etc/vs010/lan4` 回退）。
- 🟢 编译链零改动：238 包 / FROZEN54 12 项 / manifest 63 / build 23 step / 6 job·12 份 /
  三套仿 UBNT 界面 / 出厂 AX / 上游净化三护栏 / 留档 workflow sha `781df06c…` / workflow 全文 全未动。
- ⚠️ `MR3000D-CI_BDF.zip` 本体没落到沙盒（对话里只有文字），两个 131188 字节二进制**未入库**；
  把 zip 里两份拖进槽位再跑 `verify-bdf.py` 即可，空槽不判红。


---

## 🗂️ VS010-5.4 r29.65u · 三机型 DTS / BDF 真拉取入库（只读备份，编译链零改动）

- **真联网拉取**（不是模拟）：`openwrt/openwrt @ 60c7bca6`、
  `openwrt/firmware_qca-wireless @ 4b7ccdeadfc0`、`FlyFish-go/H3C-Magic-NSS @ h3c-magic 1ccf836b`、
  直系 `FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e`；14 项带 5 次重试并发下载，
  另 7 项从本仓库已有留档归集 → **共 23 份 / 1416 KiB** 落到
  `vs010-custom/reference/boards/`，逐份 `MANIFEST.sha256`。
- 🔴 **重大更正**：之前几轮一直说「VS010 没有专属 BDF / 上游树无此机型」，
  其实 `H3C-Magic-NSS` 默认分支是 **`h3c-magic` 不是 `main`**，里面有
  `ipq5018-cucc-vs010.dts` + `board-cucc_vs010.{ipq5018,qcn6122}`（`variant=CUCC-VS010`）。
  按 `main` 找才 404。VS010 专属 BDF 现已备份。
- ✅ **官方 MR3000D-CI BDF 完整 sha 核实**：`61d81cce…c4b2360b1a` 完整值
  `61d81cce410dcc113aee2088bf8c46f481dc1533ec89f93df5c528c4b2360b1a`，
  头 `QCA-ATH11K-BOARD` / 131188 B / `variant=CMCC-MR3000D-CI`；65t 的「截断待补 / 空槽位」已补记。
- 🔴 **横向比对关键事实**：10 个 BDF 逐份算 sha + 抽 variant →
  **5.4 线 VS010 与 3000Q 共用同一对 131156 B BDF**（`board-id=36mmm/96mmm`，靠本机 ART 区分）；
  **6.x 官方线三机型各有专属 variant BDF**（131188 / 131240 / 131244 B）。
  所以「最优」指官方按机型单独做了 variant，不是我们 5.4 线缺文件。
- 🔴 **3000D-CI 编译链仍复用 3000Q BDF，本轮不替换**：单独换 BDF 而不改
  `qcom,ath11k-calibration-variant` 与 DTS 反而可能让无线起不来；
  6.x arm64 DSA 与 5.4 32-bit QSDK ess-switch / 分区 / ECC 不同，不能 cp。
- 🔴 **如实边界**：OpenWrt 官方 `qualcommax/dts` 32 份 ipq5018 DTS 里**没有 cucc_vs010**；
  3 个 upstream caldata/board.d 路径未取到（网络超时 / 路径 404），已用本仓库同名留档替代，
  不伪造、不硬凑。
- 🆕 `fetch-board-assets.py`：`--check` **完全离线**逐份校 23 项 sha + 大小（平时不用下载）；
  `--refresh` 按锁定 commit 重拉 14 项（将来跟进上游新版才用），只写本目录、绝不改编译链。
- 🔴 网口 ping 不通排查按大原则标红保留（静态 `172.10.10.10` / `255.255.252.0`、换口、`lan4=0` 回退）。
- 🟢 编译链零改动：238 包 / FROZEN54 12 项 / manifest 63 / build 23 step / 6 job·12 份 /
  workflow 全文一字未动；65t 槽位目录未动（其断言仍绿）。


---

## 🧩 VS010-5.4 r29.65v · 官方专属 BDF 编译期接入（三档开关 · 全容错 · 运行期诊断）

- **用户要求**：把 r29.65u 拉到的三机型专属 BDF「编译进新固件」，修完仓库文件后出包。
- **接入方式**：新增 workflow 输入 **`board_bdf`**，三档
  `stable`（零改动 / 一键回退）/ **`official-3000d`（r29.65v 历史默认，r29.65x 起已废）** / `official-all`。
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


---

## 🔧 VS010-5.4 r29.65x · 编译前全量核查修复（统一按 5.4 编译口径）

> 场景：用户清空仓库后重新上传 r29.65w 全包（线上 9850 文件与全包逐字节一致），
> 要求「按 5.4 编译的都修好、省得还有别的错误」，之后统一一次性编译。

**真跑核查揪出 4 个问题，全部修复：**

| # | 问题 | 修复 |
|---|---|---|
| 1 | 🔴 **默认档不是 5.4 口径**：`board_bdf` 默认 `official-3000d`（6.x 原文件，匹配键 `board-id=255 + variant=`，5.4 闭源栈不认） | 3 处（input default / BDF 落位 fallback / 发布页 fallback）统一改 **`ported-3000d-5.4`**：5.4 原生 `qmi-board-id=36/96` 容器头 + 3000D 专属 payload |
| 2 | 🔴 **编译判红隐患**：65o 两条元补丁是「新增文件」型，切直系上游 R1 后上游自带同名文件；若 `--dedup` 未跑成，`git apply --check` 必失败并 `exit 1` | 补丁 step 加**双保险**：目标已存在 / 已应用 → `::notice::` 跳过；真·不适用仍 `::error:: exit 1`（错误必须暴露）。`upstream-first.py` 的 `import re` 提到模块顶部，读补丁改 `errors='replace'` |
| 3 | 🟡 **口径四散**：README / boards README / 5.4-line README / 下载页档位表 / `_交付` 副本仍写「`official-3000d` 默认」 | 全部翻转；下载页如实边界改准为「payload 来自 6.x、容器头已是 5.4 原生」；历史核验报告只追加变更声明、正文不篡改 |
| 4 | 🟡 **脚本小瑕疵**：`apply-official-bdf.py` 备份列表 8 项含 2 个重复、预检报错写「variant 缺」但移植档用的是 `qmi-board-id=`、落位日志写死「官方专属」 | 备份名去重 6 份；文案改「匹配键」；日志改「BDF 档位 %s」；`vs010-bdf-check` 打印默认档 |

**没动的**：238 包 / FROZEN54 12 项 / manifest 63 / BDF 备份库 30 份 / 两份移植 BDF 二进制 /
build 23 step / 6 job·12 份 / 三套仿 UBNT 界面 / 出厂 AX /
`repo_source=upstream @ ec46e0e`（5.4.164）/ meta 编译前上游比对 / 网口 ping 排查标红。

🔴 **编译前大原则照旧**：每次修复、编译前先和直系上游 `FlyFish-go/H3C-RT3000-Product-R1`
比对；白名单内核/驱动修复列报告待接入，板级/DTS/BDF/`.config`/base-files **只报告不自动接入**；
网络不通容错跳过、绝不判红。

🔴 **网口 ping 不通排查**（每次修改的大原则）：本机 DHCP 服务端全关 → PC 静态
`172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；某口不通先换其它口，
再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通。

⚠️ **如实边界**：本轮是仓库文件层修复与真跑自检，**沙盒没跑真实 `make`、没实机刷入**；
`ported-3000d-5.4` 的 6.x payload 与 5.4 闭源栈兼容性**仍未实机验证**，
无线起不来 → Actions 重编 `board_bdf=stable` 回退。3000D-CI 仍是实验板级，刷前 TTL 在手边。


---

## 🔧 VS010-5.4 r29.65y · 修复 Actions #2「自检真失败，拒绝编译」

**现象**：Run `47488899184`（`badfee8`）6 个 build job 全在自检 gate 挂，
`[verify] 自检真失败（两轮均 RESULT: FAIL，rc=1/1）`，连 `make` 都没开始。

**根因（真跑复现，非猜测）**：`vs010-custom/sourcebuild/tools/verify.sh` 里
r29.64k 段的一行 Python 被 **65n 轮次误插 1162 行新段**拦腰斩断——

```
L6988  rl=[l for l in VT.splitlines() if l.startswith('      ← 字符串没闭合
L6989..L8150   ← 65n 第一处 / 65o / 65p / 65q / 65r / 65s / 65t / 65u / 65v / 65w / 65x 段被插在这里
L8151  [ "$F" = 0 ] && echo "RESULT: PASS')]   ← 原字符串的另半截
L8218  PY64K                                    ← heredoc 直到这里才闭合
```

后果：`PY64K` heredoc 把 65n~65x **全部吞掉（从未执行）**，Python 因
`SyntaxError: unterminated string literal` 退出 → `r29.64k 缺项`；
同时 L8220 之后那段 r29.65n 断言 `'配置注入链路验收（r29.65n）' in vs010-wifi-check`
因诊断段缺失 → `r29.65n 缺项`。两处 `bad` → `F=1` → 两轮 `RESULT: FAIL`。

🔴 **为什么之前没发现**：r29.65m~65x 每轮都只按 `# ══════════` 标记抽「分段」真跑，
这两处破损段没有该标记（一个被吞、一个在 L8220 后），**从没跑过完整 `sh tools/verify.sh`**。
本轮改为完整跑内层单遍（`VS010_VERIFY_NOWRAP=1`）复现并迭代到 PASS。

**修复**：
1. 把 L6988 + L8151 接回完整一行 `rl=[l for l in VT.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]`；
2. 把误插的 65n~65x 段**整体挪到 `PY64K` 闭合之后**，作为正常 shell 段执行
   —— 至此 verify.sh 才真正完整覆盖 r29.64a~r29.65x；
3. `vs010-wifi-check` 补「配置注入链路验收（r29.65n）」只读诊断段（不 reload、不写 overlay、不新增常驻）；
4. `RESULT` 次数推进 65y，新增 65y 段真跑核验修复本身 + 防漂移。

🟢 **编译链一字未动**：workflow / 238 包 ×3 / FROZEN54 12 项 / manifest 63 /
BDF 备份库 / 三套仿 UBNT 界面 / 出厂 AX / 默认 `ported-3000d-5.4` /
直系上游锁 `ec46e0e` / meta 编译前上游比对 / 网口 ping 排查标红。

⚠️ 本轮只修自检，不产出固件；沙盒完整跑 `verify.sh` 内层到 `RESULT: PASS` 为准。


---

## 🔧 VS010-5.4 r29.65z · 65y 上传核验 + 3000D ART 实证归档 + 清单命名冲突修复

### ① 65y 上传成功（逐字节比对线上 `8a340d8`）

线上 main `8a340d8`「Fix VS010 verification and add device artifacts」共 **9864 文件**；
与本地 65y 全包 **9858 个共有文件 0 差异**，线上多出 6 个（4 份 ART + 2 份说明），
`verify.sh` / `vs010-wifi-check` / 三份 README 全部逐字节一致 → **65y 修复已生效**。

🔴 增量包 9 项里 **8 项一致，第 9 项 `_交付/…r29.65y-出包清单与大小.txt` 不一致**：
用户传的是**全包版清单**（1,441,446 B，列 9858 项），而增量包同名文件只列 9 项。
不是 65y 坏了，是**同名清单被两种包互相覆盖**。本轮把 65z 起拆成
`…-增量清单.txt` / `…-全包清单.txt` 两个名字，65y 旧清单改写成一句指向说明。

### ② 3000D ART 真解析（用户已上传，检索到）

`ATR文件/3000D-CI(IPQ5000)_ART.bin` 1,048,576 B，sha `14e696519cc1fb4c8033544e5f061029b6258328dd273b6d96393fd707c34794`：

- 2.4G `@0x1000`、5G `@0x26800`，各 `0x20000`，头 `01000404` → 与
  `12-vs010-caldata` **完全一致**，caldata 不用改；
- MAC 槽 `0x0/0x6/0xc/0x12` 本机有效 MAC；
- 🔴 两段尾标 `18040003` 与 **RAX3000Q** 逐字节相同，VS010 是 `18045895`
  → **3000D 校准属 3000Q 系，不是 VS010 系**，支持不复用 VS010 的板级私有参数；
- ⚠️ ART **验不了** 5.4 闭源栈是否接受 6.x payload BDF，也验不了长稳；
  **BDF ≠ ART**，逐机校准仍从本机 mtd 实时取。

归档：`vs010-custom/reference/art-backups/`（2 份唯一 ART + 2 份说明 + README +
独立 MANIFEST + `verify-art-backups.py`）；`boards/mr3000d-ci/art/` 放实证 JSON 与
`verify-3000d-art.py`，**二进制只存一份**。根目录 `ATR文件/` 由
`cleanup-art-root.py`（dry-run 默认，sha 全核对才 `--apply`）归位。

### ③ 编译前上游比对（大原则）

`git ls-remote FlyFish-go/H3C-RT3000-Product-R1 main` → **`ec46e0e179bc…`**，
与 `REPO_REF` 锁定值一致，**0 条新提交**（截止 2026-12-05），无需先修即可编译。

### ④ 编译链一字未动

workflow / 238 包 ×3 / FROZEN54 12 项 / manifest 63 / 30 份板级资产 / BDF /
三套仿 UBNT 界面 / 出厂 AX / 默认 `ported-3000d-5.4` / meta 上游比对 /
🔴 网口 ping 不通排查标红 —— 全部保持 65y 终态。本轮只**新增只读留档与自检**。

### ⑤ 仍要手工做的一件事

🔴 **GitHub 仓库页 About 仍是上游 H3C 介绍**（「Open-source Qualcomm QSDK 11.5 port
and hardware research for H3C IPQ50xx routers…」）。这不是仓库文件，改文件无效：
**Settings → General → About → Description** 贴
`_交付/VS010-5.4-r29.65z-仓库About描述.txt` 里的本仓库文案。


---

## 🔧 VS010-5.4 r29.65aa · 6.18 迁移后「配置 / 界面 / 主题 / 设置」全量核验 + 契约护栏

**用户问题**：咱不是从 6.18 迁移过来的吗？配置、界面、主题、相关设置是不是都迁过来了？
（背景：6.18 迁移新仓库后发现配置丢失，要求再核验修复优化。）

### ① 逐项点名结果：文件层**一项没丢**

- **配置**：3 份 `.config.*` 各 238 包、`diy-part2.sh` 7 个硬必备包三份全在、
  `autocore-arm` 全关；`files.manifest` **63 项 ↔ `files/` 63 实体 0 缺 0 多**；
  `mode-exclude` / `variant/*.exclude` / `diy-part1/2.sh` / `files/etc/vs010/*` / 3 个 sysctl.d 全在。
- **界面**：`www/{ap,bridge,ubnt}/index.html` + 门户 + 4 个 CGI + LuCI 3 controller / 7 view
  （含 `sysauth.htm`）+ `variant/{portal.html,vs010-upgrade,variant-tune.py}` +
  `vs010-custom/demo/` **25 项**预览与截图全在。
- **主题**：`vendor/argon-2.4.3` 51 实体 / MANIFEST 52 项（50 必需 + 2 可选）、v2.4.3；
  workflow 四段装配（Load → PYREWRITE → menu-argon.js → 合并 CSS）全在；
  **启用链完整**：S18 注册 `luci.themes.UBNT` 并写 `mediaurlbase=/luci-static/vs010-ubnt`、
  S99 白名单、`vs010-apply-config` 的 `theme.chosen`、`variant-tune.py` 登录卡片内嵌。
- **设置**：11 个 init.d / 19 个 usr/sbin / caldata 偏移 / tick 四口自愈 / 静态 IP /
  DHCP 全关 / WDS 2.4G 关闭 / 出厂 AX / IGMP·STP 全关 / `sysupgrade -c` / 🔴 ping 排查全在。
- workflow 引用 **37 条 `sourcebuild/...` 路径全有实体**；Bridge step 三个软链目录全在。

### ② 🔴 丢失感的真实来源（必须分清）

1. **老 6.18 仓库不可访问**：`WDS-AP-5.4-VS010-RAX3000Q` / `gggbin2026-vs010-rax3000q-25.12`
   `git ls-remote` 要求用户名、codeload `main`/`master` 全 404 → 私有或已删，
   **无法逐字节对比 6.18 源仓库**。本轮基准 = 本仓库 65s~65z 历史全包清单 +
   `verify.sh` 硬断言 + 新增迁移契约三方交叉，如实说明。
2. **非文件类 GitHub 设置确实会丢**：About / Secrets / Variables / Actions 权限 /
   Environments / 分支保护 / Pages / 旧 Release 说明 / run 历史与缓存 —— 不在 git 里，
   任何全包带不回来。已出 `_交付/VS010-5.4-r29.65aa-仓库设置核对清单.md`（9 项逐项核对）。
3. **两个易混淆入口**：`vs010-custom/.github/workflows/build-source.yml` 是双机型历史留档
   （不在根 `.github/`，GitHub 不执行）；`.github/workflows/ci.yml` 是上游单测（PR 才触发）。
   唯一编译入口是根级 `.github/workflows/vs010-build.yml`。

### ③ 本轮修复优化（以后再丢能立刻发现）

- 🆕 `MIGRATION-CONTRACT.json`：**211 项业务资产**逐项锁 sha256 + 大小，11 组关键开关 +
  8 组结构断言，并写明「哪些非文件类设置无法由仓库恢复」。
- 🆕 `tools/verify-migration.py --check / --report`：离线逐项校验；负例真跑
  （删 `files/www/ubnt/index.html` → `rc=1` 报精确路径）。
- 🆕 `tools/check-all.sh`：一键 `verify.sh` → 迁移契约 → boards 30 → ART 2。
- 🆕 仓库设置核对清单 + 刷前说明 + 核验报告。
- `verify.sh` 推进 `第 29.65aa 次`，新增 65aa 段真跑契约与防漂移。

🟢 **编译链一字未动**：workflow / 238 包 ×3 / FROZEN54 12 项 / manifest 63 /
板级 30 / ART 2 / BDF / 三套仿 UBNT 界面 / 出厂 AX / 默认 `ported-3000d-5.4` /
meta 上游比对 / 🔴 网口 ping 排查标红 —— 全是 65z 终态。

### ④ 编译前上游比对

`git ls-remote FlyFish-go/H3C-RT3000-Product-R1 main` → **`ec46e0e179bc…`**，
与 `REPO_REF` 一致，**0 条新提交**（截止 2026-12-05），无需先修即可编译。


---

## 🧹 VS010-5.4 r29.65ab · 仓库精简（9891 → 约 518 项）

用户口径：「OpenWrt 上游源码树编译基本不用、编译会同步上游，删掉；**交付、ATR、
`vs010-custom/reference/` 都保留**」。

- 🔴 **删**：根级 `target/ package/ tools/ toolchain/ scripts/ include/ config/ configs/
  tests/ LICENSES/ rt3000-machine-b/ rt3000-machine-c/` 12 目录 = **9364 项 / 57.45 MiB**，
  加 `ci.yml`（上游单测，依赖的 tests/ 一并删）与 8 个上游根文件，合计 **9373 项**。
  workflow 每次 `git clone --depth 1` 直系上游 `ec46e0e` 到 `/workdir/openwrt`，
  仓库根级这份**从未被编译读取**。
- 🔴 **全留**：`_交付/` **43 项全部历史资料**（含 65s~65y 七份 1.37 MiB 出包清单）、
  `ATR文件/` 6 项、`vs010-custom/reference/` 130 项（boards 30 / art-backups / 上游留档）、
  `README_EN.md`（65s 段自检依赖）、`vs010-custom/` 461 项整体。
- 🟢 编译链一字不动：3×238 包、manifest 63、files 63、FROZEN54、BDF、三套仿 UBNT 界面 +
  Argon v2.4.3、契约 211 项、workflow 23 step、默认 `ported-3000d-5.4`。
- `verify.sh` **只解耦 2 处**：65n 段改自包含最小 mock（不再读根级 `target/|package/`）、
  65p 段 BDF 改读 `sourcebuild/reference/` 留档；**65x/65z 历史段硬断言一字未动**
  （交付全留，原样判过）。新增 65ab 段：三大保留块逐项点名 + `slim-repo.py` 四场景真跑 +
  契约仍 211 项全绿。
- 🆕 `tools/slim-repo.py`：dry-run 默认 / `--apply` 真删 / 幂等 / 硬护栏
  （删集绝不碰 `vs010-custom/`、`_交付/`、`ATR文件/`、`reference/`、编译入口、主文档），
  且**根本不遍历 `_交付/`**。
- 🆕 `_交付/VS010-5.4-r29.65ab-精简说明.md` / 核验报告 / 刷前说明；
  历史全包清单、历史自检**全部原样保留**，一个字节不改。

🔴 **部署顺序**：重传精简版全包最干净；原地精简必须「先覆盖增量包 → 再跑
`slim-repo.py --apply`」，反了旧 verify.sh 的 65n/65p 段会读不到根级树判红。

编译前上游比对：`ec46e0e179bc…`，与 `REPO_REF` 一致，**0 条新提交**。


---

## 🐛 VS010-5.4 r29.65ac · Actions run #3 step 17 exit code 2 修复

用户给 run `47516774031 / job 145664003401`：页面显示
`build (cmcc_rax3000q, wds)` 失败、`Load custom configuration + DIY part 2` exit 2。

### 定位（GitHub 公开 API 交叉验证）
- `meta` **success**；唯一真实失败 step 是 **step 17**；其余 5 个 build + publish +
  cleanup 全是 **cancelled**（用户手动取消），不是失败。
- 1 warning = `checkout@v4` / `upload-artifact@v4` Node.js 20→24 弃用提示（只是警告）；
  1 notice = `[purge] 直系上游 H3C 板专用 base-files 已净化`（DIY part 1 成功）；
  页面每个 step 的 `Error: truncated` 是日志过大被 UI 截断，不是 step 失败。
- 根因：step 17 的**同一个 `run: |` 块**里裸 `cd openwrt && diy-part2.sh`
  把 cwd 改到 `/workdir/openwrt`，后续
  `python3 sourcebuild/tools/apply-official-bdf.py openwrt ...` 变成在源码树里找
  `sourcebuild/tools/` → `python3: can't open file` → **rc=2**。
  本地复现 `python3 .../apply-official-bdf.py` 同样 `RC=2`。
- `apply-official-bdf.py` 是 **r29.65v** 才内联进该块，之前一直只出包不真编译，
  所以从没暴露；离线 verify.sh 只锁了调用顺序，没锁 cwd 语义。

### 修复（只改根级 workflow 一个编译链文件）
- 裸 `cd` → **subshell** `( cd "$GITHUB_WORKSPACE/openwrt" && ... )`；
- 同块 10 处仓库侧相对路径全改 `$GITHUB_WORKSPACE/` 绝对前缀；
- `diy-part2.sh` 仍在源码树根跑（subshell 内），BDF 脚本一字未动，
  **23 step / body:| / 默认 `ported-3000d-5.4` / clone 上游 全不变**。

### 回归护栏（verify.sh 65ac 段真跑）
① 静态断言块内无裸 `cd`、全绝对前缀、23 step 不变；
② **负例真跑旧序列 → rc=2 且输出 can't open file**（复现 run #3）；
③ **修复序列真跑 → rc=0**，2 份 5.4-line BDF 逐字节落位 + `bdf_mode` +
`vs010-bdf-check` + 3000D 注册锚点全就位；
④ 扫描其余所有含 `cd openwrt` 的 run 块无同类污染；
⑤ 契约 211 项 / 3×238 包 / manifest 63 / 板级 30 / 留档 sha 全未动。

🆕 交付：增量包 + 精简版全包 + 失败定位与修复说明 + 核验报告 + 刷前说明。
线上 `9ab1430` 仍是 **65aa 未精简**（`target/` 6799 项），只覆盖增量包即可重编译；
推精简版全包则 65ab 精简与本次修复一起到位。

编译前上游比对：`ec46e0e179bc…`，与 `REPO_REF` 一致，**0 条新提交**。


---

## 🗑️ VS010-5.4 r29.65ad · 交付目录移除（Actions run #4 失败修复）

用户在仓库首页删除了 `_交付/`（GitHub 文件列表排第一的那个文件夹），
**run `47526893640` 的 6 个 build job 全部在闸口 `sh sourcebuild/tools/verify.sh`
判红 → `VS010-5.4 自检真失败，拒绝编译`**（2m28s，18 errors；6 个 Node.js 20
弃用警告与此无关）。

### 直接回答：会影响，而且这次就是它

`_交付/` 不是编译输入，但 **`verify.sh` 是编译闸口**：workflow 每个 build job
开局都跑它，历史段里有 4 组对 `_交付/` 的**硬读取**
（65x 的 v/w 历史报告与副本一致、65z 的两份清单与 65y 旧清单、65aa 的
仓库设置核对清单、65ab 的 9 份历史清单逐项点名）。目录一删 → 多处
`FileNotFoundError` / `AssertionError` → 两轮 RESULT: FAIL → 拒绝编译。

### 按「后续也不要了」彻底处理

- 🔴 **两个 `_交付/` 全删**：仓库根 55 项 + `vs010-custom/_交付/` 4 项，
  **65ad 全包/增量包都不再带任何交付目录文件**，以后也不再生成。
- `verify.sh`：4 组硬读取全部解耦；**活文档 5 份逐份硬校验一个没放宽**；
  r29.31 的散件自愈保留，但归位落点从仓库 `_交付/` 改到
  `/tmp/vs010-scatter`，**不再在仓库任何位置重建交付目录**。
- `workflow`：上游修复报告输出从 `_交付/VS010-5.4-上游修复清单.md` 改到
  `$RUNNER_TEMP/`，**唯一编译入口全文再无 `_交付` 引用**；闸口
  `sh sourcebuild/tools/verify.sh` 与「自检真失败，拒绝编译」原样保留
  （不为了过而绕开自检）。
- `slim-repo.py`：两个 `_交付/` 进删集，`--apply` 幂等清理残留；
  `ATR文件/` 6 项、`vs010-custom/reference/` 130 项、`sourcebuild/`
  定制层、四份主文档、编译入口的硬护栏一字不改。
- 🆕 `verify.sh` 65ad 段：静态断言 + 负例 + `slim-repo.py` 四场景真跑 +
  编译链防漂移；`MIGRATION-CONTRACT.json` 记 `delivery_note`。

### 非文件类仓库设置（不在 git 里，仍需手动核对）

| 项 | 位置 / 期望 |
|---|---|
| **About 描述** | Settings → General → About → Description，填本仓库三机型说明，别留上游 H3C 介绍 |
| **Secrets / Variables** | Settings → Secrets and variables → Actions，按实际需要补 |
| **Workflow permissions** | Settings → Actions → General → `Read and write`（否则 publish 建不了 Release） |
| **旧 Release 说明** | 已发布 Release 不会随仓库文件变，需手动编辑或重编生成 |
| **易混淆入口** | `vs010-custom/.github/workflows/build-source.yml` 是双机型历史留档，GitHub 不执行；唯一入口是根级 `.github/workflows/vs010-build.yml` |
| **ci.yml** | 上游 OpenWrt 单测已在 65ab 精简时删除（其依赖的 tests/ 一并删） |

### 核验

`sh -n` / `py_compile` 全 0；`verify-migration.py --check` 211 项全绿；
**完整内层 `RESULT: PASS · 第 29.65ad 次 · rc=0`**（在无 `_交付` 树上跑）、
**CI 同款 wrapper rc=0**、`check-all.sh` rc=0；两包 `testzip` OK。
🟢 编译链零漂移：23 step / 238 包 ×3 / FROZEN54 / manifest 63 / 板级 30 /
ART 2 / BDF / 三套仿 UBNT 界面 / 出厂 AX / 默认 `ported-3000d-5.4` /
meta 上游比对 / 🔴 网口 ping 排查标红。

编译前上游比对：`ec46e0e179bc…` 与 `REPO_REF` 一致，**0 条新提交**。

⚠️ 如实边界：本轮只解耦交付目录，**不改固件行为、不产出固件**；
沙盒没跑真实 `make`、没实机刷入。刷机：PC 静态 `172.10.10.10` /
`255.255.252.0` / 网关 `172.10.10.241`；某口 ping 不通先换口，
再 `echo 0 > /etc/vs010/lan4` 回退。


---

## 🔧 VS010-5.4 r29.65ae · Actions run #5 编译失败修复（缺 luci-app-turboacc）

### 失败定位（GitHub 公开 check-run annotations，不需登录）

| 项 | 实测 |
|---|---|
| run | `47535718512` · head `4f1f9e1faa` · `conclusion: failure` |
| `meta` | **success**（上游比对通过） |
| 6 个 build job | **全部**失败在 **step 19 `Download package`**，同一条 `::error::` |
| 唯一实质错误 | **`[r29.5] 缺 luci-app-turboacc：加速链路 / LuCI 后台 / 管理通道会被破坏`** → `exit 1` |
| 非根因 | 6 个 `Node.js 20 is deprecated` 只是 `checkout@v4` / `cache@v4` / `upload-artifact@v4` 兼容警告；`[r29.24 repair]` / `[baseline] 新增 14 包已复位` / 内核 IPV6 拉回全是 notice，正常 |

### 根因：切直系上游后第一次真正跑到 defconfig

`FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e` 的 `feeds.conf.default` 用的是**官方**
`git.openwrt.org/project/luci.git^e98243e`（以及 packages / routing / telephony 官方 feed），
**不含 ImmortalWrt 特有的 `luci-app-turboacc` / `luci-i18n-turboacc-zh-cn`**
（实证：`openwrt/luci @ openwrt-21.02` 的 `applications/luci-app-turboacc` → HTTP 404；
R1 树 `package/` 下也无此目录）。

而三份 `.config.*` 是 kkstone（ImmortalWrt）时代定的 238 包基线，里面仍有
`CONFIG_PACKAGE_luci-app-turboacc=y` + `CONFIG_DEFAULT_luci-app-turboacc=y`。
`make defconfig` 遇到源码树里不存在的包符号会直接丢弃 → `.config` 里变成
`is not set` → `check-no-protocols.py` 的 `KEEP` 硬护栏按「漏选加速/后台」判红。

🔴 这是 **r29.65p 把编译源从 kkstone 切到直系上游**之后、第一次真正走过
`make defconfig` 才暴露的历史遗留断言：#3 挂在 step 17 cwd、#4 挂在闸口
`verify.sh`（`_交付` 删除）、#5 才第一次走到 step 19。前几轮离线自检读的都是
仓库里的静态 `.config.*`，没有 `tmp/.packageinfo`，所以从未复现。

### 修复（只改 2 个编译期工具 + workflow 内联 1 行）

| 文件 | 改动 |
|---|---|
| `tools/check-no-protocols.py` | **`KEEP="""..."""` 清单逐字节未动**（历史几十条硬断言全兼容）。最终校验按 `tmp/.packageinfo` 真实包定义分流：包定义**存在却漏选** → 仍 `::error::` 硬拦（原语义一字不变）；包定义**不存在** → `::notice::` 放行。`tmp/.packageinfo` 缺失（离线单测）→ 全部按硬拦，历史行为零回归 |
| `tools/adapt-upstream-packages.py` 🆕 | defconfig 后把**白名单** `{luci-app-turboacc, luci-i18n-turboacc-zh-cn}` 里源码树无定义的 `=y` 降级成 `is not set`，消除悬空符号；白名单外**一个字节不动**（238 基线核心包绝不误删）；上游哪天真提供该包 → 自动保留 `=y`、硬校验随之恢复；永远 exit 0、幂等、只改 `openwrt/.config` 编译期副本，**不写仓库三份 `.config.*`** |
| `.github/workflows/vs010-build.yml` | 在 `restore-package-baseline.py` 之后、最终复核之前**内联一行**调用 adapt；**不新增 step，仍是 23 step**；顺序断言 `复核 < make download` 仍成立 |

🟢 **三份 `.config.*` 的 238 包、FROZEN54 12 项、manifest 63、板级 30 份、
ART 2 份、三套仿 UBNT 界面、出厂 AX、默认 `ported-3000d-5.4`、
上游锁 `ec46e0e`、🔴 网口 ping 排查标红 —— 全部一字未动。**
少掉的只是上游本来就没有的一个 ImmortalWrt UI 页；LuCI 后台由
`luci-base` + `luci-mod-*` 提供，NSS 加速由 `qca-nss-*` 内核包提供，
管理通道由 `uhttpd` + `dropbear` + `ttyd` 提供，**都不依赖 turboacc**，
反而更符合「系统精简」。

### 编译前上游比对（按大原则先做）

`git ls-remote FlyFish-go/H3C-RT3000-Product-R1 main` →
**`ec46e0e179bc1f8577c77cf311365f46aabe810f`**，与 `REPO_REF` 一致，
**0 条新提交**，无需先接入上游修复即可编译。

### 核验（真跑）

`sh -n` / `py_compile` / YAML `safe_load` 全 0；65ae 段七组真跑：
① KEEP 清单逐字节未动 / 自适应在位 / 23 step 不变；
② 官方 feed 无 turboacc → 复核 `rc=0` 只给 notice；
③ 负例：源码树**有**该包却漏选 → `rc=1` 精确判红；
④ 负例：无 `tmp/.packageinfo` → 仍硬拦（历史单测零回归）；
⑤ adapt 四场景（精确降级 / 白名单外零动 / 幂等 / 上游有包保留 / 无 packageinfo 跳过）；
⑥ 端到端 `defconfig 后 adapt → 复核 rc=0`；
⑦ 契约 211 项 / 3×238 包 / manifest 63 / 板级 30 / ATR 6 / reference 130 /
留档 sha / 零 `_交付` 全未动。
完整内层 `RESULT: PASS · 第 29.65ae 次 · rc=0`、CI 同款 wrapper `rc=0`、
`check-all.sh` `rc=0`；两包 `testzip` OK。

### 🔴 刷机 / 排错提示（不变）

DHCP 服务端全关 → PC **静态** `172.10.10.10` / `255.255.252.0` / 网关
`172.10.10.241`（WDS 客户端 `.242`）。**某口 ping 不通**先换其它口确认，
再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通；U-Boot `192.168.1.1` 是救砖页，
不属于固件。刷后 `vs010-wifi-check` / `vs010-nss-check` / `vs010-bdf-check` 只读诊断。

⚠️ 如实边界：本轮只修 step 19 的自检误判，**不改固件行为、不产出固件**；
沙盒**没跑真实 `make`、没实机刷入**。step 19 之后 `make download` /
`Compile the firmware` 能否全绿仍待下一次真实 CI（但这次拿到了 annotations
的精确 failure 文本，修复是针对性且离线真跑验证过的）。`ported-3000d-5.4`
的 6.x payload 与 5.4 闭源栈兼容性仍未实机验证；BDF 补不了 ART；
3000D-CI 试刷 TTL `115200n8 · 3.3V` 在手边。

---

## r29.65af · 编译失败根治与全仓预检（对应 Actions run `47589677325` / `f723b8415d`）

**失败事实**：run #6 耗时 68 分钟，`meta` 成功、**6 个 build job 全部在 `Download package` 提前停编**；`publish` / `cleanup` 因前置失败被跳过。Annotations 精确给出 3 条依赖断裂：

- `wget-ssl` → `libpcre` 未编入
- `curl` → `libcurl` 未编入
- `kmod-qca-nss-ecm-standard` → `kmod-br-netfilter` 未编入

**根因**：切直系上游 `FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e` 后，`make defconfig` 会按 `tmp/.packageinfo` 的真实 Depends 自动把依赖拉成 `=y`；而 65q 新增的 `restore-package-baseline.py` 把「不在 238 基线里的 `=y`」一刀切复位，把依赖也误删，紧随其后的 `check-package-deps.py` 必然判红。65ae 修的是第一层（官方 luci feed 无 `luci-app-turboacc`，本次已正常 notice 放行），这是第二层。

**修复**（只动 4 个文件 + 新增 1 个工具，编译链业务脚本与固件行为零改动）：
1. `restore-package-baseline.py`：复位前读 `tmp/.packageinfo` 计算「无条件 `+name` 依赖闭包」（BFS 递归），并保留 `ensure-deps.sh` 在 defconfig 前钉死的编译期依赖；`MUST_OFF` / `INTENTIONAL_OFF` 协议包绝不因依赖闭包留回。只复位真正的上游 DEFAULT_PACKAGES 冗余；保留「零新增 / N 包已复位」历史文案以兼容 65q 自检断言。
2. `close-deps.py`（新增）：按 packageinfo **只补不删**兜底补全依赖，防上游 feed 差异导致 defconfig 没拉全；幂等、永远 `exit 0`、协议包绝不补回。
3. 根级 `vs010-build.yml`：baseline 调用补第 3 参数；adapt 之后内联一行 close-deps，**不新增 step，仍 23 step**。
4. `MIGRATION-CONTRACT.json`：同步 baseline 条目 sha256/bytes；`items` 仍严格 211 项。
5. `verify.sh`：新增 65af 段（静态结构 / 模拟 step18 全链路 rc=0 / 旧一刀切负例 rc=1 / close-deps 补洞幂等 / 防漂移），次数推进 `第 29.65af 次`。

**以直系上游为基线的全仓核对**：线上 HEAD `f723b8415d` 与 65ae 全包 **477 个 blob 逐字节 0 差异**；477 文件中 57 个 sh / 38 个 py / 3 个 yml 语法全 0 错误；workflow 40 条 `sourcebuild/...` 引用全部有实体（`sourcebuild/reference/demo` 是日志文案非路径）；`files.manifest` 63 项 ↔ `files/` 63 实体 0 缺；三份 `.config.*` 各 238 包；契约 211 项、板级备份 30、ART 6、reference ≥130、零 `_交付`。上游 `feeds.conf.default` 为官方 luci feed、`target/linux/ipq50xx/Makefile` 为 `KERNEL_PATCHVER:=5.4` / `LINUX_VERSION-5.4:=-qsdk-11.5.0.5`，`image/Makefile` 的 `H3C_QSDK_PACKAGES` / `DEVICE_PACKAGES` 即 14 个 extra 的来源；build job 的 `BUILD_STAMP` / `BUILD_HUMAN` 均由 meta outputs 传入，step 19 / 22 / 23 / publish / cleanup 无未定义变量。

🔴 **如实边界**：本轮是文件层排查 + 离线真跑自检，**沙盒没跑真实 `make`、没实机刷入**；「一次性编译成功」以 Actions run 为准，不能打包票。配置 / 界面 / 主题 / 设置由 211 项契约 + 63 项 manifest + 首启 `99-vs010-zfinalize` 保证注入，但「长期不死机、快、稳、内存 CPU 不暴增」只能靠刷机后 7 天浸泡验证，文件层无法保证。

🔴 刷机大原则照旧：DHCP 服务端全关 → PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。`ported-3000d-5.4` 的 6.x payload 与 5.4 闭源栈兼容性仍未实机验证，无线起不来重编 `board_bdf=stable`；BDF 补不了 ART；3000D-CI 试刷 TTL `115200n8 · 3.3V` 在手边。



## r29.65ag · curl 条件依赖根治（上游逐行取证，不砍功能）

Actions run `47600117510`（head `c0f753e0`）的 `cmcc_mr3000d-ci / ap` 在 step20
`Compile the firmware` 跑了 27 分钟后报 `Package libcurl is missing dependencies`。

按直系上游 `feeds.conf.default` 锁定的 `packages@48242ee` 逐行核对：

- `net/curl/Makefile` L94-96：`+LIBCURL_NGHTTP2:libnghttp2`（带冒号的条件依赖）
- `net/curl/Config.in`：`config LIBCURL_NGHTTP2 / default y`

而咱三份 `.config.*` 冻结的是 `# CONFIG_PACKAGE_libnghttp2 is not set`。
`make defconfig` 按上游默认打开 HTTP/2 并把 `libnghttp2` 拉成 `=y`，但
`restore-package-baseline.py` / `close-deps.py` / `check-package-deps.py` 三个工具
当时都有同一行 `':' in t: continue`，把条件依赖整条跳过 → `libnghttp2` 被当成
「上游冗余 1 包」复位 → curl 链接了 `libnghttp2.so.14` 却没编入该包 → pack 阶段拒打包。

**修复**：三个工具统一 `dep_tokens()`，按 `.config` 里 `CONFIG_<COND>` 的实际值展开
`+COND:name` / `+@COND:name` / `+!COND:name`，并兼容 `.packageinfo` 的裸包名写法；
`compile-error-annotation.py` 把 `is missing dependencies` 后面列出的缺失库名带进 annotation。
取证留档：`vs010-custom/reference/upstream/curl-deps/上游curl条件依赖取证.md`。

🔴 **功能一个没砍**：238 包基线、三份 `.config.*`、FROZEN54 12 项、63 项 manifest、
三套仿 UBNT 界面与主题、出厂 AX、默认 `ported-3000d-5.4` 全一字未动；
curl 的 HTTP/2 是**保留**（把 libnghttp2 正确编进去），不是关掉 NGHTTP2 换编译通过。

编译前上游比对：`FlyFish-go/H3C-RT3000-Product-R1/main = ec46e0e179bc… = REPO_REF`，
0 条新提交。沙盒未跑真实 `make`、未实机刷入；编译成功以 Actions run 为准。
刷机照旧：PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；
某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。


## r29.65ah · publish 无 checkout 根治（编译已全绿，只差发版）

Actions run `47615721923`（head `aee439e`，#8）**第一次跑到 publish**：
`meta` success、**6 个 build 全 success**、6 个 fw artifact 各 31.7 MB 齐备，
说明 r29.65ag 的 curl 条件依赖修复在真实 CI 里生效，`make` 全链路已通。
唯一失败是 `publish` → step `Generate board-aware release table` → `exit code 2`。

**根因**：每个 GitHub Actions job 是独立 runner，`build` job 的 `Checkout` 不会传给
`publish` / `meta`。这两个 job 从建 workflow 起就没有 `actions/checkout@v4`：

| job | 后果 |
|---|---|
| `publish` | workspace 里只有 `download-artifact` 的 `release-assets/`，`python3 vs010-custom/sourcebuild/tools/gen-release-notes.py` → `can't open file [Errno 2]`，默认 `bash -e` 立即退出 **exit code 2** |
| `meta` | `board_count` 在命令替换里静默失败 → Release 标题机型数一直为空；`check-upstream-before-build.py` 找不到 → 一直走 `|| echo` 兜底成「上游比对跳过」 |

之前所有 run 都挂在 build 阶段，`publish` 从未真正执行，所以这层一直没暴露。

**修复（只动根级 workflow + 自检/文档，编译链业务脚本一字未动）**：

1. `meta` / `publish` 首个 step 加 `actions/checkout@v4`；publish 的必须排在
   `download-artifact` **之前**（checkout 默认 `clean=true` 会清未跟踪文件）。
2. `meta` 上游比对把 `mkdir -p release-assets` 移到 python3 **之前**：脚本用
   `Path.write_text` 不会自建父目录，旧顺序报告写不出 → 整条被 `||` 兜底成「跳过」。
3. 上游比对报告以 `fw-5.4-meta-<run_id>` 上传，publish 的 `pattern: fw-5.4-*-<run_id>`
   **原样不变**就能 merge 进 `release-assets` → 真正成为 Release 附件。
4. `Generate board-aware release table` 加文件存在性预检，缺文件给明确 `::error::`，
   不再只留一个 `exit 2` 让人猜。
5. `verify.sh` 新增 65ah 段真跑：无 checkout 精确复现 `rc=2`；模拟 checkout 后真跑
   publish step2（12 行三列表 + GITHUB_OUTPUT）与 step3（12 份齐备 / sha256sums 12 行）
   全 `rc=0`；缺 VS010-AP factory 仍精确判红；上游比对报告真落盘 + 缺父目录负例。

🔴 **功能配置一个没动**：build **23 step**、238 包 ×3、FROZEN54 12 项、63 项 manifest、
三套仿 UBNT 界面与主题、出厂 AX、默认 `ported-3000d-5.4`、`body: |` 结构全未动。

编译前上游比对：`R1/main = ec46e0e179bc… = REPO_REF`，0 条新提交。
沙盒未跑真实 `make`、未实机刷入；整轮成功以 Actions run 为准。
刷机照旧：PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；
某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。


## r29.65ai · 细节逐项核查与全量修复（NTP / 时区 / 24h / 28 dBm / 输入 IP 跳界面 / UBNT 主题）

用户问「这些细节是不是没修改、没注入」+ 两条硬要求：**只输设备 IP 必须自动进本模式
AP / 网桥界面**、**系统主题必须是仿 UBNT 左手边菜单**。以线上 `aee439e`（r29.65ag）
为准逐文件核查，结论是**三项真没生效、两项是口径被覆盖、一项被 assembly 盖掉**，全部处理。

### ① 输入 IP 自动跳 AP / 网桥界面 —— 这条以前真的被改坏了 🔴

`files/www/index.html` 本来就是跳转页（按 `/cgi-bin/vs010` 的 mode
`location.replace('/ap/' 或 '/bridge/')`，3 秒兜底），`verify.sh` 里也一直锁着
`location.replace(t)`。**但 r29.64 起 workflow 用 `variant/portal.html` 覆盖了它**
（`cp portal.html → openwrt/files/www/index.html`），根路径变成「运行概览门户」，
不再跳模式界面 —— 这正是你感觉「进不去 AP/网桥界面」的根因。

修复（**不动编译链、不改 step 数**）：
- `portal.html` 的 `<head>` 最前面内置跳转脚本：根路径 `/` 或 `/index.html` →
  按 CGI mode 跳 `/ap/` / `/bridge/`；CGI 不通 3 秒兜底按装配期固化的
  `VARIANT_FALLBACK` 跳（`variant-tune.py` 的 `structural()` 把它替换成 `ap`/`wds`，
  **AP 版不会错跳 bridge**）。
- 想看门户：访问 **`/portal.html`** 或 **`/?portal=1`**（workflow 新增一行 cp 出
  `www/portal.html`，跳转脚本按 `location.pathname` 判断，门户页不跳）。
- `location.replace` 不写浏览器历史，后退不会回跳板；`window!==TOP` 保证 iframe 内不重复跳。
- `vs010-luci-fix` 的 `uhttpd.main.index_page=index.html` 保证根路径一定回静态根页，
  不会被 LuCI postinst 的 `cgi-bin/luci` 抢走。

🔴 真跑验证：AP / WDS 两套装配各跑一遍，检查装配树 `www/index.html` 里占位符已固化、
`go('ap')` / `go('wds')` 正确；再用 Node `vm` 真跑跳转脚本 6 个场景
（mode=ap / mode=wds / CGI 失败兜底 / `/portal.html` / `?portal=1` / iframe 内）。

### ② 系统主题必须是仿 UBNT 左侧菜单 —— 加固

现状本来就在：`vs010-luci-fix` 注册 `luci.themes.UBNT=/luci-static/vs010-ubnt`、
强制 `mediaurlbase`、登录页内嵌进主题 `themes/vs010-ubnt/sysauth.htm`；
`/ubnt/` 系统界面有单排 `<nav class="nav" id="nav">` 左手边竖排
（`variant-tune.py` 装配期删 `navExt` / `jumpbar` 两排）；LuCI 高级后台同款主题。

**但有个漏洞**：`vs010-mode`（S99）里的主题白名单会把 Argon uci-defaults 写回的
`/luci-static/argon` 当成「用户选择」尊重 → 刷完后台可能变回 Argon。
修复：改成与 S18 完全同口径 —— **只有 `/etc/vs010/theme.chosen` 存在（面板显式选过）
才尊重别的选择，否则无条件强制 `/luci-static/vs010-ubnt`**，并每次开机补一遍
`luci.themes.UBNT` 注册项。双保险，登录页 / 高级后台都是仿 UBNT 左手边菜单。

### ③ NTP 客户端 —— 脚本在，但永远校不到时

`CONFIG_BUSYBOX_DEFAULT_NTPD=y`、`vs010-tick` 每 300s 跑 `sync_ntp()`、
`vs010-mode` 写 `system.ntp.enabled=1` + `ntp-sync.main`、开机首轮立即同步，
这些**全注入了**。但 `system.ntp.server` 三台全是内网地址
（`172.10.10.254` / `172.100.10.254` / `192.168.1.254`），普通局域网没有时间服务器
→ `ntpd -n -q -p` 每轮全失败。更隐蔽的是 `bridge` CGI 的 `time_synced` 只看
`date +%Y ≥ 2000`：固件 `SOURCE_DATE_EPOCH` 固定为编译当天，年份恒为 2026，
**NTP 一次没成功也不显示「未校时」**。

修复：三台内网保持最优先，追加 `203.107.6.88` / `119.28.183.184` /
`120.25.115.20` 三个公网 NTP 的 **IP 直连**兜底（免 DNS、零新增包）；
`vs010-tick` 同步成功写 `/etc/vs010/ntp.last_ok`；`bridge` CGI 的 `time_synced`
改读该真实标记（24 小时内算已校时）。纯内网且无外网时仍如实显示「（未校时）」。

### ④ 完整时区名 —— 只停在 uci 字符串层

`vs010-mode` 确实写了 `zonename='Asia/Shanghai'` / `timezone='<+08>-8'`，banner 也
追加了 `Asia/Shanghai (UTC+08:00) · IANA 完整名 ✓`。但三份 `.config.*` 里
**`zoneinfo-*` 一个包都没编**（238 包基线零新增），`/usr/share/zoneinfo/Asia/Shanghai`
不存在 → `date` 仍是 UTC、`%Z=UTC`。
修复：追加 `printf 'CST-8' > /etc/TZ`（mode + tick 双写兜底），`date` 立即 UTC+8、
`%Z=CST`；`zonename` 完整 IANA 名保留，LuCI 显示与实机时间两边同时生效。
**不装 zoneinfo 包、不动 238 包基线。**

### ⑤ 24 小时制 —— 本来就是，本轮加护栏

`apstatus` / `bridge` CGI 本来就是 `date '+%Y-%m-%d %H:%M:%S %Z'`
（`%H` = 24 小时制），全仓没有 `%I` / `%r` / `hour12` / AM·PM。
本轮把口径写成显式注释 + 自检断言锁死防回潮；`%Z` 在 `/etc/TZ` 修好后由
`UTC` 变 `CST`。LuCI / 仿 UBNT 主题的时间同样走这一份。

### ⑥ 无线功率 20 dBm → 出厂 28 dBm

不是「写了 20」，是三处默认值都是 `txpower=auto`（`vs010-mode` 的 `TX`、
`vs010-apply-config` 的 `defaults`、`vs010-setup.js` 的前端 defaults）。
`auto` 不写 uci → QSDK 闭源 wifi-detect / 驱动走默认 **20 dBm**。
修复：三处默认统一 **28 dBm**，新增 `vs010-tick` 的 `tx_check()` 三层兜底
（只对空 / auto / 0 补 28；用户手动设的 1–30 数值保留，零 reload、
已是数值则零写零日志）。面板仍可填 `auto` 恢复驱动默认。

🔴 **如实边界**：28 dBm 是 uci 层请求值。QSDK 闭源 ath11k 的实际发射功率还受
**regdomain 法规上限 + BDF/ART 功率表 + 硬件 PA** 钳制，`iwinfo` / `vs010-wifi-check`
里看到的 txpower 可能低于 28；`uci option txpower` 不能突破板级校准与法规。
刷后若信号无改善，先看实际值再定，别反复加大。

### 改动范围

只动 9 个业务文件（含 workflow 一行 cp）+ 契约 sha 同步 + `verify.sh` 新增 65ai 段
+ 5 份主文档。🔴 **238 包 ×3 / FROZEN54 12 项 / 63 项 manifest / build 23 step /
三套界面 / 出厂 AX / 默认 `ported-3000d-5.4` / 上游锁 `ec46e0e` 全一字未动**；
不新增包、不新增常驻进程、不自动预载 iframe。

编译前上游比对：`FlyFish-go/H3C-RT3000-Product-R1/main = ec46e0e179bc… = REPO_REF`，
0 条新提交。沙盒未跑真实 `make`、未实机刷入；28 dBm 是否真能落地需刷机后
`iwinfo` / `vs010-wifi-check` 确认。刷机照旧：PC 静态 `172.10.10.10` /
`255.255.252.0` / 网关 `172.10.10.241`；某口 ping 不通先换口、再
`echo 0 > /etc/vs010/lan4` 回退。


## r29.65aj · run #9 两个 meta error 根治（GITHUB_OUTPUT 分隔符）

线上 `5092fa8` / run `47646448614`：页面 **2 errors and 1 warning**，`meta` 9s、
`Matrix: build 0/6 jobs completed`，6 个编译 job 一个都没启动。
`1 warning` 仍是 `checkout@v4 / upload-artifact@v4` 的 Node.js 20 弃用提示，无关。

### 根因（逐字节复现，不是猜）

`check-upstream-before-build.py` 的 `--out /tmp/upstream-summary.txt` 写的是
**一行摘要且末尾没有换行符**（`Path.write_text(summary)`）。meta 的
`Compare with upstream before build` step 用 heredoc 追加 GITHUB_OUTPUT：

```
{ echo 'summary<<VS010_UP_EOF'; cat /tmp/upstream-summary.txt; echo 'VS010_UP_EOF'; } >> "$GITHUB_OUTPUT"
```

`cat` 输出无 `\n` → `echo 'VS010_UP_EOF'` 紧接写在同一行，文件实际是：

```
summary<<VS010_UP_EOF
✅ 上游 HEAD 与锁定 commit 一致，**0 条新提交**；本次无需接入新修复VS010_UP_EOF
```

runner 的 `issueFileCommand` 要求结束分隔符**独立成行**，于是：
`Invalid value. Matching delimiter not found 'VS010_UP_EOF'` +
`Unable to process file command 'output' successfully`。
`steps.upstream.outputs.summary` 解析失败 → **meta 的 outputs 全失效** →
依赖 `needs.meta` 的 6 个 build job 全部 `0/6` 不启动。

🔴 之前 65ah 只修了「publish / meta 没 checkout」，把这一步从「静默跳过」变成「真的写
GITHUB_OUTPUT」，才第一次暴露这个换行坑 —— #8 挂在 publish，#9 挂在 meta，是同一条链。

### 修复（4 处，编译链业务脚本零改动）

| # | 文件 | 改动 |
|---|---|---|
| ① | `tools/check-upstream-before-build.py` | `--out` 写 `summary.rstrip('\n') + '\n'`，最底层双保险 |
| ② | meta `Compare with upstream before build` | **彻底移除 GITHUB_OUTPUT heredoc**，改 `printf 'summary=%s\n'` 单行（换行压成空格、空值兜底）；报告 Markdown 仍上传成 Release 附件 |
| ③ | meta `Build batch stamp` | 4 个输出统一 `printf '%s=%s\n'` 单行；`board_count` 先算变量，去掉嵌套双引号 |
| ④ | publish `Generate board-aware release table` | table 必须多行、保留 heredoc，但 `cat` 后强制 `printf '\n'`，结束分隔符一定独立成行 |

🟢 **23 step / `body: |` 1 处 / 238 包 ×3 / FROZEN54 12 项 / 63 项 manifest /
三套界面 / 出厂 AX / 默认 `ported-3000d-5.4` / 上游锁 `ec46e0e` 全一字未动**。

### 真跑核验

`verify.sh` 新增 65aj 段：用「模拟 runner 解析 GITHUB_OUTPUT」的函数
（遇 `key<<DELIM` 收集到独立 `DELIM` 行）**精确复现 run #9 的旧写法报错**；
再抽出 meta 的 `st` / `Compare with upstream` 两个真实 run 块在临时仓库执行，
解析结果 4 个 key + 单行 summary 全合法；publish step2 真跑 12 行表格，
`VS010_TABLE_EOF` 独立成行、多行值解析成功。

编译前上游比对：`FlyFish-go/H3C-RT3000-Product-R1/main = ec46e0e179bc… = REPO_REF`，
0 条新提交。⚠️ 本轮只修 workflow 的 meta 输出写法，沙盒未跑真实 `make`、未实机刷入。
刷机照旧：PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`，
某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。


## r29.65ak · 按「反复用 / 易失败的文件放自己仓库」原则，把 backports 编译链彻底离线化

run `47646448614` / head `5092fa8`：`meta` 与 **5 个 build 全 success**，
唯一失败是 `build (cucc_vs010, wds)` 的 `Compile the firmware`（其余 5 套固件已出）。
Annotations 里 warning 是 Node.js 20 弃用 + 上游 Makefile 依赖警告，均非致命；
真实错误行：

```
curl: (22) The requested URL returned error: 404
make[3]: *** [Makefile:515: /workdir/openwrt/dl/backports-source-v5.12.19-1.tar.xz] Error 128
make[2]: *** [package/Makefile:116: package/kernel/mac80211/compile] Error 1
make: *** [include/toplevel.mk:230: world] Error 1
```

### 根因：仓库里的包一直在，但从没被可靠引用

直系上游 `R1@ec46e0e` 的 `package/kernel/mac80211/Makefile` 对 `CONFIG_TARGET_ipq50xx`
走 `PKG_SOURCE_PROTO:=generate-backports`：

| 角色 | 文件 | 来源 |
|---|---|---|
| **编译真正要用的最终产物** | `backports-20210222-5.4-qsdk-11.5.0.5.tar.xz` | ✅ **早已固化在仓库 `sourcebuild/vendor/dl/`**（6,859,276 B，2813 条目，顶层目录正确，`PKG_MIRROR_HASH:=skip`） |
| 中间包 ① | `backports-source-v5.12.19-1.tar.xz` | 🔴 `git.kernel.org` git archive，本次 404 |
| 中间包 ② | `ath-kernel-2021-02-22-b157d227.tar.xz` | 🔴 codelinaro git archive，历史 503（现靠 `actions/cache` 兜） |

Makefile L530-531 写了两行致命依赖声明：
`$(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(BACKPORTS_SOURCE_SOURCE)` / `: $(DL_DIR)/$(ATH_KERNEL_SOURCE)`。
**即使最终包已在 `dl/`，GNU make 仍会先去构建两个 prerequisite** → `Download` 规则触发外网下载。
而 `prefetch-ath-kernel.sh` 开头命中 `actions/cache` 就 `exit 0`「已在 dl/ 且校验可解，跳过联网」，
**仓库固化槽的装配代码在早退之后** → 6 个 job 全没用上仓库那份包 → 5 个侥幸从外网下到中间包、
1 个 404 判红。这就是「同一个配置只有一套挂」的瞬时网络差异。

### 修复（4 处，编译链业务脚本一字未动）

| # | 文件 | 动作 |
|---|---|---|
| ① 🆕 | `tools/stage-vendor-dl.sh` | **无条件、幂等、零外网**把 `vendor/dl/*.tar.xz`（MANIFEST 校 sha + `xz -t` + `tar -tJf`）复制进 `openwrt/dl/`；槽空 / 损坏只 warning，永远 exit 0 |
| ② 🆕 | `tools/pin-backports-offline.py` | 仅当最终包已就位 `dl/` 且 **4 个锚点全命中**时，注释上游 Makefile 的 2 个 `$(eval $(call Download,...))` + 2 行依赖声明 → `make` 直接采用仓库最终包，**彻底不碰外网**；留 `.vs010-orig` 备份、幂等、上下文不符整段跳过原文不动 |
| ③ 🆕 | `reference/upstream/mac80211/` | 上游 Makefile 原文（20872 B）+ 关键行说明长期留档，pin 锚点可复核 |
| ④ | 根级 workflow **3 处内联** | `Download package` 开头 / `Compile the firmware` 开头 / 首轮失败重试前，各调一次 ①②；**不新增 step，仍 23 step**；`prefetch` 与 `actions/cache` 全部保留兜底 |

🔴 **为什么不把两个中间包也下载进仓库**：它们是 `MIRROR_HASH:=skip` 的 git archive 生成物、
无固定哈希、源站偶发 404/503，塞一份内容不确定的替代品会让 `gentree.py` 生成错误 backports。
**让编译不需要它们**，比备份它们更稳 —— 这才是「减少或避免失败」的根治。
以后若有别的反复用源码包，直接丢进 `vendor/dl/` + 登记 `MANIFEST.sha256`，
`stage-vendor-dl.sh` 自动装配，**不用改 workflow、不用改契约**。

🟢 238 包 ×3 / FROZEN54 12 项 / 63 项 manifest / 三套仿 UBNT 界面与主题 / 出厂 AX /
默认 `ported-3000d-5.4` / 上游锁 `ec46e0e` / 🔴 网口 ping 排查标红 —— 全未动。

### 真跑核验

`verify.sh` 新增 65ak 段：用上游 Makefile 原文造临时源码树，
① 复现「cache 命中早退 → vendor 包没进 dl/」；② 真跑 stage 脚本 → 最终包与仓库逐字节一致、
二次幂等、空槽不判红；③ 真跑 pin 脚本 → 4 行精确注释、变量定义保留、幂等；
④ 负例（删一个锚点）→ notice 跳过且原文一字不动；⑤ guard（最终包不在 dl/）→ 不改上游；
⑥ 契约 211 / 3×238 包 / manifest 63 / 23 step / `body: |` 防漂移。

编译前上游比对：`FlyFish-go/H3C-RT3000-Product-R1/main = ec46e0e179bc… = REPO_REF`，
0 条新提交。⚠️ 本轮只改「编译如何取源码包」，沙盒未跑真实 `make`、未实机刷入；
但 5 套已由真实 CI 出货，本次修复只作用于唯一失败的那条外网链。
刷机照旧：PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`，
某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。


## r29.65al · 界面细节核查：2.4G 频宽本就在真实页，问题出在「过期预览图 + 功率 20 dBm 残留」

用户问「AP 界面无线设置只有 5G 频宽、没有 2.4G，修了吗」。逐文件核查结论：

| 位置 | 真实状态 |
|---|---|
| `files/www/vs010-setup.js` ④ 节 | ✅ **早就有** `selLabels('ht24','2.4G 频宽', HT40/HT20)` + `sel('htmode','5.8G 频宽', HT160/HT80/HT40)`；defaults `ht24:'HT40'`、`txpower:'28'` |
| `files/usr/sbin/vs010-apply-config` | ✅ `ht24` 独立校验（只放行 HT40/HT20）、按 radio 的 hwmode 分别写 `htmode`、`txpower` 出厂 28 |
| `files/www/cgi-bin/bridge` | 🔴 **本轮修**：`RF_TXPOWER` 默认 `20`、异常回退 `tp=20` → 网桥界面 `rfPower` 显示假 20 dBm，与 uci 实际 28 不符 |
| `files/www/ubnt/index.html` + `demo/ubnt-预览.html` | 🔴 **本轮修**：CGI 失败兜底 mock 写 `txpower:'auto'` / `20` → 后台显示旧值；统一 28 |
| `demo/ap.html` / `bridge.html` / `ap.png` | 🔴 **本轮修**：`make_demo.py` 指向**早已不存在的 `_r28/` 目录**，预览页是 r28 老快照（STATE 无 `ht24`、`txpower:'auto'`、`theme:'argon'`、mock 功率 20/23）；`ap.png` 更老，④ 区只有「5G 信道 / 2.4G 信道 / 5G 频宽」，所以看着像没 2.4G |

### 修复

1. `files/www/cgi-bin/bridge`：`RF_TXPOWER` 默认与异常回退 **20 → 28 dBm**，网桥界面功率读数与实机一致
2. `files/www/ubnt/index.html` / `demo/ubnt-预览.html`：2.4G / 5G 两条 radio 兜底功率统一 **28 dBm**（2.4G `HT40`、5G `HT160` 都保留）
3. **重建 `demo/make_demo.py`**：素材改从当前真实 `sourcebuild/files/www` 读（基于 `__file__`，任意 cwd 可跑），STATE/defaults 与 `vs010-apply-config` 逐项对齐（补 `ht24:'HT40'`、`txpower:'28'`、`theme:'vs010-ubnt'`、公网 NTP 兜底），mock 功率 28；重新生成 `demo/ap.html`、`bridge.html`、`site/`
4. **重出三张界面图**（AP 设备 / WDS 网桥设备 / UBNT 左手菜单后台，三机型共用同一套界面），并附 AP ④ 射频区放大图，覆盖 `demo/ap.png`、`demo/bridge.png`、`demo/ubnt-宽屏.png` 历史快照

🟢 真实 `vs010-setup.js` / `vs010-apply-config` / `vs010-tick` / 63 项 manifest / 238 包 ×3 / 23 step / 输入 IP 跳转 / 仿 UBNT 主题 全部一字未动 —— **2.4G 频宽不是新加的，是把它正确地显示出来、并把功率读数统一到 28**。

### 真跑核验

`verify.sh` 新增 65al 段：真实页与两个 demo 预览页四处均含 `2.4G 频宽` + `ht24` + `28`；CGI 无 `:=20` 残留；UBNT 后台 2.4G/5G 两条 radio 都在且功率 28；三张 PNG 尺寸与页内容校验；契约 211 / 3×238 包 / manifest 63 / 23 step / 默认 `ported-3000d-5.4` 防漂移。

编译前上游比对：`R1/main = ec46e0e179bc… = REPO_REF`，0 条新提交。
⚠️ 本轮只改界面显示与演示资产，沙盒未跑真实 `make`、未实机刷入；28 dBm 仍受 regdomain / BDF 功率表 / 硬件 PA 钳制，`iwinfo` 实际值可能低于 28。
刷机照旧：PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`，某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。


### r29.65al 出图后追加发现并修掉的 3 个细节

真渲染（Chromium / Playwright，1440px 宽屏，JS 错误 0）三张界面图后暴露：

1. 🔴 **「③ AP 无线名称与密码」在 AP 图里只剩一条空标题卡片** ——
   旧 `toggle()` 只把 `#sec_ap` / `#sec_wds` 的 **body** 隐藏，标题卡片还在。
   本轮给两节卡片加 `id="sec_wds_card"` / `id="sec_ap_card"`，`toggle()` 改为
   **整张卡片**跟着模式显隐：AP 页完整显示 ③（6 个输入框）、WDS 页完整显示 ②，
   另一节不再留空壳。
2. 🔴 **demo 的 `STATE.mode` 与页面 CGI 的 mode 不一致**（旧版共用 `wds`，
   但 `ap.html` 的 MOCK 是 `ap`）→ ① 开关显示 AP 模式、③ 却被隐藏。
   本轮按页面分别生成 `state.mode`，并把 `LINKS.net.mode` 一并对齐。
3. 🟡 **顶部只读射频自检条全是「—」、UBNT 预览页「读取中…」像故障** ——
   demo MOCK 的 `/cgi-bin/vs010?` 只返回 `{ok:1,mode}`，缺 `radios/bdf/model/kernel/ssid`。
   本轮补成完整 sysinfo（2 phy / 2 BDF / 5.4.164 / 512 MB / AP 或 WDS-Z），
   UBNT 预览页把「读取中…」改成明确的离线预览说明，时间同步到 2026-12-06。

🟢 `vs010-setup.js` 只改显隐容器，**④ 节字段、UCI 参数、保存与联动逻辑一字未动**；
`vs010-apply-config` / `vs010-tick` / 63 项 manifest / 238 包×3 / 23 step 全未动。


## r29.65am · 一次到位核验：编译链 / 注入链 / 默认地址 / DHCP 口径

编译前上游比对：`R1/main = ec46e0e179bc… = REPO_REF`，**0 条新提交**。

### 全仓预检（本次真跑，不是嘴说）

| 项 | 结果 |
|---|---|
| workflow **25 个 `run:` 块**逐个 `bash -n` | **0 语法异常**（#3 cwd / #9 heredoc 那类坑已不会再有） |
| 47 条仓库侧路径引用 | 46 条有实体；唯一「缺」的 `sourcebuild/reference/demo` 是日志文案不是路径 |
| `meta` 5 个 outputs / `needs.meta.outputs.*` 5 处引用 | 全部已定义，无未定义变量 |
| `Assemble files` step | 按 `files.manifest` **63 项**逐项 `cp` + `chmod`（脚本/CGI 755），并建 `etc/rc.d/S18~S99` **7 个软链** |
| 首启 `99-vs010-zfinalize`（uci-defaults，编译期由 `strip-protocols.sh` 注入） | br-lan 去重 / 四口入桥 / 出厂 AX `11axa+HT160` / 2.4G HT40 / LED / WDS 单 VAP 全在 |
| `portal.html` | `VARIANT_FALLBACK` 4 处 / `location.replace` 2 处 → 输入 IP 自动跳 AP 或网桥界面，另 `/portal.html`、`/?portal=1` 可进左手菜单后台 |
| 三份 `.config.*` | 各 **238 包**；`kmod-ath11k / qca-nss-drv / -dp / -ecm-standard / luci-base / uhttpd / dropbear / ttyd / swconfig / ethtool` 全在 |
| 无线 / 有线 | caldata `0x1000·0x26800`、BDF `board-2.bin`、28 dBm、NTP·CST-8·24h、四口 `br-lan`、`lan4=0` 回退、NSS 加速包全在 |

### 🔴 本轮修掉的 3 个真问题

**① AP 默认 241 地址会丢（用户点名）**
旧 `vs010-tick` 的 `dhcp_fallback()` 是「有 DHCP 租约 → `ip addr del 172.10.10.241/22`」，`vs010-mode` 的 `sync_mgmt_ip()` 在 `proto=dhcp` 直接 return。结果：上级有 DHCP 时设备拿到别的地址，**输入 241 进不去设置页**。

修复（完全符合「不开 DHCP 服务端、没固定 IP、默认有 241」）：
- **主地址**仍 `proto=dhcp` 由 netifd/udhcpc 管 → 多台 AP 不抢地址 =「没固定 IP」
- **`br-lan` 上 172.10.10.241/22 管理别名常驻** → 刷完开机即有，不依赖上级 DHCP、不依赖租约
- 三层兜底：S99 `vs010-mode` 新增 `ensure_mgmt_alias()`（stamp 已存在也跑）→ tick 首轮 → tick 60s 循环幂等 `ip addr replace`；netifd 拿租约若清掉别名，下一轮自动补回
- 用户在「⑤ 网络与本机」显式改过 `mgmt_ip` 时别名跟随用户值；**WDS 静态主 .241 / 客 .242 不参与**，避免两台 WDS 同时占 .241
- 🟢 本机 DHCP **服务端**仍 `kill_dhcp()` 全模式永久关（AP / WDS 都不发地址）；DHCP **客户端**保留

**② AP 固件里会写进「可开启 DHCP 服务端」的错误文案**
`variant/variant-tune.py` 的 `BR['ap']` 及 `ap` 装配替换表还留着 r29.7 老口径（「✅ AP 模式可在此开启 DHCP 服务端」「本机 DHCP 服务端可在 ⑥ DHCP 服务按需开启」），与 `vs010-mode` 的真实行为完全相反。装配期 `python3 variant-tune.py openwrt/files "$V"` 会把它们写进固件。已全部统一成「本机 DHCP 服务端在 AP、WDS 全模式永久关闭；内网只允许上级一台 DHCP」。`demo/ubnt-预览.html` 两处、`vs010-custom/README.md` 一处同源残留一并清零（历史 CHANGELOG / docs/archive 正文不篡改）。

**③ 界面看不见管理入口**
`cgi-bin/vs010-links` 的 `net` JSON 增 `mgmt_entry`；`vs010-setup.js` ⑤ 节 hint 明写「管理入口 172.10.10.241 常驻，不依赖上级 DHCP、不依赖有没有租约」；demo 生成器同步并重出三界面图。

🟢 **编译链业务脚本一字未动**：23 step / `body: |` / 238 包×3 / FROZEN54 / manifest 63 / 板级 30 / ART / BDF / 65ak 离线回源 / 65af 依赖闭包 / 65ag curl 条件依赖 / 65ah publish checkout / 65aj meta 输出 / 65al 界面细节 全部保持终态。

⚠️ 如实边界：本轮是**文件层核验 + 真跑自检**，沙盒**没跑真实 `make`、没实机刷入**；编译成功以 Actions run 为准，长期不卡不死机仍需刷机后 7 天浸泡。28 dBm 受 regdomain / BDF 功率表 / 硬件 PA 钳制，`iwinfo` 实际值可能低于 28；BDF 补不了 ART；3000D-CI 刷前 TTL `115200n8 · 3.3V` 在手边。刷机照旧：PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`，某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。


### 补充 · WIFI 有数据 LED 就闪（本轮新增需求，一次并入）

用户追加：「帮我再设置一下 WIFI 有数据就 LED 灯就闪烁」。

旧行为：黄灯走内核 `ledtrig-netdev`，`device_name=br-lan`。无线 VAP 都桥进 `br-lan` 时统计会涨，但 **QSDK NSS offload 走捷径的包可能绕过桥计数** → WIFI 在传数据、灯却不闪；且 VAP 首启常在 39s 才 `Created a NSS virtual interface`，开机早绑的 `br-lan` 不会自动改。

| 层 | 改动 |
|---|---|
| `vs010-led-apply`（默认零常驻 netdev 档） | 新增 `wifi_led_dev()`：只认带 `statistics` 的 `wlan*`/`ath*` 真 VAP；`native_mode()` 把 `device_name` **优先绑无线 VAP**，`interval=50` + `tx=1 rx=1` 不变 → WIFI 一有收发黄灯即闪。一个 VAP 都没有（无线未起 / 自检注入）才回退 `br-lan`（有线 LAN 仍触发），历史真跑 `device_name=='br-lan'` 断言照旧通过 |
| `vs010-led-traffic`（`touch /etc/vs010/led_alternate` 守护档） | 每轮把**所有无线 VAP** 的 `rx_packets+tx_packets` 累加判定；一个 VAP 都没有才回退 `br-lan`。等待条件改成「br-lan 或任一 VAP 出现」，无线先起来不会干等桥。`nap` 分级 / `dual`·`swap` 双相位 / 4 轮自动退出结构一字未动 |
| `vs010-tick`（唯一常驻，零新增进程） | 新增 `wifi_led_rebind()`：首轮 + 每 60s 检查黄灯 `device_name`，VAP 晚建 / 重建 / 改名就幂等重绑，并把 `tx/rx` 重新置 1。只写 leds sysfs 属性，**零 reload / 零 wifi 命令 / 零驱动触碰 / 零新增 fork**，日志仅绑定真变化时写一条 |
| 不动 | DTS 两颗 GPIO LED、`.config` 三份 238 包、`99-vs010-zfinalize` 的 uci LED 事件登记（LuCI 页面可见）、S99 自启软链、绿常亮表示系统就绪、`led_alternate` 开关、`VS010_LED_MODE` 双色合成 |

🟢 自检真跑覆盖：A 档「无无线接口 → 回退 br-lan」、B 档「有 wlan0/wlan1 → 绑无线且 rx/tx=1」、C 档「VAP 重建 → tick 重绑」、D 档「守护档 WIFI 计数涨 → 走 0.2s 快相位」、E 档「注回旧 br-lan 绑定 → 负例可拦」。全部并入 `verify.sh` 的 r29.65am 段。

## 🔧 r29.65an · 开机卡 `Waiting for root device /dev/ubiblock0_1...` 修复（基于线上 r30）

**两份实机串口日志（AP 与 WDS，两个不同 job、FDT 完全相同）都卡在同一行**：UBI attach 全绿
（`good PEBs: 880` / `user volume: 3`），但始终没有 `block ubiblock0_1: created from ubi0:1(rootfs)`，
`rootwait` 死等 → 内核没进用户态，与配置/界面/主题/241/LED/NTP 注入**完全无关**。

**根因（上游与内核源码行号级实证，见 `reference/upstream/ubi-block/README.md`）**：
之前能开机的「好固件」是 **5.4.213** 另一条编译线，其内核自动为 rootfs 卷建 ubiblock；
r29.65p 切直系上游后内核换 **5.4.164**，主线 `drivers/mtd/ubi/block.c` **L576-580** 明确
「卷添加时不自动创建块设备」，而 DTS cmdline 沿用旧好固件串、**没有 `ubi.block=`**。
`build.c L1209-1254` 证明 `ubi.block=` 在 attach 之后执行，时序可行；上游 `ipq50xx/config-5.4`
L727/L729 的 `CONFIG_MTD_UBI=y` / `CONFIG_MTD_UBI_BLOCK=y` 已开。

**修复（编译期注入，仓库冻结 DTS 一字不动）**：新增 `tools/ensure-ubi-boot.py`，由 `diy-part2.sh`
在 `slim-kernel.sh` 之后、`make defconfig` 之前调用：① 钉死两个 UBI 内核开关；
② 对**已注入源码树**的 `target/linux/ipq50xx/dts/ipq5000-*.dts` 副本，在 `bootargs-append`
的 `panic=0` 后追加 `ubi.block=0,1`（按卷号，幂等）。仓库里三份 `sourcebuild/target/ipq50xx/*.dts`
属 **FROZEN54 冻结基线**，一个字节不改，`verify.sh` 几十条历史哈希断言全部照原样通过。
`ubi_init()` attach 后为 ubi0 卷 1 建 `/dev/ubiblock0_1` → `VFS: Mounted root` → `procd: - init -`。

🟢 **workflow 一字未动**（r30 的补丁机制 / 发布页校验全保留），build 仍 23 step；
契约 211 项仅 `diy-part2.sh` 一项 sha 同步；`verify.sh` r29.65an 段静态 + 真跑 + 负例全检。

**编译期验收**：`[ubi-boot] ✅ 源码树 DTS 副本追加 ubi.block=0,1：3 份`。
**刷后串口三行**：`block ubiblock0_1: created` → `VFS: Mounted root (squashfs)` → `procd: - init -`。
⚠️ 本轮是文件层修复，刷机结果以实机串口为准；重编后必须**重新刷 factory.ubi** 才生效。

## 📄 r29.65ao · 编译成功后发版声明

按用户要求，在**编译成功、publish 生成固件下载页时**，页面顶部自动带一段声明，原文逐字不改写：

> 本文件都来源于网络，编译固件为了自用和娱乐，没有用于商业行为，没有侵权的意思表示。

落地：① `vs010-custom/sourcebuild/release/免责声明.md` 固化原文；
② `vs010-build.yml` 的 `Create single firmware download page` 静态 `body: |` 顶部插入；
③ `Verify and repair firmware download page` 的 `gh release create` 补建路径改为「先写声明、再 `cat` 表格」，
保证 softprops 静默失败时补建的 Release 也带声明；
④ `publish` 本身是 `if: always() && needs.build.result == 'success'`，所以**天然只在编译成功后出现**。

🟢 **零新增 step**：build 仍 23 step、publish 仍 6 step、`body: |` 仍 1 处；
声明是**发版页面文案**，不写进固件、不动 `files.manifest` 63 项、不改 238 包基线。
`verify.sh` r29.65ao 段：原文逐字、两处位置、编译成功门槛、结构不变、补建 shell 真跑、负例判红全检。
基准清单新增 **I 组 I1** 并登记变更。


---

## r29.65ap 修订（2026-12-08）· 默认口令安全提示 + Release 附件名修复

**本轮用户要求**：admin 默认口令必须在**日志**和**系统界面**里都提示去修改，防止有人用默认密码改动配置；并体检其它可修项。修复后需推送仓库并重新编译。

### 改了什么

1. **界面四处提示**：LuCI/UBNT 登录页、根跳转页 `/`、UBNT 三页共享皮肤、SSH/串口登录横幅，醒目写明出厂默认口令 `root / admin` 的风险、修改入口（LuCI 系统→管理权 / SSH `passwd root`）与保留开关命令。
2. **日志双通道提示**：开机脚本 `fix_login()` 在仍是出厂 admin 时，同时写 `logger`（syslog / `logread`）与 `/dev/console`（串口控制台）；`VS010-日志采集.sh` 的「07 登录密码状态」节也输出提示。全程不打印 hash / 明文口令。
3. **只读状态布尔**：`/cgi-bin/vs010` 增 `pw_default`（0/1），便于界面与排障判断是否仍为出厂口令。
4. **口径不动**：r29.63「每次开机归一 admin」与官方 `VS010_KEEP_PASSWORD` / `/etc/vs010/keep_password` 保留开关**一字未改**。想让自设口令长期生效，按界面提示执行一条命令即可：`touch /etc/vs010/keep_password && passwd root`。执行后默认口令失效、重启不再被归一。
5. **顺带修**：Release 上游比对报告中文附件名被 GitHub 截成 `VS010-5.4-.md`，`sha256sum -c` 有一条找不到文件；改为纯 ASCII `VS010-5.4-upstream-report.md`。

### 结构零漂移

`files.manifest` 仍 63 项、build 仍 23 step / publish 仍 6 step、`body: |` 仍 1 处、声明原文仍 2 处、契约仍 211 项（只回填 sha/bytes）、既有自检断言一条未删。基准清单第 10 节已登记本次变更并新增 J 组 J1~J5。

### 如实边界

沙盒不实机刷入：界面提示实际渲染、串口提示可见性、`sysupgrade -c` 保配置、3000D-CI 实验 BDF、28 dBm 钳制、时区兜底仍需刷机后确认。首次刷机走 U-Boot web failsafe 刷 `factory.ubi`（清配置），之后升级走 `sysupgrade -c` / LuCI 升级页刷 `sysupgrade.ubi`。


---

## r29.65aq 修订（2026-12-08）· 清单 J6：改口令后永久保存 + CI 自检回归根治

**本轮用户要求**：「密码修改后就是永久保存，所以请务必牢记，否则只能重置了」——把这条改口令的后果正式写进基准清单。

### 改了什么

1. **基准清单第 12 节新增 J6**（纯文档风险提示）：按 J4 官方命令 `touch /etc/vs010/keep_password && passwd root` 改过口令后，hash 写入 `/etc/shadow`，**重启、切 AP/WDS 模式、`sysupgrade -c` 保留配置升级都不会回退到 admin**，即一次修改永久生效；系统只存 hash、界面/日志/CGI 绝不输出明文或 hash，**口令无法找回**，遗忘后 SSH / LuCI / 串口三处都进不去，**只能恢复出厂 / 不保留配置重刷（重置）**。请务必牢记并自行妥善保管。
2. **口径如实写清**：只 `passwd root` 而不写保留标记，重启仍按 J4 归一回 admin；J6 不推翻 2026-12-01 定下的「固定 admin」，也不把「改完即永久、无需开关」变成功能。
3. **第 10 节变更登记区**已登记本轮变更与影响面，符合「清单没写不擅自加、要变动先登记」。
4. **顺带根治 run #19 / 47947252911 的 CI 回归**：上一轮把 `verify.sh` 的 RESULT 次数推进到 65ap，但 65af~65am 共 8 处历史断言仍锁死「第 29.65ao 次」→ 6 个 build 全在 `Initialization environment` 自检步判红、publish/cleanup 被跳过。本轮把 8 处改为**版本无关但同样严格**的结构断言（单行 `RESULT: PASS` + 属 29.65a 轮次 + 长度 <1600 护栏全保留，并额外要求 PASS 字面量），以后推进轮次不会再漏改。
5. `verify.sh` 新增 **r29.65aq 段**：清单 J6 条目、第 10 节登记、J1~J5 零删、负例（删 J6 必须判红）、8 处硬断言根治全检；RESULT 次数推进到 65aq。

### 结构零漂移 / 如实边界

- `files.manifest` 仍 **63 项**、契约仍 **211 项**（本轮改的文件都不在契约里，无需回填 sha）、build 仍 **23 step** / publish 仍 **6 步** / `body: |` 仍 **1 处**；**没有改任何 `sourcebuild/files/` 下进固件的文件**，界面与日志文案一字未动，故本轮不产生新的固件内容变化、界面图与增量包/全包均不重出。
- 🔴 若要把「改后永久保存、务必牢记、忘记只能重置」这句警示**也显示到界面与日志**，属于新增固件文案，须在第 10 节再登记并改 `files/www/` 等文件 + 重新编译，本轮未擅自加。
- 沙盒不实机刷入（H5）：口令持久化在真机 `sysupgrade -c` 后的表现仍需刷机实测确认。

---

## r29.65as · 三机型各自专用 / ART / LED / 双包

用户本轮合并上一轮未回完的要求，并明确授权改 DTS（覆盖 G6「不动 DTS」）：

- 三台 DTS 按 6.18 口径改 LED：**绿=0.1 / 红=1.0 / 黄=1.1**，开机与 running 全指绿灯；
  新增 `target/ipq50xx/ipq5000-rax3000q.dts`（RAX3000Q 专用）。
- 新增 `target/inject-rax3000q.py` + `diy-part1.sh` 机型分支；DTS / BDF 三台各自落位、互不覆盖。
- 新增 `tools/apply-per-board-runtime.py`（编译期副本）：ART 三机型分派 + S97 一次性 prime +
  成功/失败双通道日志 + LED 名按机型映射；**仓库 `12-vs010-caldata` 与 63 项 manifest 一字未动**。
- 默认口令 syslog / 串口 / banner / 登录页 / 皮肤 / 根跳转六处提示已核验（J1~J6 零改动）。
- 编译条目只留 5 次（KEEP_RUNS / KEEP_RELEASES）已核验。
- 逐条对照与如实边界见 `VS010-5.4-r29.65aw-配置设置界面清单.md`；三张界面真实渲染图见 `界面图-三合一.png`。

⚠️ 沙盒不跑真实 `make`、不实机刷入；刷完按清单第 3 节核验 ART / LED / 7 天长稳。

---

## r29.65aw · 完整串口日志判读（口径订正）

用户补贴完整启动日志后，关键结论变了：**`block ubiblock0_1: created` + VFS 挂载 + UBIFS overlay
证明 `ubi.block=0,1` 修复实机生效；两路 `qmi caldata downloaded: type: 2` 证明 ART 已加载成功**，
「信号差＝没加载 ART」的推断被推翻。`board_id 0x24/0x60` 命中的是上游 3000Q 共用 BDF，
信号疑点转向 BDF 板级功率表 / regdomain / 实测 txpower；QDSS `-12`、`mac.sh` 缺失、
preinit switch 连不上、`gpio26 -517` 均定性为无害。

🔴 **r29.65at 当时编译链零改动**；r29.65aw 起把候选方案落地为「信号优先」**可选档**，
默认编译链仍一字未动。详见 `VS010-5.4-r29.65aw-串口日志判读.md`。

---

## r29.65aw · 无线信号回归（用户核对后改回 5.4 资产）

用户核对：「本来 5.4 的 VS010 BDF / DTS 就有，你不用，去用 6.18 的，不麻烦了吗？」
**核对结果：用户完全正确。** 线上 `main` 逐份都在：

- `reference/vs010-oem/board-cucc_vs010.{ipq5018,qcn6122}`：131156 B，**84 B 5.4 容器头**
  （`qmi-board-id=36/96`）+ 本机 ART @`0x1000`/@`0x26800` 的 131072 B；
  同款留档在 `vs010-6.4-baseline/bdf/`、`sourcebuild/reference/variants/`。
- `vs010-6.4-baseline/dts/ipq5000-vs010.dts`、`vs010.dtb`、`boards/vs010/5.4-line/ipq5000-vs010.dts`
  与编译用 `target/ipq50xx/ipq5000-vs010.dts`：三份 5.4 DTS 的 `qcom,board_id` 全是 `0x24/0x60`，
  与 5.4 容器头天然匹配 → **DTS 一个字不用改**。

🔴 上一轮拿 6.x 官方 payload 做移植档是绕远路，而且踩了仓库 **r29.58「6.18 BDF 实证：不搬」**
明确判定的 `@493=0x06` 崩溃点 —— **本轮 `5.4-line-ported/` 整体作废删除，零 6.x 派生二进制**。

修复照 **r29.51 仓库自述的正解** 做，三档全部由 5.4 资产派生：
`native-vs010-5.4`（整份 5.4 本机 ART 档，⚠ 历史判负待重测）/
`hybrid-vs010-5.4`（3000Q 合法结构区 + VS010 功率表段，**推荐**）/ `per-board-5.4`。
`build-vs010-5.4-bdf.py --check` 离线可逐字节重算；`vs010-bdf-check` ⑦ 段读 BDF `@493` 字节。

🔴 r29.65aw 当时 `board_bdf` 默认与 FROZEN54 一字未动、三档不设默认；
**r29.65aw 起 `vs010_signal_bdf=per-board-5.4` 已是默认**（见下节），`false` 才回退到与 r29.65at 逐字节一致的产物。
逐份证据 / 编译输入 / A/B 判据见 `VS010-5.4-r29.65aw-信号回归根因与修复.md`。

---

## r29.65aw · 三台各自专用设为默认 + 开机绿灯硬保证

用户要求「三台都用专用 DTS BDF 编译，并且一定要保证开机是绿色的 LED」：

- **`vs010_signal_bdf` 默认改为 `per-board-5.4`**：不勾任何输入，三台就各自专用。
  VS010 = 3000Q 合法结构区 + 本机 ART 功率表段；RAX3000Q = 5.4 原生档；
  MR3000D-CI = 3000Q 合法结构区 + **3000D 本机 ART** 功率表段（旧 6.x payload 档只留回退）。
  三份 BDF 两两差 519 B 以上，`@493` 全为 5/3，**零 6.x、不踩历史断言点**。
- **DTS 一个字没改**：四份专用 DTS 按机型分支注入互不覆盖，`qcom,board_id=0x24/0x60`
  与容器头天然匹配，FROZEN54 sha 不变。
- **开机绿五重保证**：绿灯 `default-state="on"` / 红灯 `"off"`；
  `led-boot` + `led-running` 全指绿灯；`vs010-led-apply` 系统就绪再写一次；
  `verify-led-runtime.py` 三台**各真跑一次** + 四份 DTS 静态断言；
  `vs010-bdf-check` ⑧ 刷后只读打印 LED 亮度；`verify-per-board-default.py`（N 组）挂 `check-all.sh`。
- **`board_bdf` 默认 / options / 两处 `||` / 23 step / 63 项 / 211 契约一字未动**；
  回退 `vs010_signal_bdf=false` 重编 → `sysupgrade -c`，与上一版逐字节一致。

🔴 首次试刷先单台 VS010、**TTL 在手边**；三台默认档未经 7 天实机浸泡。
详见 `VS010-5.4-r29.65aw-三机型专用DTS-BDF与开机绿灯.md`。

---

## r29.65ax · 发射功率 28 dBm / 全档下拉 / 改了不自动变

用户反馈「信号下拉只有 20 或 28，设置完会自动成 20 或 80，一定要默认 28 dBm 且自己改了不会被自动变」。
定位到四条链路各写各的：保存只落 `user.cfg`、不立即写 uci；tick 补洞写死 28；网桥 CGI 与 UBNT 后台显示写死 28 / auto。

- 「发射功率」改成 **`auto` + 1–30 dBm 全档下拉**，28 标注「出厂默认」；历史当前值自动补 option。
- 新增 `apply_txpower()`：**面板保存即写 uci + commit**，AP / WDS 两条分支共用。
- `user.cfg` 为唯一真源：开机 `vs010-mode` 重读、tick 补洞补的是**用户值**、三个界面显示跟随；
  空/非法→**28 dBm**，`auto`→删 uci option 走驱动默认，1–30 原样保留**永不回退**。
- `cgi-bin/bridge` / `cgi-bin/vs010` / `cgi-bin/apstatus` / `www/ubnt/index.html` 全部跟随用户值。
- 🔴 界面提示拆开 **HT20 / HT80 是频宽(MHz)**，不是功率(dBm)。
- 新增 `tools/verify-txpower.py`（O 组，含 fake-uci 真跑）挂 `check-all.sh`；
  **编译链 / DTS / BDF / FROZEN54 / 63 项 manifest 零改动**，上一轮 aw 三台专用档 + 开机绿灯全部保留。

🔴 `uci option txpower` 是请求值，实际 `iw dev` 受 BDF 功率表 / 法规 / caldata 钳制（历史实机 25/24 dBm），
不承诺硬件一定发射 28 dBm。详见 `VS010-5.4-r29.65ax-发射功率28dBm与不回退.md`。
