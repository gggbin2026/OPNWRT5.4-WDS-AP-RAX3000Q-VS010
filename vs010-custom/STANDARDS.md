# 固件验收标准（r25 起，每版必须遵守）
> 📦 **归档声明（r29.65k 迁移）**：本文件为历史流水档案，**唯一权威日志见仓库根 [`VS010-定制总日志.md`](../VS010-定制总日志.md)**。
> 保留原文是因为 `verify.sh` 有硬断言直接读取本文件；以后改文案请先跑自检。
> 内核唯一口径：Linux 5.4.164。


> 用户原话：「编译出来的固件一定要运行稳定，内存占用低，无线开启快，
> 即精简好用没有 BUG 的固件（以后都要按此标准修复），固件要保证能用 SSH 及串口等」。

这不是愿望清单，是**硬验收项**。`sourcebuild/tools/verify.sh` 与
`sourcebuild/diy-part2.sh` 每版逐条断言，缺任何一条直接 FAIL、不出包。

## 一、稳定（最高优先级，压倒一切新功能）

| # | 标准 | 落实 |
|---|---|---|
| 1 | 官方/实机验证过的东西绝不为了「更漂亮」去改 | switch `ar8327-initvals` 默认保留已验证档；U-Boot 本体不动；BDF 容器头沿用 kkstone 已验证 84 B |
| 2 | 配置每次开机幂等重写，重置后能长回来 | `vs010-mode` 的 `scrub()` 不受 applied stamp 限制 |
| 3 | 删服务不删依赖链 | 只删配置/自启链接/控制器，不动 `libuci`/`uhttpd`/闭源 `.ko` |
| 4 | 🔴 `bootargs-append` 不可删 | U-Boot env 实测只给 `console=ttyMSM0,115200n8`；`ubi.mtd=rootfs swiotlb=1` 必须来自内核 DTS，删了挂载不上 rootfs |
| 5 | 不重建 radio / 不 `wifi down` / 不重启机器 | 只改既有 `wifi-device`/`wifi-iface` 的 option |
| 6 | 一台机器一个常驻 | 仅 `vs010-tick`；机器狗出厂停用、DHCP guard 默认 monitor |
| 7 | 双线不再互相覆盖 | r26 全能包本身即单线（新增可切模式 + 设置面板）：只留 `build-source.yml`，无融合线残留，清空仓库解压即用 |

## 二、内存占用低

- `.config` 关闭 `autocore-arm` 等纯装饰/杂项包；`luci-app-firewall`、`bootstrap`、
  `odhcpd-ipv6only`、`dnsmasq` 冗余特性、`autoreboot` 全关
- **单常驻 `vs010-tick`** 合并 NTP / Snooping / WDS / 机器狗分频，不再一个功能一个 daemon
- `vs010-wds-pair loop` 开机延迟 `35s → 5s`、轮询 `60s → 120s`，少占 CPU
- 不启动 = 不占内存；不为了省几 MB flash 去删二进制冒破坏闭源依赖的风险

## 三、无线开启快

- 去掉开机 `sleep 15` 后台重试收敛，改成同步一次 `converge`
- 5G 单 VAP 收敛（`WDS-Bridge-Z`），同 radio 其余 VAP `disabled=1` 而非删段
- 信道 `auto`（ACS）是用户明确要求，保留；HE160 与 4addr 以实机 `wlanconfig ath1 list` 为准

## 四、精简好用、没有 BUG

- 网桥固件**只有** `/bridge/`，AP 固件**只有** `/ap/`，互不混装（`files.manifest` + `mode-exclude.*` 物理排除）
- Argon **2.4.3**（最后一个 Lua 兼容 tag），内置状态菜单
- 网桥/AP 界面的网卡信息必须显示**链接速率**（netdev 不上报时读交换芯片 PHY 实测并标注来源）
- 网桥/AP 界面必须显示**无线芯片温度**；无传感器时如实留白「—（无温度传感器）」，**绝不报错、绝不写假数值**
- 只列已插网线的口（carrier / operstate / ethtool 三重判定）
- 登录 `root / admin`，IP `172.10.10.241/22`（WDS 主 `.241`、客户端 `.242`、AP 恒 `.241`）

## 五、🔴 管理通道必须可用（每版硬断言）

| 通道 | 编译期 | 运行期 |
|---|---|---|
| SSH | `CONFIG_PACKAGE_dropbear=y` | `PasswordAuth=on` / `RootPasswordAuth=on`，不绑 Interface |
| 串口 | — | `ttyMSM0::askfirst:/bin/ash --login`，115200n8，TTL **1.8V** |
| TTYD | `CONFIG_PACKAGE_ttyd=y` + `luci-app-ttyd=y` | `/ttyd/` |
| LuCI | `uhttpd` + `luci-base` | `/cgi-bin/luci` |

## 六、网络与无线角色

- WAN / WAN6 删除、IPv6 全关、防火墙服务关、DHCP 服务端全关
- 🔴 <u>**WDS 主 / 客户端两端都绝不能开 DHCP 服务端**</u>：日志、下载页、网桥页标红划线
- **网桥模式只用 5G**：5G HE160 / `channel=auto` / `WDS-Bridge-Z`，**2.4G radio `disabled=1`**
- **AP 模式 2.4G 作为 AP 用**：`VS010-AP` / `RAX3000Q-AP`，密码 `AP123456`，5G 同时作为 AP
- MU-MIMO / WMM / 弱信号剔除与拒绝连接，两种模式都有

## 七、实机参数来源

- 全部 GPIO / LED / bootargs / MIBIB / BDF / U-Boot / CDT 参数来自
  `reference/vs010-oem/VS010-实机参数.log`，**实机读取、✅ 可直接使用**，不是推断
- 原始二进制在 `reference/vs010-oem/`（`MANIFEST.json` 带 sha256）
- `0:ART` / `0:APPSBLENV` 含本机 MAC，公开仓库建议脱敏

## 八、效率约定（回应用户「别老重复跑」）

- **不重复拉取远端**：素材已本地落库，后续版本直接复用，不重新 `git clone`、不重新下载上游
- **不重复解包**：`parse-vs010-backup.py` 校验 tar.gz sha256，命中
  `reference/backup/VS010-备份解析.json` 的 `source_sha256` 就直接复用
- 自检只读本地文件；`make` 只在用户显式 `Run workflow` 时跑一次
- 新增版本只做增量修改，不整树重出

## 九、边界（如实说明，不许包装成确定结论）

- 没实机、没跑 GitHub Actions 的 `make` 时，只交静态/注入/自检真跑结果
- `iw dev` 双频接口、HE160、4addr 以刷完实机为准
- 010 按键 GPIO 改的是内核 DTS；U-Boot 单槽（`APPSBL_1` 全 FF），救砖 TTL 在手边

---

## 九、配置入口与工作模式（r26 起，每版强制）

| 项 | 硬要求 |
|---|---|
| **写入必须鉴权** | 所有能改 SSID / 密码 / 角色 / 信道 / 模式的端点**只在 LuCI admin 树下**（继承 `root.sysauth`）；未登录自动 302 到登录页，`save()` 再做一次会话核实 + 403。**零裸 CGI 写入端点** |
| **直接输网址** | 状态页只读可见；配置面板探测到未登录就**锁定保存**并显示登录入口。从主题菜单进入时已登录，可直接操作 |
| **联动唯一入口** | `/usr/sbin/vs010-apply-config`：字段白名单 → 校验 → 原子写 `/etc/vs010/user.cfg`(600) → uci wireless → **一次** `/sbin/wifi reload` |
| **重启不丢** | `vs010-mode` / `vs010-wds-pair` 每次开机重读 `user.cfg`；空字段保持原值，不覆盖用户其它设置 |
| **不重建 radio** | 只改既有 `wifi-iface` 的 option 与 `disabled`；绝不 `wifi down`、绝不新增常驻进程、绝不重启机器 |
| **模式可切换** | `AP ⇄ WDS 桥接` 在面板里选；写 overlay 的 `/etc/vs010/mode` + 清 stamp + 重跑首启配置。两套界面都注入，但**菜单只注册当前模式一套**，两页各带 mode 守卫（不符只显示提示，不渲染另一套）——不串界面 |
| **WDS 主/客** | 左右滑动开关：左 `WDS-Z .241`、右 `WDS-K .242`；客户端可填主端 SSID / 密码 / BSSID 定向桥接 |
| **WiFi 参数** | 5G / 2.4G 信道（`auto` = QSDK ACS）、SSID 信号剔除值 `-100…-30 dBm`、最低连接保持时间 `1–60 s`，两种模式都联动落 `db_rssi_thr` / `db_timeout` |
| 🔴 DHCP | WDS 主 / 客两端都绝不能开 DHCP 服务端；面板、日志、下载页继续标红划线 |

---

## 十、一机型一包 · 双模式 · 界面即控制台（r27 起，每版强制）

| 项 | 硬要求 |
|---|---|
| **产物** | `matrix` 只按 `device` 展开：**VS010 1 个 + 3000Q 1 个，共 2 个固件**。禁止再按 `mode` 编 WDS/AP 两份。固件名带 `YYYYMMDD-HHMM` 与 `-dual` |
| **首启默认** | `default_mode`（默认 `wds`）只写 squashfs 里的 `/etc/vs010/mode`；切模式写 overlay，重启不丢，刷机不勾「保留配置」则回到默认 |
| **模式切换闭环** | 写 mode → 清 `applied` stamp → 重跑首启配置 → **清 `/tmp|/var/luci-indexcache*` + `modulecache` → `uhttpd reload`**（菜单按 `cur_mode()` 重建）→ 前端 2 秒自动跳到 `/bridge/` 或 `/ap/`。缺任一步菜单都不会自动换 |
| **不串界面** | 两套页面都注入；菜单只注册当前模式一套；设置面板带 mode 守卫；**整页** mode 不符时提示并自动跳到对应界面 |
| **常用设置全在页面** | 模式 / WDS 主客 / 桥接目标 / AP 双频独立 SSID 密码 / 5G·2.4G 信道 / 频宽 / 功率 / WMM / MU-MIMO / 弱信号剔除值 / 最低连接值 / 管理 IP·掩码 / 设备名 / STP / NTP / 主题 / 自检·机器狗·Snooping·日志 |
| **留给 LuCI** | 改 root 登录密码（开机脚本会归一为出厂值，页面改会打架）、固件升级、VLAN/静态路由、opkg 装包 —— 页面顶部常驻「🔧 LuCI 高级设置」入口 |
| **安全红线** | 写入与维护端点只在 LuCI `admin` 树（sysauth）；字段白名单 + 后端二次校验；维护动作是**固定命令枚举、零参数**；`user.cfg` 600；**禁止 eval 写值**（SSID 含空格/括号不得被当命令执行）；不提供「开启 DHCP 服务端」按钮 |
| **稳定红线** | 不新增常驻进程、不重建 radio、不 `wifi down`、不重启机器；一次 `wifi reload`；开机脚本重读 `user.cfg` 全字段 |

---

## 十一、界面布局与入口（r28 起，每版强制）

| 项 | 硬要求 |
|---|---|
| **两页排序一致** | 前 3 块必须完全相同：`系统仪表盘 · GAUGE` → `常用设置控制台 · SETUP` → `网络与本机 · NETWORK`。之后才是网桥（WDS/守护·RF·诊断·加速）或 AP（射频·终端·弱信号·BDF·加速）各自的业务显示。自检用 h2 顺序硬断言 |
| **GAUGE 置顶、只留仪表盘** | 三个环形仪表（CPU / 内存 / CPU 温度）+ 运行徽标 + **无线芯片温度**；详细数值微卡与 CPU/内存文字卡片**不显示**（DOM 隐藏/移除均可，但 JS 必须零空引用，删 DOM 就要 guard） |
| **网口命名** | 按实际物理网口顺序显示 `内网LAN1` / `内网LAN2`…（CGI 输出 `lan` 字段；`br-lan` 是二层桥，不占号）。表头 `内网 LAN`，**不要再出现旧的「已插网线 / 连接端口」独立卡片** |
| **速率显示** | `1000 → 1G`、`2500 → 2.5G`、`100 → 100M`、`10 → 10M`、读不到 `—`；必须标注 PHY 实测来源。`node` 真跑断言 `—\|10M\|100M\|1G\|2.5G` |
| **NETWORK 整合** | 网络三卡在前、内网 LAN 表在后，两页同序；AP 页的 LAN 表也从独立区块移进 NETWORK |
| **默认与跳转** | 刷完默认 **网桥**（`default_mode=wds` 写进 squashfs 的 `/etc/vs010/mode`）；新增 `www/index.html`，只输管理 IP 自动跳当前模式界面，CGI 不通 3 秒兜底 `/bridge/` |
| **只读 / 写入分离** | 所有状态 CGI 保持公开只读（未登录能看设备全部状态）；写入与维护端点只在 LuCI `admin` 树（未登录 302 / 403），面板显示「保存与维护已锁定」并引导登录 |
| **右上角开关** | 两页 header 右上角固定「⚙ 高级设置后台」→ `/cgi-bin/luci/`，窄屏回落流式；命名不许再写成 LuCI |
| **日志中注明直达路径** | CHANGELOG、Release 发布日志、使用说明、根跳转页、SETUP 维护区、界面「查看日志 / 一键自检」输出首行、后端 `ACTS.log` 输出末尾，**全部写明** `http://<设备IP>/cgi-bin/luci/`（默认 `172.10.10.241`；`/cgi-bin/luci` 同效），并提示根路径 `/` 已改为状态页跳转、不再直达 LuCI。后端提示必须是固定串、零参数；README 只保留一行可复制入口，不堆修复记录（r29.3） |
| **对比度** | 深色主题里，SETUP 白底卡片的 h3 / label / 滑块文字必须强制深色，避免被页面浅色规则盖成不可读 |

---

## 十二、深度核验红线（r28 起，每版强制）

| 风险 | 硬护栏 |
|---|---|
| **LuCI 后台打不开** | 所有 `*.lua` 必须过 `tools/luacheck.py`（纯标准库词法：字符串内裸换行、未闭合、括号配对）。`jesc()` 这类把真实换行写进字符串字面量的错误，Lua 会直接 `unfinished string` → controller require 失败 → 整个后台 500、probe/save 全挂。禁止只靠 grep 断言 |
| **根路径不跳转** | `vs010-luci-fix` 必须显式 `uci set uhttpd.main.index_page=index.html`。`luci-base` postinst 会把它设成 `cgi-bin/luci`，不覆盖则 `/www/index.html` 永不返回。`/cgi-bin/luci/` 是显式路径，不受影响 |
| **无线起不来** | 本源码线 `.config` 是 `kmod-ath11k + mac80211 + wpad-wolfssl`，但无线脚本沿用 QSDK `qcawifi.sh` 约定（`hwmode=11axa` + `htmode=HT160` 表示 HE160，`vs010-wds-pair` 已验证）。**频宽白名单只放行 `HT160/HT80/HT40`**，禁止把 `HE160/HE80/VHT80` 暴露到界面；`apply_radio()` 对非法残留值必须跳过而不是写入 radio |
| **LAN 名错标** | `vs010-links` 的 `lan` 字段按**物理口固定映射**（`eth0\|lan1 → 内网LAN1` …），不得按「第几个已插线的口」递增；`br-lan` 是二层桥，必须 `continue` 不进表格 |
| **编译链断点** | `verify.sh` 每版跑：workflow 关键项、所有 `run:` 块 `bash -n`、`files.manifest` 每个文件存在、全部 `.lua`/`.sh`/CGI/内联 JS 语法检查 |
| **网页打不开** | 演示站点用真实 HTTP + Chromium 断言：根跳转、两页首个 h2、3 环表、7 分组、右上角按钮、内网LAN1·1G、零 JS 错误；再注入未登录态断言「状态可见 + 保存禁用」 |

---

## 十三、界面文案与视觉基线（r29 起）

- 端口块统称 **「网口状态 / 网口信息」**（`网口状态 · PORT STATUS`），不再叫「网口速率」；「链接速率」只是其中一列，必须保留；1000M 统一显示 `1G`。
- 所有**状态栏、选项卡、徽章、按钮、输入项、滑块**统一 `border-radius:999px`（两端圆弧/胶囊）。大卡片与多行日志输出块保持原圆角，不做全页胶囊化。
- 页面自身 CSS 必须用 `!important` 压住 `vs010-setup.js` 运行时注入的 `<style>`；`vs010-setup.js` 自身也要同步改，保证主题内单独打开设置页一致。
- 每版自检必须断言：两页 6 列表头、状态栏存在、椭圆规则在位、旧标题不残留、setup.js 圆角数 ≥9、LuCI 菜单名统一。


---

## 十四、双向导航基线（r29.2 起）

- **必须双向**：状态页右上角「⚙ 高级设置后台」→ `/cgi-bin/luci/`；LuCI 侧必须有**一级 leaf 菜单**「← 返回网桥/AP 状态」（`{"admin","vs010_home"}` + `call("go_home")`），按 `/etc/vs010/mode` 302 到 `/ap/` 或 `/bridge/`，保证从后台任意页面可回。
- 每个 `vs010_*.htm` 模板顶部必须有 `border-radius:999px` 胶囊返回按钮；独立状态页直链、根跳转页 `/` 按模式自动跳，三者并存。
- LuCI 内嵌 iframe 页保留「也可单独打开」直链；菜单/链接文案与 r29「网口状态」保持一致，禁止引用源码线不存在的命令（如 `vs010-theme`）。
- 每版自检断言：一级菜单与 `go_home()`、6 个模板返回按钮、旧「网口速率」零残留。


## 十五、编译期协议精简基线（r29.4 起）

- **不能只靠运行期关**：`.config.*` 里 `ppp` / `ppp-mod-pppoe` / `kmod-ppp*` / `kmod-pptp` / `luci-proto-ppp` / `kmod-qca-nss-drv-pppoe` / `ipv6helper` / `luci-proto-ipv6` / `odhcp6c` / `6in4` 必须 `is not set`；`firewall` / `ip6tables` / `libip6tc` / `kmod-*6` 尽力关闭。
- **必须连 `target/linux` 的 `DEFAULT_PACKAGES` 一起摘**，否则 `make defconfig` 会把 `CONFIG_DEFAULT_ppp=y` 重新拉回 `CONFIG_PACKAGE_ppp=y`。流程固定：`cp .config → diy-part2(strip) → make defconfig → check-no-protocols.py → make download`。校验发现 MUST_OFF 被拉回直接 `::error::` 拒绝出包。
- **内核 `CONFIG_KERNEL_IPV6=y` / `CONFIG_IPV6=y` 保留**：QSDK 12.2 / NSS 驱动有编译期依赖，删符号会破坏无线与网口加速；实际网络层由 `net.ipv6.conf.*.disable_ipv6=1` + `accept_ra=0` + `autoconf=0` + 运行期 `kill_ipv6()`（删 WAN6、`dhcp.lan.{ra,dhcpv6,ndp}=off`、停 odhcpd）关死，**无 v6 地址、无路由、无协议页面**。
- IPv4 侧 `iptables` 保留（诊断命令与 NSS 依赖需要）；`rpcd-mod-rrdns` / `firewall` 不编入。**r29.7 修正**：`dnsmasq-full` 因 AP 界面要可选 DHCP 服务端而编回，但默认 `dhcp.lan.ignore=1` + init `disable`，**不开时零常驻、不占运行内存**；`kill_dhcp()` 每次开机重读 `user.cfg`，WDS 模式硬禁止开启。
- 每版自检：两份 `.config` 黑名单零 `=y`、`CONFIG_DEFAULT_*` 零 `=y`、两个工具在位、调用顺序正确、负例被拦。


## 十六、极致精简与加速护栏（r29.5 起）

- **协议/插件越少越好**，但有一条硬边界：`MUST_KEEP` 清单（见 `tools/check-no-protocols.py`）里 **NSS 全链路 + LuCI 后台核心 + SSH/串口/TTYD + opkg + ethtool/swconfig** 缺任意一项 → `::error::` 拒绝出包。理由：删了加速包或 `luci-mod-*` 会直接撞「网口速率正常、后台不报错、能自己加插件」三条底线。
- **DNS 编译期移除**：`dnsmasq-full` / `dnsmasq` / `rpcd-mod-rrdns` 不编入；NTP 服务器本就是纯 IP（`172.10.10.254` 等），不依赖本机 DNS。CGI 里读 `/etc/resolv.conf` 的字段在无文件时返回空值，不报错、不伪造 DNS。
- **WAN 编译期删除**：`diy-part2 → strip-protocols.sh` 往源码树 `package/base-files/files/etc/uci-defaults/99-vs010-no-wan` 追加脚本，在 `board.d/02_network` 之后删 `network.wan` / `wan6` / `dhcp.wan6`、清 ULA。**只动 UCI，绝不改 switch/GMAC 寄存器**（改错网口全灭）；运行期 `scrub()` 每次开机再兜底。WAN 物理口仍桥进 `br-lan`。
- **内核保守裁剪**：`tools/slim-kernel.sh` 用**白名单式黑名单**，只关组播路由/PIM/SCTP/DCCP/GRE/IPIP/VLAN/命名空间/IPv6 多表与 Seg6；绝不碰 `CONFIG_IPV6`（QSDK/NSS 编译依赖）、`CONFIG_BRIDGE`/`STP`（防环）、`CONFIG_NF_*`/`NETFILTER`（NSS 依赖）、`MAC80211`/`ATH11K`。符号被 Kconfig 拉回只给 notice，不阻断编译。
- **加速一律保留**：`kmod-qca-nss-dp` / `nss-drv` / `nss-ecm-standard` / `wifi-meshmgr` / `qca-ssdk-nohnat` / `qca-nss-fw-ipq50xx-retail` / `MAC80211_NSS_SUPPORT` / `luci-app-turboacc`。`ppp` 类拨号加速模块已随 PPP 一起删（纯桥用不到）。
- **响应速度**：单常驻 `vs010-tick`；`autocore-arm` 关；`block-mount` / `luci-app-filetransfer` / 科学上网类空壳 `INCLUDE_*` 配置选项清零。`opkg` 必须保留（用户要自行加插件）。
- 每版自检：两份 `.config` DNS 零 `=y`、MUST_KEEP 全在位、内核黑名单无危险符号、源码树真跑生成 uci-defaults 且不误伤依赖符号、两个负例（删 ECM / DNS 回流）被拦。


## 十七、VS010 编译链护栏（r29.6 起，硬性）

- **每版必须自检 `ipq5000-vs010.dts` 花括号配对**：DTS 多/少一个 `};` 会让 dtc 在镜像打包阶段失败，表现是「编译跑了 1 小时才 exit 2」，且只有 VS010 挂、3000Q 正常。`verify.sh` 与 `preflight-vs010.sh` 双重断言，负例必须被拦。
- **`DEVICE_PACKAGES` 只放真实包名**：绝不放 `ATH11K_MEM_PROFILE_256M` 一类的 `.config` 符号（它靠 `DTS_CPPFLAGS-$(CONFIG_...)` 生效）。Device 定义与 `cmcc_rax3000q` 保持逐行对齐，只允许 vendor/model/`ipq-wifi-*` 不同。
- **注入后必须跑 `tools/preflight-vs010.sh`**：`diy-part1.sh` 与 `inject-vs010.py` 双入口调用。检查项：Device 包列表、TARGET_DEVICES 顺序、DTS 配对 + cpp 预处理 + dtc 真编译、ipq-wifi 注册与 BDF 84+131072 字节格式、board.d 不粘连且全 LAN、GNU make 真解析生成 `Package/ipq-wifi-cucc_vs010`。
- **`Compile the firmware` 必须留可定位的失败日志**：`tee /tmp/vs010-build.log`；三轮重试全失败时输出「错误行最后 100 条 + 日志最后 120 行」并 `::error::`。禁止只留 `make -j || make -j1 || make -j1 V=s` 导致页面截断后只剩 `exit code 2`。
- `Node.js 20 is deprecated` 是 GitHub runner 的 warning，与编译失败无关，不要当错误处理。
- `board.d` 的 VS010 case 全 LAN（`1:lan:4`），与 `99-vs010-no-wan` 一致；`generate-ipq-wifi-package` 标题不含括号。


## 十八、AP 可选 DHCP 与时间显示（r29.7 起）

- **AP 界面「⑥ DHCP 服务 · ADDRESS POOL」**：滑动开关（关闭交上级 / 开启本机发地址）+ 地址池起始 IP + 地址数量 1–253 + 租期（1m…24h 或 60–604800 秒）。两页共用 `vs010-setup.js`，分组顺序 ①…⑧ 完全一致，仅「相关设置」不同。
- **网桥模式硬禁止**：前端按当前模式 `disabled` 掉整组输入并给锁定提示；后端 `vs010-apply-config` 与开机 `kill_dhcp()` 双重强制 `dhcp.lan.ignore=1`，即使用户从 WDS 页提交 `dhcp_enabled=1` 也会被关掉。内网始终只允许一台 DHCP。
- **联动链**：面板 → 受 LuCI `admin` 树 sysauth 保护的 `/save` → 字段白名单与校验 → 原子写 `/etc/vs010/user.cfg`(600) → `uci dhcp.lan.{ignore,start,limit,leasetime}` → `dnsmasq` enable/restart（或 stop/disable）；开机 `scrub()` → `kill_dhcp()` 重读 `user.cfg` 恢复，**重启不丢、不新增常驻进程**。
- **编译期**：`CONFIG_PACKAGE_dnsmasq-full=y` + `dnsmasq_full_dhcp=y` 必须在位（`check-no-protocols.py` 的 MUST_KEEP）；`strip-protocols.sh` 不再剥离它。默认 `ignore=1` + disable，符合「低内存」。DNS 转发仍不启用，NTP 三台服务器本来就是纯 IP。
- **两页 GAUGE 内置顶椭圆徽章**：`时间 <本地时间>（未校时）` + `运行 <N天 HH:MM:SS>`，数据来自各自 CGI 已有的 `time` / `uptime` 字段；不复活 r28 删掉的详细信息卡片。未登录仍只读可见。
- **3000Q 6.4 移植基线**：`reference/rax3000q-6.4-baseline/` 固定归档「编译成功那版」的 DTS / BDF / ART / `.config` / Device / board.d / ipq-wifi Makefile / U-Boot，附 `MANIFEST.json`（sha256）与 `README-6.4移植基线.md`。**二进制板级资产可复用，QSDK 5.4 源码/驱动/NSS 必须重做**，说明里写清边界，避免把 21.02 源码树直接升 6.4。
- 每版自检：4 个 DHCP 字段全链路、分组顺序、WDS 锁定、开机重读、dnsmasq MUST_KEEP、两页时间徽章、基线 MANIFEST 逐字节、脚本语法、负例。


## 十九、UBNT 风格概览页与双机型 6.4 基线（r29.8 起）

- **`/ubnt/` 起初是第三入口**：r29.9 用户确认「三个界面都要 UBNT 风格」后，采用共享皮肤方案把 `/bridge/` 与 `/ap/` 视觉整体换成 UBNT，**不推倒重写两页**（GAUGE 时间徽章、模式守卫、共用控制台、几百行 JS 全部保留）。r29.10 用户进一步确认要「替换 + 全互访 + 能登录」，见第二十一节。
- **零写入**：UBNT 页只 GET `/cgi-bin/vs010`、`bridge`/`apstatus`（按模式二选一）、`vs010-links`；**绝不**调用 `vs010_setup/save|act`。设置容器由 `../vs010-setup.js` 自行鉴权，`data-mode="auto"` 不触发跳转。
- **响应式是硬要求**：宽屏 ≥900px 左侧 224px 深色栏；<900px 折叠成顶部横向 pill，外部导航组隐藏但主导航补「高级后台」入口。用户主要在手机上看，竖屏不得出现侧栏挤压主区。
- **离线预览**：`location.protocol==='file:'` 或 `?demo=1` 自动用内嵌 mock，不 fetch、不加载 setup.js，`demo/` 里同时存页面与两种尺寸截图。
- **双机型 6.4 基线**：`reference/rax3000q-6.4-baseline/` 与 `reference/vs010-6.4-baseline/` 成对存在，各自 `MANIFEST.json`（sha256）+ `README-6.4移植基线.md`。VS010 基线额外含实机 `vs010.dtb`、反编译 DTS、OEM `0-*` 分区、board-id 变体 BDF、switch OEM 档、注入脚本。**基线里只能放 r29.6 修正版 DTS（59/59 配对）**，自检会拦花括号不配对。
- 说明必须写清四条边界：二进制板级资产可复用 / QSDK 5.4 源码与 NSS 闭源驱动必须重做 / VS010 与 3000Q 的 GPIO·switch·分区差异 / 建议另起 6.4 仓库。ART、`0-*`、flash 备份含本机 MAC，公开仓库建议脱敏。


## 二十、三界面同款 UBNT 皮肤（r29.9 起）

用户确认「三个界面都要」= **`/ubnt/` / `/bridge/` / `/ap/` 三入口共存，且都要 UBNT 风格**，不是二选一替换。

- **共享两份资源**：`www/vs010-ubnt.css`（只定义 `u-*` 与 `body.ubnt-body`，**绝不覆盖两页任何原有选择器**）、`www/vs010-ubnt-skin.js`（head 同步加载，先于页面内联脚本完成 fetch hook）。
- **零侵入硬约束**：两页 HTML **只加 2 行**（link + script）。注入器在 `DOMContentLoaded` 把 body 非 script 子节点整体搬进 `.u-content`，**不删、不重命名、不改写任何原有节点与 id**，只在外面套侧栏 + 顶栏 KPI。两页几百行 JS 的 `getElementById` 全部照常命中；`script` 节点留在原位，不会重新执行。
- **数据零额外请求**：hook 原生 `window.fetch`，只接 `cgi-bin/bridge` / `cgi-bin/apstatus`，用 `Response.clone().json()` 读一份，原页面 `.then(r=>r.json())` 完全不受影响。**不接 `vs010-links`**（它没有 time/uptime/sys，会冲掉 KPI），且 paint 里空值不覆盖已有值。
- **配色统一深色**：两页原本就是 `--bg:#0e1520` / `#0a1120`，`/ubnt/` 从 r29.8 的浅色同步切到深色，三页一致，不半深半浅。硬编码浅底改 `var(--soft)`，红字改 `#ff7b7b` 保证深底可读。
- **响应式不变**：≥900px 左侧 220px 深色栏（sticky）；<900px 折叠顶部横向 pill，外部导航组隐藏但主导航保留「高级后台」。
- **导航五入口互通**：概览 / 网桥状态 / AP 状态 / 常用设置 / 高级设置后台，当前页高亮。模式守卫 `data-mode` 不变，手动输错网址仍 2 秒自动跳到对应界面。
- **顺带修口径回归**：两页 HTML 里 r28 写死的「本机 WDS 与 AP 均已关闭」红字与 r29.7「AP 可开 DHCP / WDS 硬禁」冲突，统一改成新口径并纳入自检，防止回归。
- 自检覆盖：三页资源注册、两页恰好 2 行新增、原有 id 全在、CSS 零覆盖、clone hook、零写入、三入口导航、深色统一、静态文案、JS 语法、6 张真渲染截图。


## 二十一、四界面全互访与登录贯通（r29.10 起）

用户明确要求：**UBNT 界面正式替换 AP / 网桥界面；所有界面与 OpenWrt（LuCI）界面能互相点开；都要有按钮；都要能登录。**

- **「替换」的落地口径**：`/bridge/` 与 `/ap/` 已是 UBNT 深色界面（共享皮肤外层包裹），但**不推倒重写**——重写会打断已验证的 GAUGE 数据源、模式守卫、DHCP 控制台、网口 6 列等。视觉替换 + 功能全留，是风险最低的等价替换。
- **四类界面、同一排按钮**：`/bridge/`、`/ap/`（由 `vs010-ubnt-skin.js` 动态生成 `.u-jump`）、`/ubnt/`（`.jumpbar`）、根跳转 `/`（`.nav`）、LuCI 六个 `vs010_*.htm` 视图（`.vs010Nav`），**每页都有 6 个入口**：`/ubnt/` 概览、`/bridge/` 网桥状态、`/ap/` AP 状态、`/cgi-bin/luci/admin/status/vs010_setup` 常用设置、`/cgi-bin/luci/` OpenWrt·LuCI、登录/退出。
- **登录态必须真实可用**：未登录显示「🔑 登录 LuCI」→ `/cgi-bin/luci/`（LuCI 登录页）；已登录显示「🔑 已登录 · 退出」→ `/cgi-bin/luci/admin/logout`。会话判定统一走 `vs010_setup/probe`（只读 GET，`{"ok":1}` 即已登录），与 `vs010-setup.js` 的 `AUTH` 同源，不会出现「显示已登录但保存被拒」。
- **两页零新增请求**：注入器在原有 fetch hook 上加一个 `vs010_setup/probe` 分支，用 `Response.clone().json()` 读 `ok`，**复用共用控制台本来就发的那次 probe**；主 CGI 的 `cgi-bin/(bridge|apstatus)` 分支与 `空值不覆盖` 逻辑不动。
- **竖屏硬要求**：互访条 `overflow-x:auto` 横向滚动，**绝不 `display:none`**；手机上也必须能点到全部 6 个入口（顶栏另有登录按钮兜底）。
- **LuCI 侧**：六个视图保留原有 `class="vs010Back"` 胶囊返回按钮与 `border-radius:999px`，新增按钮条只是叠加；`vs010_setup.htm` 的 `data-mode="auto"` 与面板本体不动。LuCI 视图本身在 `admin` 树下，能打开即已登录，故固定给「退出」按钮。控制器一级菜单 `vs010_home` 的 302 回跳保留。
- **零写入红线不变**：注入器里**绝不出现** `vs010_setup/save|act`、`/save`、`/act`；登录/退出只是 GET 跳转。未登录时状态页只读、设置容器仍由受 sysauth 保护的 `vs010-setup.js` 锁定。
- 自检覆盖：四类界面逐页验 6 个入口、登录态 hook、退出链接、两页仍恰好 2 行引入、CSS 零覆盖、LuCI 原返回按钮、Lua 词法、三页 + 根页内联 JS、6 张真渲染截图。


## 二十二、WDS 客户端搜索周边主端与频段跟随（r29.11 起）

用户要：网桥界面作为客户端时，点一下搜索列出一堆 SSID，点选后填密码，并**自动关联 WDS 组的频段**。

- **只读扫描端点**：`/cgi-bin/luci/admin/status/vs010_setup/scan` 挂在 `admin` 树下继承 `sysauth`（未登录 403）。**零 HTTP 参数**：接口由 `/usr/sbin/vs010-scan` 自己按 `ath1/wifi1/wlan1/ath0/wifi0` 顺序探测，命令串写死，不接受 `iface`/`cmd` 之类输入 → 无命令注入面。
- **扫描脚本纯只读**：只做一次主动扫描（`timeout 8 iw dev <iface> scan`，兜底 `wlanconfig list scan`），**不写 UCI、不 reload、不重启**。输出 JSON：`ssid/bssid/freq/channel/band/signal/enc`。隐藏 SSID 过滤；SSID 含空格/括号由 awk 内 `jstr` 转义；`wlanconfig` 兜底结果带 `approx:1` 并标注「估算」，不伪装精确；无工具/无接口/超时一律返回 `ok:0` + 明确 msg，**绝不伪造 SSID**。
- **前端联动（共用 `vs010-setup.js`，三页与 LuCI 设置页同时生效）**：② WDS 分组内加搜索按钮 + 结果表（按信号排序）。点「选用」→ 自动填 `peer_ssid` / `peer_bssid`，把 `ch5g`（2.4G 则 `ch24g`）设成扫描到的信道，若当前是主端则**自动切到 WDS 客户端**并在提示里明说，最后聚焦 `peer_key` 让用户手填密码。未登录时按钮 `disabled`、点击给登录引导。
- **后台闭环（无需新字段）**：`ch5g` / `peer_ssid` / `peer_key` / `peer_bssid` 本来就在 `apply-config` 白名单与 `user.cfg` 里；`vs010-wds-pair` 的 `resolve_wds()` 读 `ch5g` → `uci set wireless.$d.channel=$WDS_CH`，读 `peer_bssid` → `wireless.$primary.bssid`。**WDS 主客必须同信道才能建 4addr 桥**，所以「跟随频段」不是显示效果，是真正落到 5G radio 上。保存后仍是一次 `wifi reload`，开机重读，重启不丢。
- **体验边界**：主动扫描约 2–5 秒，期间桥接可能短暂抖动，前端必须提示；扫描结果**不自动写配置**，必须用户点「选用」+ 填密码 + 保存，避免误连。
- 自检覆盖：manifest 注册、`sh -n`、零参数、纯只读、Lua 词法、四例 mock 真跑（iw 主 / wlanconfig 兜底 / 无工具 / 无接口）、前端按钮与联动字面、后台闭环、既有分组与椭圆未被挤掉、3 张真渲染截图。


## 二十二、双频宽与产品标识（r29.12 起）

### 两个频段必须独立字段，绝不共用一个 htmode

| 字段 | 管谁 | 允许值 | 默认 | 语义 |
|---|---|---|---|---|
| `htmode` | **5.8G** | `HT160` / `HT80` / `HT40` | `HT160` | QSDK `qcawifi.sh` 里 `HT160` = HE160 = **160MHz 满速**；写 `HE160`/`VHT80` 会让 5G radio 起不来（r28 实测） |
| `ht24` | **2.4G** | `HT40` / `HT20` | `HT40` | `HT40` = **20/40MHz 共存**（20MHz 客户端照样能关联）；`HT20` = 强制仅 20MHz |

- **交叉串写必须拒**：2.4G 绝不写 HT160/HT80/HE40，5G 绝不写 HT20。后台 `case` 双白名单 + 开机脚本双 `case` + AP 内联按 `hwmode` 分组，三处都要挡。
- **WDS 回程**：`vs010-wds-pair` 固定 `HT160`（160MHz），2.4G 不参与 4addr 桥接 —— 不因新增 ht24 而改动。
- **非法残留值跳过**：旧 `user.cfg` 里若有 HE160/HT160 落在 2.4G 侧，开机脚本只 log 不写 UCI，保留编译期默认，绝不写非法 `htmode`。
- **面板**：「④ WiFi 射频参数」两个独立下拉（`sel` 5G / `selLabels` 2.4G，值与显示文案分离），hint 必须写明「HT40 = 20/40 共存」与「勿填 HE160」。
- **持久化**：`ht24` 进 `user.cfg`，空字段保持原值，开机重读，重启不丢。

### 产品标识 WDS/AP（仿UBNT）

用户说「生成的固件要添加为 WDS/AP（仿UBNT）」，按**产品命名/标识**落地（不是新增第三种工作模式 —— AP ⇄ WDS 双模式单包架构不变）：

- 编译产物名 `Nwrt-QSDK12.2-5.4-**WDS-AP-UBNT**-<日期>-...-dual-squashfs-nand-factory.ubi`；**前缀/后缀原样保留**，既有下载/校验脚本不受影响。
- Release `name` 与 `body` 标注产品名 + 双频宽口径；tag 不变。
- 固件内 `/etc/vs010/product`（单行产品名）+ `/etc/banner`（SSH 登录横幅），两者必须注册进 `files.manifest`。
- 三界面（`/bridge/`、`/ap/`、`/ubnt/`）侧栏 brand、顶栏 pill、`<title>`，以及根跳转页，统一显示 **WDS/AP（仿UBNT）**。
- 自检覆盖：双白名单、mock 真跑 4 交叉负例、product/banner、manifest 注册、workflow 命名与 Release、界面显示、命名前后缀不回退。


## 二十三、LuCI 后台 UBNT 皮肤（r29.13 起）

### 分层：自研三界面 ≠ LuCI 主题

| 层 | 路径 | 实现 |
|---|---|---|
| 自研状态页 | `/bridge/` `/ap/` `/ubnt/` | `vs010-ubnt-skin.js` + `vs010-ubnt.css` 注入器 |
| **LuCI 高级后台** | `/cgi-bin/luci/` | `luci.main.mediaurlbase` 指向 overlay 目录，加载 `css/cascade.css` |

用户说「连 LuCI 后台也变成 UBNT 风」时改的是**第二层**，两层要同款但各自独立，不得互相覆盖。

### overlay 硬约束

1. **第一条规则必须是 `@import url("/luci-static/argon/css/cascade.css")`** —— CSS 规范要求 `@import` 在所有其它规则之前；`@import` 内部相对 `url()` 相对于**被导入文件自身**解析，因此 Argon 的 `../fonts|../img|../icon` 仍指向 `/luci-static/argon/`，零 404。
2. **用 `html:root` / `html body <长链>` 选择器 + `!important`** —— Argon v2.4.3 的 `header.htm` 在 `<link>` 之后内联 `dark.css` 和用户在 `/etc/config/argon` 配的主色，两者都带 `!important`；同优先级下特异性高的胜出，UBNT 配色才不会被暗色偏好冲掉。
3. **只改外观属性**：颜色 / 背景 / 边框 / `border-radius` / 阴影 / 字体。**绝不写** `display` / `visibility` / `position` / `width` / `height` / `float` / `overflow` 到任何既有元素 —— Argon 响应式与交互一字不动。唯一例外是两处「品牌副标」伪元素用 `display:block`，属新增装饰，不改变既有盒模型。自检用正则剔除注释与伪元素规则块后硬校验（`min-width` 这类媒体查询参数不算违规）。
4. **编译期补齐静态资源**：workflow 在 `Assemble files` 里把 `feeds/luci/themes/luci-theme-argon` 的 `htdocs/luci-static/argon/` 整目录 `cp -a` 到 `/luci-static/vs010-ubnt/`，补齐 `header.htm` 里 `<%=media%>/icon/...`、`favicon.ico` 等引用；随后把清单里的 overlay `css/cascade.css` 覆盖回去。**官方 Argon 任何文件零改动**，LuCI 下拉随时可切回。
5. **目录不存在必须硬失败**：`find` 找不到 Argon 静态目录 → `::error::` 停止构建，绝不出一个图标全 404 的固件。

### 主题注册与联动（四处必须一致）

| 处 | 值 |
|---|---|
| `S18 vs010-luci-fix` | `luci.themes.Argon=/luci-static/argon`、`luci.themes.UBNT=/luci-static/vs010-ubnt`；`mediaurlbase` 空/异常 → 默认 UBNT |
| `S99 vs010-mode` | 白名单 `/luci-static/argon` \| `/luci-static/argon2` \| `/luci-static/vs010-ubnt`，尊重用户选择 |
| 面板 ⑦ 外观 | `theme = ubnt`（默认）\| `argon` \| `argon243` |
| `vs010-apply-config` | `ubnt → /luci-static/vs010-ubnt`，其余 `→ /luci-static/argon` |

🔴 **源码编译线里 `/luci-static/argon2` 不存在**（workflow 把 v2.4.3 直接覆盖进 `luci-theme-argon`）。旧版注册 `Argon_243`、把 `argon243` 映射到 `argon2` 是点了就花屏的死选项，r29.13 已移除该注册并改映射。另：旧版面板每次保存都会无条件把 `mediaurlbase` 写回 argon，会把用户选的 UBNT 皮覆盖掉 —— 四处必须同时改，漏一处就会出现「切了又被打回」。

### 回退

LuCI「系统 → 语言与界面 → 设计」选 `Argon`，或状态页「⑦ 外观」选 `argon`，S18/S99 白名单都会尊重，开机不会被打回。overlay 目录与 Argon 目录完全独立，删掉 overlay 也不影响 Argon 本体。


## 二十四、自检不得依赖工作区可执行位（r29.14 起）

### 事实

GitHub 网页上传 / 部分 zip 解压会把仓库文件 mode 统一抹成 `100644`。线上 `cd08217` 实证：

```
100644  sourcebuild/files/usr/sbin/vs010-scan
100644  sourcebuild/files/etc/init.d/vs010-mode
100644  sourcebuild/diy-part1.sh
100644  sourcebuild/tools/verify.sh
```

而**编译期注入本来就会强制权限**：`Assemble files` 用 `install -m 644` 落盘后，对 `usr/sbin/*` / `usr/bin/*` / `etc/init.d/*` / `www/cgi-bin/*` / `*.sh` 执行 `chmod 755`。所以固件里脚本一定是 755，仓库工作区里是 644 完全不影响。

### 规则

1. `verify.sh` **禁止**用 `[ -x "...files/..." ]`、`[ -x "$VAR" ]` 这类检查源码树文件的断言 —— 只查「文件存在 `-f` + `files.manifest` 注册 + `sh -n` / `node --check` / Lua 词法」。
2. 自检里加静态护栏：若自身再出现对 `files/` 的 `-x` 检查，直接 `FAIL`，防止以后回归。
3. 权限模拟必须**真验证**：`/data/workspace` 挂载上 `os.chmod` 不生效（文件恒 777），此时「抹 664」是假 PASS —— r29.13 及以前就被这个假象骗过。r29.14 改用独立临时挂载目录解压全包、把 302 个文件全抹 `0o644` 并用 `stat` 逐项确认生效后，再跑顶层与 CI 双入口自检 → 均 PASS 第 29.14 次。
4. CI 的 `Initialization environment` 步骤直接跑 `sh sourcebuild/tools/verify.sh`；**自检一挂，`make` 根本不会开始**。所以日志里看到 `RESULT: FAIL` + `exit code 1` + 后面 `df -hT`，先修自检，不要去翻编译日志。

### 本次教训

`FAIL 扫描脚本缺或未注册` 的措辞也误导了排查 —— 实际是「文件在但查了执行位」。断言文案改成「已注册进 files.manifest 且文件存在（不依赖工作区执行位）」，以后一眼能分辨缺文件还是权限问题。


## 二十五、defconfig 之后的协议/加速配置（r29.15 起）

### 事实链

`diy-part2.sh` 在 `make defconfig` **之前**调用 `strip-protocols.sh`（清 `.config` + 源码树 `DEFAULT_PACKAGES`）与 `slim-kernel.sh`；`Download package` 步骤里 `make defconfig` 之后由 `check-no-protocols.py` 校验。

🔴 **`make defconfig` 会重新解析 `DEFAULT_PACKAGES` 与包依赖**，所以：

| 现象 | 原因 |
|---|---|
| `ppp` / `ppp-mod-pppoe` / `ipv6helper` 被拉回 | 它们来自 `include/target.mk` 的 `DEFAULT_PACKAGES.router` 与 feeds，旧 strip 只扫 `target/linux` |
| `kmod-qca-nss-ecm-standard` 被取消 | 它依赖 NSS 驱动内部模块；把 `kmod-qca-nss-drv-pppoe` 一起关掉 → 依赖不满足 → Kconfig 取消 ECM |

### 硬规则

1. **strip 扫描全部定义位置**：`include/`、`target/`、`package/`、`feeds/` 下所有含 `DEFAULT_PACKAGES` 的 `Makefile` / `*.mk`（限文本、<512KB）。不许只扫 `target/linux`。
2. **驱动模块 ≠ 用户态协议**：`kmod-qca-nss-drv-pppoe` 是 NSS 连接加速的内部依赖，**必须保留 `=y`**；用户态 `ppp` / `ppp-mod-pppoe` / `luci-proto-ppp` / `luci-proto-ipv6` / `odhcp6c` / `6in4` 仍**全部编译期关闭**。没有用户态拨号包就不会有 PPPoE 协议，符合「不要 PPP 等协议」。
3. **defconfig 后必须 `--repair` 兜底**：真实上游源码树结构与本地模拟不可能 100% 一致。workflow 顺序固定为：

   ```
   make defconfig
   python3 tools/check-no-protocols.py --repair .config   # 自动修正，不失败
   python3 tools/check-no-protocols.py .config            # 硬校验复核，不干净才拒绝出包
   make download -j8
   ```

   🔴 **repair 之后绝不许再跑 `make defconfig`** —— 会把刚强制写回的 MUST_KEEP 再次取消。
4. **repair 只改 CI 工作区的 `.config`**，仓库里的 `.config.vs010` / `.config.rax3000q` 模板不受影响；自检对模板做静态断言，对模拟拉回场景做 repair 真跑。
5. **notices 与 errors 分开看**：`firewall` / `block-mount` / `libip6tc` / `luci-app-filetransfer` 被依赖拉回、内核 `IP_MROUTE` / `IPV6_*` / `NAMESPACES` 被 Kconfig 拉回、`[preflight-VS010] dtc 预编译未通过`（源码树未齐）—— 全是**不阻断**的 notice/warning。只有 `::error::[r29.5]` 与 `Process completed with exit code 1` 才是失败原因。
6. **日志定位顺序**：先确认自检段有没有 `RESULT: FAIL`；没有就看 `Download package` 的 r29.5 注解；再没有才轮到 `Compile the firmware` 的 `make` 日志。1~2 分钟就失败、后面跟着 `df -hT`，基本都不是编译阶段问题。


## 二十六、高级后台主题必须首启就是 UBNT（r29.16 起）

### 踩过的坑

UBNT overlay 文件、CSS、注册都写了，但设备里还是 Argon —— 因为**启动顺序**：

```
S10  boot → /etc/uci-defaults/90_luci-theme-argon  设 mediaurlbase=/luci-static/argon
S18  vs010-luci-fix  白名单把 argon 当「用户选择」尊重 → 不改
S50  uhttpd 起来 → 高级后台是 Argon
```

「只在空/异常值时兜底」这种写法，**兜不住官方 uci-defaults 设的合法默认值**。

### 规则

1. `S18` 必须先 `uci -q set luci.themes=internal` 保险建段，再 `set luci.themes.Argon` / `luci.themes.UBNT`。没有段，`uci set` 静默失败 → LuCI 设计下拉里没有 UBNT 项。
2. **区分「首启默认值」与「用户显式选择」**：用 `/etc/vs010/theme.chosen` 标记。无标记 → 无条件设 `/luci-static/vs010-ubnt`；有标记 → 才走白名单尊重。
3. 标记由**状态页 ⑦ 外观 / 常用设置保存主题时**写。LuCI 自带设计页不写标记 → 开机回 UBNT，这是刻意的；文档里必须写清「要回退请用状态页」。
4. `S99 vs010-mode` 只看不覆盖，绝不能把 S18 设好的 UBNT 打回 Argon。
5. 自检必须**真跑** S18 的 `luci_fix()`（fake uci 环境），至少四例：首启 argon→UBNT、有标记 argon→保持、空值→UBNT、已 UBNT→幂等。只 grep 字符串不够 —— 上一版字符串全在，行为却是错的。
6. `vs010-apply-config` 写标记必须用脚本已有的 **`$D`**（`${VS010_DIR:-/etc/vs010}`），**绝不硬编码 `/etc/vs010`** —— 自检 mock 靠 `VS010_DIR` 注入临时目录，硬编码会在只读 `/etc` 上让后台真跑直接崩掉。

### 刷完自证

```sh
uci -q get luci.main.mediaurlbase     # /luci-static/vs010-ubnt
uci -q get luci.themes.UBNT           # /luci-static/vs010-ubnt
ls /www/luci-static/vs010-ubnt/icon/  # 图标在，不 404
```


## 二十七、UBNT 独立主题与 root 密码（r29.17 起）

### 主题：不编 Argon 包

用户方案「不编 Argon，直接把仿 UBNT 主题编进固件」是正解，按此执行。

| 规则 | 说明 |
|---|---|
| `.config` | 两份都 `# CONFIG_PACKAGE_luci-theme-argon is not set`；`check-no-protocols.py` 把它列入 MUST_OFF、从 MUST_KEEP 移除 |
| 素材来源 | workflow 把 `jerrykuku/luci-theme-argon @ v2.4.3` clone 到 **`/tmp/argon243`**，只取 Lua `.htm` 模板与静态资源，**不进 feeds、不编 ipk** → 没有 `90_luci-theme-argon` 抢 `mediaurlbase` |
| 🔴 模板必须改名 | `view/themes/argon/*` → `usr/lib/lua/luci/view/themes/vs010-ubnt/`。LuCI 按 `mediaurlbase` 的 basename 找 `themes/<name>/header.htm`，**只放 CSS 会让后台找不到 header 报错** |
| 静态资源 | `luci-static/argon/*` → `www/luci-static/vs010-ubnt/`（图标/字体/图片零 404） |
| CSS | 「Argon 原版 cascade.css + 仓库里的 UBNT 覆盖片段」合并成**单文件**，**零 `@import`**（argon 目录已不存在）。拦截用 `grep -qE '^[[:space:]]*@import'`，别用裸 `grep '@import'` —— 注释里出现字样会误伤 |
| 注册 | S18 `uci -q set luci.themes=internal` + `luci.themes.UBNT=/luci-static/vs010-ubnt`，默认 `mediaurlbase` 同值；下拉里不再有 Argon |
| 面板 | 「⑦ 外观」只留 `ubnt`；后台白名单只认 `ubnt`，提交 `argon` / `argon243` / `bootstrap` 一律 `ok=0` |

### 密码：出厂 admin，之后归用户

| 场景 | `fix_login()` 行为 |
|---|---|
| 首次开机 `root::`（空密码）/ `!`、`*`、`x` 锁定 | 写出厂 `admin`（`$1$VS010Z$UZ4qew78etSeRS5gXbjrR1`） |
| 仍是出厂 admin | 幂等，不重复写 |
| **用户已自设任意其它 hash** | 🔴 **直接 return，绝不覆盖**。重启、切模式、重跑首启配置都不会改回 admin |

改密码走 LuCI「系统 → 管理权」或 SSH `passwd root`。**不再需要任何「页面不提供改密码」的借口** —— 旧版每次开机归一 `admin` 是真 BUG，已修。

自检必须真跑 mock shadow 四场景，只 grep 字符串不算。


## 二十八、管理地址归用户（r29.18 起）

### 旧版真 BUG

面板改 `mgmt_ip` 写 `user.cfg` + UCI，但 `vs010-mode apply()` 不读它，只按 role 硬给 `.241/.242`。切 AP/WDS 会清 `applied` stamp 重跑 `apply()` → 自定义 IP 被打回；切主客滑块也被 `vs010-role apply_now` 覆盖。掩码同理被默认 `/22` 覆盖。

### 规则

1. **唯一真源** = `/etc/vs010/user.cfg` 的 `mgmt_ip` / `mgmt_mask`（面板「⑤ 网络与本机」保存）。
2. `vs010-apply-config` 保存时**同步写** `/etc/vs010/ipaddr` / `netmask`（旧脚本与 `vs010-role status` 仍读这两个文件，避免双源不一致）。
3. `vs010-mode apply()` 先 `cfg_get mgmt_ip`：有合法值就无条件采用，**`scrub()` / 切模式 / 切角色 / 重启都不覆盖**；无值才走「AP `.241` / WDS 主 `.241` / 客 `.242`」出厂约定。并把最终 IP/掩码回写两个旧状态文件。
4. `vs010-role master|client|auto` 用 `custom_ip()` 检测：有自定义值 → **只切角色 + 无线 + DHCP 兜底，不改 IP**，输出「🔒 检测到自定义管理地址，本次只切角色、不改 IP」；无自定义才按 `.241/.242`。
5. `scrub()`（每次开机跑）**只删 WAN/WAN6、改 ifname/type/vlan，绝不碰 `ipaddr`/`netmask`** —— 这条原本就对，不许改。
6. 自检必须真跑四场景：面板改 IP 三处同步、切主客 IP 不变、清 stamp 切模式 IP 不变、删掉自定义后出厂约定恢复。只 grep 字符串不够。

### 改 IP 的实际影响（写给用户）

| 项 | 影响 |
|---|---|
| WDS 桥接转发 | ✅ **无影响**。`br-lan` 二层转发不看管理 IP，WDS 主客关联、peer/BSSID、剔除弱信号全都不变 |
| 管理面 | 🔴 浏览器 / SSH / 状态页要用新地址；面板提示「3 秒后网络重载，请用新地址重开」 |
| 跨网段 | ⚠ NTP 三台服务器是纯 IP 直连（`172.10.10.254` / `172.100.10.254` / `192.168.1.254`），改到别的网段会「本轮三台均不可达」但 tick 不退出；AP 模式 DHCP 池 `dhcp_start` 需与 `mgmt_ip` 同段（后台有校验） |
| 重刷 / 恢复出厂 | 回默认 `.241`（合理：新固件首次），之后你再改就又归你 |
| 红字 DHCP 警示 | 不受影响，WDS 两端仍硬禁 DHCP 服务端 |

自证：`uci -q get network.lan.ipaddr`、`cat /etc/vs010/user.cfg | grep mgmt_ip`、`vs010-role status`。


## 二十九、独立主题模板路径重写（r29.19 起，编译期硬约束）

### 背景

r29.17 把 Argon v2.4.3 模板改名成 `themes/vs010-ubnt/`，但**只改目录名没改模板内容**。真实 v2.4.3 源码里有硬编码路径，改名后会断链。以下逐条来自 `jerrykuku/luci-theme-argon @ v2.4.3` 实测：

| 文件:行 | 硬编码 | 不修的后果 |
|---|---|---|
| `sysauth.htm:24` | `<%+themes/argon/out_header_login%>` | 🔴 **登录页 500**（模板不存在） |
| `sysauth.htm:163` | `<%+themes/argon/footer_login%>` | 🔴 同上 |
| `header.htm:41` / `header_login.htm:41` | `fs.readfile('/www/luci-static/argon/css/dark.css')` | `dark_css=nil`，暗色样式丢失 |
| `out_header_login.htm:11` | `include("themes/" .. theme .. "/header_login")` | 依赖 LuCI 模板变量，钉死更稳 |
| `footer.htm:54` | `L.require('menu-argon')` | 该 JS 在 `htdocs/luci-static/resources/`，**不在 argon 目录内** → 404 → 菜单不渲染 |
| `footer*.htm` | `ArgonTheme` | 与 `WDS/AP（仿UBNT）` 产品标识不一致 |

### 编译期规则（workflow `Assemble files` step）

1. `cp -R` 替 `cp -a`：`-a` 保留属主/xattr，`/tmp` 与 workspace 跨挂载会 `Operation not supported`；files/ 权限本就由 `install/chmod` 统一给定。
2. 复制 6 个 `.htm` 后，用 `python3` heredoc 统一替换：
   `themes/argon/`→`themes/vs010-ubnt/`、`/www/luci-static/argon/`→`/www/luci-static/vs010-ubnt/`、`include("themes/" .. theme .. "/header_login")`→`include("themes/vs010-ubnt/header_login")`、`>ArgonTheme `→`>WDS/AP（仿UBNT） `。
3. 断言：重写文件数 ≥3、`*.htm` 里零 `themes/argon/` 与 `/www/luci-static/argon/` 残留。
4. `menu-argon.js` 复制到 **`www/luci-static/resources/`**（全局 LuCI 资源路径，不是 `vs010-ubnt/` 下），断言非空。
5. 断言 `vs010-ubnt/css/dark.css` 非空（header.htm 会内联读它）。
6. CSS 仍是「Argon 原版 + UBNT 覆盖」单文件，零行首 `@import`（Argon 原版实测 0 条）。

### 🔴 YAML / heredoc 红线

`run: |` 里的 `python3 - <<'PYREWRITE'` **内容行必须与 run 主体同缩进**（本 workflow 为 8 空格）。YAML 解析 dedent 后它们才会顶格；否则结束标记带前导空格 → shell 不认 → 后续内容全被喂给 python → `IndentationError: unexpected indent`，`Assemble files` 直接失败。自检用 `yaml.safe_load` 断言 `any(l=='PYREWRITE' for l in run.splitlines())`。

### 自检

`verify.sh` r29.19 段必须：解析真实 workflow → 提取主题块 → 造 mock Argon v2.4.3 树（6 模板含全部硬编码 + `resources/menu-argon.js` + `css/cascade.css` + `css/dark.css`）→ 真跑 → 断言零残留 / JS / dark.css / 合并 CSS / 页脚品牌。只 grep 字符串不算。

## 三十、无线链路卡与可插拔补丁（r29.20 起）

### 1. 三页同序的无线链路卡

1. `/bridge/`、`/ap/` 两页 h2 顺序固定：`系统仪表盘 · GAUGE → 无线链路 · RF LINK → 常用设置控制台 · SETUP → 网络与本机 · NETWORK`；`/ubnt/` 用同位置的 `无线链路 / RF Link` secTitle。**不许只给一页加**。
2. 唯一渲染源 = `www/vs010-linkcard.js` 的 `window.vs010LinkCard(j)`，三页各自调用一次，且必须在**内联脚本之前**加载（否则首屏 10 秒空白）。
3. 数据只取现有 CGI 的 `j.rf` / `j.stations` / `j.wds`，**零新增请求、零写入端点、公开只读**；未登录可看状态，改配置仍需 LuCI 会话。
4. WDS 模式必显：信号值（dBm + 质量%）、估算距离、TX/RX 无线速率；缺数据时显示 `—`，**绝不写死假值**。
5. 🔴 距离是 `RSSI + 路径损耗模型` 的**估算**，卡片里必须原样展示 `rf.dist_note` 并写「估算 · 非实测」；AP 模式无 WDS 回程，距离显示 `—` 并说明，不编造。
6. 状态栏、指标块、pill、按钮全部 `border-radius:999px`（椭圆），与 r29 全椭圆口径一致。
7. 自检：`node --check` 三页内联 JS + 共享 JS；`tools/check-linkcard.js` 真跑 DOM mock 三场景（WDS / AP / 未关联），有 puppeteer 时再跑 chromium 三页渲染（无则跳过并打印 note，**CI 不得因此 FAIL**）。

### 2. Argon 只取素材，包永不编

- 两份 `.config` 必须保持 `# CONFIG_PACKAGE_luci-theme-argon is not set`，自检有防回归断言。
- `Fetch UBNT theme assets` step 把 v2.4.3 clone 到 `/tmp/argon243`，只复制 Lua 模板/CSS/JS 并改名重写为 `vs010-ubnt`；**不进 feeds、不编 ipk、不执行 `30_luci-theme-argon` uci-defaults**。「拉取素材」≠「编译 Argon 主题」。

### 3. NAND / 板级补丁机制

- `sourcebuild/patches/` 只放 `.patch` / `.diff`；当前**只有 README，无任何补丁**（如实状态，非 BUG）。
- workflow `Apply user patches (NAND / board fixes)` 在 `DIY part 1` 之后、feeds 之前：`git apply --check` → `git apply` → 日志 `[patch] ✅`；不匹配 `::error::` 停下。无补丁打印 `[patch] ℹ ... 暂无补丁，跳过`。
- 🔴 补丁必须针对本源码树（Linux 5.4 / ipq50xx / openwrt-21.02）。NAND/MTD/U-Boot 分区补丁改错会不认闪存、只能编程器救；**不凭猜测编造补丁内容**，需用户提供并核对版本。
- 补丁只作用于编译期 `openwrt/` 源码树，不进 `files.manifest`、不写运行期配置、不碰 `3000Q-VS010-固件/` 实机备份。


---

## 第二十六节　r29.23：dnsmasq 与 dnsmasq-full 必须互斥

- **事实**：OpenWrt 21.02 `include/target.mk:45-54` 的 `DEFAULT_PACKAGES.router` 第一行就是 `dnsmasq`。`.config` 里写 `# CONFIG_PACKAGE_dnsmasq is not set` **挡不住** `make defconfig` 从默认包集合拉回。
- **硬规则**：`strip-protocols.sh` 的 MUST 与 `check-no-protocols.py` 的 MUST_OFF **必须含 `dnsmasq`**；`KEEP` **必须含 `dnsmasq-full`**（AP 可选 DHCP 服务端，默认 `ignore=1` + init disable）。两者是精确 token，互不误伤。
- **失败形态**：两包同时 `=y` → `package/install` 阶段 opkg `check_data_file_clashes` → `Error 255`，编译 40~60 分钟才炸，Annotations 里只有 make 递归报错。
- **诊断硬规则**：`compile-error-annotation.py` 与 workflow 失败摘要 grep **必须**含 `Collected errors` / `check_data_file_clashes` / `opkg_install_cmd` / `Cannot install package` / `already provided by`；并单出 `[compile opkg 冲突]` annotation。
- **验收**：`verify.sh` 用官方 `DEFAULT_PACKAGES.router` 原文造树，真跑 `strip → --repair → 复核`，并验双包负例与官方冲突原文诊断。

## 二十六、编译期依赖必须闭合，禁止 defconfig 后硬写 .config（r29.24）

- `make defconfig` 是 OpenWrt 唯一权威的依赖/架构解析入口；任何脚本**不得**在其之后把 `CONFIG_PACKAGE_*=y` 硬写回 `.config` 并跳过再次 defconfig。硬写会让 `.config` 与 `tmp/.packagedeps`、`staging_dir` 的 opkg 架构/依赖索引不一致，最终在 `package/install` 阶段报 `incompatible with the architectures configured` / `Error 255`。
- KEEP（加速全链路 / LuCI 后台 / 管理通道）的**编译期依赖**必须在 defconfig 之前由 `ensure-deps.sh` 补齐；`firewall` / `ip6tables` / `kmod-nf-conntrack6` 等属内核与库层依赖，编入但运行期由 `kill_ipv6()` + `kill_firewall()` + sysctl 全禁用，不等于启用 IPv6/防火墙服务。
- `CONFIG_TARGET_ARCH_PACKAGES` 由 defconfig 从源码树统一计算，不在 `.config` 里手写，避免 `CPU_TYPE` 的 `+` 与包架构的 `_` 不一致。
- `--repair` 只关闭被拉回的 MUST_OFF 协议；KEEP 缺失只打印 notice，最终由无参数复核判定，缺一即 `::error::` 拒绝出包。
- 🔴 **`--repair` 之后绝不能再跑 `make defconfig`（r29.25）**：defconfig 会按源码树 `DEFAULT_PACKAGES` / `Config.in` 的 select 规则，把 repair 刚关掉的 `luci-proto-ppp` / `luci-proto-ipv6` / `rpcd-mod-rrdns` / `kmod-pptp` / `ppp-mod-pppoe` 写回 `=y`，让复核必然失败（run 46229602551，2m7s 停编）。依赖闭合靠 `ensure-deps.sh` 在 **defconfig 之前**完成，不需要、也不允许在 repair 之后再 defconfig。workflow 中 `make defconfig` 必须恰好出现 1 次，自检硬断言。

## 三十一、禁止选用带协议依赖的元包；编译前必须做依赖闭合预检（r29.26）

- 🔴 **不要编 `luci` 元包**。上游 `openwrt/luci @ openwrt-21.02` 的 `collections/luci/Makefile:14-17` 把它定义成「含 PPP 支持 + Bootstrap 主题」的全家桶，`LUCI_DEPENDS` 硬拉 `luci-proto-ppp` / `luci-proto-ipv6` / `rpcd-mod-rrdns` / `luci-theme-bootstrap` / `luci-app-firewall`。固件要「编译期删净 PPP/IPv6 协议」就必须只编模块：`luci-base`、`luci-mod-{admin-full,network,status,system}`、`luci-lib-*`、`luci-app-{opkg,ttyd,turboacc}`、`uhttpd`、`uhttpd-mod-ubus`、`rpcd-mod-luci`，后台功能完整且依赖链干净。同理不编 `default-settings*`（一键全家桶 + 首启覆盖配置，与精简/自定义 IP/密码归用户冲突）。
- `CONFIG_DEFAULT_<n>=y` 是 defconfig 的派生标记，不是包选中状态。种子 `.config` 里若留着 `MUST_OFF` 包的 `CONFIG_DEFAULT_*=y`，复核会误判、defconfig 也会把包拉回；必须一并设 `is not set`。`check-no-protocols.py` 的 `on()` 只判 `CONFIG_PACKAGE_<n>=y`。
- **`make defconfig` 之后、`make download` 之前必须跑 `tools/check-package-deps.py`**：读 `.config` + `tmp/.packageinfo`，把「已选包的无条件 `+dep` 未编入」提前几秒报成 `::error::`。任何依赖断裂 100% 会在 1 小时后的 `package/install` 变成 `Error 255`，早停比事后翻日志便宜得多。只判定无条件 `+name`；`+@VAR` / `+COND:name` / 虚拟包跳过，避免误报。
- **编译成功 ≠ 发布成功**：产物改名/上传步骤必须先校验 glob 有匹配（🔴 r29.28 起用 **POSIX `for` + 计数**，不用 `shopt`/数组 —— 非 bash shell 下 `shopt: not found` 会以 rc=127 把成功判失败），空目录里 `sha256sum out/*` 会把成功的 job 判成失败。找不到产物时打印目录清单再 `::error::`；`sha256sum` 只针对 `*.ubi`。

## 三十二、WDS 主/客开关的「自动档 / 自定义档」必须分开（r29.27）

- **出厂默认永远是自动档**：拨「② WDS 主 / 客户端」→ 主 `172.10.10.241`、客 `172.10.10.242`，并自动 `converge` 关联对端、关本机 DHCP。用户不需要、也不应该手动改 IP。
- 🔴 **禁止把「当前自动 IP」预填进表单 value 后整表提交**。那会让任何一次保存（哪怕只改 SSID）都把 `mgmt_ip=.241` 写进 `user.cfg`，被 r29.18 的自定义守护误判成用户手动设过，从此自动档永久失效。输入框留空 + placeholder 显示当前值；`autoMgmt()` 把 `.241`/`.242` 归一成空。
- 判定「用户自定义」的唯一标准：`user.cfg` 的 `mgmt_ip` **不等于空、`.241`、`.242`**。三处读取点（`vs010-role custom_ip()` / `vs010-mode apply()` 的 `CI` / `vs010-apply-config` 的 `MI`）必须口径一致。
- `mgmt_ip` 是唯一允许「显式清空」的字段：空值不回读旧值，写空即恢复自动档；其余字段空值仍保持原值。
- 禁止再用 `/etc/vs010/ipaddr` 的旧状态反覆盖角色推导出的 IP —— 主→客后清 stamp 重跑 `apply()` 会把 `.241` 写回来。
- AP 模式恒 `.241`，主/客开关在 AP 模式下不得改管理地址。
- 自定义档（用户真填了别的地址）下，重启 / 切 AP↔WDS / 切主客 / 重跑首启配置**都不得改回**，延续 r29.18「改了就保存」。

## 三十三、编译前护栏本身也必须可靠（r29.28）

- `python3 … | tee …` 这类 pipeline **必须配 `set -o pipefail`**：`set -e` 只看最后一个命令的退出码，解析脚本挂了 tee 仍是 0，实证护栏形同虚设。
- 任何「不影响编译结果」的环境命令（`timedatectl set-timezone` 之类）都要 `|| 兜底`，不许让 runner 环境差异在第一个 step 就把 job 判红。
- 外部素材拉取（`git clone` Argon 之类）失败时要给 `::error::` 明确原因再 `exit 1`，别让 `set -e` 留下一句看不懂的 git 报错。
- 编译前依赖预检读 `tmp/.packageinfo` 时，**不许按空行分块**（Description 含空行会拆断元数据 → 漏报 Depends），要按 `^Source-Makefile:` / `^Package:` 起始行切；`CONFIG_PACKAGE_<n>=m` 与 `=y` 一样算「已编入」。
- 发布块只用 POSIX shell 语法；CI 默认 bash 不等于可以依赖 bash 特性。

## 三十四、裁包前必须先查 feed 里的 DEPENDS（r29.29）

- 关一个「元包 / 协议页 / 冗余包」之前，先在**真实 feed 源码**（不是 `.config`）里查谁 `DEPENDS:=+<它>`。例：`luci` 元包关了，但 `luci-lib-fs` 写死 `DEPENDS:=+luci`，留着 `=y` 就会让 defconfig 把元包拉回、repair 再关掉 → 依赖断裂。
- 内核模块（如 `kmod-pptp`）与用户态拨号协议（如 `ppp` / `ppp-mod-pppoe`）要分开：QSDK 的 conntrack / NSS 依赖常常挂在内核模块上，全关会断加速链；放行内核模块**不等于启用拨号**。
- 编译前依赖预检只把「**真漏编**」当硬错误；对我们主动裁掉、且已处理好依赖方的包，降为 notice，避免护栏自己在 2 分钟内把 job 判红。

## 三十五、关键包状态必须在编译期钉死，不能只靠仓库 .config（r29.30）

- 网页上传大文件（两份 282KB `.config`）可能静默失败；`327 个文件里只有 2 个没覆盖` 这种部分成功最坑，脚本与配置口径不一致会在 47 秒内把 job 判红。
- 因此凡「被依赖预检 / 复核硬校验」的符号，都要在 **`make defconfig` 之前**由脚本（`ensure-deps.sh` 的 `PIN_ON` / `PIN_OFF`）无条件写死，并清掉 `CONFIG_DEFAULT_*` 回流点。钉死逻辑必须**硬编码在脚本里**，不读仓库 `.config` 的内容 —— 这才叫自愈。
- 🔴 绝不能挪到 `defconfig` 之后硬写（r29.24 的 `tmp/.packagedeps` 元数据不一致教训）。
- 内核模块（如 `kmod-pptp`）编入 ≠ 启用服务；用户态拨号协议仍全部 `is not set`。

## 三十六、重复素材进 vendor，日志只留一个入口（r29.31）

- 每次编译都要重复拉的**小体积外部素材**（主题模板 / 静态资源 / 补丁 / seed）必须固化进 `sourcebuild/vendor/`，带 `MANIFEST.json` 的 sha256；CI 优先读仓库副本，保留上游 clone 作为回退。改素材来源时**不得改装配逻辑**，并用「vendor 树 vs 上游真实树逐字节一致」验证产物不变。
- 大体积源码树、签名直链二进制、滚动 feeds 包不进仓库：如实写进 `vendor/README.md` 的不 vendor 清单，说明替代方案（clone / `make download` 兜底 / Actions cache）。
- 修复与核验日志**只写一个** `VS010-5.4-修复日志.md`，每轮追加一节；历史原文进 `docs/archive/`，不新建根目录 md。自检硬断言「顶层散落报告 ≤ 1」，防再次膨胀。
- `CHANGELOG.md` 管修复条目、`STANDARDS.md` 管规范、汇总日志管「失败现场 + 根因链 + 验证证据」，三者不互相复制。

## 三十七、单下载页与两种用途包（r29.31）

- 一个 `device=all` 的 run **只产生一个 Release**：`build` 只上传 artifact，由 `publish` job 合并两机型产物、重算覆盖全部文件的 `sha256sums.txt`、硬校验两机型齐备后统一发布；`cleanup` 依赖 `publish`。Release 说明只写一份通用配置 + 机型↔文件对照表，不按机型复制两遍。
- 每机型提供两种用途的文件：`nand-factory.ubi`（U-Boot web / 救砖）与 `sysupgrade.ubi`（系统内升级）。源码树自带原生 sysupgrade 时自动收原生包；只定义 `IMAGES := nand-factory.ubi` 时，复制同一份 UBI 卷镜像另命名，**必须在 Release 里写明逐字节相同、仅用途与命令不同**，禁止伪装成两种固件。
- 发布块 `sha256sum` 必须逐文件循环，不得用无匹配会炸的 glob；空产物硬校验仍在。

## 三十八、刷机后 bootloop 的取证纪律（r29.31）

- 编译期失败与刷机后反复重启是**两类问题**：前者改编译链，后者必须先看完整串口尾部，不许拿编译链改动去"碰运气"。
- 判读顺序：上传/写 flash/read back → U-Boot 二次 attach UBI → FIT kernel+fdt 校验 → 内核启动 → **0.78s 之后的 `UBI error` / `VFS:` / `Kernel panic` / `watchdog` / `reset`**，最后一段才是根因。
- `Kernel command line` 里 `ubi.mtd=rootfs` 与 `root=` 各出现两次是 QSDK 原厂好固件的实机 cmdline（DTS `bootargs` + `bootargs-append` 各一份），**禁止去重**；`verify.sh` / `preflight-vs010.sh` 按实机字符串硬断言。
- 内核报 `nand: Unknown <芯片>` 时只记录为线索，不据此直接打 NAND/ECC 补丁 —— 补丁改错会开机不认闪存、只能编程器救。先要完整日志，再出针对性补丁。

## 三十九、刷机后 bootloop：先看完整串口尾部，别改编译链（r29.32）

- 编译成功 ≠ 刷机可用；反复重启是**板级/驱动**问题，禁止拿编译链改动碰运气。判读顺序固定：UBI attach → `VFS: Mounted root` → UBIFS overlay → `procd: - init -` → 驱动崩溃 → panic → 重启。前四段全绿就**排除 NAND/ECC/分区/rootfs**。
- `ubi: mtdXX is already attached` 之后的 `UBI error: cannot attach` 是重复 attach 的无害报错；`mtdsplit: no squashfs found` 是 UBI 卷的正常提示。两者都不是故障。
- Q6 WLAN 固件 `phyrf_bdf.c` 的 `axis_value == ANTENNACHAIN_AXIS_Z` 断言失败 = BDF 天线链段解析失败；后续 `ath11k_core_ssr_notifier_cb` 的 `BUG()` 会把整机带成 `Kernel panic`。**编译用 BDF 必须可双源切换**（通用档 / 本机 ART 档），容器头 `qmi-board-id` 不得随 body 改动，本机校准数据永不删除。
- 🔴 **区分重启来源**：`init: - watchdog -` / `procd: - watchdog -` 是 procd 正常初始化；`Rebooting in 3 seconds..` 紧跟 `Kernel panic` = 内核 `panic_timeout`，不是用户态 `bridge-watchdog`（后者出厂 disable、`vs010-tick` 默认 `enabled=0`）。`bridge-watchdog` 的复位日志固定带 `连续不通 … 执行 reboot`，没有这行就不是它。
- S18 必须设 `kernel.panic=0`（在无线驱动加载/崩溃之前），保证任何内核异常**停在串口现场**而不是 3 秒循环；修好根因后该设置永不触发。**r29.39 用户决定「机器狗不要了」→ 永久停用**：S18 调 `ubus call system watchdog '{"stop":true}'` 停掉 procd 内建硬件 WDT（失败兜底把超时拉到 65535s），用户态 `vs010-watchdog`/`bridge-watchdog` 全部 disable；`kernel.panic=0` + DTS `panic=0` 保留。代价如实写：真硬挂不再自恢复，需手动断电，但不再循环重启。r29.38 的「只延到 300s、不得永久停用」已废弃。
- 备份目录 `3000Q-VS010-固件/` 是只读资产：自检不得读其内容、不得用其 sha 做硬断言；只做路径存在性 NOTE，缺失不阻断编译。

## 四十、vendor 展示资源不得阻断 CI（r29.33）

- 编译素材 vendor 化后，MANIFEST 记录的是**整树**，但其中 README 展示图（如 `Screenshots/*.jpg`）与编译/装配无关。自检**不得**用「实际文件数 == 清单数」做硬断言 —— GitHub 网页上传常过滤 jpg，会让 `Initialization environment` 在几十秒内把 job 判红，连源码 clone 都到不了（run 46274588444）。
- 正确做法：把清单分成**必需素材**（逐项 sha256 校验 + 关键项存在性硬断言）与**可选展示资源**（在就必须正确、不在只打印提示）；清单外文件仍拒绝。
- 修这类问题优先改自检口径，**不要求用户补传二进制**、不动 workflow；并保留向后兼容（图片齐全时同样 PASS）。
- 自检里凡是要临时删/改工作区文件做真跑的场景，必须用 `try/finally` 恢复现场，且只备份**实际存在**的文件（线上可能本来就没有）。

## 四十一、vendor 文本素材必须按「换行无关」校验（r29.34）

- Git / GitHub 网页上传会把 **CRLF 归一成 LF**。任何按文件字节算的 `size + sha256` 清单，若生成时源文件含 CRLF，提交后必然漂移（run 46277368505：`argon.svg` 2313→2276 B、`dark.less` 27310→26102 B，内容其实一字未变）。
- 自检对**文本类**素材必须做**三候选**校验：原始字节 / `CRLF→LF` / `LF→CRLF` 反推，任一命中即通过；对二进制素材原始字节命中即可。真内容被改三种都不命中，护栏不放松。
- 清单生成侧统一先把 CRLF 归一成 LF 再记账，并显式标注归一规则；**交付态与线上提交态保持同一换行**，不再依赖"上传是否原样保留"。
- 放宽/修校验口径时，必须**全量比对线上 tree 的每一个 blob**（不能只抽查几个关键文件）—— #13 只修了文件数、没全量比 sha，才把 #14 的雷留到下一轮。
- 修这类问题优先让**自检单文件可自愈**（最小覆盖 1 个脚本即 PASS），不要求用户补传二进制素材、不动 workflow。

## 四十二、外部源码包必须编译前预取 + 多源回退（r29.35）

- 任何 `PROTO:=git` / 单一 CDN 的下载项（尤其 `MIRROR_HASH:=skip` 的），**不能只在 `make download` 或 `Compile` 阶段才拉取**。源站一次 503/404 就会让 1 小时编译整轮判红（run 46321965541：两个 job 前 15 步全绿、#16 同时挂在 `dl/ath-kernel-2021-02-22-b157d227.tar.xz`）。
- 编译前预取三级：**本地已有且格式可解 → 多镜像下载 → git 回退生成**。`MIRROR_HASH:=skip` 时不强求字节级一致，但必须 `xz -t` + `tar -tJf` 校验内容可解，且 `git archive` 的 `--prefix` 必须与上游 `SUBDIR` 一致。
- 预取**全部失败只 warning、不阻断 CI**：不把"外部服务临时不可用"升级成"仓库代码错误"，源站恢复后 `make` 自己的下载会直接成功。
- 首轮 `make` 失败后，在 `-j1` 重试之前**再预取一次**，避免第二次重试仍撞同一 503 白跑。
- 护栏：workflow 预取调用恰好 2 处（下载前 + 编译重试前）、脚本 `sh -n`、镜像清单与 git 回退齐全、删调用负例必须被自检拦住；**单次 defconfig / 零外网素材 / 失败摘要 grep 关键词**等旧红线不得因加预取而破坏。

## 四十三、外部源码包「一次成功后自固化」（r29.35.1）

- 多源预取解决的是「源站临时挂」的**概率**问题；要根治「每次都依赖外网」，必须在**任意一次成功**后把产物存到 GitHub 侧，后续 run 优先取回。
- `actions/cache@v4` 的 `path` 用 runner 实际绝对路径（`/workdir/openwrt/dl/<file>`），`key` 固定且带版本后缀；restore step 必须排在 `Download package` 之前、`Clone source code` 之后（路径此时才存在）。cache 只在 job 成功时保存，第一次仍需源站配合 —— 这点必须如实告知用户，不能承诺「立刻 100%」。
- 同时提供**仓库内固化槽位** `sourcebuild/vendor/dl/`：prefetch 的第 0 级优先从仓库复制，优先于任何联网分支。用户把 tarball 放进去即 100% 零外网。
- `MIRROR_HASH:=skip` 的包不强求字节级一致，但必须 `xz -t` + `tar -tJf` 校验、且 `git archive --prefix` 与上游 `SUBDIR` 一致。
- 护栏：cache path/key/顺序、槽位优先级、槽位 README 生成命令、删 cache 负例，全部进自检真跑。

## 四十三、反复要用的外部源码包必须留「仓库内离线槽」（r29.36）

- 凡是 `MIRROR_HASH:=skip` + 单一源站的编译期下载项，除了多源预取（四十二），还必须在仓库里留一个**可选 vendor 槽**：CI ⓪ 级优先读，命中即零外网。
- **槽必须允许为空**：空槽 = 正常路径，自检不得要求槽里存在任何二进制文件。r29.31 把 2 张展示图计入必需清单，导致网页上传漏 2 张就连挂两次自检（#13/#14），此坑不得重演。
- 槽内文件通不过 `xz -t` + `tar -tJf` 时只 warning 跳过，不污染 `dl/`；文件名不做假设，原样复制，由 make 按 `PKG_SOURCE` 自行取用。
- README 必须写清：为什么固件里提取不出源码包（源码包只在 `dl/`）、推荐放哪个最终产物、在联网机器上如何生成/获取、以及「不放也行」的兜底口径。

## 四十四、外部源码包成功后必须跨 run 自固化（r29.35.1）

- 托管 runner 每次全新 VM，`dl/` 默认不跨 run。**用 `actions/cache@v4` 把「单一源站且 MIRROR_HASH:=skip」的关键 tarball 按精确 path + 固定 key 缓存**：job 成功即写入，后续 run 在 `make download` 之前 restore，prefetch 见到 `dl/` 已有合法包直接放行。
- cache key 必须含 commit/版本标识（如 `ath-kernel-b157d227-qsdk-5.4-v1`），避免 QSDK 版本变了还命中旧包。
- 必须同时给「仓库内 vendor 槽」留路：cache 可能因 7 天未用被清理、或用户换账号/换仓库，只有放进仓库才是永久离线。
- 自检断言：cache step 存在、path/key 精确、restore 在 `Download package` 之前；删掉 `actions/cache@v4` 负例必须被拦。



## 四十二、机器狗在插件与界面的统一口径（r29.40）

用户决定「机器狗不要了」后，**不只是 S18 停 procd WDT，所有涉及机器狗的插件、界面、后台必须一并改**，否则界面还挂着「启用机器狗」按钮、状态页还在算「距重启」，会把用户误导回老路：

- **插件**：`usr/sbin/bridge-watchdog` 不得含任何 `reboot` 命令、不得判链路通断、不得计数；`on` 必须拒绝并强制 `enabled=0`；`status` 必须显示「已永久停用」。`vs010-tick` 不得再分频 `wdog_once`，`vs010-wds-pair` 不得再 `set-peer` 联动。
- **数据层**：三个 CGI 恒返回 `permanent_off=1 / enabled=0`，不得再读 `wdsdog.main.*` 推算倒计时。
- **界面**：`/bridge/` `/ap/` 与 demo 页不得出现「启用/停用/演练机器狗」按钮或「停用，不会循环重启」旧文案；卡片统一为「守护状态 · 已永久停用」，注明「真硬挂需手动断电」。LuCI 控制台不列机器狗段。
- **r29.59 已推翻以上「保留兼容」口径**：用户决定「机器狗都没有了，界面上就不要显示了，涉及到机器狗的都删除」。四个枚举、两个文件、所有界面卡片/提示/字段、所有 disable 调用**全部删除**；manifest 62→60。历史章节仅作沿革记录，不是现行口径。
- **唯一保留**：`vs010-luci-fix` 里 `ubus call system watchdog '{"stop":true}'` 停的是 **procd 内建硬件 WDT**（防内核 panic 后 30~60s 复位），与用户态守护插件无关，不得删。
- **禁止**：把 `wdsdog.main.enabled` 重新写成 1、恢复 tick 分频、在界面加回任何机器狗开关。


## 第四十二节 · r29.41 界面开关与按钮基线（强制）

1. **`vs010-setup.js` 的分段开关轨道 `.tr` 必须是 `display:flex`**。曾因它是 `<span>` 且未设 display，计算样式 `inline` → 宽高与渐变全部失效，Chromium 实测 `0×0`，用户看到「没颜色、没切换框」。自检有静态断言 + 负例（改回 `inline` 必 FAIL），禁止回退。
2. **左右文案进轨道**：`sw()` 渲染 `.trSide.trL / .trSide.trR` 两半 + `.th` 白滑块；`:checked` 时 `translateX(100%)`，选中侧深蓝字、未选侧白字。保留 `sw('mode'` / `sw('role'` 调用与 `WDS 主 WDS-Z .241` / `WDS 客 WDS-K .242` 文案，自检有硬引用。
3. **按钮四态齐备**：`normal / hover / active / focus-visible / disabled`；`ghost`、`warnb`、`sm`、`#f_save` 各有独立配色。页面自身 CSS 只能用 `!important` 压圆角，**不得**把 `.vsf` 内提示条染成深色——白卡内 `.hint/.msg/.lock/.warn` 由 `vs010-setup.js` 的 `.vsf div.*{…!important}` 统一压回浅色。
4. **无线射频自检条只读**：只消费 `/cgi-bin/vs010` 的 `radios/bdf/model/kernel/ssid`，不新增请求、不写配置、未登录可看。必须解释 WDS 桥接模式无普通 SSID，以及 phy=0 时查 `board-2.bin / qmi-board-id / Q6`、跨机型刷机 BDF/ART 不匹配。
5. **四态演示页同步**：`demo/make_demo.py` 把 `vs010-setup.js` 内嵌进 4 个 demo 页；改前端后必须重跑，自检逐个断言 `.vsf .tr{display:flex` 与 `r29.41` 标记。
6. **【r29.44 勘误 · 原结论被实机推翻】跨机型刷机是有效判据**：原写「RAX3000Q 固件刷 VS010 只是能进界面、无线起不来」。用户 010 刷 `ByteArray0/Actions-OpenWrt-RAX3000Q` 固件后 `iw dev` 实证 **phy#0 wlan0 + phy#1 wlan1 两个 AP 全 up**（2.4G ch1 HE20 25 dBm / 5G ch40 80MHz 24 dBm），`wifi status radio0.up=true`；dmesg 中 Q6 固件与本编译线**逐字相同**。故同栈同固件下 cmcc BDF 在 VS010 硬件上**无线完全可用**，原「不得以能开机为由替换」的禁令解除，改为：**r29.44 起编译用 BDF 整份对齐该实机验证档**（取证见 `reference/trial/BDF-同栈实机验证.json`）。跨机型的代价仅是功率/校准按 3000Q 板子，须如实告知，不得宣传为「本机专属校准」。


7. **wifi reload 必须过守卫（r29.41 红线）**：任何"保存 / 切模式 / 切角色"链路都**不得**直接 `/sbin/wifi reload`。必须先 `sh /usr/sbin/vs010-wifi-safe-reload.sh <tag>`；守卫在 `phy=0`、`dmesg` 有 `phyrf_bdf` / `fatal error`、`remoteproc` 非 running 时只写 UCI 并跳过 reload。理由：跨机型 BDF 不匹配时 reload 会让 Q6 重新解析 BDF 触发 `phyrf_bdf.c:6245` 断言 → `Kernel panic` → 循环重启。自检负例：把守卫换回裸 reload 必须 FAIL。
8. **低内存档只准运行期调优**：`vm.swappiness` / `vfs_cache_pressure` / 页面刷新间隔 / CGI 重查询短缓存 / tick 分频。**禁止** `swapoff /dev/zram0`（可能 OOM）、`drop_caches`（瞬时卡顿）、`rmmod`（编译链依赖）、改 `.config` 或内核 cmdline。zram ≈91 MB 是换出时才吃压缩内存，不是常驻占用。
9. **BDF 换档必须有实机判据（r29.44 已满足）**：好固件（QSDK12.2 闭源栈）的裸 `bdwlan.b10/b60` 与编译线（ath11k）的 `board-2.bin` 容器**格式与加载栈不同**，`reference/vs010-oem/` 与 whmzsu 通用档两档实机都触发过 Q6 断言。r29.44 的判据是**同 Q6 固件 + `iw dev` 双 radio up**，已闭环，不再需要继续导 BDF 或做结构字节试验；拿到同栈 `board-2.bin` 后只改 `sourcebuild/package/ipq-wifi/` 两个容器并附 `phyrf_bdf.c` 之后的完整串口证据。


## 第四十三节 · r29.42 密码显示基线（强制）

1. **五个密码字段必须掩码**：`ap_key` / `ap2_key` / `ap5_key` / `wds_key` / `peer_key` 统一走 `f()` 的 `PW` 分支渲染 `type="password"`；新增任何密码字段必须加进 `PW` 映射。自检负例：把 `type="password"` 改回 `"text"` 必须 FAIL。
2. **眼睛只切 `input.type`，绝不碰 `value`**：`save()` 用 `document.getElementById('f_'+k).value` 读取，显示态变化不得影响提交值；自检断言 `fd.append(k,e?e.value:` 与切换逻辑同时存在。眼睛需带 `title` / `aria-label` / `aria-pressed` 与 `:focus-visible`。
3. **未登录零回显**：`v()` 在 `!AUTH` 时密码返回空字符串并给 placeholder；`D` 里的默认密码不得出现在只读页面。登录态恢复由 `boot()` 重新拉 `/state` 完成。
4. **含密 JSON 禁缓存**：`vs010_setup.lua` 的 `json()` 统一出口必须发 `Cache-Control: no-store, no-cache, must-revalidate, private`（`pcall` 兜版本差异），`/state` 含明文密码，禁止任何中间层缓存。
5. **隐私边界必须如实告知用户**：这是防肩窥/截图/录屏的**显示层**，不是加密。值仍在 DOM/JS 内存（F12 可见）、已登录 `/state` 仍回明文（受 LuCI sysauth 保护）、`user.cfg`(600) 明文落盘、未启用 HTTPS 时同网段可抓包。**禁止**把它宣传成「密码已加密」。若要服务端不回传，须同时实现「保存时留空 = 不改密码」语义，否则会把掩码串写回配置 —— 属独立改动，不得顺手夹带。

## 第四十五节 · r29.44 VS010 BDF 同栈实机验证档（强制）

1. **默认编译用 BDF 必须是同栈实机档**：`package/ipq-wifi/board-cucc_vs010.ipq5018` 必须**整份逐字节等于** `reference/upstream/kkstone/board-cmcc_rax3000q.ipq5018`；`.qcn6122` 同理。84 B 头两机型本就相同，`qmi-board-id=36/96` 与 VS010 DTS `board_id 0x24/0x60` 匹配，不得改头、不得改 DTS。
2. **实机判据入日志**：`VS010-5.4-修复日志.md` r29.44 节必须保留 `iw dev` 双 phy、`wifi status`、`fw_version 0x270206d0`、`WLAN.HK.2.7.0.1-01744`、`2022-08-04 13:28`、`board_id 0x24/0x60` 原文。禁止把该档宣传成「试验」——它已实机验证。
3. **三档回退必须可用**：`make-vs010-bdf.py` 默认实机档；`--generic`（r29.32 通用）、`--oem`（原厂裸档）、`--art <ART.bin>`（本机校准）三条都要真跑通过，且不得要求改 workflow 或重传 `.config`。
4. **代价如实告知**：功率表/板级校准是 RAX3000Q 板子的，不再是每台专属 ART；MAC 需实机核对。实机 txpower 25/24 dBm、双 radio up 证明可用，但**禁止**宣称「本机 100% 校准保留」。
5. **编译链零改动**：本轮只改 2 个 BDF 容器 + 生成脚本 + 自检 + 取证/文档。`.config` / DTS / `bootargs-append` / 内核符号 / Q6 固件 / workflow / 发布层 / 主题 / vendor 离线槽一律不动。
6. **判负后的路径**：若刷后仍 `phyrf_bdf.c:6245`，先核对固件里的 `board-2.bin` sha 是否等于 `d5e813cd…` / `b6cbcddc…`（防上传漏传）；sha 对而仍崩，再回到 Q6 固件/加载栈排查，不得继续盲换 BDF。

## 第四十六节 · r29.45 跨内核参考资产（强制）

1. **所有改动本来就在仓库**：`sourcebuild/files|tools|target|reference|vendor/` + workflow + `CHANGELOG.md` / `STANDARDS.md` / `VS010-5.4-修复日志.md`（唯一日志入口）+ `docs/archive/`。不为 6.12 复制一份全量副本 —— 复制会漂移，只搬锚点、按目标树重新落位。
2. **移植必须以三栏映射为准**：`docs/porting/VS010-5.4-内核无关资产与6.12移植清单.md` 的 🟢 直接搬 / 🟡 改几行搬 / 🔴 不能搬。`verify.sh` 硬断言 5.4 专有符号（`qca-nss` / `slim-kernel` / `bootargs-append` / `5.4.164` / `CONFIG_IPV6=y` / `strip-protocols` / `backports-20210222`）**不得出现在「直接搬」栏**。
3. **6.12 线三条硬红线**：① 本机 256 MiB，主线 ath11k 双 radio 默认占 ~85 MiB 不可换出 DMA ring → **必须带 `CONFIG_ATH11K_SMALLBUFFERS`**（PR #21495，~85→~38 MiB），否则开机 OOM；② NSS 在 6.12 不是主线自带，要外挂 nss feed，与「加速不能少」红线冲突，必须如实告知用户取舍，禁止宣传成平替；③ target 是 `qualcommax/ipq50xx`、包管理是 `apk`、交换是 **DSA**，5.4 的 `swconfig` / `opkg` / `.ipk` 全部要改。
4. **禁止把 5.4 的 `.config` 复制到 6.12**：从目标树 `make menuconfig` 重新生成，只参考本规范里与内核无关的条款。
5. **干净度对照不得自作主张裁剪**：`docs/porting/VS010-5.4-干净度对照与可裁项.md` 的三档是**给用户的选项**，未选定前 `.config` / feeds / workflow 一字不动。r29.44 刚换 BDF，裁剪属于新变量，须等绿灯后单独一轮做。
6. **别把固件二进制塞仓库**：GitHub 单文件 100 MB 上限、全能包已 97 MB、编译链用不到、且按用户「备份包非必要不核验」也不该读。要放就放 4 个小文本取证（`free` / `ps` / `opkg list-installed` / `dmesg-mem`）或上游 `.config`+diy 脚本，放 `reference/upstream/bytearray0/`。
7. **文档落位**：跨内核/对照类文档一律放 `docs/porting/`，不得在根目录新建带「核验/报告/说明/日志」字样的 md（r29.31 防膨胀硬断言会拦）。

## 第四十七节 · r29.46 LED 行为与备份固件删除（强制）

1. **硬件边界不得宣传过头**：VS010 只有 `pwr`(GPIO31) / `mesh`(GPIO33) 两颗**单色 ACTIVE_LOW** GPIO LED，没有 RGB。禁止写「把灯改成绿色」「三色灯」这类描述；正确表述是「`pwr` 常亮 = 系统就绪绿灯（若该灯物理为绿）」。
2. **一颗灯覆盖 LAN+WIFI**：默认绑 `br-lan` 的 `rx/tx`；`wlan0`/`wlan1` 桥进 `br-lan`，故无需两颗灯分别绑。要只跟无线用 `VS010_LED_DEV=wlan1`。
3. **必须双模自适应**：先 `grep -qw netdev /sys/class/leds/mesh/trigger`；命中走**原生** netdev trigger（Linux 4.16+/5.4 ABI：`device_name` / `interval` / `link` / `tx` / `rx` 逐个写，**禁止写 `mode` 文件**，那是 2018 年前旧 API）；未命中走单 sh 守护兜底（200ms、内建 `read`、零 fork、计数变化才翻转）。**禁止为此新增 `kmod-ledtrig-*` 到 `.config`**（那会动编译链，#7 栽过）。
4. **守护必须低占用且可收干净**：不得 fork 外部命令、不得写日志刷屏、不得 `reboot`；`stop()` 必须 kill + 清 pid + 灭流量灯，**但不灭 `pwr` 就绪灯**。
5. **LED 不得改 DTS**（r29.63 例外：仅改 `default-state` 让绿灯上电即亮 / 红灯灭，GPIO·label·trigger 一字不动；用户明确要求「开机改绿色」，已加自检护栏）：不改 `label`/GPIO/`linux,default-trigger`，不加 `LED_COLOR_ID_GREEN`（5.4 树无该 binding），不擅自恢复 `led_source@0`（QCA8337 硬件网口灯）—— 那属板级改动，须实机确认后单独一轮。
6. **唯一允许的编译链改动**：workflow `Assemble files` 的 rc.d 列表加 `99:vs010-led`；其余 `.config` / 内核 / BDF / 主题 / 发布层一律不动。
7. **备份固件已删除**：`3000Q-VS010-固件/` 里的 `*factory.bin` 由用户主动删除。自检**不得统计、不得读取、不得硬断言存在、不得在交付包里回灌**；全能包排除该目录。🔴 `reference/backup/VS010-flash-backup-*.tar.gz` 是 workflow `#5 Validate real-hardware backup evidence` 的硬依赖，**不在删除范围内**，缺了会在 CI 第 5 步 `exit 1`，必须提醒用户勿删。
8. **如实边界**：QSDK NSS 硬件加速下部分包不经过 Linux netdev 计数，流量灯可能闪得稀疏；RJ45 网口物理 LED 由 QCA8337 的 `led_source` 硬件控制，本线 DTS 未带该节点（串口 `led_source_num is 0`），本轮未恢复。

## 第四十八节 · r29.47 自检不得依赖可执行位（强制）

1. **线上文件全是 `100644`**：GitHub 网页上传/解压 zip 不会带 x 位，实测 `usr/sbin/` 18 个、`etc/init.d/` 9 个、`tools/verify.sh` 全是 `100644`。本地沙盒常被强制 777，**任何「真跑」自检都不得把 x 位当作成立条件**，否则本地 PASS、CI 判红（run #18 实证）。
2. **调用脚本一律 `sh <path>`**：运行期脚本里拉起守护/子进程用 `sh "$BIN"`，存在性判断用 `[ -f ]` 而非 `[ -x ]`。`workflow #13 Assemble files` 会 `chmod 755`，产物里仍可执行，两者不冲突。
3. **自检必须自带 644 兼容场景**：把被测脚本 `shutil.copyfile` 到 `tempfile.TemporaryDirectory()`、`os.chmod(0o644)`，断言「守护起 / pid 写 / 行为生效 / stop 收干净」；并加静态断言 `-f`/`sh` 在位、负例改回 `-x`/去掉 sh 被拦。
4. **常驻进程必须重定向输出**：`>/dev/null 2>&1 &`，否则继承调用方 stdout/stderr 管道会让父进程等 EOF 挂死（r29.46 已踩过一次）。
5. **失败定位顺序**：先拉 `actions/runs/<id>/jobs` 看 FAIL step 与耗时，再拉 `git/trees/<sha>?recursive=1` 逐 blob oid 比对线上与终态，排除漏传/内容漂移后，最后比对**权限位与运行环境差异**。禁止一上来就改编译链。
6. **本轮边界**：只改 `vs010-led-apply` 两行 + `verify.sh` 自检 + 文档；`.config` / DTS / 内核 / BDF / 主题 / 发布层 / workflow 一字未动，零新增编译失败风险。

## 第四十九节 · r29.48 固件时间基准与低占用口径（强制）

1. **固件时间不是文案，是 `SOURCE_DATE_EPOCH`**：OpenWrt 21.02 取锁死 commit（2024-09-18）的 commit time 作可复现构建基准，一次决定 squashfs 全文件 mtime、`/etc/os-release` `BUILD_ID`、开机 `sysfixtime` 的系统日期；内核 `UTS_VERSION` 另有固化的 2024-04-14。修「固件显示 2024」必须改基准，禁止只改 banner/界面字符串。
2. **编译期固定当天**：`BUILD_EPOCH=$(date -u +%s)` → `export SOURCE_DATE_EPOCH` + `KBUILD_BUILD_TIMESTAMP`（`TZ=Asia/Shanghai date '+%a %b %e %H:%M:%S %Z %Y'`）+ `KBUILD_BUILD_USER/HOST`；并覆盖 `openwrt/scripts/get_source_date_epoch.sh` 为回显当天 epoch（`toplevel.mk` 会重算覆盖环境变量，双保险）。
3. **不得改 make 命令行字面**：保持 `make -j$(nproc)` / `make -j1` / `make -j1 V=s` 原样，r29.28 `pipefail`、r29.35 预取重试、r29.39 统一批次戳断言都依赖它。时间注入只放在 `cd openwrt` 之后、第一次 make 之前。
4. **人类可读时间统一走 meta**：`BUILD_HUMAN: ${{ needs.meta.outputs.human }}`，禁止各 job 现算（r29.39 口径）。构建期追加到 `etc/banner`、写 `etc/vs010/build_date`；这两个文件直接写 `openwrt/files/`，**不必进 `files.manifest`**（manifest 只是注入清单）。
5. **如实声明可复现性取舍**：固定当天 epoch 会让每次编译产物二进制不同。用户明确要「编译当天时间」，此为有意为之，必须写进 CHANGELOG 与交付说明，不得隐瞒。
6. **低占用口径**：所有页面轮询统一 20s（bridge 可配置默认 20 / ap 20000 / **ubnt r29.48 起 20000**），后台标签 `document.hidden` 暂停；CGI fork 频率是 256 MiB 机器上最值得压的峰值来源。常驻守护只允许 1 个 `vs010-tick`，LED 优先 netdev 原生零守护。
7. **裁剪仍未执行**：r29.45 三档（档 1 裁 7 个 ttyd/turboacc 包 / 档 2 feeds 白名单 / 档 3 完全对齐 ByteArray0）**保持待选**。未得到用户明确档位前，`.config` 238 个 `=y` 包、feeds 全量、7 个可裁包一律不动；任何「顺手裁一下」都属新变量，#7 与 #18 都是这么栽的。
8. **本轮边界**：仅 workflow 3 处（env / Assemble / Compile）+ `www/ubnt/index.html` 1 行 + 自检与文档；`.config` / DTS / 内核 / BDF / 主题 / 发布层零改动。改完**必须重编**才能在固件里看到当天时间。

## 第五十节 · r29.49 管理 IP 必须本次生效 / switch 档位按实机 FDT（强制）

> ⚠️ **r29.50 更正**：本节**第 3 / 4 / 5 / 6 / 8 条**（「QSDK 不读 02_network」「必须用实机 OEM 位图」「默认 OEM」「补 phy-reset-gpio」「board.d 故意不动」）已被用户实证「010 刷 3000Q 固件有线能启动」**推翻**，以**第五十一节**为准。第 1 / 2 条（uci commit 后 reload、banner 跟实际 IP + uhttpd 兜底）与第 7 条（reset_gpio 噪音判定）**仍有效**。本节保留原文作为审计链。


1. **`uci commit` ≠ 运行时生效**：开机脚本（S99）改 `/etc/config/network` 后，netifd 早已按编译期默认起了 `br-lan`。必须再 `ubus call network reload`，否则 banner 写 `.241`、`ip a` 是 `192.168.1.1`，按 banner 访问必然连不上（run #21 串口实证）。reload 只重读配置、不重启服务、不 reprobe ath11k（不碰 BDF/Q6），带 stamp 只跑一次避免每次开机 flap 桥。
2. **banner 不得写死管理 IP**：WDS 主 `.241` / 客 `.242`，按 `network.lan.ipaddr` 实际值改写 overlay 里的 `/etc/banner`；`uhttpd` 只 `enable` 不等于已 `start`，开机脚本兜底拉一次。
3. **QSDK ESS 不读 uci switch 配置**：`ucidef_add_switch` / `swconfig` 在 QSDK 闭源 NSS 链路上找不到 switch（preinit 报 `Failed to connect to the switch`），端口 VLAN **完全由 DTS 的 `switch_cpu_bmp` / `switch_lan_bmp` / `switch_wan_bmp` 决定**。调网口只能改 DTS，改 `02_network` 无效。
4. **VS010 必须用实机 OEM 位图**：`cpu=0x40`（只 port6 SGMII）/ `lan=0x1e`（port1..4 全 LAN）/ `wan=0x00`（无 WAN）/ 8 对 `qca,ar8327-initvals` / 4 个 PHY 口。**禁止**再用 3000Q 的 `0x48 / 0x34 / 0x02`（把 port1 划 WAN、port3 划 CPU），串口已实证有线不通。
5. **默认档与回退档**：编译用 DTS 默认 OEM；`reference/variants/switch-default.dts.inc` 是 3000Q **回退档**（逐字节留档）；`apply-vs010-switch-oem.py --restore` 与 workflow `vs010_switch_oem=false` 都能一键回退。改私有寄存器有网口全灭风险，**刷前 TTL 在手边**。
6. **`phy-reset-gpio` 与 `reset-gpios` 并存**：QSDK 私有 `qca-mdio` 只认裸 GPIO 号属性 `phy-reset-gpio = <26>`，通用 binding 用 `reset-gpios = <&tlmm 26 GPIO_ACTIVE_LOW>`，两个都写。
7. **`reset_gpio` 保持原厂裸整数**：`reset_gpio = <26>` 被 OF 当 phandle 解析会报 `could not get #gpio-cells` / `-517`，但 `Chip version 0x1302` + `qca-ssdk module init succeeded` 证明 switch 初始化成功，属噪音。**禁止**擅自改成 phandle 形式（可能引入新风险），除非实机证明复位确实没做。
8. **如实边界**：本轮只改运行期脚本 1 个 + DTS 1 个 + 工具/留档/workflow/自检/文档；`board-vs010.inc` 的 02_network 标签**故意不动**（QSDK 不读，改了还会破坏既有断言）。沙盒没跑真实 `make`、没实机刷入；OEM 位图与 8 对 initvals 的实机效果须刷后验 `ip a` / 插线 ping。

## 第五十一节 · r29.50 以太网配置以「3000Q 固件已实证可用」为基准（强制）

1. **实证优先于推理**：用户确认「010 刷 3000Q 固件，有线能启动」。`cmcc_rax3000q` 与 `cucc_vs010` 是同一 workflow 的两个 matrix 设备，**共用** `sourcebuild/files/`、共用网络相关 `.config`、DTS 的 `ess-instance` 段逐字段相同。调以太网时先把两者逐字段 diff，**只改真正的差异项**，禁止凭「实机 FDT 反编译值更权威」去改闭源私有寄存器。
2. **唯一差异是 02_network**：`board-vs010.inc` 必须与 3000Q 原生分支逐字段一致 —— `6u@eth1` / `3u@eth0` / `2:lan:1` / `4:lan:2` / `5:lan:3` / **`1:wan`**。**禁止**改回 `1:lan:4`（r29.49 之前的写法，实证不通）。`preinit` 的 `Failed to connect to the switch` 是 swconfig 找不到 QSDK ESS switch 的噪音，**不等于 `02_network` 生成的 `/etc/board.json` / `/etc/config/network` 无效** —— r29.49 第 3 条把这个推论下错了。
3. **默认档 = 3000Q 已验证值**：`cpu=0x48 / lan=0x34 / wan=0x02` + 4 对 `qca,ar8327-initvals` + 6 个 port，逐字节留档在 `reference/variants/switch-default.dts.inc`。**禁止**把实机 FDT 的 `0x40 / 0x1e / 0x00`（8 对 initvals）设为默认：那套闭源私有寄存器未经实机验证，r29.49 已因此翻车。它只作为 `vs010_switch_oem=true` 的**可选实验档**，改前 TTL 在手边。
4. **不补 `phy-reset-gpio`**：3000Q 固件没有这个 QSDK 私有属性也能有线通，`Could not find phy-reset-gpio` 是 warning 不是故障。为保持「与已验证固件零差异」，不再添加；标准 `reset-gpios` 保留原样。
5. **保留配置层修复**：`uci commit` 后 `ubus call network reload`（带 stamp 幂等）、banner 按实际 `network.lan.ipaddr` 改写、`uhttpd` 兜底 start —— 这三项解决「banner `.241` 与 `ip a` `192.168.1.1` 名不副实 / 登不上网页」，与 switch 档位无关，不得随 OEM 回退一起删掉。
6. **如实边界**：`reference/vs010-6.4-baseline/` 里的 `1:lan:4` 是 **6.4 主线历史留档**，不是 5.4 QSDK 编译用配置，不改（保持资料原貌）。沙盒没跑真实 `make`、没实机刷入；`1:wan` 对齐后的实机效果须刷后 `ip a` + 插线 ping 确认。

## 第五十二节 · r29.51 跨机型 BDF 的射频代价与 caldata 口径（强制）

1. **「能起」≠「射频正常」**：r29.44 整份对齐 `board-cmcc_rax3000q.*` 解决的是 Q6 `phyrf_bdf.c:6245` panic，代价是功率表 / 板级校准换成 RAX3000Q 板子的。交付时必须同时写明这个代价，不得只报「双 radio up」。用户实机「信号非常差」即其兑现。
2. **量化差异再下结论**：当前 3000Q body 与 VS010 本机 ART body 差 2.4G 727 B / 5G 2503 B，密集在 4K–20K 射频段；前 1024 B 结构区只有 11–13 个差异，`@493`（3000Q `5`/`3` vs VS010 `6`）是历史崩溃点。**调射频只能动结构区之后的功率表段，前 1024 B 必须保持已验证不崩的值**。
3. **caldata 栈别混**：闭源 OEM 好固件的 `cnss[2]: WARN: Caldata not present` 是 cnss/qca-wifi 栈，**不能**作为 ath11k 栈「不需要 caldata」的证据。同栈对照只认 ByteArray0 `cmcc_rax3000q`： `qmi caldata downloaded: type: 2` + txpower 25/24 dBm；我们 `qmi failed to load CAL data file:caldata.bin`。同板 / 同 Q6 / 同 BDF 下这是唯一变量。
4. **先零成本诊断再重编**：`iw dev` 看 txpower、`iwinfo assoclist` 看 RSSI、分频段测；界面 `user.cfg` 的 `htmode` / `txpower` / `ch5g` / `ht24` 可直接改（5G 默认 HT160 在国内常表现为「信号差」），`apply_radio()` 每次开机重读。禁止一上来就换 BDF。
5. **caldata 槽默认零影响**：`sourcebuild/reference/caldata/` 无 `.bin` 时 `inject-vs010-caldata.py` 只打印 NOTE 并 `exit 0`，不写任何文件；不放进 `sourcebuild/files/`，因此**不改 `diy-part2.sh` 的安全网**。路径不确定时 4 个候选全写（ath11k 标准 + QSDK 扁平），支持 `paths.txt` 覆盖。
6. **一次只推进一个变量**：r29.49 因「凭 FDT 推理把未验证档设默认」翻车，r29.50 由用户实证纠正。r29.51 只做诊断 + 槽位，**不做**混合 BDF 实验档、不改默认 BDF、不新增包。拿到 caldata 实机结果后再决定下一步。
7. **回退路径必须零成本**：删槽里两个 `.bin` 重编即逐字节回到 r29.50；界面参数改坏删 `user.cfg` 对应行即可。任何射频实验刷前 **TTL 在手边**。
8. **如实边界**：caldata 是否真因未实机验证；若 txpower 本就是 25/24 dBm，则信号差更可能来自 HT160 / 信道 / 跨机型功率表。沙盒没跑真实 `make`、没实机刷入。

## 第五十三节 · r29.52 5.4 QSDK 的 caldata 是「本机 ART 运行时提取」（强制）

1. **两套栈的 caldata 不可互换**：5.4 QSDK 的 `ATH11K_DEFAULT_CAL_FILE = "caldata.bin"`（5G `caldata_1.bin`），由 `caldata_extract` 从 `0:ART` @`0x1000` / @`0x26800` 各切 `0x20000` 生成，写到 Q6 `bdf_addr+128KiB`；6.12 开源 ath11k 是 `cal-ahb-<dev>.wifi.bin`，靠 hotplug 的 `11-ath11k-caldata` 分派。**禁止**把 6.12 仓库 `calfix/` 的 `cal-ahb-*.wifi.bin` 放进 5.4 编译链 —— 实测它们就是「通用版 PZ-L8 board-2.bin」偏移 220 的 131072 B BDF body，不是本机校准，也不是 5.4 认的文件名。
2. **缺 caldata 的后果是「最小性能」不是「起不来」**：`110-ath11k-boot-without-caldata.patch` 明确 `booting with minimal performance`。所以「无线能起但信号差」要先查 `dmesg | grep -i caldata` 与 `iw dev` 的 txpower，**不要**先去换 BDF / 调 HT160 / 猜功率表。
3. **`cucc,vs010` 必须自带 hotplug case**：上游 `11-ath11k-caldata` 只有 `cmcc,rax3000q / redmi,ax3000 / xiaomi,cr881x`。我们注册的设备必须靠独立 `12-vs010-caldata`（按文件名顺序执行，`11-*` 尾部 `exit 1` 不影响 `12-*`），否则 caldata 永远不生成。ART 分区名大小写要自动探测。
4. **hotplug 脚本必须可执行**：`Assemble files` 的 `chmod 755` case 要覆盖 `etc/hotplug.d/*`。GitHub 网页上传是 `100644`，漏了就静默不生效（r29.47 已栽过一次）。
5. **校准优先本机 ART，不导外部文件**：同一份 `0:ART` 切片在 5.4 里既当 BDF body 又当 caldata，是每台专属校准；任何「参考板 BDF body」都不能当 caldata 用。r29.51 的静态注入槽降级为兜底实验通道，默认空槽。
6. **如实边界**：本轮结论来自线上仓库源码树 + 同栈实机日志对照，**尚未在新刷的 `cucc_vs010` 固件上实机验证**。刷后验收：`dmesg | grep -i caldata` 出现 `qmi caldata downloaded: type: 2`、`iw dev` txpower ≈25/24 dBm、客户端 RSSI 回升。沙盒没跑真实 `make`、没实机刷入。

## 第五十四节 · r29.53 跨内核参考纪律（6.18 主线 NSS 仓库）

1. **「编译成功 / 无线带加速」不等于「可以补件」**：5.4 QSDK 的 NSS Wi-Fi offload 已在串口实证（`qca-nss0.bin` / `nss_wifi_meshmgr` / `wlan*: Created a NSS virtual interface` / `ECM init`）。6.18 主线是上游 stmmac+DSA+`qca-dwmac-nss` 另一套栈，**不得**把它的 DTS / hotplug / `ipq50xx.mk` / `.config` 注入 5.4 编译链。
2. **参考留档必须只读**：`reference/upstream/flyfish-h3c-nss-6.18/` 里的文件不进 `sourcebuild/files/`、不进 `files.manifest`、不进 workflow 注入路径；`verify.sh` 必须断言这一点。留档是给 6.12 分支看的，不是给 5.4 编译用的。
3. **caldata 一律 raw extract，禁止四个 patch 函数**：`ath11k_patch_mac` / `ath11k_set_macflag` / `ath11k_remove_regdomain` / `caldata_patch_data`。6.18 commit `1ccf836` 实证 `0x0e-0x13` 属 RF tables，patch MAC 会让 Q6 在 `phyrf_reset.c:1191` 断言 → `wmi unified ready -110` → 重启循环。r29.52 的 `12-vs010-caldata` 已按此实现，护栏不得放宽。
4. **6.18 的 `cucc,vs010` case 仍带 MAC patch（只修了 `cmcc,rax3000q`）**：如实记录，不跟它保持一致；我们按更安全的 raw extract。跨内核参考时以「实证机理」为准，不以「对方怎么写」为准。
5. **不可照搬清单要显式入库**：`0:art` vs `0:ART`、LED `ACTIVE_HIGH` vs `ACTIVE_LOW`、`coherent_pool=512K` vs `2M`、标准 `reset-gpios` vs ssdk 裸整数、`calibration-variant` vs `qmi-board-id`、合并 `ath11k-firmware-ipq5018-qcn6122` vs 两个包、`cal-ahb-*` vs `caldata*.bin`、`apk` vs `opkg`。任何一条被误搬，都要能在自检里拦下。
6. **新内核分支的路线图只写「可借鉴项」**（用户已弃用 6.12 线、换成 6.18 参考源，本仓库不再针对任何已弃用分支产出行动建议）：NSS offload 的服务顺序（`nss-tools-dwmac =y`、START=19、ath11k 在 arm 后加载）、NSS FW 12.2-156（12.5 在 256 MB 上 OOM）、`nss_region 8 MiB` / `fw-memory-mode=<2>` / `NSS_MEM_PROFILE_LOW`、关 `flow_offloading`；并注明 6.12 上包名与补丁编号需重新对齐，`CONFIG_ATH11K_SMALLBUFFERS` 仍是门槛。
7. **如实边界**：本轮没有把任何 6.18 文件注入编译链，也没有在 6.18 实机刷入；r29.52 的 caldata 修复仍待 5.4 实机复刷验收。

## 第五十五节 · r29.54 5.4 的正常性与加速验收（强制）

1. **「无线能起」不等于「修好了」**：验收必须同时看 ①两个 phy ②txpower≈25/24 dBm ③两个 caldata 各 131072 B ④dmesg `qmi caldata downloaded: type: 2` 且无 `minimal performance` / `phyrf_bdf` / `phyrf_reset.c:1191` ⑤`1:wan` 与 ART 分区在位。**任何一项缺位都先修正常，再谈加速**。
2. **「NSS 模块加载了」不等于「加速在跑」**：唯一判据是 `/sys/kernel/debug/ecm/ecm_nss_ipv4/accelerated_count`（及 tcp/udp 分项）在打流前后增长。这是 6.18 主线的方法论，5.4 QSDK vendor ECM 源码里路径完全一致，属跨内核可直接复用的验证点。
3. **`vs010-nss-check` 只读**：不 reload wifi、不改 uci、不 rmmod。两台（cucc,vs010 / cmcc,rax3000q）通用，不得写成单机专用。
4. **开机补救有且仅有一次**：`vs010-nss-wifi`（START=98）在缺 wifili 时必须复用 `vs010-wifi-safe-reload.sh`（自带 phy=0 / remoteproc / phyrf_bdf 三道守卫），用 `/tmp` stamp 每次开机清空保证只补救一次。**严禁**在护栏里自己 `wifi down/up`、`rmmod ath11k` 或改模块加载顺序 —— 会请回 Q6 重解析 BDF 的重启循环。
5. **软件 flowtable 与 NSS 抢路径**：5.4 默认未编 firewall / `kmod-*-offload` / `TURBOACC_FLOW_OFFLOADING`，天然不抢；护栏只做预防性 `uci set ...=0`（不 reload firewall），不得新增这些包。
6. **诊断脚本必须与当前无线栈同步**：r29.44 起是开源 ath11k，`vs010-wifi-check` 里任何「原厂闭源 cnss2 栈」的期望值（phy#2/phy#3、ath0/wifi0、bdwlan.b10/b60）都是错的，会误导用户把正常状态判成故障。改栈必须同步改诊断。
7. **加速链路编译开关不得漂移**：`kmod-qca-nss-ecm-standard` / `kmod-qca-nss-drv` / `kmod-qca-nss-drv-wifi-meshmgr` / `kmod-qca-ssdk-nohnat` / `qca-nss-fw-ipq50xx-retail` / `ATH11K_NSS_SUPPORT` / `MAC80211_NSS_SUPPORT` / `ATH11K_MEM_PROFILE_256M` 八项必须保持 `=y`；r29.15 的 `kmod-qca-nss-drv-pppoe=y`（ECM 依赖链）也不得关。
8. **如实边界**：`accelerated_count` 与 txpower 必须在实机读；沙盒只用 fake 环境验证判断逻辑。r29.52 的 caldata 修复仍待复刷验收。刷前 TTL 在手边。
9. **r29.55 跨内核数值纪律（勘误入库）**：6.18 的 `qca-nss-pbuf` MP_256 值（`extra_pbuf_core0=800000 / n2h_high_water_core0=16336 / n2h_wifi_pool_buf=0`）是** IPQ5018 上的 QSDK MP_256**，不是 IPQ807x 的值；README 997–999 里的 `IPQ807x ap-ac02` 是**被修掉的旧 profile**。同 SoC 的「给 pbuf 池设上限」动作可迁，但**数值不得照抄**：5.4 是 32-bit（`.config.vs010:46` `# CONFIG_TARGET_ipq50xx_aarch64 is not set`），6.18 是 arm64，单 buffer 成本差一倍；且 5.4 用 `qca-nss-fw-ipq50xx-retail`（QSDK 11.5）、6.18 用 12.2-156，FW 侧回收行为不同。定数值必须用实机 `drv_nss_skb_count` 三段采样。任何文档/回复不得再出现「IPQ807x 数值硬套 5.4」这类错理由。

## 第五十六节 · 编译前护栏必须与注入源同源（r29.56 / #20）

1. **事故**：run `46556018023` / job `142331186138`（#20，commit `9c5c0ff6`）在
   **#7 `DIY part 1 (before feeds update)`** 失败，`make` 一行没跑。三条 error：
   `Process completed with exit code 1.` →
   `[preflight] VS010 注入自检未通过，已停止编译` →
   `[preflight-VS010] board.d 仍生成 wan 口（要求全 LAN）`。
2. **根因**：`tools/preflight-vs010.sh` 的 ④ 段写于 r29.6，断言「board.d 不许生成 wan 口」；
   但 **r29.50** 按用户实证「010 刷 3000Q 固件有线能启动」已把
   `target/ipq50xx/board-vs010.inc` 的 `1:lan:4` 对齐成 3000Q 原生 `1:wan`。
   **注入源改了、护栏没跟着改，两个入口规则打架。**
3. **调用链（两个独立入口，缺一不可）**：
   - `diy-part1.sh:15` → `sh tools/preflight-vs010.sh`
   - `target/inject-vs010.py:60-67` → `subprocess.run(['sh', pf, W], cwd='.')`，
     失败打印 `[preflight] VS010 注入自检未通过，已停止编译` 并 `sys.exit(1)`
   #20 实际挂在第二条（inject 内部）。
4. **🔴 教训（写给以后每一轮）**：`verify.sh` 是 **#4 `Initialization environment`**
   的自检，`preflight-vs010.sh` 是 **#7 `DIY part 1`** 的独立自检。
   **核「上传有没有传成功」只跑 #4 不够**，任何改到 `board.d` / DTS / Device /
   BDF / ipq-wifi Makefile 的轮次，必须同时真跑 `inject-vs010.py` 与 preflight
   两个入口。上一轮（r29.55 上传核验）只核了 #4，漏了 #7，认账。
5. **修法**：preflight ④ 段改为**逐字段同源断言** —— 必须有 `"1:wan"`、
   不许残留 `:lan:4`、`6u@eth1 / 3u@eth0 / 2:lan:1 / 4:lan:2 / 5:lan:3` 全在位；
   注释写明依据（r29.50 实机实证）。`verify.sh` 新增 r29.56 段：用仓库真实
   `kkstone/ipq-wifi.Makefile` 骨架构造最小 fake 源码树，真跑双入口 rc=0；
   负例 A 用旧规则精确复现 #20 原文、负例 B `1:wan` 回退 `1:lan:4` 必被拦。
6. **护栏口径**：以后 board.d 再改（含 OEM 实验档开关），
   `board-vs010.inc` / `preflight-vs010.sh` / `verify.sh` **三处必须同改**，
   自检里有同源静态断言 + 真跑负例，任一漂移直接 FAIL。
7. **边界**：本轮只改护栏脚本与自检，**编译产物零改动**（12 个冻结文件逐字节一致）；
   但必须重新 `Run workflow` 才会走新护栏。`dtc 预编译未通过` 那条是
   preflight 里的 `::warning::`（源码树未齐时软检查），不是 error，不用管。

## 第五十七节 · 全链路核验纪律 + rc.d 自启覆盖（r29.57）

1. **触发**：用户「再核验一下仓库，看是否还有其它问题需要修复吗？别老编译失败了」。
   本轮不再只跑 `verify.sh`，而是把 workflow 26 个 step 按顺序在**线上等价树**
   （`9c5c0ff6` 的 309 个非备份文件 + r29.56 补丁、全 `100644`、剔除 2 张可选展示图）
   上做全链路预演：#4 verify / #5 备份解析 / #7 DIY part 1 双入口 / #9 vendor 装配 /
   #12 Assemble files / #12 模板重写 / #13 caldata 槽 / #15 DIY part 2 /
   #16 ensure-deps+protocols+prefetch / #18 时间注入 / 权限抽查。
2. **语法层全绿**：12 个 `.sh` `sh -n`、13 个 `.py` `py_compile`、3 个 `.lua`
   无 Python 三引号/拼接符、5 个 `.js` `node --check`、workflow YAML 真解析
   （4 个 job / workflow_dispatch）、13 个 JSON 真解析、`vendor/dl/MANIFEST.sha256`
   与 Argon `MANIFEST.json` 52 项逐项 sha256 全符。
3. **🔴 找到的真问题：两个「开机一次性设置」脚本没有 rc.d 链接**。
   `workflow:251` 的 `for pair` 只有 4 个（18/96/99/99），而 manifest 里有 10 个
   init.d 脚本。其中 `vs010-lowmem`(START=97) 与 `vs010-nss-wifi`(START=98)：
   - 都是 `USE_PROCD=0` 的 `start()` 一次性脚本（前者 `sysctl -p` 低内存档、
     后者关 flow_offloading + NSS wifili 安全补救）；
   - **全仓没有任何别处调用** —— `vs010-nss-check` 只在提示里让用户手动
     `/etc/init.d/vs010-nss-wifi start`；
   - 也没有 `enable`、没有 S 链接 → **刷机后 r29.41 低内存档与 r29.54 加速护栏
     完全不生效**。squashfs 只读，链接必须构建期自备。
   修法：pair 列表补 `97:vs010-lowmem 98:vs010-nss-wifi`（共 6 个）。
4. **6 个 helper 不得加链接**（写进护栏）：`vs010-dhcp-guard` / `vs010-ntp` /
   `vs010-wds-pair` 的 `start()` 明写「已由 vs010-tick 统一调度，无需单独启动」；
   `vs010-watchdog` 从 r29.40 起**永久停用**，`vs010-mode` 与 `vs010-luci-fix`
   都会 `disable` 它。误加会请回重启循环。
5. **`install -m 644` → `cp` + `chmod 644`**：全链路预演时该命令对
   `openwrt/files/etc/bridge.conf` 在沙盒 overlay 上**稳定**报
   `Operation not permitted`（与 r29.19 修 `cp -a` 同类坑）。历史 CI 成功轮用
   同一段代码跑绿，故**不是 CI 故障**；但为消除「沙盒与 runner 环境差异」这个
   反复出题的类别，改成语义等价的 `cp` + `chmod`，两端都稳。
6. **护栏**：`verify.sh` r29.57 段真跑 #12 Assemble 全链路（61 文件 / 6 个 S 链接 /
   两级 `etc/hotplug.d/firmware/*` 被 case 匹配并 chmod / 主题模板重写 / CSS 合并 /
   mode+banner），负例「删 97/98 链接」「install 回潮」必被拦；冻结基线里
   workflow 的 sha 更新为 r29.57 版，其余 11 个编译链文件仍与 r29.54 逐字节一致。
7. **以后加 init.d 脚本的三处同改**：`files.manifest`（装文件）、
   `workflow` 的 `for pair`（自启链接，仅自启型）、`verify.sh` r29.57 段
   （need 列表 + helper 白名单）。任一漂移直接 FAIL。
8. **边界**：本轮**改了 workflow**（多 2 个符号链接 + 装配写法），产物有变，
   **必须重编重刷**；`vs010_switch_oem` 仍默认 `false`。
9. **非阻断提醒（已核，不用改）**：`vs010_experimental` 默认已是 `'true'`，
   `device=all` 时 Gate 不会跳过 VS010；`actions/cache` 的单文件 path 指向
   `ath-kernel-*.tar.xz`，而仓库固化的是 `backports-*.tar.xz`，缓存永远不写、
   但 vendor 槽零外网装配已覆盖它；`Optional - VS010 OEM switch profile` 在
   #7 preflight **之后**改 DTS，默认 `false` 不触发，若有人切 `true` 需知
   改完不再重跑 preflight（TTL 在手边）。

## 第五十八节 · 「点按钮就重启」的根因与 6.18 工作方式（r29.58）

1. **实机现象**：010 刷 010 固件，有线正常；**无线不启动**；**点切换或别的按钮、还没点保存就自动重启**；
   LuCI 登录后 500 `vs010.lua:21: attempt to call upvalue 'cur_mode' (a nil value)`。
2. **重启根因（链条闭合）**：`vs010-wifi-safe-reload.sh` 的 SKIP 守卫只防「Q6 已经崩了」，
   **健康时反而放行** `/sbin/wifi reload` → 配置重新下发 ath11k → Q6 重新解析 BDF →
   `phyrf_bdf.c:6245` 断言 → panic 复位。r29.57 补的 `S98vs010-nss-wifi` 自启在
   「wifili debugfs 不在 + phy>=2」时会调用这个守卫 → **开机就 reload → 无线起不来；
   之后任何按钮再 reload → 重启**。三个现象是同一个根因。
3. **6.18 给的正确工作方式**（`nss-wifi-netifd.hotplug`，本次留档）：
   phy 晚于 netifd 注册时，只做 **清 `/tmp/luci-indexcache.*` + `ubus call network reload`**
   （让 netifd 重读配置，**完全不碰 wifi 驱动**），后台等 idle 再对仍 down 的 radio
   做一次 `network.wireless retry`。**从不 `/sbin/wifi reload`**。
4. **r29.58 落地**：守卫正常路径改成 `ubus call network reload`，全仓**禁止任何可执行的
   `/sbin/wifi reload` / `wifi down` / `wifi up`**；新增 `etc/init.d/vs010-wifi-bringup`
   （START=99 + rc.d 链接）搬 6.18 的 netifd 接管逻辑，`retry` 做存在性检查（21.02
   netifd 大概率没有，静默跳过）。
5. **LuCI 500**：`index()` 改为内联读 `/etc/vs010/mode`，不依赖 `local` upvalue；
   `cur_mode` 改模块级函数。LuCI 21.02 `createtree()` 在 indexcache / setfenv 路径下会丢
   controller 的 local upvalue，实测行号正好 21。
6. **caldata 漏匹配**：r29.52 只匹配 `ath11k/IPQ5018/hw1.0/caldata.bin`，而 5.4 QSDK 的
   QMI 请求**裸名** `caldata.bin` / `caldata_1.bin`（串口 `qmi failed to load CAL data file:caldata.bin`）。
   6.18 主线请求的是 `cal-ahb-*.wifi.bin`，**两套栈不同不能照搬**。r29.58 两种名字都认，
   一次写全 4 个候选路径，保留 raw extract（6.18 的 `cmcc,rax3000q` 实证），并加 dd 兜底
   （不依赖 `caldata.sh` 是否在树里）。
7. **BDF 不动**：6.18 有 VS010 专属 BDF（`@493=0x06`），但咱 5.4 用的是 3000Q 那套
   （`@493=0x05/0x03`，r29.44 为治 Q6 崩溃换的）。栈不同，**不搬**；详见
   `reference/upstream/flyfish-h3c-nss-6.18/README-只读取证.md`。
8. **纪律**：以后任何「应用配置」动作只允许 `ubus call network reload`；
   新增 init.d 必须同步 `files.manifest` / workflow `for pair` / verify 三处。

## 第五十九节 · 同栈 QSDK 5.4 现成文件对齐 + 机器狗彻底删除（r29.59）

1. **参考源**：`FlyFish-go/H3C-RT3000-Product-R1`（main@ec46e0e）。**与我们是同一套栈**：QSDK 11.5 / OpenWrt 21.02.7 / Linux 5.4 / IPQ5018+QCN6102 / ath11k 2.7 / ART 本机校准 / NSS-ECM；HW-A/B/C/D 实机双频 Wi-Fi 6 正常，r14 修过「中继 STA 连上级后本机 5G 起不来」。比 6.18 主线参考价值高一个量级。
2. **BDF 不动（硬结论）**：同栈 `board-cmcc_rax3000q.ipq5018/.qcn6122` 与我们 `board-cucc_vs010.*` **逐字节完全一致**。用户「3000Q 无线能启动」= 我们用的就是那份实机验证档。010 与 3000Q 在这条链上唯一差异是 `board_name`（`cucc,vs010` 不在官方 caldata case 里）与 DTS/board.d 网口；**不需要换 BDF、不需要找新 BDF**。搬 `board-h3c_rt3000.*`（`@493=0x06`）或 6.18 的 VS010 原厂档会请回 Q6 重启循环。
3. **caldata 对齐官方**：同栈 `11-ath11k-caldata` 只有两个 case、raw extract、零 MAC patch，`0:ART @0x1000 / @0x26800` 各 `0x20000`。我们的 `12-vs010-caldata` 保持逐行同构，只多 `cucc,vs010` case、ART 大小写探测、裸名冗余、同栈 `05_*_caldata` 的 dd 兜底参数与 `0x46800` PD2 候选。串口里的裸名 `caldata.bin` 是 `ATH11K_DEFAULT_CAL_FILE` 宏打印，**不是 hotplug `$FIRMWARE`**，别再据此改匹配逻辑。
4. **wifi 应用配置只走第一步**：同栈 `sbin/wifi` 的 `wifi_reload()` = `ubus call network reload`（netifd 重读，不碰驱动）+ `wifi_reload_legacy`（disable/enable 下发驱动）。**第二步是 Q6 重解析 BDF → panic 复位的元凶**。`vs010-wifi-safe-reload.sh` / `vs010-wifi-bringup` 只取第一步，全仓禁止可执行的 `wifi reload/down/up`。r14 中继 5G 起不来属「STA 起来后本机 AP radio 没被 netifd 重新 bring up」，与 bringup 的「等 phy → 清 indexcache → `ubus call network reload` → 可选 retry」同构。
5. **机器狗彻底删除**：运行期两文件删除、manifest 62→60、LuCI 4 枚举清零、3 个 CGI watchdog 字段清零、7 个界面零显示、所有 disable 调用清掉；**界面结构与配置功能一字未删**。硬件 WDT 停用保留（见第四十二节）。
6. **纪律**：以后不再为「无线起不来」新造机制；先回同栈官方三件套（BDF 档 / caldata hotplug / `ubus call network reload`）逐项比对。留档目录只读，任何文件不得进 `files.manifest` 或编译链。

7. **离线留档（补记）**：同栈有用文件已全量拷进 `sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/`（19 MiB 原始源包 + 20 个短路径平铺文件 + `MANIFEST.sha256` + `文件清单.md`）。以后排查无线/有线，**先查本地留档，不再联网抓取**；`sha256sum -c MANIFEST.sha256` 可验完整性。留档目录只读，任何文件不得进 `files.manifest` / workflow / 编译链。
8. **全仓体检（补记）**：`sourcebuild/tools/full-audit-r29.59.py` 为可复跑体检入口，覆盖编译链、无线链、有线链、全量语法、悬空引用、文件卫生；结论落 `docs/r29.59-全仓核验报告.md`。🔴 沙盒无交叉编译工具链与实机，**体检 PASS ≠ 实机一定起得来**，最终判据仍是 Actions 全链 + 刷机 SSH 清单。



## r29.60 · 实机串口闭环（批次 20261201-173821）

用户刷 #23 VS010 固件后串口全文（`VS010刷0105.4固件后，有线能启动，但无线无法启动，点什么都自动重启日志.txt`，2391 行，GB18030）实证：

1. **BDF / caldata 已彻底修好**：四次启动均有 `qmi caldata downloaded: type: 2` ×2、`wlan0/wlan1: Created a NSS virtual interface`、`bss color param ... set on vdev 0`；**全程无 `phyrf_bdf.c:6245`、无 Q6 crash、无 Kernel panic**。r29.44 BDF + r29.52/59 caldata 实机验收通过，此后不再动 BDF/ART。
2. **自动重启 = 硬件 WDT bark，不是 panic**：四次均为 `watchdog0: pretimeout event` → `Watchdog bark!` → `Causing a watchdog?` → 回 U-Boot（47s / 114s / 182s）。根因是 r29.39 的 `ubus call system watchdog '{"stop":true}'`：QSDK `qcom-wdt` 不吃 magic close，procd 停止喂狗后硬件 pretimeout 直接复位。r29.60 删除 stop / 65535 兜底，恢复 procd 正常喂狗，`kernel.panic=0` + DTS `panic=0` 保留。
3. **无线起不来 = `ubus call network reload` 拆了 NSS 虚拟接口**：第 44.829s 一次 reload → br-lan 全 port disabled / `using kernel STP` → `wlan0/wlan1: Destroyed NSS virtual interface`，伴随 `debugfs: File 'virt_if' in directory 'stats' already present!` → VIF 无法重建，之后开机 wlan 一次都不出现，SSH 手动 `network.wireless up` 也拉不回。r29.60 全运行期路径 **VS010_NO_NET_RELOAD**：bringup / mode / safe-reload / apply-config / role 一律不重载网络，配置只写 UCI。
4. **有线慢 30 秒 + 无线客户端拿不到 IP = `network.lan.stp=1`**：串口 `22.69 listening → 31.20 learning → 39.52 forwarding` 正是 STP 两段 forward delay。r29.60 出厂 `stp 0`（单臂桥无环风险），面板仍可手动开。

### 新固件命名（用户 2026-12-01 指定）

```
Nwrt-QSDK12.2-VS010-5.4NSS-WDS-AP-UBNT-<批次戳>-squashfs-nand-factory.ubi
Nwrt-QSDK12.2-RAX3000Q-5.4NSS-WDS-AP-UBNT-<批次戳>-squashfs-nand-factory.ubi
… 同批次 -squashfs-nand-sysupgrade.ubi
```
机型段由 matrix 生成 `DEV=VS010 / RAX3000Q`；去掉 `ipq50xx-arm-*-dual`；批次戳仍是 meta 统一秒级 `YYYYMMDD-HHMMSS`，两机型同批完全一致。刷机包实际保留 `.ubi` 后缀（U-Boot web failsafe 需要）。

### 刷后验收（SSH）

```sh
dmesg | grep -iE 'watchdog|bark|panic|Destroyed NSS|using kernel STP|caldata'
iw dev                       # 应有 wlan0 / wlan1
iwinfo wlan0 assoclist       # 区分「关联失败」与「连上拿不到 IP」
uci get network.lan.stp      # 应为 0
ip -4 -o addr show br-lan    # 管理地址以运行期实际值为准
```

⚠️ WDS 网桥模式本机 DHCP 刻意关闭，无线客户端需设静态 IP 或切 AP 模式；这次「无线无法关联」有相当部分就是客户端拿不到地址的表现。


## r29.61 · STP 全入口永久关闭（用户 2026-12-01 实机反馈）

> 「有线或者无线开了 STP 可能慢，把这个 STP 功能都关了吧，不要开启了，开启了导致有线特别慢，无线桥接的时候也有问题，AP 模式也有问题。」

r29.60 已把出厂默认改成 `stp 0`，但**面板仍可手动开、`user.cfg` 仍能回写 1、CLI 还有 `stp on`、CGI 兜底默认 1** —— 只要任何一处被开，串口实证的 `22.69 listening → 31.20 learning → 39.52 forwarding`（30 秒）和无线桥端口卡住就会回来。r29.61 把功能本身关死：

| 层 | 改动 |
|---|---|
| 开机 `etc/init.d/vs010-mode` | `apply()` 里 **stamp 检查之前**每次强制 `uci set network.lan.stp=0`，已有 applied stamp 的开机也压回 0 |
| 面板后台 `usr/sbin/vs010-apply-config` | `stp=1` 归一为 `V_stp=0`；`user.cfg` 写盘恒 `stp=0`；uci 恒 0；`get` 只读返回 `0`；`stp=2` 仍拒绝 |
| CLI `usr/sbin/vs010-mode` | 去掉 `stp on|off` 用法，`stp` 子命令无论传什么都强制 0 并提示「不支持开启」 |
| 前端 `www/vs010-setup.js` + 两页 + 4 份 demo | 字段清单去掉 `stp`、默认值 `stp:'1'` 删除、`sel('stp',['1','0'])` 下拉换成只读提示「已强制关闭」；状态恒显「关（已强制关闭）」 |
| 4 个 CGI | `j stp "0"` / `BR_STP=0`，兜底不再默认 1 |
| LuCI `vs010_setup.lua` | `stp` 仅兼容旧页面提交保留，注记后端强制 0 |
| 演示数据 `demo/make_demo.py` | `"stp":"1"` → `"stp":"0"` |

🟢 **只是关功能，不动界面布局、不动配置结构**：⑤ 网络与本机分组、管理 IP / 设备名 / NTP / DHCP / 双频 / 双模式全部保留。BDF / caldata / `.config` / DTS / `1:wan` / workflow 命名 / WDT 与 NSS 修复一字未动。

### 自检

`verify.sh` 新增 r29.61 段：后端四路恒 0、stamp 前强制、7 个前端零开启入口、4 个 CGI 恒 0、全运行期文件无可执行开启路径、**CLI `stp on` 真跑注入 mock uci 只下发 0**、MOCK `apply(stp=1)` → `user.cfg` 恒 `stp=0`、三组负例。`full-audit` 新增 5 条 STP 断言。

### 刷后验收

```sh
uci get network.lan.stp          # 0
grep -i 'listening\|learning\|using kernel STP' /tmp/dmesg 2>/dev/null || dmesg | grep -i stp   # 应无 15s+15s
vs010-mode status                # stp : 0（永久关闭，不支持开启）
```


## r29.62 · 设备名随模式自动 + 刷机绿灯 / 绿黄交替流量灯（用户 2026-12-01）

三条需求一次落地，**r29.60 / r29.61 全部修复保留**（STP 全入口永久关闭、恢复喂狗、开机零 network reload、新固件命名）。

### ① 设备名字随模式/角色变（默认即这套）

| 工作模式 | 角色 | 设备名 |
|---|---|---|
| AP | 任意 | `AP` |
| WDS | 主（默认） | `WDS-Z` |
| WDS | 客户端 | `WDS-K` |

- `/usr/sbin/vs010-host` 是**唯一真源**（原本就写对了三态），r29.62 把它接到所有入口：
  `etc/init.d/vs010-mode` 的 `apply()` 在 **stamp 检查之前**调用（已有 applied stamp 的每次开机也同步）、
  `vs010-role` 切主/客、`vs010-wds-pair` 配对、面板保存后台 `vs010-apply-config` 末尾。
- 面板「⑤ 网络与本机」的**设备名输入框改成只读说明**，不再允许手改；
  `vs010-apply-config` 新增 `auto_host()`，`get` / `user.cfg` / `uci system.@system[0].hostname` /
  `/proc/sys/kernel/hostname` / `/etc/hostname` 全部只写自动值，旧 `user.cfg` 里的自定义名不会再钉死主机名。
- 状态页 / CGI 本来就读 `/proc/sys/kernel/hostname`，切模式后自动跟着变；SSH 提示符、banner 一致。
- 出厂默认 `mode=wds` + `role=ap`（WDS 主）→ **WDS-Z**，与用户「设备默认也是这个」一致。

### ② 刷机后绿灯常亮

`etc/init.d/vs010-led`（S99）系统就绪即把 **pwr / GPIO31** 置 `trigger=none + brightness=1`，
**mesh / GPIO33** 置灭；`boot()` 不再阻塞等 br-lan（原来最多等 10 秒），绿灯更早亮。

### ③ WIFI 和 LAN 有活动时绿、黄交替闪烁

- 硬件边界如实：实机 FDT 只有**两颗单色 GPIO LED**（pwr GPIO31 / mesh GPIO33，均 ACTIVE_LOW），
  **没有 RGB，软件改不了物理颜色**。实现方式是让两颗灯轮流点亮：
  `pwr` 当绿灯、`mesh` 当黄灯，有流量时 200ms 翻转一次相位（≈2.5Hz 绿黄交替），
  无流量立刻回到「绿灯常亮、黄灯灭」。
- 计数器绑 `br-lan`：wlan0 / wlan1 都桥进 br-lan，有线 LAN 与无线 STA 的 rx/tx 全部计入，
  一个计数即覆盖「WIFI 和 LAN 有活动」。守护自等 netdev 计数文件出现，不会漏掉开机第一段流量。
- 颜色映射可配（不用重编）：`VS010_LED_GREEN=mesh` / `VS010_LED_YELLOW=pwr` 即可在实机两颗灯颜色相反时对调。
- `VS010_LED_ALTERNATE=0` 可退回 r29.46 的内核 netdev trigger 单灯兼容档（那只闪一颗，不交替）。
- `vs010-led-traffic` 仍是单 POSIX sh 进程、零 fork、零日志、不依赖可执行位（`sh` 显式解释）。

🟢 **BDF / caldata / `.config` / DTS / `1:wan` / workflow / 网页其它逻辑 / 238 包 / 60 项 manifest 全部零改动**；
DTS 里没加 `LED_COLOR_ID_*`（5.4 树无该 binding），也没动 GPIO。

### 自检

`verify.sh`：r29.46/47 LED 真跑改为验证双相位（场景 A 用 `VS010_LED_ALTERNATE=0` 保兼容档），
新增 r29.62 段 —— vs010-host 四组 mode/role 真跑（注入 fake uci + 临时 hostname 文件）、
后台只读归一、前端零输入框、开机 stamp 前同步、LED 颜色映射互换真跑、三组负例。
`full-audit` 新增 6 条断言。

### 刷后验收（SSH）

```sh
cat /proc/sys/kernel/hostname      # AP 模式 AP / WDS 主 WDS-Z / 客户端 WDS-K
vs010-mode set ap && cat /proc/sys/kernel/hostname        # → AP
vs010-mode set wds && vs010-role client && cat /proc/sys/kernel/hostname   # → WDS-K
cat /sys/class/leds/pwr/brightness                       # 1（绿常亮）
cat /sys/class/leds/mesh/brightness                      # 0（无流量黄灭）
# 从 LAN 或 WIFI 打流量，再快速轮询两个 brightness：应见 (1,0) ↔ (0,1) 交替
/etc/init.d/vs010-led status      # vs010-led: 绿黄交替（守护，dev=br-lan，无流量绿灯常亮）
```


## r29.62b · 修 #24 发布自拦 + 管理 IP 运行态 + 出厂名随模式（2026-12-01）

### ① #24 / `46653542381` / `2d44815`：不是编译失败，是 publish 自拦

两个 `build` 都跑满 ~50 min 并各产出 **31.6 MB** artifact，固件完全可用（用户已从 Artifacts 取出 `Nwrt-QSDK12.2-VS010-...-20261201-211026-...factory.ubi` 刷机成功）。判红的是 publish 第 576–579 行：

```
for d in cucc_vs010 cmcc_rax3000qy; do
  for f in *"$d"*nand-factory.ubi; ...
  [ "$found" = 1 ] || { echo "::error::下载页缺 $d 的 U-Boot 刷机包"; exit 1; }
done
```

r29.60 已把文件名机型段改成 **`VS010` / `RAX3000Q`**，这段护栏还在找 `cucc_vs010`（且 `cmcc_rax3000qy` 连旧名都拼错）→ 必然判红。**与 #20「源改了护栏没跟」同类**。已改成按 `Nwrt-QSDK12.2-<机型>-*squashfs-nand-{factory.ubi,sysupgrade.*}` 双检，两机型四份齐才放行；`verify.sh` 抽出该段真跑（四份齐 rc=0 / 删 VS010 factory 精确复现 #24 报错 / 缺 sysupgrade 也拦）。

### ② 「内网 IP 还是 192.168.1.1」

r29.60 为保护 QSDK NSS 虚拟接口撤掉了 `ubus call network reload`，于是 `apply()` 写进 uci 的 `172.10.10.241/22` **本次启动不会生效**，netifd 仍按编译期默认 `192.168.1.1/24` 起桥，banner 如实显示 `192.168.1.1`。

修法 `sync_mgmt_ip()`：在 `apply()` 的 **stamp 检查之前**（U-Boot web 刷机保留 overlay、stamp 命中也跑）直接 `ip -4 addr replace <uci 地址> dev br-lan`：

- **不 reload、不重建桥、不碰无线驱动** → NSS VIF 不会被 destroy
- **故意不 flush** `192.168.1.1/24`，保留为兼容别名 → 刷完 `192.168.1.100/24` 和 `172.10.10.x/22` 都能进页面，不会把人锁在门外
- banner 改为优先显示 uci 主地址
- `VS010_NETDIR` 注入点便于自检真跑；断言 `addr replace` 被调用且日志里**没有** `flush` / `reload`

### ③ 「无线起来了，但名字没变成 WDS-Z 之类」

出厂 SSID 随模式联动（用户 `user.cfg` 自定义仍优先）：

| 模式 | 设备名 | 出厂 SSID |
|---|---|---|
| AP | `AP` | `AP` |
| WDS 主 | `WDS-Z` | `WDS-Z` |
| WDS 客户端 | `WDS-K` | **`WDS-Z`（必须与主端同名才能关联）** |

🔴 WDS 主/客 SSID **必须一致**，所以客户端的无线名字不能叫 `WDS-K`；`WDS-K` 只体现在设备名 / 提示符 / 状态页。旧默认值 `WDS-Bridge-Z` / `VS010-AP` / `RAX3000Q-AP` 可在面板「统一 SSID」里手动填回。前端、4 份 demo、演示数据、`verify.sh` 两处硬断言全部同步。

### ④ 本轮同时保留（用户 2026-12-01 要求）

- **r29.61 STP 全入口永久关闭**：串口实证 `33.517 blocking → 33.533 forwarding`（16 ms，不再 15+15 秒）
- **r29.62 设备名三态** `AP / WDS-Z / WDS-K`，开机在 stamp 之前同步
- **r29.62 刷机绿灯 + WIFI/LAN 有活动绿黄交替**：硬件只有两颗单色 GPIO LED（pwr=GPIO31、mesh=GPIO33），软件改不了物理颜色；`pwr` 映射绿灯、`mesh` 映射黄灯，200ms 相位翻转 ≈2.5Hz 交替，无流量回绿灯常亮。实机若两颗颜色相反，`export VS010_LED_GREEN=mesh` 即可，不用重编。
- 串口实证 **`qmi caldata downloaded: type: 2` ×2**、`wlan0/wlan1` UP 且桥进 br-lan、无 `Watchdog bark`、无 `Kernel panic`、无 STP 等待 —— BDF / caldata / 喂狗 / 零 reload 四项均实机通过，本轮一字未动。

🟢 `.config` / BDF / DTS / `1:wan` / 内核 / workflow 编译链（除 publish 检查段）/ 网页布局 全部零改动。**必须重编重刷**才生效。


## r29.63 · 主题 / 无线 / STP / IPv6 / 密码 / UBNT 登录页 / 开机绿灯 / 内存（2026-12-01）

### ① 主题修复 + 「无线启动不了」（参考同栈上游）

界面里还留着**旧演示数据** `NwrtAP-2G / NwrtAP-5G / admin12345`，而 r29.62b 已把出厂 SSID 改成 `AP`（WDS 模式 `WDS-Z`）—— 手机搜到的名字和界面显示的不一致，很容易被当成「无线没起来」。已把 `www/ap/index.html` 的默认 radio 数据、空态文案、密码字段全部对齐实际出厂值，密码改为从 CGI 读（`r.key`），不再写死。

**无线兜底**参考同栈 `H3C-RT3000-Product-R1 /sbin/wifi` 的 `ubus_wifi_cmd()`：开机等 phy 后，若**一个 wlan 接口都没有**，逐 radio 做一次 `ubus call network.wireless up '{"device":"radioX"}'`；已有 wlan 则**零动作**（不惊动 QSDK NSS 虚拟接口）。🔴 只做 `up`（启动已配置 radio，不重新下发 BDF），**绝不** `wifi reload / down / reconf` —— 那正是 r29.58 实机「点按钮就重启」与 `Destroyed NSS virtual interface` 的根因。BDF / caldata / Q6 一字未动（上一轮串口已实机通过 `qmi caldata downloaded: type: 2` ×2 + wlan0/wlan1 UP）。

### ② STP 全关（双保险）

r29.61 已有全入口 `network.lan.stp=0`。r29.63 再加一道：开机直接写 `/sys/class/net/br-*/bridge/stp=0`（纯属性写入，不 flap 端口、不碰 NSS VIF）。因为 r29.60 起零 `network reload`，uci 本次启动可能不生效，sysfs 才是最终判据。

### ③ IPv6 全部设置关闭

编译期 `strip-protocols.sh` 已删 PPP / IPv6 协议包；运行期补齐 `99-vs010-no-ipv6.conf` 到 **22 项**（disable / RA / autoconf / forwarding / 临时地址 / DAD / max_addresses / proxy_ndp），`kill_ipv6()` 遍历**所有网卡**逐个封死并 `ip -6 addr flush` 清全局 v6 地址、注释 `/etc/hosts` 的 v6 项；uci 侧 `network.lan.ipv6=0` / `ula_prefix=''` / 删 wan6 / dhcpv6·ra·ndp 全 off / 停 odhcpd。

🔴 **不能删 `CONFIG_IPV6=y` / `CONFIG_KERNEL_IPV6=y`** —— QSDK / NSS 的编译期依赖，删了必然编译失败。「全关」指运行期彻底封死 + 协议包全删，不是删内核符号；自检已加护栏。

### ④ 登录密码 admin

`PW_HASH` 本来就是 `openssl passwd -1 -salt VS010Z admin` 的真实 MD5-crypt，但 r29.17~r29.62 加了「用户改过就不再覆盖」保护。用户明确要求固定 admin → 去掉保护，**每次开机无条件归一为 admin**；仅显式 `VS010_KEEP_PASSWORD=1`（或 `/etc/vs010/keep_password`）才保留自设密码。SSH / LuCI / 串口同读 `/etc/shadow`，三处同密。

### ⑤ 高级后台登录页 → 仿 UBNT

之前只做了**登录后的** UBNT 皮肤（`mediaurlbase=/luci-static/vs010-ubnt` + `cascade.css`），登录页仍是 LuCI bootstrap 经典界面。新增 `usr/lib/lua/luci/view/sysauth.htm` 全局覆盖：深色渐变 + 青蓝 UBNT 卡片、固定 root、密码框、默认 admin 提示。

🔴 故意**零 Lua 模板标签**（纯 HTML）—— 历史出过 `vs010.lua:21 cur_mode nil` 的 LuCI 500，纯 HTML 由 `luci.template.render("sysauth")` 直接输出，不会因任何模板变量缺失报错。表单字段严格用 dispatcher 读的 `luci_username` / `luci_password`，`action=""` POST 回当前 `/cgi-bin/luci/`。

### ⑥ 开机红灯 → 绿色 + 绿黄交替（双色合成）

实机实测：上电常亮的 **GPIO31 `pwr` 是红灯**，**GPIO33 `mesh` 是绿灯**（原厂 DTS 把红设 `on`、绿设 `off` → 开机整段红）。

- **DTS**：只改两颗 LED 的 `default-state`（mesh=on / pwr=off），**GPIO / label / linux,default-trigger 一字不动**，从上电起就是绿。这是 STANDARDS 第七十一节「LED 不得改 DTS」的唯一例外，已写明理由。
- **运行期**：`VS010_LED_MODE=dual`（默认）双色合成 —— 绿相位 `mesh=1,pwr=0`；黄相位 `mesh=1,pwr=1`（红+绿=橙黄，**红从不单独亮**）；无流量回绿常亮。
- 若实机是两颗独立单色灯：`VS010_LED_MODE=swap`（绿/红灯轮流）；颜色相反：`VS010_LED_GREEN=pwr`。**全部零重编可切**。
- `ALT=0` 仍保留 r29.46 netdev 单灯兼容档。

### ⑦ 内存 62% 高在哪 + 低占用优化

新增只读 `vs010-mem-check`：分解 MemTotal / MemAvailable / Buffers / Cached / SReclaimable / Slab / AnonPages / 常驻进程 RSS / zram，并给出结论：

> 256 MiB 里 **61.6 MiB 是 NSS / Q6 / remoteproc / coherent_pool 硬件预留**（加速门票，砍不得）；`free` 的 62% 里还有 squashfs/UBIFS 页缓存（可回收）+ zram 91 MB swap（**只在换出时吃压缩内存，不是开机常驻**，swapoff 反而 OOM）。真正常驻是内核 ~10 MiB + ath11k/QSDK 驱动 + uhttpd/LuCI + 三界面 CGI。`MemAvailable` 才是真正还能分配的量。

**本轮做的低占用优化**：三界面统一 20s → **30s**，`ap/bridge/ubnt` 全部加 `document.hidden` 后台暂停（之前只有 ubnt 有）→ CGI fork 峰值再降约 1/3。`bridge` 的 1s 倒计时定时器**保持 1000ms**（只改 `REFRESH=30`，否则会误变成 10 分钟才刷新，这个坑在自检里专门加了负例）。`swappiness=10` / `vfs_cache_pressure=150` / dmesg 30s 缓存 / tick 60s 全部保留。🔴 未裁任何包（.config 238 个 =y 一字未动），未 swapoff、未 drop_caches。

### ⑧ 合并与核验

本包是相对**线上 r29.59.1** 的累积包，含 r29.60 / 61 / 62 / 62b / 63 全部改动。`manifest 60→62`（新增 `sysauth.htm` + `vs010-mem-check`），`FROZEN54` 冻结表同步 DTS 与 manifest sha（workflow 未改，sha 保持）；`verify.sh` 新增 r29.63 段（LED 双色真跑、密码四场景真跑、IPv6/STP/无线/主题/登录页/内存静态与负例）、`full-audit` 加 8 条。

🟢 `.config` / BDF / `1:wan` / 内核 / workflow 编译链 / rc.d 链接全部零改动。**必须重编重刷**。


## r29.64 · AP / WDS 拆成四套独立固件 + 统一门户首屏 + 模式固化（2026-12-02）

### ① 先回答"内存高是不是 AP 和网桥界面共用一套系统导致的"

**不是。** r29.63 已落地的 `vs010-mem-check` 和实机串口把账算清了：

| 项 | 实数 |
|---|---|
| NSS / Q6 / remoteproc / coherent_pool **硬件预留** | **61.6 MiB**（开机 `memory: 40000000 268435456`），砍了就没加速和 Wi-Fi |
| squashfs / UBIFS **页缓存** | 内核按需自动回收，不算真占用 |
| zram0 **swap 91 MB** | 只在换出时吃压缩内存，不是开机常驻，`swapoff` 反而 OOM |
| 三套界面 | 13 文件 / **245 KB**，躺在 squashfs 只读、按需进 page cache；**uhttpd 只有 1 个实例**，常驻只有 `vs010-tick` 一个 |
| 动态峰值 | CGI 每次请求 fork 一个 sh，r29.63 已统一 30s 轮询 + 后台标签暂停 |

所以 `free` 看到的 62% 大头是「硬件预留 + 可回收页缓存」，**MemAvailable 才是真正还能分配的量**。拆固件**省不了那 61.6 MiB**。

但用户要的拆分照做，而且它确实有收益：**首屏不再同时加载三套界面**、**设置页按需懒加载**、**去掉模式切换的状态机**，动态 CGI fork 峰值、DOM 与复杂度都降一档；同时两套固件各自职责单一，排障不再互相干扰。

### ② 四套真固件（不是同一份镜像改两个名）

`device: [cmcc_rax3000q, cucc_vs010] × variant: [ap, wds]` = **4 个独立 job**，每个复用**完全相同的 make 链**（`make -j$(nproc)` / `-j1` / `-j1 V=s`、`pipefail`、`SOURCE_DATE_EPOCH` 时间注入、vendor 离线槽全部一字未动），只是 `openwrt/files/` 装配不同：

| | AP 版 | WDS 网桥版 |
|---|---|---|
| `/etc/vs010/variant`（squashfs 只读） | `ap` | `wds` |
| `/etc/vs010/mode` 首启 | `ap` | `wds` |
| 界面 | 门户 + `www/ap/` | 门户 + `www/bridge/` |
| 物理裁掉 | `www/bridge/`、`www/ubnt/` | `www/ap/`、`www/ubnt/` |
| 首屏 | `www/index.html` = 统一门户 | 同左 |

🔴 **仓库源文件一个没删**：三套界面 HTML、`demo/`、`files.manifest` 62 项全部保留（自检与演示仍要用），裁剪只作用于 `openwrt/files/` 装配树 —— 这也是为什么几十处历史断言仍全绿。

⚠️ **代价如实说**：CI 从 2 个 job 变 4 个，一次编译总计费分钟约翻倍（并行跑，等待时长仍是 ~50 min）。想只编一种模式，Run workflow 时 `variant` 选 `ap` 或 `wds` 即可。

### ③ 首屏只显示一个运行界面 + 左侧导航

新增 `sourcebuild/variant/portal.html`（单文件，内联 CSS/JS），装配时覆盖 `openwrt/files/www/index.html`：

- **首屏只渲染"运行概览"**：设备名 / 工作模式 / 管理 IP / 双频 phy / 有线口 / MemAvailable / 固件批次 / 内核栈，8 张卡片，30s 轮询且 `document.hidden` 时暂停
- **左侧竖排导航**（手机端变横向滚动）：运行概览 · 无线参数 · 网络参数 · 桥接参数（仅 WDS 版显示）· 系统与 LED · 固件升级 · 高级后台
- **一次只挂一个 iframe**：点导航才 `setAttribute('src')`，切走立即 `removeAttribute('src')` 销毁，**绝不三套界面并存**
- 概览是内联 DOM，零 iframe、零大页面 → 刷完进路由看到的就是一个干净运行页

### ④ 模式切换不再需要

- `vs010-mode` 新增 `VARIANT_LOCK`：开机读 `/etc/vs010/variant`，存在则**无条件**把 `MODE` 定为该值，并把 overlay 里可能残留的旧 `/etc/vs010/mode` 纠正回来（只写文本文件，**不 reload、不碰无线驱动**）
- `vs010-apply-config` 加守卫：请求模式 ≠ variant 时直接返回 `{"ok":0,"msg":"…请刷对应固件，不再提供切换"}`
- 门户无切换入口；旧固件（无 variant 文件）整段跳过，历史行为完全不变

### ⑤ 网桥模式 WEB 升级保原有模式和配置

新增 `sourcebuild/variant/vs010-upgrade`（装配进 `/www/cgi-bin/`，755）：

- `?state=1` 返回当前 `variant` / `mode` 与保配置清单
- `?backup=1` 下载 `/etc/vs010/` 配置包
- `?upload=1` 裸 body 收固件到 `/tmp`，**校验 `UBI#` magic + 8~40 MiB**，不自动刷
- `?flash=1&confirm=yes` 二次确认后执行 **`sysupgrade -c`**（保留 overlay）→ 模式、主/客角色、SSID、密码、管理 IP、对端参数全部不变

🔴 **如实边界**：**U-Boot web failsafe 刷 `*-factory.ubi` 会重建 rootfs_data，配置必然清空**（串口 `rootfs_data re-sized from 9 to 724 LEBs` 就是实证），没有 TTL 线时只在救砖用它。正常升级走下载页 `sysupgrade.ubi` 或门户升级页。AP 包升 AP 包、WDS 包升 WDS 包，模式不会变。

### ⑥ 固件名 AP / WDS 一一对应

```
Nwrt-QSDK12.2-VS010-5.4NSS-AP-UBNT-<批次戳>-squashfs-nand-factory.ubi
Nwrt-QSDK12.2-VS010-5.4NSS-WDS-UBNT-<批次戳>-squashfs-nand-factory.ubi
Nwrt-QSDK12.2-RAX3000Q-5.4NSS-AP-UBNT-<批次戳>-squashfs-nand-factory.ubi
Nwrt-QSDK12.2-RAX3000Q-5.4NSS-WDS-UBNT-<批次戳>-squashfs-nand-factory.ubi
（各配一份 sysupgrade.ubi，共 8 份）
```

r29.60 的 `WDS-AP-UBNT` 是「双模式单包」旧串，已拆成 `${VT}`。**同步改了 publish 检查前缀**（`VS010-AP / VS010-WDS / RAX3000Q-AP / RAX3000Q-WDS` 各验 factory + sysupgrade）—— #24 就是"改了命名没改护栏"导致发布判红，这次护栏一起改，并加真跑 + 双负例。artifact 名也带 `${{ matrix.variant }}`，4 个 job 不会互相覆盖。

### ⑦ 核验

`verify.sh` 新增 r29.64 段：② 装配真跑（AP/WDS 各一次，验 variant marker / 门户覆盖 / 只装一套 / CGI 755 / 仓库源零删除 + 缺清单负例）、⑤ Rename 四组合真跑、⑥ 运行期固化真跑（mode 纠正 + 跨模式拒绝 / 同模式放行）、③ 升级 CGI `state=1` 真跑、⑦ BDF/1:wan/238 包/62 项/STP/零 reload/make/时间/LED 防漂移。同步了 r29.60 命名断言 4 处、r29.31 artifact pattern、r29.62b publish 8 份、FROZEN54 workflow sha；`full-audit` 加 7 条。顺手修了 r29.63 基线遗留的一处红项（`ap/index.html` 注释里 `NwrtAP` 字面被自身断言误伤）。

🟢 `.config` / BDF / DTS / `1:wan` / 内核 / rc.d 链接 / `files.manifest` 62 项 / 三套界面源文件 **全部零改动**。**必须重编重刷**（4 个 job）。


## r29.64b · 用户澄清后的修订（2026-12-02）

### ① 再回答一次：内存高不是「AP 和网桥界面共用一套系统」造成的

r29.63 的 `vs010-mem-check` 已把账算清：256 MiB 里 **61.6 MiB 是 NSS / Q6 / remoteproc / coherent_pool
硬件预留**（加速门票，砍不得）；`free` 看到的 62% 大头是它 + squashfs/UBIFS 页缓存（可回收）
+ zram 91 MB swap（只在换出时吃压缩内存，`swapoff` 反而 OOM）。三套界面共 245 KB 躺在只读
squashfs，uhttpd 单实例、常驻只有 `vs010-tick` 一个。**拆固件省不了那 61.6 MiB**。

但拆分照做，收益在别处：首屏不再同时加载三套界面、设置页按需懒加载、去掉模式切换状态机，
动态 CGI fork 峰值 / DOM / 排障复杂度都降一档。

### ② 每个固件只留两套界面，且都能调试、互相切换登录

用户澄清：**"固件为网桥时，只有网桥界面和系统界面（仿ubnt主题）不要其他的"**。
r29.64 初版把 `/ubnt/` 一起裁了，是理解偏差，本版纠正：

| | 普通界面 | 系统界面（仿UBNT） | 物理删掉 |
|---|---|---|---|
| **AP 版** | `/ap/`（状态 + 常用设置控制台） | `/ubnt/` + LuCI UBNT 主题后台 | `/bridge/`、`cgi-bin/bridge`、所有 `/bridge/` 链接 |
| **WDS 网桥版** | `/bridge/`（状态 + 常用设置控制台） | `/ubnt/` + LuCI UBNT 主题后台 | `/ap/`、`cgi-bin/apstatus`、所有 `/ap/` 链接 |

- **两套界面都能调试**：都加载同一份 `vs010-setup.js` 设置控制台（写入端点在 LuCI admin 树下）。
- **互相切换登录**：装配期注入 `vs010-switchbar` 互访条到两个界面 —— 普通界面 ⇄ 系统界面 ⇄ 高级后台，
  加 LuCI `probe` 登录态按钮（登录 / 已登录·退出）。**共享同一个 LuCI 会话**，在任一界面登录后跳到另一界面仍是已登录，
  不用重复登录。门户左侧导航同样有这两项 + 登录按钮。
- **其他不要保留**：另一模式的页面、CGI、导航链接、文案全部清干净（装配期 `variant-tune.py` 处理，仓库源文件仍零删除）。

### ③ 模式切换去掉，WDS 主客切换保留

- `vs010-mode` 的 `VARIANT_LOCK`：开机读 squashfs 只读的 `/etc/vs010/variant`，无条件定 MODE 并纠正 overlay 旧 mode。
- `vs010-apply-config`：请求模式 ≠ variant 直接拒绝。
- 装配期把 `vs010-setup.js` 的 ① 工作模式开关换成"本固件已固化为 X 模式"提示，保存时**不再提交 `mode`**。
- 🔴 **② WDS 主 / 客户端开关、扫描主端、peer_ssid / peer_key / peer_bssid 全部原样保留** —— 这是网桥组网的命门，一行没删。

### ④ 网桥 WEB 升级：模式 + 客户端角色 + 配置全保（重点修"客户端变主"）

用户点名的风险：**"有可能设置成客户端了，你一升级变 WDS 主了网桥就断了"**。

- `vs010-mode` 新增 `ROLE_KEEP`：`/etc/vs010/role` 存在时**只读不重建**，缺省 `ap` 只在文件真的缺失时才用；
  WDS 分支的 `/etc/bridge_role`、`/etc/qsdk_role` 垫片一律写 `$ROLE_KEEP`，绝不硬写 `ap`。
- 升级 CGI 三道闸：
  1. `?upload=1&variant=…` 与 `?flash=1&variant=…` **双重校验同 variant**（把 AP 包刷进 WDS 机会换模式断桥，直接拒绝）；
  2. `confirm=yes` 二次确认；
  3. 刷入前把 `/etc/vs010/` 全量快照到 `/tmp/vs010-preupgrade.tar.gz`，再执行 **`sysupgrade -c`（绝不带 `-n`）** —— overlay 不清，
     `variant / mode / role / user.cfg / SSID / 密码 / 管理 IP / 对端参数` 全部原样保留。
- `?state=1` 返回当前 `role`；升级页显示"WDS 客户端 · 升级后保持"，确认框写明角色不变；返回消息带 `role=sta`。

🔴 **如实边界**：U-Boot web failsafe 刷 `*-factory.ubi` 会重建 rootfs_data，**配置必然清空**（救砖才用）。

### ⑤ 顺手修掉两处全仓自检遗留红项

- **publish glob**：r29.64 初版写 `for d in VS010-AP …` + `Nwrt-QSDK12.2-"$d"-5.4NSS-*`，而真实文件名是
  `Nwrt-QSDK12.2-**VS010-5.4NSS-AP**-UBNT-…` —— 前缀对不上，8 份齐也会被判"缺 VS010-AP 刷机包"（#24 同款坑）。
  改成 `机型 × 模式` 双层循环 + `PREFIX=…-"$d"-5.4NSS-"$v"-UBNT-`，并加 8 份齐 / 缺 factory / 缺 sysupgrade 三场景真跑。
- **r29.63 DTS 负例**：链式 `replace(on→off).replace(off→on,1)` 把字符串又变回原样 → `assert neg_dts!=DTS` 自身失败。
  改成单次 `on→off` 全替换，负例恢复可拦。

### ⑥ 核验

`verify.sh` 的 r29.64 段整体重写为 r29.64b：装配真跑（AP/WDS 各一次，验 ubnt 保留 / 另一模式页面+CGI 删除 / 两界面互访条 /
共享登录 / 模式开关隐藏 / 主客开关保留 / 仓库源零删除）、升级 CGI 四场景真跑（state 返回 sta、上传拒跨 variant、
刷入拒跨 variant、同 variant 走 `sysupgrade -c` 无 `-n` 且生成快照）、命名 4 组合真跑、publish 8 份真跑、运行期固化 +
ROLE_KEEP 真跑、BDF/1:wan/238 包/62 项/STP/零 reload/make/时间/LED 防漂移。同步 r29.62b publish 静态与 seg 锚点、
FROZEN54 workflow sha、RESULT 版本；`full-audit` 加 7 条。

🟢 `.config` / BDF / DTS / `1:wan` / 内核 / rc.d / `files.manifest` 62 项 / 三套界面仓库源文件 **全部零改动**。
**必须重编重刷**（4 个 job）。沙盒未跑真实 `make`、未实机刷入，最终以编译与刷机结果为准。


## r29.64c · 要求逐条核验 + 长稳根因修复 + 历史问题闭环（2026-12-02）

### ① 对照用户要求逐条核验

见 [`docs/r29.64c-要求逐条核验.md`](docs/r29.64c-要求逐条核验.md)：18 条要求 → 实现落点 → 核验方式 → 结果，
每条都由 `verify.sh` 的 r29.64c 段做静态断言或真跑，不靠口头声明。

### ② 历史「无线无法启动等影响编译及使用」问题闭环

见 [`docs/r29.64c-历史问题闭环核验.md`](docs/r29.64c-历史问题闭环核验.md)：
A 无线链 8 项（phy 晚于 netifd / wifi reload 触发 Q6 重解析 BDF / LuCI 500 / NSS VIF Destroyed /
caldata 缺失信号差 / BDF 崩溃 / 加速假象 / STP 慢启动）、B 编译链 12 项（#20、#24、S97/98 链接、
install -m、ath-kernel 预取、依赖闭合、644、CRLF、2024 时间、artifact 覆盖）、C 使用异常 8 项，
逐条确认**在 r29.64c 最终仓库仍在位、未被 AP/WDS 拆分破坏**。

### ③ 本轮发现并修掉的「长时间 CPU/内存暴增」真根因

`vs010-tick` 的 `snoop_once()` 在 `dhcp-guard.main.mode=block` 时每 120s 执行一次
`ebtables -A FORWARD … --ip-sport 67 -j DROP`，**从不检查是否已存在**：
运行 1 天约 720 条、1 周约 5040 条重复规则，规则表常驻内核内存线性增长，且每包都要遍历
→ 正好命中用户「长时间工作后 CPU 和内存暴增死机」的担忧。

修法：`-C` 存在性检查（存在即零动作）+ 先 `-D` 清残留再 `-A`；`logread` 扫描限 512 行避免周期 CPU 尖峰。
真跑：连续 5 轮 `snoop_once`，`-A` 只调用 **1** 次；注回旧代码负例为 5 次，护栏精确可拦。

同时治理新引入的升级暂存：`/tmp` 是 tmpfs（= 内存），一个没确认的 31 MB 上传包会长期吃 RAM。
加 `?purge=1` 清理端点 + 页面「清理暂存」按钮 + 上限 40→**32 MiB** + 明确提示；设备重启 /tmp 自动清空。

### ④ 精简、响应快、内存低、内核加速、长稳 —— 落到可验收的判据

| 目标 | 现状 | 验收方式 |
|---|---|---|
| 系统精简 | `.config` 238 包零新增；每固件只装本模式普通界面 + 系统界面；另一模式页面/CGI 物理删除 | `ls /www/`；238 包断言 |
| 响应快 | 首屏只有运行概览 8 卡片；点导航才加载 1 个 iframe；三界面 30s + `document.hidden` 暂停；CGI 30s 缓存 | 门户/页面静态断言 |
| 内存低 | 61.6 MiB 硬件预留不可动；`swappiness=10` / `vfs_cache_pressure=150`；zram 保留不 swapoff；常驻仅 `vs010-tick` | `vs010-mem-check` |
| 内核加速 | S98 护栏关软件 flow_offloading；`vs010-nss-check` 读 `accelerated_count`；体检脚本直读 NSS debugfs | **以流量 + 计数增长为准，模块在 ≠ 在加速** |
| 长稳不暴增 | ebtables 幂等 / logread 有界 / 暂存可清 / 零新增守护 | 隔 1 小时跑两次 `vs010-mem-check` 对比 MemAvailable、Slab、规则数、/tmp |

`vs010-mem-check` 扩展为「长期稳定 + 内核加速」只读体检（**不新增文件、不新增常驻、不进 manifest**）：
输出 tmpfs 占用、ebtables 规则数、NSS core / wifili / `accelerated_count`、常驻进程、轮询清单、四条长稳判据。

### ⑤ 登录界面口径修正 + 出图

`sysauth.htm` 品牌副标题还是 r29.63 的「双模单包」，r29.64b 拆成四套独立固件后已不成立，
改为 **「Nwrt QSDK 5.4 · NSS 加速 · AP / WDS 独立固件」**；纯 HTML 零 Lua 标签、表单字段不变。
交付 `登录界面-r29.64c-真实渲染.png`（Chromium 无头渲染修复后的真实登录页）。

### ⑥ 核验与边界

`verify.sh` 新增 r29.64c 段：① 12 条要求静态断言、② ebtables 幂等 5 轮真跑 + 负例、
③ 体检脚本 fake meminfo/debugfs 真跑、④ 暂存 purge 真跑、⑤ 历史闭环 15 项、
⑥ 冻结基线 12 项逐字节 + 238 包 + 62 项 + BDF + 1:wan + STP + 零 reload + make + 时间 + LED + YAML。
`full-audit` 加 6 条。RESULT 升到**第 29.64c 次**。

🟢 **零编译链改动**：`.config` / BDF / DTS / `1:wan` / 内核 / `files.manifest` 62 项 / workflow / rc.d /
冻结表 12 项 sha **全部未变**。本轮只动 4 个运行期文件（tick / 升级 CGI / 登录页 / 体检脚本）。
🔴 沙盒未跑真实 `make`、未实机刷入；必须重编重刷，无线 / NSS 加速 / 连续运行 ≥24h 稳定性以实机为准。


## r29.64d · 用户指正：「AP 和 WDS 不该同时显示」（2026-12-02）

### ① 认账：上一版没改干净

r29.64c 只把登录页副标从「双模单包」改成「AP / WDS 独立固件」，但**并列显示本身还在**：
- 登录页品牌主标仍是 `WDS / AP`，副标 `AP / WDS 独立固件`；
- 门户 / 普通界面 / 系统界面 / 升级页 / UBNT 皮肤 / CSS `content` 全是 `WDS/AP（仿UBNT）`；
- 普通界面左侧栏与顶栏**同时挂着「网桥状态」和「AP 状态」两个入口**（`vs010-ubnt-skin.js` 的 NAV / JUMP 数组 + 外部导航硬编码）；
- LuCI 高级后台模板 `view/*.htm` 硬编码两个状态页链接，一级菜单写着「← 返回网桥/AP 状态」；
- 设置台里还有「切到 AP 模式」「拨到 AP 模式」「AP 模式可在…开启」、状态 pill 靠运行时 `MODE` 变量显示另一模式名。

用户一句「要不就是 WDS，要不就是 AP」点得对：固件已经拆开，设备里看到的就应该是**当前这一个模式**。

### ② 修法：装配期按 variant 全清单模式化（仓库源文件零改动）

`variant-tune.py` 新增 `BRAND_MAP` / `other_clean()` / `loginpass()`，只改 `openwrt/files/` 装配树：

| 位置 | AP 固件 | WDS 网桥固件 |
|---|---|---|
| 登录页 | 图标 **A** / 青蓝 / `AP` / `AP 固件` / 徽标「AP 模式 · 专用固件」 | 图标 **W** / 蓝 / `WDS 网桥` / `WDS 网桥固件` / 徽标「WDS 网桥模式 · 专用固件」 |
| 产品品牌 | `AP（仿UBNT）` | `WDS 网桥（仿UBNT）` |
| 普通界面侧栏 / 顶栏 | 只有 `AP 状态` | 只有 `网桥状态` |
| 系统界面 / 门户 / 升级页 / CSS / 皮肤 | 全部单模式 | 全部单模式 |
| LuCI 高级后台 | 只留 `AP 状态` 链接、菜单「← 返回 AP 状态页」 | 只留 `网桥状态` 链接、菜单「← 返回网桥状态页」 |
| 设置台 ① 工作模式 | 静态「本固件是 AP 模式…不提供模式切换」 | 静态「本固件是 WDS 网桥模式…不提供模式切换」 |
| 设置台 ② 桥接角色 | **折叠成提示**（隐藏控件保留，保存不崩） | **完整保留** WDS 主 / 客户端切换、扫描主端、peer 参数 |

- 主题模板由 workflow 的 `PYREWRITE` 在装配后段才从 Argon 复制生成，会重新写入品牌字面 →
  workflow 在 `PYREWRITE` 之后补一次 `variant-tune.py … brand-only`（幂等，只做品牌归一），
  CSS overlay 注释也按 `$V` 写单模式。
- 模式名不再靠运行时 `MODE` 变量猜，`sysChip` / 提示文案在装配期直接钉死为当前固件模式。
- **另一模式的入口链接、点名另一模式的说明文案全部清掉**（含 `vs010_console.htm` / `vs010_ports.htm` 等后台模板）。
- 仓库源文件保留中性模板字面，**一个字不改**；冻结基线 12 项里只有 workflow 因新增 2 行而更新 sha，
  `.config` / BDF / DTS / `1:wan` / `files.manifest` 62 项 / 238 包 / 编译命令全部未变。

### ③ 出的 6 张真图（全部由装配后的真实页面渲染）

| 图 | 内容 |
|---|---|
| `登录界面-AP模式-r29.64d-真实渲染.png` | A 图标 / 青蓝 / 只写 AP |
| `登录界面-WDS模式-r29.64d-真实渲染.png` | W 图标 / 蓝 / 只写 WDS 网桥 |
| `AP模式-普通界面-r29.64d-真实渲染.png` | `/ap/`：左侧只有 AP 状态、单模式设置台 |
| `WDS模式-普通界面-r29.64d-真实渲染.png` | `/bridge/`：左侧只有网桥状态、WDS 主客切换保留 |
| `AP模式-系统界面-r29.64d-真实渲染.png` | `/ubnt/`（仿UBNT）：品牌 AP |
| `WDS模式-系统界面-r29.64d-真实渲染.png` | `/ubnt/`（仿UBNT）：品牌 WDS 网桥 |

> 图用 Chromium 无头 + 本地 mock CGI 渲染（`docs/` 内同图）。真机 CGI 数据更全，
> 演示环境独有的「CGI 未回数据」提示已在截图时隐藏。

### ④ 核验

`verify.sh` 新增 r29.64d 段：
① 静态断言（tune 品牌归一 / workflow 后置 brand-only / 仓库源中性模板）；
② AP / WDS 各一次双阶段真跑（装配 → 模拟 PYREWRITE 生成主题模板 → brand-only 二次归一），
检查登录页图标·配色·徽标、装配树并列品牌 0 处、**另一模式可见入口 0 处**、
主题页脚单模式、两界面互访、AP 折叠 / WDS 主客保留、徽标幂等不重复；
③ 负例：跳过品牌归一 → 并列品牌仍在，断言可拦；
④ 防漂移：冻结基线 12 项逐字节 / 238 包 / 62 项 / BDF / `1:wan` / 纯 HTML 登录页 / YAML 合法。
`full-audit` 加 3 条。RESULT 升**第 29.64d 次**。

🔴 沙盒未跑真实 `make`、未实机刷入；必须重编重刷，最终以实机为准。


## r29.64e · 登录页内嵌 UBNT 主题 / 取消单独登录界面（2026-12-02）

用户先问「怎么还有 APOW PS 那个显示的」，随后明确：「仿ubnt主题内嵌到系统界面里，不要单独登录界面了，
登录系统后台就是ubnt主题界面，每个固件里只要自己模式的界面和ubnt主题界面，不要留其它模式的界面，
旧守护插件剔除了，不要加进来了」。

① **认账 APOW PS**：那串不是固件页面文字，是上一轮额外附的 AI 风格示意图里文生图把
`WDS / AP` + `AP / WDS 独立固件` 并列渲染错乱所致（模糊看像 APOW PS）。全树检索 `APOW` 零命中；
两张 r29.64d 真实渲染图与该字面无关。该示意图撤回，本轮起只给 Chromium 真实渲染图。

② **登录页内嵌主题**：查 LuCI 21.02 `dispatcher.lua` 的 `htmlauth` 分支确认登录优先
`include("themes/<theme>/sysauth")`，只有主题模板渲染失败才回退 `view/sysauth.htm`。
以前 UBNT 卡片放在 `view/` 根目录走的其实是回退路径。本轮在 `variant-tune.py` 的 `brand-only`
阶段新增 `theme_login_embed()`：把已按 variant 单模式化的登录卡片写进
`view/themes/vs010-ubnt/sysauth.htm`、删掉 `view/sysauth.htm`，登录即走主题优先路径、
登录系统后台就是 UBNT 主题界面，**不再有单独登录界面**；纯 HTML 零 Lua 标签，不会 500。
workflow 去掉 `|| true`，内嵌失败直接判红（否则会被静默跳过）。仓库源模板与 manifest 62 项保留作输入。

③ **每个固件只留两套界面**：AP 版 `/ap/` + `/ubnt/`（UBNT 主题系统界面）+ LuCI UBNT 后台；
WDS 版 `/bridge/` + `/ubnt/` + LuCI UBNT 后台；同一套 UBNT 皮、共享 LuCI 会话、两界面互跳。
另一模式页面 / CGI / 导航链接继续在装配期物理删除。

④ **旧守护插件零回归**：装配树、manifest、运行期脚本均无该插件，本轮加零回归断言，没有加回任何守护。

⑤ 核验：`verify.sh` 新增 r29.64e 段（静态链路 / AP·WDS 双阶段装配真跑含幂等 / 负例 / 防漂移），
RESULT 升**第 29.64e 次**；`full-audit` 加 4 条；出 AP / WDS 两张「主题内嵌登录界面」真实渲染图。
交付 `README-r29.64e.md`、`docs/r29.64e-用户要求逐条核验.md`、`docs/r29.64e-核验报告.md`。

🟢 编译链其余零改动（.config / BDF / DTS / 1:wan / 内核 / rc.d / 238 包 / manifest 62 项）。
🔴 沙盒未跑真实 make、未实机刷入；必须重编重刷。


## r29.64f · 第一原则固化 + 未保存标红 / 重启前提示保存（2026-12-02）

用户定调：所有修复优化以「系统精简、内存 CPU 占用低、长时间不暴增不死机、响应快」为原则；
所有插件/文档/文件/界面都必须按**本仓库这个内核的文件**来修，别的内核版本只用来参考代码、
运行模式、底层逻辑、工作模式；最终要能正常使用、不死机、长时间不死机。并新增硬要求：
所有界面改了东西没保存要标红提示，**尤其重启前要提示保存**，省得改完忘记保存白改。

① **原则固化**：写进 `README-r29.64f.md` / `docs/r29.64f-第一原则与用户要求核验.md`，并由
`verify.sh` r29.64f 段自动断言：本仓库锚点（5.4 QSDK 11.5 / IPQ5018 / 32-bit arm / 238 包 /
62 项 / BDF / `1:wan` / 256M·NSS）、冻结基线 12 项逐字节、`reference/` 与 `docs/porting/` 只读材料
不进 manifest 也不被 workflow 复制进固件树、常驻仅 `vs010-tick`、ebtables `-C` 幂等、
logread 512 行、暂存 32 MiB + purge、后台标签暂停轮询、单 iframe 懒加载、WDS 主客切换保留。

② **未保存标红 + 重启前提示**：装配期把一段纯前端守卫内联注入 5 类页面（门户 / 普通界面 /
系统界面 / 固件升级页 / LuCI 主题 footer），**零新增文件、零新增包、零常驻、零轮询、零额外请求**。
用户改动 → 右上角红卡 + 保存按钮红框；点重启/升级/刷入/恢复出厂（含内联 onclick）→ 捕获阶段拦截
+ 红色确认层（「返回去保存」/「放弃修改并继续」）；刷新离开 → beforeunload；`/save` 返回 ok 或
cbi 表单 submit → 自动清红；门户与 iframe 共享 top dirty 状态；iframe 销毁 `pagehide` 注销 hook，
长时间反复切页不累积闭包。登录页不注入，避免输用户名误报。

③ **顺手修真回归**：r29.64d 把模式开关换成静态提示后 `f_mode` 元素消失，`vis()` / `save()` 仍读
`.checked` → 页面初始化抛 TypeError、点保存直接崩（正好造成「白改」）。本轮 `VARIANT64` 兜底两处修复，
Chromium 真点保存验证零 `pageerror`。

④ 核验：`verify.sh` 新增 r29.64f 段（静态 / AP·WDS 双阶段装配真跑 / 负例 / 第一原则防漂移），
RESULT 升**第 29.64f 次**；`full-audit` 加 4 条；Chromium 对两模式各跑 A–E 五个交互场景 10/10 通过；
出「未保存标红」「重启前提示保存」两张真实渲染图。

🟢 编译链零改动（workflow / .config / manifest / BDF / DTS / rc.d / 仓库源界面文件全部未变）。
🔴 沙盒未跑真实 make、未实机刷入；必须重编重刷，长稳以实机 ≥24h 为准。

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

## r29.65ap · 默认口令安全提示 + Release 附件名 ASCII 化（2026-12-08）

用户要求：**「admin 密码一定要提示修改密码，日志、系统里都要提示去修改密码，防止有人用默认密码去修改配置」**，并要一并体检其它可修项。

### ① 口径边界（重要）

清单规矩「清单没写的，我不擅自加；清单写了的，我不擅自删」，而 r29.63 是用户 2026-12-01 明确要求的「固定 admin、每次开机归一」。本轮**不推翻该口径**，只按第 10 节登记新增 J 组「提示」条目：

- 出厂仍是 `root / admin`；界面 + 日志醒目提示立即改口令。
- 提示里给出仓库**已有**的官方保留开关命令 `touch /etc/vs010/keep_password && passwd root`：执行后 `fix_login()` 检测到标记即跳过归一，自设口令重启仍生效、默认口令失效 —— 这才是「防止有人用默认口令改配置」的落地路径。
- 若以后要改成「改完密码自动永久生效、无需这条命令」，须再登记一次并同步 r29.63 自检段与 Release 文案。

### ② 落点（全部改现有文件，零新增 manifest 项）

| 层 | 文件 | 内容 |
|---|---|---|
| 登录页 | `files/usr/lib/lua/luci/view/sysauth.htm` | 卡片内红色 `.vsWarn` 警告条；保留 `luci_username` / `luci_password` / `默认 admin` / 零 Lua 标签 |
| 根跳转页 | `files/www/index.html` | 3 秒跳转前可见的一行警告 |
| UBNT 三页 | `files/www/vs010-ubnt-skin.js` | `build()` 里插静态 `.u-pwWarn` 常驻条，零额外请求、不碰 `/save` |
| SSH / 串口 | `files/etc/banner` | 框外追加两行醒目提示（不动原有 5 行抬头） |
| 开机日志 | `files/etc/init.d/vs010-mode` | `fix_login()` **内联** `logger` + `printf > /dev/console`，只在仍是出厂 admin 时提示；归一语义一字未改 |
| 日志采集 | `vs010-custom/VS010-日志采集.sh` | 「07 登录密码状态」节追加改口令提示；顺手修正旧行「开机不会改回 admin」与现行口径不符的误导 |
| 只读状态 | `files/www/cgi-bin/vs010` | 增 `pw_default`（0/1），绝不输出 hash |

### ③ 顺带修掉的可修项

- **Release 中文附件名被 GitHub 截断**：`VS010-5.4-上游比对报告.md` 上传后 asset `name` 变成 `VS010-5.4-.md`（中文被吃掉、只留在 `label`），导致 `sha256sum -c` 有一条「找不到文件」。改为纯 ASCII `VS010-5.4-upstream-report.md`，workflow 3 处引用 + 自检断言同步。
- 契约 211 项只回填改动文件的 sha/bytes，项数不变。

### ④ 验收 / 如实边界

- `verify.sh` 新增 r29.65ap 段：四处界面提示、日志双通道、CGI 布尔、归一口径零变更护栏、附件名 ASCII、语法（`node --check` / `sh -n`）、负例、结构防漂移（A5 23·6 / A7 63 / I1 1 处 / 契约 211）。
- 既有 65ao / 65an / 63 / 64 段断言**一条未改**（仅附件名字符串同步）；「每次开机强制归一 admin」文案与留档 workflow sha 均保持。
- 🔴 沙盒仍不实机刷入（H5）：提示是否真的在每个界面渲染、串口能否看到、`sysupgrade -c` 保配置、3000D-CI 实验 BDF、28 dBm 钳制、时区兜底，都需刷机后回传串口 / 截图确认。


---

## 第五十节 · r29.65aq：改口令后永久保存的后果登记（清单 J6）

### ① 用户口径（2026-12-08）

> 「密码修改后就是永久保存，所以请务必牢记，否则只能重置了。请把这个修改密码的问题写到清单里去。」

按第一原则「清单没写不擅自加、清单写了不擅自删、要变动先登记第 10 节」，本轮**只登记要求**，不改固件行为：`VS010-54-需求配置界面基准清单.md` 第 12 节新增 **J6**，第 10 节变更登记区新增一行记录。

### ② J6 技术口径（与 J4 一致，不冲突）

| 项 | 口径 |
|---|---|
| 生效前提 | 执行官方保留开关命令 `touch /etc/vs010/keep_password && passwd root`；只 `passwd root` 不写标记，重启仍按 r29.63 归一回 admin |
| 持久化位置 | `/etc/shadow` 的 hash，属持久配置；重启、切模式、`sysupgrade -c` 保留配置升级后仍在，不会回退 admin |
| 不可找回 | 系统只存 hash；J3 红线：界面 / 日志 / `/cgi-bin/vs010` 绝不输出明文或 hash；SSH / LuCI / 串口同读 `/etc/shadow` |
| 遗忘后果 | 三处登录入口全部进不去，**只能恢复出厂 / 不保留配置重刷（重置）**；请务必牢记并自行保管 |
| 不改的东西 | `fix_login()` 归一口径、63 项 manifest、211 项契约、23 step、界面与日志现有文案 |

### ③ 自检与 CI 回归根治

- `verify.sh` 新增 r29.65aq 段：J6 条目在位、第 10 节已登记、J1~J5 零删、负例（删 J6 判红）、轮次断言根治、RESULT 次数推进到 65aq。
- **根因**：上一轮 68f6b8d 把 RESULT 次数推进到 65ap，65af~65am 八处断言仍硬编码 `第 29.65ao 次` → run #19 / 47947252911 六个 build 全在 `Initialization environment` 的仓库自检步 `RESULT: FAIL`，publish / cleanup 被 skipped。
- **修法**：8 处改为版本无关但更严格的结构断言（`RESULT: PASS` 字面量 + `第 29.65a` 轮次 + 单行 + 长度 <1600），杜绝以后每轮推进次数漏改一處就全红；既有段一条未删、语义护栏未放宽。

### ④ 如实边界

本轮是**纯文档 / 自检脚本改动**，零固件文件改动，界面与日志不会新增这句话；若要界面与日志也提示，须再登记并改 `files/www/` 下文件 + 重新编译。沙盒不实机刷入，口令在真机保留配置升级后的表现仍需实测。


---

## 第五十一节 · r29.65ar：清单 J7「改完密码后系统里也提示」

### ① 用户口径（2026-12-08）

> 「密码修改后就是永久保存，所以请务必牢记，否则只能重置了，系统里修改完密码也要提示，防止忘记。请把这个修改密码的问题写到清单里去。」

按第一原则「清单没写不擅自加、清单写了不擅自删、要变动先登记第 10 节」：上一轮 J6 明确写了「不新增任何固件行为 / 不改界面字段」，本轮用户授权覆盖，故先在第 10 节登记，再新增 J7 并追加「J6 边界更新」说明（J6 原文保留）。

### ② J7 技术口径

| 项 | 口径 |
|---|---|
| 生效前提 | 官方命令 `touch /etc/vs010/keep_password && passwd root`；只 `passwd root` 不写标记，重启仍按 r29.63 归一回 admin |
| 持久化 | hash 写入 `/etc/shadow`，重启 / 切模式 / `sysupgrade -c` 保配置升级都不回退，一次修改永久生效 |
| 不可找回 | 系统只存 hash；J3 红线：界面 / 日志 / CGI 绝不输出明文或 hash；SSH / LuCI / 串口同读 `/etc/shadow`，忘记只能恢复出厂或不保配置重刷（重置） |
| 本轮新增提示 | 界面四处（登录页 / 根页 / UBNT 三页皮肤 / 横幅）常驻「改完密码请务必牢记」警示；`fix_login()` 在自设口令生效时 syslog + `/dev/console` 双通道；`VS010-日志采集.sh` 07 节自设口令分支同样提示 |
| 明确不改 | `fix_login()` 归一口径、`pw_default` 语义、63 项 manifest、211 项契约条目数、23 step / 6 step / `body: \|` 1 处、CGI 字段、界面图、增量包与全包 |

### ③ 自检与契约

- `verify.sh` 新增 r29.65ar 段：J7 条目 / 第 10 节登记 / J1~J6 零删 / 负例（删 J7 判红）/ 界面四处文案 / 日志三处 / 归一口径零变更 / `pw_default` 恰好 1 处且零 `pw_hash` / 契约 211 项逐字节一致 / 63·23·6·1 结构 / `sh -n` + `node --check` + 登录页零 Lua 标签。RESULT 推进 65ar。
- `MIGRATION-CONTRACT.json` 211 项不变，回填 5 个改动文件 sha256 / bytes：`etc/banner`、`etc/init.d/vs010-mode`、`usr/lib/lua/luci/view/sysauth.htm`、`www/index.html`、`www/vs010-ubnt-skin.js`。`VS010-日志采集.sh` 不在契约内。

### ④ 如实边界

LuCI 官方改密页属上游源码、不在 63 项内，无法在其提交回调里弹窗；采用「界面常驻 + 日志双通道 + 横幅」覆盖，改完后每次进界面 / 看日志都会看到警示。沙盒不实机刷入，界面渲染、串口可见性、真机保配置升级后口令持久化仍需实测。本轮改了 5 个进固件文件，**必须重新编译**。
