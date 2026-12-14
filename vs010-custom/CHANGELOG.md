# 变更记录
> 📦 **归档声明（r29.65k 迁移）**：本文件为历史流水档案，**唯一权威日志见仓库根 [`VS010-定制总日志.md`](../VS010-定制总日志.md)**。
> 保留原文是因为 `verify.sh` 有硬断言直接读取本文件；以后改文案请先跑自检。
> 内核唯一口径：Linux 5.4.164。


> 本仓库于 **2026-11-27** 按 r25 重整为**单线自包含全能包**：清空仓库后解压即用。
> 历史增量包（r1~r24 的各种 zip / md）不再保留，历史结论已并入下列文档。
> 验收基线见 `STANDARDS.md`，实机参数见 `reference/vs010-oem/VS010-实机参数.log`。

| 版本 | 关键内容 |
|---|---|
| **r29.59 补记** | **同栈文件全量离线留档 + 全仓体检**。用户追加「把有用的 BDF 等文件都拷到咱仓库，省得去抓取」「完事再核验仓库里所有文件，看还有没有别的不能编译 / 无线有线不能启动的问题」。① `sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/` 从 9 份扩到 **20 个短路径文件（含 19 MiB 源包）**：**一个 19 MiB 原始源包**（内含完整 11252 条目全树，本地 unzip 还原）+ 20 个短路径平铺文件（8 份 IPQ5018/QCN6122 BDF 含 `cmcc_rax3000q`/`h3c_rt3000`/`redmi_ax3000`/`xiaomi_cr881x`、2 份 Makefile、**355 个** `all-ipq50xx` ath11k/mac80211 补丁、33 份 ipq50xx base-files 含 `10-ath11k-board_id`/`98-hwd-wireless`/`99-rt3000-wifi`、**13 份 DTS/DTSI** 含 `ipq5000-rax3000q.dts`/`ipq5018.dtsi`、官方 caldata/netifd/sbin-wifi、`configs/h3c-magic.config`、硬件研究与 BUG_BACKLOG、BDF 生成/自检工具）+ **20 MiB 原始源包 `H3C-RT3000-Product-R1-main.zip`**（sha 记录）+ `MANIFEST.sha256`（17 行根目录 + 426 行源包精选条目校验）+ `文件清单.md`。以后 `unzip` 本地源包即可还原整棵树，**不用再联网抓**。② 顺手把机器狗最后一层数据残留清干净：`vs010-mode` 不再写 `wdsdog.main.*` 并 `rm -f /etc/config/wdsdog`；CGI `bridge` 的对端 IP 改从 `ip neigh` 按 WDS 对端 MAC 解析（`peer_ip`/`peer_ping_ok` 前端字段不变）。③ 新增 `sourcebuild/tools/full-audit-r29.59.py` 可复跑体检（盘点 / 全量 sh·py·js·内联 JS·JSON 语法 / Lua 静态粗检 / manifest 对账 / 模拟 #12 Assemble / 编译链 / 无线链 / 有线链 / 机器狗悬空引用 / 文件卫生），报告 `docs/r29.59-全仓核验报告.md`。🟢 编译链零改动，**必须重编重刷**。 |
| **r29.59** | **抓同栈现成文件一次对齐 + 机器狗彻底删除**。用户给了 `FlyFish-go/H3C-RT3000-Product-R1`（QSDK 11.5 / OpenWrt 21.02.7 / **Linux 5.4**，IPQ5018+QCN6102，r14 修了「中继 STA 连上级后本机 5G 起不来」，四种主板实机双频正常），要求别再修修补补、用它的文件/代码/BDF/工作逻辑把 010 无线修好，并保留我们的界面与配置；机器狗都没了，界面别再显示、涉及机器狗的都删。① 🔴 **BDF 逐字节实证**：同栈 `board-cmcc_rax3000q.ipq5018/.qcn6122` 与我们 `board-cucc_vs010.*` **0 字节差异**（body sha `3535a9dc…`/`6d6ca706…`，`@493=0x05/0x03`）——用户说「3000Q 无线能正常启动」得到同栈实机佐证，**BDF 本来就是那份，不用换**；同栈 `board-h3c_rt3000.*`（`@493=0x06`）是别板档，不搬。② 9 份同栈文件只读取证（`sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/`）：官方 `11-ath11k-caldata`（带路径 FIRMWARE + raw extract + 0:ART @0x1000/@0x26800 各 0x20000，官方 case 无 `cucc,vs010` → 我们补 12-* 逐行同构）、`sbin/wifi`（`wifi_reload()` = `ubus call network reload` + `wifi_reload_legacy` 两步，第二步下发驱动才是 Q6 重解析 BDF 的重启元凶，印证 r29.58 只取第一步）、`05_hwd_caldata`/`05_rt3000_c_caldata`（preinit dd 工作方式）、`ipq-wifi.Makefile`（board-2.bin 装到 `ath11k/IPQ5018/hw1.0/` 与 `ath11k/qcn6122/hw1.0/`）、`110-ath11k-boot-without-caldata.patch`（串口裸名 `caldata.bin` 来自 `ATH11K_DEFAULT_CAL_FILE` 宏打印，不是 hotplug 的 `$FIRMWARE`）、两份 BDF、`configs/h3c-magic.config`（选包对照，我们已有 `CONFIG_PACKAGE_ipq-wifi-cucc_vs010=y`）。③ `12-vs010-caldata` 对齐同栈官方写法，dd 兜底照抄同栈参数（IPQ5018 `bs=4096 skip=1 count=32`、QCN6122 `bs=2048 skip=77 count=64`）并补 `0x46800` PD2 候选。④ **机器狗（旧守护插件）彻底删除**：删 `etc/init.d/vs010-watchdog` + `usr/sbin/bridge-watchdog`、manifest 62→60、清掉 `vs010-luci-fix`/`vs010-mode` 里的 disable 调用、LuCI `vs010_setup.lua` 的 4 个 watchdog 枚举、`vs010.lua` 控制台守护段、3 个 CGI 的 watchdog 字段/文案、7 个界面（2 源码页 + 4 demo + setup.js）的守护卡片/提示，**界面与配置一字未删**；`ubus call system watchdog {"stop":true}` 保留（那是 procd 硬件 WDT，防 panic 后复位，不是机器狗）。⑤ verify r29.59 段（同栈 BDF 逐字节断言 / caldata 同构 / 机器狗全清零 / 语法）/ STANDARDS 第五十九节 / 修复日志（3000Q→010 逐项比对 + SSH 清单）。🟢 `.config`/BDF/DTS/`1:wan`/rc.d 链接/网页配置零改动，**必须重编重刷**。 |
| **r29.58** | **实机三现象一次修完（借 6.18 的 netifd 工作方式）+ LuCI 500 + caldata 漏匹配**。用户实机：010 刷 010 固件有线正常、无线不启动、点按钮未保存就自动重启、LuCI 登录后 `vs010.lua:21 attempt to call upvalue 'cur_mode' (a nil value)`；无 TTL 可 SSH。① 🔴 **重启根因闭合**：`vs010-wifi-safe-reload.sh` 的守卫只防「Q6 已崩」，健康时反而放行 `/sbin/wifi reload` → Q6 重新解析 BDF → `phyrf_bdf.c:6245` 断言 → panic 复位；r29.57 新补的 `S98vs010-nss-wifi` 开机调它 → 无线起不来、之后点任何按钮再崩。借 6.18 `package/nss/nss-tools/files/nss-wifi-netifd.hotplug` 的工作方式：**只用 `ubus call network reload` 让 netifd 重读配置，绝不碰 wifi 驱动**；守卫正常路径改掉，全仓禁止可执行的 `/sbin/wifi reload` / `wifi down` / `wifi up`。② 新增 `etc/init.d/vs010-wifi-bringup`（START=99 + rc.d 链接）：等 phy 出现 → 清 `/tmp/luci-indexcache.*` → `ubus call network reload` → 较新 netifd 才有 `network.wireless retry`（存在性检查，21.02 静默跳过），搬的就是 6.18「射频晚于 netifd 注册导致 Wi-Fi 起不来」的修复。③ **LuCI 500**：`vs010.lua` 的 `index()` 改为内联读 mode，不依赖 local upvalue；`cur_mode` 改模块级函数。④ **caldata 漏匹配**：5.4 QSDK QMI 请求裸名 `caldata.bin`/`caldata_1.bin`，r29.52 只匹配带路径名 → 从没生成过；现在两种名字都认、一次写全 4 个候选路径、保留 raw extract（6.18 `cmcc,rax3000q` 实证 MAC patch 会触发 Q6 `phyrf_reset.c` 断言）、加 dd 兜底不依赖 `caldata.sh`。⑤ 6.18 只读取证 4 份文件 + BDF 逐字节实证（6.18 的 VS010 BDF `@493=0x06` 与 3000Q `@493=0x05/0x03` 差 660/2220 B，咱 5.4 用的就是 3000Q 那套 → **不搬 BDF**，避免请回重启循环）。⑥ manifest 61→62、workflow rc.d 补 `99:vs010-wifi-bringup`、verify r29.58 段（双入口真跑 / 负例 / 6.18 原理断言 / SSH 诊断清单）、STANDARDS 第五十八节。🟢 **编译链 .config / BDF / DTS / 1:wan 零改动，必须重编重刷**；刷后先跑修复日志里的 SSH 诊断清单确认无线状态。 |
| **r29.57** | **全链路核验后的 2 处修复（改了 workflow，产物有变，必须重编重刷）**。用户要求「再核验一下仓库，别老编译失败了」；本轮不再只跑 #4 的 `verify.sh`，而是在线上等价树（309 非备份文件 + r29.56 补丁、全 `100644`、剔除 2 张可选展示图）按 26 个 step 顺序做全链路预演：#4 verify / #5 备份解析 / #7 DIY part 1 双入口 / #9 vendor / #12 Assemble+PYREWRITE / #13 caldata 槽 / #15 DIY part 2 / #16 ensure-deps+protocols+prefetch / #18 时间注入 / 权限抽查，除沙盒环境差异外全 rc=0。语法层全绿：12 `.sh` `sh -n`、13 `.py` `py_compile`、3 `.lua` 无 Python 字面量、5 `.js` `node --check`、workflow YAML 真解析、13 JSON、`vendor/dl` 与 Argon `MANIFEST.json` 52 项 sha256 全符。🔴 **找到真问题**：`workflow:251` 的 rc.d `for pair` 只有 4 个，而 manifest 有 10 个 init.d；`vs010-lowmem`(START=97，`sysctl -p` 低内存档) 与 `vs010-nss-wifi`(START=98，关 flow_offloading + NSS 安全补救) 都是 `USE_PROCD=0` 的一次性脚本、**全仓无任何别处调用**（`vs010-nss-check` 只提示手动 start）、无 enable 无 S 链接 → 刷机后 r29.41 低内存档与 r29.54 加速护栏**完全不生效**。补 `97:vs010-lowmem 98:vs010-nss-wifi`（共 6 个）；其余 6 个是 helper（3 个 `start()` 明写由 tick 调度、watchdog 已永久停用），护栏禁止误加。② 预演时 `install -m 644` 对 `openwrt/files/etc/bridge.conf` 在沙盒 overlay 稳定报 `Operation not permitted`（与 r29.19 修 `cp -a` 同类；历史 CI 成功轮用同段代码跑绿，非 CI 故障），改成语义等价的 `cp` + `chmod 644` 消除环境差异。`verify.sh` 加 r29.57 段：真跑 #12 全链路（61 文件 / 6 个 S 链接 / 两级 `etc/hotplug.d/firmware/*` 被 case 匹配并 chmod / 模板重写 6 个零残留 / CSS 合并 / mode+banner）、负例删链接或 install 回潮必被拦、冻结基线 workflow sha 更新为 r29.57 版其余 11 文件仍与 r29.54 逐字节一致。同步 STANDARDS 第五十七节（加 init.d 三处同改纪律 + 6 helper 白名单）、修复日志 r29.57 章节。`sh verify.sh` **PASS 第 29.57 次 / 0 FAIL**。🟢 已核的非阻断项：`vs010_experimental` 默认已是 `true`（`device=all` 不会跳过 VS010）、cache 单文件 path 与 vendor 槽不匹配但零外网装配已覆盖、OEM 实验档默认 `false` 且改 DTS 在 preflight 之后。🔴 **线上 HEAD 仍是 `9c5c0ff6`（r29.55），r29.56 补丁尚未推送** —— 本累积补丁直接覆盖即可同时带上 r29.56 + r29.57，别只推一个。 |
| **r29.56** | **修 #20「DIY part 1 自检自拦」——不是编译失败，`make` 一行没跑**。用户贴 `https://github.com/gggbin2026/WDS-AP-5.4-VS010-RAX3000Q/actions/runs/46556018023/job/142331186138`（#20，`9c5c0ff6`）：#7 `DIY part 1 (before feeds update)` 三条 error → `[preflight] VS010 注入自检未通过，已停止编译` / `[preflight-VS010] board.d 仍生成 wan 口（要求全 LAN）`；`dtc 预编译未通过` 只是 `::warning::`（源码树未齐软检查），Node.js 20 是 runner warning，均非根因。🔴 **根因是规则打架**：`preflight-vs010.sh` ④ 段还是 r29.6 的「要求全 LAN 无 WAN」（`grep -q ':wan' && fail`），而 r29.50 按用户实证「010 刷 3000Q 固件有线能启动」已把 `board-vs010.inc` 的 `1:lan:4` 对齐成 3000Q 原生 `1:wan` —— 注入源改了、护栏没跟着改。调用链有**两个独立入口**：`diy-part1.sh:15` 与 `inject-vs010.py:60-67`（#20 挂在后者）。**认账**：上一轮上传核验只核了 #4 `Initialization environment` 的 `verify.sh`，漏了 #7 这个独立入口，所以本地 `RESULT: PASS 29.55` 但 CI 仍红。修法：preflight ④ 段改成逐字段同源断言（必须 `"1:wan"`、不许残留 `:lan:4`、`6u@eth1/3u@eth0/2:lan:1/4:lan:2/5:lan:3` 全在位）；`verify.sh` 加 r29.56 段 —— 用仓库真实 `kkstone/ipq-wifi.Makefile` 骨架构造最小 fake 源码树，**真跑** `inject-vs010.py`（内含 preflight）与 `diy-part1` 第 15 行独立调用，两路 rc=0；负例 A 用旧 preflight 跑当前树**精确复现 #20 原文 rc=1**、负例 B `1:wan` 回退 `1:lan:4` → 拦「缺 1:wan」rc=1、复原 rc=0；静态断言禁止「要求全 LAN」/「见 wan 就 fail」回潮；12 个编译链/运行期文件与 r29.54 逐字节一致（preflight 不在冻结表内，是本轮唯一改动）。同步 STANDARDS 第五十六节（双入口纪律 + 三处同改护栏）、修复日志 r29.56 章节、preflight 头注释。`sh verify.sh` **PASS 第 29.56 次 / 0 FAIL**。🟢 **编译产物零改动，但必须重新 Run workflow 才会走新护栏**；`vs010_switch_oem` 保持默认 `false`（3000Q 实证档）。 |
| **r29.55** | **纯文档勘误，编译链与运行期脚本一字未动、不用重编**。用户指出上一条清单结尾那句「凭 6.18 的 IPQ807x 数值硬套 5.4」是读串了：6.18 参考源就是 IPQ50xx / IPQ5018，README 982 行 `Four IPQ5018 boards on this branch have 256 MB`、994–997 行 `QSDK MP_256 values on an IPQ5018`（按 `qcom,ipq5018` compatible 门控）；997–999 行的 `IPQ807x ap-ac02` 是**之前发的、被修掉的旧 profile**（两位数字写反、4096-buffer Wi-Fi pool 正是 OOM 元凶）。✅ 用户是对的，错句在对照文档里立【作废】存照并全仓检索确认从未落盘到任何文件。正确口径改为两条硬差异：**位宽** —— 5.4 `.config.vs010:46` `# CONFIG_TARGET_ipq50xx_aarch64 is not set` 是 32-bit arm，6.18 是 arm64，README 1003–1005 自述 64-bit 单 payload 2368 B→kmalloc 4096，是 32-bit 两倍；**NSS 固件** —— 5.4 用 `qca-nss-fw-ipq50xx-retail`（QSDK 11.5 闭源），6.18 用 12.2-156 / 12.5-210，FW 侧 buffer 回收行为不同。结论：**同 SoC 同 256 MB 原理可迁，`n2h_high_water_core0` / `n2h_wifi_pool_buf` / `extra_pbuf_core0` 三个 sysctl 在 5.4 vendor `nss_n2h.c`（1679/1700/1714）已核实存在，该补「设 pbuf 上限」这个动作；但数值不照抄 800000/16336，按实机 `drv_nss_skb_count` 三段采样定**。`coherent_pool=512K`（需配套 patch 0828）/ `nss_region 8 MiB` / `fw-memory-mode=<2>` 维持不搬。同步：对照文档表格第 76 行 + r29.55 章节 + 6.12 行动建议清成通用留档口径；STANDARDS 第五十五节第 9 条「跨内核数值纪律」；移植清单 151 行 FW 限定；修复日志 r29.55 章节；`verify.sh` 加 r29.55 段（README 原文逐行断言、32-bit 证据、11.5 vs 12.x、负例注入错句必被拦、238 包 / 61 项 / 8 开关 / BDF / 1:wan / make / 时间 / 常驻防漂移）。`sh verify.sh` **PASS 第 29.55 次 / 0 FAIL**。🟢 未做：`drv_nss_skb_count` 三段采样脚本这轮**不夹带**，等用户一句话单独出。 |
| **r29.54** | **按用户澄清动手修 5.4：比对 6.18 是为取「工作原理」，把 3000Q / VS010 两台无线有线修正常并在正常之上把加速做成可验收；6.12 线已弃用，只修 5.4**。① 认账 r29.53 只留档没落地。② 从 6.18 抽出三条原理并落到 5.4：**加速必须用 ECM `accelerated_count` 打流前后对比验，模块加载不算**（5.4 vendor 源码实证 `ecm_init.c:126` / `ecm_nss_ipv4.c:1086` / `ecm_nss_ported_ipv4.c:1998` / `nss_stats.c:413` / `nss_wifili_strings.c:300`，路径与 6.18 主线完全同款）；**NSS core 必须先 ready 再挂 Wi-Fi 数据面**（6.18 的 `ath11k_nss_setup()` + `nss` START=19 先 arm）；**软件 flowtable 会抢 NSS 路径**（6.18 首启清 `flow_offloading`）。③ 新增 `usr/sbin/vs010-nss-check` 一键验收：[1] 无线（2 phy / txpower≈25/24 / caldata 131072 B / board-2.bin / dmesg `qmi caldata downloaded` + phyrf 断言）、[2] 有线（`1:wan` / ART 分区 / 端口 up）、[3] NSS core + `strings/wifili` + `Created a NSS virtual interface`、[4] ECM 加速计数器（打流前后对比）、[5] flow_offloading 与 256MB 档；纯只读，两台通用。④ 新增 `etc/init.d/vs010-nss-wifi`（START=98）开机护栏：关软件 flow_offloading（预防用户后装插件）、NSS 已挂**零动作**、缺 wifili 且两 phy 在时**复用 r29.41 Q6 安全守卫只补救一次**（`/tmp` stamp 每次开机清空，绝不 rmmod / 不自己 reload / 不触发 Q6 重解析 BDF）。⑤ 🔴 修 `usr/sbin/vs010-wifi-check`：r29.44 之后它还按**原厂闭源 cnss2 栈**写期望（phy#2/phy#3、ath0/wifi0、bdwlan.b10/b60），会把正常的两个 phy 误判成故障；改成开源 ath11k 现状（phy#0/phy#1、wlan0/wlan1、board-2.bin 131156 B、`qmi caldata downloaded`）并指向新验收。⑥ `files.manifest` 59→**61 项**（两个新脚本已在 workflow chmod 755 规则内）；`verify.sh` 全量真跑（fake debugfs/sys/iw/dmesg/uci/lsmod 全绿场景、删计数器判红、低 txpower 判红、护栏两场景+stamp 幂等、phy<2 绝不补救、8 个 NSS 编译开关防漂移），RESULT 升第 29.54 次。⑦ **6.12 线已弃用**：对照文档 / 移植清单 / 槽 README 里针对旧仓库的行动建议统一改成「任意分支通用禁令」，历史检索取证保留作事实记录，本轮起不再产出针对 6.12 的建议。🟢 **`.config` 238 包 / 8 个 NSS 开关 / BDF / DTS / `board.d 1:wan` / make / 时间 / LED / 低占用 / 常驻 1 个 全部零改动**；r29.52 的 caldata hotplug 与 r29.44 BDF 继续生效，加速是「在正常之上」补验收与护栏。**必须重编重刷**（新增运行期脚本）；刷后 `vs010-nss-check` 应 🔴 0，打流后再跑看 `accelerated_count` 增长。 |
| **r29.53** | **接入 6.18 主线 NSS 参考源，只固化实证与护栏，编译链零改动**。用户贴 `FlyFish-go/H3C-Magic-NSS`（OpenWrt main / 内核 6.18 + Qualcomm NSS offload，pre.8 支持 `cucc_vs010` / `cmcc_rax3000q`，「已编译成功、无线带加速」），要求参考后修咱的仓库文件。① 核实：该仓库 CI 配置齐全、有 `Device/cucc_vs010` / `Device/cmcc_rax3000q`；但 README 自己写 pre.8 新增机型「都没有实机测试（VS010 有群友在用，日常使用正常）」且是测试版，最新 commit 正是 RAX3000Q 双 radio 起不来的现场修复。② 🔴 **纠正预期**：6.18 的「无线带加速」是 NSS wifili offload，**我们 5.4 QSDK 本来就有**（串口 `qca-nss0.bin 781856 B` / `nss_wifi_meshmgr_init_module` / `wlan0,wlan1: Created a NSS virtual interface` / `ECM init`）→ 一个包都不用补；6.18 的 DTS / hotplug / `ipq50xx.mk` / `.config` 属上游 stmmac+DSA 另一套栈，**一律不得照搬**。③ 🟢 **最有价值的实证**：最新 commit `1ccf836`「load the caldata unchanged」—— `ath11k_patch_mac` 改写 cal blob 的 `0x0e-0x13`，在这块 AP-MP02.1 板上属于 **RF tables**；ART 无 MAC 时写入 `ff:ff:ff:ff:ff:ff` → Q6 `phyrf_reset.c:1191` 断言 → `wmi unified ready -110` → 重启循环；修法只有 `caldata_extract`（2.4G `0x1000` / 5G `0x26800` 各 `0x20000`）。**从侧面印证 r29.52 的 raw extract 是正确方向**，并补上了「除 BDF `@493` 结构字段外，caldata 的 `0x0e-0x13` 也不能动」这一机理。如实记录：6.18 的 `cucc,vs010` case **仍带 MAC patch**（只改了 `cmcc,rax3000q`），我们不跟它一致。④ 🔴 **给 6.12 分支的直接提醒**：用户 6.12 仓库 `calfix/hotplug/12-vs010-rax3000q-caldata` 给 `cucc,vs010` 加了 `ath11k_patch_mac` + `ath11k_remove_regdomain` + `ath11k_set_macflag`，按同板实证有踩 RF tables 的风险，建议改 raw extract。⑤ 落地：`reference/upstream/flyfish-h3c-nss-6.18/` **只读留档** 8 份文件（README.ipq50xx.md 72 KB / VS010 DTS / ipq50xx.mk / 11-ath11k-caldata / commit patch / 3 份 CI config）+ 只读说明；新增 `docs/porting/VS010-6.18主线NSS实机对照.md`（能借鉴 / 不可照搬 / 6.12 路线图 / 跨栈互证）；`12-vs010-caldata` 头部补实证注释与「分区名大小写」说明（**逻辑一字未改，仍 raw extract**）；移植清单追加 r29.53 章节；槽 README 补 6.12 calfix 警告；STANDARDS 第五十四节「跨内核参考纪律」；`verify.sh` 加 r29.53 段（留档只读断言 / 禁四个 patch 函数 / 6.18实证取证 / 负例 / 编译链防漂移），RESULT 升第 29.53 次。⑥ 🟢 **`.config` 238 包 / BDF / DTS / board.d `1:wan` / manifest 59 项 / make / 时间 / LED / 低占用 / 常驻 1 个 全部零改动**；新增文件全在 `reference/` 与 `docs/porting/`，不进 `sourcebuild/files/`、不进 manifest、不进 workflow 注入路径。 |
| **r29.52** | **检索用户已放的 caldata → 判定 6.12 包不可用，并挖出 5.4 信号差的真根因**。① 线上检索：主仓 `3000Q-VS010-固件/` 全树 531 条路径、所有 tar.gz/tar.xz 压缩包内**无 caldata 二进制**；真正的 caldata 在用户另一仓库 `gggbin2026-vs010-rax3000q-6.12-25.12` 的 `VS010_RAX3000Q_612_BDF文件包/calfix/立即验证/files/`，两个 131072 B 的 `cal-ahb-c000000.wifi.bin` / `cal-ahb-b00a040.wifi.bin`。② **逐字节判定不可用**：两文件 == 「通用版 PZ-L8 `board-2.bin`」偏移 220 处的 131072 B body（sha `6e9e5d51…` / `2a4ba067…`），与 VS010 ART 切片差 508/2970 B、与当前 3000Q BDF body 差 662/2956 B。它们是 **6.12 开源 ath11k** 的 caldata 占位（命名 `cal-%s-%s.bin`），5.4 QSDK 请求的是 `caldata.bin`/`caldata_1.bin`；该包《诊断与修复.md》自己写「5.4.164 QSDK 是另一套 BDF/ART 加载链，别互相套」「长期别用」。改名塞进 r29.51 槽会把整份 BDF body 当 caldata 灌进 `bdf_addr+128K`，可能请回 `phyrf_bdf.c:6245` 重启循环。③ 🔴 **顺着它挖到真根因**（用户仓库里那份 11 MB hzyitc 同版本源码树）：`target/linux/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata` 只给 `cmcc,rax3000q / redmi,ax3000 / xiaomi,cr881x` 分派，**没有 `cucc,vs010`**（我们自注册设备）；`110-ath11k-boot-without-caldata.patch` 把缺 caldata 从「返回错误」改成 **`booting with minimal performance`**；`324-ath11k-Add-module-param...patch` 的成功日志正是 **`qmi caldata downloaded: type: 2`**；backports `qmi.c` 里 `ATH11K_DEFAULT_CAL_FILE "caldata.bin"` + `ATH11K_QMI_CALDATA_OFFSET (128*1024)`。→ 同板同 Q6 同 BDF 下，ByteArray0 `cmcc,rax3000q` 命中 case → txpower **25/24 dBm**；我们 `cucc,vs010` 无 case → `failed to load CAL data file:caldata.bin` → **最小性能** → 用户实机「信号非常差」。④ **修法：不用导任何外部文件**。新增 `files/etc/hotplug.d/firmware/12-vs010-caldata`（独立 12-*，不覆盖官方 11-*），给 `cucc,vs010` / `cmcc,rax3000q` / `cmcc,rax3000qy` 补 case，`caldata_extract "0:ART" 0x1000 0x20000` / `0x26800 0x20000`，ART 分区名自动探测 `0:ART`/`0:art`/`art` —— **每台从自己的 ART 取本机校准**，比任何静态参考板数据都对。注册进 `files.manifest`（58→**59 项**）；workflow `chmod 755` 补 `etc/hotplug.d/*`（r29.47 的 644 教训，网页上传默认 100644 会让 hotplug 不执行）。⑤ r29.51 注入工具加 **PZ-L8 BDF body sha256 黑名单**，防止用户把 6.12 那两个文件改名放槽；槽 README 加醒目更正「本槽现在不需要放文件」。⑥ `verify.sh`：58→59 项断言全同步，新增 r29.52 段（线上检索取证 / 6.12 包逐字节判定 / hzyitc 三份源码实证 / hotplug 两路 FIRMWARE 真跑 / 无关 FIRMWARE 拒绝 / BDF body 黑名单真跑 / 644 chmod 断言 / 负例 / BDF 与编译链防漂移），RESULT 升第 29.52 次。🟢 **BDF / `.config` 238 包 / DTS / `1:wan` / board.d / make / 时间 / LED / 低占用 / 常驻 1 个 全部零改动**；只新增 1 个运行期 hotplug 脚本 + 1 个 chmod 模式 + 1 个工具黑名单 + 文档自检。**必须重编重刷**；刷后 `dmesg \| grep -i caldata` 应出现 `qmi caldata downloaded: type: 2`、`iw dev` txpower 回到 25/24 dBm。 |
| **r29.51** | **实机「无线能启动，但信号非常差」定因 + 默认零改动修复准备**。① 认账：r29.44 把编译用 BDF 整份对齐 `board-cmcc_rax3000q.*` 时，交付说明与 `BDF-同栈实机验证.json` 的「代价与边界」已写明「功率表/板级校准按 RAX3000Q 板子，不再是每台专属 ART 校准」；用户实机反馈信号差，正是这个代价兑现。逐字节量化：当前 3000Q body 与 VS010 本机 ART body 差 **2.4G 727 B / 5G 2503 B**，且差异高度集中在射频段（5G `18432–19455` 单个 1 KB 窗口 **972 B** 不同；`9216–10239` 356 B、`7168–8191` 242 B），前 1024 B 结构区只有 11–13 个差异、`@493` 是三档共有的唯一结构字段（3000Q `5`(2.4G)/`3`(5G) vs VS010 两档都 `6`，对应历史 `phyrf_bdf.c:6245 axis_value` 崩溃点）。② 🔴 **纠正之前一处误判**：r29.44 曾把**闭源 OEM 好固件** `cnss[2]: WARN: Caldata not present. Skipping caldata download` 当成「ath11k 栈也不需要 caldata」，那是 cnss/qca-wifi 另一个栈，不能作证。真正的同栈 A/B 是：ByteArray0 `cmcc_rax3000q` 固件刷 010 → `qmi caldata downloaded: type: 2` ×2 + `iw dev` **txpower 25 / 24 dBm**；我们 `cucc_vs010` → `qmi failed to load CAL data file:caldata.bin` / `caldata_1.bin` ×2。**同板、同 Q6 `WLAN.HK.2.7.0.1`、同 3000Q BDF，唯一变量就是这两个 caldata 文件** → Q6 拿不到本机校准、退回默认/零校准，高度吻合「能起但功率低」。③ **零成本诊断（不重编）**：`iw dev` 看 txpower 是否明显低于 25/24 dBm、`iwinfo wlan0/wlan1 assoclist` 看客户端 RSSI、分别测 2.4G/5G；界面「常用设置」/ `user.cfg` 可改 `htmode=HT80`（5G 从默认 HT160 降 80 MHz）、`txpower=20~23`（别 auto）、`ch5g=36/149`（避 DFS）、`ht24=HT40` —— `apply_radio()` 每次开机重读，r29.41 守卫保证改完不崩。④ **最小导出**：从「010 刷 3000Q 固件、有线能启动」那台跑 `find /lib/firmware -type f -iname '*caldata*' -printf '%s %p\n'`，只要两个小文件，**不要导 BDF / ART / 全盘**。⑤ 交付 `sourcebuild/reference/caldata/` 槽 + `tools/inject-vs010-caldata.py` + workflow `Optional - Inject VS010 caldata` step：槽空 → NOTE + `exit 0`、**一个字节不写**，产物与 r29.50 逐字节相同；用户放进 `IPQ5018-caldata.bin` / `qcn6122-caldata_1.bin` 后，工具写 4 个候选路径（ath11k 标准 + QSDK 扁平，支持 `paths.txt` 覆盖），刷后 `dmesg \| grep -i caldata` 验；出现 `invalid` / Q6 fatal 就删两个 .bin 重编即逐字节回退。⑥ `verify.sh` 加 r29.51 段（默认产物零改动取证 / caldata 日志对照 / BDF 差异量化真跑 / 注入工具空槽与有槽真跑 / 非法文件拦截 / 负例 / 238 包防漂移），RESULT 升第 29.51 次。🟢 **默认产物零改动**：BDF / `.config` 238 包 / DTS / `board-vs010.inc` 的 `1:wan` / `files.manifest` 58 项 / `diy-p1/2` / make 结构 / r29.48 时间注入 / r29.49 reload / r29.50 有线对齐 / 常驻 1 个 全部不动；`VS010-从好机器导出BDF.md` 把 caldata 重新列入导出清单并更正 r29.44 的误判。🔴 **如实边界**：caldata 是否真因尚未实机验证；若 `iw dev` txpower 本就是 25/24，信号差更可能来自 HT160 / 信道 / 功率表跨机型，别只盯 caldata。「3000Q 结构区 + VS010 功率表段」混合 BDF 实验档已完成偏移定位（结构区前 1024 B 保持 3000Q 避开 `@493`、只换 4K–20K 射频段）但**这轮故意不做**，避免重蹈 r29.49 一次塞多个未验证变量；等 caldata 结果再定。 |
| **r29.50** | **按用户实证「010 刷 3000Q 固件，有线能启动」修复；并如实推翻 r29.49 的 OEM 方向**。① **逐字段 diff 定因**（不再靠推理）：把 `cucc_vs010` 固件与 `cmcc_rax3000q` 固件在以太网链路上逐项比对 —— DTS 的 `ess-instance` 段 **93 行（去注释）与 3000Q 原生 `ipq5000-rax3000q.dts` 完全相同**（`cpu=0x48 / lan=0x34 / wan=0x02`、4 对 initvals、6 个 port）；`.config.vs010` 与 `.config.rax3000q` **网络/驱动相关零差异**（总差异仅 3/4 行，全非网络）；`sourcebuild/files/`（含 `vs010-mode`）**两 matrix 机型共用**；`Device` 仅差 `ipq-wifi-*` 包名（无线 BDF，与以太网无关）。→ **唯一实质差异就是 `board-vs010.inc` 的 `02_network` 分支**：VS010 注入的是 `1:lan:4`，3000Q 原生是 **`1:wan`**。用户实证 3000Q 固件（`1:wan`）在 010 硬件上有线能启动 → 把 VS010 分支**逐字段对齐成 3000Q 原生的 `1:wan`**（`6u@eth1` / `3u@eth0` / `2:lan:1` / `4:lan:2` / `5:lan:3` / `1:wan`）。② **r29.49 定因 B 被推翻**：我把「实机 FDT 的 `0x40/0x1e/0x00`」当成正确值切了默认档，但那套 8 对闭源 `qca,ar8327-initvals` **从未实机验证过**；用户实证 3000Q 档（`0x48/0x34/0x02`）反而能通。→ DTS **逐字节回退到 r29.48**（= 3000Q 固件同款以太网段）、**移除** r29.49 加的 `phy-reset-gpio = <26>`（3000Q 固件无此属性且实证能通，那条 `Could not find phy-reset-gpio` 是噪音）、workflow `vs010_switch_oem` 默认回 `false`、OEM 档退回**可选实验档**（`apply-vs010-switch-oem.py` + `vs010_switch_oem=true` 才切，需 TTL）。③ **保留 r29.49 ①**（`ubus call network reload` / banner 按实际 IP / `uhttpd` 兜底）—— 纯配置层修复，解决 banner `.241` 与 `ip a` `192.168.1.1` 名不副实，与 switch 档位无关，仍有效。④ `verify.sh`：把「board.d 不能有 `:wan`」的旧断言改为「必须与 3000Q `1:wan` 逐字段对齐」，档位断言回 `0x48`，新增 r29.50 段（用户实证取证 / DTS 93 行逐字段比对真跑 / 两份 .config 网络零差异真跑 / files 共用 / `1:wan` 对齐 / OEM 实验档可切且 `--restore` 逐字节回默认 / banner 三 IP 真跑 / 三个负例 / 238 包防漂移），RESULT 升第 29.50 次。🟢 `.config` / BDF / board.d 其余项 / `bootargs-append` / make 结构 / r29.48 时间注入 / r29.48 低占用 / 常驻 1 个 全部零改动。**改完必须重编**；刷前 TTL 在手边，若 `1:wan` 对齐后仍不通，`vs010_switch_oem=true` 可试 OEM 实验档。 |
| **r29.49** | ⚠️ **本行「定因 B（3000Q 档位图有线不通 / 必须切 OEM 档）」已被 r29.50 用户实证推翻，以 r29.50 为准；本行仅作历史审计保留。**  **修实机「不重启了 / 无线起来了 / 有线不通 / 无法登网页」**（用户贴完整串口日志）。✅ 先验收：时间修复生效（`Linux version 5.4.164 ... Mon Nov 30 14:46:57 2026`、BusyBox `2026-11-30 14:46:57 UTC`、banner `编译时间 2026-11-30 22:36:48 CST`）、无 WDT/panic 复位、ath11k 双 radio（`board_id 0x24`/`0x60`）→ `wlan0/wlan1` UP 并桥进 `br-lan`。🔴 **定因 A（登不上网页头号嫌疑）**：`ip a` 是 **`br-lan 192.168.1.1/24`**，banner 却写「管理 IP **172.10.10.241**」→ `vs010-mode` 的 `apply()` 第 538 行只有 `uci -q commit`，**从不 reload network**：netifd 早在 procd 阶段按编译期默认起了桥，S99 写进 `/etc/config/network` 的 `.241` / `dhcp.lan.ignore=1` / `ifname` 本次启动根本没生效；按 banner 访问必失败，且 WDS 硬禁 DHCP 时电脑不设静态 IP 也拿不到地址。修：`uci commit` 后补 **`ubus call network reload`**（只重读配置、不重启服务、不 reprobe ath11k，带 `/etc/vs010/net.reloaded` stamp 只跑一次），banner 管理 IP 行按实际 uci 值改写（WDS 客 `.242` 也对得上），再加 `uhttpd` 兜底 start。🔴 **定因 B（有线不通核心）**：编译用 DTS 默认还是 **3000Q 档** `cpu=0x48`(port3+6 CPU) / `lan=0x34`(port2,4,5) / `wan=0x02`(port1 当 WAN)，而实机 FDT 是 **`cpu=0x40`(只 port6) / `lan=0x1e`(port1..4 全 LAN) / `wan=0x00`(无 WAN) / 8 对 initvals / 4 个 PHY 口**；VS010 无 WAN 口，port1 被划 WAN 即废、port3 被划 CPU 口但板上它连的是 IPQ5018 GE PHY → 串口实证 `eth0 DOWN`、`br-lan` 只有 `port 1(eth1)` + wlan、preinit `Failed to connect to the switch` ×4（QSDK ESS 不注册标准 swconfig，uci `ucidef_add_switch` **根本不生效**，端口 VLAN 全由 DTS 位图说了算）。修：**默认档切成实机 OEM 档**，`vs010_switch_oem` 输入默认改 `true`，`false` 走 `apply-vs010-switch-oem.py --restore` **逐字节回退 3000Q 档**（TTL 救网线用）。③ 补 QSDK 私有 **`phy-reset-gpio = <26>`**（消除 `qca-mdio 90000.mdio: Could not find phy-reset-gpio`；标准 `reset-gpios` 并存）。🟢 **如实边界**：`reset_gpio = <26>` 裸整数被 OF 当 phandle 解析报 `could not get #gpio-cells` / `gpio26 request failed, ret:-517`，但紧跟着 `Chip version 0x1302` + `qca-ssdk module init succeeded` → **switch 已初始化成功，这两条是噪音不是致命**，保持原厂写法不动（改成 phandle 反而可能引入新风险）。④ `verify.sh` 档位断言从 `0x48` 改 `0x40`、回退真跑改为 `--restore → 3000Q → 切回 OEM 逐字节一致`，新增 r29.49 段（串口硬事实取证 / banner 三 IP 真跑 / 回退路径真跑 / 三个负例 / 238 包与 58 项防漂移），RESULT 升第 29.49 次。🟢 `.config` 238 包 / BDF / board.d / `bootargs-append` / make 结构 / r29.48 时间注入 / 常驻 1 个 全部零改动。**改完必须重编；刷前 TTL 在手边，OEM 档私有寄存器若让网口全灭，`vs010_switch_oem=false` 一键回退**。 |
| **r29.48** | **固件时间 2024 → 编译当天 + 低占用复核**。用户「编译后的固件时间是 2024 年，请修复成编译当天的时间；编译成功的固件精简响应快，内存占用低」。① 定因：上游 `REPO_REF=e1ea5628`（2024-09-18 commit）被 OpenWrt 21.02 的 `scripts/get_source_date_epoch.sh` 取为 **`SOURCE_DATE_EPOCH`** → squashfs 全文件 mtime、`/etc/os-release` `BUILD_ID`、开机 `sysfixtime`（取 `/etc` 最新 mtime 设系统时钟）全部落在 2024；内核 `UTS_VERSION` 更固化成 `Sun Apr 14 05:49:22 2024`（仓库 `A好固件-阶段1` 实机日志第 3 行实证 `Linux Nwrt 5.4.213 #0 SMP PREEMPT Sun Apr 14 05:49:22 2024`）。**一个变量管四处**，不是界面文案问题。② 修法：`Compile the firmware` 里 `BUILD_EPOCH=$(date -u +%s)` → `export SOURCE_DATE_EPOCH` / `KBUILD_BUILD_TIMESTAMP`（`TZ=Asia/Shanghai date '+%a %b %e %H:%M:%S %Z %Y'`）/ `KBUILD_BUILD_USER` / `KBUILD_BUILD_HOST`，并把 `openwrt/scripts/get_source_date_epoch.sh` 固定成回显当天 epoch（21.02 的 `toplevel.mk` 会重算并覆盖环境变量，故双保险）。🔴 **make 命令行字面一字未动**（`make -j$(nproc)` / `make -j1` / `make -j1 V=s` 全保留），r29.28 `pipefail`、r29.35 预取重试、r29.39 统一秒级批次戳断言全部不受影响。③ 构建期把 `$BUILD_HUMAN`（meta 统一人类可读时间，不各 job 现算）追加到 `etc/banner`（SSH 登录可见）+ 写 `etc/vs010/build_date`（单行 `YYYY-MM-DD HH:MM:SS TZ`）；`etc/firmware_build` 原本就带当天秒级 `BUILD_STAMP`，界面 `build` 字段不变。🟢 如实取舍：固定当天 epoch 会**丢失可复现构建**（每次产物二进制不同），这是用户要「当天时间」的必然代价。④ **精简/响应快/低占用**：`www/ubnt/index.html` 轮询 **10s → 20s** 并加 `document.hidden` 后台标签暂停，与 bridge/ap 统一 → CGI fork 频率减半；复核 `.config` **238 个 `=y` 包一字未动**、7 个可裁包（ttyd/turboacc）仍在（**这轮没裁包**，档位未选，且 #18 刚修完要稳）、`files.manifest` 58 项、9 个 init.d、常驻仍只有 `vs010-tick` 一个、零新增 `kmod-ledtrig-*` 内核模块、LED 原生模式零守护、r29.41 低内存档全在。`verify.sh` 加 r29.48 段：三处真跑（epoch 脚本输出非 2024 / banner 追加不坏抬头 / `date -u +%s` + KBUILD 格式）、两个负例、238 包防漂移，RESULT 升第 29.48 次。🟢 `.config` / DTS / 内核 / 两份 BDF / 主题 / 发布层零改动，仅 workflow 3 处 + ubnt 1 行；**改完必须重编才生效**。 |
| **r29.47** | **修 run `46429828608`（#18）自检判红，编译一行没跑**。API 实证：`9846913`、总 1m0s、`meta` 3s success、两个 `build` 均 FAIL 于 **`#4 Initialization environment`**（41s / 33s，与历史成功轮 #4 的 27~42s 同区间），`#5` 以后全 skipped，check-runs annotations=0（纯 stderr 断言，无 `::error::`）。线上 `git tree` 与 r29.46 终态**逐字节 0 不符**（405 blob，仅少 2 张可选展示图 + 2 个用户已删的 factory.bin，多 1 个用户新放的串口日志）→ 不是漏传、不是内容漂移。🔴 **根因**：GitHub 网页上传的 `usr/sbin/`(18 个) 与 `etc/init.d/`(9 个) 全部是 **`100644` 无 x 位**；r29.46 新加的 PYR46 自检「无 netdev trigger → 守护兜底」真跑时，`vs010-led-apply` 里 `[ -x "$BIN" ]` 不成立 → 守护不起 → pid 文件不写 → `assert pid.exists()` 抛 AssertionError → `RESULT: FAIL`。本地沙盒文件被强制 777，所以交付前没复现出来；用 `/tmp` 里强制 644 的副本精确复现：`apply start` 后 **pid 不存在**。🟢 修法：`[ -x "$BIN" ]` → **`[ -f "$BIN" ]`**、直接 `"$BIN"` → **`sh "$BIN"`**（与权限位彻底解耦）；`verify.sh` 加**场景 C**（把脚本拷成 644 再真跑，断言守护起/翻转/stop 收干净）+ 静态断言 `-f`/`sh` 在位、负例改回 `-x`/去掉 sh 被拦，RESULT 升第 29.47 次。`workflow #13` 本就 `chmod 755` 这些路径，**产物里 LED 脚本仍是可执行文件，固件功能零变化**；🟢 `.config` / DTS / 内核 / BDF / 主题 / 发布层 / workflow 全部一字未动。补丁里 3 个 LED 脚本的 zip mode 改为 755，本地 `git add` 可顺便把 git mode 修正。 |
| **r29.46** | **LED 行为 + 备份固件删除收口**。用户要求「系统启动成功后修改为绿色；LAN、WIFI 有收发都闪烁」，并告知「VS010固件文件夹里已删除了固件」。① 实机硬件事实钉死：VS010 只有**两颗单色 GPIO LED** —— `pwr` GPIO31（ACTIVE_LOW，`led-running`）、`mesh` GPIO33（`led-failsafe/upgrade`），**没有 RGB，软件无法把单色 LED 变绿**；把 `pwr` 常亮定义为「系统就绪绿灯」，`mesh` 定义为流量灯。无线 `wlan0/wlan1` 都桥进 `br-lan`，所以**一颗灯绑 br-lan 的 rx/tx 即覆盖 LAN+WIFI 全部流量**。② 新增 3 个运行期文件：`etc/init.d/vs010-led`（START=99，boot 等 br-lan 最多 10s）、`usr/sbin/vs010-led-apply`（`system_ready` / `has_netdev_trigger` / `native_mode` / `fallback_mode` / `kill_daemon`）、`usr/sbin/vs010-led-traffic`（守护兜底）。**双模自适应**：内核带 `netdev` LED trigger → 原生 `device_name=br-lan` + `link/tx/rx=1` + `interval=50`（Linux 4.16+/5.4 官方 ABI，OpenWrt base-files 2018 起逐个写 3 个文件、**没有 mode 文件**），零 CPU 零常驻；内核没带（本仓 `.config` 所有 `kmod-ledtrig-*` 均 `is not set`）→ 自动降为**单 sh 守护**，200ms 用内建 `read` 读 `/sys/class/net/br-lan/statistics/{rx,tx}_packets`，计数变化才翻转亮度（2.5Hz 闪）、无流量即灭、零 fork、零内核模块、零编译链改动，契合用户「低占用」诉求。`VS010_LED_DEV=wlan1` 可只跟 5G 无线。③ `workflow` 第 250 行加 **`99:vs010-led` 自启链接**（唯一编译链改动），`files.manifest` 55→58 项；`verify.sh` 加双模 fake sysfs 真跑（原生模式断言 `pwr=1` / `trigger=netdev` / `device_name=br-lan` / link,tx,rx=1 / 零守护 / stop 不灭绿灯；兜底模式改计数后翻转、stop 收干净）+ 负例删链接被拦 + `sh -n` 全过，RESULT 升第 29.46 次。④ **用户已删的备份固件不再统计、不核验、不回灌**：`verify.sh` 原 `NF=$(find ... factory.bin)` + `ok '官方 factory.bin ×2'` 改成纯 NOTE；本轮全能包**排除整个 `3000Q-VS010-固件/` 目录**，避免把删掉的固件带回去。🔴 如实提醒：`reference/backup/VS010-flash-backup-20240414-135754.tar.gz` 是 workflow `#5` 的**硬依赖**，别一起删。⑤ 未动 DTS 的颜色属性 / `led_source@0`（QCA8337 硬件网口灯）—— 5.4 树无 `LED_COLOR_ID_GREEN` binding，恢复硬件 LED 节点属板级改动，留待实机确认后单独一轮。🟢 `.config` / DTS / 内核 / BDF / 主题 / 发布层零改动。 |
| **r29.45** | **用户两问：「能否参考 ByteArray0 干净固件降占用」+「改动存仓库，6.12 内核也要参考用」**。① 页面实证把「干净」钉死在输入层：`forked from kkstone`、最新 `3ba986f`、5 个 Release 同一 commit、`diy-part1.sh` ***Delete all 3rd feeds***、`diy-part2.sh` ***Delete all tricks***、README `5.4-QSDK / Wi-Fi NSS / NAT NSS` —— 不是固件二进制有魔法。本仓实数：`.config.vs010` **238 个 `=y` 包**、feeds 仍 `update -a`+`install -a` 全量、NSS 全家桶 11 项 / LuCI 模块 22 项 / ttyd+turboacc 7 项 / zram 2 项；串口硬数据 **256 MiB 中 61.6 MiB 被 NSS/Q6/remoteproc 预留**（加速门票不可砍），三界面仅 245.7 KB 静态、常驻只有 `vs010-tick` 一个、r29.41 低内存档已落地。给出**三档裁剪**（零风险裁 7 包 / feeds 白名单 / 完全对齐但失去自研界面）并明确「r29.44 刚换 BDF，别再插新变量」。建议**别把 ~16 MB 固件二进制塞仓库**（单文件 100 MB 上限、全能包已 97 MB、编译链用不到），改放 4 个小文本取证或 ByteArray0 的 `.config`+两个 diy 脚本。② 新增 `docs/porting/VS010-5.4-内核无关资产与6.12移植清单.md`：**🟢 直接搬**（三界面 / 4 CGI / 8 init.d / 全部 usr/sbin / sysctl / LuCI 控制器 / vendor 素材 / 秒级单下载页发布层 / 自检与日志体系）、**🟡 改几行搬**（BDF 容器主线仍装 `board-2.bin` 但 target 变 `qualcommax`；`swconfig`→**DSA**、`opkg`→**apk**、remoteproc 换 secure PIL/multi-PD）、**🔴 不能搬**（两份 `.config` / `slim-kernel` / `strip-protocols` / 16 分区 DTS / `bootargs-append` / QSDK 闭源 `qca-nss-*`/ECM/SSDK / backports 与 ath-kernel 预取 / defconfig 收敛）。外部权威实证 6.12 三个硬事实：**256 MiB 必须带 `CONFIG_ATH11K_SMALLBUFFERS`**（hzyitc PR #21495，ath11k ~85→~38 MiB，否则双 radio OOM）、**NSS 非主线自带**（需 qosmio `main-nss` 6.12 或独立 nss feed，与「加速不能少」红线冲突，如实告知）、官方 25.12 `qualcommax/ipq50xx` 已有产物但**无 cucc_vs010**。`verify.sh` 加三栏串栏检查 + smallbuffers 负例 + 根目录防膨胀 + BDF 防漂移护栏，RESULT 升第 29.45 次。🟢 `.config` / workflow / DTS / BDF / 内核 / 主题 / 发布层 **一字未动**，零新增编译失败风险。 |
| **r29.44** | **BDF 根因闭环：VS010 编译用 BDF 整份换成同栈实机验证档**。用户把 `ByteArray0/Actions-OpenWrt-RAX3000Q` 固件刷进 010 后回传 dmesg + `iw dev`：**phy#0 wlan0（2.4G ch1 HE20 / 25 dBm）+ phy#1 wlan1（5G ch40 80MHz / 24 dBm）两个 AP 全部 up**，`wifi status radio0.up=true disabled=false`；Q6 固件 `fw_version 0x270206d0 / WLAN.HK.2.7.0.1-01744-QCAHKSWPL_SILICONZ-1 / 2022-08-04 13:28` 与本编译线**逐字相同**，`board_id 0x24/0x60` 与容器头 `qmi-board-id=36/96` 一致 → 证明「Q6 固件版本不兼容」推断**被推翻**，根因 100% 在 VS010 自身两份 BDF body（OEM/ART 裸档与 whmzsu 通用档实机都触发 `phyrf_bdf.c:6245`）。ByteArray0 是 `kkstone/Actions-OpenWrt-RAX3000Q` 的 fork，克隆同一棵 `kkstone/immortalwrt-ipq50xx @ openwrt-21.02`，其 BDF 就是仓库里 `sourcebuild/reference/upstream/kkstone/board-cmcc_rax3000q.*` —— **不用导任何文件**。两份编译用容器整份对齐该档（头本就逐字节相同、board-id 不变），`make-vs010-bdf.py` 默认改出实机档，`--generic`/`--oem`/`--art` 三档回退全保留；新增 `reference/trial/BDF-同栈实机验证.json` 取证，`verify.sh` 加「容器必须整份等于实机档 + 三入口真跑 + 负例」硬护栏，RESULT 升第 29.44 次。🟢 `.config` / DTS / `bootargs-append` / 内核 / workflow / 发布层 / 主题 / 网页脚本一字未动，**零新增编译失败风险**。如实代价：功率表/板级校准按 RAX3000Q 板子（实机 txpower 正常、双 radio up），不再是每台专属 ART；用户已明确「能起来就行」。 |
| **r29.42** | **密码框默认隐藏、点一下还能查看（隐私增强）**。用户要「界面上的那个密码要隐藏起来，但一点呢还能查看」。把常用设置控制台 **5 个密码字段**（`ap_key` / `ap2_key` / `ap5_key` / `wds_key` / `peer_key`）从 `type=text` 明文改成 **`type=password` 圆点掩码 + 右侧 👁 眼睛按钮**：点一下临时切 `type=text` 明文、图标变 🙈、再点收回；只改 `input.type`，**绝不改 `value`**，实测点开/收回两态下点保存，FormData 里仍是真实密码（不会丢）。补 `autocomplete=off`、`aria-label/aria-pressed` 键盘可操作、眼睛按钮独立 hover/active/focus 态（不沿用大渐变按钮），标签加「🔒 默认隐藏 · 点 👁 查看」小 chip。② **未登录连默认值都不回显**：`v()` 在 `!AUTH` 时密码一律返回空 + placeholder「登录后回显」，避免只读页面把 `AP123456` / `WDS123456` 摆出来（未登录本来就锁定保存，零功能影响）。③ LuCI JSON 统一出口加 `Cache-Control: no-store, no-cache, must-revalidate, private` + `Pragma: no-cache`（`pcall` 兜不同版本），**含明文密码的 `/state` 不再被浏览器/代理缓存**。④ 4 个 demo 页重生成、自检升 **第 29.42 次**（5 字段全覆盖 / 切换逻辑 / value 不丢 / no-store / 6 页同步 / 负例「改回 text 被拦」/ `node --check` + Lua 语法）。Chromium 真渲染：默认 5 个全 `password`、点开仅目标框变 `text`、再点收回、保存值不变、未登录全空、零 JS 错误 + 前后对比图。🟢 **`.config` / BDF / DTS / 内核 / workflow / 编译链零改动**，改的是固件内网页 + LuCI 响应头，必须重编重刷才生效。⚠️ 边界如实写：这是**显示层掩码，不是加密** —— 值仍在 DOM/JS 内存、已登录 `/state` 仍回明文（受 sysauth 保护）、`user.cfg` 600 明文存设备、未上 HTTPS 时同网段可抓包；防的是路过瞄屏/截图/录屏/共享屏幕。 |
| **r29.41** | **分段开关真 BUG 修复 + 按钮全量美化 + 无线自检条**。用户用 RAX3000Q 固件刷 VS010 后「界面能起来、无线不能用、网桥切换按钮没颜色也没切换框」。Chromium 真渲染取证：`vs010-setup.js` 里 `.tr` 是 `<span>` 且 **未设 display**，计算样式 `inline` → `width:178/height:36/蓝紫渐变` 全部失效、`getBoundingClientRect()` **0×0**，`input:checked + .tr .th` 的白色滑块也失去定位基准 → 正是「没颜色、没切换框」。修：① `.tr` 改 `display:flex` 的分段控件，两半各 50% 内嵌左右文案，白滑块 `translateX(100%)` 盖住选中侧，选中侧深蓝字/未选侧白字，蓝→紫渐变一眼可见；补 `:focus-visible` 描边、`:disabled` 半透明、键盘可操作（input 改 `opacity:0` 不再 `display:none`）。② 按钮统一渐变 + hover 上浮 / active 下压 / focus 环 / ghost / warn / disabled / 保存按钮独立绿色；分区加蓝色左边条与圆点、导航 hover、输入框 focus 环；③ 页面 `.hint` 深色 `!important` 把白卡内提示条盖成黑胶囊，改用 `.vsf div.hint/.msg/.lock/.warn` 高优先级 `!important` 压回浅色卡片。④ 新增**只读无线射频自检条**（数据来自 `/cgi-bin/vs010` 的 `radios/bdf/model/kernel/ssid`）：显示 phy 数、BDF 数、机型、内核、SSID，并直接说明「WDS 桥接模式下 5G 仅 WDS 回程单 VAP、2.4G 不广播 → 搜不到普通 SSID 属设计，切 ① AP 模式即可」，phy=0 时提示 ath11k/cnss2 未注册与跨机型刷机 BDF/ART 不匹配；⑧ 加「📡 无线 / BDF 诊断」按钮（复用既有 `selfcheck` 白名单，跑 `wifi-check`）。⑤ 4 个 demo 页用 `make_demo.py` 重生成、2 个源码页按钮质感同步、自检升 **第 29.41 次**（含负例：display 改回 inline 必被拦 + `node --check`）。⑥ **wifi reload 守卫**：用户实证「VS010 刷 RAX3000Q 固件，不操作界面不重启、一操作就重启」，坐实保存链路 `vs010-apply-config`(190/234/306) 与 `vs010-wds-pair` 的 `/sbin/wifi reload` 触发 Q6 重新解析 BDF → `phyrf_bdf.c:6245` 断言 → panic。新增 `vs010-wifi-safe-reload.sh`（phy=0 / dmesg 有 phyrf_bdf / remoteproc 非 running → 只写 UCI、跳过 reload、页面提示），两脚本全部裸 reload 替换。⑦ **低内存档**：`vm.swappiness=10` / `vfs_cache_pressure=150`（不 swapoff、不 rmmod）、页面刷新 10→20s、CGI `dmesg`/`find` 30s 文件缓存、tick 30→60s（NTP 仍 300s）、`/cgi-bin/vs010` 加 `mem_avail/mem_total/lowmem` → 自检条显示「🧠 可用 x / y MB · 低内存档」。⑧ **BDF 导出指引** `VS010-从好机器导出BDF.md`：实证好固件是 QSDK12.2 **闭源 qca-wifi** 裸 `bdwlan.b10/b60`、编译线是 **开源 ath11k** `board-2.bin` 容器，格式/加载栈不同才是两档 BDF 都崩的根因；备份包里 OEM/通用/boardid 备选档早已齐全且都实机判负；给出从「RAX3000Q 固件刷 VS010 能稳定跑那台」导出同栈 `board-2.bin` 的 `find/dd/base64/nc` 精确命令与回传后的定点修法。🟢 **`.config` / 两份 BDF / 内核 / DTS / 主题 / workflow / vendor 槽 / 发布层全部零改动**，不引入编译失败；改的是固件内网页与运行期脚本，必须重编重刷才生效。 |
| **r29.40** | **「机器狗不要了」延伸到插件与全部界面**：① `bridge-watchdog` 重写 —— 删净所有 `reboot`/链路判通断/计数/常驻 loop，`on` 改为强制 `enabled=0` 并拒绝启用，`status` 显示「已永久停用」；② `vs010-tick` 删掉 `wdog_once` 分频、`vs010-wds-pair` 删掉 `set-peer` 联动、`init.d/vs010-mode` 写 `permanent_off=1`、`init.d/vs010-watchdog` 与 CLI 提示统一；③ CGI（bridge / vs010 / vs010-links）恒返回 `permanent_off=1 / enabled=0`，不再推算「距重启」倒计时；④ 三套状态页（`/bridge/` `/ap/` + demo 4 页）卡片改成「守护状态 · 已永久停用」，删掉 4 个机器狗按钮（状态/演练/启用/停用），⑧ 维护区换成静态说明；⑤ LuCI 控制台去掉「[ 机器狗 ]」段，`vs010_setup.lua` 四个 watchdog 枚举保留兼容但只返回固定文案、绝不执行 on/off/dryrun，三个 view 文案统一；⑥ 使用说明 / diy 通告 / 日志采集脚本同步。自检新增 r29.40 段（含插件 on/status/check 真跑 + Lua 字面量防残留），**PASS 第 29.40 次**。🟢 `.config` / 两份 BDF / 内核 / 主题 / workflow / vendor 槽全部零改动。 |
| **r29.39** | **用户决定「机器狗不要了」+ 固件按时间区分**。① S18 `panic_guard` 从 r29.38 的 WDT 300s 宽限改为**彻底停用**：`ubus call system watchdog '{"stop":true}'`（magic close），失败兜底 `{"timeout":65535}`，用户态 `vs010-watchdog` 一并 disable；`kernel.panic=0` + DTS `panic=0` 保留。代价如实写：真硬挂不自恢复、需手动断电，但不再循环重启。② 新增 `meta` job 生成**整批唯一秒级戳** `YYYYMMDD-HHMMSS`，`build`/`publish` 都依赖它；Rename / `firmware_build` / compile-log 不再各 job 现算分钟戳 → 两机型同批文件名时间完全一致；Release tag `fw-5.4-<stamp>-<run_id>`、标题带 `年-月-日 时:分:秒 CST + 短 commit`，下载页新增「本批构建」表并写全带时间戳的文件名 → 同一天编几次一眼分得开。🟢 `.config` / 两份 BDF / 内核 / 主题 / vendor 槽零改动，不引入编译失败。`sh verify.sh` → PASS 第 29.39 次。 |
| **r29.38** | **新固件刷机仍自动重启 · 兜底补全**：逐字节核实 r29.32 的 BDF 换档**确实编进产物**（容器 body 131072 B 与 whmzsu 通用档完全一致）→ 通用档实机未能救回 Q6，如实认。查出上轮兜底漏洞：`kernel.panic=0` 只挡内核自己的 3 秒重启，**procd 打开的硬件 WDT 在 panic 后无人喂狗，约 30s 照样复位** → 表现就是「还是自动重启」。修：① VS010 DTS `bootargs-append` 追加 `panic=0`（内核启动即生效，覆盖 S18 之前的早期异常，原 `ubi.mtd/root/swiotlb/coherent_pool` 一字不动）；② S18 `panic_guard` 增 `ubus call system watchdog {"timeout":300}` 宽限，留 5 分钟完整串口现场，**不永久停用**看门狗（正常运行死机仍自恢复）；③ STANDARDS 纠正「不得为此关闭 procd WDT」旧规则。🟢 workflow / `.config` / 两份 BDF / 主题 / 发布层零改动，零新增编译风险。`sh verify.sh` → PASS 第 29.38 次。 |
| **r29.37** | **把用户放进备份目录的包真正接进编译链**：线上 `ea2db8f` 的 `3000Q-VS010-固件/backports-20210222-5.4-qsdk-11.5.0.5.tar.xz` 实测 6,859,276 B / sha `a21d845e…` / `xz -t`+`tar -tJf` 全过 / 2813 条 / 顶层正确 → **是最终 `PKG_SOURCE`**。按「备份目录只读」原样复制到 `sourcebuild/vendor/dl/` + `MANIFEST.sha256`，prefetch ⓪ 级真跑零外网短路，#15 的 `ath-kernel`/codelinaro 503 彻底绕开。🔴 **备份目录那份一字未改**。同批 `NSS/` 8 个 QSDK11.5.0.5 闭源源码包定性为备份资产：两份 `.config` 的 NSS 10 项全 `=y`，串口已实证 `nss core 0 booted` / `ECM init complete` / `wifi-meshmgr loaded`，**有线 NSS 加速本来就在跑、无线卡在 BDF（r29.32 换档待实机验）**，放文件不会新增加速，不接编译链。🟢 workflow / `.config` / 编译产物零改动。 |
| **r29.36.1** | **核验用户提供的 hzyitc Release**：拉了它源码树 `package/kernel/mac80211/Makefile` + `target/linux/ipq50xx/Makefile` 实证 —— `ATH_KERNEL_VERSION=b157d227…`、`LINUX_VERSION-5.4=-qsdk-11.5.0.5`，生成的 `ath-kernel-2021-02-22-b157d227.tar.xz` / `backports-source-v5.12.19-1.tar.xz` / `backports-20210222-5.4-qsdk-11.5.0.5.tar.xz` **与我们编译链逐字同名**，串口 `backports.git ab1f9ff` 与 Release commit `ab1f9ff` 一致 → 完全可用。该 Release 的 `dl.tar`（881 MB）即成功编译的完整 `dl/` 缓存；用户放进备份目录的 11 MB `openwrt-redmi-ax3000-….tar.gz` 是源码树快照（10613 条目无 `dl/`），不能补包。README 增补「只提取 3 个小包放进 `sourcebuild/vendor/dl/`」的精确命令。🔴 修 prefetch glob：`ls dl/backports-*.tar.xz` 会把 `backports-source-…` 误判成最终产物，改成 `backports-2021*`。🟢 **不动 workflow / `.config` / 编译产物**，零新增编译风险。 |
| **r29.36** | **给用户要的「提前下好备份到仓库、以后都从仓库引用」落地**：新增 `sourcebuild/vendor/dl/` 离线槽 + README。`prefetch-ath-kernel.sh` 加 ⓪ 级：槽里任一合法 `*.tar.xz`（`xz -t`+`tar -tJf` 双校验）原样复制进 `dl/`；若放的是最终产物 `backports-20210222-5.4-qsdk-11.5.0.5.tar.xz`，make 直接跳过整个 `generate-backports`，**零外网**。workflow 两处预取调用都传入槽路径。🔴 **空槽完全正常、自检不要求有包**（r29.33 靠上传补齐的教训不重演）。核验实证：#12 成功那轮 artifacts 只有 2 个固件、Release 只有固件 + `sha256sums.txt`，`dl/` **从未缓存**；备份目录两个官方 `factory.bin` 是 UBI 镜像、无 `ath-kernel` 字面、只有编译好的 `.ko`，且「好固件」是 **5.4.213** 而本线 **5.4.164**，vermagic 不匹配 —— **源码包解不出来、编译产物也不能拿来跳过编译**。README 给了在任意联网机器上生成/获取该包并提交的精确命令。 |
| **r29.35.1** | **回答「补丁里到底有没有下载好的包」：没有 —— 沙盒出口把 codelinaro / sources / kernel.org 一律 `403 policy_default_denied`、CDN 404、USTC 返回 0 字节、GitHub 无公开镜像，所以 r29.35 补丁里只有「运行时多源预取脚本」，不含二进制 tarball**。为把「大概率能过」升级成「一次成功后永久不复发」：① workflow 新增 `actions/cache@v4`，`path=/workdir/openwrt/dl/ath-kernel-2021-02-22-b157d227.tar.xz`、`key=ath-kernel-b157d227-qsdk-5.4-v1`，**任意一次 job 成功后 GitHub 自动保存，后续每次 run 自动 restore** → prefetch 直接放行 → make 不再联网；② 新增 `sourcebuild/vendor/dl/` 固化槽位 + README（含 `git archive` 生成命令），prefetch **第 0 级优先从仓库复制**，用户一旦把 tarball 放进去就 100% 零外网；③ 槽位说明写明 `MIRROR_HASH:=skip` 无哈希校验，只需 `xz -t` + `tar -tJf` 可解。🟢 单次 defconfig / 零外网 Argon / 18 run 块 `bash -n` / 失败摘要关键词全保留。 |
| **r29.35** | **修 run 46321965541（#15）：两个 job 同时挂在 `Compile the firmware`，1h5m10s 白跑**。不是 VS010 好了 / 3000Q 单独失败 —— GitHub 网页 `Annotations 8 errors / 6 warnings / 20 notices`、两个 job 各 `4 errors` 且都有 `Process completed with exit code 1`。`[compile 错误行]` 原文：`curl: (22) 403` → `curl: (22) 404 Download failed`（`sources-cdn.immortalwrt.org` / `sources.immortalwrt.org` 均 404）→ `fatal: unable to access https://git.codelinaro.org/clo/qsdk/kvalo/ath.git/: 503` → `make[3]: *** [Makefile:520: dl/ath-kernel-2021-02-22-b157d227.tar.xz] Error 128` → `make: *** [include/toplevel.mk:230: world] Error 1/2`。根因是 **ipq50xx `package/kernel/mac80211/Makefile:511-519` 的 `Download/ath-kernel` 走 `PROTO:=git` + 单一 codelinaro 源站且 `MIRROR_HASH:=skip`**，源站 503 + CDN 404 时编译到 mac80211 才下载，前 15 步全绿也白费。与 r29.34 / BDF / 主题 / `.config` 无关（#12 同链成功过）。修复：新增 `sourcebuild/tools/prefetch-ath-kernel.sh` —— ① `dl/` 已有且 `xz -t`/`tar -tJf` 通过直接放行；② 9 个官方/immortalwrt/高校镜像下载同名 tarball；③ 全失败则 `git clone` codelinaro→kernel.org 回退，`git archive --prefix=ath-kernel-…/` 生成同名包（`MIRROR_HASH:=skip` 无哈希校验，内容正确即可）。`Download package` 在 `make download -j8` 前预取；`Compile` 首轮失败后**再预取一次**才 `-j1` 重试。全失败只 `::warning::` 不阻断，源站恢复后 make 自己会成功。🟢 workflow 仍单次 defconfig、零外网 Argon、诊断关键词全保留，YAML 18 run 块 `bash -n` 全过。 |
| **r29.34** | **修 run 46277368505 的 43 秒自检红（不是编译失败）**：两个 job 都在 `Initialization environment` #4 挂、publish/cleanup skipped，`make` 一行没跑。全量比对线上 `21db09f`（382 文件）发现 **4 处差异**：2 张展示图缺失（r29.33 已改可选）+ `vendor/argon-2.4.3/htdocs/luci-static/argon/img/argon.svg` 与 `less/dark.less` 内容 sha 不符。实证：本地 2313 B / 27310 B 含 **37 / 1208 个 CRLF**，线上 2276 B / 26102 B 全 LF，**CRLF→LF 归一后逐字节完全相等** —— 是 r29.31 vendor 化时按 CRLF 字节算进 `MANIFEST.json`，GitHub 提交自动归一换行导致 sha 漂移；#13 被「文件数 50≠52」先挡住没暴露，#14 放行文件数才炸。修复：① 本地两个文本文件统一 LF、MANIFEST 按 LF 全量重算 52 项并加 `canonicalization` 说明；② `verify.sh` 的 vendor 校验改 **三候选**（原始 / CRLF→LF / LF→CRLF 反推），**网页上传给 CRLF 或 LF、甚至 MANIFEST 仍是 r29.31 旧 CRLF 记账版，都放行**；真内容被改或必需素材缺失三个候选全不命中，照拦。🟢 **用户最小只覆盖 `sourcebuild/tools/verify.sh` 一个文件即可**，不用传 MANIFEST、不用补图、不用重传 66MB。端到端真跑「线上 21db09f 现状（旧 MANIFEST + LF 文本 + 缺 2 图）+ 只覆盖 verify.sh」从仓库根 `sh sourcebuild/tools/verify.sh` → **PASS 第 29.34 次 / 0 FAIL**；PYR34 五场景（LF / CRLF / 真改动 / 删必需 / 旧 MANIFEST）全过。**workflow / `.config` / 两份 BDF / S18 / 主题装配 / 发布层一字未动**，零新增编译失败风险；`argon.svg` CRLF→LF 不影响 SVG 渲染，`less/` 本就不进固件，固件产物零变化。 |
| **r29.33** | **修 run 46274588444 的 26 秒自检红（不是编译失败）**：线上 HEAD 仍是 `a044c954`，缺 2 张 Argon README 展示截图 `Screenshots/screenshot_pc.jpg` / `screenshot_phone.jpg`；r29.31 的自检硬卡「vendor 实际 52 文件 == MANIFEST 52 项」→ `Initialization environment`（第 4 步 `sh sourcebuild/tools/verify.sh`）直接 `exit 1`，两个 job 同挂、publish/cleanup 全 skipped。GitHub API 实证：两 job 均 FAIL 于 step #4。修复：**不再依赖上传补齐图片** —— `verify.sh` 把 `Screenshots/` 2 项标为**可选展示资源**，50 项必需素材（Makefile / Lua 模板 / cascade.css / dark.css / menu-argon.js）仍逐项 sha256 硬校验、缺一个照样拦；展示图在就必须正确、不在只提示不阻断；清单外文件仍拒绝。真跑三场景：缺 2 张 → PASS、删 `menu-argon.js` → FAIL 拦住、图片齐全 → PASS；端到端「线上 a044c954 现状（51 文件）+ 新 verify.sh」完整自检 **PASS 第 29.33 次 / 0 FAIL**。🟢 **workflow / `.config` / BDF / 固件内文件一字未动，零新增编译失败风险**；上一轮给的 `VS010-5.4-补传-r29.32.zip` **不用再传**（图片成了可选项）。 |
| **r29.32** | **刷机后反复重启 · 完整串口日志定因 + 修复**（编译成功后的板级问题，与编译链无关）。完整日志证明 NAND/ECC/分区/rootfs **全部正常**：`ubi0: attached mtd15` + `VFS: Mounted root (squashfs)` + `UBIFS overlay` + `procd: - init -` 全部成功；`UBI error: cannot attach mtd15` 只是重复 attach 的无害报错，上一轮据此推断的 NAND 方向**推翻**。真正根因链：Q6 WLAN 固件解析 BDF 时 `phyrf_bdf.c:6245 Assertion axis_value == ANTENNACHAIN_AXIS_Z failed param0/1/2 :zero`（`wlan1` = QCN6122 5G）→ remoteproc crash/recovery → **`ath11k_core_ssr_notifier_cb` 里 `BUG()`（`ath11k/core.c:1309`）→ `Kernel panic - not syncing: Fatal exception` → `Rebooting in 3 seconds..`** → 循环。🔴 **不是机器狗**：`bridge-watchdog` 在 S99 显式 disable、`vs010-tick` 默认 `enabled=0` 不进检查分支；`init/procd: - watchdog -` 是 procd 正常初始化，重启来自内核 `panic_timeout`。修复：① 两份编译用 BDF 容器 body 切到**通用 VS010 BDF**（`whmzsu-vs010` 适配线，同为 QSDK 5.4 栈），84B 头与 `qmi-board-id=36/96` 不变；本机 100% 校准由 `make-vs010-bdf.py --art <ART.bin>` / `--oem` 一键切回，数据没丢、不用改 workflow。② S18 `vs010-luci-fix` 的 `start()`/`boot()` 最前面加 `panic_guard()` → `sysctl -w kernel.panic=0`（S18 在 ~9.1s 跑，远早于无线崩溃 ~18.7s），**内核异常停在串口现场、不再 3 秒循环重启**；修好根因后永不触发。③ 落实用户「备份包非必要不核验」：`verify.sh` 不再拿 `3000Q-VS010-固件/ATR文件/` 的 ART sha 做 BDF 硬断言，备份资产只做路径 NOTE、不读内容、缺失不阻断编译。🟢 **workflow / `.config` / DTS / `bootargs-append` / 内核 / 主题 / 发布层一字未动，零新增编译失败风险**，编译成功的成果完整保留。完整证据链与边界写进唯一日志入口 `VS010-5.4-修复日志.md`。自检 **PASS 第 29.32 次**。 |
| **r29.31** | **编译素材离线化 + 日志合并**（用户要求）。① Argon v2.4.3 主题素材（52 文件 / 1.8 MB，`jerrykuku/luci-theme-argon @ v2.4.3` 逐字节副本 + `MANIFEST.json` sha256）固化进 `sourcebuild/vendor/argon-2.4.3/`；workflow 的 Fetch 步骤改成「仓库优先、上游 clone 回退」，`Assemble files` 装配逻辑一字未改，产物逐字节一致，零外网依赖。② 根目录 12 份散落的编译失败核验 / 全量核验 / 说明 / 详细日志**合并成唯一入口** `VS010-5.4-修复日志.md`（104 KB，含索引 + 一句话时间线 + 12 份原文），原文移入 `docs/archive/` 零删减；`verify.sh` 引用同步改到归档路径，新增「顶层散落报告 ≤ 1」防膨胀断言。③ 新增 `sourcebuild/vendor/README.md` 说明哪些不 vendor 及原因（kkstone 源码树过大、两个 Dropbox QSDK 包直链 403 且本来有 `make download` 兜底、feeds/dl 应走 Actions cache、OpenWrt 插件是源码包非二进制）。🟢 编译产物、固件内容、业务功能、主题外观、`.config` 全部零改动，不用重刷；只是把外部素材来源和文档摆放整理好。另按用户要求把**两个机型的固件合并到唯一一个下载页**：新增 `publish` job（下载两个 artifact、`merge-multiple` 合并、重算覆盖全部产物的 `sha256sums.txt`、硬校验两机型齐备），`build` 不再各建一个 Release，`cleanup` 改依赖 `publish`；Release 说明合并成一份通用配置 + 机型↔文件对照表。每个机型出 **U-Boot web 刷机包** `nand-factory.ubi` 与 **系统内升级包** `sysupgrade.ubi`（源码树自带原生 sysupgrade 产物时自动改收原生包；否则是同一份 UBI 卷镜像按用途另命名的副本，**逐字节相同、仅命名与刷入命令不同**，说明里如实写明不伪装成两种固件）。另附《VS010 首次刷机后反复重启串口日志核验》：确认编译/刷写/FIT/内核启动全部成功、`Kernel command line` 与实机好固件 `/proc/cmdline` 逐字节一致（重复 `ubi.mtd` 是原厂行为，不可去重），日志在 0.782s 被截断故不猜根因，给出抓完整串口尾部与回滚方法。🟢 **编译产物内容、固件内文件、`.config` / DTS / bootargs 全部零改动**，编译成功的成果完整保留。自检 **PASS 第 29.31 次**。 |
| **r29.30** | **编译失败 run 46252359245 修复（47s 挂在 Download package，make 未启动）**。🔴 根因不是新 BUG：把线上 `248029a` 整个仓库快照拉下来逐文件比对，**327 个文件里只有两份 `.config` 没覆盖成功**（仍是 r29.28 版：`kmod-pptp` 关 / `luci-lib-fs` 开），其余 325 个（含全部 r29.29 脚本）逐字节正确 → 脚本按新口径复核（要求 `kmod-pptp=y`、`luci-lib-fs` 关）撞上旧 `.config` → 报「缺 kmod-pptp」+「luci-lib-fs 被 defconfig 拉回」+ 依赖预检停编。**修法：不再依赖上传 `.config`** —— `ensure-deps.sh`（defconfig 之前执行）新增「编译期包状态钉死」，无条件把 `kmod-ppp/pppoe/pppox/pptp` 写 `=y`、`luci`/`luci-lib-fs` 写 `not set`、清掉 `CONFIG_DEFAULT_*` 回流点；即使用户只覆盖这一个 2KB 脚本、两份 282KB `.config` 完全没传，CI 也自愈。🔴 按用户要求 **PPTP 只是编入内核模块（nf-conntrack / NSS 的编译期依赖），开机不加载任何 PPP 服务、用户态 `ppp`/`ppp-mod-pppoe`/`luci-proto-ppp` 仍全关，不拨号、不启动**。自检新增 r29.30 段：静态钉死清单 + 三条真跑（用线上旧版 `.config` 走 ensure-deps→模拟 defconfig→repair→复核→预检 全 rc=0；无自愈负例 rc=1 报精确包名）。🟢 业务功能 / 内核符号 / 主题 / 无线零改动。详见 `VS010-5.4-编译失败核验-46252359245.md`。 |
| **r29.29** | **编译失败 run 46249330356 修复（挂在 #15 Download package，1m55s，make 未启动）**。根因：r29.26 加的「编译前依赖预检」**报对了两条真断裂** —— `immortalwrt/luci @ openwrt-21.02` 的 `libs/luci-lib-fs/Makefile` 写死 `DEPENDS:=+luci +luci-lib-nixio`（硬依赖 luci 元包），而 `kkstone` QSDK 树里 `kmod-nf-conntrack` 的 `.packageinfo` Depends 含 `+kmod-pptp`；r29.26 关掉元包却留 `luci-lib-fs=y`，r29.4 把 `kmod-pptp` 当 PPP 协议关掉，defconfig 为满足依赖把二者 select 回 `=y`、repair 又关掉 → 预检抓到断裂直接停编。修法：① 两份 `.config` 把 `luci-lib-fs` 改 `is not set`（唯一依赖方 `luci-app-filetransfer` 早在 r29.5 已关，零连锁），`kmod-pptp` 改 `=y`（内核模块，与 r29.21 放行的 `kmod-ppp/pppoe/pppox` 同口径，不拨号；用户态 PPP / IPv6 协议包仍全关）；② `strip-protocols.sh` / `check-no-protocols.py` 同步清单，`kmod-pptp` 进 KEEP；③ 预检新增 `INTENTIONAL_OFF`，主动裁掉的元包/协议页依赖降为 notice 不硬停编，真漏编仍硬拦；④ 上游 3 份 Makefile 固化进 `reference/upstream/immortalwrt-luci-21.02/` 供取证；⑤ 自检新增静态 + 三条真跑（交付态预检 rc=0 / 旧配置被拦且报精确包名 / 模拟 defconfig→repair→复核→预检 全绿）。🟢 业务功能零改动。详见 `VS010-5.4-编译失败核验-46249330356.md`。 |
| **r29.28** | 全量核验 + 编译链加固（无新失败日志）。① 🔴 **发布块 POSIX 化**：r29.26 加的 `shopt -s nullglob` + bash 数组是 bash 专属，真跑 `/bin/sh` 下 `shopt: not found` → rc=127 把「编译成功」判成失败；改为 POSIX `for` + `FOUND` 计数，空产物防护/目录清单/`sha256sum *.ubi` 全保留，`/bin/sh` 与 `/bin/bash` 双真跑 rc=0。② `Validate real-hardware backup evidence` 的 `parse | tee` 加 `set -o pipefail`（旧版解析脚本挂了 tee 仍返回 0，护栏失效）。③ `timedatectl set-timezone` 加 `|| 兜底`（无 systemd runner 不再拖垮第一个 step）。④ Argon clone 失败给明确 `::error::`。⑤ `check-package-deps.py`：`=m` 算已编入（防误报）、按 `^Source-Makefile:`/`^Package:` 分块（块内空行不再漏 `Depends`）。⑥ `diy-part2.sh` 日志里已不存在的 `Replace Argon theme step` 改成现行 step 名。⑦ 端到端模拟：mock kkstone 源码树真跑 DIY part1（DTS/Device/board.d/2 个 BDF 注入 + preflight）、Assemble manifest（52 文件 + 3 个 rc.d）、DIY part2（strip/slim）、ensure-deps、模拟 defconfig 拉回 → repair → 复核 → 依赖预检、Rename；真实 Argon v2.4.3 树真跑主题装配（6 模板重写零残留 / menu-argon.js 13477 B / dark.css 22927 B / CSS 105339 B 零行首 @import）。详见 `VS010-5.4-全量核验报告-r29.28.md`。🟢 纯编译链加固，**运行期业务逻辑一字未动**。 |
| **r29.27** | 修「WDS 主/客开关不再自动切 .241/.242」。根因：`vs010-setup.js` 的「⑤ 管理 IP」**预填当前 IP**，保存时整表提交 → `mgmt_ip=.241` 写进 `user.cfg`，被 r29.18 的自定义守护误判成用户手动设过，从此切客户端锁死 `.241`。次要：`vs010-mode apply()` 用旧 `/etc/vs010/ipaddr` 反覆盖角色结果、`vs010-role` 未落实「AP 模式恒 241」。修法：前端留空=自动档（`autoMgmt()` 把 `.241/.242` 归一成空，只回显真自定义值）、后端 `mgmt_ip` 唯一允许显式清空且空/出厂值不回读旧值、`custom_ip()` 与 `apply()` 双保险过滤、删掉 ipaddr 反覆盖、落实 AP 恒 `.241`。**自动关联链路一字未动**（切角色 → `wds-pair set-role` → `converge` 5G 单 VAP + wifi reload + DHCP 硬关；扫描「选用」自动切客户端）。自检第 29.27 段：静态 + fake uci 真跑 5 场景 + 后端归一真跑 + 负例。🟢 纯运行期脚本，不碰 `.config`/workflow/defconfig，**不引入编译失败**；但改的是固件内文件，必须重编重刷。详见 `WDS主客自动切换说明-r29.27.md`。 |
| **r29.26** | 编译链预防性排雷（无新失败日志）：拉 `openwrt/luci @ openwrt-21.02` 的 `collections/luci/Makefile:14-17` 实证 `luci` 元包硬依赖 `luci-proto-ppp`/`luci-proto-ipv6`/`rpcd-mod-rrdns`/`luci-theme-bootstrap`/`luci-app-firewall`，而我们全设 `not set` → defconfig 拉回 + `package/install` 必报 `satisfy_dependencies_for` / Error 255。修法：不编 `luci` 元包与 `default-settings*`（含 `CONFIG_DEFAULT_*` 回流点），只编 `luci-base`/`luci-mod-*`/`uhttpd-mod-ubus` 等模块；中文由 `luci-i18n-*-zh-cn` + S18 lang 兜底；新增 `check-package-deps.py` 编译前依赖预检（几秒报精确包名，不用等 1 小时）；`Rename firmware` 加 `nullglob` 空产物防护；Release 文案 4 处过时口径纠正。详见 `编译链排雷报告-r29.26.md`。 |
| **r29.25** | 修 run `46229602551`：r29.24 在 `--repair` 之后多加的第二次 `make defconfig` 把刚关掉的 `luci-proto-ppp`/`luci-proto-ipv6`/`rpcd-mod-rrdns`/`kmod-pptp`/`ppp-mod-pppoe` 按源码树 select 原样写回 `=y` → 2m7s 挂在 `Download package` 硬校验。删掉第二次 defconfig，注释钉死「repair 之后绝不能再跑 defconfig」；顺带修自检漏洞（`assert 'ensure-deps.sh' in wf` 被注释里同名字样骗过）。详见 `编译失败核验-46229602551.md`。 |
| **r29.23** | 用户贴回 #6 run `46208402675`（commit `13bf171`，r29.22 上线后第一次真编译）。两个 job 跑到 **#16 Compile the firmware**（VS010 57m05s）后挂在 `package/install Error 255`，日志尾部停在 `Configuring dnsmasq-full.`，Annotations 只有 4 行 make 递归错误。抓取：页面 annotations 全文已拿到；`api.github.com` 的 jobs / logs / artifacts 均 **403 API rate limit exceeded**，raw step 日志需仓库 admin。根因四重证据：① 官方 `openwrt-21.02` 的 `include/target.mk:45-54` **DEFAULT_PACKAGES.router 第一行就是 `dnsmasq`**；② r29.7 把 `dnsmasq-full` 编回（AP 可选 DHCP），但 `strip-protocols.sh` 的 MUST 与 `check-no-protocols.py` 的 MUST_OFF **都漏了基础版 `dnsmasq`** → `make defconfig` 把 `CONFIG_PACKAGE_dnsmasq=y` 拉回，`--repair` 不关、复核不拦；③ 两包抢 `/etc/init.d/dnsmasq` 等 9 个文件 → `opkg check_data_file_clashes` / `Cannot install package dnsmasq-full` → `package/install` 返回 255（OpenWrt 官方 bug #15103 / FS#746 同款形态）；④ 诊断 `FATAL` 正则只含 `make ***` / `error:`，**漏抓 `Collected errors` 等 opkg 行**，所以 annotation 看不到真因。修复：`dnsmasq` 进 strip MUST（从 DEFAULT_PACKAGES.router 摘 token）与 check MUST_OFF（`--repair` 关闭 + 复核硬拦），`dnsmasq-full` 仍留 KEEP；诊断脚本补 8 个 opkg 关键词并新增 `[compile opkg 冲突]` 专报、workflow grep 同步；Release 验收文案去掉误导性的 `dnsmasq` grep；`verify.sh` 修掉旧 `grep ... | true` 无效断言、新增官方 DEFAULT_PACKAGES.router 真跑 + defconfig 拉回 → strip → repair → 复核 + 双包负例 + 官方冲突原文诊断真跑；RESULT 升 **PASS 第 29.23 次**。业务功能零改动，VLAN 保持 r29.22 状态不做。 |
| **r29.19** | 用户上传 r29.18 后核验：线上 `9c1d2da` 与本地 304 业务文件**逐字节 0 差异**、零冲突标记、线上 `sh verify.sh` PASS、98 个备份文件全保留。但**用真实 `jerrykuku/luci-theme-argon @ v2.4.3` 源码逐行核验 r29.17 新增的编译期主题装配步骤，又抓到 4 处会让登录页/后台打不开的硬 BUG**：① `sysauth.htm` 硬编码 `<%+themes/argon/out_header_login%>` 与 `<%+themes/argon/footer_login%>`，模板改名到 `themes/vs010-ubnt/` 后这两个 include 找不到 → **登录页 500**；② `header.htm` / `header_login.htm` 硬编码 `fs.readfile('/www/luci-static/argon/css/dark.css')`，argon 目录已不编入 → `dark_css=nil`，内联暗色样式为空；③ `out_header_login.htm` 的 `include("themes/" .. theme .. "/header_login")` 依赖 LuCI 模板变量，钉死成 `themes/vs010-ubnt/header_login` 更稳；④ `footer.htm` 的 `L.require('menu-argon')` 加载全局 `/luci-static/resources/menu-argon.js`，而该文件在 Argon 仓库 `htdocs/luci-static/resources/`、`cp` 只复制了 `luci-static/argon/` → **JS 404，LuCI 菜单不渲染**。另外 `cp -a` 在 `/tmp` 与 workspace 跨挂载时报 `Operation not supported`（沙盒实测复现），改 `cp -R`。**修法**：workflow 在复制模板后用 `python3` heredoc 统一重写 4 类路径（含页脚品牌 `ArgonTheme`→`WDS/AP（仿UBNT）`），断言零残留；复制 `menu-argon.js` 到 `openwrt/files/www/luci-static/resources/`；断言 `dark.css` 就位；`cp -R` 替 `cp -a`。🔴 顺带修掉自己刚写的 YAML 缩进坑：heredoc 内容必须与 `run: |` 主体同缩进，否则 `PYREWRITE` 结束标记不顶格 → python 报 `IndentationError`，`Assemble files` step 直接挂。真跑用**真实 Argon v2.4.3 clone 树**执行 workflow 的主题块：6 模板重写、零残留、`menu-argon.js` 13477 B、`dark.css` 22927 B、合并 CSS 105339 B 且零行首导入规则，全绿。自检新增 r29.19 段：YAML 解析 + `PYREWRITE` 顶格断言 + 从真实 workflow 提取主题块造 mock Argon 树真跑。RESULT **PASS 第 29.19 次**。`3000Q-VS010-固件/` 98 文件 / 79 MB 逐字节全保留。⚠ 改的是编译期 workflow 与自检，**必须重新触发 Actions 才生效**；沙盒没跑真实 `make`、没实机刷入 |
| **r29.18** | 用户问「WDS 改 IP 地址有没有影响，会不会被自动改回」，核验后**又抓到一个真 BUG**。逐行查 `vs010-mode` / `vs010-apply-config` / `vs010-role`：① 面板「⑤ 网络与本机」改 `mgmt_ip` 只写 `user.cfg` 并落 UCI，但**没写** `/etc/vs010/ipaddr`；② `vs010-mode apply()` 的 IP 决策**根本不读 `user.cfg` 的 `mgmt_ip`**，只按 role 硬给 `AP=.241 / WDS 主=.241 / 客=.242`，且只认 `/etc/vs010/ipaddr` 里的 `.241/.242`；③ 切 AP/WDS 模式会清 `applied` stamp → 重跑 `apply()` → **自定义 IP 被打回 .241/.242**，掩码也被 `/etc/vs010/netmask` 默认 `/22` 覆盖；④ 切 WDS 主/客滑块（`vs010-role`）的 `apply_now` 同样硬写 `.241/.242`。**修法：唯一真源 = `user.cfg` 的 `mgmt_ip`/`mgmt_mask`**。`apply-config` 保存时同步写 `ipaddr`/`netmask`；`apply()` 先读 `mgmt_ip`，有值就无条件采用（重启 / 切模式 / 切角色都不覆盖）并回写两个旧状态文件，无值才走出厂约定；`vs010-role` 新增 `custom_ip()/custom_mask()`，检测到自定义地址时**只切角色 + 无线 + DHCP 兜底，不改 IP**，输出明确提示。`scrub()` 每次开机仍不碰 `ipaddr`（原本就对）。自检新增 r29.18 段：静态断言三处同源 + **真跑四场景**（① 面板改 `.100/24` → user.cfg/旧状态/UCI 三处同步；② 切 WDS 客户端 → `role=sta` 且 IP 仍 `.100`；③ 清 stamp 切 AP 模式重跑 `apply()` 的 IP 决策段 → 仍 `.100/24`；④ 删掉 `mgmt_ip` 后切客 → 回到 `.242`，出厂约定不坏）。`STANDARDS.md` 第二十八节固化「管理地址归用户」，使用说明补 WDS 改 IP 的影响与注意事项（纯二层桥不影响转发；跨网段会影响 NTP 三台纯 IP 直连与 AP 模式 DHCP 池同段校验；重刷/恢复出厂才回默认）。RESULT **PASS 第 29.18 次**。`3000Q-VS010-固件/` 98 文件 / 79 MB 逐字节全保留。⚠ 改的是固件内脚本，**必须重编重刷**；沙盒没跑真实 `make`、没实机刷入 |
| **r29.17** | 用户提两件事：①「不编 Argon 主题，直接把仿 UBNT 主题编进固件」；②「默认密码 admin，我自己改了会不会被改回 admin」。**① 采纳，且顺带挖出更硬的真 BUG**：旧版 `vs010-ubnt` 目录只有一份 `cascade.css` overlay，**没有 `view/themes/vs010-ubnt/header.htm`**。LuCI dispatcher 按 `mediaurlbase` 的 basename 找 `themes/<name>/header.htm` → 即使 Argon 不抢默认值，后台也会因找不到模板报错。现在按用户方案做成**独立主题**：`.config` 两份 `luci-theme-argon` 改 `is not set`；workflow 把 Argon v2.4.3 **只当素材** clone 到 `/tmp/argon243`（不进 feeds / 不编包 / 无 `90_luci-theme-argon` uci-defaults），编译期把 `view/themes/argon/*` 复制成 `themes/vs010-ubnt/`（header/footer/sysauth 齐全）、`luci-static/argon/*` 复制成 `/luci-static/vs010-ubnt/`，CSS 合并为**单文件**（Argon 原版 + UBNT 覆盖，**零 `@import`**，不再引用不存在的 argon 目录）；`check-no-protocols.py` 把 `luci-theme-argon` 从 MUST_KEEP 移到 MUST_OFF（defconfig 拉回会被 `--repair` 关掉）；S18 只注册 `luci.themes.UBNT`；面板「⑦ 外观」删掉 argon/argon243 死选项，后台白名单只认 `ubnt`。**② 如实回答并修复**：旧版 `fix_login()` 每次开机无条件把 `/etc/shadow` 的 root hash 写回出厂 `$1$VS010Z$...`（admin）—— **用户改过的密码会被改回去**。现改成只在「空 / 锁定 / 仍是出厂 admin」时设 admin；一旦 hash 不是出厂值就 `return`，**开机绝不再动用户自设密码**。改密码走 LuCI「系统 → 管理权」或 `passwd root` 即可，重启不丢。🔴 自检新增 r29.17 段：真跑 A 造假 Argon clone 树执行主题装配（模板改名 + 资源 + CSS 合并 + 行首 `@import` 拦截）、真跑 B 造 mock shadow 四场景（空→admin / 用户自设→原样保留 / admin→幂等 / 锁定→admin）、真跑 C 后台 `theme=ubnt` 落盘且 argon/argon243/bootstrap 全拒；静态断言 Argon 包不编、check 清单同步、S18 只注册 UBNT、面板无死选项。RESULT **PASS 第 29.17 次**。`STANDARDS.md` 第二十七节固化。`3000Q-VS010-固件/` 98 文件 / 79 MB 逐字节全保留。⚠ 改的是 `.config` / workflow / 固件内脚本，**必须重编重刷**；沙盒没跑真实 `make`、没实机刷入 |
| **r29.16** | 用户再次确认「高级后台里面那个主题也要改成 UBNT」。逐行核验发现**之前几轮说『已经做了』但设备里不生效的真 BUG**：`S18 vs010-luci-fix` 把 `/luci-static/argon` 列为「尊重用户选择」的合法值，而 Argon 官方 `90_luci-theme-argon` 在**首启 uci-defaults（S10）**就会把 `luci.main.mediaurlbase` 设成 `/luci-static/argon`；S18（START=18）在其后跑，看到是合法值 → **不改** → 即使编出固件，新刷机高级后台仍是 Argon，UBNT overlay 形同虚设。第二处：`luci.themes` 段没有保险创建，LuCI「系统 → 语言与界面 → 设计」下拉里 **UBNT 项可能写不进去**。**修法**：① S18 先 `uci -q set luci.themes=internal` 保险建段，再注册 `luci.themes.UBNT`；② 主题选择改为「**有 `/etc/vs010/theme.chosen` 标记才尊重选择**」——首启无标记则无条件设 `/luci-static/vs010-ubnt`（覆盖 Argon 默认值），有标记才走原白名单；③ 状态页「⑦ 外观」/ 常用设置保存主题时写标记，用户主动切 Argon 仍不会被开机打回（r17 老 BUG 不复现）。🔴 LuCI 自带「设计」页切 Argon 不写标记 → 下次开机回 UBNT，这是刻意的：要回退请用状态页 ⑦ 外观。**真跑验证**：造 fake `uci` 环境实际执行 S18 的 `luci_fix()` —— 首启 argon+无标记 → UBNT、有标记+argon → 保持 argon、空值 → 兜底 UBNT，三例全过。自检新增 r29.16 段（含 themes 段保险 / 标记逻辑 / 面板写标记 / 三例真跑），RESULT 升 **PASS 第 29.16 次**；真 644 双入口、r29.15 全包+本补丁覆盖场景均 PASS；负例（删标记判断 / 删 themes 段保险）被拦。`3000Q-VS010-固件/` 98 文件 / 79 MB 逐字节全保留。⚠ 仍没跑真实 `make`、没实机刷入；**这次改的是固件内 init.d，必须重编重刷才生效** |
| **r29.15** | 用户贴回 Actions run `46133109897`（commit `dafcc56`，#3，1m46s，两个 job 全 Failure）。页面 Annotations **10 errors**：每 job 4 条 `::error::[r29.5]` + 1 条 `Process completed with exit code 1`，即 `ppp` / `ppp-mod-pppoe` / `ipv6helper` **被 defconfig 拉回**、`kmod-qca-nss-ecm-standard` **缺失**。🔴 自检这轮已 PASS（无 r29.14 相关 FAIL），挂在 **`Download package` 步骤的 `make defconfig` 之后硬校验**，仍没进 `make`。**根因两条**：① `tools/strip-protocols.sh` 旧版只遍历 `target/linux` 摘 `DEFAULT_PACKAGES`，**漏了 `include/target.mk` 里的 `DEFAULT_PACKAGES.router`**（OpenWrt 里 `ppp`/`ppp-mod-pppoe` 的真正来源）与 feeds 里的 `ipv6helper` → `make defconfig` 原样拉回；② `kmod-qca-nss-ecm-standard`（ECM 连接加速）依赖 NSS 驱动内部模块，r29.5 把 `kmod-qca-nss-drv-pppoe` 一并关掉 → 依赖不满足 → defconfig 把 ECM 取消 → MUST_KEEP 缺。**修法（源头 + 兜底双层）**：① strip 扫描范围扩到 `include/ target/ package/ feeds/` 下所有定义 `DEFAULT_PACKAGES` 的 Makefile / `*.mk`（限文本 <512KB）；② 两份 `.config` 把 `kmod-qca-nss-drv-pppoe` 设 `=y` —— 它是 **NSS 驱动内部连接加速依赖，不是 PPP 拨号协议**，用户态 `ppp` / `ppp-mod-pppoe` / `luci-proto-ppp` 仍全部编译期关闭，不会拨号；③ `check-no-protocols.py` 新增 **`--repair` 模式**：defconfig 后自动把被拉回的 MUST_OFF 强制 `is not set`、把缺失的 MUST_KEEP 强制 `=y`（ECM 被取消时一并恢复 NSS 依赖），打印 `::notice::`，**修完不再跑 defconfig**（避免二次拉回）；④ workflow 改成 `make defconfig → --repair → 无参数硬校验复核 → make download`，两道都过才继续。🔴 为什么必须加 repair 兜底：真实 kkstone 源码树的 `DEFAULT_PACKAGES` 定义位置与本地模拟未必完全一致，只靠「猜准路径」不够稳；repair 让编译能继续而不是硬失败，同时复核仍保证「没多余协议 + 加速/后台不缺」。自检新增 r29.15 段：两份模板 ECM+依赖在位 / PPP 协议仍全关 / strip 扩范围 / check 有 repair / workflow 四步顺序 / **真跑模拟「defconfig 拉回 3 协议 + 取消 ECM」→ repair → 复核 PASS** / 负例不 repair 仍被拦。RESULT 升 **PASS 第 29.15 次**。⚠ 页面里的 20 条 notices 不阻断：内核 `IP_MROUTE`/`IPV6_*`/`NAMESPACES` 被 Kconfig 拉回（sysctl 仍关死 v6）、`firewall`/`block-mount`/`libip6tc`/`luci-app-filetransfer` 被依赖拉回（运行期 kill_* / scrub 停掉）、`[preflight-VS010] dtc 预编译未通过` 是 DIY part1 阶段内核 dtsi/交叉 dtc 尚未就位的设计内软检查（静态花括号配对已过，r29.6 的 DTS 修复不受影响）。**全包 `VS010-全能包-r29.15.zip`** 仍以线上全量为底座，`3000Q-VS010-固件/` 98 文件 / 79 MB 逐字节全保留。⚠ 这次日志仍只到 defconfig 校验，**修完需重新 Run workflow 才知道 `make` 阶段是否还有问题**；沙盒没跑真实 `make`、没实机刷入 |
| **r29.14** | 用户贴回两份 Actions 完整日志（commit `cd08217`，08:20 UTC），两个 job 都挂在 **「Initialization environment」里的 `sh sourcebuild/tools/verify.sh`**，根本没进到 `make`。唯一 FAIL：`FAIL 扫描脚本缺或未注册`（r29.11 段），后续 `vs010-scan sh -n 通过` 却是 OK → **文件在、manifest 也注册了，挂的是 `[ -x "$SC11" ]` 这条断言**。根因：GitHub 网页上传把仓库所有脚本 mode 抹成 `100644`（线上 `git ls-files -s` 实证：`vs010-scan` / `vs010-mode` / `diy-part1.sh` / `verify.sh` 全是 100644），CI checkout 出来没有执行位；而沙盒挂载里文件恒为 777，所以本地「整树抹 664」模拟以前是**假 PASS**（`os.chmod` 在这个挂载上不生效），一直没暴露。🔴 这是**自检 BUG，不是固件/无线/DTS/UBNT 皮的问题**：workflow「Assemble files」本来就是 `install -m 644` + 对 `usr/sbin/* \| usr/bin/* \| etc/init.d/* \| www/cgi-bin/* \| *.sh` 强制 `chmod 755`，固件内权限有保证，自检不该查工作区 `-x`。修：① 断言改 `[ -f "$SC11" ]` + 已有 `sh -n`，权限交给编译期；② 新增静态护栏，扫描 `verify.sh` 自身若再出现 `[ -x "files/...` 或 `[ -x "$VAR" ]` 直接 FAIL（负例真跑能拦）；③ 新增 r29.14 段，同时断言 workflow 的 chmod 规则仍在。**全包 `VS010-全能包-r29.14.zip`**：以线上 `cd08217` 全量 301 文件为底座，用 r29.13 干净终态 + 本修复覆盖同名，🔴 **`3000Q-VS010-固件/` 98 个文件 / 79 MB 逐字节全保留**（用户备份仓库：ART、BDF、DTS、U-Boot、两个官方 factory.bin、刷机教程、argon-upstream 等一个不少），sha256 逐项比对 98/98 一致。验证：全包自检 PASS 第 29.14 次、**真 644 场景**（独立挂载把 302 文件全抹 0o644 且 stat 逐项确认生效）双入口仍 PASS、线上 `cd08217` + 全包覆盖场景 PASS、负例（塞回 `-x` / 删 chmod 规则）全被拦、冲突标记 0。⚠ 这次日志只到自检步骤，**修完需重新 `Run workflow` 才知道 `make` 阶段是否还有问题**；沙盒没跑真实 `make`、没实机刷入 |
| **r29.13** | 用户确认「连 LuCI 后台也变成 UBNT 风」。核验：r29.12 只有自研三界面（`/bridge/` `/ap/` `/ubnt/`）是仿 UBNT，LuCI 高级后台 `/cgi-bin/luci/` 仍是 Argon 2.4.3，两者在 OpenWrt 语境里是不同层。**用 overlay 方案零改动官方主题**：新增 `www/luci-static/vs010-ubnt/css/cascade.css`，第一条 `@import url("/luci-static/argon/css/cascade.css")` 复用 Argon v2.4.3 原版 CSS（`@import` 内部 `url('../fonts/...')` 相对于被导入文件解析 → 字体/图片零 404），其后用 `html:root` / `html body ...` 长选择器 + `!important` 覆盖成 UBNT 配色（深色侧栏 `#0b1422`、蓝主色 `#2f7bff`、浅灰底 `#f4f6fa`、白卡片 12px 圆角、胶囊按钮），**压过 header.htm 在 `<link>` 之后内联的 dark.css 与用户在 `/etc/config/argon` 配的主色**；侧栏与登录页用纯新增伪元素加「WDS/AP · UBNT STYLE」副标。🔴 **稳定性红线**：只改颜色/背景/边框/圆角/阴影/字体，绝不写 `display`/`visibility`/`position`/`width`/`height`/`float`/`overflow` 到既有元素（自检用正则剔除伪元素块后硬校验，误报 `min-width` 已排除），Argon 响应式与交互一字不动。编译期 workflow「Assemble files」把刚 clone 的 Argon v2.4.3 `htdocs/luci-static/argon/` 整目录复制到 overlay 目录补齐 `header.htm` 里 `<%=media%>/icon|fonts|img/...` 引用（零 404），再用清单里的 overlay CSS 覆盖回 `css/cascade.css`；**官方 Argon 文件零改动**，LuCI「系统 → 语言与界面 → 设计」随时切回 Argon。主题注册与联动：`S18 vs010-luci-fix` 注册 `luci.themes.UBNT`、默认 `mediaurlbase=/luci-static/vs010-ubnt`、白名单尊重用户选择；`S99 vs010-mode` 同套白名单（否则开机会把 UBNT 打回 Argon）；面板 ⑦ 外观 `theme` 扩 `ubnt`（默认）、`apply-config` 落盘映射。🔴 **顺手修一个真 BUG**：源码编译线里 Argon 目录本身就是 v2.4.3，`/luci-static/argon2` **不存在**，旧版 `luci.themes.Argon_243` 和 `apply-config` 的 `argon243 → /luci-static/argon2` 是点了就花屏的死选项 → 移除该注册、`argon243` 改映射到 `/luci-static/argon`；且旧版面板每次保存都会把 `mediaurlbase` 无条件写回 argon，会把新主题覆盖掉，已一并修。自检新增 r29.13 段（`@import` 唯一且位于所有规则前 / 高特异性 / 布局属性零改动 / S18+S99 白名单 / 面板三处联动 / manifest 注册 / workflow 资源复制 / mock 真跑 3 个 theme 值落盘），RESULT 升第 29.13 次。⚠ 改的是固件内文件与 workflow，**必须重编重刷**；沙盒没跑真实 `make`、没实机刷入 |
| **r29.12** | 用户要：① **2.4G 频段 20/40MHz 共存、5.8G 要 160MHz**；② **生成的固件要添加为 WDS/AP（仿UBNT）**。核验发现旧版只有一个 `htmode` 字段且**只作用到 5G**（`vs010-mode`/`apply-config` 的 2.4G 分支只写 channel、完全不写 htmode），2.4G 频宽根本没控制。**无线双频宽**：新增独立字段 `ht24`，全链路联动 `vs010-apply-config`（get/apply/save/case 白名单/defaults/AP 内联按 `hwmode` 分组）→ `vs010-mode` 开机脚本（5G/2.4G 双分支 + 非法残留跳过）→ `vs010-setup.js` 面板 ④ 两个独立下拉。默认 **5.8G `HT160` = 160MHz 满速**（QSDK `qcawifi.sh` 约定，HE160 写法会挂 5G，仍硬拦）、**2.4G `HT40` = 20/40MHz 共存**（20MHz 客户端照样能关联），可选 2.4G `HT20` 强制仅 20MHz / 5G 降 HT80·HT40。**交叉串写硬拒**：2.4G 写 HT160/HT80、5G 写 HT20 都被后台白名单挡掉（mock 真跑 4 个负例全过）；WDS 回程仍固定 5.8G 160MHz、2.4G 不参与桥接。**固件标识**：按「产品命名/标识」理解落地 —— 编译产物名加 `WDS-AP-UBNT`（前缀 `Nwrt-QSDK12.2-5.4-` 与 `-dual-squashfs-nand-factory.ubi` 后缀保持不变，不打乱下载脚本）、Release 名称与说明标注、新增 `/etc/vs010/product` + SSH `/etc/banner`（均注册进 `files.manifest` 会编进固件）、三界面侧栏/顶栏/title 与根跳转页均显示 **WDS/AP（仿UBNT）**。`verify.sh` 升级 PYHT 段（双白名单/开机双分支/AP 内联/wds-pair 160/双下拉）并新增 r29.12 段（mock 真跑合法双值落盘 + 4 交叉负例、标识全链路、命名前后缀不回退），RESULT 升第 29.12 次。README/STANDARDS/使用说明同步。⚠ 改 `.config` 无关、但改了固件内脚本/网页/workflow，**必须重编重刷**；沙盒没跑真实 `make`、没实机刷入 |
| **r29.11** | 用户要：网桥界面作为 WDS 客户端时，点一下「搜索」列出一堆 SSID，点选后填密码，并**自动关联 WDS 组的频段**。① 新增只读扫描脚本 `files/usr/sbin/vs010-scan`：按 `ath1/wifi1/wlan1/ath0/wifi0` 自己探测接口，主用 `timeout 8 iw dev <iface> scan`（cfg80211）、兜底 `wlanconfig list scan`，纯 awk 解析出 `ssid/bssid/freq/channel/band(5G·2.4G)/signal/enc`；隐藏 SSID 过滤、SSID 含空格括号正确 JSON 转义、兜底结果标 `approx:1` 注明估算；**零用户参数、零写入**（不写 UCI / 不 reload / 不重启），无工具/无接口/超时一律 `ok:0` + 明确 msg，绝不伪造 SSID。② `vs010_setup.lua` 加 `scan` 端点，仍在 `admin` 树继承 `sysauth`（未登录 403），零 HTTP 参数，输出直接透传。③ 共用 `vs010-setup.js` 的 ② WDS 分组加「🔎 搜索周边 WDS 主端 SSID」按钮 + 结果表（SSID/BSSID/频段/信道/信号/加密/选用，按信号排序）；点「选用」自动填 `peer_ssid`/`peer_bssid`，把 `ch5g`（2.4G 则 `ch24g`）设成主端信道，当前为主端时自动切到 WDS 客户端并明确提示，聚焦 `peer_key` 让用户手填密码；未登录按钮 disabled。④ **后台闭环不新增字段**：`ch5g`/`peer_*` 本就在 `apply-config` 白名单与 `user.cfg`，`vs010-wds-pair` 的 `resolve_wds()` 读 `ch5g` → `wireless.$d.channel`，读 `peer_bssid` → `wireless.$primary.bssid`，WDS 主客同信道才能建 4addr 桥；保存后仍一次 `wifi reload`、开机重读、重启不丢。⑤ 前端明确提示「扫描约 2–5 秒，桥接可能短暂抖动」，且扫描**不自动写配置**，必须点选用+填密码+保存，防误连。⑥ `verify.sh` 新增 r29.11 段：manifest / `sh -n` / 零参数纯只读 / Lua 词法 / **四例 mock 真跑**（iw 主解析含空格 SSID+5G ch36+2.4G ch6+隐藏过滤、wlanconfig 兜底、无工具、无接口）/ 前端联动字面 / 后台闭环 / 既有分组与全椭圆 / 3 张截图；RESULT 升第 29.11 次。README/STANDARDS/使用说明同步。**Chromium 真跑**：扫出 4 条 SSID，点「选用」后 `peer_ssid=WDS Bridge Z (5G)`、`peer_bssid=aa:bb:cc:dd:ee:01`、`ch5g=36`、角色自动切客户端、零 JS 错误；未登录按钮 disabled；出 `WDS扫描-全景.png`/`WDS扫描-面板.png`/`WDS扫描-竖屏.png` 3 张真渲染图。⚠ 改的是固件内网页资源与 LuCI 控制器/脚本，需重编重刷；未跑真实 `make`、未实机刷入，真机能否扫到取决于 5G radio 与驱动上报 |
| **r29.10** | 用户确认：把 UBNT 界面**正式替换 AP / 网桥界面**，且「所有界面和 OpenWrt 这界面能互相点开并能登录，都要有按钮互相访问」。核验发现 r29.9 已用共享皮肤把三界面做成同款 UBNT（两页只加 2 行 link+script、原有 GAUGE/模式守卫/DHCP 控制台/网口 6 列全留），但**互访只有侧栏五入口、没有登录/退出按钮、LuCI 六个视图只有一个按 mode 二选一的返回链接、根跳转页只有 3 个纯文本链接** —— 不满足「都要有按钮」。按「视觉已是替换、功能不推倒重写」的口径补齐：① `vs010-ubnt-skin.js` 新增 `.u-jump` 全界面互访条（概览/网桥/AP/常用设置/OpenWrt·LuCI/登录），两页动态生成、HTML 仍是恰好 2 行引入；新增 `auth(on)` 登录态函数，在原有 fetch hook 上加 `vs010_setup/probe` 分支用 `clone()` 读 `ok`，**复用共用控制台已发的 probe，零新增请求、零写入端点**（注入器里绝不出现 save/act）。② `vs010-ubnt.css` 加 `u-jump`/`u-auth`/`u-authstate`，全部 `u-*` 前缀不覆盖两页原选择器；竖屏 `overflow-x:auto` 横向滚动、不隐藏，手机上也能点全部 6 个入口。③ `/ubnt/` 加 `.jumpbar` + `setAuth()`；④ 根跳转 `/` 加 `.nav` 按钮条 + probe 登录态（不影响 `go()` 与 3 秒兜底）；⑤ LuCI 六个 `vs010_*.htm` 视图各加 `.vs010Nav` 统一按钮条（含「已登录 · 退出」），**保留**原 `vs010Back` 胶囊、`border-radius:999px`、`data-mode="auto"`、控制器 `vs010_home` 302 回跳。登录按钮按会话态切换：未登录「🔑 登录 LuCI」→`/cgi-bin/luci/`，已登录「🔑 已登录 · 退出」→`/cgi-bin/luci/admin/logout`，与 `vs010-setup.js` 的 `AUTH` 同源。`verify.sh` 新增 r29.10 段（逐页验 6 入口 / 登录态 hook / 退出链接 / 两页 2 行 / CSS 零覆盖 / Lua 词法 / 三页+根页内联 JS / 6 张截图），RESULT 升第 29.10 次。README/STANDARDS/使用说明同步口径。**Chromium 真渲染三页 × 两尺寸重出 6 张截图，未登录/已登录两态 × 三页共 6 次 DOM 验证全过、零 JS 错误**。⚠ 改动是网页资源与 LuCI 视图，需重编重刷；未跑真实 `make`、未实机刷入 |
| **r29.9** | 用户回「三个界面都要」—— 即 r29.8 给的 3 个方案里不要二选一，而是 **`/ubnt/` 概览 / `/bridge/` 网桥 / `/ap/` AP 三入口共存，且三个界面都做成 UBNT 风格**。做法：① 新建共享 `www/vs010-ubnt.css`（**只定义 `u-*` 与 `body.ubnt-body`，绝不覆盖两页任何原有选择器**）+ `www/vs010-ubnt-skin.js`（head 同步加载）；② 两页 HTML **各只加 2 行**引入，注入器在 `DOMContentLoaded` 把 body 非 script 子节点整体搬进 `.u-content`，外面套深色侧栏（宽屏 220px sticky / 竖屏顶部横向 pill）和顶栏 KPI 条 —— **不删、不重命名、不改写任何原有节点与 id**，GAUGE 圆环、时间徽章、网口 6 列、客户端、BDF、加速、守卫、共用控制台、模式守卫 `data-mode` 全部照常工作；`script` 节点留原位不重执行。③ KPI 数据靠 hook 原生 `window.fetch` + `Response.clone().json()` 拿，**零额外请求、不消费原页面 body**；调试中发现若同时接 `vs010-links` 会因它缺 `time/uptime/sys` 把 KPI 冲成「—」，改为**只 hook `bridge`/`apstatus` + 空值不覆盖**。④ 零写入：注入器不含任何 `save`/`act` 端点，未登录只读不变。⑤ 配色统一：两页原本深色，`/ubnt/` 从 r29.8 浅色切到深色（`--bg:#0e1520` / `--card:#132033` / `--soft:#17273c`），硬编码浅底改变量、红字改 `#ff7b7b`，三页一致。⑥ 导航五入口互通（概览 / 网桥状态 / AP 状态 / 常用设置 / 高级后台），当前页高亮；`demo/ubnt-预览.html` 同步。⑦ **顺带修一处口径回归**：两页 HTML 里 r28 写死的「本机 WDS 与 AP 均已关闭」红字与 r29.7「AP 可开 DHCP / WDS 硬禁」冲突，统一改新口径并加自检防回归。⑧ Chromium 真渲染三页 × 宽屏/竖屏共 6 次：侧栏注入、KPI 真填充（12%/34%/时间/运行）、原 GAUGE 时间徽章、原控制台、模式守卫、零 JS 错误全过；6 张截图存 `demo/`。`verify.sh` 新增 r29.9 段（三页资源 / 两页恰好 2 行 / 原有 id / CSS 零覆盖 / clone hook / 零写入 / 三入口 / 深色 / 静态文案 / JS / 截图），README/STANDARDS/使用说明同步。**两页入口未替换，三入口共存；共享 CSS/JS 需随包刷入** |
| **r29.8** | 用户问：AP / 网桥界面能不能做成 UBNT（UniFi）那种、是不是更直观；并要求 VS010 也按 3000Q 那样备份 6.4 内核用的 DTS 等文件。**界面**：判断是「有条件地更直观」—— 电脑/平板上 UBNT 信息分层（侧栏 + KPI + 拓扑 + 客户端表）确实一眼看清，但用户主要在手机竖屏访问，硬搬 224px 侧栏会挤压主区反而更慢。故做**零侵入预览页** `/ubnt/`：宽屏左侧深色导航 / 竖屏折叠成顶部横向 pill（外部组隐藏、主导航补「高级后台」）、4 张 KPI 大数字卡、上行链路拓扑、无线射频、客户端表、网口 6 格、时间与运行时长；复用 4 个公开 CGI 按模式自动选 `bridge`/`apstatus`，**不碰任何 admin 写入端点**，设置容器仍由受 sysauth 保护的 `../vs010-setup.js` 接管，`data-mode="auto"` 不跳转。**现有两页完全不动**（GAUGE 时间徽章 / 模式守卫 / 控制台加载全保留），是否正式替换等用户确认。`file://` 或 `?demo=1` 自动切内嵌 mock，`demo/ubnt-预览.html` 双击可看，另存 `demo/ubnt-宽屏.png`(1440×900) / `demo/ubnt-竖屏.png`(390×844) 两张 Chromium 真渲染截图；http mock 下三 CGI 联动 + setup.js 加载 + 零 JS 错误全过。**VS010 6.4 基线**：新建 `reference/vs010-6.4-baseline/`，40 项 / 8.6 MB —— `dts/`（r29.6 修正版 `ipq5000-vs010.dts` 59/59 配对、实机 `VS010-反编译DTS.dts` 311 节点、`vs010.dtb`、`ipq5018-pz-l8.dts`、switch OEM 档）、`bdf/`（2 个 131156 B 实机 ART 提取 BDF + boardid16/96 变体 + 原厂裸 `bdwlan.b10`/`qcn6122_bdwlan.b60`）、`art/`（1 MiB `VS010-smem_0-ART.bin` + 两份哈希）、`config/.config.vs010`、`source-snippets/`（Device / 02_network / ipq-wifi Makefile / `inject-vs010.py` / switch OEM / `make-vs010-bdf.py`）、`oem/`（MANIFEST、2 个 board 文件、`0-ART`/`0-MIBIB`/`0-APPSBL`/`0-APPSBLENV`/`0-CDT`/`0-TRAINING`、实机参数 log、整机 flash 备份）、`misc/`（DTS 来源、原厂 MTD 表、两机型核查报告、无线栈结论、取证、实机参数、SSH 日志、三方 U-Boot），`MANIFEST.json` 40 项 sha256 逐字节校验 + `README-6.4移植基线.md` 写清「可复用二进制 / QSDK 5.4 源码与 NSS 闭源驱动必须重做 / VS010 与 3000Q 的 GPIO·switch·分区差异 / 建议另起 6.4 仓库」。另打独立 `VS010-6.4移植基线.zip`。`verify.sh` 新增 r29.8 段（UBNT 零侵入 / 响应式 / JS / VS010 基线 MANIFEST / 基线 DTS 花括号 / 两页未被改动），README/STANDARDS/使用说明同步。**UBNT 页与基线是新增文件，刷机后即可访问；两页入口未替换** |
| **r29.7** | 用户要：① AP 界面加 DHCP 开关 / IP 地址段 / 获得时长（租期）；② 网桥与 AP 界面显示时间和运行时长；③ 把 3000Q 正常编译用的 dts/bdf 等备份出来作 6.4 内核移植依据。核验发现：时间和运行时长其实 **CGI 早已输出**（`bridge` 的 `uptime`/`time`、`apstatus` 同），但 r28 把 GAUGE 置顶改造后它们只留在 header meta，GAUGE 卡片里看不到；DHCP 状态字段也早有（`dhcp_server`），但**没有任何设置入口**，且 r29.5 刚把 `dnsmasq-full` 编译期删掉 —— 新需求与上一轮「删 DNS」直接冲突。按「开关=默认关、可开」的语义处理：① `dnsmasq-full` 编回（`dnsmasq_full_dhcp=y` 在位），但默认 `dhcp.lan.ignore=1` + init `disable`，**不开时零常驻、不占运行内存**，不算违背精简；`strip-protocols.sh` 不再剥离它，`check-no-protocols.py` 把它列入 MUST_KEEP（删了 AP DHCP 就失效，直接拒绝出包）。② `vs010-apply-config` 新增 `dhcp_enabled/dhcp_start/dhcp_limit/dhcp_leasetime` 四字段：白名单、IPv4 格式、1–253 数量、租期白名单（1m…24h / 60–604800 秒）校验；AP 模式联动 `uci dhcp.lan.{ignore,start,limit,leasetime}` + dnsmasq enable/restart，WDS 模式**硬禁止**（前后端双重，红字保留）；③ `vs010-mode` 的 `kill_dhcp()` 每次开机重读 `user.cfg` 恢复，重启不丢，AP 分支无条件 `ignore=1` 改条件化；④ `vs010-setup.js` 新增「⑥ DHCP 服务 · ADDRESS POOL」滑动开关分组，编号顺延到 ⑧，两页共用、顺序一致，WDS 模式整组 `disabled` + 锁定提示；⑤ 两页 GAUGE 的 `gaHead` 内加 `时间` / `运行` 两个 999px 椭圆徽章，render 从现有 CGI 字段填充，**不复活详细信息卡片**；⑥ 新建 `reference/rax3000q-6.4-baseline/`：13 文件（编译实际用的 `ipq5000-rax3000q.dts`、另一版 `ipq5018-rax3000q.dts`、2 个 131156 B BDF 容器、1 MiB ART、`.config.rax3000q`、Device/board.d/ipq-wifi 三个源码片段、U-Boot、刷机教程、DTS 核查报告）+ `MANIFEST.json`（12 项 sha256）+ `README-6.4移植基线.md`，明确「二进制板级资产可复用 / QSDK 5.4 源码·NSS 闭源驱动必须重做 / 建议另起 6.4 仓库」。README/STANDARDS 同步修正 r29.5 的过时口径。**改动涉及 `.config`、固件内脚本与界面，必须重编重刷才生效** |
| **r29.6** | 用户用 r29.1 编译：**3000Q 成功、`cucc_vs010` 失败**（`Compile the firmware` exit code 2，跑 1h19m40s；Node.js 20 deprecated 只是 warning）。GitHub API 限流 / 日志异步加载，原始编译日志取不到，改从本地 r29 全能包逐项静态核验 + 真跑复现，**找到确凿根因**：`sourcebuild/target/ipq50xx/ipq5000-vs010.dts` **花括号 59 个 `{` / 60 个 `}`**（r23 删 `button_reset`/`button_mesh` 时在 `&tlmm` 块尾多留了一行 `	};`），逐行深度轨迹在 L159 变 -1 并一路偏到文件末尾；3000Q 用源码树自带 DTS（63/63 配对）故编译成功。DTC 编译 DTB 发生在镜像打包阶段，正好对应「跑到最后才 exit 2」。修：① 删掉多余 `};`，DTS 59/59 配对；② `device-vs010.inc` 的 `DEVICE_PACKAGES` 删掉 `ATH11K_MEM_PROFILE_256M`（它不是包名，256M 内存档由 `.config` 的对应符号 + `image/Makefile` 的 `DTS_CPPFLAGS` 条件语句驱动；3000Q 定义里没有它）；③ `board-vs010.inc` 的 `1:wan` → `1:lan:4`（首启不生成 WAN）；④ `inject-vs010.py` 的 `CUCC VS010 (Unicom)` 去掉括号；⑤ 新增 `tools/preflight-vs010.sh`，在 `DIY part 1` 注入后立刻跑：Device 包列表无裸 config 符号、`TARGET_DEVICES`/`BuildImage` 顺序、DTS 花括号配对 + `cpp` 真预处理 + `dtc` 真编译、ipq-wifi 注册与 2 个 BDF 格式、board.d 不粘连/无 WAN、GNU make 真解析包定义；任一失败 `::error::` 立即停，不再等 1h；⑥ workflow `Compile the firmware` 改为 `tee` 全量日志，三轮重试全失败时把**错误行最后 100 条 + 日志最后 120 行**用 `::group::` 打在 step 输出末尾，以后不用翻截断日志。真跑：用 kkstone 真实 `image/Makefile`/`ipq-wifi/Makefile`/`02_network` 造源码树 → `inject + preflight` rc=0 全绿；负例（塞回内存档符号 / 塞回多余 `};`）被拦。**改的是编译链文件，必须重新编译** |
| **r29.5** | 用户要求「协议/插件越少越好，内核要有加速、响应快，删 WAN、删 DNS，但网桥/AP 正常、后台不报错、有线无线加速最好」。核验发现加速链路本来完整（NSS dp/drv/ECM/ssdk/meshmgr/fw + `MAC80211_NSS_SUPPORT` + TurboACC 全 `=y`），真正多余的是：① `dnsmasq-full` / `rpcd-mod-rrdns` 仍编入（r29.4 只关了服务没删包）；② WAN 只靠运行期 `scrub()` 删，编译期 `board.d` 仍生成；③ `.config` 里一堆 `luci-app-{passwall,ssr-plus,vssr,rclone,diskman}_INCLUDE_*=y` 空壳选项 + `block-mount` / `luci-app-filetransfer`；④ 内核 `IP_MROUTE` / `IPV6_MROUTE` / `IPV6_MULTIPLE_TABLES` / `IPV6_SUBTREES` / `IPV6_SEG6_LWTUNNEL` / `NAMESPACES` 仍开。修：① 两份 `.config` 各关 33 项，`strip-protocols.sh` MUST 加 `dnsmasq-full`/`dnsmasq`/`rpcd-mod-rrdns`、BEST 加冗余包、NOISE 清 5 类空壳 `INCLUDE_*`（**TurboACC / MAC80211_NSS 的 INCLUDE 不动**）；② 编译期往源码树 `package/base-files/files/etc/uci-defaults/99-vs010-no-wan` 追加脚本，在 `board.d/02_network` 之后删 WAN/WAN6/dhcp.wan6、清 ULA，**只动 UCI 不碰 switch/GMAC 寄存器**，运行期 scrub 仍兜底；③ 新增 `tools/slim-kernel.sh` 白名单式裁内核 L3 符号（组播/PIM/SCTP/DCCP/GRE/IPIP/VLAN/命名空间），**绝不碰 `IPV6`/`BRIDGE`/`STP`/`NF_*`/`NETFILTER`/`MAC80211`/`ATH11K`**；④ `check-no-protocols.py` 新增 **MUST_KEEP 硬护栏**：NSS 全链路 + `luci-mod-*` + `uhttpd`/`rpcd`/`opkg` + SSH/TTYD + `ethtool`/`swconfig` 缺任一直接 `::error::` 拒绝出包，`--no-keep` 供单元测试；⑤ README 修掉 r29.4 遗留的「`dnsmasq-full`、`firewall`」过时表格行，STANDARDS 第十六节固化。**NTP 服务器本就是纯 IP，删 DNS 不影响对时；CGI 读 resolv.conf 返回空值不报错。** 改动涉及 `.config` 与编译期工具，**必须重编重刷才生效** |
| **r29.4** | 用户问「IPv6 是关闭的吗？不要 PPP 等协议」→ 逐项核验发现：**运行期确实全关**（`kill_ipv6()` 每次开机 `network.lan.ipv6=0` / 删 `wan6` / `dhcp.lan.{ra,dhcpv6,ndp}=off` / 全网卡 `disable_ipv6` / 停 odhcpd；`scrub()` 再兜底），但**编译期根本没关**：两份 `.config` 里 `CONFIG_KERNEL_IPV6=y`、`CONFIG_DEFAULT_ppp=y` / `ppp-mod-pppoe=y` / `ipv6helper=y`，以及 `ppp` / `ppp-mod-pppoe` / `kmod-ppp*` / `kmod-pptp` / `luci-proto-ppp` / `kmod-qca-nss-drv-pppoe` / `odhcp6c` / `6in4` / `luci-proto-ipv6` / `ip6tables` / `libip6tc` / `kmod-*6` 全是 `=y` —— 包还在，占 flash、LuCI 里还能看到 PPPoE / IPv6 协议选项。修：① 新增 `tools/strip-protocols.sh`，在 `diy-part2.sh`（`cp .config` 之后、`make defconfig` 之前）把黑名单项改成 `is not set`，**并从 `target/linux` 的 `DEFAULT_PACKAGES` 按词摘掉 token**（这才是 `CONFIG_DEFAULT_*` 的真正来源，不摘会被 defconfig 拉回）；② 新增 `tools/check-no-protocols.py`，workflow 在 `make defconfig` **之后**硬校验，MUST_OFF 被拉回就 `::error::` 拒绝出包，BEST_EFFORT 只给 notice；③ sysctl 扩到 10 行（补 `lo`、RA / autoconf / forwarding / redirects）；④ 两份 `.config` 各关 26 项；⑤ 自检新增 12 条断言 + 真跑正负例。**内核 `CONFIG_IPV6=y` 有意保留**（QSDK/NSS 编译依赖，删符号会破无线/网口加速），实际网络层由 sysctl + 运行期关死，无 v6 地址/路由/协议页。改动涉及 `.config` 与编译期工具，**必须重编固件才生效** |
| **r29.3** | 按「仓库主页简短点，只介绍内核/插件/产物，修复让看其他日志」把根 `README.md` 压成 44 行：只留 **内核与平台 / 内置功能与插件 / 编译产物 / 编译 / 入口 / 资料索引** 六段，修复记录、实机参数表、边界说明全部移交 `CHANGELOG.md`、`STANDARDS.md`、`VS010-r29-使用说明.md`、`reference/vs010-oem/`。保留一行可复制的 LuCI 后台入口（满足路径提示基线）。自检断言改为「四段标题 + 索引 + 无修复表回流」，负例（把修复表塞回 README）会 FAIL。**纯文档改动，固件与编译链零改动** |
| **r29.2** | 回答「从 OpenWrt 高级后台怎么回网桥/AP 界面」时核验发现：原来只有「状态 → 网桥状态/AP 状态」的 **iframe 内嵌页**和「常用设置」顶部导航的 `/bridge/` `/ap/` 链接，LuCI 其它页面没有全局入口；且 3 处文案没跟上 r29（`vs010_ports.htm` 仍叫「已插网线 · 网口速率」、console/role 底部链接仍写「网口速率」、`vs010_role.htm` 有一个**空按钮区**并引用源码线根本不存在的 `vs010-theme` 命令）。修：① `vs010.lua` 注册**一级 leaf 菜单**「← 返回网桥/AP 状态」（写法同 LuCI 自带 logout，order 1 排最前），`go_home()` 按 `/etc/vs010/mode` 302 到 `/ap/` 或 `/bridge/`，**从后台任意页面一点就回独立状态页**；② 6 个 LuCI 模板顶部统一加 `border-radius:999px` 胶囊「返回状态页」按钮（bridge/ap 写死自身、console/ports/role 按 `mode`、setup 用根路径 `/` 自动按模式跳）；③ `vs010_ports.lua` 给模板传 `mode`；④ 删掉空按钮区与不存在的命令说明，改为「源码线编译期固定 Argon v2.4.3」的准确表述；⑤ 底部链接文案全同步「网口状态」。自检新增 12 条硬断言（负例删菜单 → FAIL）。**固件注入文件只动 8 个 LuCI 展示文件，编译链/无线/配置零改动，已刷机器不用重刷** |
| **r29.1 核验修复** | 拉取线上 `bb86bf6` 逐项核验后发现 1 个会让 **Actions 报 `Invalid workflow file`** 的 schema 隐患：`workflow_dispatch` 里 `vs010_experimental` / `vs010_switch_oem` 两个 `type: choice` 的 `options: [true, false]` 被 YAML 解析成**布尔**，`default: 'true'` 却是字符串 —— GitHub 要求 choice 选项必须是字符串，且 default 必须落在 options 内。已改为 `'true' / 'false'` 带引号。顺手把 `device` 默认从 `cmcc_rax3000q` 改成 **`all`**、描述去掉过时的「010 为实验」措辞，避免点 Run workflow 不改下拉时只出一个机型。自检新增硬断言：所有 choice 选项全字符串、default 合法、device=all、无裸布尔残留（负例能拦）。**固件内容与 r29 逐字节一致，刷过的机器不用重刷** |
| **r29** | 按「网口速率应该是网口信息 / 网口状态」把两页 NETWORK 里的端口块升级为 **网口状态 · PORT STATUS**：状态栏动态显示「N 个端口 LINK UP」，表格扩成 **内网 LAN / 接口 / 链接状态 / 链接速率 / 双工 / 速率来源** 6 列（链接速率保留、1000M→1G、PHY 实测来源标注不变），空态也有状态提示；setup.js 导航与 LuCI `vs010_ports` 菜单统一改名「网口状态」。按「状态栏、选项都做椭圆，两边圆弧」把 `.netSub / .portState / .badge / .pill / .dot / .tag / .gaBadge / 按钮 / nav 与 nav 选项 / 输入框 / 滑块 / 提示条` 全部 `border-radius:999px !important`（大卡片、多行日志块保持原圆角，避免整页变圆桶）；setup.js 自身 9 处圆角同步，页面 CSS 用 `!important` 压住运行时注入的样式，主题内单独打开设置页也生效。真实 Chromium 测 computed `border-radius` 确认为胶囊，并新增 r29 硬断言 |
| **r28 核验修复** | 按「无法编译 / 网页打不开 / 无线无法使用」逐条深挖，揪出并修掉 **4 个真 BUG**：① **致命** `vs010_setup.lua` 的 `jesc()` 把真实换行/制表符嵌进字符串字面量，Lua 编译报 `')' expected near '\'` → 整个 controller require 失败，**LuCI 后台 500、设置面板 probe/save 全挂**（真跑 Lua 编译器复现）；重写为合法转义。② `luci-base` postinst 会把 `uhttpd.main.index_page` 设成 `cgi-bin/luci`，导致 `/www/index.html` 永不返回，**「只输 IP 跳网桥界面」根本没生效**；`vs010-luci-fix S18` 显式指回 `index.html`。③ r27 把 `HE160/HE80/VHT80` 放进频宽可选值，但本源码线用 QSDK `qcawifi.sh` 的 `11axa + HT160` 表示 HE160，写 HE160 会让 **5G radio 起不来**；白名单收紧到 `HT160/HT80/HT40`，开机脚本对非法残留值跳过，前端下拉同步。④ 内网 LAN 编号按「第几个已插线的口」递增，只插第 3 个物理口会错标成 `内网LAN1`，且 `br-lan` 也混进表格；改成按物理口固定映射 `eth0\|lan1→内网LAN1 … eth3\|lan4→内网LAN4`，br-lan 直接过滤。新增 `tools/luacheck.py` 纯标准库 Lua 词法护栏（负例能拦住旧 jesc）；自检加编译链 YAML/run 块/manifest 护栏、links CGI 造 mock sysfs 真跑、10 个后台负例；真实 Chromium 核验 `/`→`/bridge/` 跳转、两页 3 环表/7 分组/高级按钮/内网LAN1·1G、未登录锁定且状态可见，零 JS 错误 |
| **r28** | **两界面统一布局 + 默认网桥 + 右上角高级后台**：两页顶部顺序强制一致 `GAUGE（置顶）→ SETUP → NETWORK`，详细 CPU/内存数值卡片与「连接端口」整块不显示；GAUGE 保留 3 环 + 无线芯片温度。网口按真实物理口改名 `内网LAN1/2`（CGI 新增 `lan` 字段，br-lan 不占号），`1000M → 1G`（node 真跑 `—|10M|100M|1G|2.5G`），AP 的 LAN 表也并入 NETWORK。新增 `www/index.html`：**刷完默认网桥**，只输管理 IP 自动跳 `/bridge/`（3 秒兜底）；状态 CGI 公开只读、写入仍只在 LuCI admin 树。两页右上角固定「⚙ 高级设置后台」→ `/cgi-bin/luci/`。**日志中亦注明直达路径**：浏览器直接访问 `http://<设备IP>/cgi-bin/luci/`（默认 `http://172.10.10.241/cgi-bin/luci/`，不带尾斜杠 `/cgi-bin/luci` 亦可）即可进 OpenWrt / LuCI 后台；界面「查看日志 / 一键自检」输出首行与后端日志末尾均带此路径。⚠ r28 起根路径 `/` 改为状态页自动跳转，**不再直达 LuCI**。修 2 个截图实测真 BUG：删除详细 DOM 后 `render/drawSys` 空引用（全 guard 化）、深色主题下 SETUP 白底卡片文字几乎不可见（强制深色）。包内附 `demo/` 两个界面离线演示页与截图 |
| **r27** | **一机型一包 · 双模式 · 界面即控制台**：`matrix` 去掉 `mode`，VS010 / 3000Q 各只编 **1 个** `-dual` 固件（名字仍带 `YYYYMMDD-HHMM`），`default_mode` 只定首启；AP ⇄ WDS 在页面里切，后台清 LuCI 菜单缓存 + `uhttpd reload` + 重跑首启配置，主题菜单与界面**自动跟着换**，2 秒自动跳到对应页，手动输错网址也自动引导。设置面板扩成 **7 分组 / 27 字段**：新增 2.4G·5G 独立 SSID 密码、频宽、发射功率、WMM、MU-MIMO、管理 IP/掩码、设备名、STP、NTP、主题切换；维护区支持一键自检 / WDS 状态 / 机器狗 / DHCP Snooping / 日志（LuCI 白名单枚举、固定命令零参数）。开机脚本 `apply_radio()` 重读全部射频项，重启不丢。修 2 个真 BUG：① `vs010-mode` 无条件把主题打回 1.7.2（切 2.4.3 后开机被覆盖）→ 改为尊重用户选择；② 新增字段用 `eval "V_$k=$v"` 赋值，SSID 含空格/括号会被当命令执行 → 改显式赋值。明确「改 root 密码 / 升级 / VLAN 回 LuCI」边界，避免与开机密码归一打架 |
| **r26** | **常用设置面板 + 鉴权 + 运行期切模式**：所有写入端点放到 LuCI admin 树（继承 sysauth，未登录 302 / 403），零裸 CGI；直接输网址时状态可见但配置锁定并引导登录。网桥页内嵌**左右滑动开关**（左 WDS 主 `.241` / 右 WDS 客 `.242`），客户端可填主端 SSID / 密码 / BSSID；AP 页可改 SSID/密码；两页与主题「常用设置」共用 `vs010-setup.js`。新增可设 **5G/2.4G 信道**（`auto`=ACS）、**SSID 信号剔除值**、**最低连接保持时间**、**AP ⇄ WDS 工作模式**。联动唯一入口 `vs010-apply-config`：字段白名单校验 → 原子写 `user.cfg`(600) → uci wireless → 一次 `wifi reload`；`vs010-mode` / `vs010-wds-pair` 开机重读，重启不丢；空字段保持原值。🔴 **口径变化**：第 20 次「物理排除另一模式页面」会让切模式后打不开，改为**逻辑隔离**（两套都注入、菜单只注册当前一套、页面 mode 守卫），仍不串界面。自检新增 6 负例 mock + 模式切换真跑 |
| **r25** | **全能包 / 单线**：移除融合线全部资产，只留 `build-source.yml`；BDF·CDT·MIBIB·ART·U-Boot 等 10 个实机二进制落库 `reference/vs010-oem/`（带 sha256）；`VS010-实机参数.log` 逐项注明「实机读取、✅ 可直接使用」；网桥/AP 界面新增**链接速率**与**无线芯片温度**；**网桥只用 5G**（2.4G 关闭）、**AP 用 2.4G**；去开机 `sleep 15`、loop `35s→5s / 60s→120s`；关 `autocore-arm`；`STANDARDS.md` 写成每版硬验收项；解析工具加 sha256 缓存，不再重复拉取/解包 |
| **r24** | 解析用户上传的 NAND 备份（15 分区 sha256 全匹配）：MIBIB **16 分区**实证、`rootfs 0x00900000/0x06e00000`；U-Boot `godsun 2026-08-14` 单槽；env.bootargs 只给 console → `bootargs-append` 双硬断言不可删；CDT 无 wifi board-id；BDF body 改从本机 ART 提取（100% 校准）；源码线隔离进 `sourcebuild/` 解决 workflow 同名合并冲突 |
| **r23** | 按实机 `vs010.dtb` 修正 VS010 板级参数：GPIO34(wps)/33(mesh)/31(pwr)、bootargs 补 `ubi.mtd=rootfs swiotlb=1`；switch 实机档做成可选开关（默认保留已验证档） |
| **r22** | 010 无线修复：注入 `board-cucc_vs010.ipq5018/.qcn6122` BDF 容器 + 双频段 Q6/m3 固件，与 3000Q 包互斥防 `CONFLICTS` |
| **r21** | 从「官方 factory.bin 融合重打包」切到 `kkstone/immortalwrt-ipq50xx @ openwrt-21.02` 真实 `make`；编译期装 Argon v2.4.3；两份 `.config` 精简包集合 |
| **r20** | 4 个 procd 常驻 loop 合并为单常驻 `vs010-tick`；网桥/AP 界面物理隔离 |
| **r15~r19** | `/bridge/` `/ap/` 丰富状态页、链接速率 PHY 兜底、单 5G SSID 收敛、模式隔离白名单 |

🔴 贯穿所有版本的三条红线：**WDS 两端都绝不能开 DHCP 服务端**、
**不重建 radio / 不 `wifi down`**、**SSH + 串口 + TTYD 必须可用**。

| **r29.22** | 用户贴回 #5 Actions run `46158686724`（commit `6e10aa6`「修复 ECM 依赖并增强编译失败诊断」，即 r29.21 补丁上线后的**第一次真编译**）截图：两个 job 又挂在 #16 `Compile the firmware`（VS010 41m04s / RAX3000Q 53m24s，15:13→16:26 UTC），Annotations **3 errors, 3 warnings, 10 notices**。**这次日志抓到了**：r29.21 加的诊断生效——`[compile 错误行]` annotation 全文 4090 字符 / 34 行，前 23 行是上游 QSDK Makefile 的非致命依赖警告，第 24-34 行是**真正的致命错误**：`./include/linux/../../net/8021q/vlan.h:86:61: error: 'struct net_device' has no member named 'vlan_info'`（连续 8 次）、`:136:30: error: implicit declaration of function 'vlan_dev_priv'` `[-Werror=implicit-function-declaration]`、`:138:12: error: dereferencing pointer to incomplete type 'struct vlan_dev_priv'`，两个机型**逐字相同**。完整日志 artifact 也生成了（`compile-log-cucc_vs010-46158686724` 51KB / `compile-log-cmcc_rax3000q-46158686724` 51KB），但匿名下载 `/actions/artifacts/{id}/zip` 返回 **401 Requires authentication**（仓库 owner 登录后可下）；`actions/jobs/{id}/logs` 仍是 403 admin。🔴 **根因（上游源码实证）**：`target/linux/generic/config-5.4` 里原本是 **`CONFIG_VLAN_8021Q=y`**；QSDK 的 `qca-ssdk` / NSS 驱动编译期直接 include 内核私有头 `net/8021q/vlan.h`，用到 `struct net_device.vlan_info` 与 `vlan_dev_priv()`（这两个只在 `CONFIG_VLAN_8021Q` 开启时存在）；而 r29.5 的 `sourcebuild/tools/slim-kernel.sh` 把 `VLAN_8021Q` **误列进裁剪黑名单**，把 `=y` 改成 `# CONFIG_VLAN_8021Q is not set` → 关掉后内核 `-Werror` 直接编不过。更讽刺的是：BLACK 里其余 14 个符号在 `generic/config-5.4` 里**本来就是 `is not set`**，slim 对它们是 no-op，**唯一真正改掉的一行恰好就是炸掉 QSDK 驱动的那行**。r29.21 修好 ECM 包依赖（`kmod-ppp/pppoe/pppox`）后，编译第一次真正走到内核模块阶段，才把这颗 r29.5 埋下的雷引爆；#4 因依赖断裂根本没编到这里。**修法（6 项，功能零改动）**：① `slim-kernel.sh` BLACK 移除 `VLAN_8021Q` 及 `NET_IPGRE/NET_IPIP/NET_FOU/IP_SCTP/IP_DCCP`（后 5 个本来就是 no-op，留着只会在上游改成 =y 时再次误裁）；`FORBID_EXACT` 加 `VLAN_8021Q`、`FORBID_PREFIX` 加 `VLAN_`；新增 `KEEP_EXACT={'VLAN_8021Q'}`，**把被改成 `is not set` 的 `CONFIG_VLAN_8021Q` 主动修回 `=y`**，并加「generic/config-5.4 整行缺失时自动补 =y」总兜底；② `compile-error-annotation.py` 升级：FATAL 正则只收致命行，`NOISE` 单独识别 `WARNING: Makefile '...' has a dependency on '...', which does not exist` 并剔除，连续重复行去重（原来 8 条相同 error 占满 40 条配额、把 `make[...] *** Error 1` 挤掉），**额外输出 `[compile 日志尾部]` annotation**（最后 60 行原文，即使失败行不匹配任何正则也能看到 make 停在哪），噪声计数单独给 warning 不再冒充 error；③ `verify.sh` 同步 r29.5 护栏断言、升级 r29.21 annotation 断言、新增 r29.22 段（证据链静态断言 + slim 真跑「保留/修回」+ 诊断真跑「去噪/日志尾部」+ 负例「VLAN_8021Q 塞回黑名单被护栏拦住」），RESULT 升 **第 29.22 次**；④ 文档 `CHANGELOG.md` / `sourcebuild/CHANGELOG.md` / `修复说明.md` + 新 `编译失败核验-46158686724.md` 全量同步。**验证**：双入口 `sh verify.sh` PASS；slim 真跑三场景（保留 =y / 被改成 not set 修回 / 整行删除自动补）；诊断脚本真跑（23 条噪声剔除、致命行在前、日志尾部独立 annotation）；workflow YAML + 14 run 块 `bash -n` 全过；负例（关回内核 PPPoE / 删 annotation 脚本 / 删 REPO_REF / 删核验报告）全被拦；`3000Q-VS010-固件/` 98 文件与线上 **0 差异**。🔴 **沙盒没跑真实 `make`、没实机刷入**；重编是最终判据。若再红：`[compile 错误行]` 现在只剩致命行、`[compile 日志尾部]` 有最后 60 行原文，完整日志在 `compile-log-*` artifact（owner 登录可下），直接贴回来按真实报错接着修 |
| **r29.21** | 用户贴回**本仓（5.4 老仓）** Actions run `46148627475`（commit `abec1c6`，#4，两个 job 全 Failure，**第一次真正跑进 `make`**：`Compile the firmware` #16 VS010 28m34s / RAX3000Q 50m55s，前 15 步全 success）。**日志拉取说明**：公开页面显示 *Sign in to view logs* + *This step has been truncated due to its large size*；`api.github.com` 的 `jobs/{id}/logs` / `runs/{id}/logs` / `attempts/1/logs` 全部 `403 Must have admin rights to Repository.`（GitHub 要求仓库 admin 才能下载原始日志，匿名/只读拿不到），`check-runs/{id}` 的 `output.text` 为空 → **真实 make 报错行未能下载**。已拿到的是：jobs API 的 step 时间线、15/13 条 annotations（2 errors + Node20 warning + 9 条 r29.15 repair notice + VS010 特有 2 条 dtc 预编译 warning）、失败 commit 全量源码、以及上游 `kkstone/immortalwrt-ipq50xx @ openwrt-21.02` 真实源码树。**根因（上游源码实证，非猜测）**：上游 `package/kernel/qca/qca-nss-ecm/Makefile:37-41` 的 `KernelPackage/qca-nss-ecm/Default` 明确 `DEPENDS:=... +kmod-ipt-conntrack +iptables-mod-extra +kmod-qca-nss-drv +kmod-pppoe ...`，`kmod-qca-nss-ecm-standard`（第 96-101 行）继承它；但 r29.4/r29.5 把 `kmod-ppp` / `kmod-pppoe` / `kmod-pppox` **连同用户态 PPP 一起**列进 MUST_OFF，两份 `.config` 里这三个内核模块全是 `is not set`，而 `CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y`；r29.15 的 `--repair` 又在 `make defconfig` **之后**强行写回 ECM=y 且注释明说「修完不再跑 defconfig，避免二次拉回」→ **依赖解析被绕过，ECM 缺 `+kmod-pppoe`，`make` 编到 NSS/ECM 阶段必然失败**。两个机型同挂、28~51 分钟、三轮 make 全挂，与「编到大包才炸」完全吻合；`修复说明.md` 早已预告「两次都还没进到 make，修完需重新 Run 才知道 make 阶段是否还有问题；若又挂在 Compile the firmware，把新日志贴回来」。**修法（7 项，功能零改动）**：① `strip-protocols.sh` 与 `check-no-protocols.py` 的 MUST_OFF 放行 3 个**内核** PPPoE 模块（用户态 `ppp` / `ppp-mod-pppoe` / `luci-proto-ppp` / `ipv6helper` 仍全关，绝不拨号），并把它们加进 KEEP；② 两份 `.config` 把 `kmod-ppp` / `kmod-pppoe` / `kmod-pppox` 改 `=y`，依赖链在 defconfig 阶段就闭合；③ workflow `env` 新增 `REPO_REF` 锁死上游 commit `e1ea5628d486979252a5dd7e507f335381b3ed59`（分支会滚动，43 分钟失败不可复现就没法定位），Clone 步骤校验/切到该 sha 并写 `source-commit.txt`；④ 新增 `sourcebuild/tools/compile-error-annotation.py`：编译失败时把错误行转成多行 `::error::` annotation（换行 `%0A`、行内 `%` 转 `%25`），直接出现在页面 Annotations / checks API，不再被巨型 step 输出截断；⑤ 新增 `Upload compile log on failure` step（`if: failure()`）把 `/tmp/vs010-build.log` 留成 artifact；⑥ Compile 失败摘要的 grep 增加 `No space left on device` / `Killed` / `Cannot allocate memory`（磁盘/OOM 也能一眼看到）；⑦ `verify.sh` 同步 r29.4/r29.15 断言、新增 r29.21 段（静态证据 + 负例「关回内核 PPPoE 会被硬校验拦住」+ annotation 真跑），RESULT 升 **第 29.21 次**。**验证**：双入口 `sh verify.sh` PASS；沙盒零网络模拟（`ECM-SIM`）用上游真实 DEPENDS 证明「修复前缺 `kmod-pppoe`、修复后依赖闭合、strip/repair 真跑不回归」；YAML 合法 + 14 个 run 块 `bash -n` 全过；负例（.config 改回 `kmod-pppoe is not set`）顶层自检 FAIL 拦住。🔴 **沙盒没有跑真实 `make`、没有实机刷入**；重编若再红，错误行已在 Annotations、完整日志在 `compile-log-*` artifact，直接贴回来按真实报错接着修。`3000Q-VS010-固件/` 98 文件 / 79 MB 一字未动 |
| **r29.20.1** | 用户提供 OpenWrt main commit `fb90296c322ac7231091782cf92db8868ccfeb7a`（`qualcommax: ipq50xx: spi-qpic-snand: default to 4-bit ECC`，PR 18795）问「是否有 3000Q 和 VS010」。**逐项核验结论：对上游设备名单「有 RAX3000Q、没有 VS010」，对本仓库固件「两台都不适用，不加入」**。① 补丁只落在 `target/linux/qualcommax/patches-6.6/` 与 `patches-6.12/`（现另有 6.18），改的是 **Linux 6.x 主线驱动** `drivers/spi/spi-qpic-snand.c` 的 `qcom_spi_ecc_init_ctx_pipelined()`；② 官方 `qualcommax/ipq50xx` snapshots 镜像列表确有 `cmcc_rax3000q`（及 `cmcc_pz-l8` / `cmcc_mr3000d-ci` / GL-B3000 / WRC-X3000GS2 等），**没有 `cucc_vs010`** —— VS010 目前只有第三方 `whmzsu/vs010-openwrt` 基于 PZ-L8 的改编（自述 GPIO 可能有差异、有砖风险）；③ 本仓库是 `kkstone/immortalwrt-ipq50xx @ openwrt-21.02`、`CONFIG_LINUX_5_4=y`、`CONFIG_TARGET_BOARD="ipq50xx"`、QSDK12.2 闭源 `qpic_nand`，**源码树里根本没有 `drivers/spi/spi-qpic-snand.c`**，实测把补丁对 5.4 风格树跑 `git apply --check` → `error: drivers/spi/spi-qpic-snand.c: No such file or directory`，放进 `sourcebuild/patches/` 会被 `Apply user patches` 的 `::error::` 拦下（保护生效，不是 BUG）；④ **触发条件也不成立**：补丁修的是前置 commit `01b72ce61e8f` 删掉 board DTS 写死的 `nand-ecc-strength`、改由驱动从芯片读 `reqs->strength` 后「部分芯片声明 1-bit ECC 被拒」的问题；本 5.4 线仍写死（VS010 实机反编译 FDT `<4>` / `<512>`，RAX3000Q 参考 DTS `<8>` / `<512>`），不走该路径。修法：不改固件、不加补丁，只在 `sourcebuild/patches/README.md` 固化 6 项评估结论 + 使用说明/日志补述，并在 `verify.sh` 加三条防误加断言（README 含评估、目录内禁 `spi-qpic-snand.c` 补丁、两份 `.config` 必须仍 `CONFIG_LINUX_5_4=y` / `ipq50xx`）。RESULT **PASS 第 29.20 次**（固件内容零改动，仅文档与自检）。`3000Q-VS010-固件/` 98 文件 / 79 MB 逐字节全保留。⚠ 本包**不用重编重刷**；只有将来另起 6.6/6.12 qualcommax 仓库时该补丁才相关，且那些源码树已自带 `0401-...patch` |
| **r29.20** | 用户三问：①「Argon 不是不编了吗，怎么又要编」→ 逐行核验后确认**误会**：两份 `.config` 都是 `# CONFIG_PACKAGE_luci-theme-argon is not set`，workflow 把 `jerrykuku/luci-theme-argon @ v2.4.3` clone 到 `/tmp/argon243` **只取 Lua 模板 + CSS + JS 素材**，改名重写成独立主题 `vs010-ubnt`，**不进 feeds、不编 ipk、不执行 Argon 的 uci-defaults**；r29.19 修的正是这些素材里的硬编码路径，不是重新编 Argon 包。②「WDS 桥接后界面要显示信号值、距离、无线速率」→ 核验发现 `www/cgi-bin/bridge` 的 `rf` 对象**早就有** signal/avg/noise/SNR/tx·rx bitrate/MCS/width/channel/dist_text/dist_note/retry，`/bridge/` 也已有「射频链路 · RF LINK」卡，但排在 GAUGE/SETUP/NETWORK 之后且 `/ubnt/` 概览只有硬编码 demo 数据。r29.20 新增共享 `www/vs010-linkcard.js`，三页（`/bridge/` `/ap/` `/ubnt/`）在 **GAUGE 之后同序置顶**一张「无线链路 · RF LINK」卡：WDS 模式显示信号值 dBm + 质量、桥接距离（**明确标注 RSSI 路径损耗估算、非实测**）、TX/RX 无线速率，外加 SNR/底噪/信号均值/频宽·MCS/信道·频率/发射功率/重传率/链路预算/对端 MAC/角色/对端空闲 11 个椭圆 pill；AP 模式切换为客户端信号均值·最强值·最高 TX/RX 速率，**不伪造距离**。数据全部来自现有 CGI、零新增请求、公开只读、未登录可看、无信号一律留白。修掉 `/ubnt/` 的假 `channel:'auto'/htmode` 口径（改用 `j.rf`），离线预览加 `?demo=wds`。③「nand 补丁加入了吗」→ **如实答：没有**。全仓零 `.patch`/`.diff` 文件、workflow 零 `git apply`；现有 SPI-NAND/QPIC 支持来自 kkstone 源码树自带 `&qpic_nand` DTS + `qcom,smem-part`（U-Boot 经 MIBIB 填充）+ 实机 `0:TRAINING` 备份（只备不写）。新增**可插拔补丁机制**：`sourcebuild/patches/`（当前只有 README，如实注明「NAND 补丁尚未加入」）+ workflow 在 `DIY part 1` 之后新增 `Apply user patches (NAND / board fixes)` step，放 `.patch`/`.diff` 进去就 `git apply --check` 再 `git apply`，不匹配 `::error::` 停下不硬编；无补丁打印 notice 跳过。请把具体补丁文件或来源给我核对版本后再落位，**不凭猜测编造补丁内容**。自检新增 r29.20 段：三页同序/共享 JS 注册/`node --check`/DOM mock 三场景（WDS·AP·未关联）+ chromium 三页真渲染零 JS 错误 + NAND step/README/补丁数 + **Argon 包防回归断言**（两份 `.config` 必须 `is not set`）。RESULT **PASS 第 29.20 次**。`3000Q-VS010-固件/` 98 文件 / 79 MB 逐字节全保留。⚠ 改的是固件内网页与编译期 workflow，**必须重编重刷**；沙盒没跑真实 `make`、没实机刷入 |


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
