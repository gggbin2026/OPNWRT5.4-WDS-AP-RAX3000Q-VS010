# 3000D-CI · Flash 分区留档（待实机采集）

> 🔴 与 VS010（16 分区单槽 UBI / rootfs 110 MiB）不同：本机 6.x 线为 **21~22 分区 / A+B 双 rootfs**，
> `rootfs` 约 58 MiB，另有独立 `kernel` / `wifi_fw` / `bt_fw` / `ubi_rootfs`，U-Boot 带密码。
> 当前 5.4 产物仍按 VS010 的 16 分区 UBI 档生成，**刷前必须 `cat /proc/mtd` 核对**。

| 项 | VS010（当前档） | 3000D-CI（6.x 线） |
|---|---|---|
| 分区数 | 16 | 21~22 |
| rootfs | 单槽 110 MiB | 双槽各约 58 MiB |
| 内核 | FIT in UBI | 独立 kernel 分区 |
| 刷法 | `nand-factory.ubi` | 需先开 SSH + `ubiformat` 指定槽 |

🔴 写错槽两个系统都起不来；刷前 TTL 串口在手边。本机实机输出贴回后，下一轮出真板级档。


## r29.65z · ART 分区侧证（仍不等于 3000D 分区表）

- 随 ART 上传的 `VS010文件.txt`（VS010 实机串口）里 `mtd13: 00100000 00020000 "0:ART"`
  → ART 分区 **1 MiB**，与 3000D ART dump 的 1,048,576 B 一致；分区名走 `0:ART` 大写，
  `12-vs010-caldata` 已自动探测大写/小写两种。
- 🔴 这是 **VS010** 的分区日志，**不是 3000D 的**；上表「21~22 分区 / 双 rootfs」仍来自
  6.x 线 DTS，必须用 3000D 本机 `cat /proc/mtd` + `DRAM:` + `Memory:` 三行核对后才能定档。
- ART 只给「校准数据在哪、多大」，**不改变刷法、不解锁 U-Boot 密码、不写槽**。
