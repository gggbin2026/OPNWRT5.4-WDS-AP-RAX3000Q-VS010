# r29.65an · 开机卡 `Waiting for root device /dev/ubiblock0_1...` 取证

## 现象（两份实机串口日志，见 user-logs/）
- `AP-开机失败-20261207.txt`（内核 05:36:45 / sha1 5de72a36…）与
  `WDS-开机失败-20261207.txt`（05:07:40 / sha1 60e5e4ee…）是**两个不同 job 的两份镜像**，
  FDT sha1 完全相同 `92b1e133 / 2a0bd3dd…`，归一化后除内核 hash/时间戳外**逐行一致**。
- 两者都：FIT crc32+sha1 OK → 16 分区 → `ubi0: attached mtd15` / `good PEBs: 880, bad 0, corrupted 0`
  → `user volume: 3` → `UBI error: cannot attach mtd15`（重复 attach 的无害报错）
  → 🔴 **全程没有 `block ubiblock0_1: created from ubi0:1(rootfs)`**
  → 卡死 `Waiting for root device /dev/ubiblock0_1...`（`rootwait` + `panic=0` 所以不重启）。
- 内核还没进用户态 → **与配置 / 界面 / 主题 / 241 / LED / NTP 注入完全无关**，那些脚本没轮到执行。

## 根因（上游与内核源码行号级证据，2026-12-07 拉取）
| 来源 | 行 | 内容 |
|---|---|---|
| `FlyFish-go/H3C-RT3000-Product-R1@main` `target/linux/ipq50xx/config-5.4` | L727 / L729 / L731 / L1264 | `CONFIG_MTD_UBI=y` / `CONFIG_MTD_UBI_BLOCK=y` / `CONFIG_MTD_UBI_GLUEBI=y`，但 **L1264 又重复一行 `# CONFIG_MTD_UBI_GLUEBI is not set`** |
| 同上游 `scripts/ubinize-image.sh` | L24 / L66 / L82 / L85 | 所有卷 `vol_type=dynamic`；卷序 `kernel=0, rootfs=1, rootfs_data=2`（与日志 `user volume: 3` 吻合） |
| 同上游 `target/linux/ipq50xx/image/Makefile` | L121 等 | `UBI_ROOTFS_NAME := ubi_rootfs` |
| Linux v5.4 `drivers/mtd/ubi/block.c` | **L576-580** | `/* We want to enforce explicit block device creation for volumes, so when a volume is added we do nothing. */` |
| 同文件 | L162 / L168-172 | `module_param_cb(block, ...)`，示例 `ubi.block=0,rootfs` / `ubi.block=0,0` |
| 同文件 | L618-650 / L366-376 | `ubiblock_create_from_param()` 按 `ubi.block=` 显式建；`ubiblock_create()` 用 `used_bytes` 算容量，**不限制 static 卷** |
| Linux v5.4 `drivers/mtd/ubi/build.c` | **L1209-1254** | `ubi_init()` 先按 `ubi.mtd=` attach 全部 MTD，**再** `ubiblock_init()` → `ubi.block=` 时序正确、卷已存在 |
| Linux v5.4 `drivers/mtd/ubi/gluebi.c` | L289 / L314 | GLUEBI 设备名 = UBI 卷名，且支持 dynamic 卷（本轮主路径不依赖它） |
| 仓库 `reference/upstream/user-logs/A好固件-阶段1.utf8.txt` | L322 | 好固件 `/proc/cmdline` 与本次 cmdline **逐字符一致**（本次只多 DTS 追加的 `panic=0`） |

**因果链**：之前能开机的「好固件」是 **5.4.213** 另一条编译线（vermagic `5.4.213 SMP preempt`），
其内核带自动为 rootfs 卷建 ubiblock 的厂商行为，故 cmdline 里不需要 `ubi.block=`。
r29.65p 切直系上游后内核换成 **5.4.164**（QSDK 11.5 / 主线 UBI 行为），
DTS 沿用旧好固件 cmdline 并冻结「`ubi.mtd=` / `root=` 各两次禁止去重」，
但**没有显式 `ubi.block=`** → 主线 UBI 明确不自动建 → `/dev/ubiblock0_1` 永不出现 → 必卡。
这是切源后第 4 层、且第一次到实机才暴露的兼容断层（前 3 层：turboacc 孤儿符号 / 依赖闭包 / curl 条件依赖）。

## 修复（编译期注入，仓库冻结 DTS 一字不动）
`tools/ensure-ubi-boot.py` 在 `diy-part2.sh` 阶段（DTS 已注入源码树、`make defconfig` 之前）：
1. 把 `CONFIG_MTD_UBI` / `CONFIG_MTD_UBI_BLOCK` 钉死 `=y`（防上游漂移，ubi.block 参数才有人解析）；
2. 对 `target/linux/ipq50xx/dts/ipq5000-*.dts` 的 `bootargs-append` 在 `panic=0` 后
   追加 **`ubi.block=0,1`**（按卷号，绕开卷名 `rootfs`/`ubi_rootfs` 差异），幂等、只动这一行。

🔴 **仓库里三份 `sourcebuild/target/ipq50xx/*.dts` 是 FROZEN54 冻结基线，一个字节不改** ——
`verify.sh` 里几十条历史哈希断言与 `MIGRATION-CONTRACT.json` 全部照原样通过。
`ubi_init()` attach 完成后 `ubiblock_create_from_param()` 打开 ubi0 卷 1 →
建 `/dev/ubiblock0_1` → `root=/dev/ubiblock0_1` 挂 squashfs → `VFS: Mounted root` → `procd: - init -`。

🔴 **禁止**：去重 `ubi.mtd=rootfs` / 删除任一 `root=` / 改 `root=mtd:ubi_rootfs` 为最后一项 /
把 GLUEBI 重复行当根因乱改 / 直接改仓库 DTS —— 这些会破坏实机好固件 cmdline 或冻结基线。
`STANDARDS.md` 原有「bootargs-append 不可删 / 两个 root= 不去重」条款继续生效。

## 验收
编译期日志：`[ubi-boot] ✅ 源码树 DTS 副本追加 ubi.block=0,1：3 份`。
刷机串口三行：`block ubiblock0_1: created` → `VFS: Mounted root (squashfs)` → `procd: - init -`。
