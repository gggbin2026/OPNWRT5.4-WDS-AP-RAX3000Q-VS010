# VS010 / RAX3000Q 定制层入口（r29.65k）

本仓库是 **FlyFish-go/H3C-RT3000-Product-R1** 的 fork（QSDK 11.5 / Linux 5.4.164 / ipq50xx），
上游整树保持原样以便随时 `git pull upstream main` 拉取内核、ath11k、NSS、qpic 驱动修复。

我们对 **CUCC VS010 / CMCC RAX3000Q** 的全部定制（界面、配置脚本、诊断工具、63 项 manifest、
238 包配置、冻结基线、实机取证、文档）在 **[`vs010-custom/`](vs010-custom/)**，与上游零路径冲突。

- 📖 唯一权威日志：[`VS010-定制总日志.md`](VS010-定制总日志.md)
- 🧭 迁移说明与边界：[`VS010-迁移说明.md`](VS010-迁移说明.md)
- 🔧 核心定制：[`vs010-custom/sourcebuild/`](vs010-custom/sourcebuild/)
- ✅ 自检：`cd vs010-custom/sourcebuild && sh tools/verify.sh`

🔴 内核唯一口径 **Linux 5.4.164**；`5.4.213` 仅指历史 OEM 好固件闭源栈留档，不是本线。
⚠️ 老仓库 `WDS-AP-5.4-VS010-RAX3000Q` 已停用；CI 编译适配需单独一轮，见迁移说明。
