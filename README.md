# 5.4 干净版 · 三机型 × 三模式固件编译仓（MODE3）

> 本仓只出**精简固件**；刷机后的实际 IP、掩码、NTP、SSID、密码、DHCP、模式配置，**全部由本仓编译期按模式固化**。配置在本仓 config/mode/ 按模式改，编译期自动固化，刷机即定型。
> 🟢 **现行速览（R433）**：现行速览：管理 172.10.10.241/22（客 .242）· 登录 root / admin（admin 是密码）· 无线 mac80211 AX，5G HE160 · UBOOT 首次刷、SYS 升级，首次刷别勾保留配置。 历轮条目均为历史归档，冲突以本行为准。
> 命名 `<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>`（R406 六段式，采纳 6.18 仓同款口径），**时间 = 北京时间 `YYYYMMDDHHmm` 精确到分、9 套共用**；与 6.18 仓 `<机型>-6.18-<AP|W-Z|W-K>-6.18.64-<时间>-*` 区分；不带大小标识。旧 `+5.4+24.10+<大小标识>` 与定版号 R237 属历史归档。

## 🟢 最近两次更新

**本次（R441 · 2027-01-02）**：核验主题仓 v1.0.72（R437）更新——模式包不再装独立 `admin.htm`；修本仓拉包解包与回读的旧硬断言，后台入口改语义判据，避免下次编译九个 job 全挂。
**上一次（R440 · 2027-01-02）**：修复手机/笔记本搜不到无线信号——旧 `channel auto` 换栈后变成 hostapd ACS，vdev 起了却不发 beacon；三模式固定信道 6/36；新增 3 项编译期静态内核参数压内存占用。

> 完整更新历史单独放 `完整更新历史.md` 随 Release 包发布、每次更新；本页与下载页不再堆历轮日志。数据源 `交付/更新速览.md`。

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
- **没有 7×24 长稳实机数据**，不编造结论；真实 `make`、实机刷机、界面丝滑、NSS 对 WDS 4addr 降速未验证。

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
- 边界如实：离线逐行核验，未跑真实 1 小时 `make`、未实机刷机复测信号/速率；长稳、界面丝滑、NSS 对 WDS 4addr 降速、3000D-CI 实机表现仍未验证。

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
- 线上真包 CDN 在沙盒 403；长稳浸泡、界面丝滑、NSS 对 WDS 4addr 降速未验证。
- **R244 补主题包测速能力**：三份 `.config` 各加 `CONFIG_PACKAGE_iperf3=y`（唯一新增编译包，`=y` 237→238），`KEEP` 加 `iperf3` 防精简误砍；主题包 R300 测速 `command -v iperf3` + `iperf3 -c <对端> -t 3 -P 1 -J`，对端需 `iperf3 -s`，测的是桥接链路不是外网宽带。只改日志与配置清单口径，编译链 13 步、满速件/BDF/DTS/产物名/下载页一字未动。
- **R245 修 TTL 实证的 preinit 死机链**：内核/DTB/`ubi.block` 全正常，卡在 `init: - preinit -` 后 `/bin/board_detect: .: line 13: can't open '/lib/rt3000/mac.sh'` —— 旧净化把 `etc/board.d/02_macaddr` 留 KEEP 却删了 `lib/rt3000/` 整组（净化半套）。现把 `02_macaddr` 移出 KEEP、`platform.sh` 孤儿引用条件化、加孤儿守卫硬断言与 `tools/test-preinit-chain.py` 防回归桩（负例复现 line 13 报错）；编译链 13 步、三份 `.config`、DTS/BDF、满速件、产物名、下载页、主题包口径一字未动。
- **R245 修订（完整 TTL 日志复核）**：纠正上条把「日志截断处」误判为卡死点 —— 系统实际已起（`procd: - init -` → shell 可输入）。真因收敛：`ath11k` 5.4 按小写 `qcn6122/hw1.0` 找 BDF、本仓只注入大写 `QCN6122/`，故 `qmi failed to fetch bdf` 无 WiFi；现同真值双落位 + 强等护栏。`br-lan 192.168.1.1/24` 只桥 eth0（NO-CARRIER）、eth1 有载波无 IP，换网口并用 `logread | grep -i ztjm` 查收敛链；红灯待 `cat /sys/class/leds/*/brightness` 实机读。

## 修复前先核验基线（R246 · 先核验、再动手）

- **历史实证基线（你记得的那版）**：`变更日志.md` 的 **R215**（满速/满格底线硬链：满格 BDF 逐字节注入 + 13 个满速编译件，掉档拒编、不回退 stable）、**R216**（开机绿灯 + 黄闪固化进编译期 DTS，真源取本仓 `assets/dts`，只归一 LED 行）、**R217**（删 `br-lan` 回退，改为只等无线 VAP 注册，开机纯绿不闪）；`assets/boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用/` 的 README 与两份 `.meta`（实机日志 ①：`size=131156` / `sha=d5e813cd…` / variant 空 / **2.4G 信号满格** / 两个 phy 注册 / 两次 `qmi caldata downloaded`；日志 ⑤：缺 QCN6122 BDF 时 5G 靠 `caldata_1.bin`/ART 也能起）；`assets/dts/ipq5000-vs010.dts` 头部第 23 次（按实机 `vs010.dtb` 反编译 311 节点 + `VS010文件.txt` 实机 SSH 日志修正 GPIO：mesh GPIO33 / pwr GPIO31 / 唯一 wps GPIO34，恩山互刷变砖案例正是复位键 GPIO 不一致）；`assets/dl/README.md` 的完整串口实证（`nss core 0 booted successfully`、`ECM init complete`、**有线 NSS/ECM 加速早已在跑**）。
- 🔴 **如实边界**：历史实证覆盖的是「开机绿灯 + 有线满速 + 2.4G 满格」；`assets/dl/README.md` 自己写明无线 NSS 模块虽编入加载，但当时 ath11k 因 Q6 解析 BDF 崩溃（`phyrf_bdf.c:6245` → `WMI ready -110`）没起来，换通用 BDF 后仍「待实机刷入验证」——**5G 无线满速 / 无线 NSS 加速生效 / 长稳，历史上没有实机结论**，不冒充。
- **现行仓库与基线逐字节对齐**：6 份机型专属 BDF（VS010/3000Q = `d5e813cd…`/`b6cbcddc…`，3000D-CI = `76194d62…`/`56ef3da4…` 且禁止共用）、3 份互异 DTS（绿 on / 红 off、`led-boot`/`led-running` 指绿）、13 满速件三份 `.config` 全 `=y` —— **满格/满速/绿灯的料一个字节没丢**。
- **推倒后 5 项已知差异（别当 bug 修回去）**：① `99_vs010-minimal` 运行期 uci-defaults 已推倒，配置 100% 由固件仓 `config/mode/<模式>` 编译期固化（R409 起 S96 收敛链已退役）；② `stage-local-devices.py` 注入 device 定义 + `pin-target-profile.py` 钉死 profile；③ DTS bootargs 加 `root=/dev/ubiblock0_1` / `ubi.block=0,1` / `panic=0`；④ BDF 需大写 `QCN6122/` 与小写 `qcn6122/` 双落位（5.4 ath11k 按小写查找）；⑤ 主题包 ipk 为 24.10 gzip-tar 双容器（历史基线登记时 v1.0.38；现行 Release 走 /releases/latest，见 R247 口径消歧节）。
- **修复前必跑**：`python3 tools/test-history-baseline.py`（`RESULT: PASS` 才可动手）→ `sh tools/check-theme-r322-align.sh`（复核 D25 内联实跑）→ `python3 tools/verify-full-repo.py --report`（全仓逐行核验，**26 个自检桩**）。该桩已接进接线步与全仓核验，谁把基线漂移或把推倒口径改回去当场判红。

**本轮不变量**：`build.yml` 13 步、三份 `.config`、6 份专属 BDF、3 份 DTS/绿灯归一、13 满速件、IPv6 关、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名 `+5.4+24.10+R237+`、下载页 18 直链、主题包口径 —— 一字未动；只加护栏与文档口径。


## R247 · 主题仓现行口径与本轮修复（2026-12-24）

- **R247 当时真值（历史归档）**：`AP-WDS-ZTJM` HEAD `401b95e`、当时 Release **v1.0.49**、当时口径 **R373**（v1.0.47 / R370 亦属历史归档）；**v1.0.54 / R384 为历史时点锚点，现行口径见文末 R410 节**；R368~R370 修首刷 LAN 基线自检、S96 三触发点、STP 角色自适应；R371~R373 补入口页自愈、双仓核验与鉴权/射频/LAN 检查。本仓 `tools/fetch-ztjm-clean.sh` 走 API/atom 权威 tag + 清单交叉校验拉最新（R249），**重编即生效**。
- 文中历轮 `v1.0.38` / `R347` 等条目均为**历史归档与离线桩形态**（`test-fetch-unpack.py` 的 `v1.0.38` 用于复现 24.10 gzip-tar ipk 容器，与版本号无关），不再作为现行版本声明。
- **本轮修复（A1 / A3 / A4）**：接线②根入口页改为纯跳 `/cgi-bin/ztjm-entry`（对齐主题仓 R338 / R363 / R368 分流契约，不覆盖主题包界面、不写 uci）；拉包最小断言 8 → 11 项，补 `www/cgi-bin/ztjm-entry`、`etc/uci-defaults/34_ztjm-entry-guard`、`etc/hotplug.d/iface/99-ztjm-lan-fallback`，解包执行位白名单补 `etc/hotplug.d/`；复核新增 D26 段护栏，离线桩同步 11 项形态。
- **不变量**：13 步 build、三份 `.config`（238 个 `=y` 含 R244 iperf3）、6 份专属 BDF、3 份 DTS / 绿灯、13 满速件、IPv6 关、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名 `+5.4+24.10+R237+`、下载页 18 直链。
- **A2 未纳入本补丁**：`br-lan` 只桥 `eth0` 的编译期网口映射错配，须先核 DTS 位图 / 老 5.4 快照 / 实机 carrier 真源再修，不凭 3000Q 档猜端口；主题仓 R370 的 STP 角色自适应替代不了板级网口映射。


### 口径消歧（R247 修订 · 现行 vs 历史归档，验收只认本小节）

| 项 | 现行真值（唯一验收口径） | 历史归档（不作现行） |
|---|---|---|
| 主题仓版本 / 口径 | Release **v1.0.47** / **R370**（HEAD `503089a`）；走 `/releases/latest` 自动拉，不锁死旧版 | `v1.0.38` / `R347` 等历轮条目；`test-fetch-unpack.py` 的 `TAG='v1.0.38'` 仅为复现 24.10 gzip-tar ipk 容器的离线桩形态 |
| 构建批次（版本段） | **`YYYYMMDD-HHMM`**（北京时间 年月日-时分，每次编译不同） | 旧定版号 R237 / R222 等固定版本段（历史归档） |
| 全仓核验 | **78 核心文件 / 26 自检桩 / 核验项不锁死**（R247 当时 524 项 0 失败、复核 369 OK；项数随每轮护栏增长，以实跑为准） | 71 文件 / 16 桩 / 508 项、62 文件 / 297 项等当时实测 |
| 关键件断言 | **11 项**（R247 补根入口分流链三件） | 8 项 |
| NTP 服务端 | **`172.10.10.254`**（`ntp_mode=client`、`enable_server=0`），**用户 2026-12-24 拍板结案不改** | 「NTP 目标 .241」等 R222 期一次性补齐清单；主题仓 R333 曾误改 `.241`，R335 已回正 |

**三个地址不混**：管理地址 `.241`（WDS 主 / AP；WDS 客 `.242`）、附加管理别名 `.254`（`extra_ip`，不抢主 IP）、NTP 服务端 `.254`（`ntp` / `ntp_client`）——后两者数值相同但语义独立。主题仓 6.18 实机意见单 P1-⑩ 曾建议把 NTP 由 `.254` 改 `.241`，主题仓 R370 与用户均已明确**结案不改**；主题仓两接线主件硬断言 `option ntp '172.10.10.254'`，改则门禁判红。本仓**编译期按模式固化配置（运行期不切换、不回灌）**，NTP 只随主题包 `/etc/config/ztjm` 落地，固件仓不代改、不归一、不写 uci。

历轮条目里把旧版本或旧数字称作现时的字样，一律按**当时真值的历史归档**读（正文已就地加标或改写）；发现冲突时以本小节为准。复核 **D27** 与 `tools/test-doc-consistency.py` 第 3 节自动拦回潮，避免再出现「一份文档两套现行口径」。


### R248 · 归属判定与验收口径（无线能连 AP / ping 不通 / 开机红灯）

**先给结论**：能搜到并连上 `AP` SSID，说明主题包 `wireless_ap()` 与 R370 开机收敛链**已经跑到**，2.4G BDF 与 R245 小写 `qcn6122/hw1.0` 双落位生效——这是相较前几轮实机的明确进步，不是编译失败。

| 现象 | 归属 | 处理 |
|---|---|---|
| 连上 WiFi 但 ping 不通、进不了 WEB | **验收姿势（不是 bug）** | 本机不发 DHCP（`dhcpd=0`），无线客户端须手动设 `172.10.10.x / 255.255.252.0` 再访问 `http://172.10.10.241`；等主题包落地链生效后 `.241` 才可达 |
| 有线口插着却 `br-lan DOWN / eth0 NO-CARRIER / eth1 有载波无 IP` | **咱仓修（编译期）** | 上游 R1 `board.d/02_network` 缺 `cucc,vs010` / `cmcc,mr3000d-ci` case → `config_generate` 生成 `lan=eth0` + `wan=eth1`。R248 在既有 step4 的 `strip-upstream-basefiles.py --apply` 内幂等注入两机型 `ucidef_set_interface_lan "eth1"`，**不改 workflow 13 步、不写 `/etc/config/network`、不加 `ucidef_add_switch`**（交换口由 DTS ess-switch / ssdk 管理，避免双写者） |
| 开机红灯 | **主题仓修口径 + 实机定死** | 主题仓 `option led_boot 'green'` 注释仍写「实际由固件仓开机 LED 脚本执行」，但本仓自 R221 已推倒运行期脚本、绿灯由编译期 DTS `default-state` + aliases 归一；两仓都不要新增运行期点灯写者 |

**咱仓 R248 落地**：`tools/strip-upstream-basefiles.py` 的 `NET_CASES` / `net_inject_text()` / `inject_network_cases()`（锚点 `\t\tcmcc,rax3000q)`、结构漂移判红、幂等）；新增 `tools/test-network-mapping.py`（20 项：上游同构桩注入 / `sh -n` / 二次幂等 / 锚点漂移负例 / R245 守卫不退化 / 改址跳过 / 零运行期写入）；复核 **D28** 内联实跑、全仓核验 17→**18 自检桩**；旧注释「VS010/3000D-CI 已补 case」与实现不符，已消除。

**给主题仓的建议（本仓不改、也不该改）**：
1. 改 `option led_boot 'green'` 的口径注释：5.4 仓绿灯由编译期 DTS 归一保证，主题包 R331 已删 LED 段，**不存在固件仓开机 LED 脚本**；两仓都别加运行期 sysfs 写者。
2. 核 `lan_baseline_selfcheck()`：`[ "$_p" = "static" ] || return 0` 会在 `apply('ap', force=1)` 经 `set_ip()` 把 LAN 切成 `dhcp` 后早退；请确认 `refresh` 的 `apply_lan_pending` → `lan_fallback_check` → `sync_lan_runtime` 三触发点在 5.4 上确实把 `.241/22` 落到 `ip -4 addr show br-lan`，并在 `/var/log/ztjm-role.log` 留一行可验收日志。
3. 发版说明补 5.4 侧验收命令串（`uci get network.lan.proto/ipaddr`、`ip -4 addr show br-lan`、`ip -br link`、`uci get uhttpd.main.index_page`、`grep -q ztjm-entry /www/index.html`、逐 LED `cat /sys/class/leds/*/brightness`），一次刷机定死「IP 没落地」与「红灯」两类分歧。

**TTL 一次收口命令**（无需重编、无需改仓）：
```sh
ip -4 addr show br-lan; uci get network.lan.proto; uci get network.lan.ipaddr
ip -br link show; ip -br addr show
cat /var/log/ztjm-role.log; uci get uhttpd.main.index_page
for l in /sys/class/leds/*; do echo "$l $(cat $l/brightness)"; done
```
若 `br-lan` 确有 `172.10.10.241/22`、无线客户端手动设 `172.10.10.x/22` 仍不通 → 才轮到查 VAP 入桥 / uhttpd / 入口 CGI；若确无 `.241/22` → 按上面第 2 条交主题仓。红灯读逐 LED brightness 即可区分是 DTS 归一没进产物（咱仓）还是 failsafe/preinit 态（运行期，主题仓口径）。


### R249 · 拉包版本判定（为什么主题仓会说"拉的不是最新、是混存老包"）

**结论先说**：拉包链从来不锁死版本，每次编译都动态取主题仓最新 Release；但旧口径有两个会被主题仓一眼看穿的真缺口，R249 已修。

| 缺口 | 真值 | R249 修法 |
|---|---|---|
| `/releases/latest/download/latest-release.json` 走 CDN，主题仓刚发新版后的短窗口内可能仍返回**旧 tag 清单**；旧清单的 tag / 资产名 / sha256 完全自洽 → 编译绿灯但装老包 | 主题仓 v1.0.49 发布 `2026-12-24T09:27:39Z`，#28 起于 `09:28:58Z`（79 秒后），正落在缓存窗口 | 先取 API `/releases/latest` 权威 tag（限流退 `releases.atom`），与清单 tag **硬比对**，不等即 `::error::` 点名「CDN 缓存老清单，禁止用老包编译」；资产名版本串必须与权威 tag 一致；下载优先用 API 具体 tag 的 `browser_download_url` |
| `mkdir -p "$FILES"` 后覆盖式解包，旧包独有文件在新包已删时残留 → **新旧混存** | step7 是 `openwrt/files/` 唯一写入者，接线 step8 在其后 | 解包前 `rm -rf "$FILES"` 再 `mkdir -p`，只装本次拉到的那一版 |

**验收（不用拆包、不用猜）**：固件里 `/etc/ztjm-pkgs-release` 现含 `ZTJM_TAG` / `ZTJM_AUTH_TAG` / `ZTJM_AUTH_SOURCE` / `ZTJM_ASSETS`；CI step7 另有 `::notice::[ztjm] 装机主题包 = <tag> ... 版本交叉校验通过 / files 已清空防混存`。主题仓发版后想确认这次编译装的是哪一版，直接看这两处即可。API 与 atom 都不可达时仅按清单自洽并 `::warning::` 留痕，不静默冒充"最新"。

**降级口径**：API 匿名限流 403 时 atom（`/releases.atom`，不走 API 限流）接手；两者都不可达才仅凭清单编译并明确警告。清单 `formats.ipk` 的 R336 内核↔格式硬隔离、清单 sha256 强校验、11 项关键件断言、R346 双容器解包全部不动。

**给主题仓的建议**（本仓不改、也不该改）：`scripts/ztjm-latest-fetch.sh` 同样是「固定资产清单优先 → API 兜底」，且下载走 `/releases/latest/download/<asset>`；建议加 API latest tag 交叉校验，并在发版说明里注明"发版后短窗口内 latest/download 可能缓存旧资产，固件仓请以 API tag 为准"。详见《主题仓建议清单-R249.md》。

**本仓 R249 落地**：`tools/fetch-ztjm-clean.sh`（权威 tag / 双交叉校验 / 具体 tag 直链 / files 清空 / notice 版本戳五处）；新增 `tools/test-latest-release-fetch.py`（13 项：缓存老清单负例 / 一致正例 / 资产串档负例 / 防混存 / sha 不符）；复核 **D29** 内联实跑、全仓核验 18→**25 自检桩**；四份文档与 `CHECKSUMS.sha256` 同步。主题仓现行口径由 R247 登记的 v1.0.47 / R370 回正为 **v1.0.49 / R373**，旧值降级为历史归档。


### R250 · 「一定拉最新」硬保证 + 开机红灯归属判定

#### 一、下次编译一定拉最新（宁可拒编，不装老包）

R249 修了「清单 tag 与权威 tag 交叉校验 + files 清空防混存」，但留了一个降级口子：**API 与 atom 都不可达时仍按 CDN 清单自洽编译并只打 warning**。本轮实测 API 确会匿名限流 403，这个口子真实可触发。R250 把它收成硬保证，共四层：

| 层 | 保证 |
|---|---|
| ① 权威真值 | API `/releases/latest` 的 `tag_name`（限流退 `releases.atom`）；**两者都不可达 → `::error::` 直接拒编**，不再"可能拿老清单还编绿"。确需离线编才显式设 `ZTJM_ALLOW_UNAUTH=1`，且必打 `::warning::`、版本戳标 `ZTJM_STRICT_LATEST=0` |
| ② 资产归属 | API 成功时，清单资产名必须**属于该 tag 的 API assets 列表**（且恰好 1 个 `.ipk`），防"清单 tag 对、资产错档" |
| ③ 包内真值 | 解包时读 `control.tar.gz` 的 `Version`，与权威版本号硬比对；**清单与包体一起缓存成老包也会被拦**（这一层不依赖 CDN/清单） |
| ④ 防混存 | 解包前 `rm -rf openwrt/files`；下载优先 API 具体 tag 的 `browser_download_url` |

**验收（不用拆包、不用猜）**：
```sh
# CI step7 日志
grep -E '权威 latest:|R249 版本交叉校验|R250 资产归属|装机主题包 =' <job log>
# 固件内
cat /etc/ztjm-pkgs-release
```
应见 `ZTJM_TAG = ZTJM_AUTH_TAG`、`ZTJM_AUTH_SOURCE=api`（或 `atom`）、`ZTJM_STRICT_LATEST=1`、CI notice `装机主题包 = <最新 tag>`。若主题仓刚发新版而 CDN 还缓存旧清单 → **判红并打印 `CDN 缓存了老清单`**，等 CDN 刷新或重跑即可，绝不会用老包编出"假绿"固件。

#### 二、开机红灯是不是本仓问题（先把两件事分清楚）

**BDF 不是灯**。当时要求改的是两件独立的事：
- **DTS LED 段** → 管灯色：`led_mesh`（绿 GPIO33）`default-state="on"`、`led_pwr`（红 GPIO31）`default-state="off"`，aliases `led-boot` / `led-running` → `&led_mesh`、`led-failsafe` → `&led_pwr`；
- **BDF 机型专属满格档** → 管无线满速满格校准数据，与 LED 无关。

本仓静态链**全过**：`apply-led-dts-mode.py` 在 workflow 接线步把上述 LED 行归一进编译树 DTS，7 项硬核验任一不中就 `::error::` 拒编；`strip-upstream-basefiles.py` 保留的上游 `01_leds` 无 `cucc,vs010` case，不写 LED 段。主题仓 **R373 已按建议改口径**：`led_boot 'green'` 注释现为「绿灯由固件仓 DTS default-state + aliases 在编译期落到 DTB，主题包不写 sysfs、不新增运行期点灯写者」，其 `ztjm-role` 引擎零 `brightness` 写者。**两仓都没有运行期点灯写者把灯点红**，所以也不该再加一个（会破坏零配置写入红线）。

**但不能凭静态链断言"绝对不是本仓问题"**。实机红灯剩三种可能，前两种跟本仓有关：

| 可能 | 判据 | 归属 |
|---|---|---|
| 归一后的 DTS 没进编译产物 DTB（落位路径/机型选错） | `/sys/class/leds/` 里缺 `mesh`，或 `cat /proc/device-tree/aliases/led-boot` 不是 `mesh` | **本仓编译期**，要修 DTS 落位链 |
| preinit/failsafe 态由 `diag.sh` 点 `led-failsafe`（`&led_pwr` 红） | `pwr` 亮 / `mesh` 灭，且系统未到 `set_state done`；但你已能连 `AP` SSID，说明过了 preinit，此项可能性低 | 运行期/启动态，非主题包点灯 |
| 实机 GPIO 灯色映射与 DTS 标注相反，或刷了非 VS010 机型包 | `mesh` 亮却被看成红 | 需实机复核，两仓都别乱改 GPIO 极性 |

**一条命令定死**（TTL，无需重编、无需改仓）：
```sh
for l in /sys/class/leds/*; do echo "$l brightness=$(cat $l/brightness) trigger=$(cat $l/trigger)"; done
for a in led-boot led-running led-failsafe; do echo -n "$a="; cat /proc/device-tree/aliases/$a; echo; done
dmesg | grep -iE 'led|failsafe|diag'
```
- `mesh=255 / pwr=0` 且 `led-boot=mesh` → DTS 归一已进产物，红灯是 preinit/failsafe 态或视觉误判；
- 缺 `mesh` 节点、或 `led-boot` 指 `pwr`、或 `pwr=255 / mesh=0` 持续到系统就绪 → **本仓 DTB/归一没落地**，把这段 TTL 贴回来，按本仓修，不动主题包。

#### 三、本轮落地与边界

`tools/fetch-ztjm-clean.sh`（严格拒编 / 资产归属 / 包内 Version / `ZTJM_STRICT_LATEST` / 桩可覆盖 `ZTJM_API_URL`）；`tools/test-latest-release-fetch.py` 扩到 **23 项**（新增：权威不可达拒编、显式放行留痕、API 权威路径、资产错档、包内 Version 老包）；`tools/test-fetch-unpack.py` 本地桩显式离线放行（严格性由新桩实证）；复核 **D30** 内联实跑；四份文档与 `CHECKSUMS.sha256` 同步。`build.yml` 13 步、三份 `.config`、DTS/BDF、13 满速件、R248 网口映射、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与 6 直链一字未动。

边界：离线同构桩 + 静态核验，未跑真实 1 小时 `make`、未实机刷机；真 CI、实机红灯复测与长稳仍需确认。（历史归档·R247 当时）主题仓口径 **v1.0.49 / R373 / HEAD `401b95e`**；Release 资产 CDN 在本环境 403，ipk 包体未逐字节下载。


### R251 · B（一次性）三处落地：拉清单防缓存 / 缓存绑定 / 解后 sha256sum -c

> 用户给的 B（一次性）三处要求，逐条落进 `tools/fetch-ztjm-clean.sh`，且**三处都有能直接粘的片段**（《B-一次性三处修复片段清单-R251.md》）。R249/R250 已做「权威 tag 交叉校验 + 严格拒编 + 包内 Version 硬比对」，本轮补的是更底层的落盘/缓存卫生。

| B 处 | 片段要点（可直接粘） | 本轮实证 |
|---|---|---|
| ① 拉 `latest-release.json` | `rm -f /tmp/ztjm-manifest.json` 后 `curl -fsSL -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' "${MAN}?ts=$(date +%s)$$" -o /tmp/ztjm-manifest.json` | 桩记录 HTTP 请求：URL 带 `?ts=`、头带 `no-cache`，旧清单文件先删 |
| ② 缓存 key 绑 `tag+sha`，或直接不缓存那几 MB 包 | 本仓**选后者**：`build.yml` 零 `actions/cache` / 零 `restore-keys`；包体每次 `mktemp -d /tmp/ztjm.XXXXXX` + `trap 'rm -rf "$TMP"' EXIT`；`files/` 解包前清空 | D31 护栏锁死「不得引入 actions/cache」，桩实证跨 run 不复用 |
| ③ 解包前清空 + 解后 `sha256sum -c` 不过 `exit 1` | `rm -rf "$FILES"; mkdir -p "$FILES"`；PYUNPACK 落地时逐文件写 `<sha>  <abs-path>` 到 `$TMP/$a.landed.sha256`；shell 段 `sha256sum -c ... \|\| { echo ::error::; cat ...; exit 1; }` | 桩正例打印 `解后 sha256sum -c: N 文件 0 失败`，旧独有文件不残留 |

**为什么 ③ 要单独做**：R250 的 `sha256` 强校验比对的是**包体**（`GOT = sha256sum "$TMP/$a"`），能保证"下载的包没坏"，但**不能保证解包后落盘的每个字节没被截断/覆盖/混存**。B③ 把校验延伸到 `openwrt/files/` 里每一个落地文件，落地字节与包内 `data.tar.gz` 真值不符即拒编。

**验收**：
```sh
# CI step7 日志
grep -E '权威 latest:|装机主题包 =|解后 sha256sum -c' <job log>
# 解后校验的失败分支会打印 [ztjm] 解包后 sha256sum -c 失败 + 逐文件差异并 exit 1
cat /etc/ztjm-pkgs-release    # ZTJM_STRICT_LATEST=1 不受影响
```

**不变量**：`build.yml` 13 步、三份 `.config`（238 个 `=y` 含 iperf3）、6 份专属 BDF、3 份 DTS/绿灯归一、13 满速件、R248 网口映射、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与 6 直链、NTP `172.10.10.254` 一字未动。复核 **D31** 内联实跑 32 项桩，四份文档与 `CHECKSUMS.sha256` 同步。

边界：离线同构桩 + 静态核验，未跑真实 1 小时 `make`、未实机刷机；真 CI 与实机红灯复测仍需确认。（历史归档·R247 当时）主题仓口径 v1.0.49 / R373 / HEAD `401b95e`；Release 资产 CDN 在本环境 403，ipk 包体未逐字节下载。


## 🔵 R252：固件版本号换成"生成的年月日几点"（构建批次命名）

> 用户口径：固定定版号 `R237` 老让人以为下错了，改成按**生成时间**命名。R252 起产物版本段由固定号换成**构建批次**。

**现行命名**：`<机型>+5.4+24.10+<批次>+<大小标识>-UBOOT.ubi / -SYS.ubi`，例 `vs010+5.4+24.10+20261224-2130+16.0MB-UBOOT.ubi`。
- **批次格式 `YYYYMMDD-HHMM`**（北京时间 CST，年月日-时分，到分钟；无冒号，文件名安全），读作「2026-12-24 21:30 生成」。
- **时间源唯一**：`build.yml` 的 `meta` job 用 `TZ=Asia/Shanghai date '+%Y%m%d-%H%M'` 生成一次，经 `outputs.build_stamp` 传给三机型 build job **和** release 下载页 job（`needs: [meta, build]`）。同一 run 三套名字批次完全一致，不会各跑各的 `date` 差几分钟。
- **保留 `5.4` + `24.10`**：用户 R237 口径要求"要含版本号"、首页写明系统版本与内核；这两段不变。**版本段 = `24.10+<批次>`**，旧定版号 `R237`（及更早 `R222`）全部属**历史归档**，文档中保留作证据链但不作现行口径。
- **防回潮**：`rename-uboot-sys.sh` 硬校验 `VER` 必须匹配 `[0-9]{8}-[0-9]{4}`，传 `R237` 之类固定号直接 `::error::` 拒编；`tools/test-firmware-version.py` 三机型实跑含固定号负例判红。
- **页面同步**：下载页 HTML kv「版本段 `24.10+<批次>`」、`download-summary.json` 的 `version` / `version_tag` = `24.10+` + 本次 `build_stamp`、Release 正文与 Run Summary 明示构建批次；6 条直链各自含批次，一眼看出是不是刚编的那版。

**验收**：CI step7 之后搜 `构建批次:` / `版本段 <b>24.10+`，或看产物名 `+5.4+24.10+2026…+` 段；`cat /etc/ztjm-pkgs-release` 仍是主题包版本戳（`ZTJM_TAG`），**不进文件名**。

**不变量**：`build.yml` 13 步结构（meta 只多 1 个 stamp 步 + outputs）、三份 `.config`（238 个 `=y` 含 iperf3）、6 份专属 BDF、3 份 DTS/绿灯、13 满速件、R248 网口映射、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、下载页 18 直链、NTP `172.10.10.254`、主题包严格最新链（R249/R250/R251）—— 除命名与时间源外一字未动。

边界：离线实桩 + 静态核验，未跑真实 1 小时 `make`、未实机刷机；批次取自 run 起始时间，不是 `make` 结束时刻（编译约 1 小时，若需"出包时刻"可改 stamp 生成位置，口径你定）。


## 🔵 R253：LuCI 后台 `No valid theme found` 500 + 开机红灯归属

### ① 输入 IP 报 `/usr/lib/lua/luci/dispatcher.lua:723: No valid theme found`（本仓修）

逐行实读上游 `openwrt/luci @ openwrt-21.02` 的 `modules/luci-base/luasrc/dispatcher.lua:711-724`：
```lua
local function init_template_engine(ctx)
    local media = luci.config.main.mediaurlbase
    if not pcall(tpl.Template, "themes/%s/header" % fs.basename(media)) then
        media = nil
        for name, theme in pairs(luci.config.themes) do ... end
        assert(media, "No valid theme found")     -- 723 行
    end
```
即**固件里必须存在 `/usr/lib/lua/luci/view/themes/<basename(mediaurlbase)>/header.htm` 模板**。`luci-base` 自带 `/etc/config/luci` 默认 `mediaurlbase=/luci-static/bootstrap`；本仓此前为断 `luci` 元包依赖链，把全部 `luci-theme-*` 设 `not set`，而主题包提供的是 ZTJM 自有界面（`www/luci-static/ztjm` + `/cgi-bin/ztjm-entry`），**不提供 LuCI 主题模板** → 打开 `/cgi-bin/luci/` 必 500。

**R253 修法**：三份 `.config` 把 `# CONFIG_PACKAGE_luci-theme-bootstrap is not set` 改 `CONFIG_PACKAGE_luci-theme-bootstrap=y`，`check-no-protocols.py` 的 `KEEP` 加它（缺一拒出包，防精简再砍）。`luci-theme-bootstrap` 只依赖 `luci-base`，**不会反向拉回 `luci` 元包**；不写 `mediaurlbase`（用 `luci-base` 自带默认值），主题仓 R292 白屏实证护栏不破。新增 `tools/test-luci-theme.py` 逐字复现 dispatcher 判定：正例不 500、砍掉全部主题模板复现 723 报错、Argon 仍不编、根入口仍纯跳 `ztjm-entry`、主题包界面关键件断言不退化。

### ② 开机红灯：同一份 TTL 日志里**就绪态是绿灯**

上一条完整 TTL 实证（同机同版）：
```
/sys/class/leds/mesh 255        ← 绿亮
/sys/class/leds/pwr 0           ← 红灭
led-boot=/soc/leds/led_mesh · led-running=/soc/leds/led_mesh · led-failsafe=/soc/leds/led_pwr
br-lan UP 172.10.10.241/22 · radio0 AP up · ZTJM_TAG=v1.0.49
```
🔴 **R254 回正（上一轮 R253 判断有误）**：把「上电红、随后绿」当作 diag.sh 的 failsafe 设计放过了，这是错的。用户实证**原厂开机先绿灯，刷本仓固件后才变红灯**，是回归不是设计。真因在 `leds_pins` 的 `pwr` bias（低有效 LED 下拉 = 上电即亮红），详见本文件 R254 章节；已在编译期 DTS 归一链修复。`led-failsafe = &led_pwr` 保留（failsafe/upgrade 仍可点红），`led-boot`/`led-running` 仍指绿 `mesh`，BDF 不管灯。

**若就绪后仍红**，一条命令定死归属（不用猜、不用重编）：
```sh
for l in /sys/class/leds/*; do echo "$l $(cat $l/brightness) $(cat $l/trigger)"; done
for a in led-boot led-running led-failsafe; do echo -n "$a="; cat /proc/device-tree/aliases/$a; echo; done
logread | grep -iE 'failsafe|diag|led'
```
- `mesh=255 / pwr=0` 且 aliases 指 mesh → 绿灯已生效，红灯是观察时间落在 preinit 窗口；
- `pwr=255 / mesh=0` 持续到 shell 可输入 → 归主题仓 `diag.sh` / `/etc/config/system` LED 段（配置 100% 归主题仓，本仓零运行期写入）；
- aliases 指 `pwr` 或 `mesh` 节点缺失 → 归本仓 DTS 归一没进产物，贴 TTL 回来按本仓修。

### ③ 验收

装好新包后：电脑手动设 `172.10.10.x / 255.255.252.0`（本机不发 DHCP）→ `http://172.10.10.241/` 进 ZTJM 界面；`http://172.10.10.241/cgi-bin/luci/` 应出 LuCI 登录页而**不再** `No valid theme found`；TTL 跑 ② 的命令核 LED。

### ④ 给主题仓的建议（不阻塞本仓编译）

1. 若确需"上电瞬间也不闪红"，由主题仓在 `diag.sh` 或 `/etc/config/system` 的 LED 段统一（本仓不写运行期配置）；并明确 `led-failsafe` 是否应改指绿。
2. 发版说明补「LuCI 后台 `/cgi-bin/luci/` 需固件侧 `luci-theme-bootstrap` 兜底，主题包只提供 ZTJM 界面」，避免两仓互相误判归属。

**不变量**：`build.yml` 13 步结构、DTS/绿灯归一、6 份专属 BDF、13 满速件、R248 网口映射、R249/R250/R251 严格最新链、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、下载页 18 直链、NTP `172.10.10.254`、根入口分流 CGI —— 一字未动；只多编 1 个 `luci-theme-bootstrap` 包（=y 包 238→239）。

**边界**：上游 dispatcher 源码逐行实读 + 离线复现桩 + TTL 真值交叉核验；未跑真实 1 小时 `make`、未实机复刷验证 LuCI 登录页与 LED 观察窗口。


## 🔵 R254：修「刷固件后开机红灯」回归（上电默认态归一）

### ① 先认账

上一轮把「开机红、随后绿」解释成 diag.sh 的 failsafe 设计、还说「别再改 DTS」——**判断错了**。用户实证：**原厂开机先是绿灯，刷本仓固件以后变成红灯**；而同一份 TTL 日志的就绪态是 `mesh 255 / pwr 0`（绿）。两者不矛盾：差异发生在**内核 `leds-gpio` probe 之前**，就绪后确实是绿。这是回归，不是设计，本仓修。

### ② 根因（逐行可证）

`assets/dts/ipq5000-vs010.dts`（及 `ipq5000-mr3000d-ci.dts`）：
```
led_mesh: gpios = <&tlmm 33 GPIO_ACTIVE_LOW>;  default-state = "on"   ← 绿
led_pwr:  gpios = <&tlmm 31 GPIO_ACTIVE_LOW>;  default-state = "off"  ← 红

leds_pins: leds_pins {
    mesh { pins = "gpio33"; ... bias-pull-down; };   ← 低有效，下拉 = 亮绿
    pwr  { pins = "gpio31"; ... bias-pull-down; };   ← 低有效，下拉 = 亮红 ★
};
```
`default-state` 只在 `gpio-leds` probe 时生效，而 `pinctrl-0 = <&leds_pins>` 先于它应用；**低有效 + `bias-pull-down` 意味着 pinctrl 一应用红 `pwr` 就被点亮**，直到 `leds-gpio` 读 `default-state="off"` 才关掉 → 开机先红、随后变绿。DTS 真源自己的注释也写着「实机实测上电常亮的那颗（GPIO31 / pwr）是【红】灯」，只是当时只改了 `default-state`，没改上电默认态。

另有**真源与产物不一致**：`apply-led-dts-mode.py` 的 `normalize()` 把红 `linux,default-trigger` 归一成 `"netdev"`（R217/R219「黄闪」历史目标残留），而三份真源 DTS 写的是 `"none"`。官方 Linux 5.4 `ledtrig-netdev` 在 `device_name` 为空时不点灯（`netdev_trig_notify` 名字对不上即 `NOTIFY_DONE`），但该假设对 QSDK 定制分支不可控，且让产物 DTB 与真源口径长期分叉。

### ③ 修法（只动编译期 DTS 及其归一链）

- 三份 DTS 真源：VS010 / MR3000D-CI 的 `leds_pins.pwr` 由 `bias-pull-down` 改 **`bias-pull-up`**（低有效 → 上拉 = 灭）；绿 `mesh` 保持下拉 = 亮。RAX3000Q 三颗 LED 是 `GPIO_ACTIVE_HIGH`（下拉本就是灭），结构一字不动，只补口径注释。
- `apply-led-dts-mode.py`：新增 `leds_pins` 段**行级归一**（从本仓真源取整段写入编译树 DTS，`^\1};` 锁段尾，仍不整份替换 DTS）；红 trigger 由 `netdev` 回正 `none`；硬核验加「`leds_pins` 与真源逐字一致」「红 trigger=none」，命中不足/不幂等照旧拒编。
- 新增 `tools/test-led-boot-green.py`：三机型解析真源 DTS 的极性 / `default-state` / `leds_pins` bias，断言上电默认态「绿亮红灭」；实跑归一脚本修「编译树旧下拉」负例；把真源红改回下拉应判红。
- `test-per-device-assets.py` 的「红 trigger=netdev」断言回正为 `none`；复核加 D34 护栏；`配置与模式清单.md` 的「开机绿灯/黄闪」口径同步。

### ④ 验收（刷 R254 包后）

上电起观察：应**全程绿灯、不再先红后绿**。TTL 复核：
```sh
for l in /sys/class/leds/*; do echo "$l $(cat $l/brightness) $(cat $l/trigger)"; done
for a in led-boot led-running led-failsafe led-upgrade; do echo -n "$a="; cat /proc/device-tree/aliases/$a; echo; done
```
预期 `mesh 255 / pwr 0`、boot/running 指 `mesh`、failsafe/upgrade 指 `pwr`（保留安全提示）。若仍先红，请贴**带上电瞬间时间的串口日志**——那时才轮到查 U-Boot/TLMM 复位态，本仓 DTS 已不背这个锅。

### ⑤ 给主题仓的话

主题仓不用改：本仓零运行期点灯写者，绿灯只由编译期 DTS 归一；主题包 R373 注释口径正确。若主题仓想恢复「无线有数据黄闪」，需自己在 `30_ztjm-role` 补回 R322 段并明确绑定哪颗灯——本仓不再用 `netdev` trigger 留半成品。

**不变量**：`build.yml` 13 步结构、6 份专属 BDF、13 满速件、R248 网口映射、R249/R250/R251 严格最新链、R253 `luci-theme-bootstrap` 兜底、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、下载页 18 直链、NTP `172.10.10.254`、R252 构建批次命名 —— 一字未动。

**边界**：DTS/归一脚本逐行核验 + 官方 Linux 5.4 `ledtrig-netdev` 源码实读 + 三机型离线归一实跑（含旧下拉负例）；未跑真实 1 小时 `make`、未实机复刷观察上电瞬间。U-Boot/TLMM 复位默认态不在本仓源码控制范围内，若改完仍红按 ④ 收口。


## 🔵 R255：修「上电绿灯、运行起来后变红灯」（恒 0.1）

### 用户实证与 0.1 编码

刷入固件后**上电是绿灯，系统运行起来后变成红灯**。用户点名「**0.1 这样是绿灯**」——这个编码就写在本仓真源 DTS 的 aliases 注释里：顺序 `(pwr, mesh)`，**绿 = 0.1**（pwr 灭 / mesh 亮）、红 = 1.0、黄 = 1.1。目标即 `(pwr,mesh)=(0,1)` 恒成立。

### 先核验再修：逐行实读上游，定位唯一运行期写者

| 来源 | 结论 |
|---|---|
| `openwrt/openwrt @ openwrt-21.02` `package/base-files/files/etc/diag.sh` | `set_led_state` 有 `preinit` / `failsafe` / `preinit_regular` / `upgrade` / `done` 五分支；`failsafe`/`upgrade` 会把 `$status_led` 切到 `get_dt_led failsafe`/`upgrade` 别名再 `status_led_on`/`blink` |
| `.../lib/functions/leds.sh` | `led_on` = `trigger none` + `brightness 255`；`led_off` = `brightness 0`；`status_led_on/off` 只作用于当前 `$status_led` |
| `.../etc/init.d/led`（本仓 rc.d 里的 `S96led`） | **仅当 `/etc/config/system` 有 `config led` 段**才写 brightness；主题包与上游 base-files 均无该段，已排除 |
| 主题仓 v1.0.49 / R373 | 零 `brightness` 写者、无 `/etc/config/system`、无 `vs010-led-apply`、引擎不读 `option led_boot 'green'`（该项是配置留档）；已排除 |
| 上游 R1 `board.d/01_leds` / `kmod-leds-rt3000-paired` | `01_leds` 只匹配 `redmi,ax3000` / `xiaomi,cr881x`，VS010 不生成 LED 段；专用驱动未编入三份 `.config`；已排除 |
| 本仓编译期绿灯链 | DTS 绿 `default-state="on"` / 红 `"off"`、`trigger=none`、`leds_pins` bias 归一（R254）、`led-boot`/`led-running` 指绿、`apply-led-dts-mode.py` 硬核验，**完整无缺陷** |

**根因**：旧档 `led-failsafe = &led_pwr`、`led-upgrade = &led_pwr` 还指**红 pwr**。`set_state done` 只点绿 `running`，所以上电/就绪先绿；但运行期一旦走到 `failsafe` 或 `upgrade` 分支，`diag.sh` 就灭掉绿 `running`、把红 `pwr` 点亮/闪烁 → 从 0.1 翻成 1.0，正是用户看到的「运行起来后变红灯」。此前的解释（上电红、随后变绿）方向反了，已更正。

### 修法（本仓编译期，零运行期写者）

三份真源 DTS 把**四个 aliases 全部指绿**（VS010 / 3000D-CI → `led_mesh`，RAX3000Q → `led_status_green`）：
```
led-boot = &<绿>; led-failsafe = &<绿>; led-running = &<绿>; led-upgrade = &<绿>
```
于是 `diag.sh` 任何 `set_state` 分支都只点/闪绿灯；红 `pwr` 全程 `bias-pull-up` + `default-state="off"` + `trigger none`，**0.1 恒成立**。

配套：`apply-led-dts-mode.py` 的 `BOOT_ALIASES` 由 2 扩为 **4**（编译树 DTS 行级归一同样覆盖）、`phandles()` 改为从 **leds 节点 `default-state`** 识别绿/红（不再用 `led-failsafe` 反查红，否则会把绿灯节点设成 off 搞反）、硬核验新增 2 条、`na` 期望 2→4。新增 `tools/test-led-always-green.py` 逐字复现五个 `set_state` 分支：**正例**任何分支都不得点亮红灯、`done` 态绿灯亮；**负例**把 failsafe/upgrade 改回红必须复现「灭绿点红」，证明桩不是空断言。

### 代价与边界

- failsafe / 升级过程不再有红灯提示（用户明确要恒绿 0.1，且红灯提示正是本轮混淆源）；升级仍按 `led-upgrade` 所指绿灯闪烁。
- 若 TTL 显示 `/etc/config/system` 里被写入了 `config led` 段（而非 `diag.sh` 态），那是**运行期配置归属**，归主题仓 / 系统 overlay，本仓 DTS 改动覆盖不到；贴 `uci show system` 回来按归属收口，别再改 DTS。
- TTL 一次定死：`for l in /sys/class/leds/*; do echo "$l $(cat $l/brightness) $(cat $l/trigger)"; done`、`uci show system`、`for a in led-boot led-failsafe led-running led-upgrade; do echo -n "$a="; cat /proc/device-tree/aliases/$a; echo; done`、`logread | grep -iE 'failsafe|upgrade|diag'`。四别名全指绿且 `pwr=0 / mesh=255` 即恒绿生效。

**不变量**：`build.yml` 13 步、三份 `.config`（239 个 `=y` 含 `iperf3` 与 `luci-theme-bootstrap`）、6 份专属 BDF、13 满速件、R248 网口映射、R249/R250/R251 严格最新链、R252 构建批次命名、R253 LuCI 主题兜底、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、NTP `172.10.10.254`、下载页 18 直链 —— 一字未动；只改 DTS 的 4 行 aliases + 归一脚本。

**边界如实**：上游 `diag.sh` / `leds.sh` / `init.d/led` 源码逐行实读 + 离线复现桩 + 三机型归一 `--check` 实跑；未跑真实 1 小时 `make`、未实机复刷观察运行期灯态。

## 🔵 R256 借鉴 6.18 仓运行逻辑：开机收敛链三触发点 + 编译期逐项回读

**比对结论**：6.18 仓能正常通，不是因为多写了 `/etc/config/network`（它 R215 起同样不写），
而是把开机链逐项钉死——`build.yml` R215/R217 回读「S96 → init.d(boot) → uci-defaults(30
enable / R368 首刷 LAN 基线 / R370 直调 boot) → 引擎(force 回灌 / wireless_ap / wifi reload)
→ CGI 取数 → ztjm 真值」的可执行位、软链目标、boot 语义、出厂真值；主件 `ztjm-install-suite.sh`
另有 34 项装机映射与 R332~R348 后段硬断言（缺一拒编）。主题仓 `30_ztjm-role` 的 R368 在
netifd 启动前就把 `172.10.10.241/22` 写进 uci，R370 明写「已证实的可靠触发点，不再只赌
procd 是否调 S96」，加 S96、hotplug(99) 共三触发点。

5.4 仓此前只有 `minimal-defaults.sh` 补的一条 S96 软链 + 拉包脚本 11 项关键件，接线步
4 条离线桩全是仓库侧自检，**没有对装配树开机收敛链做任何回读**，于是「编译全绿、刷机后
uci 有地址但 netifd 没生效 / 无线不回灌 / 界面不通」无法在编译期拦住，只能刷完敲命令救。

**本轮修复（借鉴而非照抄）**：新增 `tools/test-runtime-contract.py`（6.18 R215/R217 + R348
后段硬断言的 5.4 等价版，只读、零联网、零改文件、非常驻），接进接线步与全仓核验；
`minimal-defaults.sh` 在补完 S96 后实跑 `--tree openwrt/files`，逐项核验三触发点、
引擎 force 回灌、5G 使能、`wifi reload`、`sync_lan_runtime`、CGI、`uhttpd` 唯一写者，
并守住「固件仓未写 `/etc/config/network` / `system` / `wireless`」。桩自带正例与 5 个负例
（删 30 脚本 / 去可执行位 / 去 force / 软链指错 / 偷写 network）。

**不变量**：build 仍 13 步、release 仍 4 步、三份 `.config`、6 份 BDF、3 份 DTS、
13 满速件、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与下载页一字未动；本仓不代改主题仓。

## 🔵 R258：LED 恒绿契约唯一归属（主题仓不再管 LED，LED 全部由本仓解决）

**用户拍板原则**：LED 问题全部由固件仓自己解决，主题仓不再管这个了。照此原则把 LED 从
「依赖主题仓不写 sysfs」升级为「本仓编译期唯一写者 + 装配树零 LED 写者硬回读」。

### 实机 TTL 实证（本轮贴回，就绪态）
```
/sys/class/leds/mesh 255 [none]      /sys/class/leds/pwr 0 [none]
led-boot / led-running / led-failsafe / led-upgrade = /soc/leds/led_mesh
br-lan 172.10.10.241/22 UP · eth1 UP,LOWER_UP master br-lan · wlan0 UP master br-lan
```
即 `(pwr,mesh)=(0,1)` 恒绿 0.1 已生效，绿灯亮、红灯灭、无活动 trigger；网络侧桥与地址也正常。
R254（上电默认态 bias）/ R255（四别名全指绿）的 DTS 行级归一确实进了产物 DTB。

### 归属收口（防再来回推）
- **主题仓不再管 LED**：不再向主题仓提「改 diag.sh / /etc/config/system LED 段 / 加 LED 写者」的建议；
  主题包零 `brightness` 写者这一状态由本仓在编译期强制核验，不靠对方自觉。
- R248 / R250 / R253 / R255 章节里出现的「归主题仓 `diag.sh` / `/etc/config/system` LED 段」
  「主题仓修口径 + 实机定死」等表述，均属**历史归档口径**，R258 起作废，不作为归属依据。
- 本仓编译期按模式固化配置（运行期不切换、不回灌）的口径不变；LED 是**编译期 DTS 归一**，与运行期 uci 配置不是一回事，
  所以「LED 全归本仓」不违反「配置全归主题包」。

### 本轮加固
- 新增 `tools/test-led-ownership.py`：只读核验装配树 `openwrt/files/` 零 LED 运行期写者
  （无 `config led` 段、无 `/sys/class/leds/*/brightness` 写入、无自带 `etc/init.d/led`/`S96led`、
  无自定义点灯函数），并逐份核验三份真源 DTS 四别名指绿、绿 on / 红 off、trigger none、上电 bias，
  以及 `apply-led-dts-mode.py` 编译树行级归一不退化；正例 + 4 负例。
- 接线步实跑 `--tree openwrt/files`（**build 仍 13 步**），缺一拒编；复核新增 **D38** 段硬护栏；
  全仓核验自检桩 23 → 24；`CHECKSUMS.sha256` 同步。
- 面板/文档统一：LED 唯一写者 = 本仓编译期 DTS，主题仓零责任。

### 边界如实
设备自带 U-Boot（`U-Boot 2016.01-v0.2.0-...`）阶段的板级灯不在本仓编译范围，内核接手前
若观察到红灯，只能是 U-Boot / pinctrl→`leds-gpio` probe 的极早窗口；本仓编译期手段
（`bias-pull-up` + `default-state` + `trigger none` + 四别名）已全部落地。
若 TTL 就绪态仍 `pwr=255 / mesh=0` 或四别名指回 `pwr`，按本仓 DTS / 归一链收口，不再转主题仓。

## 🔵 R259 · LED 物理灯色映射回正（实机 brightness 实验；LED 全部由本仓解决）

**照用户拍板原则执行**：LED 全部由本仓编译期解决，**主题仓不再管这个**，本仓零运行期点灯写者。

**实验真值（TTL 逐 LED 单独写 brightness，重启即复原；实验在【旧固件】上做，不锁 (mesh,pwr) 与 (pwr,mesh) 的口头顺序）**：`[pwr] 单独 255、其余 0`（即 sysfs `mesh=0 / pwr=255`）→ 绿灯；`恢复出厂态 mesh=255 / pwr=0` → 又变红。结合产物 DTB、sysfs 恒 `mesh 255 / pwr 0`、四别名全指 mesh、零运行期写者，唯一自洽解释是 **GPIO31 = 绿灯、GPIO33 = 红灯** —— r23/r29.63 注释把物理灯色写反了。🔴 **实验观察是旧绑定的物理效果；R259 交换绑定后同一 sysfs 组合灯色翻转**，出厂态由红变绿正是修复目标，别把实验观察当成修复后预期。

**根因**：R216/R254/R255 把 `default-state="on"` 归一到 GPIO33（实际红灯）那颗，sysfs 显示「0.1」看似绿、物理上红灯常亮；U-Boot 阶段按自己的 GPIO 点绿，`leds-gpio` probe 一应用归一就翻红 —— 正是「上电绿、运行起来变红」。

**修法（只动 VS010 编译期 DTS）**：交换两节点 `gpios` 绑定（`led_mesh`→GPIO31 绿、`led_pwr`→GPIO33 红）与 `leds_pins` 两组 pin 号（mesh=gpio31 下拉=亮、pwr=gpio33 上拉=灭）；`label(mesh/pwr)`、`default-state on/off`、`trigger=none`、四别名、0.1 语义全部不动，`apply-led-dts-mode.py` 仍按 default-state 识别绿/红。**0.1 模式绿灯，1.0 模式红灯**，与用户记忆一致。

新增 `tools/test-led-color-map.py`：按实机物理映射复算四组 brightness 组合（正例出厂态=绿；负例换回旧 GPIO 绑定复现出厂态=红），并核归一脚本/护栏/四文档不退化；接进全仓核验 25 自检桩，复核加 **D39** 物理映射硬护栏，接线步自动跑。

**范围（用户拍板）**：修复**只以 VS010 实机测试为准**。**3000Q 还没试**，其 DTS 是另一套（`led_status_green` / GPIO19 / `GPIO_ACTIVE_HIGH`），R259 一字未动；**3000D-CI 未做过亮度实验**，虽与 VS010 同构但**不推定灯色**，仅补「待实机核验」标注、历史绑定不动。两者要改，先各自按下面《VS010 一条一条试》的命令串做一遍实机实验再同步，不跟猜。**5G 未开、`/www/index.html` 装包冲突属主题仓，与本次 LED 收口无关。**

### VS010 一条一条试（每条独立敲、每条报灯色）

不要跑 for 循环，一条一条来，每条 echo 标记 + 观察 3 秒，把「哪条绿 / 哪条红」直接告诉我：

```sh
echo "#1 mesh=255 pwr=0（出厂态）"; echo 255 > /sys/class/leds/mesh/brightness; echo 0 > /sys/class/leds/pwr/brightness; sleep 3
echo "#2 mesh=0 pwr=255"; echo 0 > /sys/class/leds/mesh/brightness; echo 255 > /sys/class/leds/pwr/brightness; sleep 3
echo "#3 mesh=255 pwr=255"; echo 255 > /sys/class/leds/mesh/brightness; echo 255 > /sys/class/leds/pwr/brightness; sleep 3
echo "#4 mesh=0 pwr=0"; echo 0 > /sys/class/leds/mesh/brightness; echo 0 > /sys/class/leds/pwr/brightness; sleep 3
echo "#5 恢复出厂态 mesh=255 pwr=0"; echo 255 > /sys/class/leds/mesh/brightness; echo 0 > /sys/class/leds/pwr/brightness
```

R259 修复后预期：**#1 绿、#2 红、#3 黄(两颗全亮)、#4 灭、#5 绿**。若 #1 仍红而 #2 绿，说明刷的还是旧绑定（或 DTB 归一没进产物），贴 run 链接与 `for a in led-boot led-running led-failsafe led-upgrade; do echo -n "$a="; cat /proc/device-tree/aliases/$a; echo; done` 回来按本仓收口，不再转主题仓。


## 🔵 R260 · 系统时间 = 编译当天（北京 YYYYMMDD-HHMM，精确到分）+ 登录回环归属

**用户实机反馈**：刷机后系统时间老是「之前的时间」，以前曾弄成编译当天的时间，现在这形态又不对了；要求编译出来的固件刷机后系统时间就是**编译当天**，精确到年月日时分。另：登 `172.10.10.241` 跳到 AP 界面 → 想进后台 → 输完登录密码又回到 AP 界面，**登录回环**。上一版（R259）补丁还没编译，本轮把时间问题一并修完、一次传完。

### 一、时间基准（本仓编译期修，零运行期写者）

**根因**：VS010 无 RTC（TTL 实证 `hctosys: unable to open rtc device (rtc0)`），开机时间由上游 `/etc/init.d/sysfixtime`（`S00sysfixtime`）取 `/etc` 下**最新文件 mtime** 落地。以前靠 `SOURCE_DATE_EPOCH` 把全树 mtime 归一到构建时刻，某形态一漏（清空重建、装配树 mtime 不齐、固化资产 mtime 偏老），就落回「之前的时间」。

**R260 修法**（`build.yml` 仍 13 步、release 仍 4 步）：
- `meta` job 一次生成 `build_stamp = TZ=Asia/Shanghai date '+%Y%m%d-%H%M'`（**与产物名版本段同一个值**），接线步 `env: ZTJM_BUILD_STAMP` 接收；
- `tools/minimal-defaults.sh --stamp "$ZTJM_BUILD_STAMP"` 在 `openwrt/files/etc/ztjm-build-stamp` 写入
  `ZTJM_BUILD_STAMP` / `ZTJM_BUILD_TIME=YYYY-MM-DD HH:MM CST` / `ZTJM_BUILD_EPOCH` / `ZTJM_BUILD_TZ=Asia/Shanghai`，
  并 `touch -d` 把该文件 **mtime 设成该时刻** → `S00sysfixtime` 开机必取到编译当天当时；
- 编译步 `SOURCE_DATE_EPOCH=$(date -u +%s)` 仍是编译时刻，全树 mtime 归一作双保险，两者同属当天；
- **不写 `date -s`、不写 uci、不新增任何 init.d/rc.d 写者**（R258 / 推倒后编译期按模式固化配置（运行期不切换、不回灌）口径不破）；NTP 服务端 `172.10.10.254` 口径不动，时间基准与 NTP 同步各司其职。

**验收（刷机后 TTL，只读）**：
```sh
cat /etc/ztjm-build-stamp
stat -c '%y  epoch=%Y' /etc/ztjm-build-stamp
date '+%Y-%m-%d %H:%M %Z'; date -u +%s
```
`date` 出来的年月日应与 `ZTJM_BUILD_TIME` 同一天（`sysfixtime` 落地后时钟正常推进，分钟差 = 开机后经过的时间，属正常）；若回到 1970 或旧日期，贴这三条 + run 链接按本仓收口。

**护栏**：新增 `tools/test-build-time.py`（批次格式/北京时区/meta 同源/`touch -d`/mtime=epoch/正例临时装配树/错格式与旧日期负例/`--tree` 真实装配树回读），接进接线步、全仓核验（**26 自检桩**）、复核 **D40**；四份文档与 `CHECKSUMS.sha256` 同步。现行口径：**78 核心文件 / 26 自检桩 / 核验项不锁死**。

### 二、登录回环归属（主题仓，本仓不背锅也不越界）

输完密码又回 AP 界面，是**主题仓 `ztjm-entry` 登录闸**（R363 首刷闸、`?admin=1` 后台优先）登录成功后的重定向/session 未落到后台，叠加 v1.0.51 的 ipk 仍声明 `/www/index.html`、与 `luci-base` 抢同一文件（R257 冲突，用户用 `--force-overwrite` 装过）导致根页反复回闸。本仓侧 R247 起入口页只做**纯跳 `/cgi-bin/ztjm-entry`**，R260 新增只读契约（不含 `ap.htm` / `admin=1` / cookie / session 硬跳），**不加任何运行期写者**；闸与重定向逻辑 100% 归主题仓，需主题仓改登录成功后的重定向目标与 `/www/index.html` 归属声明，本仓不出补丁。

### 三、边界

离线逐行核验 + 临时装配树实跑桩 + 护栏实证；未跑真实 1 小时 `make`、未实机复刷 R260 产物。LED（R259 VS010 实机物理灯色映射）、拉包严格最新（R249/R250/R251）、LuCI 主题兜底（R253）等既有口径一字未动。

## 🔵 R261：所有网口都是 LAN 口 + 卸载防火墙/DNS + 关闭 DHCP（用户拍板口径）

- **编译期（本仓）**：三份 `.config` 把 `dnsmasq-full` / `dnsmasq_full_dhcp` / `dnsmasq_full_noid` / `iptables` / `iptables-mod-extra` / `iptables-mod-fullconenat` 六项 `=y` 改成 `is not set`；`firewall` 本就 not set 并由 BEST 升 MUST_OFF。`check-no-protocols.py` 的 KEEP 移除 `dnsmasq-full`、MUST_OFF 加七项，`make defconfig` 后 `--repair` 兜住 `CONFIG_DEFAULT_dnsmasq-full` / `CONFIG_DEFAULT_iptables` 派生拉回。=y 包基线由 R253 后的 239 降到 233（238 属 R244 历史归档口径，不锁死项数，以 `grep -c` 实跑为准）。
- **全口 LAN**：`strip-upstream-basefiles.py` 的 R248 注入由 `ucidef_set_interface_lan "eth1"` 扩成 `"eth0 eth1"`，`config_generate` 按空格分词两口都进 `br-lan`、`wan_if` 为空、无 WAN 接口；不加 `ucidef_add_switch`，不写 `/etc/config/network`，build 仍 13 步。R248 桩、D28 文案与新增 D39 护栏同步。
- **运行期（主题包）**：`firewall=0` / `dhcpd=0` 的 svc_off 与 shutdown-audit 真值链不变，本仓编译期按模式固化配置（运行期不切换、不回灌）；包已不编时 init.d 不存在天然跳过。主题包仍按 `/releases/latest` 严格拉最新。
- **不变量**：13 步 build、6 份专属 BDF、3 份 DTS/绿灯归一、13 满速件、R249/R250/R251 严格最新链、R260 编译当天时间、NTP `172.10.10.254`、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与 6 直链 —— 一字未动。
- **实机范围**：三份 `.config` 与网口注入覆盖三机型编译；口径变更以 VS010 实机验收为准（`br-lan` 两口、无 wan、DNS/DHCP/防火墙服务全无），3000Q / 3000D-CI 未实机验。

## 🔵 R262：根本不拉取 PPP/VPN + 文件传输插件 + 三机型全 LAN（用户拍板口径）

- **「根本不拉取」的定义**：不是刷机后 `opkg remove`，而是 `make defconfig` **之前**由 `ensure-deps.sh` 的 PIN_OFF 钉死为 `is not set`；`feeds install -a` 只装包定义（不进固件），defconfig 若把 PPP/VPN 拉回，`check-no-protocols.py --repair` 当场关掉、无参数复核再判红。`check-no-protocols.py` 的 MUST_OFF 新增 **41 项用户态 PPP/VPN 清单 + 6 个隧道内核模块**（`kmod-gre / kmod-iptunnel / kmod-iptunnel4 / kmod-mppe / kmod-pptp / kmod-tun`）；`KEEP` 移除 `kmod-pptp`。三份 `.config` 同步六项 `=y → is not set`。
- **必须保留的 4 项满速内核硬依赖**：`kmod-ppp / kmod-pppoe / kmod-pppox / kmod-qca-nss-drv-pppoe` 是 `qca-nss-ecm` 与 NSS 驱动的编译期依赖（删任一项 defconfig 会取消 ECM、满速链断），只编入内核模块、绝不拨号；用户态 `ppp`/`pppd`/拨号协议页一个不装。
- **文件传输插件**：`luci-app-filetransfer=y` + `luci-i18n-filetransfer-zh-cn=y`（LuCI 后台上传文件页，依赖已在位的 `luci-base`/`cgi-io`，体积极小），两件进 KEEP 缺一拒编；从 BEST 移出避免「被依赖拉回」误报。`block-mount`、FTP/rsync/SFTP 服务仍不编，维持低资源。
- **所有机型都是 LAN 口、不要 WAN**：`strip-upstream-basefiles.py` 新增 `normalize_lan_only()`，把上游 `02_network` 里 `":wan"` 端口归一成 `":lan"`、`ucidef_set_interfaces_lan_wan "A" "B"` 归一成 `ucidef_set_interface_lan "A B"`；配合 R261 注入的 `ucidef_set_interface_lan "eth0 eth1"`，三机型（含 `cmcc,rax3000q`）都不产生 `wan_if`。不动 `ucidef_add_switch` 调用本身（交换口仍由 DTS ess-switch / ssdk 管），不写 `/etc/config/network`，build 仍 13 步。
- **资源与速度口径**：除用户指明插件外一律不装，系统必要插件由 KEEP 37→39 项硬链保住；13 满速件、6 份机型专属 BDF、NSS/ECM、iperf3、zram-swap、IPv6 编译期关、R260 编译当天时间、NTP `172.10.10.254`、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与 6 直链一字未动。**有线无线满速 / 信号满格 / UI 丝滑 / 长时间不卡不死机 / 桥接长稳属于实机运行期质量目标，编译期只能保证链路与包基线到位，不替实机签字**；刷机后用 iperf3 测桥接段、TTL 看灯与 uptime、长测再定。
- **护栏**：新增 `tools/test-package-policy.py`（35 项，含 --repair 拉回 PPP/VPN 负例与删文件传输 KEEP 判红），接进全仓核验 **27 自检桩** 与复核 D40；R248 桩同步三机型全 LAN 断言，四份文档与 CHECKSUMS 同步。
- **实机范围**：三份 `.config` 与 `02_network` 归一覆盖三机型编译；口径变更以 VS010 实机验收为准，3000Q / 3000D-CI 未实机验。

## 🔵 R263 · 当时口径（主题仓 v1.0.54 / R384 对齐；历史归档，现行验收只认文末 R410 节）

> 核验时间：2026-12-25（北京）。**真值来源 = 主题仓线上源码树 + Release 资产 + 唯一日志/清单**，逐行实读：
> `AP-WDS-ZTJM` HEAD `389f0bfe8c66bad5d4fc133863d1561f47a61972`（`Align R384 defaults and streamline installation`，2026-12-25T14:54:49Z）；
> 最新 Release **v1.0.54**（2026-12-25T14:59:01Z，**20 个资产**，其中安装包只有 2 个：`ztjm-suite_1.0.54-r1_all.ipk` = 166314 B、`ztjm-suite-1.0.54-r1.apk` = 160456 B）；
> （历史归档·R263 当时）口径 **R384**，唯一日志 `修改日志.md` 顶部 R384 节、`firmware-integration/最新配置与设置清单-R384.md`、`备份配置差异对照-R384.md`、第 92 项护栏 `verify-r384-baseline-align.sh`（25 项全过）。
> 本仓每次编译由 `tools/fetch-ztjm-clean.sh` 走 API/atom 权威 tag + `/releases/latest`，装机版本戳 `ZTJM_TAG` 见固件内 `/etc/ztjm-pkgs-release` 与 Run Summary；**版本不进固件文件名**（文件名版本段是 `24.10+<构建批次>`）。

### R263-1 三角色出厂基线（R384 当时口径·历史归档，主题包运行期下发）

| 项 | AP（默认） | WDS 主 WDS-Z | WDS 客 WDS-K |
|---|---|---|---|
| 管理 IP / 掩码 | `172.10.10.241/22` | `172.10.10.241/22` | **`172.10.10.242/22`** |
| `network.lan.proto` | `static` | `static` | `static` |
| `option lan_proto` / `D_LAN_PROTO` | `static` | 同 | 同 |
| 主机名 | `AP` | `WDS-Z` | `WDS-K` |
| 5G SSID / 密码 | `AP_WIFI` / `12345678` | `WDS-Z` / `WDS123456` | 连 `WDS-Z` / `WDS123456` |
| 2.4G SSID / 密码 | `AP_WIFI` / `12345678`（双频全开） | 整段关 | 整段关 |
| 加密 | `psk2+ccmp`（三角色统一） | 同 | 同 |
| 5G 形态 / wds | `ap`，无 wds | `ap` + `wds 1` | `sta` + `wds 1` |
| 频宽 / hwmode | 出厂 `HE160`/`HE40`，5.4 QSDK 由主题包矩阵归一 `HT160`/`HT40`（6.18 沿用 `HE160`/`HE40`）；`11axa`/`11axg` | 同 | 同 |
| 发射功率 / 信道 | `28` / `auto` | 同 | 同 |
| NTP / 时间制 | `172.10.10.254` / `client` / `24h` | 同 | 同 |
| DHCP 服务端 / IPv6 / 防火墙 | 关 | 关 | 关 |
| 网桥 STP | `network.lan.stp=0` | `=1`（含 DSA @device） | `=1` |
| 无线 DHCP Snooping | 开（缺 ebtables/nft 如实降级并记日志） | 不下发 | 不下发 |
| 网关 / 附加别名 | `172.10.10.241` / `172.10.10.254` | 同 | 同 |

### R263-2 界面、登录与入口（R384 当时口径·历史归档）

- 裸根 IP → `/www/index.html`（meta → `/cgi-bin/ztjm-entry`）→ 按 `/etc/ztjm/role` 真值分流：`ap`/未知 → `ap.htm`，`master|client` → `wds.htm`，**不登录、不选模式、不重启前置**。
- 点「系统后台」→ LuCI sysauth 登录 → `admin.htm` → 选 AP / WDS 主 / WDS 客；写/存/切换仍由 `ztjm-role` CGI 的 `admin_gate()` 拦截。登录只在「显式后台意图」（`?admin=1` / 登录回流 / `login-pending`）路径发生，**裸根 IP 永不 302 到 `/cgi-bin/luci`**（断登录循环）。
- 切到 WDS 客 IP 即 `.242/22`，切回 AP/主即 `.241/22`（`apply()` 已按角色把 `ip_ap/ip_master/ip_client` 传入 `set_ip()`，R384 核验确认已具备、未改代码）。
- 退役：R363 的 `role-unconfirmed` / `ui-entry-chosen` / `ui-entry-pending` 首刷闸不再作门禁；`boot` 与切换分支清掉旧包残留标记。

### R263-3 历史归档对照（旧值不再作验收口径，防止下次修错）

| 项 | R383 及之前（历史归档） | R384 现行 |
|---|---|---|
| 主题仓版本 / 口径 | v1.0.49 / R373（再往前 v1.0.47 / R370、v1.0.38 / R347） | **v1.0.54 / R384** |
| AP SSID | `AP`（历史归档） | **`AP_WIFI`** |
| WDS SSID | `WDS_AP`（历史归档） | **`WDS-Z`** |
| 主机名 | `AP-<MAC>` / `WDS_Z-<MAC>` / `WDS_C-<MAC>` | **`AP` / `WDS-Z` / `WDS-K`** |
| `lan_proto` / `D_LAN_PROTO` | `dhcp_fallback`（AP 走 DHCP 客户端，`lan_fallback_check()` 无上级 DHCP 才**回落** `.241/22`） | **`static`**（当时口径三态静态落地，历史归档） |
| AP 加密 | `psk2` | **`psk2+ccmp`** |
| AP 双频 | 仅 2.4G 起（5G radio1 `disabled=true`） | **双频全开** |
| 本仓 `=y` 包数 | 238（R244）/ 233（R261）/ 229（R262~R264） | **232（R265 后，三份 `.config` 同数）** |

### R263-4 本仓这轮改了什么、没改什么（编译不报错的关键）

- **唯一必要动作不适用**：主题仓 R384 清单「两仓各同步 1 个文件 `nwrt/scripts/ci/ztjm-install-suite.sh` 的 4 条 `grep -qF` 断言」针对的是**带 `nwrt/` 接入层的两仓**。本仓干净版自 R221 已推倒该留档层，`build.yml` 13 步对 `nwrt/scripts/ci/` **零引用**（复核 D9 硬断言）、真解包器是 `tools/fetch-ztjm-clean.sh`，因此**本仓没有这个文件、不需要补**；补进去只会制造留档层污染。
- **本仓真正的编译门禁同步**：`tools/test-runtime-contract.py` 对装配树 `etc/config/ztjm` 的硬断言由 `option lan_proto 'dhcp_fallback'` 同步成 **`'static'`**（旧断言会把 v1.0.54 真包判红，接线步 `exit=1`）；桩内 `ZTJM_CFG` 形态一并同步。拉包 11 项关键件、严格最新链、包内 Version 交叉校验、B 三处防混存一律不动。
- **文档/清单/日志/首页/下载页**：`README.md`（首页）、`RELEASE_NOTES.md`（下载页正文口径）、`配置与模式清单.md`（唯一权威清单）、`变更日志.md`（唯一日志）四处按本节真值就地更新并追加本节；`tools/make-download-page.py` 的标红必读 / 模式表 / Release 正文 / Summary 同步 R384；`tools/test-download-page.py`、`test-doc-consistency.py`、`test-brush-contract.py`、`test-firmware-version.py`、`check-theme-r322-align.sh` 的口径断言同步，新增 `tools/test-theme-baseline-align.py` 硬护栏并接进全仓核验（现行 **28 自检桩**，按 SELFTESTS 真值动态取）与接线步复核。
- **不变量（一字未动）**：`build.yml` 13 步 / release 4 步、三份 `.config` 的 232 个 `=y`、6 份机型专属 BDF、3 份 DTS/绿灯归一、13 满速件、R262 包策略（不拉 PPP/VPN、文件传输插件、三机型全 LAN）、R260 编译当天系统时间、NTP `172.10.10.254`、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与 6 直链。

### R263-5 刷机后一次定死（验收命令串，来自主题仓 R384 清单）

```sh
uci get network.lan.proto; uci get network.lan.ipaddr; ip -4 addr show br-lan
cat /etc/ztjm/role; uci get system.@system[0].hostname
uci show wireless | grep -E 'ssid|key|encryption|mode|wds|disabled|htmode|hwmode|txpower'
wifi status; ip -br link; uci get uhttpd.main.index_page
grep -q ztjm-entry /www/index.html && echo 入口页OK
cat /etc/ztjm-pkgs-release; cat /var/log/ztjm-role.log | tail -30
```
判定：裸输 `http://172.10.10.241` 直接出 AP 界面；点「系统后台」输默认口令进 `admin.htm`；切 WDS 客后 `br-lan` 为 `.242/22`、根入口进 WDS 界面；`wifi status` 双频/仅 5G 与 `AP_WIFI`/`WDS-Z` 对应；`ZTJM_TAG` = 编译时主题仓最新 Release。

**边界如实**：本节为两仓源码/Release/清单逐行实读 + 离线实桩核验；未跑真实 1 小时 `make`、未实机复刷 v1.0.54 包；有线无线满速数值、信号格数、UI 丝滑、7×24 长稳、桥接长稳仍以实机为准，不替实机签字。

## 🔴 R265 · 编译失败修复：ECM 编译期依赖被 R261 精简掉（run34 三机型同挂 step11）

> 核验时间：2026-12-26。真值来源：Actions run `51872628641`（head `c000a0a` = R264）的 5 个 job 步骤结论、job 页 annotations；上游 `FlyFish-go/H3C-RT3000-Product-R1@ec46e0e` 的 `package/kernel/qca/qca-nss-ecm/Makefile` 逐行实读；本仓 step8 / step11 脚本与三份 `.config` 逐行实读。

### R265-1 失败现场（不猜）

| 项 | 实证 |
|---|---|
| 失败 run | **#34 / `51872628641`**，head `c000a0a`（R264 补丁已上传），2026-12-26T00:43:53Z |
| 失败步骤 | 三机型 build job（cucc_vs010 / cmcc_rax3000q / cmcc_mr3000d-ci）全部 **step11「编译依赖预置 + 满速/满格底线硬链（拒编掉档）」exit 1**；step12 `编译固件` / 13 / 14 全 skipped，release job skipped |
| 前 10 步 | **全绿**：含 step9 `[ztjm] 装机主题包 = v1.0.55 / 资产 = ztjm-suite_1.0.55-r1_all.ipk / 发现源=manifest / 权威=api / 版本交叉校验通过`、step10 接线全过 |
| 关键 annotation | `[fullspeed] 缺 1 个满速件，拒绝编出降速固件`；`[r29.24 repair] KEEP 缺失 kmod-qca-nss-ecm-standard（交 defconfig 收敛，不硬写）`；`[r29.24 repair] 关闭被拉回的协议 iptables / firewall / dnsmasq / odhcp6c` |
| 排除项 | **不是**主题仓 R384 / v1.0.55 拉包问题（step9 绿）、**不是** S96 接线（step10 绿）、**不是** R263/R264 文档与护栏补丁（那两轮只改 4 文档 + 桩，编译链零改动）、**不是** BDF/DTS/机型串用（`[local-assets]` 三条 notice 正常） |

> 版本消歧：文档 R263 节写的「v1.0.54 / R384」是 2026-12-25 核验时点值（历史锚点，非现行）；主题仓按流水线运行序号递增，**当时 CI 实拉 v1.0.55**（现行装机版本由 R408 权威 latest 动态追新决定）。本仓装机版本永远由 `/releases/latest` 权威 tag 决定、写进 `openwrt/files/etc/ztjm-pkgs-release`，**不进固件文件名**，R263 节的时点值不作版本号硬承诺；现行验收只认文末 R410 节。

### R265-2 根因链（上游 Makefile 与本仓口径撞车）

上游 `package/kernel/qca/qca-nss-ecm/Makefile` 第 33-41 行：
```sh
define KernelPackage/qca-nss-ecm/Default
  DEPENDS:=@(TARGET_ipq50xx||...) \
    +kmod-ipt-conntrack +iptables-mod-extra \
    +kmod-qca-nss-drv +kmod-br-netfilter \
    +kmod-pppoe +PACKAGE_kmod-qca-ovsmgr:kmod-qca-ovsmgr
```
`iptables-mod-extra` 本身依赖 `iptables +kmod-ipt-extra`（官方 packages feed / OpenWrt-21.02 包数据）。**R261** 把 `iptables` / `iptables-mod-extra` 等六项 `=y → is not set`、两项进 `MUST_OFF`，**R262** 固化「根本不拉取」；于是 step8 的 `make defconfig` 无法满足 ECM 的 `+iptables-mod-extra` 强依赖，**静默丢弃** `CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y` → `--repair` 只报 `KEEP 缺失 ...（交 defconfig 收敛）` 的 notice（此时已无第二次 defconfig，永远收敛不回来）→ step11 `ensure-fullspeed.sh` 的 13 件 NEED 仍硬查 ECM，只剩 12 件 → `die "缺 1 个满速件，拒绝编出降速固件"`。三机型同一上游树、同一 .config 策略，所以同时挂在同一步。

这是**真实编译门禁**（不是文档问题）：ECM 是 NSS 加速链核心，删断言放水会编出降速固件，不能那样「修」。

### R265-3 修法（编译期口径最小恢复，不放水、不启用防火墙）

| 文件 | 改动 |
|---|---|
| 三份 `.config` | `iptables`、`iptables-mod-extra`、`kmod-br-netfilter` 由 `is not set` → **显式 `=y`**，注明「ECM 编译期硬依赖，仅编译期；firewall 服务 / dnsmasq / iptables-mod-fullconenat 仍全关」；`=y` 包数 **229 → 232**（三份同数，实跑 `grep -c` 为准） |
| `tools/check-no-protocols.py` | `MUST_OFF` 移出 `iptables` / `iptables-mod-extra`（`--repair` 不再关 ECM 依赖）；`KEEP` 补 5 项 ECM 编译期依赖 `iptables / iptables-mod-extra / kmod-br-netfilter / kmod-ipt-extra / kmod-ipt-conntrack`，缺一拒出包 |
| `tools/ensure-fullspeed.sh` | **13 项满速件不增不减**；新增 ②c 段 ECM 依赖链 5 项硬校验，缺失时直接给出「defconfig 会丢弃 kmod-qca-nss-ecm-standard，上游 +iptables-mod-extra 链不可关」的可修提示，不再只报「缺 1 个满速件」 |
| `tools/test-package-policy.py` | 35 → **40 项**：三份 config 的 5 项依赖链、移出 MUST_OFF、进 KEEP 全部硬断言；R262 的 PPP/VPN 与文件传输负例一字未动 |
| `tools/check-theme-r322-align.sh` | 新增 **D42**（三份 config 三项 =y + ECM 在位 + firewall 仍关 + MUST_OFF 移出 + 满速链护栏 + 内联实跑包策略桩 + 四文档 R265 留档）；D41 现行包数断言 229 → 232 |
| `tools/test-theme-baseline-align.py` | 现行包数断言 229 → 232，兼记 232/229/238 历史值 |

**口径不歧义**：恢复的 3 项只作 ECM 编译期依赖，与 R262「4 项 ECM/NSS 硬依赖只编入内核模块、绝不拨号」同构；`CONFIG_PACKAGE_firewall`、`CONFIG_DEFAULT_firewall`、`dnsmasq*`、`iptables-mod-fullconenat` 仍全 `is not set`，**不启用防火墙服务、不开 DHCP/DNS**。用户 R261 拍板的「卸载防火墙/DNS、关闭 DHCP」口径不变。

### R265-4 不变量（一字未动）

`build.yml` 13 步 / release 4 步、6 份机型专属 BDF、3 份 DTS/绿灯归一、**13 满速件**、R262 其余包策略（PPP/VPN 全清单 + 6 隧道内核模块 + 文件传输插件 + 三机型全 LAN）、R249~R251 严格最新链、R260 编译当天系统时间、NTP `172.10.10.254`、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与 6 直链、**28 自检桩**（本轮只扩展既有桩的检查项，不新增桩/文件）。

### R265-5 重编验收（看这几行就够）

- step8：`[cfg] 编译包基线: 232 个 =y`；`[r29.24 repair]` **不再**出现 `KEEP 缺失 kmod-qca-nss-ecm-standard`（`luci-app-turboacc` 等上游无包定义的 KEEP 缺失仍属软诊断 notice，不是失败）。
- step11：`✅ ECM 编译期依赖链 5/5 在位` → `✅ 满速编译件 13/13 全在` → `✅ IPv6 =y 残留 0；=y 包数 232`；该步 exit 0，step12 `make -j$(nproc)` 真正起跑。
- 接线步：复核 `552+` 项 0 FAIL（含 D42），全仓核验 `611/0`、包策略桩 `40/0`、R263 护栏 `101/0`。

**边界如实**：上游 tarball `ec46e0e` 的 ECM Makefile 与官方 `iptables-mod-extra` 包数据逐行 + 本仓脚本/桩离线实证；**未跑真实 1 小时 `make`、未实机复刷**。`defconfig` 对 `+` 依赖的 select 行为以 CI 实跑为准；若上游哪天再改 ECM DEPENDS，D42 / 包策略桩 / ②c 段会先判红并给出具体包名，不会静默出降速固件。

## 🔴 R266 · 「要保证满速」落地：依赖闭包动态反查 + 零放水验收

> 核验时间：2026-12-26。真值来源：上游 `FlyFish-go/H3C-RT3000-Product-R1@ec46e0e` 的 `package/kernel/qca/qca-nss-ecm/Makefile` 逐行实读、R265 后三份 `.config` 逐行实读、本仓 `ensure-fullspeed.sh` 与板级自检桩临时树实跑。

### R266-1 「保证满速」在本仓的准确定义（不冒充实机签字）

| 层 | 保证什么 | 硬证据 |
|---|---|---|
| ① 满速件不删 | **13 个满速编译件一个不减**（NSS 数据面 / ECM / SSDK / wifi-meshmgr / ath11k 双固件 / NSS 固件 / ATH11K_NSS_SUPPORT / 内存档 / zram），`ensure-fullspeed.sh` ② 段逐项 `grep -qxF ...=y`，任一缺失即 `die` | R265 只动 `.config` 的 3 项依赖与 `MUST_OFF`，**没有删、改、放宽任何 13 件断言**；② 段原文一字未动 |
| ② 满格校准 | 6 份机型专属 BDF 逐字节注入 `files/lib/firmware/ath11k/`，① 段含 sha / 131156 B / 魔数 / 注入后回读 / 禁止 3000D-CI 与共用档串档 | ① 段逐字节硬校验，`|| true` 零放过 |
| ③ 内存档分口径 | 3000D-CI 走 DTS `#ifndef 256M` + `0x3b00000` + 专属 BDF 实物；另两机型硬要 `CONFIG_ATH11K_MEM_PROFILE_256M=y` | ②b 段，禁止误带 256M 档符号 |
| ④ **ECM 依赖闭包（本轮新增）** | 上游 ECM 的 `DEPENDS` 在**编译现场**被逐项反查成 `CONFIG_PACKAGE_*=y`，缺一即拒编并点名 | 见 R266-2 |
| ⑤ 不跑偏 | `firewall` 服务、`dnsmasq*`、`iptables-mod-fullconenat` 仍全 `is not set`；恢复的 3 项只作编译期依赖 | ②c 段 + ②d 段 `CONFIG_PACKAGE_firewall=y` 立即判红 |
| ⑥ 精简没误伤 | IPv6 编译项 `=y` 残留 0 | ③ 段 |

### R266-2 动态闭包：从上游 Makefile 读 DEPENDS，不再靠人脑记清单

上游 `package/kernel/qca/qca-nss-ecm/Makefile`（编译现场路径 `$GITHUB_WORKSPACE/openwrt/package/kernel/qca/qca-nss-ecm/Makefile`）：

```sh
define KernelPackage/qca-nss-ecm/Default
  DEPENDS:=@(TARGET_ipq50xx||TARGET_ipq60xx||TARGET_ipq806x||TARGET_ipq807x) \
	+kmod-ipt-conntrack +iptables-mod-extra \
	+kmod-qca-nss-drv +kmod-br-netfilter \
	+kmod-pppoe \
	+PACKAGE_kmod-qca-ovsmgr:kmod-qca-ovsmgr
endef
define KernelPackage/qca-nss-ecm-standard
  DEPENDS+=+PACKAGE_kmod-qca-mcs:kmod-qca-mcs
endef
```

`ensure-fullspeed.sh` 新增 **②d 段**：把 `DEPENDS:=` / `DEPENDS+=`（含续行）解析成
`+dep` 强依赖、`+PACKAGE_x:y` 条件依赖、`@(TARGET_...)` 目标条件，逐项反查 `.config`：

| 类别 | 实读结果（R265 后三份 `.config` 一致） |
|---|---|
| `@` 目标条件 | `CONFIG_TARGET_ipq50xx=y` 满足 |
| Default 5 个 `+` 强依赖 | `kmod-ipt-conntrack` / `iptables-mod-extra` / `kmod-qca-nss-drv` / `kmod-br-netfilter` / `kmod-pppoe` 全 `=y` |
| `standard` 条件依赖 | `+PACKAGE_kmod-qca-mcs:kmod-qca-mcs` 与 `+PACKAGE_kmod-qca-ovsmgr:kmod-qca-ovsmgr` 均为**自反条件**（前件未选中即不触发；上游树也无这两个包定义），不构成缺口 |
| `iptables-mod-extra` 链 | `iptables` / `kmod-ipt-extra` / `kmod-ipt-core` / `libip4tc` / `libxtables` 全 `=y`（官方 packages feed / OpenWrt-21.02 包数据） |
| ECM 本体 | `CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y` 在位 |

实跑输出：`[fullspeed] ✅ 满速依赖闭包闭合：ECM standard 强依赖 10/10 + 条件依赖 0/1 + iptables 链 =y（上游 Makefile 动态解析）`。

**为什么这是「保证」而不是「改绿」**：②c 是固定 5 项清单，②d 直接读编译现场的真实 Makefile —— 上游哪天新增一条 `+xxx` 依赖、改包名、挪目录，CI 当场指出 `xxx 未 =y`；Makefile 找不到也不跳过，退回内置最小闭包（10 项 + iptables 链）照查并给 warning，**绝不静默放过**。缺口一律 `::error::[fullspeed] 满速依赖闭包缺口：... → make defconfig 会丢弃 kmod-qca-nss-ecm-standard，拒绝编出降速固件（R266）`。

护栏实证（`tools/test-local-board-assets.py` 临时树真跑，零联网零编译）：
```
三机型 各：13/13 全过 + R266 满速闭包从上游 Makefile 动态反查闭合
负例A：关 iptables          → ②c 当场判红并点名
负例B：只缺 kmod-ipt-core   → ②d 闭包独占判红并点名（不在 ②c 5 项、不在 13 件）
RESULT: PASS (52 checks)
```
`tools/check-theme-r322-align.sh` 加 **D43** 静态护栏（②d 在位 / 桩含闭包正负例 / 四文档 R266 留档 / 13 满速件断言未放宽）。**`build.yml` 13 步、28 自检桩、79 核心文件、零新增文件** —— ②d 内嵌在既有 `ensure-fullspeed.sh`，step11 自动实跑。

### R266-3 重编与实机验收命令串（编译期能签字的 / 实机才能签字的，分开）

CI 绿（编译期硬保证，看这几行）：
```
[cfg] 编译包基线: 232 个 =y
[fullspeed] ✅ ECM 编译期依赖链 5/5 在位
[fullspeed] ✅ 满速依赖闭包闭合：...（上游 Makefile 动态解析）
[fullspeed] ✅ 满速编译件 13/13 全在
[fullspeed] ✅ IPv6 =y 残留 0；=y 包数 232
[fullspeed] ✅ 满速/满格底线已锁
```
step12 `make -j$(nproc)` 真正起跑、三套 UBOOT+SYS 出包，才算编译链交付完成。

刷机后核加速链（实机侧，本仓不替你签字）：
```sh
lsmod | grep -E 'qca_nss|ecm|ath11k|qca_ssdk'
dmesg | grep -E 'nss core 0 booted successfully|ECM init complete|NSS'
cat /proc/net/nss/stats | head -20
uci get ecm.global.acceleration_engine 2>/dev/null || echo 'ecm 配置按上游默认'
iperf3 -c <同网段对端> -t 3 -P 1 -J      # 对端先 iperf3 -s，测桥接段不是外网宽带
```
> 上游 `qca-nss-ecm.init` 的 shebang **故意多一个空格**避免 build 自动 enable、`START=19`；别拿「`/etc/init.d/qca-nss-ecm` 没 enable」当加速没生效的判据，看 `dmesg` 的 `ECM init complete` 与 `/proc/net/nss/stats` 转发计数。

再叠主题仓清单「刷完一次定死」验收串（`uci get network.lan.proto` / `br-lan` / `/etc/ztjm/role` / `wifi status` / `uhttpd.main.index_page` / 根入口页 / `/var/log/ztjm-role.log`），确认配置、界面、切换也在位。

### R266-4 如实边界（不冒充）

- 编译期能签字的是**链路与包基线到位**：13 满速件、ECM 依赖闭包、6 份满格 BDF、3 份 DTS 内存档 / 绿灯归一、IPv6 关门、232 个 `=y`、防火墙服务仍关。
- 历史实机实证（`assets/dl/README.md`）覆盖 **开机绿灯 + 有线 NSS/ECM 满速 + 2.4G 满格**（`nss core 0 booted successfully` / `ECM init complete`）；**5G 无线满速 / 无线 NSS 加速生效 / 7×24 长稳，历史上没有实机结论**（当时 ath11k 因 Q6 解析 BDF 崩溃、`WMI ready -110`，换通用 BDF 后仍待实机验证），不冒充。
- 本轮未跑真实 1 小时 `make`、未实机复刷；`defconfig` 对 `+` 依赖的 select 行为以 CI 实跑为准。上游若改 ECM DEPENDS，②d / D43 / 板级桩会先判红并点名具体包，不会静默出降速固件。

## 🔴 R267 · 修 run #35 三机型 `package/install` 静默失败（编译期依赖闭包回正 + V=s 诊断）

**问题**：#35（head `369b953`，R266 已生效）三机型 step9 拉 v1.0.55、step10 接线、step11 满速闭包全绿，step12 `make -j$(nproc)` 跑约 40 分钟后三机型同挂 `make -r world: build failed`。上游 `rules.mk:54` 的 `SUBMAKE` 在 `-j` + 静默下把子 make 的 stdout/stderr 吞掉（`include/toplevel.mk:216` 的 `WARN_PARALLEL_ERROR`），日志里只剩官方提示 `Please re-run make with -j1 V=s` —— **不是漏贴日志，是机制性静默**。

**根因链（两仓/上游逐行实证）**：

1. R262 把 6 个隧道内核模块（`kmod-gre / kmod-iptunnel / kmod-iptunnel4 / kmod-mppe / kmod-pptp / kmod-tun`）钉进 `MUST_OFF` + `ensure-deps.sh` 的 `PIN_OFF`，三份 `.config` 改 `is not set`；
2. `make defconfig` 为满足上游 NSS 依赖**仍拉回** `kmod-gre / kmod-iptunnel / kmod-pptp`（日志 `[r29.24 repair] 关闭被拉回的协议 ...`），`--repair` 随后强关且**不再跑 defconfig**；
3. 上游 `package/kernel/qca/qca-nss-clients/Makefile:97` 的 `KernelPackage/qca-nss-drv-pptp` 写死 `DEPENDS:=+kmod-qca-nss-drv +kmod-pptp`，同类 GRE/隧道子包同构 → 已编译 ipk 的 Depends 指向被强关、未编译的包；
4. `check-no-protocols.py` 头部 r29.x 历史注释早已写下同构结论：「即使 repair 关掉，luci ipk 的 Depends 仍指向它们 → package/install `satisfy_dependencies_for` 失败 → Error 255」；
5. 所有 `make[3] -C ... compile` 全跑完（176 项），最后 `make[2] package/install` 5 秒内静默失败 —— 正是 opkg 依赖校验阶段。三份 `.config` 同构，故三机型同挂。

**修法（本仓编译期，零运行期写入）**：

- 6 项恢复 `=y`，从 `MUST_OFF` / `PIN_OFF` 移出、进 `KEEP` 锁死；现行 `=y` 包数 **232 → 238**（与 #32 成功树 `789d741` 同值），`WARNING: your configuration is out of sync` 与「拉回又强关」形态消除；
- **用户拍板口径不变**：41 项用户态 PPP/VPN 插件、firewall / dnsmasq / DHCP 仍全 `not set`，这 6 项只是内核模块/编译期依赖，不启用任何拨号或 VPN 功能；
- step12 失败时按官方提示 `make -j1 V=s` 重跑并 `tail -200`，**以后编译失败直接看见真实错误**，不再空跑一轮；build 仍 13 步。

**不变量**：13 满速件 + R266 上游 Makefile 动态闭包、R265 ECM 依赖链 5 项、6 份机型专属 BDF、3 份 DTS/绿灯归一、R260 编译当天系统时间、NTP `172.10.10.254`、两条接线、编译期按模式固化配置（运行期不切换、不回灌）、产物批次命名与 6 直链，一字未动。

### R267-1 重编验收串

```
step8   [cfg] 编译包基线: 238 个 =y
        [r29.24 repair] 不再出现「关闭被拉回的协议 kmod-pptp / kmod-gre / kmod-iptunnel」
step11  ✅ 满速编译件 13/13 全在 + ✅ 满速依赖闭包闭合
step12  make[2] package/install 通过 → make -r world 正常收尾
step13  两包改名出包（UBOOT + SYS）
```
若仍失败，step12 的 `::error::[compile] 并行静默构建吞掉真实错误` 与 `-j1 V=s` 输出会给出首个真实错误行，按那行收口即可。

### R267-2 如实边界

离线逐行核验（上游 `rules.mk`/`toplevel.mk`/`package/Makefile`/`qca-nss-clients/Makefile` + 三份完整 job 日志 + #32 成功树对比）+ 全仓桩实证；未跑真实 1 小时 `make`、未实机复刷。`satisfy_dependencies_for` 是依据历史同构注释、上游 DEPENDS 与「compile 全过 / install 5 秒失败」形态给出的最强实证推断，最终以 `-j1 V=s` 输出为准；若它指向别的包，按真值再收口，不放宽 13 满速件与用户态 PPP/VPN 全关口径。

## 🔴 R268 · 三仓核验：6.18 缺件形态与 5.4 完整性补强（刷机即有界面/主题/配置/后台）

- **输入**：用户实机反馈 6.18 刷完「没有主题、配置、界面，也没有软件管理那个口」，要求核对 5.4 自己仓库、参考 6.18 的运行模式把它缺的补齐，保证 5.4 编好刷入后什么都有；并质疑主题仓安装包「才 16K」是否导致。
- **主题仓包体核验（v1.0.55 / 2026-12-26T00:43Z）**：`ztjm-suite_1.0.55-r1_all.ipk` = **165 KB**、`ztjm-suite-1.0.55-r1.apk` = **160 KB**；9.93 KB 是 `ztjm-install-offline.sh`（兜底安装器）、4.93 KB 是 `latest-release.json`（权威清单）。noarch 包只装 HTML/CSS/JS/脚本/uci-defaults，160KB 量级正常，**不是 16K，也不是缺件原因**。
- **6.18 缺件归属**：6.18 仓 `nwrt/config/common.seed:184-185` 显式 `# CONFIG_PACKAGE_luci-app-package-manager is not set` / `# CONFIG_PACKAGE_luci-light is not set`，`gen-config.sh` 第 7 段白名单只允许 `luci-app-ttyd` + `luci-app-filebrowser`，`flyfish-6.18-nss.seed:26` 断 luci 元包 → LuCI 无「软件管理/上传软件包」页，主题仓 R383 零命令安装无处落点。**这是 6.18 仓自己的包裁剪口径，不是主题仓**；主题仓 Makefile 仍逐项铺 34 项装机映射（含 `www/index.html`、`www/ztjm.html`、三份 `.htm`、`themes/ztjm/header.htm`）。
- **5.4 自己核验（线上 ca4c870）**：编译期 step9 `tools/fetch-ztjm-clean.sh` 把 ipk 全树解进 `openwrt/files/`（不走 opkg install），step10 `minimal-defaults.sh` 接 S96 + `test-runtime-contract.py --tree` 回读三触发点；三份 `.config` 的 `luci-app-opkg` / `luci-i18n-opkg-zh-cn` / `luci-app-filetransfer` / `cgi-io` / `uhttpd-mod-ubus` / `luci-base` / `luci-mod-*` / `luci-theme-bootstrap` 全 `=y` → **软件管理口与文件上传口本来就在**，且界面/主题/配置由编译期落地，不依赖用户手动安装，比 6.18 更稳。
- **真缺口（本轮补齐）**：R247 的 11 项关键件断言只覆盖 CSS/JS、配置、CGI、引擎、开机链，**没覆盖三份独立界面 `.htm`、根入口 `www/index.html`、登录页、`themes/ztjm/header.htm`**；KEEP 也没锁 `luci-app-opkg` / `cgi-io` / `luci-compat`。装配树少一页照样编译绿，下次精简也可能把软件管理口砍掉 —— 6.18 的形态在 5.4 是「护栏没覆盖」而非「已经缺件」。
- **R268 修法（只加护栏，不改包集合）**：① 接线步 `test-runtime-contract.py --tree` 的 ⑥ 段扩到与主题仓 34 项映射逐项对齐（47 条路径，S96 按软链判），缺一拒编（等效 6.18 接入主件 R347 门禁）；正例桩同步构造、新增「缺 AP 界面页」「缺根入口」两负例；解包器 11 项断言保持不变、老桩不退化；③ `check-no-protocols.py` 的 KEEP 补 5 项软件管理/上传/后台底座，锁死不许精简；④ 复核加 D45，四文档与 CHECKSUMS 同步。
- **不变量**：build 仍 13 步、三份 `.config` 的 `=y` 包集合一字未动（KEEP 只加断言）、R265/R266/R267 满速与依赖闭包、R260 编译当天系统时间、R259 VS010 恒绿、R253 LuCI 主题兜底、拉包权威 latest + 版本交叉校验、B 三处、编译期按模式固化配置（运行期不切换、不回灌）、产物命名与 6 直链全部不动。
- **刷机验收（VS010）**：裸输 `http://172.10.10.241` 出 AP 界面；`/cgi-bin/luci/` 有登录页且「系统 → 软件包」可上传；`ls /www/luci-static/ztjm/{ap,wds,admin}.htm`、`uci show ztjm`、`wifi status` 齐；`cat /etc/ztjm-pkgs-release` 的 `ZTJM_TAG` = 编译时最新 Release。
- **边界如实**：三仓线上源码树 / v1.0.55 资产大小与 34 项映射逐行实读 + 离线桩核验；主题仓 ipk/apk 包体 CDN 在本环境 403，未逐字节下载；未跑真实 `make`、未实机复刷 6.18 与 R268 产物。

## 🔴 R269 · 镜像内验收收口：为什么「拉包→编进固件」编译绿、刷机却什么都没有

- **用户追问**：主题仓安装包 165 KB / 160 KB、47 项映射齐，为什么拉过来编进固件后刷机「启动不了、界面主题配置全无」，能不能一次性修好。
- **结构性根因（这次钉死）**：编译期把主题包解包进 `openwrt/files/` 是**覆盖式文件落地，不是安装包安装**。主题仓 `package/ztjm-suite/Makefile` 的 `postinst` 开头就是 `[ -n "${IPKG_INSTROOT}" ] && exit 0` —— 编译进 `files/` 时 `IPKG_INSTROOT` 非空，6 个 `uci-defaults`、`ztjm-role enable`、`boot`、`refresh`、清 LuCI 缓存、`reload` **一条都不跑**；界面/主题/配置能不能出来，只取决于 ① 47 项静态文件有没有真进 rootfs 镜像、② 开机 S96 + 30 脚本 + hotplug 99 三触发点有没有起来、③ 34 脚本有没有把 `uhttpd.main.index_page` 单写掉。
- **反复这么久的机制原因**：R268 之前所有护栏（11 项关键件断言、运行期契约 `--tree`、34 项映射）**全部只查装配树 `openwrt/files/`**，R265~R267 的门禁也只查 `.config` / 满速件；**没有任何一条查编译产物 rootfs 镜像内**。所以「装配树齐 + 编译绿」与「镜像内齐」之间有一段无人值守的空档，缺页/掉链只能靠实机刷机才发现 —— 这就是每轮都要等你刷完再回报的根子。
- **R269 一次性修法（把验收挪到出包前）**：`make -j$(nproc)` 成功后、改名出包前，定位 `build_dir/target-*/root-*/` 并跑 `tools/test-runtime-contract.py --image <rootfs>`：逐项回读 47 条装机映射、S96 软链、6 个关键文件可执行位、34 根入口唯一写者真值、根入口分流、`lan_proto=static`。**缺一当场 `exit 1` 并打印具体路径**，问题不再留到实机。内嵌 step12，build 仍 13 步；离线桩带镜像内正例 + 缺 AP 界面页负例（748/0）。
- **不变量**：不改任何包集合、不动三份 `.config`、不动拉包/接线/编译链语义、不动主题仓与 6.18 仓；`uhttpd.main.index_page` 是开机由 34 脚本单写，编译期镜像内**不**硬断言其值（避免造假门禁）；镜像内 `/etc/config/network|system|wireless` 由上游 base-files 提供，也不误判「固件仓偷写」。
- **三仓归属再明确**：主题仓 v1.0.55 两包 165 KB / 160 KB、47 项映射齐，无缺件；6.18 仓「没有软件管理口」是它 `common.seed` 显式关 `luci-app-package-manager` / `luci-light` + `gen-config.sh` 白名单只放行 ttyd/filebrowser，属 6.18 仓自己的包裁剪口径，且改它会撞它自己的白名单门禁，本仓不越界；5.4 仓 `luci-app-opkg` / `luci-app-filetransfer` / `cgi-io` 全 `=y`，软件管理与上传口本来就在。
- **出包后怎么判**：step12 日志出现 `[image] 回读编译产物 rootfs：build_dir/target-*/root-*/` 且 `R269 镜像内 34 项装机映射 + 开机链可执行位 + 根入口真值全过` 才算可刷；刷机后裸输 `http://172.10.10.241` 出 AP 界面、`/cgi-bin/luci/` 有登录页与「系统 → 软件包」、`ls /www/luci-static/ztjm/{ap,wds,admin}.htm` 齐。
- **边界如实**：三仓线上源码树 + 主题仓 Makefile / Release 资产 + 5.4 workflow 逐行核验、离线桩实证；`build_dir` 的 rootfs 目录形态以 CI 真 `make` 实跑为准（找不到即停编并明确报错，不会静默放过）；未实机复刷 R269 产物。

## 🔴 R270 · 文件传输空声明根治 + 编译期硬校验接入 + 时间归属钉死

- **实机真值（run37 / `c455717` / 批次 `20261226-1733`）**：`uci get uhttpd.main.index_page`=`index.html`、`cgi_prefix`=`/cgi-bin`；`/www/luci-static/ztjm/{admin,ap,wds,login}.htm` 全在、`admin.htm` 含 8 处 `data-gauge` 与 1 处 `data-tool="speed"`；`iperf3`/`cgi-io`/`luci-app-opkg` 已装、`/usr/bin/iperf3` 在；根入口、ZTJM 界面、仿 UBNT 仪表盘、桥接测速、软件管理上传口**全部在位**，无线有线与绿灯也已实证正常。唯独 `opkg list-installed` 没有 `luci-app-filetransfer`、`/usr/share/luci/menu.d/` 没有它的菜单。
- **根因（本仓，逐行实证）**：`luci-app-filetransfer` 是 **ImmortalWrt 特有包**，官方 `openwrt/luci` 的 `openwrt-21.02 / 22.03 / 24.10 / master` 四个分支 `applications/luci-app-filetransfer/Makefile` **全部 404**。R262 把它与中文包写进三份 `.config` 的 `=y` 和 `check-no-protocols.py` 的 KEEP，是**空声明**：`make defconfig` 无包定义必丢弃；`--repair` 只打印 `[r29.24 repair] KEEP 缺失 luci-app-filetransfer（交 defconfig 收敛，不硬写）`（run37 三机型 annotation 各一条实证），而**其后已无第二次 defconfig**；且 `check-no-protocols.py` 在 workflow 里**只以 `--repair` 调用一次，无参数硬校验从未在 CI 真链上跑过** → 空声明一路静默出包。与 R269「装配树齐 ≠ 镜像内齐」同构的又一段验收空档。
- **修法（一次收口）**：
  ① 三份 `.config` 把两个不存在的空声明改回 `is not set`，改编官方 feed **真实存在**的 `luci-app-filebrowser`（`openwrt-24.10` 的 `LUCI_DEPENDS:=+luci-base`，极轻、无常驻 Go 服务，与低资源口径一致）；KEEP 同步换名，BEST 不含它；不编不存在的 `luci-i18n-filebrowser-zh-cn`（po 404），避免再造空声明。
  ② `check-no-protocols.py` 的 `UPSTREAM_OPTIONAL` 扩为 `{'luci-app-turboacc','kmod-iptunnel4'}` —— 这 2 项是 run37 实证的「上游无有效包定义、defconfig 必丢弃」形态，软放行；其余 KEEP 永远硬拦。
  ③ step8 在 `--repair` 之后**接一次无参数硬校验** `check-no-protocols.py .config`，对 defconfig 后的真 `.config` 核 MUST_OFF 与 KEEP，缺一当场 `exit 1` 打印包名。**build 仍 13 步、release 仍 4 步**，不新增 step。
- **系统时间「同步浏览器后又变回」的归属（本仓，设计行为，不是主题仓）**：R260 落 `etc/ztjm-build-stamp`（mtime = 编译当天当时，精确到分），上游 `S00sysfixtime` **每次开机**取 `/etc` 下最新文件 mtime 落地；`SOURCE_DATE_EPOCH` 编译时刻双保险。本仓三份 `.config` **不含 `CONFIG_PACKAGE_sysntpd`**（无 NTP 客户端服务），主题仓 `plugin-policy-5.4.conf` 的 `never sysntpd` 只是服务白名单、不产生写者；两仓源码**均无 `date -s` / 浏览器时间同步写者**。所以「重启后回到编译当天」= 本仓 R260 的既定口径（用户明确要求「编译出来的固件系统时间是编译当天」），无需改链（**历史归档·R270 当时口径，不是现行**；R419 起允许同步浏览器时间、同步后不回弹，见文末 R419 节）；若**不重启、运行期几分钟内**变回，贴 `date '+%F %T %Z'; cat /etc/ztjm-build-stamp; logread | grep -iE 'ntpd|date|time'` 再判，本轮不凭猜改。
- **不变量**：13 满速件 + R266 上游 Makefile 动态闭包、R265 ECM 依赖链、6 份 BDF、3 份 DTS/绿灯、R260 编译当天时间、R269 镜像内 47 项回读、拉包权威 latest、批次命名、编译期按模式固化配置（运行期不切换、不回灌）、三份 `.config` 的 MUST_OFF 口径，一字未动。
- **验收**：step8 出现 `[check] ✅ MUST_OFF ... ｜MUST_KEEP ... 全在位` 且不再有 `KEEP 缺失 luci-app-filetransfer`；刷机后 `opkg list-installed | grep filebrowser` 有 `luci-app-filebrowser`、`ls /usr/share/luci/menu.d/` 有 `luci-app-filebrowser.json`，LuCI 后台出现文件浏览/上传页。
- **边界如实**：三仓线上树、run37 annotation、官方 luci 四分支 Makefile 与 `.config`/护栏/桩逐行核验，离线桩全过；`luci-app-filebrowser` 的实际菜单路径与上传行为以 CI 真 `make` + 实机为准（`LUCI_DEPENDS:=+luci-base` 已实证，无常驻服务）。未跑真实 1 小时 `make`、未实机复刷 R270 产物。

## 🔴 R271 · 两仓复核收口：R270 上传实证 + 主题仓 R393/R394 提前兼容 + 运行期开销真值

- **本仓上传实证（线上 `76e64a8`）**：与 R270 目标核心 **79 文件逐字节一致、0 差异**，CHECKSUMS sha 对上；根目录 `.md` = 4、全仓 sha 清单 = 6、顶层无说明/待补清单/校验副本 → 上传成功、无污染。最新 run 仍是 **#37**（`c455717`，批次 `20261226-1733`），**R270 尚未重编**：`luci-app-filebrowser=y` 已进三份 `.config`、进 KEEP、step8 `--repair` 后接无参数硬校验，但固件里目前还没有这个包，需 Run workflow 才生效。
- **主题仓现状（HEAD `343c45f`）**：唯一日志已到 **R394**（R392 高级后台皮 / R393 装包冲突根修 + CN/上海时区 + 时间不回弹 + AP+MAC / R394 6.18 ucode 零归一 + 无线配置兜底），但 **`/releases/latest` 仍是 v1.0.56**（R386/R387 时代包）。本仓 step9 走权威 latest tag，下次编译拉的仍是 v1.0.56；R392~R394 的修复要等主题仓推 `v*` 发版才拿得到。R394 明确「5.4 仓仍零脚本覆盖」「6.18 主件本轮未改」，**两仓不需为 R394 新增动作**。
- **🔴 唯一待补（本仓，提前修，否则主题仓一发新版就挂）**：R393 起合包 `Makefile` **删除 `/www/index.html` 装机条目**（`check_data_file_clashes` 与 luci-base 冲突根修），改由「接线主件解包后从随包模板 `usr/lib/ztjm/ztjm-entry-index.html` 补写」（主题仓 `firmware-integration/5.4/nwrt/scripts/ci/ztjm-install-suite.sh:226-231`）。**本仓没有 `nwrt/` 接入主件**，而 R268/R269 的 `R268_MAP` 硬断言 `www/index.html` 在装配树与镜像内 → 一拉 R393+ 新包，step10 `--tree` 与 step12 `--image` 必判红，且刷机后根入口先落 luci-base 原生页、要等 34 脚本开机补。
  - **R271 修法**：`fetch-ztjm-clean.sh` 解包完成后、R247 关键件断言前加**入口页只补缺**——模板存在则对 `files/www/index.html` 与 `files/www/ztjm.html` 只在缺/不含 `ztjm-entry` 时从模板复制，随后硬核根入口指向分流 CGI。与主题仓 33/34/postinst/引擎四层同口径；**纯编译期静态资源落地，零 uci、零服务、零运行期写者**，配置仍 100% 归主题包。老包（v1.0.56 自带合规 index.html）零动作，零回归。
  - 解包桩同步带随包模板、加 3 条断言（补写段在位 / 根入口落地且指向 CGI / 11 项关键件不退化），19 形态 39/0。
- **「界面点啥快速响应、丝滑、不卡顿、资源占用低」的编译期与运行期真值（可实证部分）**：
  - 本仓三份 `.config` 现行 **237 个 =y**；用户态 PPP/VPN 41 项、`firewall`/`dnsmasq*`/`odhcp6c` 全 `not set`；`luci-app-filebrowser` 是 `LUCI_DEPENDS:=+luci-base` 的纯 Lua/JS 页，**无常驻 Go 服务**；`iperf3` 仅在主题界面点测速时由 `ubus ztjm.speed` 单次 3 秒调起；`zram-swap` 93 MB 交换；NSS/ECM 硬件加速链 13 满速件 + 6 份机型专属 BDF 全部硬链在位。
  - 主题包运行期：`ztjm.js` 仍是**全页唯一** `setInterval(beat,1000)`（R291 口径），取数走链式 `setTimeout(pull, pollMs=5000)` + `inflight` 闸 + `document.hidden` 停表，杜绝请求堆积；33/34 是 uci-defaults 一次性、hotplug 99 事件触发不常驻；R393 时间同步只挂 `DOMContentLoaded` 监听、**零新增定时器/常驻**；`plugin-policy-5.4.conf` 的 `svc_off` 14 项停 cron/umdns/mdnsd/odhcpd/collectd/sqm/adblock 等，`never` 白名单保 rpcd/uhttpd/sysntpd/dropbear/network 必需件。
  - **边界如实**：点击响应时延、UI 丝滑、长时间不卡不死机是**实机运行期质量目标**，编译期只能保证包集合与链路到位，不替实机签字。主题仓 R394 记录的「AP 界面很卡」是 **6.18 ucode 模板缺失**导致请求异常叠加 13 段取数降级，5.4 是 Lua LuCI 形态不同、且 R392 已把 `mediaurlbase` 归一到 `/luci-static/ztjm`；刷完按验收串实测再定。
- **不变量**：build 13 步 / release 4 步、R270 的 step8 硬校验、R269 镜像内 47 项回读（断言不放宽，靠编译期补页满足）、R265/R266/R267 满速与依赖闭包、R260 编译当天时间、R259 VS010 恒绿、三份 `.config` 的 237 包基线、批次命名、6 直链，一字未动。
- **验收**：Run workflow 后 step9 出现 `✅ R271 从随包模板补入口页`（新包形态）或零动作（v1.0.56 老包形态）+ `✅ R271 根入口页指向分流 CGI`；step8 `[check] ✅ MUST_OFF…｜MUST_KEEP… 全在位`；step12 `[image] 回读编译产物 rootfs` 全过；刷机后 `opkg list-installed | grep filebrowser` 有 `luci-app-filebrowser`、`/usr/share/luci/menu.d/luci-app-filebrowser.json` 在、LuCI 出现文件浏览/上传页，裸输 IP 仍是 ZTJM 分流入口。
- **边界如实**：两仓线上树、主题仓唯一日志 R392~R394 / Makefile install 段 / 5.4 主件 226-231 行 / `plugin-policy-5.4.conf` / `ztjm.js` 定时器逐步实读，离线桩全过；主题仓 v1.0.57+ 包体尚未发布，R271 是按 R393 源码口径做的**提前兼容**，新包形态以实际发版为准。未跑真实 1 小时 `make`、未实机复刷 R271 产物。

## 🔴 R272 · 测速链编译期闭环 + 主题嵌入成功实证收口

- **测速软件「没看到」的真相**：`iperf3` **已装且实机可证** —— 用户 TTL 日志 `opkg list-installed` 里的 `iperf3 - 3.10.1-1`、`/usr/bin/iperf3`、`CONFIG_PACKAGE_iperf3=y` 三份 `.config` 全在、R270 起进 KEEP 且 step8 无参数硬校验锁死。它是**命令行二进制，不是 LuCI 菜单/软件管理里的「测速软件」**，所以在系统后台找不到图标。
  - **真正入口**：裸输 IP → ZTJM 分流 → 登录 → **系统后台（admin.htm 第 76 行 `data-tool="speed"`「测速」按钮）** → `ubus ztjm.speed` → 引擎 `speed_once()` → `iperf3 -c <对端> -t 3 -P 1 -J` → `jsonfilter` 取 `bits_per_second` → 显示 Mbps。ACL 组名不符时由 `/cgi-bin/ztjm-role?speed=1` 兜底（1.2 秒超时），ubus 优先、CGI 兜底双通道。
  - **唯一成立条件（主题仓 R300 设计口径）**：**对端运行 `iperf3 -s`**。两端 IP 互通且无防火墙拦截（本仓 firewall 全关）。否则界面明确报原因「请确认对端已运行 iperf3 -s」，**绝不编造 Mbps**。测的是本端↔对端无线桥接链路，不是外网宽带速度。
  - 两台都刷本固件时，在其中一台 TTL 跑 `iperf3 -s`（标准 iperf3 单二进制同时支持 -s/-c），另一台点「测速」即可，无需装任何额外包。
- **R272 修法（把「保证」从实机挪回编译期）**：`test-runtime-contract.py` 的 `check_image()` 新增 **R272 七环硬回读**——`/usr/bin/iperf3` 可执行、`jsonfilter` 可执行、引擎 `speed_once()` + `iperf3 -c`、rpcd `ztjm.speed` 方法、`ztjm.json` ACL 放行、CGI 测速兜底分支、`admin.htm` 「测速」按钮；离线桩构造对应固件侧二进制与四环专用途内容，新增「删 `/usr/bin/iperf3` → 判红」负例。step12 `--image` 输出改为「R269 镜像内 34 项装机映射 + 开机链 + R272 测速链七环全过」。**包集合、build 13 步、零运行期写者一字未动**，只是验收口径补齐。
- **主题是否确实拉取、嵌入成功：是，五段独立实证**：
  ① step9 annotation `装机主题包 = v1.0.56 / 资产 = ztjm-suite_1.0.56-r1_all.ipk / 权威=api / 版本交叉校验通过 / 解包 1 个 / files 已清空防混存`；
  ② 实机 `cat /etc/ztjm-pkgs-release` → `ZTJM_TAG=v1.0.56`、`ZTJM_AUTH_TAG=v1.0.56`、`ZTJM_UNPACKED=1`；
  ③ 实机 `uci get uhttpd.main.index_page`=`index.html`、`cgi_prefix`=`/cgi-bin`（34 根入口唯一写者开机生效）；
  ④ 实机 `/www/luci-static/ztjm/{admin,ap,wds,login}.htm` 全在、`admin.htm` 8 处 `data-gauge` + 1 处 `data-tool="speed"`、`/www/index.html` 与 `/www/ztjm.html`、CGI 三件齐；
  ⑤ R269 镜像内 47 项回读在 #37 出包前通过（能出包即全过）。
  → **有主题、有界面、有设置、有配置、有取数、有开机收敛链**，且实机 TTL 已证 `wlan0`/`wlan1` 双频 UP 入桥、`172.10.10.241/22`、绿灯、ECM/NSS 起。
- **后续能正常使用的唯一前提**：主题仓 HEAD 已到 R394、但 `/releases/latest` 仍是 **v1.0.56**；R393 起合包删了 `/www/index.html` 装机条目（装包冲突根修）。**线上 `76e64a8` 还是 R270，必须传 R271+R272 包**，R271 的「入口页只补缺」才会在主题仓推 v1.0.57 时让 step10/step12 不判红。R271/R272 未重编前，固件里仍没有 `luci-app-filebrowser`（R270 的改编包），文件浏览/上传页要 Run workflow 后才有。
- **实机验收串（TTL，不依赖浏览器即可证明测速链活）**：
```sh
iperf3 --version; command -v jsonfilter
ubus call ztjm speed '{"ip":"172.10.10.242"}'
/usr/sbin/ztjm-role speed 172.10.10.242
grep -c 'data-tool="speed"' /www/luci-static/ztjm/admin.htm
cat /etc/ztjm-pkgs-release | grep ZTJM_TAG
```
  对端先跑 `iperf3 -s`；返回 `{"ok":true,...,"mbps":...,"tool":"iperf3","secs":3}` 即整链打通。返回 `ok:false` 且提示对端未开 -s，是**设计内的明确报错**，不是固件缺陷。
- **不变量**：237 个 `=y`、R270 step8 无参数硬校验、R271 入口页只补缺、R269 镜像内 47 项回读（断言不放宽）、R265/R266/R267 满速与依赖闭包、R260 编译当天时间、R259 VS010 恒绿、批次命名、编译期按模式固化配置（运行期不切换、不回灌），一字未动。
- **边界如实**：三仓源码树、主题仓 `ztjm.js` R300 段 / 引擎 `speed_once()` / rpcd / ACL / CGI / `admin.htm` 逐行核验 + 离线桩 827/0；未跑真实 1 小时 `make`、未实机复刷 R272 产物；「点啥都丝滑、长稳不卡」仍是实机运行期质量目标，编译期只保证包集合与链路到位。

## 🔴 R273 · WDS 主/客点测速用法 + 三仓互相核验（只修本仓，另两仓给意见）

### 一、测速怎么用：界面侧**不需要任何设置**

主题仓现行三套界面（`admin.htm` / `wds.htm` / `ap.htm`）第 77 行**各自都有** `data-tool="speed"` 的「测速」按钮、`data-tool-out` 结果区，三页共引同一份 `ztjm.js`；`wireTools()` 按 `[data-tool]` 绑定，点 `speed` 直接调 `speedOnce()`。R395 把 `boot()` 拆成 10 段 `safeStep`，任一段抛错后续 `wireTools` / `pull` 照常挂上。

链路（R300 口径，主题仓源码逐行实证）：
```
WDS 主/客界面「测速」→ ubus ztjm.speed（1.2s 无回走 /cgi-bin/ztjm-role?speed=1 兜底）
→ 引擎 speed_once() → iperf3 -c <对端> -t 3 -P 1 -J → jsonfilter 取 bits_per_second → Mbps
```
- **IP 不用填**：引擎 `speed_peer_ip()` 按角色自动取对端 —— `client` → `ip_master`，其余 → `ip_client`，即 **WDS 主或客点都是测同一条桥接链路**，IP 框留空即可。
- **ACL**：`ztjm.json` 的 `luci-session` / `ztjm-role` 两组都放行 `ztjm.speed`；组名不符由 CGI 兜底。
- **固件侧**：`iperf3 - 3.10.1-1` 已装、`/usr/bin/iperf3` 可执行、`jsonfilter`/`curl`/`rpcd`/`uhttpd-mod-ubus` 全 `=y`，三份 `.config` 与 KEEP 锁死；`iperf3` 只在点测速时单次 3 秒单流调起，**无常驻、零新增定时器**。

**唯一条件（不在本仓职责内）**：**对端运行 `iperf3 -s`**。iperf3 是 C/S 协议，本机是客户端、对端必须监听；主题包 R300 明确「工具缺失或对端没开服务端 → 明确报原因，绝不编造 Mbps」。想「主或客都可以点」，就**两台各开一次服务端**（TTL/SSH 各一条，重启后需重跑）：
```sh
iperf3 -s -D        # 两台 VS010 各跑一次；空闲时阻塞在 accept，CPU 0%、内存约 1MB、不占带宽
```
只开一台时，另一台点测速能出速度、开服务端那台点会报「对端未运行 iperf3 -s」。TTL 直接验整链（不依赖浏览器）：
```sh
ubus call ztjm speed '{"ip":"172.10.10.242"}'
/usr/sbin/ztjm-role speed 172.10.10.242
```
返回 `{"ok":true,...,"mbps":...,"tool":"iperf3","secs":3}` 即打通。

### 二、本仓 R273 修了什么（编译期验收口径，包集合零改动）

`test-runtime-contract.py` 的 `check_image()` 从 R272 的「只核 admin.htm 按钮」扩到 **admin/wds/ap 三页按钮 + `ztjm.js` 的 `speedOnce`/`wireTools`/`ubus ztjm.speed` 绑定 + 引擎 `speed_peer_ip()` 主/客双向**，新增「删 WDS 页按钮 → 判红」负例；`iperf3 -s` 服务端条件**只作只读诊断打印、不判红**（运行期服务/脚本归主题包，本仓不越界写 init.d）。step12 `--image` 输出改为「R269 镜像内 34 项装机映射 + 开机链 + R272/R273 测速链（三页按钮/主客双向）全过」。

**不变量**：237 个 `=y`、R270 step8 无参数硬校验、R271 入口页只补缺、R269 镜像内 47 项回读（断言不放宽）、R265/R266/R267 满速与依赖闭包、R260 编译当天时间、R259 VS010 恒绿、build 13 步 / release 4 步、批次命名、编译期按模式固化配置（运行期不切换、不回灌），一字未动。

### 三、三仓互相核验结论（2026-12-26 线上逐字节）

| 仓 | HEAD | 核验 |
|---|---|---|
| 本仓 5.4 | `6314a3b` | 与 R272 目标 **79 核心文件逐字节一致、0 差异**，CHECKSUMS sha 对上；根目录 `.md`=4、sha 清单=6、顶层无说明/清单副本 → 上传成功无污染。本轮 R273 是唯一待补（验收口径） |
| 主题仓 | `ea471f7` | 唯一日志已到 **R396**：5.4 主件补写前置（147 行 < `MISS=0` 148 行，R393 遗留真缺口已修）、`verify-firmware-integration.sh` MAP 删 `www/index.html`、R395 三页文件传输入口/`boot()` 十段容错/双重零归一、R393 装包零 clash + CN + 上海时区 + AP+MAC。R396 明确「**5.4 仓仍零脚本覆盖**」，与本仓无 `nwrt/` 接入层一致 |
| 6.18 仓 | `8075cc8`（`h3c-magic`） | 主件仍是 `28e2f720…`、**无 R393 补写块**、`ci-gate.sh` 至少 3 处锚旧 sha、`CHECKSUMS` 旧值；R394/R395/R396 的 6.18 侧修复尚未随主件落地 |

**编译能否成功**：本仓 `6314a3b` + R273 可以（R271 的入口页只补缺让老包 v1.0.56 与新包 R393+ 两种形态都过 `step10 --tree` / `step12 --image`）；主题仓 `/releases/latest` **仍是 v1.0.56**，step9 走权威 latest tag，拉不到 R393~R396 的新口径，但**老包形态不会判红**。

### 四、给另两仓的修复意见（本仓不越界）

**主题仓**：
1. **推 `v*` 发版**：R393~R396 已落地源码但 latest 仍 v1.0.56，两固件仓拉新包重编才能拿到「零 clash 装包 / CN / 上海时区 / AP+MAC / 文件传输入口显示 / boot 容错 / 装后自愈」。
2. **「刷机后点测速就出速度」需拍板一处**：若不想每台手工 `iperf3 -s -D`，可在既有触发点（`S96ztjm-role` / hotplug 99 / `ztjm-entry`）幂等拉起 `iperf3 -s -D`（空闲零 CPU、约 1MB 内存），或由 `ztjm-role speed` 分支按需探测自启。**但这与 R395「零新增定时器、零常驻」不变量冲突**，须同步修第 103 项护栏 `verify-r395-ui-smooth.sh` 与 `plugin-policy-*.conf` 的 `svc_off` 口径；不改则保持 R300 现状，在测速按钮旁提示「对端需 iperf3 -s」即可。**本仓不写任何 init.d / 服务脚本**。
3. 5.4 主件副本只是仓内归档实桩，不用为本仓再改。

**6.18 仓**：按 R396 交付说明覆盖 `nwrt/scripts/ci/ztjm-install-suite.sh` 为 **`95d4673f1a404e3c053fdbfef3486a0cae34fcfe8fb6a86566a471c07a8691a1`**（含补写块前移到 `MISS=0` 之前），照 R349 同步 `ci-gate.sh` **6 处** sha 锚点（现至少 227/296/338 行仍锚 `28e2f720…`）、重算 `CHECKSUMS.sha256`、跑门禁。否则主题仓一发新版（包不含 `www/index.html`），6.18 接线步清单先判「缺 www/index.html」直接 `die` 拒编 —— 与本仓 R271 提前兼容的是同一个坑。

### 五、验收

```
复核 642 OK / 0 FAIL（D50）· 全仓 612/0（76 文本 / 37810 行 / 28 自检桩）
运行期契约桩 908/0（正例 + 7 装配树负例 + R269/R272/R273 镜像内正/负例）
sha256sum -c 79 OK · 线上 6314a3b + 本包 = 目标 79 核心文件逐字节一致
```
刷机后：WDS 主/客界面点「测速」，对端 `iperf3 -s` 在跑即出真实桥接 Mbps；`uci get uhttpd.main.index_page`=`index.html`、`cat /etc/ztjm-pkgs-release | grep ZTJM_TAG` 与编译时 latest 一致；`opkg list-installed | grep -E 'iperf3|filebrowser'` 两件齐。

**边界如实**：三仓线上树、主题仓唯一日志 R392~R396 / 12 份页面副本 / `ztjm.js` / 引擎 / rpcd / ACL / CGI / Makefile install 段 / 两主件 / `verify-firmware-integration.sh` 逐行核验，离线桩 908/0；主题仓 v1.0.57+ 包体尚未发布，`www/index.html` 与三页按钮在实发包的形态以 `/releases/latest` 为准（三页按钮自 R300 起全副本在位、远早于 v1.0.56，源码级强证）；未跑真实 1 小时 `make`、未实机复刷 R273 产物。「点啥都丝滑、长稳不卡」仍是实机运行期质量目标，编译期只保证包集合与链路到位。

## 🔴 R274 · run38 step8 判红收口：本仓护栏口径修复（主题仓零责任）

### 一、失败归属：是咱仓库修，不是主题仓

失败在 **step8 配置装配**的 `check-no-protocols.py` 无参数硬校验（R270 新增），`exit 1` 两条：
```
Error: [r29.5] 缺 luci-app-filebrowser：KEEP 基线包丢失
Error: [r29.5] 缺 kmod-iptunnel4：KEEP 基线包丢失
```
前置 `[repair] ✅ 仅关协议 29 项；KEEP 缺失 3 项交 defconfig 收敛` 说明 `make defconfig` 把 3 项从 `.config` 收敛掉了，repair 只给 notice、后面已无第二次 defconfig；无参数复核随即把其中 2 项判红。**主题包是 step9 才拉的 ipk，完全不参与 `.config` 选包 / KEEP 判定**，零责任；6.18 仓同理。

**真因是 R270 的放行条件过严**：`if n in UPSTREAM_OPTIONAL and HAVE and n not in HAVE` 只覆盖「上游树无包定义」一种形态：
- `luci-app-turboacc`、`luci-app-filebrowser`：QSDK 5.4 的官方 luci feed 无定义（ImmortalWrt 特有页 / 24.10 才进官方 feed），defconfig 静默丢弃 → 被 `n not in HAVE` 放行，日志第 140 行 Notice 即此；
- `kmod-iptunnel4`：**包定义存在于 `tmp/.packageinfo`**，但仍被 `make defconfig` 依赖收敛丢弃 → 不满足 `n not in HAVE` → 误判成「KEEP 基线包丢失」；
- `luci-app-filebrowser` 根本不在白名单 → 直接进 hard。

#37（R267 时代、尚无无参数硬校验）已是同形态并成功出包、刷机可用；R270 把硬校验接在 `--repair` 后，第一次在真链暴露这个历史静默收敛形态。**不是新引入的编译缺陷，是护栏口径没跟上 defconfig 形态**。

### 二、本仓 R274 修了什么（护栏口径，包集合零改动）

- `check-no-protocols.py`：`UPSTREAM_OPTIONAL` 扩到 **3 项**（`luci-app-turboacc` / `kmod-iptunnel4` / `luci-app-filebrowser`），判定改 `if n in UPSTREAM_OPTIONAL and HAVE` —— **HAVE 非空仍硬性要求**（证明 defconfig 真跑过、离线单测不误放行），白名单仍显式列举、不放宽到任意 KEEP 项。放行 notice 改 `[r29.65ae/R274]` 明确「被上游 defconfig 自动收敛丢弃」；`[check]` 输出加 **「可选放行 N（上游 defconfig 自动收敛）」**，数值不歧义。
- `test-package-policy.py` 41→**48 项**：新增「HAVE 非空 + 白名单项被收敛 → 软放行不判红」正例、「HAVE 非空但非白名单 KEEP 项（iperf3）缺失 → 仍判红」负例；原有「离线无 HAVE 删 filebrowser → 判红」负例零回归。
- 复核 **D51**、四文档本节、CHECKSUMS 同步。
- **不变量**：三份 `.config` 一字未动（237 个 `=y` 基线、`kmod-iptunnel4=y` 与 `luci-app-filebrowser=y` 声明保留，由 defconfig 自行收敛）、`KEEP` 54 项不删、`MUST_OFF` 60 项全关、R265/R266/R267 满速与依赖闭包、R270 step8 硬校验位置、R271 入口页补写、R272/R273 测速链、R260 编译当天时间、R259 VS010 恒绿、build 13 步 / release 4 步、编译期按模式固化配置（运行期不切换、不回灌），全部不动。

### 三、三仓互相核验（2026-12-27 线上逐字节）

| 仓 | HEAD | 核验 |
|---|---|---|
| 本仓 5.4 | `3b90381` | 与 R273 目标 **79 核心文件逐字节一致、0 差异**、根目录 `.md`=4、sha 清单=6；本轮 R274 是唯一待补 |
| 主题仓 | `d43c66c` | **已发 `/releases/latest` = v1.0.60**，唯一日志到 **R402**（R401 修合包 Makefile `missing separator`、R402 两后台合一）；R393~R396 的装包零 clash / 补写前置 / 装后自愈 / CN 上海时区 / AP+MAC / 文件传输入口 / boot 十段容错全部在源码与发版包里。R402 明确「两仓文件零改动」 |
| 6.18 仓 | `1d0ae47` | 主件仍是 `28e2f720…`、`CHECKSUMS` 同值，R396 要求的 `95d4673f…` 未同步 |

**编译能否成功**：本仓 `3b90381` + R274 后 step8 三项全部软放行、其余 KEEP 54 项仍硬拦；step9 拉 **v1.0.60**（R393+ 形态，包不含 `www/index.html`），R271 的「入口页只补缺」正好生效 → step10 `--tree` / step12 `--image` 不判红。主题仓 v1.0.60 的合包 Makefile 已由 R401 补 TAB，`missing separator` 不会重现。

### 四、给另两仓的修复意见（本仓不越界）

**主题仓**：
1. **`ZTJM_FILETRANSFER_PATHS` 与本仓实际包名不匹配**：现行 3 条候选全是 `/cgi-bin/luci/admin/system/filetransfer`（`luci-app-filetransfer` 的路径），而 QSDK 5.4 官方 luci feed 无此包、本仓 `luci-app-filebrowser` 即使有定义也不落这三条路径 → `bindFileTransfer()` 探测全 404，R395 加的「文件传输」入口永不显示。建议补候选 `/cgi-bin/luci/admin/system/package-manager`（本仓 `luci-app-opkg=y`，软件管理页自带上传软件包）或 `/cgi-bin/luci/admin/system/filebrowser`，并同步第 103 项护栏 `verify-r395-ui-smooth.sh` 的路径清单。**这是主题仓界面层，本仓不改 JS**。
2. v1.0.60 已发版，无需再推；R402 的「单一后台 + mode/adv 双页签」刷机后按验收串确证。

**6.18 仓**：主件仍锚 `28e2f720…`。若拉 v1.0.60（不含 `www/index.html`），其接线主件 `MISS=0` 清单仍含该路径且**补写块未前移**，会重演 R393 遗留真缺口直接 `die` 拒编。建议按 R396 交付说明覆盖 `nwrt/scripts/ci/ztjm-install-suite.sh` 为 **`95d4673f1a404e3c053fdbfef3486a0cae34fcfe8fb6a86566a471c07a8691a1`**、同步 `ci-gate.sh` 6 处 sha 锚点、重算 `CHECKSUMS.sha256`、跑门禁。主题仓 R402 说「6.18 主件 sha 未动」，若确有后续主件变更，以主题仓 `firmware-integration/6.18/` 现行副本 sha 为准。

### 五、验收

```
复核 648 OK / 0 FAIL（D51）· 全仓 612/0（28 自检桩）
包策略桩 48/0（含 HAVE 非空正/负例）· 运行期契约桩 908/0 · sha256sum -c 79 OK
线上 3b90381 + 本包 = 目标 79 核心文件逐字节一致
```
Run workflow 后盯 step8：`[check] ✅ MUST_OFF 60 全 not set｜MUST_KEEP 54 全在位｜可选放行 3（上游 defconfig 自动收敛）｜…`；step9 `装机主题包 = v1.0.60`、出现 `✅ R271 从随包模板补入口页`；step12 `[image] 回读编译产物 rootfs` + `R272/R273 测速链（三页按钮/主客双向）全过`。

**边界如实**：三仓线上源码树、主题仓唯一日志 R396~R402 / `ztjm.js` 候选路径 / Makefile install 段、本仓 `check-no-protocols.py` 与 workflow step8 逐行核验 + 离线桩 48/0、908/0；v1.0.60 包体 CDN 在本环境 403 未逐字节下载，装机形态按主题仓源码与 R401 修复记录交叉核验；未跑真实 1 小时 `make`、未实机复刷 R274 产物。

## 🟢 R406 · 六段式命名采纳（唯一现行命名）

> 采纳 6.18 仓 `6.18固件仓-R406-六段式命名修复包.zip` 送来的命名部件；本仓为 5.4 侧同款落地。
> 历轮 R237/R252 的 `<机型>+5.4+24.10+<批次>+<大小标识>-UBOOT.ubi / -SYS.ubi`、`<大小标识>.zip`、`-factory.ubi` 一律 **历史归档、非现行命名**，正文保留作证据链。

`<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>`

| 段 | 5.4 侧现行真值 |
| --- | --- |
| ① 机型 | `vs010` / `rax3000q` / `mr3000d-ci` |
| ② 内核系 | `5.4`（6.18 仓对应 `6.18`） |
| ③ 模式 | `AP` / `W-Z`（WDS 主）/ `W-K`（WDS 客），由 `matrix.mode` 映射 |
| ④ 版本号 | `5.4.213`（6.18 仓对应 `6.18.64`） |
| ⑤ 时间 | `YYYYMMDDHHmm` 北京时间精确到分，meta 一次算好 9 套共用；**不标识大小** |
| ⑥ 用途 | `UBOOT.ubi`（U-Boot 救援页首次刷，UBI 卷）/ `SYS.bin`（系统内升级） |

例：`vs010-5.4-AP-5.4.213-202612280746-UBOOT.ubi` / `vs010-5.4-AP-5.4.213-202612280746-SYS.bin`。Release tag `24.10-5.4.213-<批次>` 只作下载直链与版本锚点，**不是文件名前缀**；发布 glob `out-all/out/*.ubi out-all/out/*-SYS.bin`，一条 `gh release create` 不变。下载页生成器 `parse()` 改 R406 正则，9 卡 / 18 直链 / sha 18 行；门禁 `test-firmware-version.py` 与 `test-download-page.py` 已换 R406 判据。

实证（本仓离线实桩）：改名步 3 机型 × 3 模式 9 套实跑、18 名字符合六段式；生成器 18 份实桩 → 9 卡、三处各 18 直链、sha 18 行；旧 `+5.4+24.10+<大小>` 命名零直链。未跑真 `make world`、未实机刷新名产物，真 runner 产物名以重编结果为准。

## 🟣 R407 · 主题仓 v1.0.62 线上真清单对接（现行拉包口径）

主题仓最新 Release **v1.0.62** 已出 R405 三模式包（3 `.ipk` + 3 `.apk`），`latest-release.json` 为 schema 5：
`mode_packages` 是**三包名数组**，`assets.ipk.<pkg>` 给 `name` / `url`（具体 tag 直链）/ `latest_url`（latest 兜底）/ `sha256` / `size`，
`recommended.ipk.<pkg>` 给精确资产名，`compat.ipk.MODE` 给按模式 URL（`MODE` 在 ipk/apk 分组内，不是顶层），
`formats.ipk` 给 5.4/opkg 与 `magic_actual`，`single_package=false`。

本仓 `tools/fetch-mode-theme.sh` 已按真清单重写契约硬核验：优先 `assets.url` 具体 tag 直链（防 CDN 缓存老清单）、
`latest_url` 仅兜底留痕；`recommended` / `compat.ipk.MODE` / tag-version / formats / sha256 / size / 24KiB 下限逐项判红；
包体 magic 与清单 `magic_actual` 对照、R405 **11 项装机映射**逐项回读、解包前清空 `files/` 防混存、
版本戳写 `ZTJM_TAG=v1.0.62` 与资产 sha/URL。自检桩 `tools/test-r405-mode.py` 用与线上 release.yml 同构清单实跑三模式正例与 16 类负例。
逐项差异、待优化项与实证日志见 `交付/最新配置清单与日志.md`。

## 🟢 R408 · 编译期永远拉权威最新主题包 + 无线 AX-only 硬约束（现行）

**拉最新，不锁版本**：每次编译先取 GitHub API `/releases/latest` 的 `tag_name` 作权威锚（API 403 时退 `releases.atom` 首条 title，双路都不通即判红停编），
再读固定资产名清单 `latest-release.json`；清单 tag 与权威 tag 不一致即判定 CDN 缓存老清单，
**自动重取 `/releases/download/<权威 tag>/latest-release.json`** 追到最新版，绝不装老包、也不因缓存停编。
tag / version / 精确资产名 / sha256 / size / 具体 tag 直链全部从清单动态读，
`tools/fetch-mode-theme.sh` 源码里 **0 个具体版本号字面量**，主题仓下次发版本仓无需改一行。
版本戳新增 `ZTJM_AUTH_TAG`（权威锚）与 `ZTJM_SOURCE_MANIFEST`（`fixed-latest` / `authoritative-tag`）留痕；
下载页不再写死静态主题仓版本，改引本次真实版本戳。

**无线只 AX，其它模式不要**：三模式 `config/mode/*/wireless` 的 6 个 `config wifi-device` 段
全部显式写 `option hwmode`，只允许 `11axa`（5G AX-only）/ `11axg`（2.4G AX-only）；
WDS-Z / WDS-K 的 2.4G radio 补齐 `11axg`（此前缺 hwmode，存在回落 11ng 的隐患，虽 iface 已 disabled）。
`htmode`（`HT160`/`HT40`）是 QSDK 频宽标识、不是协议模式，不改。
新增 `tools/test-ax-only.py` 在**接线步 / 装配树 / 编译产物 rootfs** 三处回读硬护栏，
`apply-mode-config.sh` 只整体 cp `wireless`、不代改不归一 hwmode。
**频段开关（用户现行口径，R408 补充）**：**AP 模式 2.4G + 5G 双频全开；WDS 主 / WDS 客 2.4G 关闭、只开 5G**。
此前 WDS 只把 2.4G 的 `w24` iface 写成 `disabled=1`、`wifi0` radio 段没有显式关闭；
本轮把 `wifi0` radio 也写成 `option disabled '1'`，radio + iface 双层显式关闭，不留"radio 仍在、iface 关"的半开半关隐患；
AP 侧 `wifi0` / `w24` / `wifi1` / `w50` 全部显式 `option disabled '0'`，把"双频全开"变成编译期真值而不是靠默认。
`tools/test-ax-only.py` 按段解析 disabled，并在**接线步 / 装配树 / 编译产物 rootfs** 按 `etc/ztjm/role`（或版本戳 `ZTJM_MODE`）推断模式逐段断言；
`tools/test-three-mode.py` 同步补 6 条频段开关断言。注意：**关闭的 2.4G radio 仍写 `hwmode '11axg'`**，
这是"若被启用也只允许 AX"的模式声明，不等于开启 2.4G，与 `disabled '1'` 不冲突。

逐项差异与实证日志见 `交付/最新配置清单与日志.md` §六。

## 🔵 R409 · #40 编译失败根修：S96 接线链退役，接线步改回读编译期配置真值

**现象**：#40（`a307aab`）cucc_vs010 / AP 在「接线（按模式固化配置 + 根入口定型；运行期不切换）」步 `exit 1`，
Annotations 2 errors：`[wire] 主题包未带 etc/init.d/ztjm-role, 刷机后主题包配置无法收敛` 与伴随的
`Process completed with exit code 1.`；1 warning 是 `actions/checkout@v4` 的 Node.js 20 弃用提示，11 notices 是 r29.24 repair 正常留痕，均无关。
9 个 build job 共用同一接线脚本，同形态全会在这一处挂，不是某个机型/模式单独的问题。

**根因**：`tools/minimal-defaults.sh` 接线① 是 **R221 单包 + 切换引擎架构**的历史硬断言——
要求解包后的主题包自带 `etc/init.d/ztjm-role` 且 `USE_PROCD=0`，否则判红；
它在编译期把该文件接成 `rc.d/S96ztjm-role`，指望主题包开机回灌 IP / NTP / 无线。
但主题仓 **R405 起每内核只出三个模式主题包**（v1.0.62），现行总纲明确
「不写 uci、不打包配置、不做模式切换、不装 `/etc/init.d/*`、不装 `/usr/sbin/ztjm-role`」，
配置与 `uhttpd.main.index_page=ztjm.html` 全部由本仓 `apply-mode-config.sh` 编译期按模式固化。
于是 #40 拉到合法的新模式包后，这条旧断言必然判红——**是护栏没跟上架构，不是主题包缺件、不是固件缺配置**。

**修复（现行接线①）**：
- 删掉「要求 init.d + 建 S96 软链」，改为**回读本仓编译期配置真值**：
  `files/etc/config/{network,wireless,uhttpd}`、`files/etc/ztjm/role`、`files/etc/ztjm-pkgs-release` 缺一即 `::error::` 判红；
- 反向护栏：装配树若混入 `etc/init.d/ztjm-role` / `usr/sbin/ztjm-role` / `etc/rc.d/S96ztjm-role`，
  说明拉到 v1.0.61 前的老合包，当场判红，绝不让旧链混进 R405 装配树；
- 接线② 根跳转页、③ TTL 紫色框、④ 出厂 `/etc/shadow` 一字未动；`build` 仍 13 步、三模式 18 包、R406 六段式、AX-only 与频段开关全部不变。

**连带消歧（防下次又按旧口径改回去）**：`check-theme-r322-align.sh` 的 C 段 4 条 + D36/D39/D40 区 4 条过时静态串断言、
`test-build-time.py` 的正例装配树与 S96 断言、`test-doc-consistency.py` 三触发点断言、
`test-ttl-banner.py` / `test-ttyd-login.py` 的造树与「原两条接线未动」断言、
`verify-full-repo.py` 的「唯一开机收敛链 S96 在」旧串与报告串，全部同步 R409 现行口径（历史归档·S96 链已退役）。
`test-runtime-contract.py` 保留为**历史契约离线自桩**（自造树、零联网、零改文件，只防旧桩退化），
**不再代表现行装配树验收口径**；现行验收看编译期配置真值回读 + R405 模式包 11 项装机映射 + AX/频段开关护栏。
逐项实证与边界见 `交付/最新配置清单与日志.md` §七。

## 🟢 R410 · 唯一现行口径（全仓消歧 + 编译失败风险点一次性清干净）

> **本节的效力**：历轮 R220~R409 章节全部是**历史归档 / 当时口径**，其中的
> （历史归档·不作现行验收依据）`v1.0.54` / `R384` / `S96ztjm-role` / `切角色 IP 随切` / `一机型两包` / `配置全归主题包`
> 等字样只用于说明演进与回放，**不作现行验收依据**。现行只认本节，全仓文案与护栏按此对齐。

### 1. 产物与命名（R406 六段式）
`<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>`；
三机型 `vs010` / `rax3000q` / `mr3000d-ci` × 三模式 × 两用途 = **18 包**，时间 meta 一次算好 9 套共用，不带大小标识。
**UBOOT 是 UBI 卷镜像**（`nand-factory.ubi` / `KERNEL_IN_UBI=1`），走 U-Boot 救援页写进不用的系统槽；
**SYS 是 sysupgrade 容器**（`sysupgrade-tar | append-metadata`），在系统内 `sysupgrade` 升级用。
R410 已把注入块改成上游 `h3c_nx30_hw_d` 同款 `IMAGES := nand-factory.ubi sysupgrade.bin`，
编译树真出 sysupgrade 产物；出货脚本**删除了复制 factory 充 SYS 的兜底**，无原生 sysupgrade 直接判红——
不再出现「UBI 卷贴成 -SYS.bin」的假系统升级包。

### 2. 主题包拉取（R408 权威追新，不锁版本）
每次编译取 GitHub API `/releases/latest` 的 `tag_name`（API 403 退 `releases.atom`）作权威锚，
读固定资产名清单 `latest-release.json`；清单 tag 落后即**自动重取权威 tag 的清单**追新，
双路不通或最终 tag 不符才判红。`fetch-mode-theme.sh` **0 个具体版本号字面量**，
主题仓发任何新版都不用改本仓；版本戳写 `ZTJM_TAG` / `ZTJM_AUTH_TAG` / `ZTJM_SOURCE_MANIFEST`。
按模式拉 `ztjm-theme-ap` / `ztjm-theme-wds-master` / `ztjm-theme-wds-client` 三包之一，
逐项回读 11 项装机映射；下载页引本次真实版本戳，不写死静态版本。

### 3. 配置归属（R405 / R409，全部由固件仓解决）
`config/mode/<AP|WDS-Z|WDS-K>` 由 `apply-mode-config.sh` 编译期固化进 `/etc/config/{network,wireless,uhttpd,system,ztjm}`、
`/etc/ztjm/role`、AP 的 `91-ap-lan-fallback`；`/etc/ztjm/user-config` 标记使后台改完可保存、开机不回灌。
主题包只给该模式的界面 / 系统后台 / 只读取数 CGI / 中文词表，**不写 uci、不装 init.d、不装切换引擎、不做模式切换**。
`minimal-defaults.sh` 接线① 已退役 S96 收敛链，改为回读上述编译期配置真值；
装配树若混入旧 `etc/init.d/ztjm-role` / `usr/sbin/ztjm-role` / `S96ztjm-role` 当场判红。

### 4. 管理地址与设备名（现行）
| 模式 | 管理 IP | 设备名 | 2.4G / 5G |
| --- | --- | --- | --- |
| AP | 默认 `172.10.10.241/22`；上级有 DHCP 服务端自动取址，无 DHCP 回落 `.241/22` | `AP-<本机 MAC>` | 双频全开 |
| WDS 主 | `172.10.10.241/22` 静态 | `WDS-Z` | **2.4G 关闭，只开 5G** |
| WDS 客 | `172.10.10.242/22` 静态（附加别名 `.254`） | `WDS-K` | **2.4G 关闭，只开 5G** |

掩码 `/22` 恒定；本机 DHCP 服务端三模式恒关；NTP 客户端 `.254`；上海时区 / 24 小时制 / IPv6 关 / 开机绿灯。
无线**只 AX**（`11axa` 5G / `11axg` 2.4G），`htmode`（`HT160`/`HT40`）是频宽标识；
WDS 的 2.4G radio 与 iface 双层显式 `disabled '1'`，AP 四段显式 `disabled '0'`。

### 5. 验收护栏（编译期拦住，不等刷机才发现）
13 步 build / 4 步 release 不变；接线步与镜像回读步实跑
`test-three-mode` / `test-ax-only` / `test-r405-mode` / `test-runtime-contract`（历史契约离线自桩）/
`test-build-time` / `test-fetch-unpack` / `test-local-board-assets` / `test-led-ownership` /
`check-theme-r322-align.sh` / **`test-no-ambiguity.py`（R410 新增全仓歧义护栏）**。
`test-no-ambiguity.py` 按句扫描「现行与旧版本锚点同句 / 已退役口径混入 / 假 SYS 包 / S96 链回归」，
历史归档语境豁免；接入 `CHECKSUMS.sha256`、`verify-full-repo.py` SELFTESTS 与 workflow 接线步。
逐项实证与如实边界见 `交付/最新配置清单与日志.md` §八。

## 🟢 R411 · 本次编译失败根修（上游原生 rax3000q 归一 · 现行唯一口径仍为 R410）

> 线上 Run `52221477352`（提交 `95d116d`，北京 2026-12-28 12:04:59 启动）最终 **Failure**：
> `9 errors, 10 warnings, and 153 notices`。R410 的现行口径全部有效，本节只补一个漏掉的编译前归一（R411）。

### 现象与定位
- 9 个 build job 里 **6 个成功**（`cucc_vs010` / `cmcc_mr3000d-ci` 各 AP / WDS-Z / WDS-K），
  **3 个失败**：`cmcc_rax3000q` 的 AP / WDS-Z / WDS-K 全部挂在「定位产物并改名」步，
  每个 3 条 error（`Process completed with exit code 1.` + 两条 `[art]`），合计 9 errors；
  10 warnings 都是 `actions/checkout@v4` / `actions/upload-artifact@v4` 的 Node.js 20 弃用提示，与失败无关；
  release job 因 `needs.build.result == 'success'` 被跳过（0s）。
- 失败文案：
  `[art] 源码树无原生 sysupgrade 产物，拒绝把 factory UBI 卷复制成 -SYS.bin 冒充系统内升级包`
  +
  `[art] 检查 tools/stage-local-devices.py 注入块是否含 sysupgrade.bin / IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata`。

### 根因（不是护栏误判，是归一没覆盖全）
R410 把**本仓注入的两机型**块改成 `IMAGES := nand-factory.ubi sysupgrade.bin` +
`IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata`，所以这 6 个 job 真出了系统升级包。
但 `cmcc_rax3000q` 是**上游 PIN `ec46e0e` 的原生 define**，逐行实读为：
```
  IMAGES := nand-factory.ubi release.json
  IMAGE/release.json := rt3000-release-manifest
```
**没有 sysupgrade.bin**。出货脚本 R410 起禁复制 factory UBI 卷贴 `-SYS.bin`，缺件即判红——
护栏行为正确，拦住的正是"假 SYS 包"；缺的是编译前对上游原生设备的归一。
（`Build/rt3000-release-manifest` 只读 `IMAGE_KERNEL` / `IMAGE_ROOTFS` / `$@`，不遍历 `IMAGES`，保留 release.json 无副作用。）

### 修复（R411，编译前幂等归一，不回退任何护栏）
`tools/stage-local-devices.py` 新增 `normalize_native_sysupgrade()`：
在 `define Device/cmcc_rax3000q` 块内把 `IMAGES` 追加 `sysupgrade.bin`，
并补 `IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata`（与上游 `h3c_nx30_hw_d` / `h3c_rt3000`
已实证成功的形态同款）；**保留** `release.json` 生成链。
至此三机型的 device 定义都真出 sysupgrade-tar 容器：两机型靠注入块，rax3000q 靠归一。
`rename-uboot-sys.sh` 的「无原生 sysupgrade 判红」**一字未退**，仍是防假包的最后一道闸。

同步护栏：`test-device-inject-order.py`（stub 补上游两行 + 归一/保留 release.json 断言）、
`test-boot-contract.py`、`test-brush-contract.py`、`test-no-ambiguity.py`、
`check-theme-r322-align.sh` 各加归一覆盖断言。

### 现行口径不变
R406 六段式 18 包、R408 权威追新不锁版本、R405/R409 配置全归固件仓编译期固化、
AX-only 与频段开关、R410 唯一现行口径章节 —— 全部不动。
逐项实证与如实边界见 `交付/最新配置清单与日志.md` §九。

## 🟢 R412 · 两包语义 / 三机型全出 / 输入链的自动判红闸

> 用户硬要求：「一份是 UBOOT 刷机包，一份是系统升级包，能正常升级；三个机型都能正常编译成功，并能正常输入」。
> 本节把这三件事从「口头保证」变成**编译期/出货期/发布期自动判红**，缺一不发版。

| 要求 | 自动判红闸 | 落点 |
| --- | --- | --- |
| UBOOT 是 UBI 卷刷机包 | `test-sysupgrade-image.py` 检 UBI EC/VID magic（`UBI!` / `UBI#`） | 出货步 `rename-uboot-sys.sh` 复制前 |
| SYS 是能升级的系统升级包 | 同桩检 SYS 是可解析的 `sysupgrade-tar` 容器（`sysupgrade-*/CONTROL` + `kernel`/`root`）、头不是 UBI magic、与 UBOOT sha 不同 | 同上；`stage-local-devices.py` 三机型 device 块都带 `IMAGE/sysupgrade.bin := sysupgrade-tar \| append-metadata` |
| 三机型都正常编译成功出全 18 包 | `test-release-bundle.py` 检恰好 18 个 R406 六段式固件、9 组 (机型,模式) 全覆盖、每组 UBOOT+SYS 两包且内容级语义通过、`sha256sums-all.txt` 18 行逐字节一致 | release 步 `download-artifact` 后 + 下载页产出后各跑一次 |
| 能正常输入（输 IP 进该模式界面） | 编译期配置真值回读（`network` / `wireless` / `uhttpd` / `role` / 版本戳，`minimal-defaults.sh` 接线①）、`index_page=ztjm.html` + `cgi_prefix=/cgi-bin` + `ztjm.html` 跳 `ztjm-entry`、11 项装机映射 `--image` 回读、AP `dhcp_fallback` 三态与 WDS 静态 IP 真值桩 | 接线步 + 编译产物 rootfs 回读步 |

**端到端实证**：真实上游 `ec46e0e` 的 `image/Makefile` 上跑 R411 归一/注入 → 三机型 device 块都真出
`sysupgrade.bin` → 9 套各造 UBI 卷 + sysupgrade-tar 容器并实跑出货脚本（9/9 exit=0）→ 归集 18 包
→ 18 包发布闸 PASS（21 项）/ 带 sha PASS（24 项）→ 下载页生成器出 18 直链、sha 18 行。
逐项实证与如实边界见 `交付/最新配置清单与日志.md` §十。

**如实边界（不空口保证到实机）**：上述硬闸保证的是「出货/发布前自动拦住不合规产物」；
真 `make world` 能否为三机型各产出合形态镜像、UBOOT 实机刷入、SYS 实机 `sysupgrade` 升级、
刷机后输 IP 进对应模式界面，仍需推仓重跑 9 个 job 并按 §十 的实机验收清单逐项确认。

## 🔴 R413 · uhttpd 未认证 root RCE（GHSA-788h-w5m4-j5xv）安全 backport

> 依据用户贴来的 OpenWrt 25.12.7 安全修复通报核验：**不是标题党**。官方 25.12.7（2026-12-21）修
> uhttpd `/ubus` 的 `list` 方法堆破坏（CVSS 3.1 9.8、无 CVE、CWE-252/CWE-787），未登录即可触发，
> 报告者在 25.12.6 上演示 root 命令执行；缺陷代码自 2013 年，**所有带 `uhttpd-mod-ubus` 的版本受影响**，
> 24.10 及更早已停止支持、无官方修复版。修复提交 `93b05e0`（uhttpd `2026.11.05~93b05e0b`）。[citation:29][citation:30][citation:34]

**本仓适用性（逐项实证）**：上游 `FlyFish-go/H3C-RT3000-Product-R1@ec46e0e` 的
`package/network/services/uhttpd/Makefile` 指向 `PKG_SOURCE_DATE:=2021-03-21` /
`PKG_SOURCE_VERSION:=15346de8…`，正是受影响老代码；三份 `.config` 全 `uhttpd=y` + `uhttpd-mod-ubus=y`；
`files/ubus.default`（uci-defaults `00_uhttpd_ubus`）开机写 `ubus_prefix=/ubus`，且本仓按用户口径
**卸载防火墙 / 全 LAN 无 WAN**，官方「默认防火墙挡 WAN」这条缓解在本仓不成立 → **确需修**。

**修法（零改 `.config`、零运行期写入、build 仍 13 步）**：仓内新增
`tools/patches/uhttpd-010-ubus-list-hardening.patch`（针对 2021 源码的等价 backport：list 响应封顶
2 MiB、单次路径上限 512、重复路径去重、`blobmsg_open_table` 返回值检查、`format_json` NULL 检查），
由 `tools/patch-uhttpd-ubus-cve.py` 在既有「净化上游板级 base-files」步落到上游包 `patches/`，
构建系统 `Build/Prepare/Default` 自动应用；落盘前核源码版本锚，失配即 `::error::` 判红，不静默编译。
**不删 `ubus_prefix`、不停 uhttpd、不砍 KEEP 项**——界面 / 系统后台 / 测速链全部保持。

**同批其它 25.12.7 修复的适用性**：dnsmasq / odhcpd / firewall / nat46 / 各 `luci-app-*` 可选包
本仓均不编 → 不适用；dropbear（ECDSA 时序泄露）、rpcd-mod-iwinfo（WiFi 扫描栈溢出）、busybox、
hostapd、procd 属低危或本地面、且官方未给 24.10 前 backport → 本轮**不追改**，避免破坏刚成功的编译；
`wifi-scripts` 的「WDS 站点不再启用 proxy ARP / hairpin，减少多跳 WDS 丢包」是 25.12 新架构修复，
本仓 QSDK 5.4 用 `wireless` UCI + hostapd、`config/mode/*/wireless` 无这两项 → 不适用，桥接长稳仍以
实机 iperf3 长测验收。

**逐项实证与如实边界**见 `交付/最新配置清单与日志.md` §十一。

## 🟢 R414 · 出厂默认值 ≠ 只读锁（所有配置可改可保存）

> 用户现行口径：5G 默认 **160MHz**（`HT160`），但**允许手动调到 80 / 40MHz**；推广为原则——
> 编译期 `config/mode/<模式>/` 给的只是**出厂默认值**，不是强制固定值；系统后台里
> **所有配置**（IP、设备名、频宽、信道、功率、SSID、密钥、NTP、STP 等）改完 `cfgsave`
> 写 UCI overlay（ubifs `rootfs_data`），重启不回弹、开机不 force 回灌。

**机制实证（本仓逐项核验）**：

| 层 | 真值 |
| --- | --- |
| 出厂默认 | `tools/apply-mode-config.sh` 只 `cp` 到 `openwrt/files/etc/config/`，进 squashfs 只读层当默认值 |
| 用户改动 | UCI 写 overlay，天然可改可保存；`/etc/ztjm/user-config` 由后台 `cfgsave` 写、编译期不预置 |
| 开机回灌 | **零**：`strip-upstream-basefiles.py` 删净上游 `uci-defaults/` `hotplug.d/` `lib/rt3000/`（含上游 `wifi-c.sh` 的 `uci set wireless.*.htmode`）；本仓零 `uci set wireless`、零 `wifi reload`、零 S96 收敛链 |
| 首启一次性 | 仅 AP 两件：`90-mode-hostname`（读本机 MAC）、`91-ap-lan-fallback`（`user-config` + `MARK` 双保护，用户保存值优先） |
| 频宽与协议解耦 | `htmode`（`HT160`/`HT80`/`HT40`）是频宽标识、运行期可覆盖；`hwmode`（`11axa`/`11axg`）只 AX 由 R408 护栏锁，两者互不牵连 |

**护栏改动**：新增 `tools/test-config-user-override.py`（R414 硬护栏，含离线模拟 uci 覆盖为
`HT80`/`HT40`/`HT20` 后回读、结构不坏、AX-only 不受影响）；`test-three-mode.py` 把
「AP HT40/HT160」改为「出厂默认频宽…运行期可 uci 覆盖」——**默认真值一字未改**，只改"锁死"式表述；
`test-ax-only.py` 维持「只管 hwmode、不管 htmode」边界；下载页与四文档口径统一消歧。

**给主题仓的意见（本仓不越界）**：后台频宽选项（`HT160`/`HT80`/`HT40`）与 `cfgsave` 要落到
`/etc/config/wireless` 的 `htmode`；若 `cfgget/cfgsave` 只写 `/etc/config/ztjm` 的 `htmode_5g`，
界面改了频宽而真正生效的 wireless 没变，会呈现「改了不生效」。建议两处同步写、或把
`wireless` 纳入 `keep.d/ztjm` 保留范围。**6.18 仓**同口径自查即可，本轮零改动。

**如实边界**：本轮只改护栏口径与文档消歧，**未改任何出厂默认真值、未改编译链、未跑真 `make`、
未实机复刷**；`HT80` 是否为本机 radio 实际支持的 QSDK 标识，以实机 `iwinfo` / 后台下拉可选项为准，
本仓只保证 UCI 层不设只读锁。逐项实证见 `交付/最新配置清单与日志.md` §十二。

## 🟢 R415 · 界面遥测真值链（AP 页 / WDS 网桥页 / 系统后台 13 段数据可读）

> 用户现行口径：仿 UBNT 的 AP 界面与网桥界面里**速率、连接两端大概距离、两端实际速率、
> 调节的无线速率/匹配速率、频段信号**等数值都要能读取出来、体现出来；调完频宽能回读到新的匹配速率。
> 主题仓 `docs/R405-三模式与取数总览表.md` 已给 13 段 JSON 契约、37 个 `data-k` 键与
> 第 113 项「键 ⊆ CGI 真字段」护栏；本仓负责让这条链**在真机上真能跑到**。

### 用户点名数值 → 取数字段 → 真值来源

| 用户要的 | 字段（13 段 JSON） | 真值来源 |
| --- | --- | --- |
| 协商/匹配速率 | `wireless.rate_mbps` `tx_rate_mbps` `rx_rate_mbps` `expected_throughput_mbps` `ccq` `capacity_pct` | `iw <iface> station dump` 的 tx/rx bitrate、expected throughput、tx packets/retries/failed；**不假设 1000/1200/2400** |
| 调节后的无线速率 | `wireless.ht_mhz` `channel` `freq_mhz` `txpower` | `ht_mhz()` 读 `uci wireless.<radio>.htmode`（`HT160`→160、`HT80`→80、`HT40`→40）；R414 默认可覆盖，下一轮 5s 轮询回读新匹配速率 |
| 频段信号 | `rssi` `noise` `snr_db` `signal_avg` `quality_pct` `w24.*` | `iwinfo` / station dump；SNR=RSSI−噪声、质量按 SNR 线性换算，公式明示 |
| 两端实际速率 | `speed_mbps`（测速结果） | 「测速」按钮 → `ztjm.js speedOnce()` → `ubus ztjm.speed` / CGI 兜底 → `iperf3 -c -t 3 -P 1 -J` → `jsonfilter` |
| 连接两端距离 | `self.coord` `peer.coord` → 前端 `haversineKm()` | 坐标只认 `ztjm.location.latitude/longitude/peer_*`（或 GPS 真值）；缺一端 `--`，**主题仓铁律禁止 RSSI 反推** |
| 两端身份/拓扑 | `peer.ip/mac/hostname/rssi`、`links`、`network.ports`、`traffic` | station dump + 邻居表/租约 + `/sys/class/net/br-lan` 计数 |

### 本轮三处真修复（都是本仓侧，逐条实证）
1. **匿名 `config wifi-iface`**：用户 5.4.213 三模式备份包逐字实证为匿名段，主题仓
   `ztjm-data` 的 `w5_iface()/w24_iface()` 按 `uci show` 的 `@wifi-iface[N]` 枚举找 5G 段。
   本仓 R408 起写成具名 `'w24'/'w50'`，`uci show` 输出 `wireless.w24=wifi-iface`，
   枚举一个都匹配不到 → 退化 `@wifi-iface[0]`（常是 2.4G）或默认 `radio0` →
   **5G 速率/信号/CCQ/连接用户表全 `--`**。现恢复匿名段，2.4G/5G 归属由 `option device` 真值决定；
   `test-ax-only.py` 按 device 回映射逻辑键、`test-three-mode.py` 按出现顺序，频段开关/AX-only 断言零回归。
2. **CGI 权限位还原**：`fetch-mode-theme.sh` 解包旧写法 `open(dst,'wb').write(...)` 不还原 tar mode，
   主题包 `$(INSTALL_BIN)` 装的 `www/cgi-bin/ztjm-data` / `ztjm-entry` 落进 `files/` 变 0644 →
   uhttpd exec CGI 失败、**13 段全 `--`**。现按 `m.mode & 0o777` 还原，并对两个 CGI 加可执行硬校验；
   `test-r405-mode.py` 同构桩加 0755 正例与 0644 判红负例。
3. **遥测依赖进 KEEP**：`iw iwinfo rpcd-mod-iwinfo libiwinfo libiwinfo-lua jshn libubus
   libubus-lua libblobmsg-json libjson-c libjson-script lua` 三份 `.config` 全 `=y`，进 KEEP 锁死；
   注释放在 `.split()` 之后（三引号内 `#` 会被当包名）。

新增 `tools/test-ui-telemetry.py`：13 段契约、用户点名字段、匿名 iface 的 `@wifi-iface[N]`
离线等价枚举、出厂默认/改 HT80 后回读、20+ 项依赖与 KEEP、CGI 权限与 11 项装机映射、
`cgi_prefix`/`index_page`、零示例值、坐标口径、文档消歧；支持 `--tree/--image` 回读。

### 如实标注：一处主题仓侧能力缺口（不谎称可用）
R405 三模式包（`ztjm-theme-ap/wds-master/wds-client` 的 Makefile）装机清单只有 11 项，
**不含 `ztjm-role` 引擎、`www/cgi-bin/ztjm-role`、`usr/libexec/rpcd/ztjm`、ACL**。
而 `ztjm.js` 的 `speedOnce()` 走 `ubus ztjm.speed`（1.2s 超时后 `/cgi-bin/ztjm-role?speed=1` 兜底），
两条路当前都不可达 → 点「测速」不会出 `speed_mbps`。**「两端实际速率」需主题仓补能力**，
本仓不越界、不写死假值；下载页与交付清单同步标注。

### 给主题仓的意见（零改动）
1. 三模式包补 `ztjm.speed` 能力（最小：在 `ztjm-data` 加 `speed=1` 分支，或随包带精简
   `usr/libexec/rpcd/ztjm` + ACL），让实际速率真能出值；否则 `speedOnce()` 永远 `finish(null)`。
2. `dump_stations()` 用 `iw dev "$WL_IF"`，而 `$WL_IF` 是 UCI `wifi-device` 段名（本仓 `wifi1`），
   QSDK 下真实接口名是 `ath1`/`wlan1`（备份包 `option ifname 'ath1'`）→ 建议按
   `wireless.@wifi-iface[N].ifname` 取真实接口名做 station dump，否则速率/信号/CCQ 仍可能全 `--`。
3. `radio_count()` 硬数 `wireless.radio[0-9]+=`、`w24_snr()` 硬写 `iw dev radio0`；本仓沿用备份包
   `wifi0/wifi1` 段名 → 建议改用 `grep -c '=wifi-device'` 与 `$W24_DEV`（与 `w5_iface()` 兜底同口径）。
4. 距离铁律「禁止 RSSI 反推、只认坐标」与用户「大概距离」诉求有张力：若要做 RSSI 粗估需主题仓
   明确拍板并标注「估算」，本仓不预置 `ztjm.location.*`（避免臆造）；用户可在系统后台填两端坐标后
   界面即按 haversine 出真值。**6.18 仓**按同口径自查，本轮零改动。

**如实边界**：本轮未跑真 `make`、未实机复刷；匿名段/CGI 权限/依赖包三项为编译期静态真值 +
离线桩实证，界面数值最终是否全部出真值仍以实机 `/cgi-bin/ztjm-data` 回包为准。
逐项实证见 `交付/最新配置清单与日志.md` §十三。

> **R416 口径覆盖（现行）**：本节「测速能力曾判归主题仓 / 给主题仓补 `ztjm.speed` 意见」
> 已被 R416 取代——用户明确「所有配置都由咱做，主题界面只是显示界面」，
> 本仓已在编译期落地 `iperf3` + 4 件测速能力件，WDS 主/客两端点测速即出网桥真值。

## 🟢 R416 · 测速软件 / 文件传输插件 / 两端点测速（能力全由固件仓编译期固化）

> 用户现行口径：① 测速软件装上；② 文件传输插件装上且**保证能正常使用**；
> ③ WDS 网桥**两端界面都能点「测速」**，点一下就出「这一端到那一端」的连接速率；
> ④ 主题仓仿 UBNT 界面**只是显示界面**，**所有配置与能力都由本仓（固件仓）做**。
> 上一轮 R415 把测速能力缺口归给主题仓，本轮据此口径改为**本仓编译期自己补齐**。

### 一、装了什么（编译期真值，不是让用户手动装）
| 件 | 落位 | 状态 |
| --- | --- | --- |
| 测速软件 `iperf3` | 三份 `.config` `CONFIG_PACKAGE_iperf3=y`，进镜像 `/usr/bin/iperf3`，KEEP 锁死 | R244 起在位，本轮再回读 |
| 文件传输插件 `luci-app-filebrowser` | 三份 `.config` `=y`，KEEP 锁死；R270 起改编官方 feed 真包 | 在位 |
| 上传口底座 | `luci-app-opkg` `cgi-io` `luci-compat` `rpcd-mod-file` `luci-base` `luci-theme-bootstrap` `uhttpd-mod-ubus` 全 `=y`，KEEP 锁死 | 在位，LuCI 后台与上传页可正常打开 |
| 测速 CGI | `www/cgi-bin/ztjm-role`（本仓新落，主题包不带） | 接线步装机 |
| ubus 方法 | `usr/libexec/rpcd/ztjm` 的 `ztjm.speed` | 接线步装机 |
| ACL | `usr/lib/rpcd/acl.d/ztjm.json` 三组放行 `speed` | 接线步装机 |
| 共享测速实现 | `usr/lib/ztjm/ztjm-speed.sh` | 接线步装机 |

`tools/install-ztjm-capabilities.sh` 在**既有接线步**把这 4 件能力件按相对路径落进
`openwrt/files/`、还原 0755/0644、并硬回读「三份 .config 11 项包全 `=y` + 能力件可执行 +
ACL 放行 + `-1` 一次性服务端口径」；**build 仍 13 步，零新增 step**。

### 二、点一下测速怎么出真值（WDS 主 ↔ 客）
1. 主题 `ztjm.js speedOnce()` 先 `POST /ubus` → `call ztjm speed {"ip":...}`；
   1.2s 没回再走 `GET /cgi-bin/ztjm-role?speed=1&ip=...`。**两条路本仓都已铺好**。
2. `ztjm-speed.sh client`：IP 留空时按 `/etc/ztjm/role` 取对端（主 `.241`→客 `.242`，
   客 `.242`→主 `.241`）；严格 IPv4 校验；目录锁 `/tmp/ztjm-speed.lock` 串行，
   防 ubus 与 CGI 兜底并发跑两次 iperf3。
3. 本端 `curl http://<对端>/cgi-bin/ztjm-role?serve=1` 请对端起
   **`iperf3 -s -1 -D`**（`-1` = 接一次连接后自动退出、`-D` 只把这一次放后台）→
   **零常驻守护**，不破「零常驻 / 零 init.d / 零 reload / 零 uci 写」红线。
4. 本端 `timeout 8 iperf3 -c <对端> -t 3 -P 1 -J`，`jsonfilter` 精确取
   `@.end.sum_received/sum_sent.bits_per_second`，换算 Mbps，输出
   `{"ok":true,"ip","tool":"iperf3","mbps","rx_mbps","tx_mbps","secs":3}` ——
   字段与 `ztjm.js finish(d)` **逐项对齐**，界面直接显示「桥接链路测速：X Mbps · 接收 … · 发送 …」。
5. 两端同刷本仓固件 → **WDS 主 / 客界面都能点**，任一端点都测本端↔那一端的无线网桥，
   不是外网宽带速度；取不到明确报原因，绝不编造 Mbps。

### 三、文件传输插件「能正常使用」的编译期条件
`luci-app-filebrowser`（官方 feed 真包，`+luci-base`）与 `luci-app-opkg`（软件管理/上传软件包）
都进镜像；`cgi-io` 提供上传 CGI 通道、`rpcd-mod-file` 提供 rpcd 文件能力、
`luci-compat` 兼容旧 LuCI 视图、`luci-theme-bootstrap` 保证后台不 500 白屏；
三模式 `uhttpd` 的 `cgi_prefix='/cgi-bin'` 与 `index_page='ztjm.html'` 不冲突（根入口进主题界面，
LuCI 后台从界面侧栏进）。主题包 11 项装机映射**只带 `ztjm-zh-cn.json` 中文词表菜单**，
不覆盖 `filebrowser` / `opkg` 菜单 → 插件页正常打开、上传可用。

### 四、护栏与接入
新增 `tools/test-ztjm-capabilities.py`（82 项）：14 项包三份 config 全 `=y` + KEEP 锁死、
4 件能力件在位/可执行、CGI 覆盖 `speed=1&ip=` 与 `serve=1`、rpcd list/call 契约、
ACL 三组放行、输出字段与 `finish(d)` 对齐、严格 IPv4、目录锁、`-1 -D` 一次性服务端、
零常驻禁词、文件传输可用条件、接线步接入与 13 步不变量、四文档与下载页口径；
`--tree` 回读装配树。接入 SELFTESTS 36→37、`build.yml` 接线步、
`test-ui-telemetry.py` 旧「待主题仓侧能力」断言改现行口径、CHECKSUMS 同步。

**不变量**：R415 三处修复、R414 默认可覆盖、R413 安全 backport、18 包六段式、
R411 归一、R412 发布闸、权威追新、build 13 步 / release 5 步、配置只在编译期固化且运行期不回灌、
三模式出厂默认真值、11 项装机映射、KEEP 旧全清单。

**如实边界**：本轮未跑真 `make`、未实机复刷；能力件与包策略是编译期静态真值 + 离线桩实证，
最终以实机点「测速」出值、LuCI 后台打开文件传输页为准。实机验收：
`curl -s 'http://172.10.10.241/cgi-bin/ztjm-role?speed=1'` 应回 `ok:true` + `mbps` 数值；
从 `.242` 端同样点一次应回真值；LuCI 后台打开「文件传输/软件管理」页上传一个文件验证上传口。

> **口径覆盖提示**：R415 章节与 §十三「测速能力待主题仓侧能力 / 给主题仓补 `ztjm.speed` 意见」
> 是 R416 之前的历史结论，**现由本仓编译期落地取代**；主题仓不需要为此改包。

## 🟢 R415 命名补记 · 交付包恢复「+大小标识」（补丁包 / 全包）

> 用户拍板格式：`5.4固件仓-R415-界面遥测真值链修复包+大小标识` → 现行落地
> `5.4固件仓-R415-界面遥测真值链修复包+13.0MB.zip`（数值按每次实际包体算）。

**现行口径**：交付 zip = `<仓名>-R<号>-<部件名>+<大小标识>.zip`；大小标识按**包自身实际字节数**
换算 MB、一位小数（与本仓 `rename-uboot-sys.sh` 出货日志 `printf "%.1fMB"`、旧 R252 的 `16.0MB` 同款）。
覆盖两类交付物：增量**补丁包**与清空重建用**全包**，以后每轮交包都带，不再出现"怎么没有大小标识了"。

**两个命名域互不套用**（补记的核心）：

| 域 | 现行命名 | 大小标识 |
| --- | --- | --- |
| 交付包（仓库文件 `.zip`：补丁包 / 全包） | `<仓名>-R<号>-<部件名>+<大小标识>.zip` | **带**，实算 |
| 固件产物（CI 编出的 18 份） | `<机型>-5.4-<AP|W-Z|W-K>-5.4.213-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>`（R406 六段式） | **不带**（`SIZETAG` 已退役） |

R406 拍板去掉的是**固件产物名**里那个"其实是 UBOOT 大小、SYS 共用"的段；用户要回的是**交付 zip 名**
里那个一眼看包多大的段。两者不是同一处，不推翻六段式：`TAG` / 下载页 `parse()` 正则 / 9 卡 /
`test-firmware-version.py` 18 名断言 / `check-theme-r322-align.sh` 的 `SIZETAG` 退役断言 / `build.yml`
发布 glob 全部不动；固件下载页每包 `human(size) + SHA256`、改名步 `[art] … ($SZ B · x.xMB)` 日志照旧。

**护栏**：新增 `tools/test-delivery-zip-name.py`（交付包命名正则、3 正例 / 6 负例、一位小数换算、
域隔离断言、四文档消歧、接入全仓核验；`--check <zip>` 实算比对文件名大小标识与包体字节，防贴假大小）。
全仓核验 37→**38 自检桩**；`check-theme-r322-align.sh` / `test-no-ambiguity.py` 同步加断言；
`CHECKSUMS.sha256` 同步。逐项实证见 `交付/最新配置清单与日志.md` §十四。

**如实边界**：本补记只改交付包命名口径与护栏，**不改任何编译链 / 出厂默认 / 18 份固件产物名**；
大小标识随每轮包体变化，以当轮实物 `%.1fMB` 为准，不写死历史值。

## 🟢 R417 · #43 编译失败根修（主题仓发版瞬间资产缓存串档自愈）

> Run `52320420047` / job `161813607633`（head `1f77d6b`，#43，3m6s failed）；
> 报错 `[r408] 包体 sha256 与清单不符: 期望 4bf4504b86e32434… 实得 0eec796d4bbf2627d…`，
> 挂在「接线」步的 annotation 上，实出自第 9 步拉包链 `tools/fetch-mode-theme.sh`。

### 实证：不是清单说谎，是资产下载命中发版瞬间的 CDN 老内容
| 项 | 线上真值 |
| --- | --- |
| 权威 tag | 主题仓 `releases.atom` 首条 = **v1.0.63**（2026-12-28 14:55 UTC 发布），R408 追新链已锚到它 |
| 期望 sha | `4bf4504b86e32434…` = v1.0.63 的 `ztjm-theme-ap_1.0.63-r1_all.ipk` 在 Release 资产页的 `sha256:` digest（68.5 KB）→ **清单 sha 与该 tag 真实资产一致** |
| 实得 sha | `0eec796d4bbf2627d…` = 另一份字节流；不是 v1.0.60/61/62 的任何 ipk digest，也不是 403 错误页 |
| 旧链根因 | 资产下载 `curl -fsSL --retry 3 --max-time 300 "$DL"` **无 `Cache-Control: no-cache`、无唯一 ts**（清单下载有 `?ts=`），且「首个 HTTP 200 即认定包体」→ 发版瞬间 CDN 边缘还是老内容时，直接拿去比新清单 sha 而停编 |

### 修法（R417 候选链，sha 校验不放宽、版本不锁死、命名域不动）
1. 三个候选都带 `Cache-Control: no-cache` / `Pragma: no-cache` + 唯一 query key：
   ① 具体 tag 直链 `?ts=` → ② `latest_url` 兜底 `?ts=` → ③ 具体 tag 直链 `?nocache=`（换 key 破同 URL 缓存）。
2. **逐候选**下载后立刻算 `sha256` 与清单比对，命中才采用；全不命中才判红，
   打印每个候选的 `size / sha 前16位`、清单 tag、权威 tag、清单来源，并交叉拉
   `SHA256SUMS.txt` / `<asset>.sha256` 区分「主题仓发布串档」与「CDN 缓存老包体」。
3. 版本戳留痕 `ZTJM_DL_SOURCE=<tag-direct|latest-url|tag-direct-nocache>` 与实际命中 `ZTJM_URL`；
   仍按清单动态读 tag / 资产名 / sha / size，源码零具体版本字面量。
4. 新增 `tools/test-fetch-sha-heal.py`（35 项）：fixture 注入 `cand1..3` 真跑拉包链，
   覆盖「候选1 命中 / 候选1 旧→候选2 命中自愈 / 候选1·2 旧→候选3 破缓存 / 三候选全旧判红」，
   并断言 11 项装机映射、R415 CGI 可执行链、版本戳 sha 仍等于清单 sha（**不放宽校验**）。
5. `tools/test-r405-mode.py` 的离线桩显式注入 `ZTJM_API_TAG=本桩清单 tag`，避免线上刚发版把桩带串档。

**不变量**：R406 六段式 18 包、R415 三处遥测真修复、R416 测速/文件传输能力、R414 默认可覆盖、
R413 安全 backport、build 13 步 / release 5 步、零运行期回灌（配置由本仓编译期固化）、KEEP 全清单；
`sha256` 仍是硬闸，绝不因「怕编译失败」改成警告放行。

### 合并上一问：交付包「大小标识」口径回正（以此节为准）
上一问「补丁包或全包怎么没有大小标识了」——仓内 **R415 命名补记** 已拍板现行口径：
交付 zip（补丁包 / 全包）= `<仓名>-R<号>-<部件名>+<大小标识>.zip`，大小标识按**包自身实际字节**
换算 MB 一位小数（`tools/test-delivery-zip-name.py` 护栏 + `--check <zip>` 实算比对）；
固件产物名（R406 六段式 18 份）**不带**大小标识（`SIZETAG` 已退役）。两个域互不套用。
本轮合并落实：本轮交付与历轮两包一律按现行口径补名、逐个 `--check` 实算；
此前对话中"不带大小标识 / 历史归档"的说法以 R415 命名补记为准，**不再作为现行结论**。

### 给主题仓的意见（零改动）
发布流水线存在窗口期：资产上传/替换与 `latest-release.json` 标记 latest 之间，
`releases/latest/download/<精确资产名>` 可能短暂返回旧字节流。建议「资产全部上传完 →
生成清单并断言清单 sha 与资产 digest 一致 → 再标记 latest」，窗口期就归零；
本仓 R417 候选链负责在窗口期仍能编过。**6.18 仓**按同口径自查拉包链，本轮零改动。

**如实边界**：本轮只改拉包链与护栏/文档，**未跑真 `make`、未实机复刷**；
线上窗口期不可在本地复现，改后是否一次编过以重跑 Run 为准。逐项实证见
`交付/最新配置清单与日志.md` §十五。

## 🟢 R418 · 时区消歧（CST-8 = UTC+8）与 24 小时制编译期固化

### 一、时区：`CST-8` 就是中国 +8，别改成 `+8`

三份 `config/mode/<模式>/system` 现行：
```
option timezone 'CST-8'
option zonename 'Asia/Shanghai'
```
**`CST-8 = UTC+8`（中国标准时间 / 北京时间）**：POSIX TZ 字符串符号是**反向**的，
`std offset` 的 offset 表示「为得到 UTC 需在本地时间上加多少」（格林威治以西为正），
所以东八区写 `-8`。`zonename 'Asia/Shanghai'` 与 `build.yml` 的 `TZ: Asia/Shanghai`、
`KBUILD_BUILD_TIMESTAMP` 的 `%Z`→`CST`、`minimal-defaults.sh` 的
`ZTJM_BUILD_TIME=YYYY-MM-DD HH:MM CST`、下载页 `%Y-%m-%d %H:%M:%S CST` 五处互为佐证。
**改成 `CST+8` 反而变 UTC-8（差 16 小时）**：`check-theme-r322-align.sh` 与
`test-r405-mode.py` 已加禁止断言。用户看到的「CSD 杠 8」是 `CST-8` 的字形误读，仓里没有 CSD 时区。

### 二、24 小时制：从「文档说法」落成编译期真值

旧 `配置与模式清单.md` 权威清单写「24h 由前端显示层 / `set_ntp()`；`time_format=24h`」，
那是主题包引擎运行期写入的历史口径；本仓按「所有配置由固件仓解决」原则，
在三份 `config/mode/<模式>/ztjm` 的 `config ztjm 'global'` 固化
**`option time_format '24h'`**，编译期进 `openwrt/files/etc/config/ztjm`，
接线步 `--tree` / 出货步 `--image` 与 `test-r405-mode.py` 三模式逐项回读。

**按 R414 原则：出厂默认值，不是只读锁**——后台可改 12h 等并保存，写 ubifs overlay、
重启不回弹；本仓零 `uci set`、零运行期回灌。
`make-download-page.py` 的 `%Y-%m-%d %H:%M:%S`、模式表与 Release 正文的「24h」、
`minimal-defaults.sh` 编译当天时间标记，都是 24 小时制显示，无 AM/PM / 上午下午分支。

**边界如实**：本仓固化的是 `/etc/config/ztjm` 的 `time_format=24h` 真值（供 ZTJM 界面 /
主题包显示层读取）；LuCI 原生皮（R395 保留、不出模板）时间格式走浏览器 locale，
不在本仓配置域。若主题包前端硬用 `toLocaleString()` 不读该键，需主题仓把显示格式改成读
`ztjm.global.time_format`；本仓不造前端、不写假值。

**接入**：`test-r405-mode.py` +9 条（3 模式 × 禁 `CST+8` / 24h 在位 / 禁 12h）；
`check-theme-r322-align.sh` +3；`test-no-ambiguity.py` +2；
权威清单 NTP/24h 行消歧；`CHECKSUMS.sha256` 同步。逐项实证见 `交付/最新配置清单与日志.md` §十六。

## 🟢 R419 · 浏览器时间同步：能同步、不能关掉、同步后不回弹

> 用户现行口径：「我这个时间还得同步啊，同步我浏览器的时间。你不能说直接就给关了」。
> R270 曾把「重启后回到编译当天」判为既定口径、写「无需改链」——**该结论已历史归档**。

### 一、归属与修法（本仓编译期自己补齐，不越界改主题仓前端）

主题仓 R393 的前端把浏览器时间发到设备；本仓负责设备侧**落点**：
`tools/ztjm-capabilities/www/cgi-bin/ztjm-time-sync`（R416 同款能力件链，接线步装进
`openwrt/files/www/cgi-bin/`、755）。

```
/cgi-bin/ztjm-time-sync?t=<浏览器 epoch 秒>
/cgi-bin/ztjm-time-sync?ts=YYYY-MM-DD%20HH:MM:SS   （北京时间本地串，兼容 + / %3A）
```
严格校验：`t` 纯数字 10~11 位、范围 2000~2100；`ts` 严格 19 字符格式；两者都不带注入字符空间。
通过后 `date -s "<本地时间串>"`，再写 `/etc/ztjm-time-synced`（内容为诊断串）。

### 二、同步后不回弹的关键（不动 sysfixtime 脚本）

上游 `S00sysfixtime` 取 `/etc` 下**最新文件 mtime** 落地。R260 的 `/etc/ztjm-build-stamp`
mtime = 编译当天当时，是**出厂默认基准**；用户同步后 `touch /etc/ztjm-time-synced` 的
mtime = **浏览器同步时刻**（通常晚于编译当天）→ 下次开机 sysfixtime 取到的就是用户同步时刻，
**不再被编译当天标记拉回**。全程不新增 `init.d`/`rc.d` 写者、不写 uci、零常驻、零开机回灌。

- 出厂默认仍是编译当天（未同步过的机器开机 = 编译当天，用户早先口径不破）；
- 浏览器时间若**早于**编译当天，标记更老、sysfixtime 仍取编译标记 → 重启后回到编译当天，属保护；
- 本机无 RTC（TTL 实证 `hctosys: unable to open rtc device (rtc0)`），断电期间时钟不推进，
  重启后从「上次同步时刻」起步而非「同步时刻 + 断电时长」，这是无 RTC 的固有限制，不是回灌 bug；
- `date -s` 需 root：uhttpd 默认以 root 运行，CGI 继承该权限；若日后降权需同步给 CGI 授权。

### 三、给主题仓的意见（本仓不造前端）

前端「同步浏览器时间」请求请打到 `/cgi-bin/ztjm-time-sync?t=<Math.round(Date.now()/1000)>`
（或 `ts` 本地串），按 `{"ok":true,"synced":true}` 判定成功；R393「时间同步只挂 DOMContentLoaded、
零新增定时器/常驻」的口径不变。前端若已用别的 CGI/ubus 名，按本件路径对齐或加别名即可。

### 四、接入与实证
`install-ztjm-capabilities.sh` 的 KEY、chmod、装配树硬回读同步加件；
`test-ztjm-capabilities.py` 每树加 7 条断言（JSON 输出 / 双入参 / epoch 范围 / ts 格式 /
`date -s` / 同步标记 / sysfixtime 消费链 / 无新增 init.d）；
`check-theme-r322-align.sh` +3、`test-no-ambiguity.py` +2、`CHECKSUMS.sha256` 同步。
逐项实证见 `交付/最新配置清单与日志.md` §十七。

**如实边界**：本仓提供设备侧能力件与持久化标记，前端实际请求路径/参数以主题仓实机为准；
未跑真 `make`、未实机复刷。验收串见 §十七。

## 🟢 R420 · #44 编译失败根修（git 素材 644 ≠ 装配树不可执行）

### 一、失败实况（线上实证）
Run `52495072195` / commit `72590a1`，**9 个 build job 全挂在 step10「接线（按模式固化配置 + 根入口定型）」**
（09:55:06→09:55:06，1 秒内），11~14 步 skipped、release 未发版、Artifacts 空；
9 条 error annotation 全是 `Process completed with exit code 1.`，**无 `::error::` 文本**；
10 warnings 是 `actions/checkout@v4` 的 Node.js 20 弃用提示，99 notices 是 step8 的
`[r29.24 repair]` / `[devices]` / `[purge]` 常规输出——都与失败无关。step9 拉主题包**成功**。

### 二、根因（线上 clone 复现，非推测）
把 `72590a1` 原样 clone 后跑接线步第一组桩：
```
$ python3 tools/test-ztjm-capabilities.py
RESULT: FAIL (72 checks, 4 failed)
  ❌ src www/cgi-bin/ztjm-role 可执行
  ❌ src www/cgi-bin/ztjm-time-sync 可执行
  ❌ src usr/libexec/rpcd/ztjm 可执行
  ❌ src usr/lib/ztjm/ztjm-speed.sh 可执行
```
`git ls-tree` 实证 `tools/ztjm-capabilities/` 下**全部 100644**（连 R416 的旧 `ztjm-role` 也是），
GitHub 上传/zip 落地不保留 +x；而本地 `mode3` 里这些件被 `chmod 755` 过、交付 zip 也存了 755
→ **本地桩全绿、CI 一跑就挂**。`install-ztjm-capabilities.sh` 本来就在装配树 `chmod 755`，
`test-ztjm-capabilities.py` 的 `check_caps(CAP,'src')` 却额外要求**源素材目录**也 +x，
`check-theme-r322-align.sh` 还埋了同型第二道断言。桩失败走普通 `❌` + `RESULT: FAIL` + `exit 1`，
不产生 `::error::` 注解——与 #44 的 annotation 形态逐项吻合。
**#44 是 R416/R419 能力件链首次进 CI，旧护栏的源 +x 假设第一次暴露，不是主题仓/配置/包集合问题。**

### 三、修法（判据归位，行为零改动）
| 处 | R420 |
| --- | --- |
| `test-ztjm-capabilities.py` `check_caps()` | `tag=='src'` 只断言源素材**在位**（git 644 正常）；`--tree`/`--image` 仍严格回读装配树 `+x` |
| `check_chain()` | 消歧「4 件」→ 按 `FILES` 实际件数；新增 `chmod 755` 覆盖全部 `EXEC` 项断言 + 源 644→装配树 755 离线正/负例 |
| `check-theme-r322-align.sh` | 去掉 `[ -x 'tools/...' ]`，改 `[ -f ... ] && install 脚本含 chmod 755`；加 2 条不再要求素材 +x 的复核断言 |
| 消歧护栏 | `test-no-ambiguity.py` +2，`CHECKSUMS` 同步 |

**不变量**：装机脚本 `cp` 后 `chmod 755` 的落地链、`--tree` 装配树可执行硬回读、13 步 build /
5 步 release、R406 六段式 18 包、R419 浏览器时间同步能力、R418 时区/24h、R416 测速与文件传输、
R415 遥测真值链、R414 默认可覆盖、R413 安全 backport、R411/R412 两包语义与发布闸、R408 权威追新、
AX-only 与频段开关、零运行期回灌，一字未动。**本轮不改编译行为，只把护栏判据从「素材目录」挪回「装配树」。**


### 补记：同轮全仓复核扫出的另两条判红雷（一并修，不留下一轮）
- `check-theme-r322-align.sh` 的 R418 断言 `grep -cF ... config/mode/*/ztjm` 对**多文件**会输出 3 行 `1`，
  `[ 1 1 1 -eq 3 ]` 语法失败 → 用 `grep -hF ... | wc -l -eq 3`；
- R420 新增的「不再要求素材 +x」断言用了 `grep -qF` 固定串，会**匹配到断言自己那一行**自指判红 →
  改为按 `tag ==` 与 `git 644 正常` 检查能力桩判据归位。
两条都在 step10 的 `sh check-theme-r322-align.sh` 链上，不修则 #44 即使能力桩过了仍会挂。

### 四、验收与边界
覆盖上传重编后，step10 应打印 `RESULT: PASS`（能力桩）、`[r416-cap] ... 已装进 files/ 且可执行`
并继续跑完后续 11 个桩；9 个 job 全绿到 step14、release 出 18 包。
如实：本轮用线上 `72590a1` clone 复现 + 修复后同树离线桩全过，**未跑 9 套真 `make world`**；
真 runner 以推仓重跑结果为准。逐项实证见 `交付/最新配置清单与日志.md` §十八。

## 🟢 R421 · 系统后台页签点不动 / 后台卡：归属判定与本仓防回归护栏

> 用户实机（5.4 WDS-Z，刷 R412 成功版 / 主题包 v1.0.62）：进系统后台输完密码看到
> 仿 UBNT 的 `admin.htm`，点「网络 / 无线 / 日志 / 高级设置」等页签**不切换**、后台有点卡；
> 期望的 "OpenWrt 正常后台" 没有直接出现。

### 一、归属：主题仓前端，不是固件仓编译链

| 现象 | 归属 | 判定 |
| --- | --- | --- |
| 输完密码进的是仿 UBNT 的 `admin.htm`，不是 OpenWrt 原生皮 | **主题仓设计** | R402/R405 口径：系统后台 = admin.htm；「高级设置」页签里 `<a href="/cgi-bin/luci/">` 才进 LuCI 原生皮。不是缺件、不是装错包 |
| 点页签不切 / 有点卡 | **主题仓前端** | `admin.htm` 内联 `DOMContentLoaded` 页签脚本 + `ztjm.js` 的 `wireTabsAndConfig()` / `safeStep` 是主题包资源；主题仓 R395 日志自己记过同型「按钮很多但点不开 / AP 界面很卡」并修过 boot 裸串行 |

**本仓侧实证全绿（截图里的真值就是证据）**：主机名 `WDS-Z`、内核 `5.4.164`、板型 `cucc_vs010`、
CPU 13% / 内存 64%、流量曲线在动、2 个射频 —— 说明 11 项装机映射、取数 CGI 可执行、
配置固化、能力件、根入口 `index_page=ztjm.html` / `cgi_prefix=/cgi-bin` 全部到位；
`luci-base` / `luci-theme-bootstrap` / `luci-mod-*` / `cgi-io` 全 `=y`，`/cgi-bin/luci/` 底座也在。
主题仓 v1.0.62 与 v1.0.63 的 `admin.htm` **都含**六页签、`data-tab`/`data-pane` 配对、
内联页签脚本、`/cgi-bin/luci/` 直链，`ztjm.js` **都含** `safeStep` 与 `wireTabsAndConfig`，
`cascade.css` 有 `.uf-pane{display:none}` 规则 → **接线件在位，问题在 5.4 实机的运行期 JS**，
需主题仓按 Console 报错定位，本仓不造前端、不写假修复。

### 二、本仓这轮做什么（防回归，不改编译行为）

新增 `tools/test-admin-tabs.py`，接线步 `--tree` 与出货 `--image` 回读装配树/镜像内：
六页签 `data-tab`/`data-pane` 配对、内联页签脚本、`/cgi-bin/luci/` 直链、
`ztjm.js` 的 `safeStep('tabs', wireTabsAndConfig)` 与通用接线、`cascade.css` 显隐规则；
并核三份 `.config` 的 LuCI 底座、三模式 uhttpd 前缀、拉包链 11 项映射、根跳转页直链。
离线负例：删掉内联页签脚本 / `wireTabsAndConfig` → 判红，让「拉到无接线旧包却编译绿」
当场停编。**build 仍 13 步 / 5 步 release、18 包、R406 六段式、R420 判据归位等一字未动。**

### 三、给主题仓的修复意见（本仓零越界）
1. 5.4 WDS-Z 实机复现：admin.htm 点 `data-tab` 不切 `uf-pane`、后台卡。重点查
   内联页签脚本与 `ztjm.js` `boot()` 的 DOMContentLoaded 竞争/异常、`applyMode` 是否覆写
   `is-on`、后台「第二时钟镜像」的 1s `setInterval` 与唯一主心跳叠加、5s 链式 `pull` 在
   5.4 uhttpd 下有无请求堆积；请贴 F12 Console（`[ZTJM] step … skipped:` / JS 报错）。
2. v1.0.63 相对 v1.0.62 只改了「后台标题不被模式胶囊改写」，**无页签/卡顿修复** →
   本仓 #45 拉 v1.0.63 重编后大概率同现象，别把重编当修复。
3. 「高级设置」页签的 `/cgi-bin/luci/` 直链在本仓底座上可达；`bindFileTransfer()` 候选请继续
   对齐 `/cgi-bin/luci/admin/system/package-manager`（本仓 `luci-app-opkg=y`）。

### 四、实机定位串（TTL，贴回给主题仓）
```sh
curl -s http://127.0.0.1/luci-static/ztjm/js/ztjm.js | grep -c 'wireTabsAndConfig\|safeStep'
curl -s http://127.0.0.1/luci-static/ztjm/admin.htm | grep -c 'data-tab\|data-pane\|/cgi-bin/luci/'
curl -s http://127.0.0.1/luci-static/ztjm/css/cascade.css | grep -c 'uf-pane'
curl -sI http://127.0.0.1/cgi-bin/luci/ | head -1
```
浏览器 F12 Console 的报错行是主题仓定位关键。**如实边界**：本护栏保证「接线件在位」，
不能替代实机运行期排障；未跑 9 套真 `make world`、未实机复刷 R421 产物。

## 🟢 R422 · 无线开机拉起由固件仓固化（修「probe 全成功但 VAP 全 DOWN」）

> 用户实机（12-29 11:03:06 UTC 构建，WDS-Z）：TTL 显示 `ath11k c000000.wifi: ipq5018 hw1.0`、
> `ath11k soc:wifi1@c000000: qcn6122`、Q6 remoteproc up、NSS core booted、ECM init、`nss init soc nss if_num 203/215`
> 全成功；`ip a` 里 wlan0 / wlan1 存在但 `state DOWN`、`qdisc noop`、不属 br-lan，
> 全程无 `br-lan: port N(wlanX)`、无 `bss color param ... set on vdev 0`、无 hostapd 动作，
> 桥里只有 eth1 → **无线配置没被拉起（VAP 未创建）**，不是驱动/固件/BDF/校准问题。
> 备份包对照：`caldata.bin` / `qdss_trace_config.bin` 加载失败与 `UBI error: cannot attach mtd15`
> 在 12-27 成功开机日志里同款存在，是无害噪声。

### 一、根因（本仓，逐行实证）
5.4.213 三模式备份包的 `/etc/rc.local` 是：
```
sleep 10
wifi up
exit 0
```
上游 `ec46e0e` 的 `package/base-files/files/etc/init.d/done`（START=95）在 boot 时执行
`sh /etc/rc.local`；上游 generic `package/base-files/files/etc/rc.local` 只有 `exit 0`。
本仓 R405 起「所有配置由固件仓解决」，`apply-mode-config.sh` 只 cp 五个 config
（network/system/wireless/ztjm/uhttpd），**没有落 rc.local、没有落 `/etc/config/qcacfg80211`**；
`strip-upstream-basefiles.py` 又把上游 `etc/config/` 模板删净 → 开机没有任何 `wifi up` 触发者，
`/sbin/reload_config` 的 netifd reload 链不保证 QSDK cfg80211 拉起 VAP。
备份包另有 `config qcacfg80211 'config' / option enable '1'`，本仓同样缺失。
**归属：固件仓（配置固化链漏件），不是主题仓、不是上游、不是编译失败。**

### 二、修法（编译期固化，零运行期回灌）
| 文件 | 动作 |
| --- | --- |
| `config/mode/{AP,WDS-Z,WDS-K}/rc.local` | 新增，逐字同备份包形态（sleep 10 + wifi up + exit 0） |
| `config/mode/{AP,WDS-Z,WDS-K}/qcacfg80211` | 新增，`option enable '1'` |
| `tools/apply-mode-config.sh` | 循环加 `qcacfg80211`；cp `rc.local` 到装配树并 `chmod +x` |
| `tools/test-wifi-bringup.py` | 新增护栏：源/装配树/镜像逐项回读 + 离线负例（缺 wifi up / 缺 qcacfg80211 判红） |
| build.yml 接线步 / SELFTESTS / 复核 / CHECKSUMS | 同步接入，仍 13 步 build、5 步 release |

`wifi up` 只拉起**已在 squashfs 默认层的** `/etc/config/wireless`：不写 uci、不改模式、不启常驻服务、
不新增定时器、不归一原生皮；用户后续后台改无线并保存仍走 overlay、重启不回弹（R414 原则不变）。
AX-only（11axa/11axg）、AP 双频 / WDS 只 5G、HT160 默认可覆盖、R406 六段式 18 包、
R421 页签护栏、R420 判据归位全部一字未动。

### 三、验收（实机）
刷机后 `ip a` 应见 5G VAP UP 且入 br-lan、`iwinfo` 能列出接口；TTL 可见 `bss color param ... set on vdev 0`；
界面「无线」页的速率/信号/CCQ 非 `--`。定位串：
```sh
cat /etc/rc.local; cat /etc/config/qcacfg80211
wifi up 2>&1 | head -20; wifi status; logread | grep -iE 'wifi|hostapd|cfg80211'
iwinfo; brctl show; uci show wireless
```
若 `wifi up` 打印 `Interface type not supported`，那是 `/lib/netifd/wireless/qcawificfg80211.sh`
（QSDK 包）不在镜像，属上游/feeds 层，贴日志本仓再按 KEEP 补件；本轮不臆造该脚本。

### 四、如实边界
本轮按用户 5.4.213 备份包与上游 `done`/`wifi`/`ifup` 源码逐行实证 + 离线桩全绿，
**未跑 9 套真 `make world`、未实机复刷 R422 产物**；拉起后 VAP 是否 100% 起来以实机
`wifi status` / `iwinfo` 为准。主题仓零改动、零意见。

## 🟢 R423 · 5.4.213 三模式备份全量对照（无线启动 / 工作方式 / 界面正常）

> 用户要求：检索仓内三份 5.4 内核模式备份，看备份里无线启动、工作方式怎么设，
> 参考修复本仓三模式配置，保证能正常启动、界面正常；一次性核验后修复。

### 一、备份实解（44 文件/份，三份仅 3 文件不同）
`5.4系统备份文件/编译固件用的备份文件/5.4内核备份文件/` 下三份 `.tar.gz` 实解：
- **共同 41 件**里与无线/启动/界面相关的真值：
  `/etc/rc.local` = `sleep 10` → `wifi up` → `exit 0`；
  `/etc/config/qcacfg80211` = `enable '1'`；
  `/etc/config/network` = `config globals` + `force_link '1'` + `multicast_querier '0'` + `igmp_snooping '0'`；
  `/etc/config/system` = `log_size '64'` / `log_proto 'udp'` / `cronloglevel '8'` / `ttylogin '0'` /
  `urandom_seed '0'` / `CST-8` / `Asia/Shanghai`；
  `/etc/config/uhttpd` = `cgi_prefix '/cgi-bin'` / `ubus_prefix '/ubus'` / `index_page 'cgi-bin/luci'`；
  另有 `rpcd`(`$p$root`) / `luci`(argon 皮) / `dhcp` / `firewall` 与
  QSDK 私有件 `nss` / `mcsd` / `wsplcd` / `cnss_diag` / `skb_recycler` / `thermal` / `rstp` / `ssid-steering`。
- **不同 3 件**：
  `wireless`（AP 双频 `ap`；WDS-Z 5G `ap`+`wds 1` SSID `WDS-Z`；WDS-K 5G **`sta`**+`wds 1`）、
  `network`（AP/WDS-Z `.241`、WDS-K `.242`）、`system`（hostname `AP`/`WDS-Z`/`WDS-K`）。
- `备注.txt`（GBK 实转码）：WDS 只开 5G / AX / 160MHZ / 28DB、**WDS 无线侧开 STP**；
  AP 双频 / AX / 160MHZ / 28DB、**AP 无线侧开 DHCP SNOOPING**；WPA2-PSK 强制 CCMP；
  设备名 `AP+MAC`；NTP `.254`；插件以固件仓为准、MAC 用设备自己的；
  **「主题仓与备份不一致以备份为准，备份没有的以主题仓为准」**。

### 二、本轮取用与不取用（备份为准，逐项判定）
| 类别 | 处理 |
| --- | --- |
| `rc.local`(`wifi up`) / `qcacfg80211`(`enable 1`) | R422 已补，本轮保持（**无线 VAP 能被拉起的唯一动作**） |
| `network`: `config globals` / `force_link '1'` / `multicast_querier '0'` / `igmp_snooping '0'` | **本轮补齐三模式**。`force_link 1` 让桥在无线 VAP 未起时管理 IP 仍 UP → 输 IP 能进界面；关组播查询器/snooping 少报文、贴合「资源占用低」 |
| `system`: 五项日志项 | **本轮补齐三模式**（利于 `logread` 排障，无冲突） |
| `wireless` 工作方式 | **本仓已一致，一字未动**：WDS-Z `ap`+`wds1` / WDS-K `sta`+`wds1` / AP 双 `ap`；本仓更严处（AX-only `hwmode`、WDS 2.4G radio 层 `disabled 1`、5G `txpower 28`）按备注 28DB/AX 口径保留 |
| `uhttpd.index_page='cgi-bin/luci'` | **不取**：R405 现行根入口是 `ztjm.html` + `ztjm-entry` 分流，照抄会废掉 ZTJM 界面；`ubus_prefix` 由 `files/ubus.default` 开机写、`lua_prefix` 由 luci-base 提供 |
| `luci.mediaurlbase=argon` / `config led`×4 / `NTP enabled 0` | **不取**：R395 双零归一不套皮、本仓绿灯链 `test-led-ownership.py` 明确判红 `config led`、R419 浏览器时间同步 |
| `firewall` IPv6 规则 / `dhcp` dnsmasq 段 | **不取**：IPv6 红线 / dnsmasq 本仓不编 |
| QSDK 私有件（nss/mcsd/wsplcd/… 共 10 项） | **不取**：本仓 `.config` 无对应包，照抄=死配置；其运行时能力由 `kmod-qca-nss-*` / `qca-nss-fw-ipq50xx-retail` 等已 `=y` 件承担 |
| 备份 2.4G iface `ssid 'AP'` / 备份 5G 无 txpower | **不取**：本仓 `AP_WIFI` 口径、备注 28DB |

保留本仓口径：`stp '1'`（WDS）/ `stp '0'`（AP）兑现备注「WDS 无线侧开 STP」；
`ipv6 '0'` 红线；AP `proto dhcp`（有 DHCP 服务端自动取址）不退回备份 static `.241`；
时区 `CST-8` / `Asia/Shanghai`；`time_format '24h'`；全部配置仍是**出厂默认、可改可保存**（R414）。

### 三、护栏与接入
新增 `tools/test-backup-align.py`：**实解三份备份包**逐项比对本仓三模式
（备份原值断言 + 取用项 + 不取用项 + `--tree`/`--image` 回读 + 三条负例：
删 `force_link` / 退回旧 LuCI 根入口 / 照抄 LED 段均判红）；接入 build.yml 接线步 `--tree`、
SELFTESTS（42 桩）、定版复核 +2、四文档本章、交付清单 §二十一、CHECKSUMS。
**build 仍 13 步 / release 5 步、R406 六段式 18 包、R422 拉起链、R421 页签护栏、
AX-only / 频段开关 / HT160 默认可覆盖全部一字未动。**

### 四、验收串（实机）
```sh
cat /etc/rc.local; cat /etc/config/qcacfg80211
uci get network.lan.force_link; uci get network.lan.stp; uci get network.lan.ipaddr
wifi status; iwinfo; brctl show; uci show wireless
curl -sI http://172.10.10.241/ | head -1; curl -s http://172.10.10.241/cgi-bin/ztjm-data | head -c 200
```
期望：桥 UP、5G VAP 入桥（WDS 主/客各自工作方式）、输 IP 进 ZTJM 对应模式界面、13 段遥测有真值。

### 五、如实边界
本轮按三份备份实解 + 上游 `ec46e0e` 开机链 + 本仓全链桩一次性核验；
**未跑 9 套真 `make world`、未实机复刷 R423 产物**。`wifi up` 若报
`Interface type not supported`，属 QSDK `/lib/netifd/wireless/qcawificfg80211.sh`（feeds 层）缺件，
贴日志再按 KEEP 补，本轮不臆造。主题仓零改动、零意见。

## 🟢 R424 · 卡顿归因与精简优化（备份丝滑 / 编译固件慢）

> 用户口径：5.4.213 三模式备份点什么都快、丝滑；现编译固件刷机后点什么反应慢、卡顿。
> 要求判断主题仓还是固件仓问题，并精简优化包、有线无线能用、桥接稳定、无线满速。

### 一、归属判定（逐层实证，不猜）
| 层 | 备份系统 | 现编译固件 | 结论 |
| --- | --- | --- | --- |
| 根入口 | `uhttpd.index_page=cgi-bin/luci` + argon 皮 | `ztjm.html` + `ztjm-entry` 分流 + ZTJM 仿 UBNT 界面 | R405 现行口径，不改 |
| 渲染 | 原生 LuCI 静态 dispatcher，`luci.ccache=1` 模板缓存 | 主题包 `admin.htm` 内联页签脚本 + `ztjm.js` | **前端运行期在主题仓** |
| 定时器 | 无 1s/5s 轮询 | 全页唯一 `setInterval(beat,1000)` + 链式 `setTimeout(pull,5000)` + `inflight` 闸 | 主题包 R291/R395 设计，本仓不造前端 |
| 常驻服务 | 备份 `plugin-policy` 同源 | `svc_off` 14 项停 cron/umdns/odhcpd/collectd 等；`iperf3` 仅点测速单次 3 秒 | 本仓侧**零新增常驻** |

**「点什么反应慢」的直接层是主题包前端运行期**：R421 已判过同型症状（点网络/无线/日志/高级设置不显示、有点卡），
根因是 `boot()` 串行异常导致页签接线断 / 取数降级。备份系统没有这条链，所以体感差异来自界面形态而非缺件。
主题仓意见：按 F12 Console 定位 `[ZTJM] step … skipped` 与 JS 异常；核 `admin.htm` 内联脚本与
`DOMContentLoaded` 竞争、`applyMode` 是否覆写 `is-on`、后台第二时钟镜像与 1s 主心跳叠加、5s `pull` 有无请求堆积。
本仓不越界、不写假修复。

### 二、本仓侧能实证的三件事（本轮落地）
1. **软精简 6 项纯工具/跑分/诊断包**：`coremark` / `lm-sensors` / `shellsync` / `sysfsutils` /
   `ubi-utils` / `etherwake` 三份 `.config` 由 `=y` 改 `is not set`（**237 → 231**）。
   故意不进 `MUST_OFF`（不强写，避免 R265/R267 型「强依赖被 repair 强关 → package/install 失败」），
   也不进 `KEEP`；defconfig 若因依赖闭包拉回，属编译期收敛，给 notice 不判红。
2. **uhttpd 六项性能真值显式固化**（备份同款）：`max_requests '3'` / `max_connections '100'` /
   `script_timeout '60'` / `network_timeout '30'` / `http_keepalive '20'` / `tcp_keepalive '1'`。
   上游 uhttpd 默认本就同值，显式写死防上游默认漂移；**不取**备份的 https 监听与 `redirect_https`（本仓无证书）。
3. **`/etc/config/luci` 只取 `ccache=1`**（备份里高级设置页响应真值），由 `apply-mode-config.sh` 落装配树。
   **不取** `mediaurlbase=/luci-static/argon`、`config core 'main'` 等皮配置（R395 双零归一、LuCI 原生皮仍 bootstrap）。

**不变量**：KEEP 全 `=y`；`ip-tiny`/`curl`/`libwebsockets-full`/`librrd1`/`ttyd` 等「看似可砍实为依赖链」全在位；
R406 六段式 18 包、R422 无线开机拉起、R423 备份对照、AX-only 与频段开关、HT160 默认可覆盖、R414 全配置可改可保存、
R419 时间同步、13 步 build / 5 步 release 一字未动；**零新增常驻服务、零新增定时器、零运行期回灌**。

### 三、护栏
新增 `tools/test-slim-profile.py`：三份 .config 的 6 项软精简 + KEEP 逐项 `=y` + 依赖链保护名单 +
231 包数 + 三模式 uhttpd 六项 / 根入口不退 / luci 只取 ccache + `--tree`/`--image` 回读 +
四条负例（coremark 回 `=y` / 删 max_requests / 照抄 argon 皮 / 误砍 ip-tiny 均判红）。
接入接线步、SELFTESTS、定版复核、CHECKSUMS。

### 四、实机定位与验收串
```sh
# 判定卡在哪一层（TTL）
curl -s -o /dev/null -w 'uhttpd %{time_total}s\n' http://127.0.0.1/cgi-bin/ztjm-data
curl -s -o /dev/null -w 'LuCI %{time_total}s\n' http://127.0.0.1/cgi-bin/luci/
uci get uhttpd.main.max_requests; uci get luci.ccache.enable
cat /etc/config/luci; cat /etc/config/uhttpd
# 有线无线 / 桥接 / 满速
wifi status; iwinfo; brctl show; ip a
opkg list-installed | grep -E 'iperf3|cgi-io|luci-app-opkg'
```
浏览器侧 F12 → Network 看 `ztjm-data` 单次耗时与是否 5s 一轮堆积、Console 看 JS 异常行。
若 `cgi-bin/ztjm-data` 与 `cgi-bin/luci/` 都快、只有页签点击慢 → 主题包前端；
若 `ztjm-data` 本身慢 → 贴 `time_total` 与 `logread`，本仓按 KEEP/依赖链再核。

### 五、如实边界
本轮只改本仓配置层与护栏，未跑 9 套真 `make world`、未实机复刷 R424 产物；
「点什么都快、丝滑」属实机运行期质量，编译期只保证包集合、并发/超时参数、缓存开关与链路到位。

> 🔴 历史归档口径：本节 R425 的「绿灯 netdev 闪法」已被 R426 取代（现行要求闪红绿合成的黄灯），仅留作形态对照。

## 🟢 R425 · 无线流量闪绿灯（参考 5.4.213 备份 LED 设置）

> 用户口径：仓库里的 5.4 内核系统备份有 LED 设置，参考后让 LED 有无线流量数据后闪烁。

### 一、备份 LED 设置逐行实证
三份 5.4.213 备份 `/etc/config/system` 的 LED 段**完全相同**，共 4 段：

| 段 | sysfs | trigger | dev | mode | default |
| --- | --- | --- | --- | --- | --- |
| `led_wan` | `pwr` | netdev | `eth0` | `link tx rx` | 1 |
| LAN | `pwr` | netdev | `br-lan` | `link tx rx` | 1 |
| WIFI0 | `pwr` | netdev | `wifi0` | `link tx rx` | 0 |
| WIFI1 | `pwr` | netdev | `wifi1` | `link tx rx` | 0 |

即内核 **netdev LED trigger**：`link` 分量让链路 up 时常亮，`tx rx` 分量让有收发包时闪烁。
这正好是「平时绿灯、有无线流量就闪」的形态，与恒绿口径不冲突。

### 二、为什么不能整段照抄（两处实证差异）
1. **灯色归属相反**：备份 `sysfs 'pwr'` 在备份系统对应物理绿灯；但本仓 R259 已交换
   两节点的 gpios 绑定，`mesh` = GPIO31 = 物理绿灯、`pwr` = GPIO33 = 物理红灯。
   照抄 `pwr` 会让**红灯**随流量闪，绿灯链反而被搅乱。
2. **开机点灯链会覆盖恒绿**：`/etc/config/system` 一旦出现 `config led` 段，
   开机点灯链（S96led）就按 `default` 写亮度值，覆盖 DTS 的 `default-state="on"`。
   R258 LED 归属桩与 R423 备份对照桩都把该段列为禁止项，不是风格问题。

### 三、本仓修法（编译期固化，只在开机切一次触发源）
三份 `config/mode/{AP,WDS-Z,WDS-K}/rc.local` 在 R422 的 `sleep 10` + `wifi up` 之后追加：

```
绿灯 label 白名单 = mesh / yellow:system          ← 三机型 DTS 真源，绝不含 pwr / blue:system
device 候选 = wlan1 → ath1 → wlan0 → ath0 → br-lan ← 5G 优先、双频兜底、最后退桥
仅当绿灯节点存在、netdev trigger 可用、device 存在时：
    echo netdev      > /sys/class/leds/<绿灯>/trigger
    echo <真实 netdev> > /sys/class/leds/<绿灯>/device
    echo 'link tx rx' > /sys/class/leds/<绿灯>/mode
```

**只切绿灯的 trigger / device / mode**：不写亮度值、不动四别名、不动红灯、不写 uci、
不引 reload、不新增常驻服务或定时器。绿灯 DTS 仍是 `default-state="on"` + `trigger=none`，
上电与开机阶段恒绿；之后由内核 netdev trigger 接管「link 常亮 / tx rx 闪烁」。
内核若不支持 netdev trigger，或无线接口尚未就绪，守卫直接跳过 → **安全降级为恒绿**，不会变红。
无线接口名按运行时存在性探测（用户 TTL 实证 `wlan0`/`wlan1`，仓内无线配置 `ifname=ath0/ath1`），
不写死单一名字，避免 WDS 只 5G / AP 双频两种形态任一侧落空。

按 R414 原则，这只是**出厂默认行为、不是只读锁**：用户在系统后台改 LED 配置或
写自己的 `config led` 段照样能保存生效，重启不回灌。

### 四、护栏与不变量
新增 `tools/test-led-traffic-blink.py`：备份 netdev 形态留痕、三模式 rc.local 段形态、
绿灯 label 白名单只含绿灯、device 候选优先级、顺序（wifi up → 闪灯段 → exit 0）、
零亮度写者 / 零 uci 回灌、`system` 仍无 `config led` 段、三份 DTS 恒绿真源不退，
含四条负例（删闪灯段 / 写亮度值 / 白名单塞红灯 / 照抄 config led 段均判红），
`--tree` / `--image` 回读装配树与镜像。

**一字未动**：三份 DTS 与绿灯归一脚本、6 份机型专属 BDF、13 满速件与依赖闭包、
`.config` 的 231 包、R422 拉起链、`qcacfg80211`、AX-only 与频段开关、HT160 默认可覆盖、
R406 六段式 18 包、R424 软精简与 uhttpd 六项、`luci.ccache`、R419 时间同步、
13 步 build / 5 步 release。

### 五、实机验收串
```sh
cat /sys/class/leds/mesh/trigger          # 或 yellow:system（RAX3000Q）
cat /sys/class/leds/mesh/device
cat /sys/class/leds/mesh/mode
cat /etc/rc.local | sed -n '/R425/,/exit 0/p'
# 跑流量时看绿灯是否闪：另一台跑 iperf3 -s，本机 iperf3 -c <对端> -t 10
wifi status; iwinfo; brctl show
```
`trigger` 含 `[netdev]`、`device` 是实际无线接口、`mode` 含 `link tx rx` → 链路 up 常亮、
有收发包闪烁。想恢复纯恒绿：`echo none > /sys/class/leds/<绿灯>/trigger` 即可，
重启后由本段重新切回（属出厂默认，可改可保存）。

### 六、如实边界
本轮只改本仓三份 rc.local 与护栏，未跑 9 套真 `make world`、未实机复刷 R425 产物。
netdev trigger 由 5.4 QSDK 内核提供，本仓不新增内核模块；守卫保证不支持时退回恒绿。
闪烁灵敏度取决于 netdev trigger 的 `interval` 默认值与实机流量强度，需实机看一眼再定要不要再调。

## 🟢 R426 · 现行口径：无线流量闪黄灯（红绿同亮）

> 用户口径修正：「无线闪的时候要闪红绿合成的黄灯，不是只闪绿灯」。
> R425 的绿灯 netdev 闪法**已被本节取代**（仅留作形态对照，属历史归档口径）。

### 一、灯色合成真值（三机型 DTS 注释逐行实证）

| 态 | 顺序 (pwr,mesh) / (red,green) | 视觉 | 用途 |
| --- | --- | --- | --- |
| 绿 | `0.1` | 绿灯节点亮、红灯灭 | 开机与系统就绪，**恒绿** |
| 红 | `1.0` | 红灯节点亮、绿灯灭 | failsafe / upgrade |
| **黄** | `1.1` | **两颗同亮（红+绿合成）** | **WIFI/LAN 有数据** |

- VS010 / MR3000D-CI：绿灯 label `mesh`（GPIO31），红灯 label `pwr`（GPIO33，R259 交换绑定后）
- RAX3000Q：绿灯 label `yellow:system`（GPIO19），红灯 label `blue:system`（GPIO24）

### 二、实现（编译期固化，开机一次性）

三份 `config/mode/{AP,WDS-Z,WDS-K}/rc.local` 在 R422 的 `sleep 10` + `wifi up` 之后：

```
绿灯恒亮不动：DTS default-state="on" + trigger=none，本段零绿灯写操作
红灯 label 白名单 = pwr / blue:system       ← 绝不含 mesh / yellow:system
device 候选 = wlan1 → ath1 → wlan0 → ath0 → br-lan（存在性探测）
仅当红灯节点存在、netdev trigger 可用、device 存在时：
    echo netdev   > /sys/class/leds/<红灯>/trigger
    echo <真实 netdev> > /sys/class/leds/<红灯>/device
    echo 'tx rx'  > /sys/class/leds/<红灯>/mode
```

**绿灯恒亮 + 红灯随 tx/rx 亮灭 = (0,1)↔(1,1) = 平时绿灯、有无线流量闪黄灯。**

🔴 `mode` 只取 `'tx rx'`、不取备份的 `'link tx rx'`：**含 link 会让红灯在链路 up 时常亮 → 黄常亮**，
那不是"闪黄灯"。备份那套是给绿灯做"链路常亮+数据闪"，本仓红灯要平时灭，故去掉 link 分量。

仍然：不写亮度值、不动四别名、不动绿灯 trigger、不动红灯 DTS 真值、零 uci、零 reload、
零常驻服务、零定时器。内核不支持 netdev 或无线接口未就绪时守卫跳过 → **安全降级纯恒绿**。
接口名按运行时存在性探测（TTL 实证 `wlan0`/`wlan1`，仓内 `ifname=ath0/ath1`），
WDS 只 5G 与 AP 双频两种形态都不会落空。按 R414，这只是出厂默认，后台改 LED 配置可保存。

### 三、护栏与不变量
`tools/test-led-traffic-blink.py` 改为 R426 判据：红灯 label 白名单只含红灯、代码段零绿灯写操作、
`mode='tx rx'` 且不含 link、trigger 只作用于 `$R_LED`、device 候选优先级、顺序、
零亮度写者 / 零 uci 回灌、`system` 仍无 `config led` 段、三份 DTS 绿灯 on / 红灯 off 真源不退，
含六条负例（删段 / 写亮度 / 白名单塞绿灯 / 切绿灯 / mode 含 link / 照抄 config led 段均判红），
`--tree` / `--image` 回读装配树与镜像。

**一字未动**：三份 DTS 与绿灯归一脚本、6 份机型专属 BDF、13 满速件与依赖闭包、
`.config` 231 包、R422 拉起链、`qcacfg80211`、AX-only 与频段开关、HT160 默认可覆盖、
R406 六段式 18 包、R424 软精简与 uhttpd 六项、`luci.ccache`、R419 时间同步、
13 步 build / 5 步 release。

### 四、实机验收串
```sh
cat /sys/class/leds/pwr/trigger        # RAX3000Q 用 blue:system
cat /sys/class/leds/pwr/device
cat /sys/class/leds/pwr/mode           # 应为 tx rx（不含 link）
cat /sys/class/leds/mesh/trigger       # 绿灯应仍是 none，恒亮
iperf3 -c <对端> -t 10                # 对端先 iperf3 -s，看绿↔黄闪
wifi status; iwinfo; brctl show
```
想临时回纯恒绿：`echo none > /sys/class/leds/<红灯>/trigger`。

### 五、如实边界
本轮只改本仓三份 rc.local 与护栏口径，未跑 9 套真 `make world`、未实机复刷 R426 产物。
netdev trigger 由 5.4 QSDK 内核提供，本仓不新增内核模块；守卫保证不支持时退回恒绿。
闪烁灵敏度取决于 netdev trigger 默认 interval 与实机流量强度，刷完看一眼再定要不要微调。

## 🟢 R427 · 接线步页签护栏判据归位（能力级，不锁主题包实现细节）

> 编译失败实证：R427 这次 run 的接线步 `RESULT: FAIL (28 checks, 2 failed)` + exit 1，
> 两条判红都在 `test-admin-tabs.py --tree`：
> 「admin.htm 内联页签切换脚本在位」「admin.htm『高级设置』页签有 OpenWrt 原生 LuCI 直链」。
> 同轮定版复核全 OK、R405 验收串 6/0、AX-only --tree 18/0、LED 归属 --tree 35/0。

### 一、归属：本仓护栏锁死了旧主题包实现细节，不是缺件
主题仓后续版本把页签切换**统一收敛到 `ztjm.js` 的 `wireTabsAndConfig`**（正是 R421 给主题仓的
意见方向），并去掉 `admin.htm` 内联 `DOMContentLoaded` 脚本与硬编码 `/cgi-bin/luci/` 直链。
本仓 `--tree` 实测其余全 ✅：三件在位、六页签 `data-tab`/`data-pane` 齐、
`ztjm.js` 的 `safeStep`/`wireTabsAndConfig` 通用接线、`cascade.css` 显隐规则、
LuCI 底座 8 项 `=y`、根跳转页直链。只有那两条旧实现细节被当契约 → 合法新包反被判红。
与 R409「主题包未带 init.d/ztjm-role」同型，**不是主题仓坏、不是固件仓缺件**。

### 二、判据归位（不放水）
| 硬要（--tree/--image） | 软诊断（notice） |
| --- | --- |
| 三件在位 / 六页签 data-tab+data-pane 齐 / cascade.css 显隐规则 / `ztjm.js` safeStep + 通用接线 | `admin.htm` 是否含内联页签脚本 |
| **页签切换能力 = admin.htm 内联脚本 或 ztjm.js 通用接线（二选一）** | `admin.htm` 是否含 LuCI 直链 |

**高级设置可达**改由本仓侧契约保证：LuCI 底座 8 项 `=y`（`check_repo` 硬校验）+
`minimal-defaults.sh` 根跳转页含 `/cgi-bin/luci/` 直链（硬校验）+ `admin.htm` 六页签含 `adv`；
不再要求直链必须写在 `admin.htm` 里 —— 那本就是主题包内部实现，不归本仓管。

**负例升级**（5 例）：真·无接线旧包（内联脚本与 JS 接线全无）判红；
**现行新包形态（无内联脚本、JS 通用接线在）必须 PASS**（防再误判）；
历史内联形态 PASS；六页签缺一判红；css 显隐规则删判红。负例组静音输出，日志只留结论。

### 三、不变量
`build.yml` 13 步 / release 5 步、SELFTESTS **当时 44 桩**（R429 起 45 桩、R430 起 46 桩、R431 起 47 桩、R433 起 48 桩）（历史归档）、三份 `.config` 231 包、
6 份 BDF / 3 份 DTS / 13 满速件、R406 六段式 18 包、R411 归一、R412 两包语义与发布闸、
R413 backport、R414 默认可覆盖、R415 遥测、R419 时间同步、R422 无线拉起、
R423 备份对照、R424 精简、R426 闪黄灯，**一字未动**；只改 `tools/test-admin-tabs.py` 的判据。

### 四、如实边界
本轮只改本仓护栏与文档口径，未跑 9 套真 `make world`、未实机复刷。覆盖上传后重跑接线步应
`RESULT: PASS`，后续 `make` 与 18 包出货仍以真 runner 结果为准。主题仓零改动、零意见：
它按 R421 意见收敛了前端实现，本仓跟进判据即可。

## 🟢 R428 · 全仓逐行逐句核验与跨仓锁死点一次性收口

> 用户口径：「逐行逐句核验代码文件，保证这一次一次性编译成功，不要老修修补补了」。
> 本轮不新增编译行为，把真 CI 全链逐条复跑，并收掉最后一个会在下轮判红的跨仓锁死点。

### 一、全链核验结果（按 build.yml 真顺序逐条实跑）

| 段 | 结果 |
| --- | --- |
| 语法层 | 58 个 `.py` / 14 个 `.sh` / 3 份 `rc.local` / YAML 全通过；build 13 步、release 5 步 |
| workflow 引用 | 37 个 `tools/` 文件全部在位，0 缺失 |
| B07 配置装配（三机型各一遍） | slim / ensure-deps / pin-target / check --repair / check 无参 / ensure-fullspeed **全 exit=0**；`MUST_OFF 60 全 not set｜MUST_KEEP 66 全在位` |
| B08 拉包后 | apply-mode-config WDS-Z exit=0（配置 + R422 拉起链固化） |
| B09 接线 | minimal-defaults --stamp / install-ztjm-capabilities / **17 个 --tree 桩全 0 失败**（模拟主题仓新包形态、版本戳 `v1.0.99` 追新） |
| 定版复核 | `check-theme-r322-align.sh` **674 OK / 0 FAIL** |
| B10 | stage-local-board-assets / apply-led-dts-mode 全 exit=0 |
| B12 出货 | **9 套实跑 9/9 exit=0** → 18 个 R406 六段式包 |
| R03 发布闸 | 无 sha 21/0、带 sha 24/0 |
| R04 下载页 | 3 机型 / 18 直链 / 4 份页面产物 |
| 全仓 | 当时 44 个 SELFTESTS 全 PASS（R429 起 45、R430 起 46、R431 起 47） · 逐行核验 976/0 · 消歧 40/0 · CHECKSUMS 141 条 0 失败 |

### 二、收掉的最后一个跨仓锁死点
R427 已把页签护栏改成能力级，但 `check_tree` 里仍硬要主题包 JS 的**两个内部函数名**
（`safeStep` / `wireTabsAndConfig`）。主题仓再重构一次前端就会重演 R409 / R427 的判红 ——
这正是「老修修补补」的病根。R428 把它们降为**形态 notice**，硬闸只留结构契约：

```
硬要：三件在位 / 六页签 data-tab+data-pane 齐 / cascade.css 显隐规则 /
      页签切换能力 = admin.htm 内联脚本 或 ztjm.js 含 data-tab 接线痕迹（不限函数名） /
      高级设置可达 = 本仓侧契约（LuCI 底座 8 项 =y + 根跳转页直链 + adv 页签）
notice：safeStep / wireTabsAndConfig / admin.htm LuCI 直链 有无（打印形态，不判红）
负例 6 例：真·无接线旧包判红 / 现行新包 PASS / JS 重构形态 PASS /
           历史内联 PASS / 六页签缺一判红 / css 显隐删判红
```

**不是放水**：拉到完全没接线的旧包、少页签、显隐规则丢失仍当场判红；只是不再替主题仓
规定它内部函数叫什么名字。本仓负责的是「装进镜像的包具备页签接线能力」。

### 三、不变量
build 13 步 / release 5 步、SELFTESTS 44 桩、三份 `.config` 231 包、
6 份 BDF / 3 份 DTS / 13 满速件、R406 六段式 18 包、R411~R427 全部编译期与运行期真值，
一字未动；只改 `tools/test-admin-tabs.py` 的判据与文档口径。

### 四、如实边界
本轮是离线全链复跑 + 护栏收口，**未跑 9 套真 `make world`、未实机复刷**；
真 runner 仍受上游源码树、网络下载、GitHub Actions 调度影响。覆盖上传后重跑，
接线步应全 `RESULT: PASS`，后续 `make` 与 18 包出货以真 run 为准。

## 🟢 R429 · 上游更新核验：不用跟、不升 PIN，锚点口径固化

> 用户问「我们 FORK 的上游仓库好像更新了很多东西，是不是要参考更新一下」。
> 线上逐行核验结论：**本仓直系上游源码树零更新；看到的更新分两处，都不该进本仓编译**。

### 一、归属判定（2026-12-30 线上实证）

| 对象 | 最新状态 | 是否要跟 |
| --- | --- | --- |
| 本仓 fork 上游 `FlyFish-go/H3C-RT3000-Product-R1@main` | HEAD = `ec46e0e179bc`（2026-11-13），tag `r14^{}` 同 sha | **不用**：与本仓 `REPO_REF` 完全一致，零新提交 |
| 同上 `gh-pages` 分支（插件源站） | 2026-12-05 两次 `extra:` 更新：EasyTier 2.6.4 / luci-app-easytier、ua3f 3.7.0 / UAmask 0.4.3 / h3c-campus | **不适用**：运行期 opkg 源站内容，本仓 B06 仅 4 个官方 feed、不接 extra 源 |
| 6.18 仓 fork 上游 `FlyFish-go/H3C-Magic-NSS@h3c-magic` | 12-21~12-27 大更新：Merge OpenWrt main as of 12-21、Merge kuncy7/openwrt-nss-edma through `10dc2e86d3` for pre.9、ci pin pre.9 feeds、uclient 长头补丁上游化、nat46 MAP-T 移植、ipq-wifi 2.4G 校准恢复、luci-app-nss 卸载诊断、README 描述 pre.9 等 | **属对方仓**：按「只出本仓固件，给对方仓库出意见」零越界 |

GitHub 网页 `parentRepo` 实证本仓 fork 自 R1；`git ls-remote --heads --tags` 与 commits atom 逐条比对。
用户印象里的「更新了很多东西」对应后两行，不是本仓的 5.4 源码树。

### 二、为什么不能「顺手升一下」
刚成功的 1h+ 编译基线锁在 `ec46e0e`：三机型 device 注入形态、`image/Makefile` 的
`sysupgrade.bin` 归一（R411）、13 满速件与依赖闭包（R265/R266）、ECM Makefile 条件、
`upstream-first.py` 的 8 条同线修复与 `--dedup`、6 份专属 BDF / 3 份 DTS 全部按这棵树实证。
B04 本来就是**锁 PIN 语义**：先 `clone --depth 1 -b main`，HEAD≠`REPO_REF` 时
`fetch --depth 1 origin "$REPO_REF"` + `checkout FETCH_HEAD`，上游 main 再怎么动也不会自动进编译；
只有 `upstream-first.py --check` 预检不过才回退 kkstone 基线。升 PIN = 推翻全部实证。

### 三、本轮修复优化（护栏与消歧，零编译行为变更）
新增 `tools/test-upstream-anchor.py`（离线、零联网）：
```
① env 锚：REPO_URL / BRANCH / PIN / FALLBACK_* / ZTJM_REPO / TZ 一字不改
② B04 语义：浅克隆 → HEAD≠PIN 取回 PIN 并 checkout → 预检 → 仅预检失败才回退 → 打印 source-commit
③ 不接 extra 源：feeds 步仍 4 个官方 feed；workflow 无 gh-pages/distfeeds URL；
   三份 .config 不含 easytier/ua3f/uamask/h3c-campus/sing-box 等 12-05 新包
④ upstream-first.py 的 5.4 内核锚 / 8 条同线修复 / --dedup / 永不直接判红 口径不退
⑤ 四文档 R429 章节 + 交付清单 §二十四 + SELFTESTS(45) + CHECKSUMS
负例 4 例：改 PIN / 删 checkout 判据 / 接 extra 源 / .config 混入 gh-pages 新包，均判红
```
**一字未动**：`REPO_REF`、13 步 build / 5 步 release、三份 `.config` 231 包、
6 份 BDF / 3 份 DTS / 13 满速件、R406 六段式 18 包、R411~R428 全部编译期与运行期真值。

### 四、给 6.18 仓的意见（零改动）
`H3C-Magic-NSS@h3c-magic` 的 12-21~12-27 批次里，与 6.18 仓 `nwrt/` 直接相关的是
`Merge kuncy7/openwrt-nss-edma through 10dc2e86d3`、`ci: pin pre.9 feeds`、
`uclient: drop the long header patch now included upstream`（上游已含则删本地补丁，避免 `git apply` 重复判红）、
`nat46: carry the MAP-T patches over to the 2026-12-14 source`、`ipq-wifi: restore six 2.4 GHz calibration piers`。
建议对方仓按自身 R396 主件锚与 `ci-gate.sh` 的 sha 口径逐项对齐后再决定是否跟进；
**本仓不代为改仓，也不把这些 6.x 补丁并进 5.4 的 `patches/` 根目录**（直系上游唯一来源护栏）。

### 五、如实边界
本轮是线上归属核验 + 仓内护栏/文档收口，未跑 9 套真 `make world`、未实机复刷；
GitHub API 曾限流，分支/tag/提交时间线改由 `git ls-remote` 与 commits atom 复核，结论一致。
以后上游真更新时，先按本桩判据核「是 main 源码树 / gh-pages 插件源 / 对方仓」三类，
再决定是否动 PIN —— 不再凭「好像更新了」盲跟。

## 🟢 R430 · 主题仓 v1.0.69 最新包对接核验与能力面补齐

> 用户口径：「主题仓更新了一些东西，看看固件仓要拉取核验、修改修复优化；最终把主题包
> 安装好、能正常使用，有主题有界面，所有数值都正常显示」。
> 本轮按主题仓 **HEAD `9a1c141`（= tag v1.0.69 = 最新 Release，12-31）** 逐行实读，
> 构造三模式真源码等价装配树跑完整 B08+B09 链，并补齐唯一真缺口。

### 一、主题仓这次更新了什么（线上实证）

```
main HEAD 9a1c141 (2026-12-31 03:34Z)；releases v1.0.62→.63→.64→.65→.69
12-29 04f71a5c 统一后台入口并修复页面运行链（v1.0.64）
12-30 c3c4d6ec 延后能力探测以改善首屏响应（v1.0.65）
12-30 7cf5e5ce 为网口状态添加双态图标并更新核验材料
12-30 c80c14ab 补充 LuCI 界面方案调研与参考链接
12-31 853370b3 Validate SDK reachability before release selection
12-31 250fe181 Use Release digests to verify SDK cache
12-31 9a1c141d Prefer cached x86_64 SDKs in release builds（v1.0.69）
```
主题仓侧已修完的真问题（`docs/R413-刷机后主题与界面逐行核验报告.md`、
`firmware-integration/R411`/`R412` 意见单）：双 1s 定时器 / 双页签接线（R410）、
4 条文件传输能力探测抢首屏（R411，改首次取数收尾后触发、超时 2500→1200ms）、
HttpOnly 会话下已登录仍弹登录页（R413 改 `authGate(d)` 用 `system.authed`）、
接口表/路由表恒 `--`（R413 新增 `net_interfaces()` / `net_routes()` 真值）。

### 二、包体契约没变 → 本仓拉包/装机/护栏零改动需求

| 契约 | v1.0.69 真值 | 本仓判据 |
| --- | --- | --- |
| 三模式包 | `ztjm-theme-ap` / `-wds-master` / `-wds-client`，各 `.ipk` + `.apk` | `mode_packages` 三数组 |
| 装机件 | **11 件**（共享 8 + 模式专属 3），零 `/etc/config`、零 init.d、零运行期包依赖 | `fetch-mode-theme.sh` KEY 11 项 |
| CGI 权限 | `ztjm-data` / `ztjm-entry` 由 `$(INSTALL_BIN)` 装 755 | R415 解包还原 `m.mode` |
| 取数 | **13 段** JSON，新增 `interfaces`/`routes` 真值（依赖 `ip -4` + `awk` + sysfs） | `test-ui-telemetry.py` SEGMENTS |
| 清单 | `latest-release.json` **schema5**，`assets.ipk.<pkg>.url` 具体 tag 直链、`compat.ipk.MODE`、`recommended`、`formats.ipk.magic_actual`、MIN 24KiB | R407/R408 契约硬核验逐字段一致 |
| 后台 | `admin.htm` 六页签、唯一后台、只读展示 + 能力入口 | R428 能力级判据（不锁 JS 函数名） |

**三模式等价装配树（按 Makefile install 段逐行构造）跑完整 B08+B09 链**：
`apply-mode-config` → `minimal-defaults --stamp` → `install-ztjm-capabilities` →
9 个 `--tree` 桩（admin-tabs / r405-mode / ax-only / led-ownership / wifi-bringup /
led-traffic-blink / backup-align / build-time / ztjm-capabilities）**三模式全 0 失败**。
拉包链权威追新与 schema5 判据与主题仓 `release.yml` 生成段逐字段对得上，不需升版本锚。

### 三、唯一真缺口：界面真按钮的能力面（本轮已修）

主题仓 v1.0.69 `ztjm.js` 的真按钮路径（有页面落点，不是死代码）：

| 主题包路径 | 页面落点 | 本仓 R430 前 | R430 后 |
| --- | --- | --- | --- |
| `ubus ztjm.speed` / `?speed=1&ip=` | 三页 `data-tool="speed"` | ✅ 有 | ✅ |
| `?serve=1` | 对端一次性服务端 | ✅ 有 | ✅ |
| `ubus ztjm.ping` / `?ping=1&ip=` | 三页 Ping 窗口「开始」 | ❌ | ✅ |
| `ubus ztjm.kick` / `?kick=1&mac=` | 客户端表「退出」 | ❌ | ✅ |
| `?timesync=1&epoch=` | 后台 `btnSyncBrowserTime` | ❌（本仓只有 `/cgi-bin/ztjm-time-sync?t=`） | ✅ |

**修法（编译期能力件，零运行期回灌）**：
- 新增 `usr/lib/ztjm/ztjm-net-tools.sh`：`ping`（单次 `ping -c 1 -W 1 -q` → `ok`/`rtt_ms`，严格 IPv4）、`kick`（`iw dev <运行时 VAP> station del`，严格 MAC）、`timesync`（`date -s` + `/etc/ztjm-time-synced` mtime=浏览器时刻，与 R419 同款不回弹）；取不到真值一律 `ok:false` / `null`，不编造。
- `www/cgi-bin/ztjm-role` 扩成 5 条兜底（speed/serve/ping/kick/timesync）+ 能力件存在性守卫（缺件仍回 JSON，不吐 HTML）；`usr/libexec/rpcd/ztjm` 的 `list`/`call` 扩到 speed/ping/kick 三方法；ACL 三组同步放行三方法。
- `install-ztjm-capabilities.sh` 第 6 件能力件落地、chmod 755、ACL 硬回读；`test-ztjm-capabilities.py` 扩到 88 项。
- 新增 `tools/test-theme-v169-contract.py`（46→SELFTESTS 第 46 桩）：钉死清单 schema5 全字段、11 件、13 段、三模式真值、5 端点 + 3 ubus 方法、零回灌，5 例负例判红。

**不变量**：13 步 build / 5 步 release、三份 `.config` 231 包、6 份 BDF / 3 份 DTS / 13 满速件、
R406 六段式 18 包、R411~R429 全部编译期与运行期真值；`.config` 一个包没动
（新增 `interfaces`/`routes` 需要的 `ip -4` 由 `ip-tiny=y`、`awk` 由 `busybox=y`、sysfs 由内核提供，全在位）。

### 四、配置可改可保存的分工（如实，防歧义）

v1.0.69 `admin.htm` 的 adv 页签明写「本页只做只读展示与能力入口，不写 uci、不改配置」；
`cfgget/cfgsave/passwd/reboot` 是 `ztjm.js` 保留的**历史死代码**（现行页面无 `data-cfg-key` 落点）。
本仓 `ztjm-role` 对这些动作统一回**明确 JSON 拒绝**，不假装有能力、不返回 HTML 给 XHR。

用户「所有配置都能手动改、改完能保存」由 **R414 原则**承担：编译期 `config/mode/<模式>/*`
只进 squashfs 只读层作出厂默认值，后台/uci 改的写进 ubifs overlay，开机无回灌、重启不回弹
（IP/设备名/5G 频宽 `HT80`/`HT40`/信道/功率/SSID/密钥同理）。
**给主题仓的意见**：若要在 ZTJM 界面内放配置卡，需主题仓恢复 `data-cfg-key` 输入卡并明确
`cfgsave` 落点（尤其频宽要同步写 `/etc/config/wireless` 的 `htmode`，不能只写 `/etc/config/ztjm`
的 `htmode_5g`，否则「界面改了 80MHz 但实际没变」）；本仓再按契约补端点，零越界。

### 五、验收与如实边界

实机验收串（刷 R430 产物后）：`curl http://127.0.0.1/cgi-bin/ztjm-data` 看 13 段（含
`interfaces`/`routes` 数组有真值）、`system.authed`；输 IP 进对应模式界面看 `data-k` 非 `--`；
点「测速」「Ping 窗口开始」「退出」「同步浏览器时间」四个按钮看 JSON 真值；F12 Network 核
`ztjm-data` 与 4 条能力探测耗时（主题仓 R411 判定分界）。

**如实**：本轮是主题仓 HEAD 真源码逐行核验 + 三模式等价装配树全链实跑 + 本仓能力件补齐，
**未跑 9 套真 `make world`、未实机复刷**；`releases/download` 在沙盒仍 403，包体内容以
主题仓 Makefile install 段构造的等价树验证。推仓重编后真 runner 出 18 包才是最终验收。

## 🟢 R431 · run #48 `exit 128` 根因与 B04 自愈修复（一次性根修）

> Actions run `52903479064`（head `d209c7f`，12-31 04:44 UTC）：8 个 build job
> 全部在「拉取上游源码树」**0 秒** `Process completed with exit code 128`，
> 8 errors / 9 warnings（warnings 全是 Node.js 20 deprecated，无关）。

### 一、根因（线上逐行实证，不是猜）

```
job 页 data-number=5 / data-name=拉取上游源码树 / data-conclusion=failure
  前一步（初始化编译环境）04:45:10→04:45:51 共 41s；本步 04:45:51→04:45:51 共 0s
codeload 取 d209c7f 全树：仓里多出一个 openwrt/ 真目录（11 个文件）
  openwrt/files/etc/config/{luci,network,qcacfg80211,system,uhttpd,wireless,ztjm}
  openwrt/files/etc/rc.local、uci-defaults/{90-mode-hostname,91-ap-lan-fallback}、ztjm/role
  与线上 CHECKSUMS（143 条，与本仓逐字节一致）无交集 → 属误传残留，不是交付真源
B04 的 cwd 默认 = $GITHUB_WORKSPACE，旧首行：
  git clone --depth 1 "$REPO_URL" -b "$REPO_BRANCH" openwrt
  → fatal: destination path 'openwrt' already exists and is not an empty directory.
  → exit 128（8 个 job 同一形态、0 秒失败，完全吻合）
```

**来源如实**：这 11 个文件来自上一轮 R430 交付包——本轮核验时用 `mode3/openwrt/files`
作临时装配树，打包前没清干净，`+13.0MB` 包里误收了 `mode3/openwrt/` 的 18 个 zip 条目
（11 文件 + 7 目录）。用户覆盖上传后与 R430 真源一起进 `d209c7f`，于是撞上 B04 的 clone。
**是交付包污染，不是固件仓代码/配置/满速件的问题**，也不是上游或主题仓更新导致。

本地逐字实跑复现（同一份误传残留、同一组 env）：
```
旧 B04 → exit=128 / fatal: destination path 'openwrt' already exists and is not an empty directory.
R431 B04 → exit=0 / ::warning::[B04] 检出树含误传 openwrt/ 装配残留，清理后 clone
            [upstream] ✅ 直系 5.4 上游树预检通过（r14 自带 8/8 条同线修复）
            source-commit.txt = ec46e0e179bc1f8577c77cf311365f46aabe810f
```

### 二、修法（三管齐下，13 步结构不动）

1. **B04 自愈**：clone 前判 `[ -d openwrt ] && [ ! -L openwrt ]`（只清真目录、不碰 CI 符号链接），
   `::warning::` 留痕后 `rm -rf openwrt`；再加 9 job 并发 shallow clone **三次重试**、
   全败 `::error::`；PIN 分支与 kkstone 回退分支各加 `[ -s .git/FETCH_HEAD ]` 守卫，
   PIN 分支 checkout 后断言 `HEAD == REPO_REF`（不静默错树）。
   → **线上仓里现在还留着的 `openwrt/` 残留不用先删也能编译过**（覆盖上传不会删目录）。
2. **交付包排除**：打包用 `zip -qr ... mode3 -x 'mode3/openwrt/*'`，本地临时装配树已清，
   包内零 `openwrt/` 条目；建议推仓后顺手 `git rm -r openwrt` 把残留从 git 删干净。
3. **护栏** `tools/test-b04-clone-guard.py`：钉死自愈判据/顺序、三次重试、两处 FETCH_HEAD
   守卫、错树断言、原口径不退、核心清单不收 openwrt/ 条目、13 步结构；5 例负例判红。
   对仓内仍存在的残留只出 notice 不判红（**故意**：线上仓覆盖上传后残留仍在，硬判会再次判红）。

### 三、不变量（一字未动）
`REPO_REF` / `FALLBACK_*`、13 步 build / 5 步 release、三份 `.config` 231 包、
6 份 BDF / 3 份 DTS / 13 满速件、R406 六段式 18 包、R411~R430 全部编译期与运行期真值、
主题包 v1.0.69 对接能力件。**只改 B04 的 run 块 + 新增护栏/文档**。

### 四、应用与验收
`unzip -o <R431包> -d <仓根>` → push → Run workflow。B04 会打印一条
`::warning::[B04] 检出树含误传 openwrt/ 装配残留`（有残留时才有），随后 clone 成功、
`[upstream] ✅ ... 8/8`、source-commit = `ec46e0e`；后续 13 步按既有真链走完出 18 包。

**如实边界**：本轮线上根因核验 + 旧/新 B04 逐字实跑 + 仓内全链护栏复验，
未跑 9 套真 `make world`、未实机复刷；9 个 job 的完整编译仍以真 runner 为准。

## 🟢 R432 · 出厂登录口径消歧（root 是账号、admin 是密码）

> 实机反馈：刷 12-31 13:15 批次后「登录系统后台，输入 admin 密码错误」。
> TTL 三条只读自查（WDS-Z 实机，逐字贴回）：
> ```
> root@WDS-Z:/# awk -F: '$1=="root"{print $2}' /etc/shadow
> $1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.
> root@WDS-Z:/# ls -l /etc/shadow
> -rw-------    1 root     root           214 Dec 31 13:19 /etc/shadow
> root@WDS-Z:/# uci get uhttpd.main.index_page
> ztjm.html
> ```

### 一、判定：固件侧全绿，不是编译坏、不是口令被改
| 证据 | 结论 |
| --- | --- |
| root hash = `$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.` | 与 `assets/ttl-banner/shadow` 首行逐字节一致 = `openssl passwd -1 -salt nwrt2026 admin` → **出厂默认口令就是 admin** |
| `-rw------- root root` | 接线步第 ④ 条 `chmod 600` 落地，权限/归属正确 |
| `index_page=ztjm.html` | 根入口链正确，输 IP 进 ZTJM 界面 |
| 214 B vs 仓内 149 B（5 行） | 构建期各包追加系统账户行（正常），**root 行未被覆盖** |

`/etc/shadow` 存的是单向 hash，**明文查不出来**；能查的只是"是否仍为出厂默认"，命令就是上面那条 `awk`。TTL 紫色框的「默认口令 admin（出厂，尚未修改）」是固件内置的只读显示层，改密后自动不再显示。

### 二、真因：两处面向用户的页面都不写出厂口令
- 主题仓 v1.0.69 `login.htm` 自 R379 起 hint 改为「口令由固件系统管理（出厂口径见固件仓说明），请及时修改；本页不保存任何口令」，**删掉了老版「默认账号为 root，密码为 admin」**；账号框虽默认 `value="root"`，但 `admin` 字样只出现在失败提示「账号或密码错误，请重试」附近。
- 本仓 `tools/make-download-page.py` 的 `CRITICAL` 块 / `release-body.md` / `step-summary.md` 讲了 IP、频宽、UBOOT/SYS、13 段遥测，**唯独没写登录账号口令**。

→ 容易把 `admin` 填进账号栏（账号应为 `root`），或浏览器 `autocomplete="current-password"` 自动填了旧密码覆盖。**不是仓内代码/配置/满速件的问题，不需要重编固件。**

### 三、本轮修法（只改本仓页面消歧，零编译行为变更）
`tools/make-download-page.py` 三处同步加「出厂登录」段：
```
账号 root、口令 admin（明确 admin 是密码、不是账号；账号栏默认已填 root）
TTL 紫色框或 awk -F: '$1=="root"{print $2}' /etc/shadow 可只读自查
passwd 改过后写 overlay、重启不回弹，登录画面不再显示任何口令
```
`tools/test-download-page.py` 加 7 条断言（三处页面一致 + 自查命令在位），27 → 34 项。
13 步 build / 5 步 release、当时 47 个 SELFTESTS、当时 144 条 CHECKSUMS 条目数、`assets/ttl-banner/shadow`、三份 `.config`、DTS/BDF/满速件、R406 18 包六段式、R411~R431 全部真值**一字未动**。

### 四、临时用法 / TTL 一键判定
1. 浏览器**无痕窗口**（避开自动填充），账号 `root`、密码 `admin`；TTL 下 `passwd` 可随时重设成自己记得的密码（写 overlay、重启不回弹）。
2. TTL 下不必进后台也能改配置（`uci` 命令直接改 `/etc/config/*` 并 `uci commit`）。
3. 把"填反"与"登录链"分开的一键判定：
   ```sh
   curl -s -i -X POST http://127.0.0.1/cgi-bin/luci \
     -d 'luci_username=root&luci_password=admin' | head -20
   ```
   `302 + Set-Cookie` → 凭据正确、密码没坏，问题在浏览器填充或前端跳转；`200` 且返回登录页 → 凭据被拒，贴输出再深挖。

### 五、给主题仓的意见（本仓零越界）
`login.htm` 的 hint 建议补回一句「账号 root；出厂口令见固件仓 TTL 紫色框 / 下载页」，或在账号框旁标「用户名 root」；`fetch(redirect:'manual')` 的 opaqueredirect 与 `R413 authGate` 的 `system.authed` 判定若导致 302 后仍弹回登录页，按 Console 定位。本仓不造前端、不写假值。

**如实边界**：本轮线上实机三条输出核验 + 仓内真值链比对 + 页面消歧与护栏，**未跑 9 套真 `make world`、未实机复刷**；页面改动在下次 Run workflow 的 release 步生效，已出货的 `default.html` 不会自动变。

## 🟢 R433 · 现行速览（登录 500 与无线 DOWN 一并根修）

> **'+TLDR+'**

实机两条证据：`POST /cgi-bin/luci` 返回 `500 /etc/config/luci seems to be corrupt, unable to find section 'main'`；`ip a` 显示 `wlan0/wlan1 DOWN`、不入 br-lan。账号 `root` / 口令 `admin` 一直是对的（TTL 紫色框与 `/etc/shadow` 真值哈希为证）。

- **登录**：R424 把 `/etc/config/luci` 削成只有 `ccache` 一段，覆盖 luci-base 主配置；Lua dispatcher 读 `core main` / `sauth` / `themes` / `languages` 四处，缺一即 500。现补全完整主配置，`mediaurlbase=/luci-static/bootstrap`（不取备份 argon 皮）。
- **无线**：R422 照搬 5.4.213 备份的 QSDK 私有形态（`qcawificfg80211` / `11axa` / `ath0` / `HT160`），而现行树只有 `/lib/netifd/wireless/mac80211.sh` → `wifi up` 不识别、VAP 全 DOWN。现改 `mac80211` + `band 2g/5g` + `HE40/HE160`（HE=AX，主题仓 `ht_mhz()` 可回读频宽），`rc.local` 加一次异步二次拉起；`qcacfg80211` 仅留兼容占位、不参与判据。
- **现行数字**：13 步 build / 5 步 release、**48 个自检桩**、**146 条 CHECKSUMS**、新增 `test-boot-login-chain.py` 护栏（接线步 `--tree` 回读）；历轮「当时 44/45/46/47 桩、144 条」均为历史归档。
- **验收串**：`curl -i -X POST http://127.0.0.1/cgi-bin/luci -d 'luci_username=root&luci_password=admin'` 应得 `302 + Set-Cookie`；`wifi status` 与 `ip a` 应见 `wlan0/wlan1` UP 并入 br-lan；`uci show wireless | grep htmode` 为 `HE40/HE160`，可后台改 `HE80/HE40` 写 overlay、重启不回弹。

**不动**：出厂 shadow 真值、三份 `.config` 231 包、DTS/BDF/满速件、R406 18 包六段式、R411~R432 全部真值。详见交付清单 §二十八。

## 🟢 R434 · 6.18 同型症状一次性核验与后台会话链根修

> 用户给的是 **6.18 内核 AP 模式**截图：5G SSID 显示 `WDS-Z`（串了 WDS 主真值）、2.4G 栏「射频接口」回退成 `wireless.@wifi-iface[1]`、信道/频点/功率/噪声/SNR 全 `--`、射频数量 4、在线客户端 0；并反馈「密码对了进后台，点什么都返回让输入密码，高级后台什么都点不了」。本轮一次性核验 5.4 三模式全部配置、取数口径与会话链。

**先答「是不是 SSID/接口不对导致无线没启动」：不是。** 界面显示错是「配置串档 + VAP 没起来」的**投影**，不是原因：
- SSID `WDS-Z` 出现在 AP 模式 = AP 模式固化配置串了 WDS 主真值（配置层）；
- 「射频接口」回退成 `wireless.@wifi-iface[1]` = 主题仓 `ztjm-data` 取不到真实 netdev 时回显 UCI 段名，且段序/栏位映射错位（取数层）；
- 信道/频点/功率/噪声/SNR 全 `--` = 运行期 `iwinfo`/`wifi status` 无真值 → **射频确实没起来**（运行期层）。
修显示不会让射频起来；把配置与启动链修对，界面会自己恢复真值。三者同根、不同层。

**5.4 三模式逐项核对结论**（对照 5.4.213 三份实机备份 + 主题仓取数口径 + 本仓编译期固化）：

| 核验项 | 6.18 截图 | 5.4 三模式（R433 后） | 判定 |
| --- | --- | --- | --- |
| AP 模式 5G SSID | `WDS-Z`（串档） | `AP_WIFI`；WDS-Z/WDS-K 才 `WDS-Z`，与 `ztjm.global.ssid_5g` 逐字一致 | ✅ 无串档 |
| wifi-device 命名 | `radio0`/`radio1` | `wifi0`(2g)/`wifi1`(5g)，与 5.4.213 备份一致、主题仓 `w5_iface()` 的 band 5g 判据命中 | ✅ 对 |
| `@wifi-iface[N]` 段序 | 2.4G 栏落到 `[1]` | 匿名两段，`[0].device=wifi0`(2.4G)、`[1].device=wifi1`(5G)，离线桩模拟 `uci show` 枚举验证 | ✅ 对 |
| 无线栈 / 频宽 | 频宽 160/40 能读、运行期真值全空 | `mac80211` + `HE40`/`HE160` + `band`，`ht_mhz()` 可回读频宽 | ✅ R433 已根修 |
| phy 锚 `path` | — | `c000000.wifi` / `soc:wifi1@c000000`，对上实机 `ath11k` 两行日志 | ✅ 有实证 |
| 开机拉起 | VAP 未起 | `rc.local` 两次 `wifi up`（sleep 10 + 二次机会） | ✅ R433 已固化 |
| 登录 500 | — | `/etc/config/luci` 完整主配置（core main + sauth + bootstrap） | ✅ R433 已根修 |

**本轮真找到并修掉的是「点什么都返回让输入密码」**：备份 5.4.213 实机 `/etc/config/uhttpd` 有 `list lua_prefix '/cgi-bin/luci=/usr/lib/lua/luci/sgi/uhttpd.lua'` 和 `option ubus_prefix '/ubus'`，而 `apply-mode-config.sh` 是**整份 cp 覆盖**该文件，R405 之后三模式 uhttpd 只剩 `index_page=ztjm.html` / `cgi_prefix=/cgi-bin`，两项被覆盖丢失：
- `lua_prefix` 缺 → `/cgi-bin/luci` 只走 CGI shim，LuCI `sysauth` cookie 路径不稳，登录成功后一点菜单又回登录页；
- `ubus_prefix` 缺 → `/ubus` 落静态 404，`rpcd` 的 `luci-session` ACL 组与主题仓 v1.0.69 三条 ubus 主路径（status/speed/ping/kick）全断，前端一律判未认证 → 反复要密码、高级后台什么都点不了。仓内 `patch-uhttpd-ubus-cve.py` 注释本就写着「不删 ubus_prefix（界面/测速链不破）」，是覆盖时漏回写。

现三模式 uhttpd 补回两项（**不取**备份 `index_page cgi-bin/luci` / https 重定向 / argon 皮），仍由编译期整份固化、运行期零写入；新增 `tools/test-session-wireless-chain.py` 护栏（8 类负例）接进接线步 `--tree`、SELFTESTS 与定版复核。

**现行数字**：13 步 build / 5 步 release、**49 个自检桩**、**147 条 CHECKSUMS**、三份 `.config` 231 包、R406 18 包六段式。历轮「当时 44/45/46/47/48 桩、144/146 条」为历史归档。

**验收串**：
```
curl -s -i -X POST http://127.0.0.1/cgi-bin/luci -d 'luci_username=root&luci_password=admin'   # 302 + Set-Cookie: sysauth=...
curl -s -i -b 'sysauth=<上一步 cookie>' http://127.0.0.1/cgi-bin/luci/admin/status/overview    # 200 页面，不再 302 登录页
curl -s -i -X POST http://127.0.0.1/ubus -d '{"jsonrpc":"2.0","id":1,"method":"call","params":["00000000000000000000000000000000","session","list",{}]}'  # JSON 响应而非 404
uci get uhttpd.main.ubus_prefix ; uci show uhttpd.main.lua_prefix
wifi status ; iwinfo wlan1 info ; uci show wireless | grep -E 'type|band|htmode|ssid'
```
**如实边界**：本轮为仓内配置、备份包、取数桩与会话链逐文件核验；未跑 9 套真 `make world`、未实机复刷 6.18、未改主题仓取数 CGI。6.18 仓的 AP 模式 SSID 串档与无线启动链归 6.18 仓修复；本仓不代改主题包。若补回两项后仍反复登录，剩下的可能是浏览器侧陈旧 `sysauth`/secure cookie（清 cookie 或无痕窗口验证），不属仓内配置。详见交付清单 §二十九。

## 🟢 R435 · 编译链精简：编译的逻辑就该这么简单

**答你最后那句：是，编译逻辑本来就该是这样，之前是被历史迭代堆长了。** 本仓编译的本质只有一条链：

```
检出上游源码树 → 装配精简 .config → 拉主题仓权威最新包 → 编译期把配置整份写进 files/
→ make 出固件 → 改名/上传两包 → 发布闸 → 下载页
```

配置、界面、无线、账号、能力件全在 `openwrt/files/` 里由编译期注入，主题包只出对应模式界面与只读取数；运行期零 uci、零 init.d 收敛链、零常驻写者。**「系统能编译成功的时候把配置都注入固件、主题能拉最新、界面能正常用」——这就是全部，不需要 22 个自检调用陪跑。**

### 35.1 之前"太长 + 互相打架"的实证
- `build.yml` 378 行、13 步 build + 5 步 release + meta 2 步（20 个 `name`）；接线步一个 run 块里塞了 **22 行自检调用**（9 个纯离线自桩、13 个 `--tree` 回读、1 个定版复核），每次编译 9 个并发 job 各跑一遍；
- **28 个桩里有 15 处「build.yml 必须出现我」的自守护断言**（另有 `test-doc-consistency` 3 处要求接线步必须实跑某桩）——桩在守护自己的调用点，不是在守护产品真值。这就是"互相打架"的实质：任何精简动作都会先被这些桩判红，而任何一个过时桩又能让整批 9 job 挂掉（#40/#44/#48 的 exit 1 / 128 同型）。

### 35.2 R435 精简（结构不动、真值不动、只收关键路径）
| 项 | 精简前 | 精简后 |
| --- | --- | --- |
| 接线步调用 | 22 行 | **5 行**：2 落地（`minimal-defaults.sh --stamp` / `install-ztjm-capabilities.sh`）+ 3 装配树只读回读（`test-ztjm-capabilities.py --tree` / `test-r405-mode.py --tree` / `test-session-wireless-chain.py --tree`） |
| 纯离线/重复护栏 | 进 CI 关键路径 | **降级为本地全仓核验素材**：文件、`SELFTESTS`、`CHECKSUMS` 全保留，一个不删，能力不丢 |
| 自守护断言 | 15 处查 `build.yml` | 改判据为「纳入全仓核验/校验清单」，不再与精简动作打架 |
| 出货/发布链 | 2 个 `--image` 镜像回读 + 发布闸 + 下载页 | **一字未动**（镜像级验收才是防「编译绿但固件缺配置」的真闸） |
| build 13 步 / release 5 步（meta 2 步） | — | **结构不变**；15 项编译必需动作（B04 clone / 净化 base-files / uhttpd CVE 补丁 / feeds / .config 装配与硬校验 / 拉包 / apply-mode-config / ensure-fullspeed / DTS 归一 / make -j / 改名 / 上传 / 发布闸 / 下载页）逐项钉死 |

新增 `tools/test-ci-critical-path.py`（124 checks + 4 负例：塞回离线桩 / 缺落地 / 缺 `--image` / 缺必需动作）防再次堆回；接进 `SELFTESTS`、定版复核与 `CHECKSUMS`。

### 35.3 你点的那些"最终效果"靠什么保证（都不靠脚本长度）
| 要求 | 真源 | 本轮是否动 |
| --- | --- | --- |
| 配置写入系统 | `apply-mode-config.sh` 整份 cp 三模式 8 件配置 + `rc.local`/`role`/uci-defaults；R434 补 `lua_prefix`/`ubus_prefix` | 不动 |
| 主题拉最新 / 界面可用 | `fetch-mode-theme.sh` 权威 tag 锚 + 清单追新 + sha/size + 解包 11 件 + CGI 可执行位；R408/R416 | 不动 |
| 占用低 / 不卡 / 内存 CPU 不暴增 / 丝滑 | 三份 `.config` 231 包、关 IPv6、不编防火墙/dnsmasq、无 init.d 收敛链、零运行期写者、`rc.local` 只两次 `wifi up` 非常驻、测速 `iperf3 -1` 一次性退出、LED 由 DTS 编译期定、时间基准只读标记 | 不动 |
| 有线无线满速 / 无线满格 | 13 满速编译件 + 6 份专属 BDF + `ath11k-firmware-ipq5018/qcn6122` + `kmod-ath11k` + NSS 12.2-156 | 不动 |
| 无线桥接可用 | `mac80211` + `HE40`/`HE160` + `band` + `path` 实机锚、WDS-Z `ap`+`wds 1`、WDS-K `sta`+`wds 1`、`@wifi-iface[N]` 段序、双份 SSID 真值一致 | 不动 |
| 编译成功 | 13 步结构 + 15 项必需动作 + 3 装配树回读 + 2 镜像回读；失败步 `-j1 V=s` 回放真实错误 | **更稳：关键路径少 17 个可挂点** |

**现行数字**：**50 个自检桩**、**148 条 CHECKSUMS**、build 365 行 / 13 步 build + 5 步 release（meta 2 步）、三份 `.config` 231 包、R406 18 包六段式。历轮「47/48/49 桩、146/147 条」为历史归档。

**如实边界**：本轮是编译链结构、桩判据、护栏与文档的仓内精简与离线核验，未跑 9 套真 `make world`、未实机复刷；7×24 长稳 / 温度 / 连续 RSSI 三机型都无实测数据，不编造「长稳不卡」的实测结论——上表只陈述配置层的保证（零常驻写者 / 精简包集）。配置与编译逻辑改动随下次 Run workflow 出货生效，已出货固件不会自动变。详见交付清单 §三十。

## 🟢 R436 · 开机绿灯不动、两 SSID 不动，只根修「关联的无线名称」与「后台点什么都没反应」

**用户口径**：咱仓库的 LED 开机是绿色的，正常；AP 模式下无线两 SSID 正常；就是「那个关联的无线名称好像错了」，以及「和 6.18 一样，进系统后台输入密码后点什么都没有反应」。

### 36.1 两张实机截图逐字段读回
| 图 | 读回真值 | 判定 |
| --- | --- | --- |
| 图1 射频状态 | 2.4G「SSID AP_WIFI / 频宽 40 MHz / 关联客户端 0 / 射频接口 `wireless.@wifi-iface[0]`」；5G「SSID AP_WIFI / 频宽 160 MHz / 关联客户端 0 / 射频接口 `wifi1`」；信道/频点/发射功率/噪声/SNR 全 `--` | 两 SSID 与两频宽是配置真值，正常；**2.4G 射频接口回显 UCI 段名，与 5G 的真实 device 名口径不一致**，即「关联的无线名称/接口错了」 |
| 图2 AP 接入点页 | `CMCC RAX3000Q` / 主机名 `AP-44D1FA70FD1D` / MAC `44:d1:fa:70:fd:1d` / 未连接·已运行 12时0分 / 工作模式 AP / 本机 IP 172.10.10.241 / 固件版本 21.02.7 / 侧栏「AP 接入点 · 系统后台」/ 工具三件 | 界面、取数图表、根入口都正常；射频数量 0（图右裁切处）与 `radio_count()` 口径对应 |

### 36.2 两个真根因（都不是配置真值错，是主题包件的形态错配）
| 症状 | 根因 | 证据 |
| --- | --- | --- |
| 进系统后台输密码点登录没反应 | 主题包 `/www/luci-static/ztjm/login.htm` 是 **LuCI sysauth 模板片段**（`<%# … %>` 开头、有 `<button type="submit">登录`、但**无 `<form>`、无提交 JS**）；`ztjm.js` 的 `requireLogin()` 直接跳这个静态页 → 点登录不发任何请求 | 主题仓现行三模式包 11 项装机映射第 4 项；`ztjm.js` R324 门禁段 |
| 关联的无线名称/接口显示错 | 取数 CGI `www/cgi-bin/ztjm-data` 把 `w24._if` 填 **UCI 段名 `$W24_IF`**，5G `wireless._if` 填 **真实 device 名 `$WL_IF`** → 2.4G 显示 `wireless.@wifi-iface[0]`、5G 显示 `wifi1`；同脚本 `radio_count()` 只数 `wireless.radioN=` 段、`w24_snr()` 写死 `iw dev radio0`，与本仓 `wifi0`/`wifi1` 段名错配 → 射频数量 0、2.4G SNR 恒 `--` | 取数脚本 `V24_if="$W24_IF"` / `/^wireless\.radio[0-9]+=/ { n++ }` / `iw dev radio0 station dump` 三处 |

**与 R434 的关系**：R434 修的是「登录成功后点菜单又弹回输入密码」（`lua_prefix` / `ubus_prefix` 被整份覆盖丢失），R436 修的是「登录页这一步根本没发出请求」——**两处不同环节，互不替代**。本仓三模式 `uhttpd` 两项与 `luci` 五段保持 R434/R433 真值不动。

### 36.3 R436 落地（编译期 2 件，主题包仍拉当次权威最新版）
新增 `tools/fix-theme-ui-runtime.sh`，接进接线步（拉包解包 11 件之后、3 个装配树回读之前），只改装配树里主题包解出的两个文件：
1. **登录页可提交化**：基于主题包当次 login.htm 全部视觉/字串/显示密码功能，包一层 `<form method="post" action="/cgi-bin/luci">`，两个 input 正名为 LuCI sysauth 认的 `luci_username` / `luci_password`，去掉模板注释。零 JS 定时器、零外链、零新增请求。
   ```
   点「系统后台」→ requireLogin() → login.htm（可提交）
     → POST /cgi-bin/luci → LuCI 302 + Set-Cookie sysauth
     → /cgi-bin/luci → ztjmLuciPathGuard 纠偏 /cgi-bin/ztjm-entry?admin=1
     → ztjm-entry 认 sysauth 双名 → 302 admin.htm（已登录，可点可存）
   ```
2. **取数名称口径回正**（锚点硬校验：主题仓已修则幂等跳过，形态未知则拒编，不静默装）：
   | 源 | 目标 | 效果 |
   | --- | --- | --- |
   | `V24_if="$W24_IF"` | `V24_if="$W24_DEV"` | 2.4G 射频接口显示 `wifi0`，与 5G `wifi1` 同口径 |
   | `/^wireless\.radio[0-9]+=/ { n++ }` | `/=wifi-device$/ { n++ }` | 射频数量按 UCI 段类型数 → 2（不再 0） |
   | `iw dev radio0 station dump` | `iw dev "$W24_DEV" station dump` | 2.4G SNR 不再写死 radio0 |
   取数 CGI 仍只读 uci/iwinfo/iw、仍可执行，**零新增进程/请求/定时器/常驻**。

**不动清单**：三模式无线全部真值（SSID `AP_WIFI`/`WDS-Z`、`wifi0`/`wifi1` 段名、`mac80211`+`HE40`/`HE160`、`path`、段序）、**开机绿色 LED 的 DTS**、6 份专属 BDF、出厂 shadow、三份 `.config` 231 包、R433/R434 的 luci 五段与 uhttpd 两项、主题包其余 10 件、13 步 build / 5 步 release（meta 2 步） 结构、18 包六段式与下载页。

### 36.4 护栏与验收
- 新增 `tools/test-theme-ui-runtime.py`：**41 checks / 0 失败**，含离线同构装配树正例、二次幂等、主题仓自带修法幂等跳过、5 类负例（缺锚点 / 有 form 缺字段名 / 混入定时器 / 取数三处形态异常）判红；
- `tools/test-ci-critical-path.py` 的 `LAND` 与 `MUST` 收录新落地（**129 checks / 0 失败**，4 负例判红）；`SELFTESTS`、定版复核 D52（+5 断言）、`CHECKSUMS` 同步；
- 现行数字：**51 个自检桩 / 153 条 CHECKSUMS**，接线步 6 行调用（3 落地 + 3 回读）、build 372 行 / 13 步 build + 5 步 release（meta 2 步）。历轮「50 桩 / 148 条」为历史归档。详见交付清单 §三十一。

### 36.5 如实边界
本轮为仓内配置、主题包现行件、登录链与取数口径的逐文件核验 + 编译期注入 + 离线同构桩，**未跑 9 套真 `make world`、未实机复刷、未改主题仓与 6.18 仓**。图1 里信道/频点/发射功率/噪声/SNR 仍为 `--`：这些栏位由主题包取数脚本用 **UCI wifi-device 段名**（`wifi0`/`wifi1`）调 `iwinfo`/`iw dev`，而本仓 mac80211 的 VAP 真名是 `wlan0`/`wlan1`（R433 口径），属取数侧名字口径错配或 VAP 未起的**投影**，不是本轮点名的「关联的无线名称」，也不改无线配置真值；若要把这些数值一并回正，需给 `wifi-iface` 显式 `option ifname` 并在取数适配层做一次 VAP 名映射，单独一轮做完，不在本轮把编译链重新堆复杂。配置改动随下次 Run workflow 出货生效，已出货固件不会自动变。

</details>


## 🟢 R440 固定信道修「搜不到信号」+ 低内存稳态

- **无线根因**：R433 换 `mac80211` 栈时照搬了 QSDK 私有脚本的 `channel 'auto'`；
  私有脚本自行选信道，现行 `hostapd.sh` 却把它变成 `channel=0` 交给 hostapd ACS，
  ath11k 5.4 full-offload 无可靠 survey / 160MHz DFS CAC → vdev start 却不发 beacon，手机搜不到 SSID。
  三模式固定 `6`(2.4G) / `36`(5G)，`HE40`/`HE160`、`band`、`path`、SSID/密钥/WDS 段序一字不动。
- **内存**：新增 `config/99-ztjm-lowmem.conf` → 编译期落 `/etc/sysctl.d/99-ztjm-lowmem.conf`：
  `vm.vfs_cache_pressure=200` / `vm.watermark_scale_factor=150` / `vm.swappiness=80`，
  纯内核静态参数，零运行期写者、零常驻、零定时清缓存；zram 93MB 与 13 满速件不动。
  主题仓 `mem_pct` 用 `(MemTotal-MemAvailable)/MemTotal` 真值，MemAvailable 已含可回收缓存。
- **不动**：接线步 6 行 / 13 步 build、主题包追新与 11 件、231 包、绿灯 DTS 与闪黄灯段、
  R439 rc.local 单次拉起 + 晚到兜底、R434 uhttpd 两项、R433 luci 五段、18 包六段式与下载页。
- **边界**：40% 是调优目标不是硬承诺（约需释放 19MB 量级）；未跑真 `make world`、未实机复刷。
  详见交付清单 §三十三。


## 🟢 R441 主题仓 R437 版适配（后台入口语义化）

- **主题仓更新**：`AP-WDS-ZTJM` 推 `v1.0.72`（HEAD `d914060`「完善 R437 升级入口与彩色菜单」）。三模式包改动：新增 `ztjm-mode-link.json` / `mode.js` / `upgrade.js` / `ztjm-menu-icons.css` 四件；`ztjm-entry` 的 `ADMIN` 由静态 `admin.htm` 改指 `/cgi-bin/luci/` 真 LuCI 后台；**Makefile 不再装 `admin.htm`**（R434 口径：无独立面板）。
- **本仓必修**：`fetch-mode-theme.sh` 的解包 KEY 与 `test-r405-mode.py` 的 `--tree`/`--image` 回读仍硬要 `admin.htm` → 下次 Run 九个 job 会全挂在拉包步（与 #51 同型）。现把「系统后台入口」改为语义判据：**真 LuCI 后台 + 可提交登录页** 或 **老 admin.htm 面板**，二选一，真缺件才拒编；装机映射 11 → 10 项。
- **同步**：`test-ztjm-capabilities.py` / `test-ui-telemetry.py` / `test-theme-v169-contract.py` / `test-theme-ui-runtime.py` 四处 R405 旧 11 件口径改 R441 语义判据；`test-r405-mode.py` 新增后台入口语义正/负例（新形态、老形态、皆无）。
- **不动**：接线步 6 行、13 步 build、主题包权威追新与清单 schema5 契约、三模式全部配置真值（含 R440 固定信道 6/36 与低内存 sysctl）、R434 uhttpd 两项、R436/R438 登录链与取数语义判据、18 包六段式与下载页、51 个自检桩 / 153 条 CHECKSUMS。
- **可选未接**：主题仓 R437 的 UBNT 皮菜单彩色图标覆盖层要求追加到 `www/luci-static/ubnt/cascade.css`，本仓用 bootstrap 皮、无该文件，主题仓主件自身「跳过不拦编译」；R428 网口 `switch-ports.status` 真值源同样按用户「不编假数」口径留待实机真值，本轮不硬做。
- **边界**：仓内逐文件核验 + v1.0.72 源码树按 Makefile install 块构造的三模式接线模拟；未跑真 `make world`、未实机复刷。详见交付清单 §三十四。
