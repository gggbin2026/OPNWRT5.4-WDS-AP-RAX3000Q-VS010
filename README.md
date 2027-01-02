# 5.4 干净版 · 三机型 × 三模式固件编译仓（MODE3）

> 本仓只出**精简固件**；刷机后的实际 IP、掩码、NTP、SSID、密码、DHCP、模式配置，**全部由本仓编译期按模式固化**。配置在本仓 config/mode/ 按模式改，编译期自动固化，刷机即定型。
> 🟢 **现行速览（R433）· R441 定版现行值**：管理 172.10.10.241/22（客 .242）· 登录 root / admin（admin 是密码）· 无线 mac80211 AX（固定信道 6/36），5G HE160 · UBOOT 首次刷、SYS 升级，首次刷别勾保留配置。 历轮条目均为历史归档，冲突以本行为准。
> 命名 `<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>`（R406 六段式，采纳 6.18 仓同款口径），**时间 = 北京时间 `YYYYMMDDHHmm` 精确到分、9 套共用**；与 6.18 仓 `<机型>-6.18-<AP|W-Z|W-K>-6.18.64-<时间>-*` 区分；不带大小标识。旧 `+5.4+24.10+<大小标识>` 与定版号 R237 属历史归档。

## 🟢 最近两次更新

**本次（R444 · 2027-01-02）**：核验内存/CPU 占用归因；三模式固化 `ztjm.global.poll_interval=10`，取数频率 5s→10s、CPU 峰值减半；满速件、zram、sysctl、231 包与编译链全不动。
**上一次（R443 · 2027-01-02）**：四本文档逐字重复的历轮章节合并成一份归档；配置归属/件数/版本/后台入口口径消歧；删宣传话术、如实标注未实测项。

<details>
<summary>📚 完整口径与历轮日志（点击展开，不占主页版面）</summary>

## 编译出来的系统版本 / 内核（先看这里）

## 🔴 现行唯一口径 · R405 分模式三包（合并口径）

> 本段是本仓**唯一验收口径**；正文历轮 R2xx / R3xx 条目一律 **历史归档**，冲突时以本段为准。
> 合并两轮诉求：① 检索主题仓网址与配置备份、三模式 IP / 设备名、所有配置由固件仓解决；
> ② 主题仓《R405-分模式三包对接意见》+ 用户拍板「AP 有 DHCP 服务端后自动获得 IP，不然多个 AP 会冲突」。

| 项 | 现行真值 |
| --- | --- |
| 三仓地址 | 主题仓 `https://github.com/gggbin2026/AP-WDS-ZTJM`；5.4 固件仓 `https://github.com/gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010`；6.18 固件仓 `https://github.com/gggbin2026/OPENWRT6.18NSS-RAX3000Q-VS010`（来源：两仓 `5.4-6.18仓库地址.txt`，GBK 编码） |
| 配置备份 | `5.4系统备份文件/编译固件用的备份文件/5.4内核备份文件/` 三份 5.4.213 实机备份（AP .241 / WDS-Z .241 / WDS-K .242）+ `备注.txt`（GBK）；逐键解析见交付文档 |
| 产物矩阵 | **每机型 3 模式 × 2 包 = 6 包**，三机型共 **18 包**；每模式 = UBOOT 首次刷机包 + 系统升级专用包，刷机即定型、无需切换 |
| 产物命名（R406 六段式） | `<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>`；例 `vs010-5.4-AP-5.4.213-202612280746-UBOOT.ubi` / `vs010-5.4-AP-5.4.213-202612280746-SYS.bin`；时间 `YYYYMMDDHHmm` 北京时间精确到分、meta 一次算好 9 套共用；**不带大小标识**；Release tag `24.10-5.4.213-<批次>` 只作直链与版本锚点，不是文件名前缀 |
| 交付包命名（R415 补记） | `<仓名>-R<号>-<部件名>+<大小标识>.zip`；大小标识 = 包实际字节换算 MB（一位小数），例 `5.4固件仓-R415-界面遥测真值链修复包+13.0MB.zip`；**只管交付的补丁包/全包，固件 18 份产物仍不带大小标识** |
| 管理 IP | WDS 主 `172.10.10.241`、WDS 客 `172.10.10.242`、AP 默认 `172.10.10.241`，掩码 `/22` 恒定；**AP 有 DHCP 服务端 → 自动取址；无 DHCP → 回落 `.241/22`**，多个 AP 不抢地址；**IP 改完可保存** |
| 设备名称 | AP = `AP-<本机 MAC>`（MAC 用设备自己的）、WDS 主 = `WDS-Z`、WDS 客 = `WDS-K` |
| 配置归属 | **所有配置由固件仓编译期固化**：`config/mode/<模式>/` 写进 `openwrt/files/etc/config/` 与 `/etc/ztjm/role`；主题包不再下发任何配置 |
| 主题包（R405） | 每内核三个模式包：`ztjm-theme-ap` / `ztjm-theme-wds-master` / `ztjm-theme-wds-client`（5.4 `.ipk`、6.18 `.apk`）；从 `latest-release.json` 读 `mode_packages`、`assets[ipk|apk][<包名>].latest_url`、`recommended`、`compat.MODE`；**不找 `ztjm-suite`、不按 `v<VERSION>` 拼固定名** |
| 根入口 | `uhttpd.main.index_page=ztjm.html`、`cgi_prefix=/cgi-bin`（固件仓固化 `/etc/config/uhttpd`）；主题包装 `/www/ztjm.html`，**主题包不装 `/www/index.html`（归 luci-base）** |
| 口令 / 插件 | `files/etc/shadow` 放 `admin` 对应的 root hash；插件（`luci-app-opkg` / `luci-app-filetransfer` / `iperf3` 等）按仓内 `.config` 选包，主题包只做界面能力探测 |
| 系统后台 | 改 IP / 设备名可保存（`cfgsave` → `/etc/ztjm/user-config`），开机不回灌、不覆盖用户值、不推翻模式定型 |
| 验收串 | `uci get uhttpd.main.index_page`、`grep '^root:' /etc/shadow`、`uci show wireless | grep '=wifi-device'`、`ls /www/luci-static/ztjm/`、`opkg list-installed | grep ztjm-theme`（详见交付文档 §八） |

**防歧义**：旧 `<机型>+5.4+24.10+<批次>+<大小标识>-UBOOT.ubi / -SYS.ubi`、独立 `<大小标识>.zip`、`-factory.ubi` 一律 **历史归档、非现行命名**；**交付包（补丁包/全包）自 R415 命名补记起现行 `<仓名>-R<号>-<部件名>+<大小标识>.zip`**（大小标识 = 包实际字节换算 MB、一位小数；例 `5.4固件仓-R415-界面遥测真值链修复包+13.0MB.zip`），交付包名与固件产物名**两个域、互不套用**；全仓不再出现「两包一机型」「双固件」「配置归主题仓」「界面切模式」「零写入」「6 份固件」这类旧版表述；历轮日志中类似字样只作历史归档。线上主题仓 HEAD `08edb8f`（2026-12-28 09:12 北京）已发布 **v1.0.62**：R405 三模式包 `ztjm-theme-ap` / `ztjm-theme-wds-master` / `ztjm-theme-wds-client`（3 `.ipk` + 3 `.apk`）；本仓 R407 已按线上真清单（schema 5 / `mode_packages` 数组 / `compat.ipk.MODE`）对接就绪，编译期按 `matrix.mode` 拉对应 `.ipk` 具体 tag 直链。

**现行护栏**：全仓核验 **51 自检桩**（按 `tools/verify-full-repo.py` 的 SELFTESTS 真值动态取）；R410 新增 `tools/test-no-ambiguity.py`，R412 新增 `tools/test-sysupgrade-image.py` / `tools/test-release-bundle.py`；R413 新增 `tools/test-uhttpd-cve.py`，与 `tools/test-three-mode.py` / `tools/test-r405-mode.py` 一并接进接线步、出货步、发布步与全仓核验；R417 新增 `tools/test-fetch-sha-heal.py`（资产缓存串档自愈）接进全仓核验；R421 新增 `tools/test-admin-tabs.py`（系统后台页签/高级设置入口防回归）接进接线步 `--tree` 与全仓核验；R422 新增 `tools/test-wifi-bringup.py`（无线开机拉起护栏）接进接线步 `--tree` 与全仓核验；R423 新增 `tools/test-backup-align.py`（5.4.213 三模式备份对照护栏）接进接线步 `--tree` 与全仓核验。；R429 新增 `tools/test-upstream-anchor.py`（上游更新归属与锚点护栏，零联网）接进全仓核验；R430 新增 `tools/test-theme-v169-contract.py`（主题仓 v1.0.69 包全链对接护栏）接进全仓核验；R431 新增 `tools/test-b04-clone-guard.py`（B04 拉取上游源码树自愈护栏）接进全仓核验。



| 项目 | 本仓固件实际值 |
|---|---|
| **系统版本（用户态口径）** | **24.10**：`opkg` + `ipk` + `Lua LuCI`，主题仓 R346 双容器口径（R347 / `v1.0.38` 属历史归档；**v1.0.54 / R384 为历史时点锚点，现行口径见文末 R410 节**）；**不是 25.xx**，也**不是官方 OpenWrt 24.10 发行版**（官方 24.10 用 6.6 内核，本仓是 5.4 QSDK 内核 + 24.10 用户态口径） |
| **内核** | **Linux 5.4.164 / QSDK 11.5.0.5**（简写 `5.4 QSDK11.5`）+ **NSS 12.2-156**（LOW，256MB 不死机红线） |
| **时间（六段式第五段）** | **`YYYYMMDDHHmm`**（北京时间精确到分，每次编译由 meta job 生成一次、9 套共用；旧 `YYYYMMDD-HHMM` 批次属历史归档） |
| **固件包命名（唯一现行）** | `<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>`，例 `vs010-5.4-AP-5.4.213-202612280746-UBOOT.ubi` / `vs010-5.4-AP-5.4.213-202612280746-SYS.bin` —— 一眼看出机型、内核系、模式、版本号、哪次编译、哪种用途；不带大小标识 |
| **主题包版本** | **不锁版本**：每次编译由 GitHub API `/releases/latest` 权威 tag + 自动追新（R408）拉主题仓当前最新三模式包，写进 `ZTJM_TAG` / 固件内 `/etc/ztjm-pkgs-release` / 本次 Run 的 Summary；**不进固件文件名**。`v1.0.54` / `v1.0.62` 均为历史时点锚点，`v1.0.38` 仅作离线桩形态 |

## 这个仓库是什么

一个**精简、满速、低占用、不死机**的固件编译仓，不是上游全家桶，也不是配置仓。

| | |
|---|---|
| 机型 | 移动 **RAX3000Q**、联通 **VS010**、移动 **MR3000D-CI** |
| 用途 | 每个模式出 **UBOOT 首次刷机包 + 系统升级专用包** 两份；**按三模式各出一套**（按三模式各出一套，刷机即定型） |
| 一次编译 | `device=all` → **3 机型 × 3 模式 × 2 包 = 18 份固件**，发布到**一个 Release**，下载页 18 个可点直链 |
| 内核 | **5.4 QSDK11.5（5.4.164 / QSDK 11.5.0.5）** + NSS 12.2-156；现行 `=y` 包 **232** 基线（R265 后恢复 3 项 ECM 编译期依赖，三份 `.config` 同数，以实跑 `grep -c` 为准；229 属 R262~R264 历史值），少插件 |
| 性能底线 | 有线/无线**满速**（13 个编译件硬校验）、无线**满格**（本仓**机型专属** BDF：3000D-CI 用 5.4 移植专属档、3000Q/VS010 用实机满格档各自落位）、编译期**关 IPv6**、**开机绿灯**（本仓 `assets/dts` 三机型**各自独立**实机 DTS）；**板级资产编译期只认本仓 assets**，上游树缺 DTS / 改目录由本仓整份兜底，不停编 |
| 实际 IP | **主题仓安装包 `/etc/config/ztjm` 的值**：WDS 主 / AP `172.10.10.241`、WDS 客 `172.10.10.242`，掩码 `255.255.252.0` |
| 界面 | 输入设备 IP 进 **ZTJM 界面**（根跳转 `/luci-static/ztjm/ap.htm`）；主题、配置页、三按钮、取数全由主题包提供 |
| 固件仓写什么 | **编译期按模式固化配置（运行期不切换、不回灌）**：编译期按模式写 `/etc/config/network`、`system`、`wireless`、`ztjm` 并落 `/etc/ztjm/role`；除两条接线外，编译期再落模式配置与 `user-config` 标记，开机不回灌 |

## 🔴 刷机前必读

- **实际 IP 由固件仓按模式编译期固化、后台可改可存**：开机即该模式真值（`/etc/config/network` 编译期落地），刷机后输入该模式 IP 即该模式界面；**IP 与设备名在系统后台改完可保存**。
- 🔴 **实际管理地址落地链（历史归档·R384 当时口径，不是现行）**：主题仓 `option lan_proto 'static'`（引擎 `D_LAN_PROTO=static`）、默认角色 `ap` → `network.lan.proto=static` 直接写 `ipaddr=172.10.10.241/22`，WDS 主 `.241`、WDS 客 `.242`（掩码 `/22` 恒定，切角色 IP 随切）。**R383 前历史归档**：`option lan_proto 'dhcp_fallback'` → `proto=dhcp`、不写 ipaddr，`lan_fallback_check()` 在上级无有效 IPv4 时才**回落** `.241/22`，已退役不作验收口径。（历史归档·R384 前形态）本机不发 DHCP 服务端、上电瞬间仍是上游默认，`S96ztjm-role` 收敛后才变；现行固件开机即编译期固化的该模式真值。
- 首次刷 UBOOT 包**别勾「保留配置」**；UBOOT 是 UBI 卷镜像，U-Boot 救援页**写进不用的系统槽（UBI 卷，不是 raw .bin）**，别改扩展名、别按 `.bin` 整片写 mtd；留另一个系统槽作退路；VS010 TTL 是 **1.8V**，3.3V 模块必须加电平转换、禁止直连。
- **没有 7×24 长稳实机数据**，不编造结论；真实 `make`、实机刷机、运行期流畅度与 NSS 对 WDS 4addr 降速未验证。

### 🔵 R242：按 6.18 仓 R213 同思路核验「刷入语义 / 出厂管理地址落地链」

- **核验方法**（静态核验 + 上游/主题仓源码逐行实读 + 离线 / uci 语义桩）：上游 PIN `ec46e0e` 的 `target/linux/ipq50xx/image/Makefile` 逐行读到 `Device/UbiFit` 的 `KERNEL_IN_UBI := 1` / `IMAGE/nand-factory.ubi := append-ubi` / `IMAGE/nand-sysupgrade.bin := sysupgrade-tar | append-metadata`；主题仓 `package/ztjm-role/files/etc/config/ztjm` 读到 `option lan_proto 'dhcp_fallback'`、`usr/sbin/ztjm-role` 读到 `D_LAN_PROTO=dhcp_fallback`、`set_ip()` 的 `[ "$role" != "ap" ] && proto=static` 与 `lan_fallback_check()`；再逐行核出货脚本、下载页生成器与四份文档。
- **结论**：#22 编译成功、3 个 artifact 都在，**不是编译失败、不是 BDF 串用**。核出两类口径问题：
  1. **A 型（同型隐患，5.4 不是既成改名错误）**：6.18 仓 R204 把 UBI 卷 `factory.ubi` 改名 `-factory.bin` 出货 → U-Boot 救援页按 raw 整片写 mtd，内核起不来；R213 改回按来源扩展名原样输出。本仓 UBOOT 一直是 `.ubi`、来源是 `nand-factory.ubi`，救援段实证 `UBI install into rootfs: read back OK`，**没有既成改名错误**；但 `rename-uboot-sys.sh` 旧口径允许 `*-factory.bin` / `*-sysupgrade.bin` / `*.tar` 一律贴 `.ubi`，且四处页面没统一**写进不用的系统槽（UBI 卷，不是 raw .bin）**口径 → R242 补**来源扩展名契约**：UBOOT 来源必须 `nand-factory.ubi`、SYS 按来源扩展名原样输出、禁止 `.bin` 冒充，**别改扩展名**。
  2. **B 型（确证的真冲突）**：出厂 `lan_proto=dhcp_fallback`、默认 `ap` → `proto=dhcp` 不写 ipaddr，上级有 DHCP 从上级拿，无 DHCP 才**回落** `.241/22`，WDS 主/客强制 static；而现行清单 / README / 汇总 / 下载页四处一律写**无条件 `.241/22` + 电脑手动设同段**，与主题仓设计相反 → 按 `.241` 找不到设备是设计行为。R242 四处统一成**实际管理地址落地链**（`lan_fallback_check()` 三态）。
- **修法**：出货脚本来源扩展名契约 + 下载页四处页面口径 + 新增 `tools/test-brush-contract.py` 防回归桩（uci 三态 / 来源映射 / 旧错 0 残留）+ 复核 D21 + 全仓 16 桩；`build.yml`、三份 `.config`、DTS/BDF、13 满速件、两条接线、命名定版一字未动。
- **排除项**：6 份机型专属 BDF 由 `assets/boards` 按机型注入（无串用）、三份 DTS 各自独立且绿灯归一、13 满速件硬链、R241 启动契约桩 39/0 全在位。
- **边界**：静态核验 + 上游/主题仓源码 + 离线 / uci 语义桩，**没有实机串口日志与 U-Boot 刷入记录**；UBI 卷实机写入、AP 回落后 `.241` 生效、7×24 长稳仍需实机确认。

### 🔵 R241：刷机后无法开机 · 全仓逐行核验与启动契约加固

- **核验基准**：线上 head `3b927c0e`（R240 已上传）→ #22 编译成功（5 job 全绿、3 artifacts、Release 8 资产、6 份 `.ubi`）；逐行核对 `.github/workflows/build.yml` 13 步、`stage-local-devices.py` 注入块（与旧线 5.4 `device-vs010.inc` / `device-3000d-ci.inc` 同构、`DEVICE_DTS_CONFIG=config@mp02.1` 有旧线实证）、`stage-local-board-assets.py` 兜底、`apply-led-dts-mode.py` 的 bootargs 行级归一（三机型编译树 DTS 均带 `ubi.block=0,1`）、`ensure-fullspeed.sh` 的 6 份专用 BDF 与 13 满速件、`rename-uboot-sys.sh` 机型内容断言。
- **结论**：**仓库编译链没有新增"必然无法开机"的缺陷**；#22 产物机型内容断言通过、FIT config / bootargs / UBI kernel 卷的上游宏链都在位；R240 是纯表述修订，编译期行为一字未动。
- 🔴 **核验中确认的 3 个真短板（本轮修第 1 个）**：
  1. **出货前只验机型 model 明文，不验 U-Boot 真正依赖的启动契约**（UBI `kernel` 卷 / FIT `config@mp02.1` / DTB `ubi.block=0,1`），这类问题只能刷机后暴露 → R241 新增 `tools/test-boot-contract.py` 只读诊断 + 自检桩，`rename-uboot-sys.sh` 出货前留痕（**只打印不判红**，不误杀已成功的编译链）。
  2. **（历史归档·R384 前）主题包 `S96ztjm-role` 首次开机收敛链**（`wifi reload` / `network reload` / 30s 回滚看门狗）在 5.4 满格 BDF 下未实机验证；bootargs 里 `panic=0` 会让一次可恢复的内核 panic 变成永久挂起，放大"无法开机"观感 → 入口在主题仓，本仓不改运行期配置。
  3. 若看到 **`192.168.1.1` 华为登录页**，说明设备进的是另一个系统槽 / 原厂系统，**不是刚刷的固件没起来**；U-Boot web failsafe 日志里 `bootconfig set rootfs 0` 与 `rootfs already 0, no change` 是槽位口径。
- **按 TTL 现象定位**（先开串口再上电，115200n8 / 1.8V）：
  | TTL 现象 | 定位 |
  |---|---|
  | 停在 U-Boot / 无 `Starting kernel` | FIT `config@mp02.1` 或 UBI `kernel` 卷；看出货步 `[boot-contract]` 诊断 |
  | `Starting kernel` 后卡 `Waiting for root device /dev/ubiblock0_1` | DTB `bootargs-append` 没合并进 cmdline（查 `ubi.block=0,1`） |
  | 内核起来但无网 / 无 Web / 反复重启 | 主题包收敛链、`wifi reload`、Q6/BDF；看 `dmesg`、`free` |
  | 出现华为登录页 / `192.168.1.1` | 另一系统槽或原厂系统，不是编译问题 |
- **边界**：需要贴 TTL 完整日志才能定死具体是哪一个；本轮补丁不改 `build.yml`、三份 `.config`、DTS/BDF、13 满速件、两条接线、产物命名与下载页，**不需要重编即可保持 CI 绿**。

### 🟢 R240：全仓表述一致性核验（防歧义 / 防白屏 / 防死机）

- **只修表述，不动编译行为**：逐行逐句核完 69 文件与四份文档、日志、清单，修掉 4 类会误导改错的冲突 —— ① R233 历史段曾写「框内显示账号密码 / 框内常驻改密提示」，与 R236 现行三态（banner 不含任何口令字面值、改完不显示）打架，现已统一标注「历史段 · 现行见 R236 三态」；②「R237 起随轮次走」与**版本段固定 `24.10+R237`**（修订轮次不进文件名）冲突，已统一；③ R234 当时数字（62 文件 / 297 项 / 6 桩）与 R233 的 31/0、217→231 项被当作现行，已改为现行真值并标明「当时…仅作历史记录」；④ `现行口径（R222…）` 标题与 CI 搜 `R222 定版契约全过` 过时，已回正为 `R240` / `R243 定版契约全过`。
- **白屏 / 死机护栏仍在位**：不写 `mediaurlbase`（R292 白屏实证）、不动 `etc/config/uhttpd`（R193）、D14 机型专用性内联实跑、全仓危险执行语句逐行扫描命中 0；本轮未发现新的白屏/死机风险表述，也未新增任何运行期写入。
- **防回潮**：新增 `tools/test-doc-consistency.py` 把上述冲突做成硬断言，接进复核 D19 与全仓核验（R240 当时 12 桩、R241 当时 13 桩、R242 当时 14 桩，现行 16 桩），接线步自动跑；谁把旧表述写回来当场判红。
- 边界：纯表述/注释/自检修订，三份 `.config`、DTS/BDF、13 满速件、workflow 13 步、两条接线、产物命名、下载页、主题包口径**一字未动**；#21 产物仍有效，本次补丁不需要重编即可保持 CI 绿。


### 🔴 R243：修 #23「只要清空仓库就会编译失败」（形态无关核验）

- **现象**：head `f8bad73` 清空重建后 #23 三个 build job 全挂 **step10 接线**，14m52s、0 artifact、无 `::error::` 文本，只有 `Process completed with exit code 1.`；`编译条目清理` 与 33 条 `[r29.24 repair]/[devices]/[purge]` notice 全正常，不是编译或主题包拉包失败。
- **根因**：`check-theme-r322-align.sh` 有一条形态分支 —— 线上含 `nwrt/` 或 `0-先看我-R22*.txt` 就**跳过**内联全仓核验（#21/#22 因此过）；清空重建后落到 else，而 `verify-full-repo.py` 当时 `rglob` 扫全树逐行做 UTF-8 断言，把重新上传的 14 份 `.mbn/.pdf/.doc` 留档层当文本判红 → 复核 `FAIL 2` → step10 `exit 1`。**不是 DTS/BDF/满速件/配置缺失**（71 核心文件与干净版逐字节一致、0 缺 0 不符）。
- **修法**：核验范围改成 `CHECKSUMS.sha256` 定义的**核心交付层**（+ 内置 sha 清单文件），留档/备份层只如实统计不判红；复核脚本**删掉形态分支**，任何形态都走同一条内联实跑路径；新增 `tools/test-repo-shape.py`（4 种形态 + 核心缺件负例）与复核 **D22** 护栏。
- **一字未动**：`build.yml`（仍 13 步）、三份 `.config`、DTS/BDF、13 满速件、两条接线、产物命名、下载页、主题包口径。
- **实测**【R243 当时，历史归档；现行数字见文末 R247 消歧节】：干净树与「干净核心 / 清空后带二进制留档 / 原地覆盖带 nwrt 旧口径 / 中文路径+GBK 文本」4 形态全 `RESULT: PASS`；核心文件缺一判红；复核 334/0、全仓 508/0（71 文件 / 16 桩）、`sha256sum -c` 0 失败。
- **用法**：增量补丁按原路径覆盖 → push → Run；清空重建用 R243 全包。以后仓库里留任何备份、UBOOT、PDF、中文名 GBK 文件都**不会再影响编译**。

### 🔴 R239：修 #20「出包时报 [art] 未找到任何 factory(UBOOT) 产物」

- **现象**：#20（head `a931325`）跑 59m31s，`meta` 清理成功、三机型 step9/10/11 全绿、`make` 成功，但 **rax3000q 出 1 个 artifact，cucc_vs010 与 cmcc_mr3000d-ci 在 step13 改名出包时报 `[art] 未找到任何 factory(UBOOT) 产物`**，release job skipped。
- **根因（真实上游 R1 `image/Makefile` + GNU make 实证）**：上游 Makefile 最后一行是 `$(eval $(call BuildImage))`，GNU make 在**读到这一行时立即展开**其中的 `$(foreach device,$(TARGET_DEVICES),...)`。R231 旧写法把两个机型块**追加到文件末尾（锚点之后）**，那两行 `TARGET_DEVICES += ...` 还没被解析 → 设备根本没实例化：make 不报错、但 `bin/targets` 零 factory；同时 `DUMP=1` 的 `.targetinfo` 也看不到它们 → defconfig 把 profile 回落到 `cmcc_rax3000q`（#20 日志里的 `[pin-profile]` notice 就是旁证）。rax3000q 是上游原生设备，所以只有它出包。
- **修法**：`tools/stage-local-devices.py` 改为**插到 `$(eval $(call BuildImage))` 之前**，并剥离历史误位的同名块（可修复旧树）、空白行归一保证逐字节幂等；缺锚点/结构漂移明确判红。`tools/rename-uboot-sys.sh` 补零产物时的锚点行号诊断，下次不再含糊报错。
- **实证**：真实上游 Makefile（12.6KB）注入后 GNU make 真解析 `AT_BUILDIMAGE=[... cucc_vs010 cmcc_mr3000d-ci]`（旧口径复现时两机型**不在**清单里）；自检桩 `tools/test-device-inject-order.py` 18/0（负例/正例/幂等/误位修复/护栏）；D18 护栏 9 项；复核与全仓逐行核验全过。
- **边界**：改的是编译期 device 实例化位置，不动 `.config`、DTS、BDF、满速件、主题包配置、13 步编译链、清理 job；未跑真实 1 小时 `make`、未实机刷机。

### 🟣 R238：编译条目自动清理（6.18 仓同款）+ #19 接线步失败修复

- **6.18 仓核验结论**：它页面正好 **5 条 run、1 个 active workflow**，能自动清不是靠手点，而是把清理接进 `build.yml` 顶层 `permissions: actions: write` + **第一个 `meta` job**（`continue-on-error: true`、`GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}`、`KEEP: ${{ vars.KEEP_RUNS || 5 }}`、仓库级 `/actions/runs` 全局口径），workflow 注释写明「参考 5.4 仓 r29.65a：清理放第一个 job（总在跑）」。另有 `nwrt/scripts/ci/keep-five.sh`（MODE=all 连 Release 也留 5）、`prune-runs.sh`（stamp job 自动 --apply、删除失败忽略）。**5.4 干净版仓之前只有独立脚本、要用户手头 admin PAT 才执行 → 一直停在 dry-run**，这就是"它反而正常了"的全部原因。
- **R238 已移植**：本仓新增 `tools/keep-five-runs.py` + `meta` job（CI 自带 token 自动执行、只留最新 5 条、当前 run / 进行中不删、删除失败忽略、永不阻断编译、不动 Release），`build` 加 `needs: meta`；build 仍 13 步、release 仍 4 步。每次 Run（哪怕失败）自动清，不用你再跑脚本。
- **#19 编译失败根因**（三机型同挂在 step10 接线，非编译、非主题包）：`tools/test-per-device-assets.py` 依赖沙盒私有路径 `/tmp/r233-r1`，线上 CI 没有 → 第 3 节 SKIP + exit 2 → 复核 D14 内联判红 → `R237 复核有失败项` exit 1。已改成**脚本内自带最小等价 R1 桩**（零联网、零外部路径、三机型第 11 步永远实跑），并把"全仓 6 份 sha 清单"断言排除留档层（`ATR文件/` 等），线上 110 文件形态复核 **284/0**。
- **实测**：清理自检 17/0（19 条→留 5、当前 run 换入保留区、进行中跳过、无 token 跳过且 exit 0）、机型专用性 154/0（干净树与 110 文件形态各一遍）、复核 0 失败、全仓逐行核验 0 失败。
- **边界**：删除动作由 CI 自动执行但本会话未跑真 CI；删 run 会连带删 artifacts，旧线救援固件（#7/#10/#6/#48）删前请自行下载；只在 Actions 真实 Run 后页面才会变成 5 条。

### 🔵 R237：固件包含系统版本号 + 首页写明版本/内核

- **用户口径**：固件包要含版本号（不然不知道系统版本是多少），仓库首页要写明编出来的系统版本与内核。
- **真值口径（不编造）**：系统/用户态版本 **24.10**（`opkg` + `ipk` + `Lua LuCI`，主题仓 R346 双容器口径（R347 / v1.0.38 属历史归档；现行主题仓口径见文末 R249 消歧节））；**不是 25.xx**，也**不是官方 OpenWrt 24.10 发行版**（官方 24.10 用 6.6 内核）。内核 **Linux 5.4.164 / QSDK 11.5.0.5**（简写 `5.4 QSDK11.5`）+ **NSS 12.2-156**。
- **修法**：`rename-uboot-sys.sh` 的 TAG 改为 `<机型>+5.4+24.10+R237+<大小标识>`，定版号默认从 R222 升到 **R237**（原来一直停在 R222 是滞后）；下载页 HTML/JSON/Release 正文、Run Summary、README 首页版本表、RELEASE_NOTES 命名段全部同步，一眼可见系统版本、内核系与定版号。主题包版本仍单独留在 `/etc/ztjm-pkgs-release`，不进文件名。
- **实测**：新增 `tools/test-firmware-version.py` —— 三机型各实跑改名脚本（含 R231 机型内容断言）+ 下载页生成器，**61 项 0 失败**：产物名逐字含 `+5.4+24.10+R237+`、无 R222 滞后、无 25.xx 猜测、SHA256SUMS 逐字节回算、6 个直链全含版本段、JSON `sys_version`/`kver_full`/`version` 齐、首页与 Summary 口径齐。报告见交付的《系统版本与内核口径核验报告-R237.md》。复核加 D16、全仓核验自检列表 9 桩。
- **边界**：离线实桩核验命名与显示口径，未跑真实 1 小时 `make`、未实机刷机；版本真值来自主题仓 R346/R347 口径与本仓 `assets/dl/README.md` 的 5.4.164 / QSDK 11.5.0.5 实证。

### 🟣 R236：口令三态 + 无线满格 / 无线速率满 / 有线满速 逐行核验

**TTL / TTYD 登录时的密码显示（你点名的）**：
- `/etc/banner` 静态框**已删掉所有密码字面值**（不再有 `admin` / 口令 / 密码 / passwd / 改密提示），改完密码后不会有人一进 TTL 就看到密码。
- `/etc/profile.d/10-ztjm-ttl-info.sh` 用**命令读 `/etc/shadow`** 的 root 字段与出厂真值 hash 比对，三态：
  - 仍是出厂默认 → 状态行显示 `默认口令 admin（出厂，尚未修改）` + **每次登录都提示**「⚠ 请及时修改登录密码：passwd 或 界面「系统 → 管理权」」；
  - 用户已改 → **不显示任何口令/密码行、不再提示改密**，只显示真实 IP 与账号（尽量不显示）；
  - 空口令 → 如实显示「未设置」+ 提示（仅自检桩形态，生产由编译期 shadow 固化排除）。
- 管理员可用命令自查口令状态（仅 root 可读 `/etc/shadow`，权限 600）：
  `awk -F: '$1=="root"{print $2}' /etc/shadow` —— 与 `$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.`（= `openssl passwd -1 -salt nwrt2026 admin`）相同即仍是默认口令。**登录画面不打印 hash**。
- 实测 `test-ttl-banner.py` 44 项 / `test-ttyd-login.py` 67 项 0 失败：三态 × 5 种 TERM stderr 全空、框线逐行 66 列等宽、连登两次老提示不漏、改完态完全不出现 admin/口令/密码字样。

**无线信号满格 / 无线速率满 / 有线数据满速（再逐行核验一遍）**：
- 无线满格 = 本仓 6 份机型专属 BDF（`QCA-ATH11K-BOARD` / 131156B / payload@84），VS010 档 `.meta` 的 qmi-board-id=36/96、@493=5/3（5.4 Q6 合法值）逐行回算一致；3000D-CI 专属档与另两机型不同。
- 有线/无线满速 = `ensure-fullspeed.sh` 12 项公共满速件（NSS 数据面 / ECM / SSDK / wifi-meshmgr / ath11k / 双固件 / NSS 固件 / zram）+ 机型内存档 = **13 项硬链**，三份 `.config` 逐行全 `=y`；IPv6 残留 0、`=y` 包基线未塌；不 `|| true` 放过、不回退 stable、禁止共用护栏在。
- 出厂无线基线「只 AX / 28dBm / 自动信道 / 5G HE160 / 2.4G HE40」由主题包按内核矩阵在 5.4 QSDK 归一 `HT160/HT40`（R334/R335 口径）；`nss core 0 booted successfully` / 「有线 NSS/ECM 加速早已在跑」串口实证留档。
- `tools/test-fullspeed-wireless.py --report` **78 项 0 失败**，报告见交付的《满速满格逐行核验报告-R236.md》。
- 边界如实：离线逐行核验，未跑真实 1 小时 `make`、未实机刷机复测信号/速率；长稳、运行期流畅度、NSS 对 WDS 4addr 降速、3000D-CI 实机表现仍未验证。

### 🟢 R235：各机型专用 DTS / BDF 逐行实证（回答"会不会越修越坏"）

- **是专用的**：三份 DTS 互异（`4caa4d29` / `699f0854` / `184cbbb1`），6 份 BDF 全在本仓 `assets/boards/<机型>/5.4-line/`，3000D-CI 的 `76194d62`/`56ef3da4` 与另两机型的 `d5e813cd`/`b6cbcddc` **逐字节不同**（禁止共用）；VS010 与 3000Q 满格档相同属历史实机实证，目录各自独立、按机型各自落位。
- **三机型各跑一遍第 11 步**：`tools/test-per-device-assets.py` 对 3 机型分别实跑 `slim-config → stage-local-devices → pin-target-profile → check-no-protocols --repair → stage-local-board-assets → ensure-fullspeed <机型> → apply-led-dts-mode --device <机型>`，实证注入的 BDF 等于本机型真值、profile 只留本机型一个 `DEVICE=y`、LED 归一**只改本机型 DTS**（另两份字节不动）、本机型 DTS 自带 `ubi.block=0,1`。**154 项 0 失败**，报告见交付的《机型专用性逐行核验报告-R235.md》。
- **清单逐行回算**：6 份 sha 清单、2 份 `.meta`（整文件 sha / `payload@84` sha / size / qmi-board-id）、7 个脚本硬编码资产真值、三份 `.config` 的 PROFILE/DEVICE/满速件/内存档，全部逐行对实物核验，0 漂移。顺带修了全仓核验脚本对根清单路径的**漏检**（原来路径解析错会静默跳过，现改为缺文件判红）。
- 🔴 **这几轮没碰板级**：R232→R233→R234 的 3 份 config、3 份 DTS、6 份 BDF、7 个板级脚本逐字节相同，workflow 仅清理过第 141 行尾随空白。R233 只加 TTL 只读显示层、R234 只加编译期 `/etc/shadow` 与自检/核验，**DTS/BDF/满速件/profile 钉死链一个字节都没改**。复核脚本 D14 内联实跑该桩，以后每轮自动防退化。

### 🔵 R234：TTYD 终端正常登录 / 使用 / 显示 / 零报错 + 全仓逐行核验

- **TTYD 登录链实证**：官方 `utils/ttyd/files/ttyd.config` 是 `option command '/bin/login'`、`ttyd.init` 要求 `command` 非空且 `enable=1`；R1 树 `package/base-files/files/usr/libexec/login.sh` → `exec /bin/login`，`/etc/profile` 先 `cat /etc/banner` 再加载 `/etc/profile.d/*.sh`。
- 🔴 **上游默认会坏**：R1 树 `package/base-files/files/etc/shadow` 是 `root::` **空口令** → `/bin/login` 无口令可验，且 `/etc/profile` 登录后必打 `WARNING! There is no root password defined`，紫色框里的 `admin` 也会变成假值。
- **R234 修法**：接线步第 ④ 条编译期固化 `files/etc/shadow` 的 root 口令 = `admin` 的真值 MD5-crypt hash（`$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.`，`openssl passwd -1 -salt nwrt2026 admin` 逐字节实证，与 6.18 仓 `nwrt-passwd` 同口径），权限 600。于是 **TTYD 用 root / admin 正常登录、无 WARNING 报错、紫色框 admin 是真值**；用户 `passwd` 自设后写 overlay 覆盖，绝不回退、不覆盖用户口令。这是一次性编译期落地，**不是运行期归一**，IP/NTP/无线/LED 等运行期配置仍 100% 归主题包。
- **正常显示**：TTYD 是 xterm.js（`xterm-256color`），紫色 `38;5;141` 与 Unicode 框线逐行对齐；banner 恰 2 个 ESC 序列、无 NUL/CR/BEL/BS 等扰终端控制字符；`/etc/profile.d/10-ztjm-ttl-info.sh` 在 `xterm-256color/xterm/linux/vt100/screen-256color` 五种 TERM 下 **stderr 全为空**（零报错），只读 `br-lan` 实际 IP 与 `/etc/shadow` 真实口令状态。
- **不卡机 / 不死机**：显示层无写文件、无网络、无服务、无常驻、无循环、体积 < 4KB；接线步只复制文件不启动服务；R409 起无 S96 收敛链（已退役）；配置全由本仓编译期按模式固化，接线步只回读真值、不启动服务。全仓代码行逐行扫描 `reboot / mtd -r / dd zero / nohup / sleep infinity / kill -9 / sysrq / init.d restart / uci set / wifi reload / network reload` 命中 0 条。
- **全仓逐行逐句核验**：`tools/verify-full-repo.py`（`--report` 出报告）——**78 核心文件、26 个自检桩**，逐行核验编码/控制字符/格式/语义 + sh -n / py_compile / ast / YAML / Kconfig / 二进制 sha256 + 定版契约复核，**核验项不锁死**（R247 当时 524 项 0 失败；项数随每轮护栏增长，以 `tools/verify-full-repo.py` 实跑为准）（R234 当时是 62 文件 / 297 项，仅作历史记录）；`tools/test-ttyd-login.py` 67 项专验 TTYD 登录链。接线步与复核脚本均内联实跑。

### 🟣 R233：TTL 那个框框继续用紫色，里面显示真实 IP / 账号（历史段 · 口令显示现行口径见 R236 三态）

- **之前的紫色继续显示**：TTL 串口登录后 `/etc/banner` 打印紫色框（主题仓 `cascade.css` 的 `--uf-purple:#a371f7` → ANSI 256 色 141），`/etc/profile.d/10-ztjm-ttl-info.sh` 每次登录再打印同色「实机状态」小框，结束复位不污染后续输出。
- **框里都是真实值，不是假的**：
  - 管理地址 `http://172.10.10.241`、掩码 `255.255.252.0 (/22)`；WDS 主/AP `172.10.10.241`、WDS 客 `172.10.10.242`、附加别名 `172.10.10.254` —— 全部取自主题仓 `package/ztjm-role/files/etc/config/ztjm` 实读值；
  - 登录账号 `root` —— 出厂口令 `admin` 的来源仍是主题仓 `resources-5.4/login.htm` 与 6.18 仓出厂落地口径，但**静态框不再写任何口令字面值**（R236 已删，现行显示方式见下方三态）；
  - **⚠ 请及时修改登录密码**（历史：R233 当时框内常驻提示）：R236 起改由登录状态行按 `/etc/shadow` 三态判定 —— 仍是默认才提示且每次登录都提示，用户改完后不再提示。
- **不是写死假值**：静态框是「出厂基准」；登录后状态行**只读** `br-lan` 实际 IP（切 WDS 客会如实显示 `.242`）与 `/etc/shadow` 真实口令状态（空 → 「未设置（首次登录请设置）」；已改 → 「已设置（请用自设口令登录）」，**绝不拿 admin 冒充当前口令**）。不 `uci set`、不写 `/etc/config`、不写 shadow、不常驻，零配置写入口径不变。
- 自检：`tools/test-ttl-banner.py` **44 项**（R233 当时 31 项；紫色/框线/真实基准/IP 三态/口令三态/接线落位/零写入），接线步自动跑。

### 🔴 TTL 串口正常显示与救机操作（R232 · 照着做一遍就能看到完整日志）

**接线（VS010 特别注意电平）**
- VS010 板载 TTL 是 **1.8V**，3.3V USB-TTL 模块**必须加电平转换，禁止直连**（直连轻则乱码/无输出，重则伤板）；GND、TX、RX 三根线，**不接 VCC**。
- 串口参数 **115200 / 8N1 / 无流控**（内核 cmdline 实证 `console=ttyMSM0,115200n8`）；PuTTY / minicom / screen 打开并**开日志落盘**。
- **先开串口工具再上电**，否则 U-Boot 前几秒会丢；需要停 autoboot 时在 `Hit any key to stop autoboot` 敲任意键。

**进 web failsafe 刷机（卡死后就靠它）**
1. 上电后按住 WPS：**1 闪 = slot 1 / 2 闪 = slot 2 / 按住 3 = web failsafe**（你日志里 `wps button pressed` 那行）。
2. 出现 `Web failsafe UI started / URL: http://192.168.1.1/`、`Telnet server started on port 23` 即进入；电脑手动设 `192.168.1.x / 255.255.255.0`，网线插 Port4（你日志 `Port4 Up Speed :100M Full duplex`）。
3. 浏览器开 `http://192.168.1.1/` → firmware 页 → 选**本机型**的 `UBOOT.ubi` 上传 → 出现 `FIRMWARE UPGRADING / DO NOT POWER OFF DEVICE` 千万别断电 → 等 `{"status":"success","info":{"reboot":true}}` 与 `resetting ...`。
4. 刷机页的 `GET /firmware/layout` / `POST /upload` / `UBI install into rootfs: read back OK` 都应在日志里出现。

**日志判读清单（正常 vs 串包）**
- ✅ 正常： `Trying 'fdt@1' ... ARM OpenWrt cucc_vs010 device tree blob`（VS010）、`OF: fdt: Machine model: CUCC VS010`、cmdline 含 `ubi.block=0,1`、`block ubiblock0_1: created`、`VFS: Mounted root`。
- ❌ 异常：出现 `cmcc_rax3000q` / `Machine model: CMCC RAX3000Q` = 刷了错机型（R222 期串包）；停在 `Waiting for root device /dev/ubiblock0_1...` = DTB 缺 `ubi.block=0,1` 或镜像机型不对。
- R232 起三份 `.config` 关闭 `CONFIG_TARGET_PREINIT_SUPPRESS_STDERR` / `CONFIG_TARGET_INIT_SUPPRESS_STDERR`，**preinit / init 阶段输出也会正常显示在 TTL 上**（开收敛链报错不再被吞），排障信息完整。

### 🔴 R231：机型不能混刷 / 卡在 `Waiting for root device` 怎么救

R222 期的产物（#16/#17/#18 Release）**不能刷**：上游 R1 树没有 `cucc_vs010` / `cmcc_mr3000d-ci` 的 device 定义，`make defconfig` 把 `CONFIG_TARGET_PROFILE` 回落成 `cmcc_rax3000q`，三个 job 其实编出的是**同一个 RAX3000Q 镜像**，改名脚本按 matrix 贴成三套名字出货；且 RAX3000Q DTS 的 `bootargs-append` 缺 `ubi.block=0,1`，内核不会创建 `/dev/ubiblock0_1`。实机串口会显示 `Trying 'fdt@1' ... ARM OpenWrt cmcc_rax3000q device tree blob` / `OF: fdt: Machine model: CMCC RAX3000Q`，然后卡在 **`Waiting for root device /dev/ubiblock0_1...`**。

**救援**（U-Boot web failsafe 仍在，按住 WPS 3 闪进 `http://192.168.1.1/` 刷机页）：
1. 刷回已实证能起的旧线固件 `Nwrt-QSDK12.2-VS010-5.4NSS-WDS-UBNT-...-factory.ubi`（#7，DTB 为 `cucc_vs010`、cmdline 带 `ubi.block=0,1`），或
2. 覆盖 R231 补丁后重新 Run，刷**新 Release** 里本机型专属的 `UBOOT.ubi`（改名前会按镜像内的 `model` / FIT fdt description 断言机型，串包直接拒编）。
3. **机型必须严格对应**：VS010 只刷 `vs010+...`，RAX3000Q 只刷 `rax3000q+...`，MR3000D-CI 只刷 `mr3000d-ci+...`；别勾"保留配置"。

华为 `192.168.1.1` 登录页（中文/易维版/经典版）是原厂或旧线固件的页面，与本次卡死无关；内核卡在 root 挂载时设备不会响应 Web。

## 下载页面（一个 Release 全找齐 · 介绍页里直接点下载）

每次编译成功自动发一个 Release（`fw-5.4-<run_id>`），三处都能点下载直链：

| 页面 | 直链形态 |
|---|---|
| **Release 介绍页正文**（`release-body.md`） | 表格里 `[⬇ 下载](.../releases/download/<tag>/<文件>.ubi)` |
| **固件下载页.html**（离线 HTML 资产） | 每机型一张卡，`⬇ 下载 UBOOT / SYS` 按钮 |
| **Actions 汇总页**（Step Summary） | 表格里 `[⬇ 下载](直链)` |

只给**真实存在**的固件出直链，缺的如实标「本次未产出，不提供假链接」；由 `tools/make-download-page.py` 生成、`tools/test-download-page.py` 27 项自检。

## 编译

**Actions → 「5.4 干净版」→ Run workflow**（`device=all` 一次三机型 6 份；点名机型只出该机型 2 份）。13 步编译链 + 1 个汇总发布 job。CI 搜 `[ztjm] ✅ 主题安装包` / `[wire] ✅ 本仓按模式固化配置` / `[fullspeed] ✅ 满速/满格底线已锁` / `[led-dts] ✅ 编译产物 DTB 自带` / `R243 定版契约全过` / `[art] ✅` / `[page] ✅`。

## 现行口径（R243 · 以配置清单为准）

### 编译与产物

| 项 | 口径 |
|---|---|
| 启动链（R231） | 编译期向编译树 `image/Makefile` 幂等注入本仓两机型 device 定义 → `make defconfig` 后钉死 `CONFIG_TARGET_PROFILE` → 本仓 DTS 归一 `bootargs-append` 带 `ubi.block=0,1` → 出货前按镜像内容断言机型（串包拒编） |
| 固件仓职责 | 精简 `.config` + 编译期关 IPv6 + 13 满速件硬链 + 本仓**三机型专属 DTS/BDF**（按 `matrix.device` 注入不同 BDF，上游缺/改址本仓兜底） + 按模式拉主题仓对应主题包（R227/R230 对齐主题仓 R346/R347 历史口径；现行 Release 走 /releases/latest，见文末 R247 消歧节：ipk 双容器（ar / 24.10 gzip-tar）+ 通用 ar + 按魔数自适应解包 + R336 格式/sha 契约强校验；**拉包后不改包内任何配置**） |
| 主题与配置 | 只拉 1 个 `ztjm-suite` 安装包解包进 `files/`；主题按模式拉对应主题包；**IP/掩码、NTP、24h、SSID、DHCP、角色全部由本仓编译期固化** |
| 产物命名 | `<机型>+5.4+24.10+<批次>+<大小标识>-UBOOT.ubi / -SYS.ubi`；机型在内核前；版本段 = **系统版本 24.10 + 构建批次 `YYYYMMDD-HHMM`**（**不是主题包版本，也不是固定定版号**）；大小标识 = UBOOT 实际大小换算 MB（SYS 共用同一 TAG） |
| 交付包命名 | `VS010-5.4+R222-*.zip` 是**仓库文件**，不是固件产物，不受上面规则约束 |

具体例子：`rax3000q+5.4+24.10+20261224-2130+16.0MB-UBOOT.ubi` / `rax3000q+5.4+24.10+20261224-2130+16.0MB-SYS.ubi`（另两机型把 `rax3000q` 换成 `vs010` / `mr3000d-ci`）。同一 run 的三机型批次完全相同，由 meta job 一次生成。

### 🔴 刷机后实际 IP 与配置（务必先看）

**编译出来的固件，刷机后的实际管理 IP 不是固件仓写死的，而是主题仓库安装包 `/etc/config/ztjm` 里的值。**
（历史归档·R405 前单包链）首次开机由主题包 `30_ztjm-role` 写出厂基线、`S96ztjm-role` 回灌 uci。**现行 R410**：配置由固件仓 `config/mode/<模式>` 编译期固化，开机即是该模式真值；在系统后台改完保存写 `/etc/ztjm/user-config`，开机不回灌、不 force 回滚。

出厂管理地址按**实际管理地址落地链**生效（现行 R410，编译期按模式固化）：AP 默认 `172.10.10.241`（上级有 DHCP 服务端自动取址、无 DHCP 回落 .241），WDS 主 `.241`、WDS 客 `.242` 静态，掩码 `255.255.252.0`、附加管理别名 `.254`；R383 前为回落/固化态、**不是无条件出厂静态 IP**（历史归档，见文末 R263-3）；现行验收只认文末 R410 节。NTP **客户端模式**、服务端 `172.10.10.254`（R335 回正后现行沿用）、24 小时制；**本机不发 DHCP**。

**各模式包刷机后，SSID（R384：`AP_WIFI` / `WDS-Z`）、密码、加密（`psk2+ccmp`）、2.4G 开关、WDS、IP（仅 WDS 客）、主机名（`AP`/`WDS-Z`/`WDS-K`）、DHCP Snooping 会变更；本机 DHCP 服务端三模式全部关闭、不随模式变**：

| 模式 | 管理 IP | 5G SSID / 密码 | 2.4G | 本机 DHCP 服务端 |
|---|---|---|---|---|
| WDS 主 `master` | `172.10.10.241` | `WDS-Z` / `WDS123456` | 关（仅 5G） | 关 |
| WDS 客 `client` | `172.10.10.242` | `WDS-Z` / `WDS123456`（连主端） | 关（仅 5G） | 关 |
| AP `ap` | `172.10.10.241` | `AP_WIFI` / `12345678` | 开（双频同名同密码） | 关 |

逐项真值、"哪个键管哪一项"、变更/不变更清单见 **[`配置与模式清单.md`](配置与模式清单.md)** §三/§四；下载页与 Release 正文同样列出该表，刷前请对照。

### 首页介绍与清单

README、`RELEASE_NOTES.md`、`配置与模式清单.md`、`变更日志.md` 为**四份固定文档**（已合并删减，根目录 md 恰好 4 份）；覆盖脚本、日志合并、引用同步一律不替换、不改写、不删除。

## 文档（只有这 4 份，防歧义）

| 文件 | 用途 |
|---|---|
| `README.md` | 仓库页面：这是什么、刷机必读、下载页、现行口径、命名、编译 |
| `RELEASE_NOTES.md` | 下载页面说明模板：实际 IP、模式变更、命名、边界 |
| `配置与模式清单.md` | **唯一权威清单**：防歧义口径表、出厂共同配置、三模式矩阵、生效链路、现行内核口径演进 |
| `变更日志.md` | R214~R222 合并精简史，只留定版口径与关键决策 |

满速硬链（R228/R229）按机型分内存档（3000D-CI=512M 档 DTS `0x3b00000` 分支 + 本仓注入的专属 BDF 实物 / 另两机型=`CONFIG_ATH11K_MEM_PROFILE_256M=y` 符号）；上游树无定义的 `ipq-wifi` 包符号被 `make defconfig` 丢弃属预期、只软诊断不判红，12 项公共满速件全机型强校验不放水；接线步跑 `tools/test-fetch-unpack.py`（37 项拉包/解包自检）与复核脚本 `tools/check-theme-r322-align.sh`：固件仓又写配置、拉包后又归一、BDF/DTS 掉档或机型共用回归、S96 链断、页面/命名/直链口径漂移，任一即判红。

## 如实边界

- 主题仓 R335 已把 NTP 服务端回正 `.254`（现行口径）；5G/2.4G 出厂基线 `HE160/HE40`，由主题包按内核矩阵与本机 radio 真值在 5.4 QSDK 归一 `HT160/HT40`（R334）——**固件仓不归一、不代改包内配置**，随最新 Release 自动拉到。
- 主题包 boot 首次 `wifi reload` 与满格 BDF/Q6 panic 风险、LED 黄闪恢复、升级后 LED 重绑 —— 入口全在主题仓；当前开机纯绿不闪。
- 主题仓 R347 的接线补丁落在 `nwrt/scripts/ci/ztjm-install-suite.sh`，与主题仓 5.4 主件逐字节一致；**该目录是留档层，workflow 13 步零引用**，干净版唯一解包器仍是 `tools/fetch-ztjm-clean.sh`。主题仓 R347 明确「5.4 仓无需改」。
- **R239 修 #20 出包时零 factory 产物**（device 注入位置移到 BuildImage 之前 / GNU make 实证 / 18+9 项核验）；
- **R238 编译条目自动清理 + #19 接线步失败修复**（6.18 同款 meta job / 自带 R1 桩 / 17+154 项核验）；
- **R237 固件包含系统版本 24.10 + 定版号 R237、首页写明内核 5.4.164 / QSDK 11.5.0.5**（61 项逐行核验）；
- **R236 口令三态（改完不显示密码）+ 满速满格逐行核验**（TTL 44/0、TTYD 67/0、满速 78/0）；
- **R235 实证三机型各自专用 DTS/BDF**（154 项逐行核验 0 失败，板级链路三轮未变）；
- **R234 保 TTYD 正常登录/使用/显示/零报错**（编译期固化 root=admin 真值 shadow）+ 全仓逐行核验 297/0；
- **R233 给 TTL 框补紫色与真实值**（IP/账号/出厂口令/改密提示，动态行读实机真实状态，不瞎编）；
- **R232 加了 TTL 串口完整显示与救机操作章节**（关 preinit/init stderr 抑制、115200 8N1、1.8V 电平转换、WPS 3 闪 web failsafe 操作）；编译页面清理见 `tools/cleanup-actions-runs.sh`（默认 dry-run，保留最新 5 条）。
- **R231 改了 workflow 第 8 步 run 块 4 行**（注入 device 定义 + 钉死 profile），13 步结构不变；R222 期产物全部作废，必须重编。
- 线上真包 CDN 在沙盒 403；长稳浸泡、运行期流畅度与 NSS 对 WDS 4addr 降速未验证。
- **R244 补主题包测速能力**：三份 `.config` 各加 `CONFIG_PACKAGE_iperf3=y`（唯一新增编译包，`=y` 237→238），`KEEP` 加 `iperf3` 防精简误砍；主题包 R300 测速 `command -v iperf3` + `iperf3 -c <对端> -t 3 -P 1 -J`，对端需 `iperf3 -s`，测的是桥接链路不是外网宽带。只改日志与配置清单口径，编译链 13 步、满速件/BDF/DTS/产物名/下载页一字未动。
- **R245 修 TTL 实证的 preinit 死机链**：内核/DTB/`ubi.block` 全正常，卡在 `init: - preinit -` 后 `/bin/board_detect: .: line 13: can't open '/lib/rt3000/mac.sh'` —— 旧净化把 `etc/board.d/02_macaddr` 留 KEEP 却删了 `lib/rt3000/` 整组（净化半套）。现把 `02_macaddr` 移出 KEEP、`platform.sh` 孤儿引用条件化、加孤儿守卫硬断言与 `tools/test-preinit-chain.py` 防回归桩（负例复现 line 13 报错）；编译链 13 步、三份 `.config`、DTS/BDF、满速件、产物名、下载页、主题包口径一字未动。
- **R245 修订（完整 TTL 日志复核）**：纠正上条把「日志截断处」误判为卡死点 —— 系统实际已起（`procd: - init -` → shell 可输入）。真因收敛：`ath11k` 5.4 按小写 `qcn6122/hw1.0` 找 BDF、本仓只注入大写 `QCN6122/`，故 `qmi failed to fetch bdf` 无 WiFi；现同真值双落位 + 强等护栏。`br-lan 192.168.1.1/24` 只桥 eth0（NO-CARRIER）、eth1 有载波无 IP，换网口并用 `logread | grep -i ztjm` 查收敛链；红灯待 `cat /sys/class/leds/*/brightness` 实机读。

## 历轮记录索引（历史归档 · 默认折叠）

<details>
<summary>📚 展开历轮章节目录（全部为历史归档，非现行口径）</summary>

> 全文见 [`归档/历轮完整记录.md`](归档/历轮完整记录.md)（四本文档曾逐字重复，现已合并为一份）。
> 以下目录行仅作历史标记与检索用，**不代表现行口径**；现行真值以本文件「现行唯一口径」段为准。

- 历史归档 · 六、主题仓口径演进（R221 补齐项已由主题仓自行收敛，固件仓定版不动）
- 历史归档 · R222 核验记录（合并删减防歧义，实跑留痕）
- 历史归档 · R222-2 核验记录（页面/下载页对齐 6.18 仓）
- 历史归档 · 一之二、产物命名口径（历史段 · R222 期形态；现行以 §十五与 README 现行口径为准）
- 历史归档 · R223 核验记录（编译失败修复 + 现行口径同步）
- 历史归档 · R224 核验记录（板级资产只认本仓）
- 历史归档 · R225 核验记录（机型专属文件找回与编译分档）
- 历史归档 · R226 核验记录（#12 编译失败修复 · 只改拉包解包器）
- 历史归档 · R227 核验记录（#13 编译失败修复 · 对齐主题仓 R346 的 24.10 opkg ipk 真口径）
- 历史归档 · R228 核验记录（#14 编译失败修复 · 机型内存档分口径）
- 历史归档 · R229 核验记录（上游 ipq-wifi 包符号误判修复 · 512M 档实物锚点）
- 历史归档 · R230 核验记录（主题仓 R347 / v1.0.38 接线补丁）
- 历史归档 · R231 修复记录（#18 刷机卡死 · 编译产物机型串包）
- 历史归档 · 九、R231 启动链口径（修 #18 刷机卡死，固件仓编译期职责）
- 历史归档 · 🔴 R231：R222 期产物作废，机型不能混刷
- 历史归档 · R232 记录（TTL 显示 + 编译页面清理）
- 历史归档 · 十、R232 TTL 串口显示与编译页面清理口径
- 历史归档 · 🔴 TTL 串口正常显示与救机操作（R232）
- 历史归档 · R233 记录（TTL 紫色框 · 全部真实值）
- 历史归档 · 十一、R233 TTL 紫色框（真实值显示）口径（历史段 · 口令显示现行口径见 §十四 R236 三态）
- 历史归档 · 🟣 R233：TTL 紫色框显示真实 IP / 账号（历史段 · 口令显示现行口径见 R236 三态）
- 历史归档 · R234 记录（TTYD 终端 + 全仓逐行核验）
- 历史归档 · 十二、R234 TTYD 登录链与全仓逐行核验口径
- 历史归档 · 🔵 R234：TTYD 正常登录 + 全仓逐行核验（不卡机 / 不死机）
- 历史归档 · R235 记录（用户质疑"别弄完又错了 / 越修越坏"）
- 历史归档 · 十三、R235 机型专用性逐行核验（DTS / BDF / 清单 / config）
- 历史归档 · 🟢 R235：机型专用性逐行实证（防越修越坏）
- 历史归档 · R236 记录（口令显示三态 + 无线满格/速率满/有线满速）
- 历史归档 · 十四、R236 口令显示三态与满速满格逐行核验
- 历史归档 · 🟣 R236：口令显示三态 + 无线满格/无线速率满/有线满速 逐行核验
- 历史归档 · R237 记录（固件包要含版本号、首页要写系统版本与内核）
- 历史归档 · 十五、R237 系统版本 / 内核 / 固件包命名口径
- 历史归档 · 🔵 R237：系统版本 / 内核 / 包名
- 历史归档 · R238 记录（核验 6.18 清理方式 + 修 #19 编译失败）
- 历史归档 · 十六、R238 编译条目自动清理 / #19 接线步修复
- 历史归档 · 🟣 R238：编译条目自动清理 + #19 接线步失败修复
- 历史归档 · R239 记录（修 #20 出包阶段失败）
- 历史归档 · 十七、R239 机型实例化位置（修 #20 出包失败）
- 历史归档 · 🔴 R239：修 #20 出包时零 factory 产物
- 历史归档 · R240 记录（全仓逐行逐句一致性核验）
- 历史归档 · 十八、R240 全仓表述一致性核验（防歧义 / 防白屏 / 防死机）
- 历史归档 · 🟢 R240：全仓表述一致性核验（防歧义 / 防白屏 / 防死机）
- 历史归档 · R241 记录（刷机后无法开机 · 全仓逐行核验）
- 历史归档 · 十九、R241 刷机启动契约核验（防刷后无法开机）
- 历史归档 · 🔵 R241：刷机后无法开机 · 全仓逐行核验与启动契约加固
- 历史归档 · R242 记录（按 6.18 仓 R213 同思路核验）
- 历史归档 · 二十、R242 实际管理地址落地链（不是无条件 172.10.10.241）
- 历史归档 · 🔵 R242：刷入语义 / 出厂管理地址落地链核验与修复（按 6.18 仓 R213 同思路）
- 历史归档 · 二十之补充 · R243 仓库形态无关契约（修 #23）
- 历史归档 · 现行口径（R243 · 以配置清单为准）
- 历史归档 · 🔵 R243：修 #23「只要清空仓库就会编译失败」（形态无关核验）
- 历史归档 · 二十一 · R244 测速能力（iperf3，编译期唯一新增包）
- 历史归档 · 🔵 R244：主题包测速能力补齐（iperf3）
- 历史归档 · 🔵 R244：补齐主题包测速能力（iperf3 编译包）
- 历史归档 · 二十二 · R245 preinit 启动链（修「刷机后红灯 / 无 WiFi / IP 不通 / 不开机」）
- 历史归档 · 🔵 R245 修订：QCN6122 小写 BDF 路径（无 WiFi 的确证根因）
- 历史归档 · 🔵 R245 修订：完整 TTL 日志复核后的真因收敛（本轮）
- 历史归档 · 🔵 R245：修 TTL 实证的「卡在 preinit / 红灯 / 无 WiFi / IP 不通」
- 历史归档 · 🔵 R245：修刷机后红灯 / 无 WiFi / IP 不通（preinit 死机链）
- 历史归档 · 二十三 · R246 修复前先核验基线（先核验、再动手）
- 历史归档 · 修复前先核验基线（R246 · 先核验、再动手）
- 历史归档 · 🔵 R246 记录（修复前先核验历史实证基线）
- 历史归档 · 🔵 R246：修复前先核验基线（先核验、再动手，防反复试错）
- 历史归档 · R247 · 主题仓现行口径与本轮修复（2026-12-24）
- 历史归档 · 🔵 R252：固件版本号换成"生成的年月日几点"（构建批次命名）
- 历史归档 · 🔵 R253：LuCI 后台 `No valid theme found` 500 + 开机红灯归属
- 历史归档 · 🔵 R254：修「刷固件后开机红灯」回归（上电默认态归一）
- 历史归档 · 🔵 R255：修「上电绿灯、运行起来后变红灯」（恒 0.1）
- 历史归档 · 🔵 R256 借鉴 6.18 仓运行逻辑：开机收敛链三触发点 + 编译期逐项回读
- 历史归档 · 🔵 R258：LED 恒绿契约唯一归属（主题仓不再管 LED，LED 全部由本仓解决）
- 历史归档 · 🔵 R259 · LED 物理灯色映射回正（实机 brightness 实验；LED 全部由本仓解决）
- 历史归档 · 🔵 R260 · 系统时间 = 编译当天（北京 YYYYMMDD-HHMM，精确到分）+ 登录回环归属
- 历史归档 · 🔵 R261：所有网口都是 LAN 口 + 卸载防火墙/DNS + 关闭 DHCP（用户拍板口径）
- 历史归档 · 🔵 R262：根本不拉取 PPP/VPN + 文件传输插件 + 三机型全 LAN（用户拍板口径）
- 历史归档 · 🔵 R263 · 当时口径（主题仓 v1.0.54 / R384 对齐；历史归档，现行验收只认文末 R410 节）
- 历史归档 · 🔴 R265 · 编译失败修复：ECM 编译期依赖被 R261 精简掉（run34 三机型同挂 step11）
- 历史归档 · 🔴 R266 · 「要保证满速」落地：依赖闭包动态反查 + 零放水验收
- 历史归档 · 🔴 R267 · 修 run #35 三机型 `package/install` 静默失败（编译期依赖闭包回正 + V=s 诊断）
- 历史归档 · 🔴 R268 · 三仓核验：6.18 缺件形态与 5.4 完整性补强（刷机即有界面/主题/配置/后台）
- 历史归档 · 🔴 R269 · 镜像内验收收口：为什么「拉包→编进固件」编译绿、刷机却什么都没有
- 历史归档 · 🔴 R270 · 文件传输空声明根治 + 编译期硬校验接入 + 时间归属钉死
- 历史归档 · 🔴 R271 · 两仓复核收口：R270 上传实证 + 主题仓 R393/R394 提前兼容 + 运行期开销真值
- 历史归档 · 🔴 R272 · 测速链编译期闭环 + 主题嵌入成功实证收口
- 历史归档 · 🔴 R273 · WDS 主/客点测速用法 + 三仓互相核验（只修本仓，另两仓给意见）
- 历史归档 · 🔴 R274 · run38 step8 判红收口：本仓护栏口径修复（主题仓零责任）
- 历史归档 · 🔴 现行唯一口径 · R405 分模式三包（合并口径）
- 历史归档 · 🟢 R406 · 六段式命名采纳（唯一现行命名）
- 历史归档 · 🟣 R407 · 主题仓 v1.0.62 线上真清单对接（现行拉包口径）
- 历史归档 · 🟢 R408 · 编译期永远拉权威最新主题包 + 无线 AX-only 硬约束（现行）
- 历史归档 · 🔵 R409 · #40 编译失败根修：S96 接线链退役，接线步改回读编译期配置真值
- 历史归档 · 🟢 R410 · 唯一现行口径（全仓消歧 + 编译失败风险点一次性清干净）
- 历史归档 · 🟢 R411 · 本次编译失败根修（上游原生 rax3000q 归一 · 现行唯一口径仍为 R410）
- 历史归档 · 🟢 R412 · 两包语义 / 三机型全出 / 输入链的自动判红闸
- 历史归档 · 🔴 R413 · uhttpd 未认证 root RCE（GHSA-788h-w5m4-j5xv）安全 backport
- 历史归档 · 🟢 R414 · 出厂默认值 ≠ 只读锁（所有配置可改可保存）
- 历史归档 · 🟢 R415 · 界面遥测真值链（AP 页 / WDS 网桥页 / 系统后台 13 段数据可读）
- 历史归档 · 🟢 R415 命名补记 · 交付包恢复「+大小标识」（补丁包 / 全包）
- 历史归档 · 🟢 R416 · 测速软件 / 文件传输插件 / 两端点测速（能力全由固件仓编译期固化）
- 历史归档 · 🟢 R417 · #43 编译失败根修（主题仓发版瞬间资产缓存串档自愈）
- 历史归档 · 🟢 R418 · 时区消歧（CST-8 = UTC+8）与 24 小时制编译期固化
- 历史归档 · 🟢 R419 · 浏览器时间同步：能同步、不能关掉、同步后不回弹
- 历史归档 · 🟢 R420 · #44 编译失败根修（git 素材 644 ≠ 装配树不可执行）
- 历史归档 · 🟢 R421 · 系统后台页签点不动 / 后台卡：归属判定与本仓防回归护栏
- 历史归档 · 🟢 R422 · 无线开机拉起由固件仓固化（修「probe 全成功但 VAP 全 DOWN」）
- 历史归档 · 🟢 R423 · 5.4.213 三模式备份全量对照（无线启动 / 工作方式 / 界面正常）
- 历史归档 · 🟢 R424 · 卡顿归因与精简优化（备份丝滑 / 编译固件慢）
- 历史归档 · 🟢 R425 · 无线流量闪绿灯（参考 5.4.213 备份 LED 设置）
- 历史归档 · 🟢 R426 · 现行口径：无线流量闪黄灯（红绿同亮）
- 历史归档 · 🟢 R427 · 接线步页签护栏判据归位（能力级，不锁主题包实现细节）
- 历史归档 · 🟢 R428 · 全仓逐行逐句核验与跨仓锁死点一次性收口
- 历史归档 · 🟢 R429 · 上游更新核验：不用跟、不升 PIN，锚点口径固化
- 历史归档 · 🟢 R430 · 主题仓 v1.0.69 最新包对接核验与能力面补齐
- 历史归档 · 🟢 R431 · run #48 `exit 128` 根因与 B04 自愈修复（一次性根修）
- 历史归档 · 🟢 R432 · 出厂登录口径消歧（root 是账号、admin 是密码）
- 历史归档 · 🟢 R433 · 现行速览（登录 500 与无线 DOWN 一并根修）
- 历史归档 · 🟢 R434 · 6.18 同型症状一次性核验与后台会话链根修
- 历史归档 · 🟢 R435 · 编译链精简：编译的逻辑就该这么简单
- 历史归档 · 🟢 R436 · 开机绿灯不动、两 SSID 不动，只根修「关联的无线名称」与「后台点什么都没反应」
- 历史归档 · 🟢 R439 无线开机反复重建根修（AP 双频 / WDS 只 5G 一并修复）
- 历史归档 · 🟢 R440 固定信道修「搜不到信号」+ 低内存稳态
- 历史归档 · 🟢 R441 主题仓 R437 版适配（后台入口语义化）
- 历史归档 · 一、防歧义口径表（先看这个）
- 历史归档 · 七、别人单独用主题安装包的验收口径
- 历史归档 · 三、三模式矩阵（界面三按钮 = 引擎 `master / client / ap`）
- 历史归档 · 下载页面（一个 Release 全找齐 · 介绍页里直接点下载）
- 历史归档 · 下载页面：介绍页里直接点下载
- 历史归档 · 二、出厂共同配置（三模式都一样，来自主题包安装文件）
- 历史归档 · 五、刷机后配置生效链路（防"落 192.168.1.1 登录页"）
- 历史归档 · 八、证据与边界（如实）
- 历史归档 · 刷机后实际配置（重要）
- 历史归档 · 四、模式切换会动什么 / 不会动什么
- 历史归档 · 如实边界
- 历史归档 · 文档（只有这 4 份，防歧义）
- 历史归档 · 核验与边界
- 历史归档 · 模式选择后会发生什么（必读）
- 历史归档 · 编译
- 历史归档 · 编译出来的系统版本 / 内核（先看这里）
- 历史归档 · 这个仓库是什么
- 历史归档 · 配置能改、能保存
- 历史归档 · 🔴 刷机前必读
- 历史归档 · 🟢 最近两次更新

</details>

## 🟢 R410（历史归档 · 现行口径以上文「现行唯一口径」段为准）

## 🟢 R433（历史归档 · 现行速览以文首为准）

> 上面两行只作历史锚点检索用；历轮章节全文已合并去重到 `归档/历轮完整记录.md`，不占现行版面。

## 最近两次更新（现行）

> 唯一数据源 `交付/更新速览.md`；完整历轮章节合并去重在 `归档/历轮完整记录.md`，本页不再堆日志。

**本次（R444 · 2027-01-02）**：核验内存/CPU 占用归因；三模式固化 `ztjm.global.poll_interval=10`，取数频率 5s→10s、CPU 峰值减半；满速件/zram/sysctl/包集与编译链全不动。
**上一次（R443 · 2027-01-02）**：四本文档重复的历轮章节合并成一份归档；配置归属、件数、版本、后台入口口径消歧；去宣传话术，如实标注未实测项。
