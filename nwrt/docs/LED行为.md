# VS010-6.18-R104 · 指示灯行为（实机确认版，覆盖以下旧章节）

> ✅ **唯一真值**：2026-12-06 用户 `nwrt-led-set cycle` 四组轮播肉眼确认，
> 并与 5.4 老仓 `ipq5000-vs010.dts` r29.63 注释、`VS010-反编译DTS.dts`（原厂 FDT）
> 三方互证。之前所有「两颗单色灯 / 软件不能染绿 / ACTIVE_LOW 推导」的推断**全部作废**。

| 组合 `<power>,<status>` | 颜色 | 物理 |
|---|---|---|
| `0,1` | **绿**（默认） | GPIO33 绿亮、GPIO31 红灭 |
| `1,0` | 红 | GPIO31 红亮 |
| `1,1` | **红黄** | 两路同亮混色 |
| `0,0` | 全灭 | 两路都灭 |

- `power` 路 = GPIO31 = `led-power` = **红**
- `status` 路 = GPIO33 = `led-status` = **绿**
- 6.18 是 `GPIO_ACTIVE_HIGH`，逻辑 `1` = 写 `max_brightness`，不需要 invert

## 红灯根因与修复

6.18 上游 `ipq5018-cucc-vs010.dts` 的 `led-running = &led_power`（红灯）且
**没有 `default-state`**；官方 `diag.sh set_state done` 点亮 running → 红灯常亮。
5.4 靠 `default-state`（mesh 绿 on / pwr 红 off）压住了红，6.18 上游漏抄。

R103 三处同时修：
1. `nwrt/board/cucc_vs010/dts/` 的 `led-boot/led-running` 改指 `&led_status`，
   补 `color=<LED_COLOR_ID_GREEN/RED>` 与 `default-state`（绿 on / 红 off）；
2. `inject-dts.sh` 在 Checkout 上游后**强制写入编译树**（`board-fallback.sh` 的
   「不覆盖上游」会让只存档的改动完全不生效）；
3. S98 `nwrt-led-color` 开机 `clear_all()` 清官方残留后再按真值点亮，S99 再兜一次。

## 收发闪红黄

`LED_TRAFFIC_MODE=netdev`：绿路常亮，红路 `trigger=netdev` + `tx/rx=1` →
空闲 `0,1` 绿、有包 `1,1` 红黄。内核无 netdev trigger 时降级
`nwrt-led-traffic` 守护（dual 语义，空闲 1s / 忙 0.2s）并 WARN，不静默跳过。

`nwrt-led-set status | cycle | combo 0,1 | traffic auto|off | green|red|amber|off | scan`

---

# LED 行为 · R46 → **R63 现行口径（覆盖）**

> 🔴 **R63 最终覆盖（2026-12-01）**：用户要求「刷机后指示灯变绿色，WIFI 和 LAN
> 有活动时**绿色闪烁**」。R46 是「绿灯常亮 + 蓝/红另一颗灯闪」，不满足；且 R46
> 候选串全是 5.4 QSDK 名字，6.18 上游 VS010 DTS 两颗灯没写 `color`
> （`led-status` GPIO33 / `led-power` GPIO31），一个都命中不了 → 就绪灯根本找不到。
>
> **R63 现行**：绿色就绪灯常亮，其余灯全灭，**同一颗绿灯**挂 netdev trigger
> （`link=1` 常亮 + `tx/rx=1` 有活动闪），默认绑 `eth1`；通用兜底发现 LED；
> 补编 `kmod-leds-gpio`；`FALLBACK_DAEMON=0` 默认零常驻。
> `TRAFFIC_MODE=alternate` 保留为可选（绿 / 第二颗灯交替，拉守护）。
> 详见 `docs/R63-LED与STP口径变更.md`。下面 R46 正文保留作历史，冲突处以 R63 为准。
>
> 🔴 **R63 勘误**：R46 写「`br-lan` 的计数天然含全部有线与无线收发」是**错的**。
> Linux 桥转发报文不经过 br-lan netdev 统计，NSS 卸载的更不经过
> （老仓实测 eth0/eth1 各 989 Mbps 时 br-lan 只有 52）→ 已改绑 eth1。

# LED 行为 · R46（启动成功绿色 + LAN/WIFI 收发闪）

> 对齐 5.4 老仓 `sourcebuild/files/etc/init.d/vs010-led`、
> `vs010-led-apply`、`vs010-led-traffic`（r29.46），按 6.12 sysfs 命名适配。

## 硬件事实（不能吹）

老仓实机反编译 FDT：

```
VS010：led_mesh = GPIO33 ACTIVE_LOW（label mesh，off）
       led_pwr  = GPIO31 ACTIVE_LOW（label pwr，on）
       只有两颗【单色】GPIO LED，没有 RGB
RAX3000Q：red:status GPIO24 / green:wan GPIO19 / blue:status GPIO17（三颗单色）
```

🔴 **软件不能「把灯改成绿色」** —— 单色 LED 物理颜色由硬件决定。
能做的是**选哪颗常亮**：6.12 DTS 把 GPIO33/GPIO19 标为 `LED_COLOR_ID_GREEN`
（sysfs 名 `green:wan`），R46 默认让它当「系统就绪灯」常亮。
若实机 `green:wan` 物理其实是红灯，改 `led.conf` 两行对调即可，
**不用改 DTS、不用重编**。

`color` / `function` 只拼 sysfs 名，不改变物理颜色（R38 已写过这条）。

## 为什么「刷完亮红灯」

1. 官方 `diag.sh`：boot 闪 `led-boot`、preinit/failsafe 点 `led-failsafe`、
   done 后把 `led-running` 设成 `trigger=none, brightness=255` 死常亮。
   本仓 VS010 DTS 的 `led-failsafe = &led_pwr`（sysfs `red:lan`，DTS 标 RED），
   所以任何 preinit 阶段的遗留都会表现为红灯。
2. 🔴 **R38 引入的 `nwrt-led` 从没开机执行过**：workflow 建 rc.d 链接的
   `for pair in 18:… 19:… 21:… 22:… 23:… 24:…` 里**没有 nwrt-led**，
   灯完全交给官方 diag.sh。R46 补 `97:nwrt-led` 链接（START=97，
   在 done=95 / led=96 之后最终接管），并把所有非就绪灯清掉。

## 行为

| 灯 | 行为 |
|---|---|
| 就绪灯（默认 `green:wan`） | 系统启动成功 → `trigger=none` + `brightness=1` **常亮** |
| 流量灯（RAX3000Q `blue:status` / VS010 `red:lan`） | LAN/WIFI 有收发 → **闪烁** |

**一颗流量灯覆盖 LAN + WIFI**：`wlan0` / `wlan1` 都桥进 `br-lan`，
`br-lan` 的 `rx_packets` / `tx_packets` 天然含全部有线与无线收发。
想只跟 5G：把 `led.conf` 的 `TRAFFIC_DEV` 改成 `wlan1`。

### 双模自适应（零编译链风险）

| 模式 | 条件 | 做法 | 占用 |
|---|---|---|---|
| **原生** | `/sys/class/leds/<流量灯>/trigger` 含 `netdev` | `trigger=netdev` → `device_name=br-lan` → `interval=50` → `link/tx/rx` 各写 1 | **零 CPU、零常驻** |
| **兜底** | 内核没编 netdev trigger | 单 sh 守护，200ms 内建 `read` 读计数，变化才翻转（约 2.5Hz），无流量即灭 | 1 个 ash / 零 fork |

Linux 4.16+ / 6.12 的 `ledtrig-netdev` ABI 是
`device_name / interval / link / tx / rx`，**没有 `mode` 文件**（OpenWrt
base-files 2018 起逐个写 3 个文件），按官方写法实现，没照抄旧 API。

守护进程**必须重定向 stdout/stderr**：常驻进程若继承调用方管道，
父进程（init.d / 自检 subprocess）会一直等 EOF 挂死。

## 文件

| 文件 | 作用 |
|---|---|
| `files/etc/init.d/nwrt-led` | START=97 `boot()` 等 br-lan 最多 10s → `apply start`；R41 起零 procd 常驻 |
| `files/usr/sbin/nwrt-led-apply` | 就绪灯常亮 + 流量灯 netdev/守护；`start/stop/status`；路径可注入供 mock 真跑 |
| `files/usr/sbin/nwrt-led-traffic` | 兜底守护，200ms 内建 read、零 fork、trap 收干净 |
| `files/etc/nwrt/led.conf` | `READY_CANDIDATES` / `TRAFFIC_CANDIDATES` / `TRAFFIC_DEV` / `TRAFFIC_INTERVAL` 可配 |
| `files/usr/sbin/nwrt-led` | R38 旧状态机保留（兼容既有自检），不再开机自启 |

`stop()` 只停守护 + 灭流量灯，**保留就绪灯常亮**（服务停了系统仍在跑）。

## 候选串（两台一套配置通吃）

```
READY_CANDIDATES=green:wan,green:status,green:status
TRAFFIC_CANDIDATES=blue:status,red:status,red:lan
```

- VS010 → ready=`green:wan`(GPIO33)，traffic=`red:lan`(GPIO31)
- RAX3000Q → ready=`green:wan`(GPIO19)，traffic=`blue:status`(GPIO17)

## 如实边界

- **未实机复验**：哪颗物理是绿/红需要用户确认；单色 LED 无软件改色方案。
- `netdev` trigger 是否编进 6.12 内核未实证 → 脚本自动探测并降级，不假装成功。
- R38 旧 `nwrt-led` 的 `ok/warn` 状态机保留但不再自启，避免两套逻辑抢同一颗灯。
