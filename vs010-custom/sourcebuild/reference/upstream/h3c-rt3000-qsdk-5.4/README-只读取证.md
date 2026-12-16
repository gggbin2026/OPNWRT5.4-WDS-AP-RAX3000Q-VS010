# H3C-RT3000-Product-R1（同栈 QSDK 11.5 / Linux 5.4）只读取证

取法：`codeload.github.com/FlyFish-go/H3C-RT3000-Product-R1/zip/refs/heads/main`（main@ec46e0e，2026-11-13）。
**这是和我们完全同一套栈**：QSDK 11.5、OpenWrt 21.02.7、Linux 5.4、IPQ5018/IPQ5000 + QCN6102(qcn6122)、
ath11k 2.7 固件、开机从本机 ART 读校准、NSS/ECM。四种主板 HW-A/B/C/D 实机跑通双频 Wi-Fi 6
（r6 连续 5 次冷启动两个射频都正常、无固件断言；r14 修了「中继 STA 连上级后本机 5G 起不来」）。

## ① BDF：逐字节一致，不用换（最重要结论）

| 文件 | body sha256 前 16 | `@493` | 结论 |
|---|---|---|---|
| 同栈 `board-cmcc_rax3000q.ipq5018` | `3535a9dc59285255` | `0x05` | 实机验证档 |
| 咱 5.4 `board-cucc_vs010.ipq5018` | `3535a9dc59285255` | `0x05` | **0 字节差异** |
| 同栈 `board-cmcc_rax3000q.qcn6122` | `6d6ca70630436b02` | `0x03` | 实机验证档 |
| 咱 5.4 `board-cucc_vs010.qcn6122` | `6d6ca70630436b02` | `0x03` | **0 字节差异** |
| 同栈 `board-h3c_rt3000.*` | `0cdb96e6…`/`5c76bbe5…` | `0x06` | 另一套板，不搬 |

→ 用户说「3000Q 的无线能正常启动」得到同栈实证：**我们用的就是同栈 3000Q 那套 BDF**。
010 与 3000Q 的 board-2.bin 安装规则也一致（`ipq-wifi.Makefile` 的 `ipq-wifi-install-one-to`
把 `.ipq5018` 装到 `ath11k/IPQ5018/hw1.0/board-2.bin`、`.qcn6122` 装到
`ath11k/qcn6122/hw1.0/board-2.bin`）。**BDF 不动**，搬别的板档只会请回 Q6 重启循环。

## ② caldata：官方 hotplug 与我们逐行同构

`11-ath11k-caldata-ipq50xx` 全文只有两个 case：
`ath11k/IPQ5018/hw1.0/caldata.bin` → `caldata_extract "0:ART" 0x1000 0x20000`，
`ath11k/qcn6122/hw1.0/caldata_1.bin` → `caldata_extract "0:ART" 0x26800 0x20000`，
给 `cmcc,rax3000q|redmi,ax3000|h3c,rt3000|h3c,rw3000-hw-a|xiaomi,cr881x` 分派，**raw extract、
零 MAC patch**。官方 case 里没有 `cucc,vs010` —— 这正是 r29.52 加 `12-vs010-caldata` 的原因；
r29.59 把它对齐成官方同构（只多 `cucc,vs010` + ART 大小写探测 + 裸名冗余）。
串口 `qmi failed to load CAL data file:caldata.bin` 里的裸名来自 `110-…patch` 的
`ATH11K_DEFAULT_CAL_FILE` 宏打印，**不是 hotplug 的 `$FIRMWARE`**（见留档 patch 全文）。

`05_hwd_caldata` / `05_rt3000_c_caldata` 是同栈另一种工作方式：`boot_hook_add preinit_main` 阶段
直接 `dd`（`bs=4096 skip=1 count=32` / `bs=2048 skip=77 count=64`，HW-D 多一路
`bs=2048 skip=141 count=64` = 0x46800 PD2）把本机 ART 切到 `/tmp/*-cal/`，`/lib/firmware` 用软链接
指过去，注释直说「读不到 ART 就宁可没校准，也不拿别的机器的」。r29.59 把这套 dd 参数搬进
`12-vs010-caldata` 的兜底（多写一路 0x46800 候选，驱动不用就不读），不新增 preinit hook。

## ③ wifi reload：同栈原生就分两步，第二步才是我们的重启元凶

`sbin-wifi` 的 `wifi_reload()`：
```
wifi_reload() { ubus call network reload; wifi_reload_legacy; }
wifi_reload_legacy() { _wifi_updown "disable" "$1"; scan_wifi; _wifi_updown "enable" "$1"; }
```
第一步 `ubus call network reload` 只让 netifd 重读 `/etc/config/wireless`，**不碰驱动**；
第二步 disable/enable 把配置重新下发 ath11k → Q6 重解析 BDF → `phyrf_bdf.c:6245` 断言 → panic 复位。
r29.58 起我们只取第一步（守卫 + `vs010-wifi-bringup`），r29.59 由同栈源码确认这就是它的原生工作方式。

## ④ r14 中继（STA 连上级后本机 5G 起不来）

README：r14「修复中继（STA）连上级后本机 5G Wi-Fi 起不来、LuCI 回滚的问题」。
公开快照未含 r14 release notes 正文，不编造具体 diff；从症状看是 **STA 起来后本机 AP radio
没被 netifd 重新 bring up**，与 6.18 `nss-wifi-netifd.hotplug`、我们的
`vs010-wifi-bringup`（等 phy → 清 luci-indexcache → `ubus call network reload` → 可选 retry）
同一类修法。r29.59 在 bringup 里补「后台复查第二遍，仍 down 再 reload 一次」对齐这个场景。

## ⑤ 不搬的东西

- HW-A/B/C/D 的 DTS / `02_network` / board.d：闭源 qca-ssdk 栈不同，不照搬；
- `board-h3c_rt3000.*` BDF（`@493=0x06`）：别板档，不搬；
- `configs-h3c-magic.config` 只作选包对照（它选 `ath11k-firmware-ipq5018/qcn6122`、
  `kmod-ath11k`、`CONFIG_ATH11K_MEM_PROFILE_256M`、`CONFIG_ATH11K_NSS_SUPPORT`、
  `ipq-wifi-<机型>`），我们 `.config.vs010` 已有 `CONFIG_PACKAGE_ipq-wifi-cucc_vs010=y`。
