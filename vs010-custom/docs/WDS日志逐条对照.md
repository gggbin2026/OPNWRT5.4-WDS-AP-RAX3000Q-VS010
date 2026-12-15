# WDS010 日志逐条对照（R149 证据索引）

固件：`Nwrt-QSDK12.2-VS010-5.4NSS-WDS-UBNT-Linux5.4.164-QSDK11.5-256M-20261214-155359-17MiB-squashfs-nand-factory.ubi`
U-Boot：`Model: CUCC VS010 (ipq5018-cucc_vs010)` / `Config(s): config@mp02.1, config-mp02.1` / DRAM 256 MiB / NAND DS35M1GA 128 MiB
banner：`WDS 网桥 · 仅 5.8G 160MHz · 2.4G 已关闭` / 管理 IP `172.10.10.241`

## A. 开机时序（与 AP 日志逐项对齐，整体晚约 5s）

| WDS | 事件 | AP | 结论 |
|---|---|---|---|
| 3.4366 | `kmodloader: /etc/modules-boot.d/*` | 3.4201 | SSDK 不在这一批 |
| 3.4790 | `init: - preinit -` + 4× `Failed to connect to the switch` | 3.4602 | preinit 跑在 SSDK 之前 |
| 8.6728 | `kmodloader: /etc/modules.d/*` → 8.7281 `ssdk_switch_device_num_init` | 8.6128 / 8.6654 | SSDK 晚 5s |
| 12.7089 | `qca_ar8327_gpio_reset: gpio26 request failed, ret:-517` | 12.6392 | EPROBE_DEFER 丢 link 事件 |
| 14.4649 | `nss_dp_gmac: Registering netdev eth%d(qcom-id:1/2)` | 14.4649 | 两个 GMAC |
| 36.0540 | `ECM init` | 30.3056 | |
| 37.9038 | `br-lan: port 1(eth0) blocking/disabled` | 32.2234 | eth0 状态被固化 |
| 37.9521 | `port 2(eth1) forwarding` | 37.9489 | 只有 eth1 通 |

`ip a`：`eth0 <NO-CARRIER,...,UP> master br-lan state DOWN` / `eth1 LOWER_UP state UP` / `br-lan 172.10.10.241/22`（**无** AP 那份 `192.168.1.1/24`）。
→ R148 三层修复对 WDS 原样成立；条件清理 192.168.1.1 对 WDS 是 no-op。

## B. 无线硬件（已正常，不是 BDF/ART 问题）

```
17.5287 ath11k c000000.wifi: chip_family 0x4 board_id 0x24 (=36)   IPQ5018
17.9993 ath11k soc:wifi1@c000000: board_id 0x60 (=96)                QCN6122
17.7537 / 18.2297  qmi caldata downloaded: type: 2  ×2
[VS010] ART ok: caldata.bin / caldata_1.bin
```
`vs010-bdf-check` ⑤：两个 phy 已注册、iw dev 有无线接口、dmesg 无 minimal performance / 无 Q6 phyrf 断言。
🔴 ① `缺 /lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin` 是**警告**：缺了 5G 仍靠 caldata_1.bin 起得来。

## C. 无线配置与运行态不闭环（本轮核心）

`vs010-bdf-check` ⑥ 实读：
```
wireless.radio0.hwmode='11axg'  htmode='HT40'
wireless.radio1.hwmode='11axa'  htmode='HT160'
wireless.default_radio0.ssid='WDS-Z'  default_radio1.ssid='WDS-Z'
wlan1: operstate=up  ssid WDS-Z  type AP
       channel 157 (5785 MHz), width: 20 MHz (no HT), center1: 5785 MHz
★ converge 只把 ssid=WDS-Z 写进 UCI，不下发到正在跑的 VAP
```
`iw dev wlan1 info`：`channel 157, width: 20 MHz (no HT), txpower 24.00 dBm`
截图 26：`SSID: OpenWrt` / `模式: Master` / `无线未开启`

→ (a) `HT160`+`11axa` 不兼容 → 掉 20MHz(no HT)；(b) UCI 写了 VAP 没重建 → 出厂默认态；(c) `wds=1` 未置 → 只有 Master 没有「WDS 主」。
口径依据：6.18 仓 README `CN · 149 · HE80 · 20dBm (Wi-Fi 6)`；`iw reg get` 的 `phy#1 self-managed country CN` 只有 `(5735-5835 @ 80)`，无 160MHz 带宽。

## D. 法规域与功率

```
global country CN: DFS-FCC    (5725 - 5850 @ 80), (N/A, 33)
phy#1 / phy#0 self-managed CN (5735 - 5835 @ 80), (N/A, 33), AUTO-BW
iw dev wlan1 info: txpower 24.00 dBm
```
CN 域允许 33 dBm → 24 不是法规钳制；实际 `min(BDF CTL, regdb, txpower)`。R148 的 `vs010-txpower-apply`（`iw set txpower fixed 2800`）+ 本包 UCI `txpower=28` 解 UCI/驱动两层；CTL 属板数据二进制，不擅改。

## E. BDF 实机档

```
/lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
  size=131156  sha256=d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b
  head=QCA-ATH11K-BOARD  variant=（空）
批次: ported-3000d-5.4（5.4 原生匹配键 + 3000D 专属 payload）
⑦ BDF @493 结构字段（5.4 Q6 合法值 5/3；6 会触发 phyrf_bdf.c:6245）：hw1.0 @493=（空）
```
R148 的 `bdf-5.4.164/` 两份 131133 B 是 6.18 VS010 payload 移植**实验档**，与实机 131156 B 档不同；本包改走同档补缺，不混刷。

## F. LED

```
⑧ mesh brightness=1 trigger=[none] / pwr brightness=0 trigger=[none]
判读：开机若不是绿，先看 DTS default-state / vs010-led-apply status，不要改 BDF
```
启动后已绿，开机过程仍红（preinit→done(95) 由 diag.sh 管灯）；且 R148 缺日志点名的 `vs010-led-apply`。

## G. 界面

- 图25（系统→时间同步）：左侧栏/主区深色、蓝色选中条已生效，但 `常规设置/日志/时间同步/语言和界面/ZRam 设置` 是浅灰白 tab、候选 NTP 服务器旁红色 X → **`ubnt-dark.css` 未进加载链**。
- 图26（状态→概览）：`已分配的 DHCPv6 租约 / 无线（白卡淡字）/ 已连接站点`，左侧有 `网桥状态 / 状态控制台 / 主题与 WDS 角色 / 常用设置 / 网口状态` 菜单，但页面无端口面板 → **JS 端点名错 + 未挂载 + 端口白名单按 6.18 DSA**。

🔴 边界：本对照只覆盖日志与截图能证实的部分；`vs010-theme-inject` 对 LuCI 原生 footer 的注入、HE80 在实机的协商结果、QCN6122 同档补缺是否命中 qmi-board-id=96，均需实机验证，不写成已确认。
