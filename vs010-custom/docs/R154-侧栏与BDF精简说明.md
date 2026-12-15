# R154 · 侧栏彩色图标修复 + BDF 只留三个有用的档位

## 一、侧栏：照实机图36 修好了

用户贴的实机侧栏（WDS Z / WDS 网桥 · UBNT STYLE）有 6 枚彩色图标：
蓝 3D 立方体（返回/退出）、蓝四方格（状态）、橙齿轮（系统）、青双齿轮（服务）、紫网络拓扑（网络）。

R153 已补 6 枚 SVG 与 `[data-title]` 分色规则，但**还有个真 bug**：CSS 里用相对 `url('icons/…')`，
workflow 把 `variant/ubnt-dark.css` 追加进 `/luci-static/vs010-ubnt/css/cascade.css` 后，
相对路径会解析到 `vs010-ubnt/css/icons/` —— 那里没有文件，图标 404。

R154 修了两处：

1. **绝对路径**：全部改 `/luci-static/ubnt/icons/…`，无论 CSS 被合到 `ubnt/` 还是 `vs010-ubnt/` 都命中。
2. **通用选择器**：补 `a.menu[data-title]::before` 等不限定祖先的规则，兼容 bootstrap / 原生 LuCI 模板结构，
   不只 Argon 的 `.main .main-left .nav` 结构。

同时把 `services.svg`（青双齿轮）、`network.svg`（紫拓扑）细调得更贴近实机图36。
`界面图/侧栏-6.18同款彩色图标.png` 是 245×616 竖屏对照图，图标直接读注入层同源 SVG，不是另画一套。

🔴 实机是否命中中文 `data-title` 仍需验收：DevTools 看 `<a class="menu" data-title="…">` 实际值即可，纯 CSS 不改内核。

## 二、BDF：从 85 个相关文件收敛到 3 档

### 保留的三个有用档位（每套成对两份）

| # | 档位 | sha256 前 12 | 为什么有用 |
|---|---|---|---|
| 1 | `boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用/` | `d5e813cd…` / `b6cbcddc…` | 实机信号满格同档，R151 主交付，带 `.meta` / `check-verified-bdf.py` |
| 2 | `boards/rax3000q/5.4-line/` | `d5e813cd…` / `b6cbcddc…` | RAX3000Q 编译期注入真源，`inject-rax3000q.py` 直接读 |
| 3 | `boards/mr3000d-ci/5.4-line/` | `76194d62…` / `56ef3da4…` | Actions 默认 `board_bdf=ported-3000d-5.4`，`apply-official-bdf.py` 直接读 |

**另外两份不能删的编译期件**：`sourcebuild/package/ipq-wifi/board-cucc_vs010.{ipq5018,qcn6122}`（sha 同档位 1），
`inject-vs010.py` 从这里注入 VS010 板级 BDF。

### 删了什么（87 项，逐路径见 `R154-BDF删除清单.txt`）

- 旧实验档 `cucc_vs010-VS010专属-5.4.164移植档`（131133 B 简版头，缺 23 B QCA 头，仅格式对照）
- `boards/vs010/` 整棵：candidates-r29.65ch（8 份实机判负候选档）、xorfix-54-power、xorfix-oem-54、official-6.x、5.4-line、5.4-native
- `boards/mr3000d-ci/` 的 official-6.x / candidates-r29.65ck / 5.4-native；`boards/rax3000q/official-6.x`
- 6.4 基线 / OEM 归档里的 BDF 实体：`rax3000q-6.4-baseline/bdf/`、`vs010-6.4-baseline/bdf|oem/`、`vs010-oem/`
- 上游快照与 variants 里的 BDF 实体：`sourcebuild/reference/upstream/{h3c-rt3000-qsdk-5.4,kkstone}/`、`sourcebuild/reference/variants/`

### 特意恢复、没删的非 BDF 资料

`sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/` 的 r14 上游 5 个 patch、README、文件清单、MANIFEST；
`vs010-6.4-baseline/source-snippets/` 的 DTS / inc / 注入脚本；`vs010-oem/` 与 `6.4-baseline/oem/` 的非 BDF 资料。
这些是板级取证，不是 BDF 文件 —— 只删其中的 BDF 二进制。

### 对编译链的影响（如实）

- 默认 `board_bdf=ported-3000d-5.4` → 读档位 3，**不受影响**。
- `official-all` / `vs010_candidate_bdf` / `mr3000d_signal_bdf` 等实验输入 → 目录/文件缺失，
  workflow 有 `[ -d ]` / `[ -f ]` 保护，走 `::warning::` 跳过或脚本全容错回退 `stable`，**不判红**。
- `sourcebuild/tools/` 里指向已删档位的脚本（apply-candidate-bdf.py 等）保留不动，避免动自检断言链；
  它们默认 `false` 零动作。
- 🔴 **自检闸门仍是 `RESULT: FAIL`**（历史冻结 62 项 manifest / 契约 210 项 / `vs010-apply-config` 回归），
  与 R153 结论相同；删档位会让 `verify-candidate-bdf.py` 相关断言新增 FAIL，需连同护栏一起更新到 R154 真值才能编译。

## 三、落地

本轮是**删除型变更**，增量包无法表达删除，必须用整树覆盖：

```sh
cd /path/to/OPNWRT5.4-WDS-AP-RAX3000Q-VS010
find . -mindepth 1 -maxdepth 1 ! -name .git -exec rm -rf {} +
unzip -o VS010-5.4-R154-清空仓库整树覆盖-35MiB.zip -d .
sha256sum -c MANIFEST.sha256
```
