# nwrt/ 6.18 线只读取证 · 归档去向（r29.65ca）

本仓库**不编译 6.18**。此前 `nwrt/` 整棵 332 文件 / 94 MiB 是 6.18 线的 DTS / BDF /
ART / 刷机 / 修复日志只读取证，与 5.4 编译链零依赖（W2 已说明：子目录
`nwrt/.github/workflows/build.yml` GitHub 不认、不显示为编译项）。

r29.65ca 按「通读日志 + 合并优化」把其中 **330 份（97440270 B）** 移出仓库，
整棵压缩留档为 **`nwrt-6.18-取证归档.zip`**（94,070,664 B，`zip -t` 无错）：

- sha256：`3818b5a9576631ea1678a9009982c4964a5e9d572f06cfa5374e59e90cf01518`
- 内容：原始 `nwrt/` 全树（500 条目，含目录），可 `unzip` 完整还原
- 恢复：`unzip -o nwrt-6.18-取证归档.zip -d <仓库根>` 即回到合并前状态

**仓库内仅保留 2 份**（W9 口径护栏硬引用，均含「r29.65bq 口径更正」）：
`README.home.md`、`docs/VS010-6.18-修改大原则.md`。

实证：仅留这 2 份时 `sh vs010-custom/sourcebuild/tools/check-all.sh` → RC=0 全绿
（RESULT: PASS / K·N·TXPOWER·P·Q·R·S·LOG-MERGE 全 PASS）；整棵移走会
`FAIL W9 6.18 口径仍误导`，所以这 2 份不能删。

🔴 5.4 板级资产不在本归档里：`vs010-custom/reference/boards/`（30 项）与
`art-backups/` 是编译链/契约的冻结取证，仍在仓库内、一字未动。
