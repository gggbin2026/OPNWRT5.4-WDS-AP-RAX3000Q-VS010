# VS010 / RAX3000Q 定制层入口（VS010-5.4 · r29.65l）

本仓库是 **FlyFish-go/H3C-RT3000-Product-R1** 的 fork（QSDK 11.5 / **Linux 5.4.164** / ipq50xx / 32-bit arm / 开源 ath11k），
上游整树保持原样，便于 `git pull upstream main` 拉取内核、ath11k、NSS、qpic 驱动修复。
全部定制在 **[`vs010-custom/`](vs010-custom/)**，与上游零路径冲突。

- 📖 唯一权威日志：[`VS010-定制总日志.md`](VS010-定制总日志.md)
- 🧭 迁移说明：[`VS010-迁移说明.md`](VS010-迁移说明.md)
- ✅ 自检：`cd vs010-custom/sourcebuild && sh tools/verify.sh`
- 🏗️ 编译固件：Actions → **`VS010-5.4 · Build 5.4 firmware`** → `device=all` / `variant=both` / `vs010_experimental=true`

## 🔴 重要提示（刷机前必读）

> **🔴 网口 / ping 不通排查**：本固件本机 DHCP 服务端全模式永久关闭，PC「自动获取」拿不到地址。
> 必须手动设 **IP `172.10.10.10`、掩码 `255.255.252.0`（/22）、网关 `172.10.10.241`**，再开 `http://172.10.10.241/`。
> 四个 RJ45 由 r29.65e/g 三层保证全通；**若靠电源侧某口仍 ping 不通**，先换其它口确认，
> 再 `echo 0 > /etc/vs010/lan4` 一秒回退三口通（跨 GMAC 为软件桥，NSS 硬件加速可能不走该口）。
> U-Boot failsafe 的 `192.168.1.1` 是救砖页，不属于固件，Linux 内已彻底清除。

> **🔴 内核唯一口径 Linux 5.4.164**；`5.4.213` 仅指历史 OEM 好固件闭源栈留档，不是本线。
> **🔴 老仓库 `WDS-AP-5.4-VS010-RAX3000Q` 已停用**，以后所有修复、优化只在本仓库。

## 上游内核/驱动修复怎么接进编译链

`git merge upstream/main` 后，把需要接的补丁转成 `.patch` / `.diff` 放进
`vs010-custom/sourcebuild/patches/` —— 编译 workflow 会在 feeds 之前自动注入。
🔴 别把上游 H3C RT3000 板级 BDF / DTS / 分区表直接 `cp` 进产物（板级不同，实机验证过的 FROZEN54 冻结项不可覆盖）。
