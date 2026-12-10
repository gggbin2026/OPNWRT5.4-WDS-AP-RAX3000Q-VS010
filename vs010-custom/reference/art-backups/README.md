# VS010-5.4 · 逐机 ART / 校准备份库（r29.65z · 只读）

🔴 **这里的 `.bin` 是逐机唯一、含本机 MAC 与射频校准的原厂 ART 分区 dump**。
只作「本机救砖备份 + 布局核验样本」：**绝不进固件、绝不进 `files.manifest`、
绝不进 `.config`、绝不跨机刷入**。公开仓库意味着 MAC 已公开，但校准数据仍不能
刷到另一台同型号机器（MAC 冲突 / 功率表错 / 无线异常）。

## 归档内容

| 文件 | 机器 | 大小 | sha256 |
|---|---|---|---|
| `3000D-CI_ART.bin` | CMCC MR3000D-CI | 1,048,576 B | `14e696519cc1fb4c8033544e5f061029b6258328dd273b6d96393fd707c34794` |
| `VS010-smem_0-ART-d83dcc685b5a.bin` | CUCC VS010（第二台） | 1,048,576 B | `97d1e8d3f6e87c8899ef4884aab18b4166e1c0dda9d9683d9377d11bdeafeab1` |

已在仓库别处存在、**逐字节重复故不重复归档**：

| 根目录原文件 | 已有归档 | sha256 |
|---|---|---|
| `ATR文件/RAX3000Q-mtd13-0ART` | `vs010-custom/reference/rax3000q-6.4-baseline/art/RAX3000Q-mtd13-0ART.bin` | `e849282a127a54bcf32d36accc87dab1ce5ee7415b3badf5f0d1f67b363324bf` |
| `ATR文件/VS010-smem_0-ART.bin` | `vs010-custom/reference/vs010-6.4-baseline/art/VS010-smem_0-ART.bin` | `d785468be59040c2c32e4d93152a1a8d84a6a4d352f8f48a918d38240b1b77f7` |

`notes/` 下两份是用户随 ART 一起上传的实机串口日志与刷机教程，原字节保留。

## ART 布局实证（3000D-CI，本轮真解析）

- 分区大小 **1 MiB（0x100000）**；同 SoC 的 VS010 实机串口日志里
  `mtd13: 00100000 00020000 "0:ART"`，与 dump 大小一致（分区名大小写由
  `12-vs010-caldata` 自动探测 `0:ART` / `0:art` / `art`）。
- **MAC 槽**：`0x0` / `0x6` / `0xc` / `0x12`，各 6 字节；本机为
  `8c:02:cd:8a:68:2c … 2f`（脱敏写作 `8c:02:cd:8a:68:xx`），非全 ff / 非全 00。
- **caldata 两段**：2.4G `0:ART @0x1000, 0x20000`；5G `@0x26800, 0x20000`。
  两段开头 4 字节都是 `01 00 04 04`，与仓库 `12-vs010-caldata` 的偏移完全一致。
- 🔴 **同系判定**：两段第 12–15 字节都是 `18 04 00 03`，与 **RAX3000Q** 逐字节相同；
  VS010 是 `18 04 58 95`。→ 3000D 的本机校准数据属 **3000Q 系，不是 VS010 系**，
  这正支持「3000D 不该复用 VS010 的 board/switch 私有参数」。
- 这只能验**布局与偏移**；**验不了** 5.4 闭源栈是否接受 6.x payload 的 BDF，
  也验不了长稳。**BDF ≠ ART**，逐机校准仍从本机 mtd 实时提取。

## 校验

```bash
python3 vs010-custom/reference/art-backups/verify-art-backups.py --check
python3 vs010-custom/reference/art-backups/verify-art-backups.py --layout
```

## 归位根目录散件（可选）

```bash
python3 vs010-custom/sourcebuild/tools/cleanup-art-root.py --root .           # dry-run
python3 vs010-custom/sourcebuild/tools/cleanup-art-root.py --root . --apply   # 校验 sha 后才删
```

脚本会逐份比对根目录 `ATR文件/` 与本库 sha，全部一致才允许删；二次运行报 0 项。
