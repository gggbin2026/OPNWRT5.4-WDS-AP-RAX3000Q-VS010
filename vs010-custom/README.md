# WDS-AP 5.4 · VS010 / RAX3000Q
> 🔴 r29.65bq 口径：本仓**不编译 6.18**，唯一编译入口为
> `.github/workflows/vs010-build.yml`（`VS010-5.4 · Build 5.4 firmware` · Linux 5.4.164 / QSDK 11.5）。
> 仓库内 `nwrt/`、`UPSTREAM-SYNC.md`、`VS010-6.18-*` 均为另一条线的历史只读留档。


> **内核口径（唯一）**：`Linux 5.4.164` · QSDK 11.5 · ipq50xx · IPQ5018 · 32-bit arm · 开源 ath11k。
> 仓库里出现的 `5.4.213` 一律指历史 OEM「好固件」的闭源 qca-wifi 栈留档，是**另一条线**，不是本固件（r29.65j 写死）。

源码编译仓库。`Actions → Build 5.4 source firmware` 一次编译，按机型各出一个固件。

## 内核与平台

- 源码：`kkstone/immortalwrt-ipq50xx` @ `openwrt-21.02`，**Linux 5.4**（QSDK 12.2 / IPQ5018，32-bit arm）
- 无线：`kmod-ath11k` + `ath11k-firmware`（IPQ5018 / QCN6122）+ `kmod-qca-nss-dp`；VS010 板级 BDF 取自实机 ART
- 机型：`cucc_vs010`、`cmcc_rax3000q`
- 协议：**仅 IPv4 纯二层桥**；IPv6、PPP / PPPoE / PPTP 等拨号协议**编译期不编入**，LuCI 里不出现
- 精简：**无 WAN 逻辑接口、无防火墙**；DNS 转发与 DHCP 服务端在 AP、WDS 全模式永久关闭（界面不再提供开启入口），WAN 物理口桥进 LAN

## 内置功能与插件

| 类 | 包 |
|---|---|
| 管理 | `dropbear`(SSH)、`ttyd` + `luci-app-ttyd`、串口 `ttyMSM0`、LuCI |
| 主题 | LuCI 后台默认 **WDS/AP（仿UBNT）** 皮肤（独立 overlay，官方 **WDS/AP（仿UBNT）独立主题（不编 Argon 包）** 零改动、可一键切回）；自研三界面同款 UBNT |
| 网络 / 无线 | `ethtool`、`swconfig`、`wpad-wolfssl`、`hostapd-common`；**NSS 有线/无线加速**（`qca-nss-dp` / `nss-drv` / ECM / `MAC80211_NSS_SUPPORT` / TurboACC）；AP 可选 DHCP 服务端（`dnsmasq-full`，默认关闭） |
| 自研界面 | **WDS/AP（仿UBNT）**：`/bridge/` 网桥状态、`/ap/` AP 状态、`/ubnt/` 概览、常用设置控制台、网口状态、LuCI 状态菜单，四界面全互访 |

服务与配置的运行期状态见 `STANDARDS.md`。

## 编译产物

- **一种机型 1 个包，共 2 个**；产物标识 `WDS-AP-UBNT`，**AP 与 WDS 桥接在同一个固件里**，刷完在界面里随时切，不用重刷
- 文件名：`Nwrt-QSDK12.2-5.4-<YYYYMMDD-HHMM>-ipq50xx-arm-<机型>-dual-squashfs-nand-factory.ubi`，附 `sha256sums.txt`
- 发到 Releases（永久保存，只保留最新 5 个）；首次真 `make` 约 1–2 小时

## 编译

```bash
sh verify.sh && git add -A && git commit -m "build" && git push
```
`Actions → Run workflow`：`device=all`、`default_mode=wds`。

## 入口

刷完默认网桥，只输管理 IP（`172.10.10.241`）自动进 `/bridge/`；AP 模式进 `/ap/`。不登录可看状态，改设置需登录；后台 `http://172.10.10.241/cgi-bin/luci/`（根路径 `/` 现为状态页跳转，不再直达 LuCI）。

## 资料索引

- 版本与修复记录 → `CHANGELOG.md`
- 验收标准 / 运行期配置 → `STANDARDS.md`
- 界面、刷机、边界 → `VS010-r29-使用说明.md`
- 实机 BDF / GPIO / 分区原始参数 → `reference/vs010-oem/`


## 界面（UBNT / UniFi 深色风格 · 四界面全互访）

**r29.9 起三个界面都要、都同款**：`/ubnt/` 概览、`/bridge/` 网桥状态、`/ap/` AP 状态，统一深色侧栏（宽屏）/ 顶部横向 pill（手机竖屏）、KPI 条、时间与运行时长，导航五入口互通。

- `/ubnt/`：概览页 —— KPI 四卡、上行拓扑、无线射频、客户端表、网口状态
- `/bridge/` / `/ap/`：原有 GAUGE 圆环、网口 6 列、客户端、BDF、加速、守卫、**全部保留**，只在外层包一层共享皮肤（`vs010-ubnt.css` + `vs010-ubnt-skin.js`）
- 共享注入器只搬移 DOM 外层、不删不改任何原有节点与 id；KPI 靠 hook 原生 fetch + `Response.clone()` 拿，**零额外请求、零写入端点**，未登录只读
- 设置仍走受 LuCI 会话保护的 `vs010-setup.js`；模式守卫 `data-mode` 不变

**r29.10 起「所有界面互相点开 + 都能登录」**：`/bridge/`、`/ap/`、`/ubnt/`、根跳转 `/`、以及 LuCI 六个视图，**每一页都有一排同样的按钮**：概览 / 网桥状态 / AP 状态 / 常用设置 / OpenWrt·LuCI / 登录·退出。竖屏按钮条横向滚动、不隐藏。
登录按钮按 `vs010_setup/probe` 的会话态自动切换：未登录 →「🔑 登录 LuCI」(`/cgi-bin/luci/`)；已登录 →「🔑 已登录 · 退出」(`/cgi-bin/luci/admin/logout`)。两页复用共用控制台已发的 probe（hook + `clone()`），**零新增请求、零写入端点**；LuCI 视图本身在 admin 树下，能打开即已登录。

**WDS 客户端搜索主端**（r29.11）：网桥界面「常用设置 → ② WDS 主 / 客户端」有「🔎 搜索周边 WDS 主端 SSID」，列出 SSID / BSSID / 频段 / 信道 / 信号 / 加密；点「选用」自动填桥接目标并**跟随主端信道**，密码手填后保存即可关联 WDS 组。扫描是只读端点，需登录。

离线看效果：`demo/ubnt-预览.html` 双击即可（file:// 自动切内嵌演示数据）；`demo/ubnt-*-宽屏.png` / `ubnt-*-竖屏.png` 共 6 张，是三页两种尺寸的 Chromium 真渲染截图。

## 无线频宽（r29.12）

| 频段 | 默认 | 可选 | 说明 |
|---|---|---|---|
| **5.8G** | `HT160` = **160MHz 满速** | HT160 / HT80 / HT40 | QSDK `qcawifi.sh` 约定，`HT160` 就是 HE160；WDS 回程固定此值 |
| **2.4G** | `HT40` = **20/40MHz 共存** | HT40 / HT20 | `HT40` 下 20MHz 客户端照样能关联；`HT20` 强制仅 20MHz |

两个频段**独立字段**（`htmode` / `ht24`），互不串写：2.4G 绝不写 HT160/HT80，5G 绝不写 HT20。面板「④ WiFi 射频参数」分别下拉，后台与开机脚本各按 radio 的 `hwmode` 分组下发，非法残留值一律跳过。

## 产品标识 WDS/AP（仿UBNT）

> r29.13 起 **LuCI 高级后台也换成同款 UBNT 皮**（`/luci-static/vs010-ubnt` overlay，登录页同款）；
> 「系统 → 语言与界面 → 设计」或状态页「⑦ 外观」可随时切回 Argon。详见 `STANDARDS.md` 第二十三节。


固件标识 **WDS/AP（仿UBNT）**：编译产物名带 `WDS-AP-UBNT`、Release 名称标注、`/etc/vs010/product` + SSH banner、三界面侧栏与顶栏均可见。


## r29.65aa · 迁移后完整性自检（6.18 → 5.4）

```bash
sh vs010-custom/sourcebuild/tools/check-all.sh
# 或：python3 vs010-custom/sourcebuild/tools/verify-migration.py --check
```

`sourcebuild/MIGRATION-CONTRACT.json` 把配置 / 界面 / 主题 / 设置 / 工具共 100+ 项
业务资产逐项锁 sha256，缺一项即判红。🔴 非文件类 GitHub 设置（About / Secrets /
Actions 权限 / 旧 Release 说明）不在 git 里，清空仓库后须按
`_交付/VS010-5.4-r29.65aa-仓库设置核对清单.md` 手动核对。

唯一编译入口是**根级** `.github/workflows/vs010-build.yml`；
`vs010-custom/.github/workflows/build-source.yml` 只是双机型历史留档，GitHub 不执行。


## r29.65ab · 本仓库已精简

根级 `target/ package/ tools/ ...` 那份 OpenWrt 上游源码树已删（编译期 workflow
每次 clone 直系上游，仓库副本从未被读）。🔴 本目录 `vs010-custom/` 461 项
（含 `reference/` 130 项）、根级 `_交付/` 43 项、`ATR文件/` 6 项**全部保留**。
`sh sourcebuild/tools/check-all.sh` 仍是完整核验入口。若从旧仓库原地升级，
先覆盖增量包、再 `python3 sourcebuild/tools/slim-repo.py --apply`。


## r29.65ac · Actions run #3 修复

根级 workflow step 17 的裸 `cd openwrt` 会污染同一 run 块后续命令的 cwd，
使 `apply-official-bdf.py` 找不到 → exit 2。已改 subshell + 绝对前缀。
本目录业务文件一个字节未动；`check-all.sh` 新增 65ac 段真跑回归。


## r29.65ad · 交付目录已移除

仓库根 `_交付/` 与本目录内 `_交付/` 按用户要求全部移除，后续不再生成。
`verify.sh` 已解耦交付目录硬断言，r29.31 散件自愈改到 `/tmp/vs010-scatter`。
`reference/` 130 项、`ATR文件/` 6 项、`sourcebuild/` 定制层全部原样保留。
`sh sourcebuild/tools/check-all.sh` 仍是完整核验入口。


## r29.65ae · 官方 luci feed 缺 turboacc 修复

直系上游 R1 的 `feeds.conf.default` 指向官方 `git.openwrt.org/project/luci.git`，
不含 `luci-app-turboacc`。`check-no-protocols.py` 的最终校验改为按
`tmp/.packageinfo` 真实包定义分流；`adapt-upstream-packages.py` 只把白名单
孤儿符号在编译期 `.config` 降级。三份 `.config.*` 的 238 包基线一个字节未动，
`sh sourcebuild/tools/check-all.sh` 仍是完整核验入口。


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
