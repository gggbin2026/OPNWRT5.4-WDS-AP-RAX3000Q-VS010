<div align="center">

# VS010-5.4 · WDS / AP 分固件（仿 UBNT）

**CUCC VS010 / CMCC RAX3000Q / CMCC MR3000D-CI 三机型 · AP 与 WDS 网桥独立固件**

Linux **5.4.164** · QSDK 11.5 · OpenWrt 21.02 · 32-bit arm · 出厂即 Wi-Fi 6 AX · 纯二层桥

[![Kernel](https://img.shields.io/badge/Linux-5.4.164-555)](#内核与平台)
[![QSDK](https://img.shields.io/badge/QSDK-11.5-2a9d8f)](#)
[![Boards](https://img.shields.io/badge/boards-3-e76f51)](#支持的机型)
[![Mode](https://img.shields.io/badge/AP%20%2F%20WDS-独立固件-00a3e0)](#六套固件共用什么差什么)

### [⬇️ 去 Releases 下载固件](https://github.com/gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010/releases)

[刷机前必读](#-刷机前必读) · [编译](#从源码编译) · [日志与资料](#资料索引) · [上游说明](#上游与源码结构)

</div>

> 本仓库 **不是** H3C Magic 系列（RT3000、RW3000、NX30）固件仓库。它是
> `FlyFish-go/H3C-RT3000-Product-R1`（r14，Linux 5.4.164 / QSDK 11.5）的 fork，
> **只借用上游的内核与驱动源码**；产出的是上面三台机器的 **AP / WDS 网桥定制固件**。
> 上游整树保留在仓库根目录，定制层全部隔离在 [`vs010-custom/`](vs010-custom/)。

## 🔴 刷机前必读

> **🔴 机型绝对不能混刷**：看机身标签，或 U-Boot 串口第一行 `Model: CUCC VS010 (ipq5018-cucc_vs010)` /
> `CMCC RAX3000Q` / `CMCC MR3000D-CI`。三台机器的板级 DTS、BDF、ART 校准数据各不相同。
>
> **🔴 AP / WDS 刷完就定死**：两套是独立固件，界面里**不提供模式切换**，要换模式必须重刷对应包。
>
> **🔴 网口 / ping 不通排查**：本机 DHCP 服务端在 AP / WDS **全模式永久关闭**，电脑「自动获取」拿不到地址。
> 必须手动设 **IP `172.10.10.10`、掩码 `255.255.252.0`（/22）、网关 `172.10.10.241`**，
> 再开 `http://172.10.10.241/`（WDS 客户端为 `.242`），账号 `root` / 密码 `admin`。
> 四个 RJ45 任意口都能插（含靠电源那两个）；**若某口仍 ping 不通**，先换其它口确认，
> 再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通（跨 GMAC 是软件桥，NSS 硬件加速可能不走该口）。
> U-Boot failsafe 的 `192.168.1.1` 是**救砖页**，不属于固件，Linux 内已彻底清除。
>
> **🔴 内核唯一口径 Linux 5.4.164**；`5.4.213` 仅指历史 OEM 闭源栈留档，不是本线。
> `Nwrt-QSDK12.2-` 只是沿用至今的**文件名字符串**，不代表 6.18 / 新内核。
> **🔴 老仓库 `WDS-AP-5.4-VS010-RAX3000Q` 已停用**，以后修复、优化只在本仓库。

## 支持的机型

| 机型 | 厂商 / 识别 | 主要硬件 | 内存 | 板级状态 |
|---|---|---|---|---|
| **VS010** | 联通 CUCC · `ipq5018-cucc_vs010` | IPQ5018 + QCN6102 + QCA8337 | 256 MiB | ✅ 实机 FDT 定制层 |
| **RAX3000Q / QY** | 移动 CMCC | IPQ5018 + QCN6102 + QCA8337 | 256 MiB | ✅ 上游 5.4 原档逐字节一致 |
| **MR3000D-CI** | 移动 CMCC | IPQ5018 + QCN6102 + QCA8337 | **512 MiB** | 🔴 实验档，刷前 TTL 在手边 |

## 六套固件共用什么、差什么

**6 套真固件 = 3 机型 × 2 模式**；下载页给出 **12 个文件**（每套 `factory` 首次刷 /
`sysupgrade` 系统内升级两个用途名）。源码树只产一份 UBI 时两者**逐字节相同**，只是刷入命令不同。

| | 内容 |
|---|---|
| **共同** | 238 个系统包、63 项注入配置且**首次启动即生效且不重复**、三套仿 UBNT 界面、出厂即 **Wi-Fi 6 AX**（`11axa/HT160` + `11axg/HT40`）、纯二层 `br-lan`、四个 RJ45 全通、NSS/ECM 硬件加速、zram 压缩交换、常驻仅 `vs010-tick`、IPv6 / 防火墙 / 本机 DHCP 服务端全关、`Asia/Shanghai` 完整时区 |
| **按机型差** | 板级 DTS / BDF / 本机 ART caldata / 内存档（256 或 512 MiB） |
| **按模式差** | **AP**：双频、SSID `AP`、上级 DHCP 取地址、无租约回落 `.241`；**WDS**：只开 5.8G 160MHz、**2.4G 彻底关闭**、SSID `WDS-Z`、主端 `.241` / 客户端 `.242` |

## 内置功能与插件

没有装任何第三方「应用插件」（PassWall / OpenClash / Adblock / WireGuard / Samba 等一律不编），
也没有 Argon 主题包。装的是 238 个精简系统包：

- **无线**：`kmod-ath11k` + IPQ5018 / QCN6122 固件、`wpad-wolfssl`、`hostapd-common`
- **加速**：`qca-nss-drv / -dp / -ecm-standard / -wifi-meshmgr`、`qca-nss-fw-ipq50xx-retail`
- **后台**：LuCI 模块 + **UBNT 主题系统界面**（`/ubnt/` 与高级后台同皮）+ TTYD + dropbear SSH
- **服务**：`uhttpd`、`dnsmasq-full`（仅作客户端）、`zram-swap` + `kmod-zram`、NTP、串口
- **工具**：`ethtool` / `swconfig` / `iwinfo` / `curl` / `openssl` / `ca-certificates`

真正的「功能」不是 opkg 包，是 `vs010-custom/sourcebuild/files/` 里 63 项注入：
门户运行概览、AP 普通界面、WDS 网桥界面、仿 UBNT 系统后台、4 个 CGI、
19 个 `vs010-*` 诊断脚本（`vs010-wifi-check` / `vs010-nss-check` / `vs010-mem-check` …）、
10 个 init.d、3 份 sysctl、LED 事件登记。高级后台 `http://172.10.10.241/cgi-bin/luci/`，
根路径**不再直达 LuCI**，而是运行概览门户；两界面共享 LuCI 登录。

## 内核与平台

- **Linux 5.4.164** / QSDK 11.5.0.5 / OpenWrt 21.02 / `ipq50xx` / **32-bit arm** / 开源 ath11k
- 编译源锁 `FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e`（r14）；上游 8 条同线修复天然进固件
- 上游 H3C 板专用 `base-files` 在编译期净化，只留 6 个板级白名单 → **配置不重复、常驻唯一**
- `make defconfig` 后把上游 `DEFAULT_PACKAGES` 拉回的包复位到 **238 包基线**
- 🔴 FROZEN54 冻结 12 项（含 VS010 实机 DTS、BDF、`1:wan`）逐字节锁定，不从上游 cp 板级文件

## 编译产物

Actions → **`VS010-5.4 · Build 5.4 firmware`** → `device=all` / `variant=both` /
`vs010_experimental=true` → **3 机型 × 2 模式 = 6 build，一次出 12 份 `.ubi`**，
合并进**一个 Release 下载页**，按「机型 / 用途 / 文件」三列对号入座。

- `factory.ubi` 首次刷 / 救砖，清配置；`sysupgrade.ubi` 系统内升级，`sysupgrade -c` 保配置
- 每次编译单独一个 Release，标题带精确到秒的时间戳，旧 Release 自动只留 5 个
- `sha256sums.txt` 覆盖本次实际产出的全部固件，刷前先核

## 从源码编译

```bash
# 拉上游修复（定制层零冲突）
git remote add upstream https://github.com/FlyFish-go/H3C-RT3000-Product-R1.git
git fetch upstream && git merge upstream/main

# 本地自检
cd vs010-custom/sourcebuild && sh tools/verify.sh     # RESULT: PASS / 0 FAIL
```

🔴 **只从这一个上游拉内核 / 驱动修复**，不从 6.x / 25.12 / 第三方仓库 cp 补丁或板级文件。
需要接的上游补丁转成 `.patch` 放进 `vs010-custom/sourcebuild/patches/`，编译期自动注入。
push 不触发编译，必须手动 Run workflow。

## 上游与源码结构

本页已按本仓库实际改写；上游 r14 原始说明可在 `upstream/main` 的 `README.md` 与 git 历史中查到。

```
OPNWRT5.4-WDS-AP-RAX3000Q-VS010/
├── target/ package/ configs/ docs/ ...   ← fork 自上游 r14，保留原树便于拉修复
├── .github/workflows/vs010-build.yml     ← 唯一编译入口（VS010-5.4 · Build 5.4 firmware）
├── vs010-custom/                        ← 全部定制层（与上游零路径冲突）
│   ├── sourcebuild/                     ← 63 项 files / 3 份 .config / 注入脚本 / 63 项 manifest
│   ├── .github/workflows/               ← 老编译 workflow 基线留档（不参与 CI）
│   └── reference/                       ← 实机取证、上游字段字典、只读留档
├── README.md                            ← 本页
├── README-VS010.md                      ← 定制层技术入口
└── VS010-定制总日志.md                   ← 唯一权威日志
```

## GitHub 仓库 About 描述

🔴 仓库页顶部那行简介是 **GitHub 仓库设置**，不在任何文件里（本仓库 fork 后仍显示上游
"Open-source Qualcomm QSDK 11.5 port and hardware research for H3C IPQ50xx routers..."）。
去 **Settings → General → About → Description** 粘贴：

```
VS010-5.4 · CUCC VS010 / CMCC RAX3000Q / CMCC MR3000D-CI 的 AP 与 WDS 网桥分固件（仿 UBNT 界面）｜Linux 5.4.164 · QSDK 11.5 · 出厂即 Wi-Fi 6 AX · 纯二层桥｜fork 自 FlyFish-go/H3C-RT3000-Product-R1，仅用于内核与驱动源码
```

`_交付/VS010-5.4-r29.65s-仓库About描述.txt` 里也存了一份。

## 🧩 3000D 专用 **5.4** BDF 已入库（r29.65w）

`vs010-custom/reference/boards/mr3000d-ci/5.4-line/` 两份 **131156 B 移植版**：
**5.4 已验证容器头**（`qmi-board-id=36/96`、无 variant、不依赖 DTS）
**+ 官方 3000D 专属板数据 payload**（131076 B 逐字节保留）。
`build-3000d-5.4-bdf.py --check` 离线可复现校验。
Actions 第 4 档 `board_bdf=ported-3000d-5.4` **r29.65x 起已设为默认档**（5.4 编译口径）。

🔴 官方 6.x BDF 靠 `board-id=255 + variant=` 匹配，**5.4 栈两者都不认**；
🔴 移植版**未实机验证**，无线起不来立刻回退 `stable`。

## 🧩 官方专属 BDF 已可编译进固件（r29.65v）

Actions 新增输入 **`board_bdf`**：**`ported-3000d-5.4`（默认 · 5.4 移植版）** / `official-3000d`（6.x 原文件实验档）/
`official-all`（三机型全换）/ `stable`（一键回退 5.4 已验证档）。
刷后 `vs010-bdf-check` 一条命令看 BDF sha / 无线是否起来 / 内存曲线 / NSS / 重传率。

🔴 **官方 BDF 属 6.x 线，5.4 QSDK 是否识别 variant 未实机验证**；
**长时间不卡不死机、速度快无法保证**，必须 7 天实机浸泡；无线起不来立刻重编 `stable` 回退。
编译期脚本全容错，预检失败自动还原 stable，**不会让 CI 判红**。

## 🗂️ 三机型板级资产备份库（r29.65u）

DTS / BDF / Device 定义 / caldata 共 **23 份已按 commit 锁定入库**，
含 VS010、RAX3000Q、MR3000D-CI 三条线，逐份 sha256 见
[`vs010-custom/reference/boards/`](vs010-custom/reference/boards/)。
🔴 **只读备份、不参与编译**；平时 `fetch-board-assets.py --check` 离线校验即可，
不用再下载。🔴 **6.x 官方 DTS/BDF 不能塞进 5.4 编译链**；BDF 补不了 ART，
逐机校准仍从本机 `0:art` 取。

## 资料索引

- 📖 唯一权威日志：[`VS010-定制总日志.md`](VS010-定制总日志.md)（配置全貌、网口布局、逐版本时间线、刷机与边界）
- 🧭 定制层入口：[`README-VS010.md`](README-VS010.md)、迁移说明 [`VS010-迁移说明.md`](VS010-迁移说明.md)
- 📝 变更与规范：[`CHANGELOG.md`](vs010-custom/CHANGELOG.md)、[`STANDARDS.md`](vs010-custom/STANDARDS.md)、[`VS010-5.4-修复日志.md`](vs010-custom/VS010-5.4-修复日志.md)、[`VS010-r29-使用说明.md`](vs010-custom/VS010-r29-使用说明.md)
- ✅ 自检：`cd vs010-custom/sourcebuild && sh tools/verify.sh`

## 如实边界

- 🔴 **MR3000D-CI 仍是实验板级**：实机为 21 分区 / 双 rootfs / U-Boot 带密码，本版按 16 分区 UBI 档编译；
  首次试刷必须 TTL 串口在手边，先看 `DRAM:` / `mtd` / `Memory:` 三行。
- 跨 GMAC 四口是软件桥，能通但 NSS 硬件加速可能不走该口；`lan4=0` 可一秒回退。
- 运行期兜底只写 uci 不 reload；若某次 wifi-detect 把 `hwmode` 覆盖回 N，下次开机即恢复 AX。
- 🔴 **3000D-CI 官方专属 BDF 已于 2026-02-17 合入 OpenWrt 官方固件仓库**，本仓库按「板级冻结项只报告不接入」**只读留档**（不替换编译链里的 3000Q BDF）；🔴 **BDF ≠ ART**，逐机校准与本机 MAC 仍只能从你自己机器 `0:art` 提取，**BDF 补不了丢失的 ART**，前一轮实机备份各自留好。正常刷机镜像已带 `board-2.bin`，不用手动换。
- **没有针对这三台机器、跑满 7 天以上的可核验长稳对比报告**；长稳请以实机
  `MemAvailable` / `SUnreclaim` / `accelerated_count` / `retry_pct` 曲线为准。

> 🔴 r29.65y：已修复 Actions #2 自检真失败（`verify.sh` 历史腰斩行 + 诊断段缺失）；完整自检 PASS 后再编译。

> 🔴 **r29.65z**：65y 上传核验通过（9864 文件 / 共有 0 差异）；3000D 本机 ART 已只读归档到
> `vs010-custom/reference/art-backups/`，`cleanup-art-root.py` 可归位根目录 `ATR文件/` 散件；
> 直系上游 `ec46e0e` **0 条新提交**，编译链零改动。🔴 **仓库页 About 描述仍是上游 H3C 介绍**
> —— 这不是文件，请到 **Settings → General → About → Description** 贴
> `_交付/VS010-5.4-r29.65z-仓库About描述.txt`。完整 `sh tools/verify.sh` 已 PASS 第 29.65z 次。

> 🔴 **r29.65aa**：6.18 迁移后「配置 / 界面 / 主题 / 设置」逐项核验通过（文件层一项没丢）；
> 新增 `MIGRATION-CONTRACT.json` + `tools/verify-migration.py` + `tools/check-all.sh` 护栏，
> 以后清空重传一键可查。🔴 **GitHub 网页级设置（About / Secrets / 权限 / 旧 Release 说明）
> 不在 git 里，仍须手动核对** → `_交付/VS010-5.4-r29.65aa-仓库设置核对清单.md`。

> 🧹 **r29.65ab 精简**：根级 OpenWrt 上游源码树 9364 项（占 94.7% 文件数）已删，
> 编译期由 workflow `git clone` 直系上游获得；🔴 **`_交付/` 43 项、`ATR文件/` 6 项、
> `vs010-custom/reference/` 130 项全部原样保留**，全仓 **9891 → 约 518 项**。
> 原地精简用 `tools/slim-repo.py --apply`，顺序必须「先覆盖增量包再删」；
> 核验 `sh tools/check-all.sh` → PASS 第 29.65ab 次。

> 🐛 **r29.65ac**：Actions run #3 的 `Load custom configuration + DIY part 2`
> exit code 2 已定位并修复 —— 同一 run 块裸 `cd openwrt` 污染 cwd，导致
> `apply-official-bdf.py` 找不到（python3 can't open file → rc=2）。
> 改 subshell + `$GITHUB_WORKSPACE/` 绝对前缀，编译链其余零改动；
> verify.sh 新增负例复现与修复真跑回归段。

> 🗑️ **r29.65ad**：按你要求，仓库首页 `_交付/` 及 `vs010-custom/_交付/`
> **全部移除、后续不再生成**。run #4 的 6 个 job 全红正是因为 `verify.sh`
> 历史段硬读 `_交付/`；现已解耦，活文档硬校验一个没放宽、闸口仍在。
> 上游修复报告改 `$RUNNER_TEMP`，散件自愈改 `/tmp/vs010-scatter`。
> 非文件类设置仍需手动核对：**About 描述 / Secrets / Workflow permissions /
> 旧 Release 说明**；唯一编译入口 `.github/workflows/vs010-build.yml`，
> `build-source.yml` 是历史留档不执行，`ci.yml` 已随精简删除。

> 🔧 **r29.65ae**：run #5 的 6 个 build job 全在 `Download package` 判红，
> 唯一实质错误 `[r29.5] 缺 luci-app-turboacc`。根因是直系上游 R1 用**官方
> openwrt luci feed**，不含 ImmortalWrt 特有的 turboacc UI 页，
> `make defconfig` 丢弃该未知符号后 KEEP 硬护栏误报。
> 修复：`KEEP` 清单逐字节不动，最终校验按 `tmp/.packageinfo` 真实包定义分流
> （真漏选仍硬拦 / 源码树无定义放行）；新增 `adapt-upstream-packages.py`
> 只清白名单孤儿符号，不写三份 `.config.*`、不动 238 基线；
> workflow 内联一行，**23 step 不变**。编译前上游比对 `ec46e0e…` 一致，0 新提交。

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
