# VS010-5.4 · R149 WDS 日志校准 + UBNT 界面补漏增量包

> **打在 R148 总合并包之上**（覆盖同名文件），不是可刷 `.ubi`。
> 本轮把你贴的**完整 WDS010 开机日志 + `vs010-bdf-check` + `iw reg get` + 两张截图**逐行对过，
> 定死了 3 个「文件级根因」和 3 个「配置级根因」——都不是猜。

批次 2026-12-14 · Linux 5.4.164 / QSDK 11.5 · AP / WDS 双固件共用补丁层

---

## 先给结论：为什么 R148 打完还是白按钮、没网口信息、无线不启动

| 现象 | 日志/截图证据 | 文件级根因（本包定死） |
|---|---|---|
| 高级后台很多白色按钮 | 图25：`常规设置/日志/时间同步/语言和界面/ZRam 设置` 浅灰白 tab + 红 X | `ubnt-dark.css`（82K，含 `body:not(.nw-ui) .cbi-tabmenu` 全量补漏）是**独立文件，没有任何 CSS 引用它**。6.18 仓靠 `S99 nwrt-entry-guard` 开机追加到主题 CSS，R148 移植时漏了 S99 → LuCI 原生后台只有 cascade.css 尾部 R99 段生效，原生控件没染到 |
| WDS 界面没有网口信息 | 图26：LuCI 原生状态总览（DHCPv6 租约/无线/已连接站点），无线卡白底淡字、无端口面板 | ① `nwrt-port-status.js` fetch 的是 6.18 的 `/cgi-bin/nwrt-state`，5.4 端点叫 **`/cgi-bin/vs010-state`** → 永远失败；② 该 JS **没被任何页面 `<script src>` 引用**；③ 自研 `overview.htm` 端口白名单写死 6.18 DSA 的 `lan1~lan4`，而 5.4 实机只有 `eth0/eth1` 双 GMAC（`ip a` 实证）→ 读出来全空 |
| 无线没启动 / SSID 默认 / N 20MHz / 不是 WDS 主 | 日志 ⑥ 原话「converge 只把 ssid=WDS-Z 写进 UCI，不下发到正在跑的 VAP」；`iw dev wlan1 info`: `channel 157, width: 20 MHz (no HT)`；图26 `SSID: OpenWrt` | ① UCI `radio1.hwmode='11axa'` + `htmode='HT160'` 混用，5.4 hostapd 解析不了 → 掉到 `20 MHz (no HT)`；② UCI 与运行态 VAP 不闭环；③ `default_radio1.wds` 未置 → 界面只有 `Master`，不是「WDS 主」 |
| LED 开机红 | 日志 ⑧ 判读「开机若不是绿，先看 DTS default-state / **`vs010-led-apply status`**」 | R148 只有 `vs010-led` / `vs010-led-tick`，**没有日志点名的 `vs010-led-apply`**，按诊断去查会 command not found |
| QCN6122 BDF 缺 | 日志 ① `🔴 缺 /lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin` | 实机在用的是 `ported-3000d-5.4` 档（IPQ5018 131156 B / `d5e813cd…`），R148 的 `bdf-5.4.164/` 是 6.18 VS010 payload 移植实验档（131133 B），**不是同一档**，默认不该混刷 |
| 开机有线要插拔 | WDS 日志时序与 AP 一致：`3.4366 modules-boot.d` → `3.479 preinit 四次 Failed to connect` → `8.6728 modules.d / 8.728 ssdk` → `12.708 gpio26 -517` → `14.4649 GMAC eth0/eth1` → `37.90 br-lan`；`eth0 NO-CARRIER state DOWN` / `eth1 LOWER_UP` | R148 ① 三层修复（SSDK 提前 / DTS phy-reset-gpio / 运行期软重训）**对 WDS 同样适用，无需新增**。差异：WDS 的 br-lan 没有 `192.168.1.1/24` 残留（AP 有），脚本条件判断已兼容 |

---

## ① 白色按钮 / 白色无线卡：把补漏 CSS 真正并入加载链

`files/www/luci-static/ubnt/cascade.css`、`main.css`、`login.css` 已在**尾部逐字节追加** `ubnt-dark.css` 全文（82K），`@import url("/luci-static/bootstrap/cascade.css")` 仍保持文件第一条规则（CSS 规范要求，不能挪）。

这样图25 的 `.cbi-tabmenu li > a`、`.cbi-button`、红色 X（`.cbi-button-negative`）、图26 的 `.ifacebox` / `body:not(.nw-ui) .ifacebox-head` 全部被 `body:not(.nw-ui)` 段染成深底 + UBNT 蓝，`!important` 优先级压过 bootstrap 原生白底。零新增文件、零运行时开销，纯 CSS 加载，点击响应不变（用户要的「丝滑」不受影响）。

## ② 网口信息：三处一起修

- `files/www/luci-static/ubnt/nwrt-port-status.js`：端点改 `/cgi-bin/vs010-state?light=1`（回退 6.18 的 `nwrt-state`）；`port_detail` 在 `vs010-state` 的 light 分支之前输出，格式 `name=c:speed:duplex:rx:tx` 与 JS 解析一致；`host()` 增强——原生状态页没有「端口状态」标题时自建带标题的深色容器，插到「已分配的 DHCPv6 租约」之前；自研页已有 `.nw-ports` 时不重复建面板。
- 四个视图（`admin_vs010/overview.htm`、`status.htm`、WDS/AP `setup.htm`）挂上 `<script src="/luci-static/ubnt/nwrt-port-status.js">`。
- `overview.htm` 端口白名单改**动态**：`eth0 eth1 lan1 lan2 lan3 lan4` 里按 `/sys/class/net/*/carrier` 实际存在取，5.4 显示 eth0/eth1 双 GMAC 真值（carrier/speed/duplex），6.18 DSA 机型仍显示 lan1~lan4，互不串味。
- `usr/sbin/vs010-theme-inject` + `etc/init.d/vs010-theme-inject`：给 LuCI **原生** `themes/ubnt/footer.htm` 只**追加一行 script**（幂等标记 + `.r148` 备份），不覆盖模板、不动 `sysauth`/`dispatcher`，避开 `dispatcher.lua:427` 白屏。🔴 若实机是 ucode 化或主题名不是 ubnt，脚本只报告不硬改；此时网口信息仍可在自研概览 / 运行状态 / 常用设置看到。

## ③ 无线：HT160 解析不了 + UCI 不下发 VAP + WDS 主未置

**口径依据（不是猜）**：6.18 仓 README 出厂无线写的是 `CN · 149 · HE80 · 20dBm（802.11ax / Wi-Fi 6）`；本轮 WDS `iw reg get` 的 `phy#1 (self-managed) country CN` 只给 `(5735 - 5835 @ 80)`，**自管理域没有 160MHz 带宽**。banner 那句「仅 5.8G 160MHz」是 5.4 老仓口号，与 CN 域 @80 不符，继续挂 `HT160` 只会掉回 `20 MHz (no HT)`。

`usr/sbin/vs010-apply-wireless-preset` WDS 档改为：`radio1 = 11axa / HE80 / ch149（非 DFS）/ country CN / txpower=28 / disabled=0`、`default_radio1.ssid=WDS-Z` + `mode=ap` + **`wds=1`（WDS 主 / 4-address）**、`radio0.disabled=1`（2.4G 彻底关）。AP 档保持 AP 日志实证的 `US / HE80 / ch149 / HE40` 不动。`uci batch` 逐项改，不碰 path/type/network/encryption。

`etc/init.d/vs010-wds-firstboot` 补上「零 reload 护栏」缺的那一半：**首启一次受控下发**。幂等标记 `/etc/vs010/firstboot-wifi.done`；等收敛锁释放 → 等 `wlan1` 出现（日志 17.9s QCN6122 注册）→ 只用 `wifi up radio1` 让 netifd 按已渲染 UCI 重建 5G VAP，**不做全局 `wifi reload`**（用户「自己改模式就死机」的撞车点）；回读 `iw dev wlan1 info` 必须 `ssid WDS-Z` 且 80/160MHz，最多 3 次定向重试，失败只留 `.failed` 标记 + 日志，**不重启、不改 role/mode、不新增常驻**。

`vs010-state` 里 R145 的 `mode_label='WDS 主'` 与 `wds=1` 对齐，界面不再只是笼统的 `Master`。

## ④ LED：对齐日志点名的脚本名

`usr/sbin/vs010-led-apply`：`status` 只读打印 mesh/pwr/yellow 的 brightness + trigger 并判「开机绿灯态」；`apply` 强制 `mesh=1 / pwr=0 / yellow=0` + `trigger=none`。与 R148 的 `vs010-led`（boot 尽早点绿）/`vs010-led-tick`（只统计 wlan* 增量，WIFI 有数据才黄闪）共用 `led.conf`，两个固件同一份规则，不另起一套、不新增常驻。

## ⑤ QCN6122 BDF：同档补缺，不换档

`usr/sbin/vs010-bdf-derive-qcn6122`：核源 `IPQ5018/hw1.0/board-2.bin` 必须是 `131156 B / d5e813cd…`，才**逐字节复制**到 `QCN6122/hw1.0/board-2.bin`；已有非同档文件则拒绝覆盖。不改容器名、不改 payload、不改 `@493`、不引入 6.18 payload。

🔴 如实边界：这是**补缺**不是换 BDF。日志 ⑤ 已实证「两个 phy 已注册 / 两次 qmi caldata downloaded: type: 2」，QCN6122 缺文件时 5G 靠 `caldata_1.bin`（本机 ART）照样起得来，所以 ① 的红字是警告不是致命。若 Q6 侧按 `qmi-board-id=96` 匹配而容器内只有 36 的键，仍可能不命中，需实机 A/B；起不来立刻 `board_bdf=stable` 重编 + `sysupgrade -c`。**BDF 补不了 ART**，逐机校准仍从本机 `0:ART` 取。

## ⑥ 开机有线：R148 三层对 WDS 原样生效

WDS 日志时序与 AP 逐项对齐（只是整体晚约 5s：ECM 36.05 vs 30.30、br-lan 37.90 vs 32.22），根因相同 → `modules-boot.d/40-qca-ssdk`、DTS `phy-reset-gpio` patch、`vs010-lan-ready` 软重训三层不用改。唯一差异：WDS 的 `br-lan` 只有 `172.10.10.241/22`，没有 AP 那份 `192.168.1.1/24` 残留，脚本里的条件清理对 WDS 是 no-op，不会误删。

---

## 用法（打在 R148 之上）

```sh
unzip VS010-5.4-R149-WDS日志校准与UBNT界面补漏.zip && cd VS010-5.4-R149-WDS日志校准与UBNT界面补漏
sh tools/verify-patch.sh                       # 包自检 RESULT: PASS
sh tools/apply-patch.sh --list                 # 看覆盖清单
sh tools/apply-patch.sh <R148解包目录或注入层根>  # 覆盖同名文件（自动 .r148 备份）
# push → Actions → VS010-5.4 · Build 5.4 firmware → Run workflow → 6 build / 12 .ubi
```

冷启动验收：`vs010-fix-verify`（新增 ⑥ WDS 段、⑦ 界面补漏段）、`vs010-led-apply status`、`vs010-bdf-check`、`iw dev wlan1 info`、`ip -br link`。

🔴 改了 `files/**` 必须重编重刷（factory 别勾保留配置）+ Ctrl+F5 清缓存；DTS patch 仍须按 FROZEN54 实机 DTS 校正 phandle/极性；`vs010-theme-inject` 的原生页注入属实机验证项，不假装一定生效。

## 回退

覆盖工具每次备份原文件到 `.backup/<时间戳>/`；固件侧 `board_bdf=stable` 重编 + `sysupgrade -c`。

## 目录

```
files/www/luci-static/ubnt/{cascade,main,login}.css   并入 ubnt-dark 全量补漏
files/www/luci-static/ubnt/nwrt-port-status.js        5.4 端点 + 自建面板 + 去重守卫
files/usr/lib/lua/luci/view/admin_vs010/overview.htm   动态端口白名单 + 挂 JS
files/usr/lib/lua/luci/view/admin_vs010/status.htm     挂 JS
files.wds/.../setup.htm                              挂 JS
files/usr/sbin/vs010-apply-wireless-preset            WDS 档 HE80/CN/ch149/wds=1
files/etc/init.d/vs010-wds-firstboot                  首启一次受控下发
files/usr/sbin/vs010-led-apply                       日志点名脚本 status/apply
files/usr/sbin/vs010-bdf-derive-qcn6122               同档补缺（零字节改动）
files/usr/sbin/vs010-theme-inject + init.d            原生页幂等注入
files/usr/sbin/vs010-fix-verify                       + WDS 段 + 界面段
docs/WDS日志逐条对照.md                                证据索引
tools/                                                覆盖工具 + 自检
```
