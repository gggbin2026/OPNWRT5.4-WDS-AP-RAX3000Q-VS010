# 上游同步与仓库体积 · R86
> 🔴 **r29.65bq 口径更正**：本文描述的是**已删除的 6.18NSS 老 workflow**
> （`.github/workflows/build.yml`），属另一条线的历史留档。**本仓库不编译 6.18**，
> 不出 6.18 固件；唯一编译入口为 `.github/workflows/vs010-build.yml`
> （`VS010-5.4 · Build 5.4 firmware` · Linux 5.4.164 / QSDK 11.5 / OpenWrt 21.02）。
> 下文所有「checkout FlyFish 6.18 / build.yml / 6.18NSS 产物」均为历史记录。


上游：[FlyFish-go/H3C-Magic-NSS](https://github.com/FlyFish-go/H3C-Magic-NSS) · 分支 `h3c-magic` · 基线记录见 `nwrt/baseline.env` 的 `PIN_FLYFISH_6_18_NSS`。

## 🔴 架构：编译树不存于本仓

`build.yml` 第二次 **checkout 上游** 仓库直接拉到 `openwrt/`：

```yaml
- name: Checkout 上游源码树（FlyFish 6.18NSS）
  uses: actions/checkout@v7
  with:
    repository: FlyFish-go/H3C-Magic-NSS
    ref: ${{ github.event.inputs.source_ref || 'h3c-magic' }}
    fetch-depth: 1
    path: openwrt
```

- 本仓只需 `nwrt/` 定制层 + workflow + 说明，**不再存 Makefile / target/ / package/ / .github/ci/ipq50xx/**
- 上游的内核、驱动、DTS、BDF、caldata、NSS 修复 **每次编译自动生效**，不用 fork 整树、不用 `git merge`
- `.config` 的 3 个上游片段、feeds.conf.default、板级全由 `openwrt/` 提供（`CI_DIR` 是相对编译树路径）；Assemble .config 加了三片段存在性早停，checkout 错仓库会立刻停编
- `source_ref` 填 commit 可锁定复现；留空跟进上游最新

## 三条命令

```sh
sh nwrt/scripts/sync-upstream.sh --check     # 打印上游 HEAD / 本仓 PIN
sh nwrt/scripts/sync-upstream.sh --merge     # 上游红线体检 + 更新 baseline.env 的 PIN 记录（不写源码回本仓）
sh nwrt/scripts/ci-gate.sh                   # push 前硬门禁 ✅ 22/22
```

`--merge` 会临时解包上游 tarball 跑 `check-upstream-fixes.py`，验完即删；**不会**把 11,340 个源码文件写回本仓。PIN 只是「上次核验过的基线」记录，编译前由 `upstream-preflight.sh` 比对，写死某个 sha 反而会挡住上游跟进。

## 编译前自动（不用手动跑）

`build.yml` 在 Checkout 上游之后、Feeds 之前有「上游比对与红线体检」step：

- 取上游 HEAD → 与 PIN 比 → 读编译树真实 HEAD → 写 `upstream-head.txt` / `upstream-sync-report.txt`
- 编译树 HEAD == 上游 HEAD → 打印「对齐上游最新」，继续编译
- 用户锁定旧 ref → 只 warning、不擅自覆盖
- 编译树不是 git 仓库（离线 tarball 兜底）→ 才走 `sync-files.py` 文件级同步
- 🔴 随后跑红线体检：NSS 12.2-156 + LOW、RAX3000Q caldata raw extract、QPIC ECC、三机型板级；任一不过 `::error::` 停编

## 🔴 仓库体积：这次可以真正清空

| 项 | 数值 |
|---|---|
| 改前 GitHub `size` | **296.8 MB**（工作树 74.78 MB + 约 222 MB 的 73,488 条上游历史） |
| R84 精简工作树 | 42.18 MB / 5,420 文件 |
| **R86 纯定制层** | **约 282 文件 / 5 MB**（`nwrt/` + workflow + 说明） |

```sh
sh nwrt/scripts/slim-to-custom-layer.sh                      # dry-run 看清单（0 删除）
sh nwrt/scripts/slim-to-custom-layer.sh --apply --yes-i-understand   # 清掉全部源码树文件
sh nwrt/scripts/compact-repo.sh --apply --yes-i-understand  # 压 73,488 条历史，地址不变
```

🔴 **防呆**：`slim-to-custom-layer.sh` 会先检查 workflow 第二次 checkout 是否已指向 `FlyFish-go/H3C-Magic-NSS`；没改就拒绝执行 —— 因为那时清空必挂。白名单：`nwrt/`、`.github/workflows/build.yml`、根 README / README.wds-ap / UPSTREAM-SYNC / CHECKSUMS / .gitignore / .gitattributes。`nwrt/最新UBOOT-RAX3000Q-VS010X64/` 刷机资料在 `nwrt/` 里，永远保留。

`compact-repo.sh` 会自动识别纯定制层仓并跳过 `prune-unrelated.sh`。压完 GitHub 页面不再显示「up to date with upstream」（本来内容就不同了），但 fork 标签与仓库地址不变；旧对象等 GitHub 后台 GC 后释放。

### 顺手清存储

Actions → 删除旧 workflow runs / artifacts（一次 6 包固件约 220 MB）；旧 Releases 附件也删。右侧 **About 描述**不是文件，要在 Settings 手动改：
```
VS010 / RAX3000Q / MR3000D-CI 三机型 WDS 网桥 / AP 分固件 · 6.18NSS · 仿 UBNT 界面 · 纯二层桥
```

## 本地想自己 make 怎么办

```sh
git clone --depth 1 -b h3c-magic https://github.com/FlyFish-go/H3C-Magic-NSS.git openwrt
# 把本仓 nwrt/ 放在 openwrt/ 的同级（即 $GITHUB_WORKSPACE/nwrt/）
cd openwrt && ./scripts/feeds update -a && ./scripts/feeds install -a
cat .github/ci/ipq50xx/{common,kmods-extra,h3c}.config ../nwrt/config/wds-ap.fragment > .config
make defconfig && make -j$(nproc)
```

## 当前上游状态（2026-12-05 实测）

`h3c-magic` HEAD 仍是 `1ccf836`（2026-11-29），**无新提交**。上游已带的修复：RAX3000Q caldata raw extract（防 `wmi -110`）、NSS 12.2-156+LOW、QPIC ECC、netifd 晚到、ath11k NSS 256M tx 补丁。

🔴 已知缺口：**MR3000D-CI 无专用 BDF 实体文件**、上游标注无实机测试；红线体检只 warning 不拦编译，详见 `nwrt/docs/刷机与验收.md`。

🔴 **边界**：编译依赖 GitHub runner 能访问上游公开仓库。内网/离线编译需要给 `UPSTREAM_TARBALL` 并提供 `openwrt/` 目录（preflight 有兜底同步），否则 checkout 那一步会失败。
