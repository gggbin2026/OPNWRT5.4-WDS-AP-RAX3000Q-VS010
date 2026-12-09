# VS010-5.4 · WDS / AP firmware (UBNT-style UI)

**Not** the H3C Magic RT3000 / RW3000 / NX30 firmware. This repository is a fork of
`FlyFish-go/H3C-RT3000-Product-R1` (r14) **only for its Linux 5.4.164 / QSDK 11.5 kernel
and driver sources**; it builds AP and WDS-bridge firmware for three boards:

| Board | Vendor | RAM | Status |
|---|---|---|---|
| CUCC VS010 | China Unicom | 256 MiB | real-hardware FDT custom layer |
| CMCC RAX3000Q / QY | China Mobile | 256 MiB | upstream 5.4 DTS, byte-identical |
| CMCC MR3000D-CI | China Mobile | 512 MiB | 🔴 experimental, TTL serial required |

- 3 boards × 2 modes = **6 independent firmware images**; 12 download files (factory / sysupgrade per image).
- Linux **5.4.164** / QSDK 11.5 / OpenWrt 21.02 / 32-bit arm / Wi-Fi 6 AX out of the box.
- Pure layer-2 `br-lan`, four RJ45 ports, NSS/ECM offload, zram swap, single `vs010-tick` daemon.
- Three UBNT-style interfaces (portal / AP / bridge / system backend), 238 packages, 63 injected files
  applied once at first boot. No third-party app plugins are built.
- 🔴 DHCP server is permanently disabled in all modes: set your PC to static
  `172.10.10.10` / `255.255.252.0` / gateway `172.10.10.241`, then open `http://172.10.10.241/`.
- 🔴 If one RJ45 port cannot ping, try another port, then `echo 0 > /etc/vs010/lan4` to fall back.
- 🔴 Never cross-flash boards; AP and WDS are fixed per image and cannot be switched in the UI.

Full Chinese documentation: [README.md](README.md) · [VS010-定制总日志.md](VS010-定制总日志.md)
Build: Actions → `VS010-5.4 · Build 5.4 firmware` → `device=all` / `variant=both`.
Upstream fixes: only from `FlyFish-go/H3C-RT3000-Product-R1`, compare before every build.

---

## r29.65af · Build failure root-fix and full-repo preflight (Actions run `47589677325` / `f723b8415d`)

Run #6 spent 68 minutes; `meta` succeeded but **all six build jobs stopped at `Download package`** with three broken dependencies (`wget-ssl`→`libpcre`, `curl`→`libcurl`, `kmod-qca-nss-ecm-standard`→`kmod-br-netfilter`). Root cause: after switching to the direct upstream `FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e`, `make defconfig` selects dependencies automatically, but `restore-package-baseline.py` (added in 65q) reset every `CONFIG_PACKAGE_*=y` outside the 238-package baseline, deleting those dependencies too.

Fix: `restore-package-baseline.py` now preserves the unconditional `+name` dependency closure from `tmp/.packageinfo` plus `ensure-deps.sh` pins; a new `close-deps.py` only adds missing dependencies (idempotent, never exits non-zero); the root workflow calls it inline (still 23 steps); `MIGRATION-CONTRACT.json` hash synced (still 211 items); `verify.sh` gained an r29.65af section with an offline step-18 replay (rc=0), an old-logic negative case (rc=1) and anti-drift checks.

Full-repo audit against the upstream baseline: 477 blobs byte-identical, 57 sh / 38 py / 3 yml files syntax-clean, all 40 workflow `sourcebuild/...` references resolvable, manifest 63/63, 3×238 packages, contract 211, board backups 30, ART 6, zero `_交付`. Upstream confirmed `KERNEL_PATCHVER:=5.4`, `LINUX_VERSION-5.4:=-qsdk-11.5.0.5`, official luci feed.

Honest limit: file-level audit only; no real `make`, no device flash. Compile success is judged by the Actions run; long-term stability / no OOM / throughput require a 7-day soak test on hardware.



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

---

## 🔴 Current defaults (r29.65ay — overrides all historical sections below)

| Item | Now | Old wording below |
|---|---|---|
| BDF build mode | **`vs010_signal_bdf=per-board-5.4`** (default, no input needed) | `board_bdf=ported-3000d-5.4` |
| Per-board | Each of the 3 boards uses its own **5.4** DTS + BDF, zero 6.x payload | 3000D-only 6.x port |
| Rollback | **`vs010_signal_bdf=false`** → byte-identical to r29.65at | `board_bdf=stable` |
| TX power | **1–30 dBm full dropdown + auto**, factory default **28 dBm**, `user.cfg` is the single source of truth, applied on save, never reverted | text input / `txpower=auto` |
| Boot LED | Green `on`, red `off` on all three DTS | — |

`board_bdf` still exists for legacy experiments, but `vs010_signal_bdf` takes priority unless set to `false`.
`uci option txpower` is a **requested** value; actual `iw dev` txpower is clamped by BDF power tables,
regdomain and per-unit caldata (historical real-device readings: 25 / 24 dBm).
