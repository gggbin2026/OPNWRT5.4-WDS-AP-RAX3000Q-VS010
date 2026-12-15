> ⚠ 历史记录（r20~r23）。当前基线见根 `CHANGELOG.md` / `STANDARDS.md`；
> r25 起融合线已移除、本目录为唯一编译线。

# 更新记录

| 版本 | 内容 |
|---|---|
| **第 23 次** | 按用户要求核对仓库里的 VS010 实机资料并修正板级参数：`VS010文件.txt` / `A 好固件·阶段1.txt` 原是 GBK 实机日志（已转 UTF-8 留档），里面没有 GPIO 编号，但有更硬的证据 —— `Downloading BDF: IPQ5018/bdwlan.b10, size: 131072` / `qcn6122/bdwlan.b60, size: 131072` 直接证实 r22 拉的 BDF 就是这台机器用的；`iw dev` 给出 2 phy / 4 interface 基线；`mtd15 rootfs=0x06e00000` 证实已刷三方 U-Boot 大分区；`/proc/cmdline` 证明 r22 漏了 `ubi.mtd=rootfs swiotlb=1`。GPIO 数值取自 `DTS/vs010.dtb`：按键只留 wps GPIO34(KEY_WPS_BUTTON)、删掉 3000Q 的 23/38；LED 改 mesh GPIO33 / pwr GPIO31；pinctrl 与 bias 同步；bootargs 补回两参数；分区结论更正为「由 U-Boot 填充、不写死 24 分区」。🔴 switch 私有寄存器（8 对 initvals / 位图 0x40,0x1e,0x00 / 4 个 PHY 口）逐字段提取留档但**默认不改**（有线已验证可用，改错会网口全灭），做成 `vs010_switch_oem` 可选档 + 逐字节回退脚本。 |
| **第 22 次** | 按用户要求去第三方仓库拉取 VS010 无线文件并修复 010 无线：从 `whmzsu/vs010-openwrt`（与 `xiangye277` 同一份）的 `oem_extract/` 拿到 VS010 2.4G/5G 裸 BDF（各 131072 B），用本仓库两份 VS010 ART 交叉校验（99.2% / 97.7%）。逆向 `kkstone` 的 `board-2.bin` 容器格式（84 B 头 + 131072 B body），生成 `board-cucc_vs010.ipq5018`/`.qcn6122`，`diy-part1` 注入主树并注册 `ipq-wifi-cucc_vs010` 包，Device 选入该包 + 双频段 `ath11k-firmware-*`。🔴 更正 r21 结论：本线是开源 ath11k，Q6/m3 固件由 `ath11k-firmware-*` 提供，不需原厂 `q6_fw.mdt`，缺的只是 VS010 板级 BDF；010 源码线改为默认可编。新增 `vs010-wifi-check` 实机诊断、`make-vs010-bdf.py`（支持从本机 ART 生成每台专属校准）、board-id 16 备选容器。 |
| **第 21 次** | 推倒重来，从「官方 factory.bin 融合重打包」切到 `kkstone/immortalwrt-ipq50xx @ openwrt-21.02` 真实 `make` 编译。`.config` 两份（3000Q / 010 实验），关 14 个杂项包降内存，编译期替换 Argon **v2.4.3**（最后一个 Lua 兼容 tag，v2.4.4+ 是 ucode）。沿用 r20 的单常驻 `vs010-tick` 与网桥/AP 界面物理隔离，新增 `files.manifest` 白名单杜绝历史残留混入。固件名 `Nwrt-QSDK12.2-5.4-<YYYYMMDD-HHMM>-...`。🔴 取证 `vs010.dtb`：VS010 是闭源 `cnss-qca5018` + `bdwlan.b10/b60`，与源码线开源 ath11k + `board-2.bin` 三处不兼容，故 010 源码线默认关闭、无线满血仍由融合线保证；ART 每台独立、不进固件、不硬编码 MAC。 |
| 第 20 次 | 4 个 procd 常驻 loop → 1 个 `vs010-tick`；网桥固件不含 AP 页、AP 固件不含网桥页 |
| 第 19 次 | 修 CI `Apply installed baseline` 幂等截断 BUG |
| 第 18 次 | 合并冲突善后包 |
| 第 17 次 | Argon 2.4.3（Lua）注入 + WDS 主/客 .241/.242 开关 |
| 第 16 次 | 修登录密码占位 hash、AP 弱信号、IPv6 全关、防火墙全关 |
| 第 1–15 次 | 官方 5.4.213 双机型融合底座、双模式、TTYD/NTP/STP/主题守卫等 |

## r29.21（编译失败修复 · run 46148627475）

- `strip-protocols.sh` / `check-no-protocols.py`：MUST_OFF 放行 `kmod-ppp` / `kmod-pppoe` / `kmod-pppox`（ECM 内核硬依赖），KEEP 增加它们；用户态 PPP 拨号协议仍全关。
- 两份 `.config`：三个内核模块 `is not set` → `=y`，`kmod-qca-nss-ecm-standard` 的 `+kmod-pppoe` 依赖闭合。
- 新增 `tools/compile-error-annotation.py`：失败错误行 → `::error::` annotation（多行 `%0A`）。
- workflow：锁 `REPO_REF=e1ea5628…`、失败上传 `compile-log-*` artifact、失败 grep 增补磁盘/OOM 关键字。
- `tools/verify.sh`：新增 r29.21 段与防回归负例，RESULT 升第 29.21 次。

## r29.22（第二次 Compile 失败修复 · run 46158686724）

- `tools/slim-kernel.sh`：`VLAN_8021Q` 从黑名单移除（QSDK NSS/SSDK 编译期依赖 `net/8021q/vlan.h` 的 `vlan_info` / `vlan_dev_priv()`）；护栏加 `VLAN_8021Q` / `VLAN_`；新增 `KEEP_EXACT` 主动把被关掉的 `CONFIG_VLAN_8021Q` 修回 `=y`，generic/config-5.4 缺行时自动补。
- `tools/compile-error-annotation.py`：过滤上游 Makefile 依赖警告、连续重复去重、致命行优先、新增 `[compile 日志尾部]` annotation。
- `tools/verify.sh`：新增 r29.22 段与防回归负例，RESULT 升第 29.22 次。
- 完整证据链见根目录 `编译失败核验-46158686724.md`。

---

## r29.65j · 拉取 FlyFish 同线 r14 修复 + 内核 5.4.164 写死（2026-12-04）

**用户指令**：「拉取 `FlyFish-go/H3C-RT3000-Product-R1` 修复我们的版本、内核、驱动，并修改我们仓库的日志，内核就是 5.4.164，这个写死」。

### 拉取与核验
- 远端 `main@ec46e0e179bc`（r14，2026-11-13）已实拉；仓库内 `sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/` 本就存有同 commit 的离线源包（19,946,621 B / 11252 条目），本次从源包逐条抽出补丁原文比对，HEAD 与留档一致，无更新可再拉。
- 同线判定：QSDK 11.5 / OpenWrt 21.02.7 / **Linux 5.4.164** / ipq50xx / IPQ5018 / 32-bit arm / 开源 ath11k。不是 6.18、不是 6.12、不是 5.15。
- 窗口内同线修复 7 条，逐条 commit / 日期 / 内容 / 可打性见 `r14-fixes/README-同线修复核验.md`；WDS 4addr、STP、时区/NTP 在六个上游均**未检索到公开记录**，不补不猜。

### 内核口径写死（本轮实际改动）
- 全仓显示层「基线 Linux 5.4.213 / QSDK 闭源栈」→「**Linux 5.4.164 / QSDK 11.5 · 开源 ath11k**」：`files/www/ap/index.html`、`files/www/bridge/index.html`、4 个 demo 页共 9 处；LuCI 网口页文案、两个 controller 注释同步。
- `vs010-wifi-check` 新增 `[9] 上游同线修复对照`：只读打印 `uname -r`、NSS 固件大小/sha256 前缀、`set_fw_recovery` 状态、补丁留档位置；**不写 debugfs、不 reload、不下发**。
- 历史取证里的 `5.4.213`（`reference/upstream/user-logs/A好固件-阶段1`、`VS010-实机参数.log`、`VS010-从好机器导出BDF.md` 等）是**另一条 OEM 闭源栈**的事实记录，按「日志如实」保留不改，但本轮起所有日志统一声明：本仓库唯一内核 = `5.4.164`。

### 落地分级（守住第一原则）
| 级 | 项 | 状态 |
|---|---|---|
| 🟢 已接 | 内核口径写死、`[9]` 诊断、5 条同线补丁原文 + 5 份 openwrt 适配版入库 | 零新增包、零常驻、零 reload、编译链零改动 |
| 🟡 可选 | `apply/*.patch.opt`（627 panic / 717 panic / 430·431 NAND / 853 barrier） | 默认**不**放 `sourcebuild/patches/`；启用前必须真编译验 quilt 上下文，一次一条 |
| 🔴 不做 | bridge-nf 开 ECM（`1a0411a571b3`）、6.18 全部代码、NSS 固件换版、动 FROZEN54 12 项 / 238 包 / `1:wan` / workflow | 踩 NSS VIF 红线或会编译失败 |
| ⚠ 纠正 | 「NSS 固件 12.2-156 稳定」是 6.18 线口径；本线是 QSDK 11.5 自带 `qca-nss0.bin`（781856 B），FlyFish r14 为 `12.0.r1/002`，**不替换** | 避免误刷异线固件 |

### 结论
上游确实在修且只有这一家修 5.4.164 线；本仓库**没有动内核二进制、没有换驱动 ko、没有破冻结表**，修复以「同线补丁可用化 + 口径写死 + 诊断增强」落地。真要接 627/717 进编译链，需一轮真编译 + 实机串口验收，说一声再出启用版。

**核验**：`sh verify.sh` PASS / 0 FAIL；`full-audit` 95 PASS / 0 FAIL / 4 WARN；`sh -n` ×3；适配版补丁 `git apply --check` 结构自检通过。编译链零改动：workflow sha / `.config` 两份 / BDF / DTS / `1:wan` / manifest 63 项 / rc.d 全未动。
