# WDS / AP 分固件定制层（本仓 = 上游源码树 fork）
> 🔴 **r29.65bq 口径更正**：本文件、[`nwrt/`](nwrt/) 与
> [`UPSTREAM-SYNC.md`](UPSTREAM-SYNC.md) 都是**另一条 6.18NSS 线的历史只读留档**，
> 描述的是**已删除**的旧 workflow `build.yml`。**本仓库不编译 6.18**，
> 唯一编译入口是 `.github/workflows/vs010-build.yml`
> （`VS010-5.4 · Build 5.4 firmware` · Linux 5.4.164 / QSDK 11.5）。
> 下方「编译入口 / 上游 6.18 / 6 包产物」等段落**全部作废**，仅作历史留档，勿照着操作。


本仓库是 [FlyFish-go/H3C-Magic-NSS](https://github.com/FlyFish-go/H3C-Magic-NSS) 的
完整源码树 fork（OpenWrt main / 内核 6.18 / Qualcomm NSS 卸载），**上游 README 见
[README.md](README.md)，本文件只说明我们的定制层**。

- 定制层全部在 **[`nwrt/`](nwrt/)** 命名空间：界面、设置、脚本、配置、U-Boot/BDF 资料、日志。
  与上游 11,340 个文件**零路径冲突**，所以可以直接 `git merge upstream/h3c-magic`
  跟进内核、驱动、DTS、NSS 修复。
- ~~编译入口：Actions → `Build WDS / AP 分固件（本仓定制 · 6.18NSS）`~~ 🔴 **已删除、已作废**。
  本仓唯一编译入口：**Actions → `VS010-5.4 · Build 5.4 firmware` → Run workflow**
  （`.github/workflows/vs010-build.yml`，`device=all` / `variant=both`；`workflow_dispatch`，push 不触发编译）。
- 产物：**3 机型 × 2 用途 = 6 个固件包**（VS010/RAX3000Q/MR3000D-CI × WDS/AP），
  每包 `factory.ubi` + `sysupgrade.bin`，附一个下载页 + 合并构建日志。

| 想做什么 | 看哪里 |
|---|---|
| 刷机 / 验收 | [`nwrt/docs/刷机与验收.md`](nwrt/docs/刷机与验收.md) |
| 哪些配置开、哪些关 | [`nwrt/docs/固件配置全量清单-开与关.md`](nwrt/docs/固件配置全量清单-开与关.md) |
| 全部修复历史（唯一日志） | [`nwrt/docs/修复日志-全量合并-R1-R79.md`](nwrt/docs/修复日志-全量合并-R1-R79.md) |
| 跟进上游内核/驱动 | [`UPSTREAM-SYNC.md`](UPSTREAM-SYNC.md) |
| 本地编译前秒检 | `sh nwrt/scripts/ci-gate.sh` |

> 老仓 `gggbin2026/gggbin2026-vs010-rax3000q-6.18` 已归档停用，不再出包。
> 上游自认测试版、未做长稳测试；刷前留另一个系统槽，VS010 TTL **1.8V**，
> 首次刷不要勾「保留配置」，别 `apk upgrade`。

## R82 · 机型（3 款）
| 机型 | workflow 里选 | 板级 FIT 配置 |
|---|---|---|
| 联通 VS010 | `vs010` / `both` | `config@mp02.1` |
| 中国移动 RAX3000Q / QY | `rax3000q` / `both` | `config@mp02.1` |
| 🔴 中国移动 MR3000D-CI | **`mr3000d-ci`**（单独点名） | **`config@mp03.3-m1`** |

🔴 **`both` 现在一次出三台共 6 个包**（R83 起）；只想单独试某台就点名 `vs010` / `rax3000q` / `mr3000d-ci`，各出 2 个包。

🔴 **MR3000D-CI 的 64 位 U-Boot 不能和 VS010 / RAX3000Q 混用**：仓库 `nwrt/最新UBOOT-RAX3000Q-VS010X64/` 是 mp02.1 用的；该机需要支持 mp03.3-m1 的 U-Boot，且上游标注「新机型无实机测试」，请留另一个系统槽。

## R84 · 精简与上游同步

- 仓库页面根 `README.md` 已按本仓实际重写（不再是上游 H3C 全家桶介绍）；副本在 `nwrt/README.home.md`。
- 精简：`sh nwrt/scripts/prune-unrelated.sh --apply` 删无关平台与杂项，幂等、不影响编译。
- 上游：`sh nwrt/scripts/sync-upstream.sh --merge` 吸收内核/驱动修复；**编译前 `build.yml` 也会自动比对并吸收**，详见 `UPSTREAM-SYNC.md`。
- 门禁：`sh nwrt/scripts/ci-gate.sh` → ✅ 20/20 PASS 才 push。

## R86 · 编译树来自上游 checkout

- 本仓只留 `nwrt/` 定制层 + workflow；`openwrt/` 由 Actions 直接拉 FlyFish-go/H3C-Magic-NSS:h3c-magic，上游内核/驱动/板级修复每次编译自动生效。
- 🔴 传完 R86 包后才可跑 `slim-to-custom-layer.sh --apply --yes-i-understand` 清源码树，再用 `compact-repo.sh` 压历史。顺序反了编译必挂，脚本有防呆。
- 编译前自动比对上游 HEAD + 红线体检；`source_ref` 填 commit 可锁定复现。详见 `UPSTREAM-SYNC.md`。
