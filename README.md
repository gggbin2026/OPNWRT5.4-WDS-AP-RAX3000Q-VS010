# VS010-5.4 · 云端手动编译（当前版本 R210）

**编译入口**：`.github/workflows/build.yml`（`workflow_dispatch`，push 不自动编）。
GitHub → Actions → Run workflow → 选 device / variant → 点 Run。

**主题唯一来源**：`https://github.com/gggbin2026/AP-WDS-ZTJM`（v1.0.1 三个 ipk，
编译期自动拉入；失败三路回退仓内 `nwrt/vendor/ztjm-full/` 24 项）。本仓不自编译主题。
刷机后首次进 `192.168.1.1`：AP/WDS 对应 `/luci-static/ztjm/<模式>.htm`，
三个切换钮在 `/luci-static/ztjm/admin.htm` 系统后台。

**目录**：`nwrt/` 为定制层（config / files.manifest / variant / scripts/ci / tools /
target / vendor / reference），`ATR文件/`、`5.4系统备份文件/` 为红线资产。
`VS010-54-需求配置界面基准清单.md` 是要求基准；**`修复日志.md` 是唯一修复日志与变更清单**；`配置清单核验-R200.md` 是按基准清单 92 条逐组核验的结果，`逐行排查报告-R202.md` 是全仓逐行排查结论，`逐行排查报告-R203.md` 是主仓 × 主题仓交叉排查与跨仓契约闭合结论；`编译修复速查日志-R204.md`（R205 更新版）是下次编译/修复的排障索引；`逐行排查报告-R205.md` 是「24.X 主题版本能否装上」专项排查与自动落位根治结论；`逐行排查报告-R206.md` 是 #8 编译失败（50 errors）专项排查；`逐行排查报告-R207.md` 是「安装包能否真装进固件/装好/用起来」专项排查；`逐行排查报告-R208.md` 是主题仓 R318 单包化 / 版本口径 / 老内核适用专项；`逐行排查报告-R209.md` 是 #9 编译失败修复 + 借鉴 6.18 仓稳定编译机制专项；`优化减量与中文显示-R210.md` 是代码减量 + 编译中文显示专项，`清理仓库多余日志-一键.sh` 清理历史报告堆积。

**上传/更新**：补丁包先解压、按原路径覆盖（别传压缩包本身）；每次修复只改
`修复日志.md` 对应条目或跑 `sh 更新日志.sh <版本> "<标题>" "<内容>"`，不再新建报告/清单文件。

**红线**：DTS / 满格 BDF（`d5e813cd`·`b6cbcddc`）/ ART / 实机备份 / 三份 `.config` /
manifest / variant 一律不动。编译条目按清单 K6 只留 5 次（`KEEP_RUNS`/`KEEP_RELEASES`）。
