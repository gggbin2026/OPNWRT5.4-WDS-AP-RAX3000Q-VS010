# VS010-6.18 · 三机型 WDS / AP 分固件
> 🔴 **r29.65bq 口径更正**：本文件是**另一个 6.18NSS 仓库的 README 副本**，
> 在本仓属历史只读留档。**当前仓库（`OPNWRT5.4-WDS-AP-RAX3000Q-VS010`）不编译 6.18**，
> 唯一编译入口是 `.github/workflows/vs010-build.yml`
> （`VS010-5.4 · Build 5.4 firmware` · Linux 5.4.164 / QSDK 11.5）。
> 下方「左侧只有这一个入口 / 6.18 内核 / 6.18NSS 产物」等描述**均不适用于本仓**。


> 新仓，以后只在这里修复、优化、编译。
> 上游：[FlyFish-go/H3C-Magic-NSS](https://github.com/FlyFish-go/H3C-Magic-NSS)（OpenWrt 主线 + 内核 6.18 + Qualcomm NSS 卸载），本仓是它的 fork。
> 命名：`VS010-6.18-Rxx-*`，与 5.4 老仓 `VS010-5.4-*` 区分。

## 这个仓库是什么

一个**精简的 WDS 网桥 / AP 接入点固件**编译仓，不是上游的 H3C Magic 全家桶。

| | |
|---|---|
| 机型 | 联通 **VS010**、移动 **RAX3000Q**、移动 **MR3000D-CI** |
| 用途 | 每台出 **WDS 网桥** + **AP 接入点** 两份独立固件 |
| 一次编译 | `device=both / profile=both` → **3 机型 × 2 用途 = 6 个包**，12 个直链、6 份日志合并 |
| 内核 | 6.18（随上游同步）+ **NSS 12.2-156 + LOW**（256MB 不死机红线，绝不升 12.5） |
| 界面 | **概览 / 常用设置 / 运行状态** 三页统一导航条互访 + LuCI 系统后台，全站一套 UBNT 深色主题；WDS 包只带网桥设置页，AP 包只带 AP 设置页 |
| 出厂无线 | `CN · 28dBm`（802.11ax）；5G `WDS-Z` / `AP-WIFI` **自动信道 + HE160（160MHz）**；2.4G **自动信道 + HE40（40MHz）**；WDS 2.4G 彻底关（不启动） |
| 管理地址 | `http://172.10.10.241/cgi-bin/luci/`，`root / admin` |

定制层全部收在 **`nwrt/`**（约 280 个文件），与上游源码树零路径冲突；根目录除 `README.md`、`README.wds-ap.md`、`UPSTREAM-SYNC.md`、`CHECKSUMS.sha256` 外都是上游源码。

## 🔴 刷机前必读

- **本机不发 DHCP**：电脑「自动获取 IP」拿不到地址，会误以为「网口不通」。手动设 `172.10.10.x / 255.255.252.0` 才能 ping 通 `172.10.10.241`。四个 RJ45 平级，随便插。
- **留另一个系统槽**作退路；首次刷 factory **别勾「保留配置」**；**别 `apk upgrade`**（会把固件搞坏）。
- **VS010 TTL 是 1.8V**，3.3V 模块必须加电平转换，禁止直连。
- **MR3000D-CI 的 U-Boot 是 `config@mp03.3-m1`**，与另两台的 `mp02.1` **不能混用**；它**有专用 BDF 实体文件**（2 份 131188 B，`QCA-ATH11K-BOARD` 魔数正确），但**上游标注无实机测试、caldata 仍用 `ath11k_patch_mac`**，射频能否起来未验证。
- 测试版，**没做过 7×24 长稳测试**；长稳请跑几天看 `free`、`dmesg | grep -iE 'oom|killed|reset'`。

刷机步骤、逐口验证、开机回读见 **`nwrt/docs/刷机与验收.md`** 与 `README.wds-ap.md`。

## 编译

**Actions → 「Build WDS / AP 分固件（本仓定制 · 6.18NSS）」→ Run workflow**（左侧只有这一个入口，push 不触发编译）。

- `device=both` / `profile=both` → 一次三台 6 个包
- 点名 `vs010` / `rax3000q` / `mr3000d-ci` → 只出该机型 2 个包

编译前会自动做三件事（R84 起）：**比对上游 HEAD → 有更新就吸收内核/驱动/板级修复 → 跑上游修复红线体检**，任一不过直接停编。下载页与构建日志会写明本次对齐的上游 commit。

## 上游同步与精简

```sh
sh nwrt/scripts/sync-upstream.sh --check      # 只看上游有没有新提交 / 红线是否还在
sh nwrt/scripts/sync-upstream.sh --merge      # 吸收上游修复 + 更新 PIN + 门禁
sh nwrt/scripts/prune-unrelated.sh            # dry-run 看可删清单
sh nwrt/scripts/prune-unrelated.sh --apply    # 真删：无关平台 + 杂项，幂等
sh nwrt/scripts/ci-gate.sh                   # ✅ 20/20 PASS 才 push
```

同步走**文件级**（不 `git merge`），所以不会和 `nwrt/`、根 README、精简清单打架；每次同步后会自动重跑精简，仓库始终干净。详见 `UPSTREAM-SYNC.md`。

## 每次修改的大原则（固化在 `nwrt/docs/VS010-6.18-修改大原则.md`）

系统精简 · 速度快 · 不死机 · 长时间有线无线无死机 · 内存与 CPU 不暴增 · 三套仿 UBNT 界面 · 注入配置不重复且**首次启动就生效** · 编译代码精简 · 日志合并精简 · 重要提示**标红** · 🔴 必须提示「网口 ping 不通」的真实原因（本机不发 DHCP）· 命名 `VS010-6.18-Rxx` · 可随时拉上游内核/驱动修复。

## 目录速查

| 路径 | 用途 |
|---|---|
| `nwrt/files*` | 注入固件的配置、UBNT 主题、WDS/AP 页面、开机脚本 |
| `nwrt/config/wds-ap.fragment` | 第 4 个 `.config` 片段（最后覆盖，精简 + 三机型无线包） |
| `nwrt/scripts/` | 门禁、注入/回读、上游同步、精简、下载页生成 |
| `nwrt/docs/` | 刷机验收、大原则、**唯一一份**合并修复日志 |
| `.github/ci/ipq50xx/` | 上游 3 个 `.config` 输入（**不能删**） |
| `.github/workflows/build.yml` | 唯一编译入口 |

> 上游原始技术文档见上游仓库 `README.ipq50xx.md` / `README.upstream.md`；本仓首页只讲我们自己的固件。

## 仓库体积（R85 实测）

GitHub 显示 **296.8 MB**，其中工作树只有 74.78 MB（R84 精简后 42.18 MB），**剩下约 222 MB 是 73,488 条上游 commit 的 `.git` 历史**。
🔴 删工作树文件不会让这个数字变小 —— 历史里还存着那些 blob。

```sh
sh nwrt/scripts/prune-unrelated.sh --apply    # 页面文件数 11,611 → 5,420（保编译、保刷机资料）
sh nwrt/scripts/compact-repo.sh               # 看体积体检，0 改动
sh nwrt/scripts/compact-repo.sh --apply --yes-i-understand   # 压历史，地址不变
```

详见 `UPSTREAM-SYNC.md` 的「仓库体积」一节。

## R86 · 本仓只留定制层，编译直接拉上游

🔴 **这次可以清空仓库了** —— 因为编译树不再来自本仓。

| | 改前（R79~R85） | 改后（R86） |
|---|---|---|
| 编译树 | 第二次 checkout 拉「本仓自己」到 `openwrt/` | 第二次 checkout 拉 **FlyFish-go/H3C-Magic-NSS:h3c-magic** 到 `openwrt/` |
| 本仓要存什么 | 11,340 个上游源码文件 + `nwrt/` | **只有 `nwrt/` + workflow + 说明**（约 282 文件 / 5 MB） |
| 上游修复怎么进 | `git merge upstream` 或编译前 tarball 同步 | **每次 Run workflow 自动用上游最新** |
| `.github/ci/ipq50xx/*.config` | 必须留在本仓 | 来自 `openwrt/`（上游树自带），本仓不用留 |
| 仓库体积 | 296.8 MB（含 73,488 条历史） | 精简 + 压历史后约 **5 MB** |

编译前 `upstream-preflight.sh` 仍会比对上游 HEAD、写对齐报告、跑 🔴 红线体检（NSS 12.2+LOW / RAX3000Q caldata / 三机型板级），上游改坏了直接停编。`source_ref` 填 commit 可锁定复现；留空就跟进上游最新。

```sh
# ① 解压覆盖 R86 包（build.yml 已改为拉上游）
sh nwrt/scripts/ci-gate.sh                                   # ✅ 22/22
git add -A && git commit && git push
# ② 🔴 现在才允许清：把 fork 整树清成纯定制层（带防呆，workflow 没改会拒绝）
sh nwrt/scripts/slim-to-custom-layer.sh                     # 看清单
sh nwrt/scripts/slim-to-custom-layer.sh --apply --yes-i-understand
# ③ 压掉 73,488 条上游历史（地址不变）
sh nwrt/scripts/compact-repo.sh --apply --yes-i-understand
# ④ Actions → Run workflow（both/both 一次三台 6 包）
```

🔴 **顺序别反**：必须先传 R86 包再清源码树，否则编译必挂（脚本会拦你）。刷机红线不变：留另一个槽、VS010 TTL 1.8V、首次别勾保留配置、别 `apk upgrade`、本机不发 DHCP。


## R91 · 概览页回归 + 三页互访（分固件口径不变）

老仓 5.4 的三个独立页面（`/ubnt/` 概览、`/bridge/` 网桥、`/ap/` AP）在 6.18 仓
R67 分固件 + R69 单入口主题改造后变成「WDS 包一个设置页 / AP 包一个设置页 + 运行状态页」。
**R91 把概览页加回来**，作为 LuCI 视图 `admin/nwrt/overview`：

```
📊 概览   ⚙ 常用设置   📈 运行状态   🔧 系统后台
   └── 三页顶部同一条导航，点开互访；全站仍只有 /cgi-bin/luci/ 一个入口、一套登录
```

- 概览页只读：KPI 四卡（设备名 / 运行 / 内存 / NSS 固件）、无线射频出厂值、
  纯二层上行拓扑、网口 carrier、流量卡、🔴 ping 不通标红提示。
  整页只 1 次 `nwrt-status-snapshot`，其余用 `io.open` 内建读，零 fork、零写入、零常驻。
- 导航条样式只在 `cascade.css` 写一处，三页共用；手机竖屏横向 pill 滚动不隐藏。
- **WDS 固件仍只带网桥设置页、AP 固件仍只带 AP 设置页**（`switch.htm` 模式切换页继续不生成）；
  概览 / 运行状态 / 控制器 / 主题放在公共层，两固件共用。
- 6 包产物、16 步编译链、`cfg-rev=4` 首启注入、auto/HE160/HE40、NSS 12.2-156+LOW 一字未动；
  `build.yml` 只加 7 行镜像回读断言。`ci-gate` 26/26 → **27/27**。
- 刷完跑 `nwrt-factory-check`，[5] 会报「概览视图 / 三页导航条 3/3」；
  本地 `sh nwrt/scripts/verify-rootfs-map.sh wds vs010` 打印 69 文件 + 12 链接全树。
