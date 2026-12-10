# NAND ECC 补丁口径（2026-11-28 实证更新）

## 结论先说：本仓 `patches/` **不放任何 `.patch`**

上游 `fb90296c322a`（*qualcommax: ipq50xx: spi-qpic-snand: default to 4-bit ECC*，
2025-05-15，[邮件](https://lists.infradead.org/pipermail/lede-commits/2025-May/025412.html)）
修的是：某些 SPI-NAND 芯片在 ID 表里声明最小 ECC 强度为 1/2-bit，而 QPIC-SNAND
只支持 4 或 8-bit，旧驱动会 `dev_err("only 4 or 8 bits ECC strength is supported")`
→ probe 失败、机器起不来。补丁把 1/2-bit 回退到 4-bit。

**这个补丁上游已经替我们打了**，按基线逐一实证：

| 基线 | KERNEL_PATCHVER | 0401 位置 | 判定 |
|---|---|---|---|
| `official-25.12`（`openwrt/openwrt @ v25.12.6`，**默认**） | 6.12 | `target/linux/qualcommax/patches-6.12/0401-spi-spi-qpic-snand-default-to-4-bit-ECC.patch`（1589 字节） | ✅ 已内置 |
| `qosmio-25.12-nss` | 6.12 | 同名文件，内容与官方一致（1589 字节） | ✅ 已内置 |
| `official-main` | **6.18** | `target/linux/qualcommax/patches-6.18/0401-spi-spi-qpic-snand-default-to-4-bit-ECC.patch` | ✅ 已内置（随内核目录迁移，不是被删） |
| `kuncy7-6.18-nss` | 6.18 | `REPO` 在 `baseline.env` 里留空，workflow 直接拒绝该基线 | ⚠ 无法实证，当前编不了 |

邮件里那个 `patches-6.6/0401` 在 `v25.12.6` 不存在，因为 25.12 只编 6.12 内核、
没有 `patches-6.6` 目录；不影响。

## 本仓还有第二重保险：DTS 显式写了合法 ECC

`v25.12.6` 的 6.12 内核另带两个 generic backport：

- `412-v6.16-next-spi-spi-qpic-snand-validate-user-chip-specific-ECC-properties.patch`
  → **DT 的 `user_conf` 优先于芯片 `reqs`**：`if (user->step_size && user->strength)`
  直接用 DT 值，只有 DT 没写时才回落到芯片声明的 1/2-bit。
- `417-v6.17-spi-spi-qpic-snand-add-support-for-8-bits-ECC-strength.patch`
  → 把 `if (strength != 4)` 改成 `switch case 4 / case 8`，8-bit 合法。

本仓两块板级 DTS 本来就显式写了：

| 机型 | `nand-ecc-step-size` | `nand-ecc-strength` | 命中 |
|---|---|---|---|
| VS010 | `<512>` | `<4>` | `case 4`（`ECC_MODE_4BIT`） |
| RAX3000Q（GD5F1GQ5REYIG） | `<512>` | `<8>` | `case 8`（`ECC_MODE_8BIT`，靠 417 backport） |

→ **根本不会走进 1/2-bit 回退分支**，即使上游没打 0401 也不会 probe 失败。

## 为什么不放进 `patches/`

1. `git apply --check` 必然失败：OpenWrt 仓库树里没有
   `drivers/spi/spi-qpic-snand.c`（内核源码在构建期才展开），
   且邮件原版 hunk 是 `@@ -296,6 +296,24 @@`，`v25.12.6` 内置版是
   `@@ -304,6 +304,24 @@`（前面叠了 412/417 等 backport，行号已偏移）。
2. `scripts/apply-nand-patch.sh` 遇到 check 失败只打 `::warning::` 不停编 —— 放进去
   只会多一条无意义 warning，不会有任何效果，还可能让人误以为「补丁已生效」。
3. 上游补丁由构建系统从 `target/linux/.../patches-6.12|6.18/` 自动应用，
   比在工作流里手动 `git apply` 更可靠、可复现。

## 和「NAND V2 批次 / EUCLEAN」不是一回事

`3000Q-VS010-固件/ATR文件/` 里两份 U-Boot 名称表含 `FM25LS01` / `FM25LS02BI3`
→ V2 批次真实存在；**EUCLEAN 是 UBI/UBIFS 层的 bitflip 警告，属于坏块/寿命范畴**，
不是上面这个驱动 probe 失败。0401 对「声明 1-bit ECC 的芯片」确实有用（V2 批次
很可能正是这类），但**上游已内置**，所以本仓不需要再补。

⚠ 刷前仍备份整片 flash；EUCLEAN 出现时不要反复擦写。V2 批次若实机报
`nand: WARNING: ... ECC used on your system is too weak`，先看 `dmesg` 里
`qcom_snand` 实际选中的 strength，再决定是否要调 DTS —— 那是另一个问题，
不是加 0401 能解决的。

## `nand_patch` 开关现状

- `baseline.env`：`NAND_PATCH_DEFAULT=0`；workflow 输入 `nand_patch` 默认 `false`。
- `scripts/apply-nand-patch.sh` 已接线（clone 之后、板级注入之前），
  对 `6.12* / 6.6* / 6.1*` 尝试 `git apply --check`；6.18 基线直接跳过
  （上游 `patches-6.18/0401` 已内置）。
- 当前 `patches/` 只有本 README，勾 `true` 会打一条
  「勾了 nand_patch 但 patches/ 下没有 .patch」的 warning 后跳过，**不影响编译**。
- 保持默认关即可，别勾。


---

## 第 28 轮（2026-11-29）：**另一个补丁**——芯片 ID 表，不是 0401 ECC

上面说的 0401（4-bit ECC 回退）**上游确实已经内置**，结论不变，`nand_patch`
保持默认关。但用户刷机后的串口日志暴露了**完全不同的第二个问题**：

```
U-Boot: ID = 21e521e5, Vendor = e5, Device = 21, "DS35M1GA", Page 2048, Spare 64, ECC 4-bit
U-Boot: ubi0: attaching mtd1 ... Read 0 bytes from volume kernel ... Booting using the fdt
Linux : spi-nand spi0.0: unknown raw ID e521e52100
        spi-nand spi0.0: probe with driver spi-nand failed with error -95
        UBI error: cannot open mtd rootfs, error ...
        Waiting for root device /dev/ubiblock0_1...
```

**U-Boot 能读 flash ≠ Linux 内核能读 flash。** U-Boot 用自己的 QPIC 驱动认出了
这颗国产 SPI-NAND（Dosilicon 东芯 DS35M1GA，JEDEC `0xe5 / 0x21`），从 UBI
volume 里读出 FIT 内核并启动；内核起来后必须自己重新 probe QPIC + SPI-NAND，
而 **Linux 6.12 的 `drivers/mtd/nand/spi/` 厂商表里没有 0xE5**：

```
v6.12 Makefile: core.o alliancememory.o ato.o esmt.o foresee.o gigadevice.o macronix.o
                micron.o paragon.o toshiba.o winbond.o xtx.o        ← 无 dosilicon.o
```

→ `unknown raw ID`（`SPINAND_MAX_ID_LEN 5` 打印 `e5 21 e5 21 00`）→ probe `-95`
(-EOPNOTSUPP) → 没有 MTD 分区 `rootfs` → `ubi.mtd=rootfs` 找不到 →
`/dev/ubiblock0_1` 永远不出现 → 卡死。**不是 ECC 补丁能解决的**：ECC 是识别
芯片之后才谈的事，这里连芯片都不认。

### 为什么四条基线全中

| 内核 | spinand 厂商表 | 0xE5 |
|---|---|---|
| Linux 6.12（`official-25.12` / `qosmio-25.12-nss`） | 11 个厂商，无 dosilicon | ❌ |
| Linux 6.18（`official-main`） | 13 个，新增 `fmsh.o`（0xA1）但**无** dosilicon | ❌ |
| Linux master | 17 个，才有 `dosilicon.o` | ✅ |

`fmsh.c` 是复旦微 `SPINAND_MFR_FMSH 0xA1`（FM25S01A），**不是 0xE5**。
0xE5 是 Dosilicon（东芯），只有 master 的 `drivers/mtd/nand/spi/dosilicon.c`
支持，且里面正好有这台机器的芯片：

```
SPINAND_INFO("DS35M1GA",
    SPINAND_ID(SPINAND_READID_METHOD_OPCODE_DUMMY, 0x21),
    NAND_MEMORG(1, 2048, 64, 64, 1024, 20, 1, 1, 1),
    NAND_ECCREQ(4, 512), SPINAND_HAS_QE_BIT, ...)
```

`2048 / 64 / ECC 4-bit / 0x21` 与 U-Boot 实机日志**逐项吻合**。

### 本仓怎么修（r28）

新增两份**内核补丁**（不是 `git apply` 到 OpenWrt 树，而是交给构建系统）：

```
patches/kernel-6.12/0402-mtd-spinand-add-Dosilicon-DS35M1GA.patch
patches/kernel-6.18/0402-mtd-spinand-add-Dosilicon-DS35M1GA.patch
```

每份做 4 件事：新增 `drivers/mtd/nand/spi/dosilicon.c`（芯片表 / OOB /
ECCREQ 逐字取自 Linux master，只把 op-variant 宏翻译成对应内核版本的写法）、
`Makefile` 加 `dosilicon.o`、`core.c` 厂商数组注册、 `spinand.h` 加 extern。

workflow 在 clone 之后读**源码树**的 `KERNEL_PATCHVER`（6.12 / 6.18）把对应
补丁复制到 `openwrt/target/linux/qualcommax/patches-<ver>/`，由 OpenWrt
构建系统在 kernel prepare 阶段自动 apply。两份补丁都已在 torvalds
`v6.12` / `v6.18` tag 的完整源码文件上 `patch -p1 --dry-run` + 真 apply
逐项核对通过；并实证 `v25.12.6` 的 `generic/patches-6.12` 与
`qualcommax/patches-6.12` **没有任何补丁改动** `spinand/core.c`、`Makefile`、
`spinand.h`，所以 dry-run 结果对真实构建树有效。

`patches/` 根下仍无 `*.patch`（补丁放子目录），`apply-nand-patch.sh` 的
`for p in patches/*.patch` 不会误扫；`nand_patch` 开关维持默认 `false`。

### 与 0401 的关系（一句话）

- **0401** = 芯片已识别后，1/2-bit ECC 请求回退到 4-bit → **上游内置，不用加**。
- **0402** = 让内核**认识**这颗 0xE5/0x21 芯片 → **本仓新增，不加起不来**。

两个补丁改的是不同文件、不同阶段，不冲突、不重复。

### 如实边界

- 6.12 组（`official-25.12` 默认 / `qosmio-25.12-nss`）已用真实 tag 源码验证。
- 6.18 组（`official-main` 滚动 / `kuncy7` REPO 为空）按 `v6.18` tag 生成并
  dry-run 通过，但 OpenWrt main 额外 backport 可能造成 hunk 偏移，仍属
  `experimental`，**没在 CI 真跑过**。
- U-Boot 的 `fdt_fixup_qpic: QPIC: unable to find node '/soc/qpic-nand@79b0000'`
  是 QSDK U-Boot 找旧节点名的 warning：主线 6.12 dtsi 里该节点叫
  `qpic_nand: spi@79b0000`。U-Boot 跳过 fixup 后依然成功启动内核，内核 DTB
  里 `&qpic_nand` 已显式 `status = "okay"` 且分区用 `qcom,smem-part`（从 SMEM
  读，U-Boot 日志 `smem ram ptable found: ver: 1 len: 4`），**非致命，不改 DTS**。
- `mdio_bus ... deferred probe pending` 是网络侧后续问题，等能进系统再查，
  与本次卡 rootfs 无关。
