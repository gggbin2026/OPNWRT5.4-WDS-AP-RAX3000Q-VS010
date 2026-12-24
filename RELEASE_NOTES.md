# 下载与刷机说明（Release 介绍页 / 下载页 / Actions 汇总页 同源）

> 本仓编译的固件**只保证精简、关 IPv6、有线无线满速、无线满格、开机绿灯（本仓 DTS/BDF）**；三机型 DTS 各自独立、BDF 按机型专属（3000D-CI 用专属 5.4 移植档，不与 3000Q 共用），全部取自本仓 `assets/`，上游树缺文件或改地址由本仓兜底，不依赖上游路径。主题包按 R336 契约（5.4=ipk=opkg + 清单 sha256）强校验；R346 起 24.10 的合法 opkg ipk 是 gzip-tar 三件套容器，R347 当时 Release 为 v1.0.38（历史归档；现行 v1.0.49 / R373 见文末 R249 消歧节），与 ar 容器并列受支持，按外层 tar 成员区分 6.18 的 apk 段、并验 control 的 `Architecture: all`；通用 ar 与按魔数自适应解包，SDK 换压缩器/改地址不会让编译停编。R228/R229 满速硬链按机型分内存档：3000D-CI 是 512 MiB DDR3L、上游无 `ATH11K_MEM_PROFILE` 符号，改验 DTS `0x3b00000` 分支与本仓注入的专属 BDF 实物；上游树无 `ipq-wifi-cmcc_mr3000d-ci` 包定义时 `make defconfig` 会丢弃该符号，只软诊断不判红，专属板级数据仍由本仓 `assets/boards` 注入；另两机型仍硬要 256M 档符号，公共 12 项全机型不放水。
> **刷机后的实际 IP、掩码、NTP、SSID、密码、DHCP、模式配置，全部来自主题仓库安装包**，本仓不写任何运行期配置。

## 下载页面：介绍页里直接点下载

每次编译成功发**一个 Release**（`fw-5.4-<run_id>`），三处都是可点直链 `https://github.com/<仓库>/releases/download/<tag>/<文件名>`：

| 页面 | 直链形态 |
|---|---|
| **Release 介绍页正文** | 表格里 `[⬇ 下载](直链)`，按机型列出 UBOOT / SYS |
| **固件下载页.html**（离线 HTML 资产） | 每机型一张卡，`⬇ 下载 UBOOT / SYS` 按钮，带大小与 SHA256 |
| **Actions 汇总页** | 表格里 `[⬇ 下载](直链)` |

只给**真实存在**的固件出直链，缺的如实标「本次未产出，不提供假链接」；`sha256sums-all.txt` 与 HTML 页也随 Release 发布。

每个机型恰好 2 个固件包：`<机型>+5.4+24.10+R237+<大小标识>-UBOOT.ubi`（U-Boot / factory 首次刷）与 `-SYS.ubi`（系统内升级）。命名段：机型 `rax3000q`/`vs010`/`mr3000d-ci`（在内核前）· 内核固定 `5.4`（细版本 **5.4.164 / QSDK 11.5.0.5**）· **系统版本 24.10**（opkg/ipk/Lua LuCI 用户态口径，主题仓 R346 实证；不是 25.xx、不是官方 24.10 发行版）· 本仓定版号 `R237`（**不是主题包版本**）· 大小标识 = UBOOT 实际大小换算 MB（SYS 共用同一 TAG）。例：`rax3000q+5.4+24.10+R237+8.3MB-UBOOT.ubi`。**看文件名即知系统版本、内核系与定版号**；主题包版本 `v1.0.38` 见固件内 `/etc/ztjm-pkgs-release`。

## 刷机后实际配置（重要）

- **IP 地址就是主题仓库的 IP**：WDS 主 / AP `172.10.10.241`，WDS 客 `172.10.10.242`，掩码 `255.255.252.0`（`/22`）；NTP 客户端模式、24 小时制、服务端 `172.10.10.254`（主题仓 R335 现行口径）。
- 上电瞬间仍是上游默认（常见 `192.168.1.1`），开机收敛（`S96ztjm-role` → 主题包 `ztjm-role boot`）后才变成主题包 IP；**停在 `192.168.1.1` 登录页 = 主题包注入或收敛链没跑**。
- 🔴 **实际管理地址落地链（不是无条件 `172.10.10.241`）**：出厂 `option lan_proto 'dhcp_fallback'`、默认 `ap` → `proto=dhcp` **不写 ipaddr**，上级有 DHCP 从上级拿；`lan_fallback_check()` 在上级无有效 IPv4 才**回落** `172.10.10.241/22`；WDS 主/客强制 static（`.241`/`.242`）。本机不发 DHCP 服务端，回落后电脑手动设同段 `172.10.10.x/22` 才 ping 得通；首次刷别勾「保留配置」。
- 界面入口：输入设备 IP 进 ZTJM 界面；没有白色/华为/H3C 旧登录页。

## 模式选择后会发生什么（必读）

界面三按钮对应主题包引擎 `master / client / ap`；**选模式后 SSID、密码、2.4G 开关、WDS、IP（仅 WDS 客）、主机名、DHCP Snooping 会变更，本机 DHCP 服务端三模式全部关闭且不随模式变**：

| 模式 | IP | 5G SSID / 密码 | 2.4G | WDS 4addr | 本机 DHCP 服务端 | Snooping |
|---|---|---|---|---|---|---|
| WDS 主 | `172.10.10.241` | `WDS_AP` / `WDS123456` | 关 | 开 | 关 | 不下发 |
| WDS 客 | `172.10.10.242` | `WDS_AP` / `WDS123456`（连主端） | 关 | 开 | 关 | 不下发 |
| AP | `172.10.10.241` | `AP` / `12345678` | 开（同名同密码） | 无 | 关 | 下发 |

共同项：防火墙关、IPv6 关、br-lan STP 开、只 AX / 28dBm / 自动信道 / 出厂 5G HE160 / 2.4G HE40（5.4 QSDK 由主题包归一 HT160/HT40）、附加管理别名 `172.10.10.254`、主机名按角色、切换 30s 回滚。完整逐项、变更/不变更清单与生效链路见仓库 **`配置与模式清单.md`**。

## 配置能改、能保存

主题包配置页改值 → 右上角红色「未保存 N 条」→ 点保存 → 提示重启生效；`keep.d/ztjm` 保留 `/etc/config/ztjm`，`sysupgrade -c` 后用户值不被默认值追平。**配置要改只改主题仓并发布新版 Release，本仓固件仓定版不动**。

## 核验与边界

- 校验：`sha256sum -c sha256sums-all.txt`（Release 资产）；固件内 `/etc/ztjm-pkgs-release` 记录主题包版本戳。
- 主题仓 R335 现行口径：NTP 服务端 `.254`（勘误回正，与 `.241` 主/AP 管理地址绝不混）；出厂基线 `HE160/HE40` 由主题包按内核矩阵在 5.4 QSDK 归一 `HT160/HT40`（R334）；固件仓不归一、不代改包内配置。
- 开机绿灯由固件仓 DTS 保证；当前纯绿不闪（黄闪需主题仓补回 LED 段）。主题包 boot 首次 `wifi reload` 在 5.4 满格 BDF 下的稳定性、真实刷机与长稳浸泡未实机验证。

> **R347 / v1.0.38 上线说明**：主题仓 R347 修的是它自己 6.18 接线主件的断言口径，明确「5.4 仓无需改」；同步给本仓的 `nwrt/scripts/ci/ztjm-install-suite.sh` 接线补丁只作留档，与干净版 13 步编译链零引用。真编译链唯一解包器 `tools/fetch-ztjm-clean.sh` 自 R227 起已支持 24.10 gzip-tar ipk，v1.0.38 与 #16 编译成功的 v1.0.37 同构（18 资产、schema5 清单、sha 由清单动态取），无需改动。

## 🔴 R231：R222 期产物作废，机型不能混刷

**R222 期的 6 份 `.ubi`（#16 / #17 / #18 的 Release）请不要刷**：上游 R1 树缺 `cucc_vs010` / `cmcc_mr3000d-ci` 的 device 定义，`make defconfig` 回落成 `cmcc_rax3000q`，三套固件其实是同一个 RAX3000Q 镜像（FIT 内 `ARM OpenWrt cmcc_rax3000q device tree blob`、`Machine model: CMCC RAX3000Q`），只是文件名按机型贴了不同标签；且该 DTB 的 `bootargs-append` 缺 `ubi.block=0,1`，刷上后内核停在 `Waiting for root device /dev/ubiblock0_1...`。

R231 修法（编译期，不动主题仓）：① `tools/stage-local-devices.py` 在 `make defconfig` 前把两机型 device 定义幂等注入编译树 `image/Makefile`；② `tools/pin-target-profile.py` 在 defconfig 后钉死 `CONFIG_TARGET_PROFILE`（防回落）；③ 三份本仓 DTS 的 `bootargs-append` 补 `ubi.block=0,1`，`apply-led-dts-mode.py` 行级归一写回编译树 DTS（含上游已有的 rax3000q，不整份替换）；④ `rename-uboot-sys.sh` 出货前按镜像内 `model` / FIT fdt description 断言机型，串包当场拒编。**workflow 13 步结构不变**，只在第 8 步 run 块加 4 行。

**已刷坏的救援**：按住 WPS 3 闪进 U-Boot web failsafe（`http://192.168.1.1/`），刷回 #7 的旧线 `Nwrt-QSDK12.2-VS010-...-factory.ubi`（实证能起），或覆盖 R231 补丁重编后刷本机型新 `UBOOT.ubi`。机型严格对应、首次刷别勾"保留配置"。

## 🔴 TTL 串口正常显示与救机操作（R232）

VS010 板载 TTL 是 **1.8V**，3.3V 模块必须加电平转换、禁止直连；串口 **115200/8N1/无流控**（`console=ttyMSM0,115200n8`），只接 GND/TX/RX 不接 VCC，先开串口工具再上电并开日志落盘。按住 WPS **3 闪**进 web failsafe（`Web failsafe UI started / http://192.168.1.1/`），电脑手动设 `192.168.1.x`，浏览器上传**本机型** `UBOOT.ubi`，出现 `DO NOT POWER OFF DEVICE` 别断电，等 `reboot:true`。

正常日志应见 `ARM OpenWrt cucc_vs010 device tree blob`（VS010）/ `Machine model: CUCC VS010` / `ubi.block=0,1` / `block ubiblock0_1: created` / `VFS: Mounted root`；出现 `cmcc_rax3000q` 或卡 `Waiting for root device` 就是机型串包或 DTB 缺 `ubi.block=0,1`。R232 起关闭 `CONFIG_TARGET_PREINIT_SUPPRESS_STDERR` / `CONFIG_TARGET_INIT_SUPPRESS_STDERR`，preinit/init 输出在 TTL 上完整显示，不再被吞。

> **编译页面清理**：`tools/cleanup-actions-runs.sh` 默认 dry-run 列出「保留最新 5 条、其余 13 条删除」（我们的编译条目外那些旧名/旧 workflow 记录），`--download-rescue` 先存 #7 旧线救援固件，`--apply` 才真删（删 run 会连带删 artifacts）。

## 🟣 R233：TTL 紫色框显示真实 IP / 账号（历史段 · 口令显示现行口径见 R236 三态）

TTL 串口登录的**那个框框继续用之前的紫色**（`--uf-purple:#a371f7` → ANSI 256 色 141）：`/etc/banner` 出厂基准框 + `/etc/profile.d/10-ztjm-ttl-info.sh` 每次登录的「实机状态」框，结束复位。

框内全是**真实值**：管理地址 `http://172.10.10.241` / `255.255.252.0 (/22)`（WDS 主/AP `.241`、客 `172.10.10.242`、别名 `172.10.10.254`，取自主题仓 `/etc/config/ztjm`）、账号 `root`；出厂口令 `admin` 的来源仍是主题仓 `resources-5.4/login.htm`，但 **R236 起静态框已删掉任何口令字面值**（不再有 admin / 口令 / 密码 / passwd / 改密提示）。⚠ 请及时修改登录密码的提示改由登录状态行按 `/etc/shadow` 三态判定：仍是默认才每次登录提示，用户改完后不再提示。静态框是出厂基准，登录后状态行只读 `br-lan` 实际 IP 与 `/etc/shadow` 真实口令状态，绝不冒充；不 `uci set`、不写任何配置，零配置写入不变。自检 `tools/test-ttl-banner.py` **44/0**（R233 当时 31/0），接线步自动跑。

## 🔵 R234：TTYD 正常登录 + 全仓逐行核验（不卡机 / 不死机）

TTYD 官方链路是 `option command '/bin/login'`（openwrt/packages `utils/ttyd`），`/etc/profile` 登录后 `cat /etc/banner` 再加载 `/etc/profile.d/*.sh`。上游 base-files 的 `/etc/shadow` 默认是 `root::` 空口令 → `/bin/login` 无口令可验，且必打 `WARNING! There is no root password defined` 报错，紫色框里的 admin 也会变成假值。

R234 在接线步第 ④ 条**编译期一次性固化** `files/etc/shadow` 的 root 口令为 `admin` 真值 MD5-crypt hash（`$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.`，openssl 实证，与 6.18 仓 `nwrt-passwd` 同口径，权限 600）：TTYD 用 `root / admin` 正常登录、无空口令 WARNING、紫色框 admin 是真值；用户 `passwd` 自设后写 overlay 覆盖，绝不回退。**不是运行期归一**，IP/NTP/无线/LED 等运行期配置仍 100% 归主题包，13 步编译链与两条接线不动。

TTYD 是 xterm.js（256 色）：紫色 `38;5;141` 与 Unicode 框线逐行对齐，banner 恰 2 个 ESC、无 NUL/CR/BEL 等扰终端控制字符；状态行在 5 种 TERM 下 stderr 全为空（零报错）。全仓 `tools/verify-full-repo.py` 逐行核验 **76 核心文件 / 19 个自检桩 / 核验项不锁死**（R247 当时 524 项 0 失败；项数随每轮护栏增长，以实跑为准）（R234 当时 62 文件 / 297 项，仅作历史记录）；`tools/test-ttyd-login.py` 67 项专验登录链。显示层只读、无网络/服务/常驻/循环，全仓代码行危险执行语句命中 0 条，不卡机不死机。

## 🟢 R235：机型专用性逐行实证（防越修越坏）

三份 DTS 互异、6 份 BDF 按机型独立落位（3000D-CI 专属档与另两机型逐字节不同）；`tools/test-per-device-assets.py` 对 3 机型分别实跑第 11 步全部板级/满速动作，**154 项 0 失败**：注入 BDF = 本机型真值、profile 只留本机型一个 DEVICE=y、LED 归一不改其它机型 DTS、本机型 DTS 自带 `ubi.block=0,1`。6 份 sha 清单、2 份 `.meta` payload、7 个硬编码真值、三份 config 逐行回算 0 漂移。R232→R234 的 3 份 config / 3 份 DTS / 6 份 BDF / 7 个板级脚本逐字节相同，这几轮没有改动板级链路。复核 D14 内联实跑防退化。

## 🟣 R236：口令显示三态 + 无线满格/无线速率满/有线满速 逐行核验

**口令显示**：`/etc/banner` 静态框删掉所有密码字面值（admin / 口令 / 密码 / passwd / 改密提示），改完密码后 TTL/TTYD 登录画面不再泄露。`/etc/profile.d/10-ztjm-ttl-info.sh` 用命令读 `/etc/shadow` 与出厂真值 hash 比对：仍是默认 → 显示 `默认口令 admin（出厂，尚未修改）` 且每次登录老提示改密；用户已改 → 不显示口令行、不再提示（只留真实 IP 与账号）；空口令 → 如实显示未设置（桩形态）。管理员自查：`awk -F: '$1=="root"{print $2}' /etc/shadow`（仅 root 可读，600），与 `openssl passwd -1 -salt nwrt2026 admin` 结果相同即仍是默认；登录画面不打印 hash。实测 TTL 44/0、TTYD 67/0（三态 × 5 种 TERM stderr 全空、框线 66 列等宽）。

**满速满格**：6 份机型专属 BDF 满格真值 + 12 项公共满速件 + 机型内存档（13 项硬链）三份 `.config` 逐行全 `=y`，IPv6 残留 0、不回退 stable、禁止共用；出厂无线基线只 AX / 28dBm / 自动信道 / HE160 / HE40 由主题包归一 HT160/HT40。`tools/test-fullspeed-wireless.py` **78 项 0 失败**，报告《满速满格逐行核验报告-R236.md》。边界：离线核验，未跑真实 make、未实机复测信号/速率。

## 🔵 R237：系统版本 / 内核 / 包名

本仓固件：**系统版本 24.10 口径**（opkg / ipk / Lua LuCI 用户态，主题仓 R346/R347、主题包 v1.0.38；不是 25.xx，不是官方 OpenWrt 24.10 发行版），**内核 Linux 5.4.164 / QSDK 11.5.0.5**（5.4 QSDK11.5）+ NSS 12.2-156，**本仓定版号 R237**。产物名 `<机型>+5.4+24.10+R237+<大小>-UBOOT.ubi / -SYS.ubi` 含系统版本与定版号；下载页 HTML/JSON 与 Run Summary 同样明示。`tools/test-firmware-version.py` 61 项 0 失败，报告《系统版本与内核口径核验报告-R237.md》。

## 🟣 R238：编译条目自动清理 + #19 接线步失败修复

- 编译页面清理改为 **6.18 仓同款自动模式**：workflow 顶层 `actions: write` + 第一个 `meta` job（`continue-on-error: true`、CI 自带 `GITHUB_TOKEN`、仓库级 `/actions/runs` 全局口径只留最新 5 条、当前 run/进行中不删、删除失败忽略、不动 Release）。`build` 加 `needs: meta`，13 步 / 4 步不变。
- 修 #19：机型专用性自检桩不再依赖 `/tmp/r233-r1`（自带最小等价 R1 桩），清单断言排除留档层；线上 110 文件形态复核 284/0。
- `tools/test-keep-five-runs.py` 17/0；D17 护栏 12 项；四份文档同步。

## 🔴 R239：修 #20 出包时零 factory 产物

- 根因：上游 `image/Makefile` 末行 `$(eval $(call BuildImage))` 在读到该行时立即展开 `TARGET_DEVICES`；R231 把两机型块追加到文件末尾（锚点之后），设备未被实例化 → make success 但 `bin/targets` 零 factory，仅上游原生 rax3000q 出包。
- 修法：`tools/stage-local-devices.py` 改为锚点前注入 + 剥离历史误位块 + 幂等；`rename-uboot-sys.sh` 补锚点行号诊断。新增 `tools/test-device-inject-order.py` 18/0、复核 D18 护栏、四份文档同步。
- 编译链 13 步、release 4 步、meta 清理、DTS/BDF/满速件/主题包配置口径一字未动。

## 🟢 R240：全仓表述一致性核验（防歧义 / 防白屏 / 防死机）

逐行逐句核完 69 文件与四份文档、日志、清单，**只修表述、不动编译行为**：① R233 历史段「框内显示账号密码 / 框内常驻改密提示」与 R236 现行三态冲突 → 统一标注历史段、静态框口径改为不含任何口令字面值；②「R237 起随轮次走」与版本段固定 `24.10+R237` 冲突 → 统一为「修订轮次不进文件名」，**产物名不变**；③ R234 当时 62 文件/297 项/6 桩、R233 的 31/0 等过期数字 → 改 R240 当时真值（69 文件 / 12 桩 / 417 项；现行见 R241）+ 标注当时记录；④ `现行口径（R222…）` 与 CI 搜 `R222 定版契约全过` → 回正 R240 / `R239 定版契约全过`。白屏（`mediaurlbase` / `index_page` 单写者）与死机（危险语句命中 0）护栏复核在位；新增 `tools/test-doc-consistency.py` 硬断言接进复核 D19 与全仓核验，防旧表述回潮。三份 `.config`、DTS/BDF、13 满速件、workflow 13 步、两条接线、产物命名与下载页一字未动；#21 产物仍有效，不需重编。

## 🔵 R241：刷机后无法开机 · 全仓逐行核验与启动契约加固

以线上 head `3b927c0e` / #22 成功产物为基准，逐行核验 13 步编译链、device 注入块（旧线 5.4 同构、`config@mp02.1` 有实证）、三机型 DTS 的 bootargs 归一（`ubi.block=0,1` 全在）、6 份专用 BDF、13 满速件与机型内容断言：**编译链没有新增必然无法开机的缺陷**，R240 纯表述未动编译行为。核出 3 个真短板：① 出货前不验 U-Boot 启动契约（UBI `kernel` 卷 / FIT `config@mp02.1` / DTB `ubi.block=0,1`）→ 新增 `tools/test-boot-contract.py` 只读诊断与自检桩、`rename-uboot-sys.sh` 出货前留痕（只打印不判红）；② 主题包 `S96ztjm-role` 首次开机收敛链与 `panic=0` 未实机验证，入口在主题仓；③ `192.168.1.1` 华为登录页 = 另一系统槽 / 原厂系统，不是新固件没起来。按 TTL 现象定位：停在 U-Boot 查 FIT/UBI 卷、卡 `Waiting for root device` 查 bootargs 合并、内核起来但无网查收敛链。**需贴 TTL 完整日志才能定死**；本轮补丁零编译期行为改动，不需重编。

## 🔵 R242：刷入语义 / 出厂管理地址落地链核验与修复（按 6.18 仓 R213 同思路）

- **核验**：上游 PIN `ec46e0e` 的 `image/Makefile` 逐行实读（`Device/UbiFit`：`KERNEL_IN_UBI := 1` / `IMAGE/nand-factory.ubi := append-ubi` / `IMAGE/nand-sysupgrade.bin := sysupgrade-tar | append-metadata`）；主题仓 `etc/config/ztjm` 的 `option lan_proto 'dhcp_fallback'`、`usr/sbin/ztjm-role` 的 `D_LAN_PROTO=dhcp_fallback` / `set_ip()` / `lan_fallback_check()`；再逐行核出货脚本与四处页面。#22 编译成功、3 artifact 都在，**不是编译失败、不是 BDF 串用**。
- **A 型（同型隐患，非既成错误）**：6.18 R204 把 UBI 卷 `factory.ubi` 改名 `-factory.bin` → U-Boot 按 raw 整片写 mtd 起不来；本仓 UBOOT 一直是 `.ubi`、来源 `nand-factory.ubi`（救援段实证 `UBI install into rootfs: read back OK`），但旧出货脚本允许 `*-factory.bin` / `*-sysupgrade.bin` / `*.tar` 一律贴 `.ubi`，四处页面没统一**写进不用的系统槽（UBI 卷，不是 raw .bin）**。R242 补**来源扩展名契约**：UBOOT 来源必须 `nand-factory.ubi`、SYS 按来源扩展名原样输出、禁止 `.bin` 冒充，**别改扩展名**、别整片写 mtd。
- **B 型（确证真冲突）**：出厂 `lan_proto=dhcp_fallback`、默认 `ap` 走 DHCP 客户端（无 ipaddr），上级无 DHCP 才**回落** `.241/22`，WDS 主/客强制 static；而四处页面一律写**无条件 `.241/22`**，与主题仓设计相反 → 按 `.241` 找不到设备是设计行为。四处统一为**实际管理地址落地链**三态。
- **落地**：`rename-uboot-sys.sh` 来源契约、`make-download-page.py` 四处页面、`tools/test-brush-contract.py` 防回归桩、复核 D21、全仓 16 桩、四文档与 CHECKSUMS 同步；`build.yml` / `.config` / DTS / BDF / 满速件 / 接线 / 命名定版不动。排除项：6 份专属 BDF、3 份独立 DTS、13 满速件、R241 启动契约桩全在位。
- **注意**：刷机改用 UBOOT 的 UBI 卷写进不用的系统槽，别改扩展名、别按 `.bin` 整片写 mtd、首次别勾保留配置；要「刷完必定 `.241/22`」只在主题仓改 `lan_proto` / `D_LAN_PROTO` 为 static 并同步 R348 主件断言后发版，固件仓不补 `/etc/config/network`。
- **边界**：静态核验 + 源码 + 离线 / uci 语义桩，无实机串口日志与 U-Boot 刷入记录；UBI 卷实机写入、回落后 `.241` 生效、长稳仍需实机确认。

## 🔵 R243：修 #23「只要清空仓库就会编译失败」（形态无关核验）

- #23（head `f8bad73`）清空重建后，三个 build job 全挂 **step10 接线**、14m52s、0 artifact；`编译条目清理` 与 33 条 `[r29.24 repair]/[devices]/[purge]` notice 正常，无 `::error::` 文本，**不是编译失败 / 拉包失败 / BDF 串用**：71 核心文件与 R242 干净版逐字节一致、0 缺 0 不符。
- 根因：`check-theme-r322-align.sh` 有一条形态分支 —— 线上含 `nwrt/` 或 `0-先看我-R22*.txt` 就跳过内联全仓核验（#21/#22 因此过）；清空重建后落到实跑分支，而 `verify-full-repo.py` 旧口径 `rglob` 全树逐行 UTF-8 断言，把重新上传的 14 份 `.mbn/.pdf/.doc` 留档层当文本判红 → 复核 FAIL 2 → step10 `exit 1`。
- 修法：核验范围 = `CHECKSUMS.sha256` 核心交付层（+内置 sha 清单文件），留档/备份层只如实统计不判红（核心缺件仍判红）；复核删形态分支、任何形态同一路径；新增 `tools/test-repo-shape.py`（4 形态 + 核心缺件负例）与复核 **D22** 护栏。
- 实测【R243 当时，历史归档；现行数字见文末 R247 消歧节】：4 形态全 `RESULT: PASS`、核心缺件判红、复核 334/0、全仓 508/0（71 文件 / 16 桩）、`sha256sum -c` 0 失败。
- `build.yml` 13 步 / 三份 `.config` / DTS / BDF / 13 满速件 / 两条接线 / 产物命名 / 下载页 / 主题包口径一字未动。补丁按原路径覆盖 → push → Run；清空重建用 R243 全包。以后仓库里留任何备份、UBOOT、PDF、中文名 GBK 文件都**不会再影响编译**。

## 🔵 R244：主题包测速能力补齐（iperf3）

- 主题包 R300 的桥接链路测速先 `command -v iperf3`，工具缺失会明确返回「固件未安装 iperf3：本包不含测速二进制」，**主题包不带二进制**。
- 本仓三份 `.config` 各把 `# CONFIG_PACKAGE_iperf3 is not set` 改成 `CONFIG_PACKAGE_iperf3=y`（唯一新增编译包，`=y` 237→238）；`iperf` / `iperf3-ssl` 仍不装；`iperf3` 进 `KEEP` 硬护栏，防下次精简砍掉。
- **怎么用**：对端运行 `iperf3 -s`，在主题包测速窗口测「本机 ↔ 对端」这一段无线桥接链路（**不是外网宽带速度**）；单次 3 秒单流、`timeout 8`、不常驻不轮询，绝不编造 Mbps。
- **不变**：13 满速件、6 份机型专属 BDF、3 份独立 DTS 与开机绿灯、IPv6 关、两条接线、零运行期配置写入、产物名与 6 直链、13 步 build / release 4 步。仅同步日志与配置清单口径。

## 🔵 R245：修刷机后红灯 / 无 WiFi / IP 不通（preinit 死机链）

- TTL 实证：内核已正常起来（`cucc_vs010` DTB、`ubi.block=0,1`、`VFS: Mounted root`），卡在 `init: - preinit -` 后的 `/bin/board_detect: .: line 13: can't open '/lib/rt3000/mac.sh'`。
- 根因：上游 `etc/board.d/02_macaddr` 第 13 行 source `/lib/rt3000/mac.sh`，而 `strip-upstream-basefiles.py` 把它留在 KEEP、把 `lib/rt3000/` 整组删了 → `/etc/board.json` 生成链断。
- 修法：`02_macaddr` 移出 KEEP；`guard_orphan_sources()` 条件化 `lib/upgrade/platform.sh` 的私有库引用并硬拦其它裸引用；新增 `test-preinit-chain.py`（真跑 `board_detect` 生成 board.json + 旧口径负例复现）与复核 D24。
- **不变**：13 步 build、三份 `.config`（含 R244 iperf3）、6 份专属 BDF、3 份 DTS/绿灯、13 满速件、IPv6 关、两条接线、零运行期配置写入、产物名与 6 直链、主题包口径。

## 🔵 R245 修订：QCN6122 小写 BDF 路径（无 WiFi 的确证根因）

- 完整 TTL 日志实证系统已起（`procd: - init -` → shell 可输入），`board_detect` 的 line 13 报错只是噪音，不是卡死点。
- 实机 `failed to fetch board-2.bin or board.bin from qcn6122/hw1.0` → `qmi failed to fetch bdf` → `-12`：ath11k 5.4 按**小写** `qcn6122/hw1.0` 查找，本仓只注入大写 `QCN6122/`。现 `ensure-fullspeed.sh` 同真值双落位、两份 sha 强等、串档判红；`test-per-device-assets.py` 与复核 D24 防回潮。
- 刷后若仍 `192.168.1.1/24` 且 ping 不通：TTL 内 `logread | grep -i ztjm` 查 `S96ztjm-role`，并换网线到 br-lan 所桥的口；红灯读 `cat /sys/class/leds/*/brightness`。
- **不变**：13 步 build、三份 `.config`（含 R244 iperf3）、6 份专属 BDF、3 份 DTS/绿灯、13 满速件、IPv6 关、两条接线、产物名与 6 直链、主题包口径。

## 🔵 R246：修复前先核验基线（先核验、再动手，防反复试错）

- **历史实证基线（你记得的那版）**：`变更日志.md` 的 **R215**（满速/满格底线硬链：满格 BDF 逐字节注入 + 13 个满速编译件，掉档拒编、不回退 stable）、**R216**（开机绿灯 + 黄闪固化进编译期 DTS，真源取本仓 `assets/dts`，只归一 LED 行）、**R217**（删 `br-lan` 回退，改为只等无线 VAP 注册，开机纯绿不闪）；`assets/boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用/` 的 README 与两份 `.meta`（实机日志 ①：`size=131156` / `sha=d5e813cd…` / variant 空 / **2.4G 信号满格** / 两个 phy 注册 / 两次 `qmi caldata downloaded`；日志 ⑤：缺 QCN6122 BDF 时 5G 靠 `caldata_1.bin`/ART 也能起）；`assets/dts/ipq5000-vs010.dts` 头部第 23 次（按实机 `vs010.dtb` 反编译 311 节点 + `VS010文件.txt` 实机 SSH 日志修正 GPIO：mesh GPIO33 / pwr GPIO31 / 唯一 wps GPIO34，恩山互刷变砖案例正是复位键 GPIO 不一致）；`assets/dl/README.md` 的完整串口实证（`nss core 0 booted successfully`、`ECM init complete`、**有线 NSS/ECM 加速早已在跑**）。
- 🔴 **如实边界**：历史实证覆盖的是「开机绿灯 + 有线满速 + 2.4G 满格」；`assets/dl/README.md` 自己写明无线 NSS 模块虽编入加载，但当时 ath11k 因 Q6 解析 BDF 崩溃（`phyrf_bdf.c:6245` → `WMI ready -110`）没起来，换通用 BDF 后仍「待实机刷入验证」——**5G 无线满速 / 无线 NSS 加速生效 / 长稳，历史上没有实机结论**，不冒充。
- **现行仓库与基线逐字节对齐**：6 份机型专属 BDF（VS010/3000Q = `d5e813cd…`/`b6cbcddc…`，3000D-CI = `76194d62…`/`56ef3da4…` 且禁止共用）、3 份互异 DTS（绿 on / 红 off、`led-boot`/`led-running` 指绿）、13 满速件三份 `.config` 全 `=y` —— **满格/满速/绿灯的料一个字节没丢**。
- **推倒后 5 项已知差异（别当 bug 修回去）**：① `99_vs010-minimal` 运行期 uci-defaults 已推倒，配置 100% 归主题包 `S96ztjm-role` boot 收敛；② `stage-local-devices.py` 注入 device 定义 + `pin-target-profile.py` 钉死 profile；③ DTS bootargs 加 `root=/dev/ubiblock0_1` / `ubi.block=0,1` / `panic=0`；④ BDF 需大写 `QCN6122/` 与小写 `qcn6122/` 双落位（5.4 ath11k 按小写查找）；⑤ 主题包 ipk 为 24.10 gzip-tar 双容器（历史基线登记时 v1.0.38；现行 Release 走 /releases/latest，见 R247 口径消歧节）。
- **修复前必跑**：`python3 tools/test-history-baseline.py`（`RESULT: PASS` 才可动手）→ `sh tools/check-theme-r322-align.sh`（复核 D25 内联实跑）→ `python3 tools/verify-full-repo.py --report`（全仓逐行核验，**19 个自检桩**）。该桩已接进接线步与全仓核验，谁把基线漂移或把推倒口径改回去当场判红。

**下载页与产物**：不变（仍是 6 直链 + `sha256sums-all.txt`，版本段固定 `24.10+R237`）。**全仓逐行核验现有 18 个自检桩**（R246 当时 17 桩），R246 只增护栏与文档，不改编译期行为。


## R247 · 主题仓现行口径与本轮修复（2026-12-24）

- **主题仓现行真值**：`AP-WDS-ZTJM` HEAD `401b95e`、最新 Release **v1.0.49**、现行口径 **R373**（v1.0.47 / R370 属历史归档）；R368~R370 修首刷 LAN 基线自检、S96 三触发点、STP 角色自适应；R371~R373 补入口页自愈、双仓核验与鉴权/射频/LAN 检查。本仓 `tools/fetch-ztjm-clean.sh` 走 API/atom 权威 tag + 清单交叉校验拉最新（R249），**重编即生效**。
- 文中历轮 `v1.0.38` / `R347` 等条目均为**历史归档与离线桩形态**（`test-fetch-unpack.py` 的 `v1.0.38` 用于复现 24.10 gzip-tar ipk 容器，与版本号无关），不再作为现行版本声明。
- **本轮修复（A1 / A3 / A4）**：接线②根入口页改为纯跳 `/cgi-bin/ztjm-entry`（对齐主题仓 R338 / R363 / R368 分流契约，不覆盖主题包界面、不写 uci）；拉包最小断言 8 → 11 项，补 `www/cgi-bin/ztjm-entry`、`etc/uci-defaults/34_ztjm-entry-guard`、`etc/hotplug.d/iface/99-ztjm-lan-fallback`，解包执行位白名单补 `etc/hotplug.d/`；复核新增 D26 段护栏，离线桩同步 11 项形态。
- **不变量**：13 步 build、三份 `.config`（238 个 `=y` 含 R244 iperf3）、6 份专属 BDF、3 份 DTS / 绿灯、13 满速件、IPv6 关、两条接线、零运行期配置写入、产物命名 `+5.4+24.10+R237+`、下载页 6 直链。
- **A2 未纳入本补丁**：`br-lan` 只桥 `eth0` 的编译期网口映射错配，须先核 DTS 位图 / 老 5.4 快照 / 实机 carrier 真源再修，不凭 3000Q 档猜端口；主题仓 R370 的 STP 角色自适应替代不了板级网口映射。


### 口径消歧（R247 修订 · 现行 vs 历史归档，验收只认本小节）

| 项 | 现行真值（唯一验收口径） | 历史归档（不作现行） |
|---|---|---|
| 主题仓版本 / 口径 | Release **v1.0.47** / **R370**（HEAD `503089a`）；走 `/releases/latest` 自动拉，不锁死旧版 | `v1.0.38` / `R347` 等历轮条目；`test-fetch-unpack.py` 的 `TAG='v1.0.38'` 仅为复现 24.10 gzip-tar ipk 容器的离线桩形态 |
| 本仓定版号 | **R237**（产物版本段 `24.10+R237` 固定，修订轮次不进文件名） | R222 等历轮版本段 |
| 全仓核验 | **76 核心文件 / 19 自检桩 / 核验项不锁死**（R247 当时 524 项 0 失败、复核 369 OK；项数随每轮护栏增长，以实跑为准） | 71 文件 / 16 桩 / 508 项、62 文件 / 297 项等当时实测 |
| 关键件断言 | **11 项**（R247 补根入口分流链三件） | 8 项 |
| NTP 服务端 | **`172.10.10.254`**（`ntp_mode=client`、`enable_server=0`），**用户 2026-12-24 拍板结案不改** | 「NTP 目标 .241」等 R222 期一次性补齐清单；主题仓 R333 曾误改 `.241`，R335 已回正 |

**三个地址不混**：管理地址 `.241`（WDS 主 / AP；WDS 客 `.242`）、附加管理别名 `.254`（`extra_ip`，不抢主 IP）、NTP 服务端 `.254`（`ntp` / `ntp_client`）——后两者数值相同但语义独立。主题仓 6.18 实机意见单 P1-⑩ 曾建议把 NTP 由 `.254` 改 `.241`，主题仓 R370 与用户均已明确**结案不改**；主题仓两接线主件硬断言 `option ntp '172.10.10.254'`，改则门禁判红。本仓**零运行期配置写入**，NTP 只随主题包 `/etc/config/ztjm` 落地，固件仓不代改、不归一、不写 uci。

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

**本仓 R249 落地**：`tools/fetch-ztjm-clean.sh`（权威 tag / 双交叉校验 / 具体 tag 直链 / files 清空 / notice 版本戳五处）；新增 `tools/test-latest-release-fetch.py`（13 项：缓存老清单负例 / 一致正例 / 资产串档负例 / 防混存 / sha 不符）；复核 **D29** 内联实跑、全仓核验 18→**19 自检桩**；四份文档与 `CHECKSUMS.sha256` 同步。主题仓现行口径由 R247 登记的 v1.0.47 / R370 回正为 **v1.0.49 / R373**，旧值降级为历史归档。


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

`tools/fetch-ztjm-clean.sh`（严格拒编 / 资产归属 / 包内 Version / `ZTJM_STRICT_LATEST` / 桩可覆盖 `ZTJM_API_URL`）；`tools/test-latest-release-fetch.py` 扩到 **23 项**（新增：权威不可达拒编、显式放行留痕、API 权威路径、资产错档、包内 Version 老包）；`tools/test-fetch-unpack.py` 本地桩显式离线放行（严格性由新桩实证）；复核 **D30** 内联实跑；四份文档与 `CHECKSUMS.sha256` 同步。`build.yml` 13 步、三份 `.config`、DTS/BDF、13 满速件、R248 网口映射、两条接线、零运行期配置写入、产物命名与 6 直链一字未动。

边界：离线同构桩 + 静态核验，未跑真实 1 小时 `make`、未实机刷机；真 CI、实机红灯复测与长稳仍需确认。主题仓现行口径 **v1.0.49 / R373 / HEAD `401b95e`**；Release 资产 CDN 在本环境 403，ipk 包体未逐字节下载。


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

**不变量**：`build.yml` 13 步、三份 `.config`（238 个 `=y` 含 iperf3）、6 份专属 BDF、3 份 DTS/绿灯归一、13 满速件、R248 网口映射、两条接线、零运行期配置写入、产物命名与 6 直链、NTP `172.10.10.254` 一字未动。复核 **D31** 内联实跑 32 项桩，四份文档与 `CHECKSUMS.sha256` 同步。

边界：离线同构桩 + 静态核验，未跑真实 1 小时 `make`、未实机刷机；真 CI 与实机红灯复测仍需确认。主题仓现行口径 v1.0.49 / R373 / HEAD `401b95e`；Release 资产 CDN 在本环境 403，ipk 包体未逐字节下载。
