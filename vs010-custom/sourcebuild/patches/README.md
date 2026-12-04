# 编译期补丁目录（NAND / 板级修复等）

> **r29.20 现状：本目录只有这份 README，没有任何 `.patch` / `.diff`。**
> 也就是说：**NAND 补丁尚未加入**。当前固件对 SPI-NAND / QPIC 的支持来自
> `kkstone/immortalwrt-ipq50xx @ openwrt-21.02` 源码树自带的
> `&qpic_nand` DTS 节点、`qcom,smem-part` 分区（由 U-Boot 经 MIBIB 填充），
> 以及实机备份里的 `0:TRAINING` 数据（只备份、不写入）。

## 怎么加补丁

1. 把适用于**本源码树**（Linux 5.4 / ipq50xx / openwrt-21.02）的补丁放进本目录，
   文件名以 `.patch` 或 `.diff` 结尾，例如：
   `0001-mtd-qpic-nand-fix-spi-nand-id.patch`
2. 推仓库 → `Actions → Build 5.4 source firmware → Run workflow`。
   `Clone source code` → `DIY part 1` 之后会自动执行 `Apply user patches`：
   - 先 `git apply --check`（不匹配直接 `::error::` 停下，**不会硬编**）
   - 再 `git apply`，日志打 `[patch] ✅ 已应用 xxx`
3. 没放补丁时日志是 `[patch] ℹ sourcebuild/patches/ 暂无补丁，跳过`。

## 红线

- 🔴 **补丁必须针对本源码树**。其它仓库（6.x 内核、25.12、别的 target）的
  NAND 补丁直接放进来大概率 `--check` 失败——这是保护，不是 BUG。
- 🔴 **NAND / MTD / U-Boot 分区相关补丁风险最高**：改错会开机不认闪存、
  无法挂载 rootfs，只能编程器救。放进本目录前先确认补丁来源与适用版本。
- 补丁只在**编译期**作用于 `openwrt/` 源码树，不进 `files.manifest`、
  不写进固件运行期配置、不碰 `3000Q-VS010-固件/` 里的实机备份。
- `0:MIBIB` / `0:ART` / `0:TRAINING` 每台唯一，只备份、不跨机复制、不由补丁覆盖。

## 已评估但不加入：`fb90296c`（2025-05-16 · spi-qpic-snand 默认 4-bit ECC）

用户提供了 `https://lists.infradead.org/pipermail/lede-commits/2025-May/025412.html`
（OpenWrt main commit `fb90296c322ac7231091782cf92db8868ccfeb7a`，PR 18795）。

**结论：不适用于本仓库固件，不加入本目录。**

| 核验项 | 结果 |
|---|---|
| 补丁落在哪 | `target/linux/qualcommax/patches-6.6/` + `patches-6.12/`（现还有 `patches-6.18/`），**没有 5.4 目录** |
| 改哪个文件 | `drivers/spi/spi-qpic-snand.c` 的 `qcom_spi_ecc_init_ctx_pipelined()` —— **Linux 6.x 主线新驱动** |
| 官方设备名单 | `qualcommax/ipq50xx` snapshots 有 **`cmcc_rax3000q`** ✅、**`cmcc_pz-l8`**、`cmcc_mr3000d-ci`、GL-B3000、WRC-X3000GS2/X3000GST2 等；**没有 `cucc_vs010` / VS010 官方镜像**（VS010 只有第三方 `whmzsu/vs010-openwrt` 基于 PZ-L8 的改编，且自述「GPIO 可能有差异，有砖风险」） |
| 本仓库源码树 | `kkstone/immortalwrt-ipq50xx @ openwrt-21.02`，**`CONFIG_LINUX_5_4=y`**、`CONFIG_TARGET_BOARD="ipq50xx"`、QSDK12.2 闭源 `qpic_nand` 驱动；**源码树里没有 `drivers/spi/spi-qpic-snand.c`** |
| 实测 | 把该补丁对 5.4 风格源码树跑 `git apply --check` → `error: drivers/spi/spi-qpic-snand.c: No such file or directory`（r29.20.1 真跑复现），放进本目录会被 `Apply user patches` step 的 `::error::` 拦下，**不会硬编** |
| 触发条件也不成立 | 补丁修的是前置 commit `01b72ce61e8f`「删掉 board DTS 里写死的 `nand-ecc-strength`、改由驱动从 NAND 芯片读 `reqs->strength`」之后，**部分芯片声明 1-bit ECC 被驱动拒绝**的问题。本仓库 5.4 线**仍写死**：VS010 实机反编译 FDT `nand-ecc-strength = <4>` / `step-size = <512>`，RAX3000Q 参考 DTS `<8>` / `<512>`，根本不走「从芯片读 reqs」路径 |
| 什么时候才用得上 | 只有另起 **6.6 / 6.12 / 6.18 + qualcommax target** 的仓库（`reference/*-6.4-baseline` 那条评估线）才相关；而且这些版本的 OpenWrt 源码树**已自带** `0401-spi-spi-qpic-snand-default-to-4-bit-ECC.patch`，不需要我们再手动塞 |

🔴 **红线**：不许把 `drivers/spi/spi-qpic-snand.c` 的补丁放进本目录 —— 它不是「NAND 补丁没加」，而是「内核版本/驱动栈不同，加了必然编译失败」。自检 `verify.sh` 有断言拦截。
`3000Q-VS010-固件/` 里的 `0:TRAINING`、U-Boot 里的 `qpic_nand: ecc data doesn't fit in available OOB area` 等是 **5.4 QSDK 自有 ECC/OOB 逻辑**，与这个 upstream 补丁无关。

## 如果你指的是另一个 NAND 补丁

把补丁文件（或来源链接 / 文件名）给我，我按上面 6 项逐条核对适用版本；**适配 5.4 / ipq50xx / QSDK 的才放进本目录并补自检断言**，不凭猜测编造补丁内容。

## r29.65j · 同线可选补丁集（默认不启用）

`sourcebuild/patches/` 当前**仍只有这份 README，没有任何 `.patch` / `.diff`**（NAND 补丁尚未加入，workflow 会打印 notice 跳过）。

FlyFish 同线 r14 的 5 条 5.4.164 修复已核验并放在
`sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/r14-fixes/`（原文 + `apply/*.patch.opt` 适配版）。
🔴 **默认不放进本目录**：上游原文 diff 头是 `--- a/drivers/...`，`git apply --check` 对 openwrt 树必失败；适配版虽能过 `--check`，但 quilt 阶段上下文依赖 FlyFish 的 355 补丁序，本仓库基线不同，接了可能编译失败。启用方法、逐条风险与「NSS 固件口径纠正」见该目录 `README-同线修复核验.md`。

🔴 `1a0411a571b3`（bridge-nf 开 ECM）**禁止引入**：与 `99-vs010-bridge.conf` 全 0 冲突，踩 NSS VIF 红线。
