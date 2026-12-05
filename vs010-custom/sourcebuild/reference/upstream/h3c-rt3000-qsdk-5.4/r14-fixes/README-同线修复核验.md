# FlyFish-go/H3C-RT3000-Product-R1 同线修复核验（r29.65j）

**来源**：`https://github.com/FlyFish-go/H3C-RT3000-Product-R1` → `main@ec46e0e179bc`（r14，2026-11-13）
**同线判定**：QSDK 11.5 / OpenWrt 21.02.7 / **Linux 5.4.164** / ipq50xx / IPQ5018 / 32-bit arm / 开源 ath11k
**本仓库唯一内核口径**：`5.4.164`（r29.65j 写死）。`5.4.213` 仅指历史 OEM「好固件」的**闭源 qca-wifi 栈**留档，是另一条线，不是本线。

## 一、逐条核验（commit / 日期 / 内容 / 可打性）

| 补丁文件 | commit | 日期 | 修什么 | 对本仓库 |
|---|---|---|---|---|
| `627-ath11k-nss-skip-deinit-of-torn-down-pdev.patch` | `ac13f6a3bc23` | 2026-11-06 | Q6 固件自恢复失败后 `ath11k_nss_pdev_deinit()` 解引用 NULL `ar` → 整机 panic（台架 15 次恢复 2 次触发） | 🟡 命中「长稳不崩」，但 quilt 上下文依赖 FlyFish 的 355 个 all-ipq50xx 补丁序 |
| `717-net-ip_tunnel-check-input-device-before-vxlan-test.patch` | `f771157cb683` | 2026-11-12 | `iptunnel_xmit()` 对 `in_dev` 判空，修 UDP 隧道/WG 握手 NULL panic | 🟡 改标准 5.4 `net/ipv4/ip_tunnel_core.c`，上下文匹配度较高 |
| `430-mtd-hwd-accept-ecc4-spare64-nands.patch` | r14 系列 | 2026-10-31 | 放行 U-Boot 已识别的 ECC4/spare64 NAND | 🔴 本机 DS35M1GA 已正常挂载 rootfs，动 MTD 风险＞收益 |
| `431-mtd-h3c-honor-uboot-nand-handoff.patch` | `3b7c9bfaf68b` | 2026-10-31 | nand_ids 把 DS35M1GA(e5:21) spare128 认成 64，改读 U-Boot 传参 | 🔴 同上，仅换批闪存/换 U-Boot 时才需要 |
| `853-hwd-q6-handoff-store-barrier.patch` | r14 系列 | 2026-11 | Q6 认证前 `wmb()` | ⚪ 仅 `h3c,nx30-hw-d` 兼容串生效，VS010/RAX3000Q 不适用 |

**同线但未入库**：`1a0411a571b3`（bridge-nf-call=1 让 Wi-Fi↔LAN 进 ECM，CPU 54%→4.5%）——🔴 **禁止引入**，与 `99-vs010-bridge.conf` 的全 0 冲突，且踩「绝不 wifi/network reload」NSS VIF 红线。`9e334318f`（Q6 崩溃改 3 秒自恢复）属用户态脚本 + debugfs 写入，本固件不在现网写 `set_fw_recovery`，见下方纪律。

## 二、为什么默认不接编译链

`sourcebuild/patches/` 的 workflow step 会把 `*.patch` 用 `git apply --check` 打到 **openwrt 源码树**：
上游原文 diff 头是 `--- a/drivers/...`，而 openwrt 树根下没有 `drivers/`（内核源码在 build_dir 解压后才有）→ `--check` 必失败、CI 直接判红。
`apply/*.patch.opt` 已把每条改成「在 `target/linux/ipq50xx/patches/` 或 `package/kernel/mac80211/patches/all-ipq50xx/` **新增补丁文件**」的 git apply 格式，这样 `--check` 能过，编译期由 quilt 自动应用。

🔴 **但 quilt 阶段能否应用，沙盒无法验证**：627 的 `@@ -4831,6 +4831,17 @@` 依赖 FlyFish 自己那套 355 补丁打完后的 `ath11k/nss.c` 行号与上下文；本仓库基线是 kkstone @ 2024-09-17，补丁集不同。一旦不匹配，编译在 mac80211 阶段失败，或更糟——打歪了改坏 NSS 路径。按「能正常用、不死机、编译必须过」第一原则，**默认留档不启用**。

## 三、启用方法（要接时自己决定，逐条验）

```sh
cd <仓库根>/sourcebuild/patches
cp ../reference/upstream/h3c-rt3000-qsdk-5.4/r14-fixes/apply/717-*.patch.opt \
   717-net-ip_tunnel-check-input-device-before-vxlan-test.patch
# 先在 openwrt 源码树里跑 git apply --check，再走一轮真编译；
# 编译日志确认 quilt 应用了补丁、实机串口无新 oops，才保留。
```
一次只启用一条，编译+实机都过了再考虑下一条；627 最后试，MTD 两条（430/431）不建议动。

## 四、NSS 固件口径纠正（重要）

上游 6.18 线（H3C-Magic-NSS / kuncy7#64）的「12.5-210 泄漏、12.2-156 稳定」是**另一套固件编号**。本仓库用 QSDK 11.5 自带 `qca-nss0.bin`（实机 `fw of size 781856 bytes`），FlyFish r14 的 `qca-nss-fw/Makefile` 是 `12.0.r1 / 002 retail_router`，三者不是同一套，**不做版本替换**。`vs010-wifi-check [9]` 只打印本线固件大小与 sha256 前缀做基线锁定。

## 五、纪律

- 本目录属 `reference/upstream` 只读取证区，**不进 `files.manifest`、不进 workflow、不进编译链**。
- 允许借鉴的是「工作方式与底层逻辑」，不是把 FlyFish 的板级文件 `cp` 进产物（尤其 `board-h3c_rt3000.*` / `@493=0x06`，搬过去会请回 Q6 重启循环）。
- 5.4.164 是本仓库唯一内核口径；历史文档里 `5.4.213` 全部指 OEM 好固件，保留为证据，不改。
- 版权归各自作者，原仓库 `COPYING` / `LICENSES/` 在源包内可查。
