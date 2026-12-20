# VS010-5.4 · 干净版 R217（一机型两包：UBOOT + SYS）

**一句话**：固件里只装主题仓最新 Release 的安装包，其余本仓定制层一律不进；一个机型只出 `UBOOT`（U-Boot web 刷机）和 `SYS`（系统内升级）两份。**精简只砍无用插件，有线无线满速、无线满格是底线。DTS / BDF 真源全在本仓，不去上游取口径；开机绿灯与 WIFI 数据黄闪已固化进编译树 DTS。**

## 编译出来是什么

- 3 个机型：`cmcc_rax3000q` / `cucc_vs010` / `cmcc_mr3000d-ci`，**不再分 AP / WDS 两套固件**
- 每机型恰好 2 个文件，共 6 个：
  `VS010-5.4-clean-<机型>-<批次>-UBOOT.ubi` 与 `-SYS.ubi`，附 `SHA256SUMS`
- 角色切换、界面、取数、插件管控、配置默认值**全部由主题包提供**；本仓不再注入任何 `usr/sbin` / `init.d` / `sysctl` / 品牌脚本

## 🔴 满速 / 满格底线（R215 硬链，掉档直接拒编）

`tools/ensure-fullspeed.sh` 在编译前跑，**任一不满足判红，绝不 `|| true` 放过、绝不回退 stable**：

| 底线 | 怎么保证 |
|---|---|
| 无线满格 | 实机满格真值 BDF 逐字节注入 `files/lib/firmware/ath11k/{IPQ5018,QCN6122}/hw1.0/board-2.bin`，sha 锁 `d5e813cd…` / `b6cbcddc…`、size 131156。这份决定射频功率表 / board-id / @493 档位 |
| 无线满速 | `11axa/HE80/ch149/CN/28dBm` 射频能力档一次性下发（只补能力，不写 SSID/密码/角色）；双 ath11k 固件、NSS wifi-meshmgr、`ATH11K_NSS_SUPPORT`、256M 内存档全在 |
| 有线满速 | NSS 数据面 `qca-nss-dp/drv`、ECM 转发加速 `qca-nss-ecm-standard`、SSDK `qca-ssdk-nohnat`、NSS 固件 `qca-nss-fw-ipq50xx-retail` 共 13 个编译件硬校验 |
| 不降速红线 | 零 `wifi reload`（Q6 重解析 BDF 会 panic）、零地址 flush、零常驻守护 |
| 精简不误伤 | IPv6 编译项 `=y` 残留 0；`=y` 包数 237（比原基线只少 1 个 htop） |

**关键修正**：R214 用的 `apply-official-bdf.py --mode ported-3000d-5.4 || true` 实测预检失败回退 stable、**一个文件都没注入**；R215 已换成上面的硬链。

## 🔴 LED 模式：编译出来本来就是绿色，开机不闪（R217）

**是的，编译出来的固件开机 LED 本来就是绿色**，不靠任何运行期点灯。

`tools/apply-led-dts-mode.py` 用**本仓 `assets/dts/` 三份实机 DTS 作真源**，把 LED 模式归一进编译树 DTS（只改 LED 相关行，不整份替换 DTS——历史已实证整份替换会造成编译期回归）：

| DTS 里的项 | 值 | 效果 |
|---|---|---|
| 绿灯 `default-state` / `trigger` | `on` / `none` | 上电内核 `leds-gpio` probe 即绿 |
| `led-boot` / `led-running` | 全指绿 phandle | `diag.sh` 从 preinit 到 `set_state done` 点的都是绿灯（开机绿灯根因） |
| 红灯 `default-state` / `trigger` | `off` / `netdev` | 内核 netdev trigger 就绪，只盯网卡收发；空闲灭回绿 |

黄灯是绿+红双色合成，所以**只有无线 VAP 有实际收发包才黄闪一次**，数据停就回绿灯。

**🔴 开机一上来绝不闪（R217 口径）**：DTS 里红灯 `trigger=netdev` 但 `device_name` 为空 → 内核 netdev trigger 的 `net_dev=NULL`、baseline `LED_OFF`，默认绿灯。上一版开机脚本会**回退绑 `br-lan`**，而开机桥建立就有 ARP/STP/DHCP/组播包 → 一绑上立刻黄闪，正是「一上来就闪」的根因。本版**删掉 br-lan 回退**：

| 开机时机 | 动作 | 灯 |
|---|---|---|
| 上电 → VAP 出现前 | 不点灯；一次性写 `device_name=wlan0`（VAP 不存在，内核 `net_dev=NULL`）、`link=0`、`tx=1 rx=1`、`interval=50` | **纯绿，不闪** |
| 无线 VAP 注册 | 内核 netdev notifier 在 `NETDEV_REGISTER` 名字匹配时自动接管（无需任何守护） | 仍绿 |
| VAP 有实际收发包 | 内核按 `tx/rx` 计数增量闪一次 | 黄闪 |
| 数据停 | 计数不再变化 | 回绿 |

此刻已有真实 VAP（`wlan*`/`ath*` 带 `statistics`）则直接用真名；`link=0` 保证不因 carrier up 常亮黄。全程不点灯、不改亮度、不 reload、非常驻、非插件。CI 日志搜 `[led-dts] ✅ 编译产物 DTB 自带`。

**BDF 管不了 LED**：BDF 是 ath11k 射频板数据（功率表/board-id），LED GPIO 归 DTS 的 `gpio-leds` 节点。所以「开机绿 + WIFI 数据黄闪」落 DTS，满速满格射频落 BDF，各管各的。

## 固件侧唯一的出厂项（LED 已进 DTS，此处只剩 4 类）

`tools/minimal-defaults.sh` 生成 1 个一次性 uci-defaults（首次开机跑完自删，零常驻）：

| 项 | 值 |
|---|---|
| 默认管理 IP | `172.10.10.241/22` |
| NTP | **客户端模式**（`enable_server=0`），服务端 `172.10.10.254`，24 小时格式由主题界面 `getHours()` 天然保证 |
| IPv6 | 编译期不编 + 运行期 UCI 关闭 |
| 无线射频能力档 | `11axg/HE40` + `11axa/HE80/ch149/CN/28dBm`，`disabled=0`；**只在无配置/全 disabled/无 SSID 时下发一次**，有收敛戳不再写，不覆盖主题包用户值 |
| 唯一开机链 | `S96ztjm-role` → **主题包自带** `etc/init.d/ztjm-role`（START=96，一次性，非常驻） |
| LED netdev 绑定 | 一次性写 sysfs（优先真实无线 VAP；无 VAP 写预期名 `wlan0` 等内核接管），`link=0`、`tx/rx=1`，**绝不回退 br-lan**，不点灯 |

射频档只是**能力层**（主题包 `ztjm-role` 完全不管 txpower/htmode/hwmode）；角色、SSID、密码、切换、界面、取数、插件开关仍全由主题包解决。

## 干净在哪

- 仓库 33 文件 / 7.8 MB（R213 是 278 文件 / 约 26 MB）：没有历史报告、清单、冻结文档、vendor 兜底、71 个 tools 脚本、41 项固定资产
- workflow **13 步 / 1 个 job**（R213 是 4 job / 24 步 + 6 步 publish）
- `.config` 精简：IPv6 编译项全关、`htop` / `luci-app-turboacc` 等非必需插件关掉，`=y` 包 238 → 237；**NSS/ECM/SSDK/ath11k/zram 全部保留**
- feeds 只挂 4 个官方源
- 编译链沿用 #7 实证一小时编译成功的必需件（编译期工具 + `assets/dl` 固化源码包 + `assets/boards` 满格真值 + `assets/dts` 三份实机 DTS），**这些不进固件配置层**；不去上游取 DTS/BDF 口径

## 怎么用

清空仓库 → 解压全包 → 全部内容（含 `.github`）传仓库根 → Actions 手动 Run。
默认 `device=all` 一次出 3 套（6 个文件）；也可单机型。

拉包逻辑在 `tools/fetch-ztjm-clean.sh`：固定清单 `latest-release.json` → GitHub API → atom → expanded_assets 四级发现最新正式 `v*` Release 的**真实 `.ipk` 资产名**，`ar` 解 `data.tar.gz`/`data.tar.zst` 直接铺进 `openwrt/files/`，8 项关键件缺一判红。**不做任何补齐、加固、兜底、核验门禁**。

CI 日志搜：`[led-dts] ✅ 编译产物 DTB 自带` / `[fullspeed] ✅ 满速/满格底线已锁` / `[bdf]…`（不应出现）/ `[ztjm] ✅ 主题安装包` / `[art] ✅ 恰好 2 包`。

## 如实边界

- **`device_name` 不能纯 DTS 化**：Linux 5.4 QSDK 内核上 `ledtrig-netdev` 未见 DTS 绑定 `device_name` 的实证（`trigger-sources` 是更晚主线才有的能力），所以 DTS 只能设 `linux,default-trigger="netdev"`，盯哪块网卡由开机一次性写 sysfs 完成。这是唯一没进 DTS 的一行，且非常驻、不点灯。
- **预期名 `wlan0` 是 5.4 QSDK 实机口径**（本仓 README / 主题包 `wifi_led_dev()` 都认 `wlan*`/`ath*`）；若实机 VAP 叫 `ath1` 等别的名字且开机时还没建，notifier 名字匹配不上 → 一直纯绿不闪。按「其他不要动」不加常驻重绑守护，如实记录。
- 内核 netdev trigger 按 `rx_packets/tx_packets` 增量触发，**不能区分帧类型**：VAP 起来后的关联/DHCP 等控制包也计入 netdev 统计。所以「有实际数据才闪」的严格含义是「该无线 VAP 有收发包才闪」，开机阶段（VAP 未出现）保证纯绿不闪；不假装能只认用户数据帧。
- `99_vs010-minimal` 只在**首次开机**跑一次并自删；`sysupgrade -c` 保配置升级后不会重跑，DTS 的 `device_name` 回到空值 → 纯绿不闪。按「其他不要动」未加每次开机的钩子。
- 满格真值 BDF 只针对 `cucc_vs010`（实机取证档）；另两机型沿用源码树原生 BDF，未做实机满格取证。
- 主题包 `ztjm-role boot` 在角色文件已存在时直接跳过，不会触发 `wifi reload`；本仓零 reload / 零 flush / 零常驻。
- 真实 CI 的 1 小时 `make`、实机刷机、7 天浸泡、NSS 对 WDS 4addr 是否降速仍需实机验证；本轮硬链保证的是**编译期不掉档**，不是替实机背书。
