# board/baselines · 四条基线的板级镜像（r25 · 方案 B）

**一句话**：每条基线一套**独立、自洽、按上游路径镜像**的板级资产；编译期只做
「选目录 → 同步 → 严格校验」，零改名、零多布局探测兜底。

## 为什么必须分开

r24 事故的根就是「一套 DTS 塞给所有基线」：那份 `board/*.6.12.dts` 是
OpenWrt **main / 6.18** 的网页还原版，带着 `&uniphy0` + `UNIPHY_CLK_REF` /
`UNIPHY_REFCLK_25MHZ`；而 `v25.12.6` 稳定树全树 7038 个 dts/dtsi/h/patch
里这三个符号 **0 命中**，官方 `ipq5018-pz-l8.dts` 也没有该段。
再加上注入时文件名多了 `.6.12` 后缀 ≠ `DEVICE_DTS` → 跑满 1h8m 才炸。

本轮联网逐文件实证，四条基线的板级环境**根本不一样**：

| 基线 | 内核 | `DEVICE_DTS_DIR` | 板级 DTS 落点 | RAX3000Q 原生 | `&uniphy0` |
|---|---|---|---|---|---|
| `official-25.12` | 6.12.112 | `$(DTS_DIR)/qcom` | `files/arch/arm64/boot/dts/qcom/` | 无 | 非法 |
| `qosmio-25.12-nss` | 6.12.116 | `$(DTS_DIR)/qcom` | 同上 | 无 | 非法 |
| `official-main` | **6.18** | **`../dts`** | **`target/linux/qualcommax/dts/`** | **有**（Device + DTS） | 合法 |
| `kuncy7-6.18-nss` | 6.18.60（REPO 未配） | 按 main 同布局备好 | `target/linux/qualcommax/dts/` | 按实树 | 按实树 |

main 还额外实证：`KERNEL_PATCHVER:=6.18`、`ipq50xx.mk` 15485B 且已有
`define Device/cmcc_rax3000q`、02_network 2882B、dt-bindings dtsi 仍在
`files/.../dts/qcom/`（**混合布局**）。盲目追加 Device 会重复定义。

## 目录约定

```
board/baselines/<baseline-id>/
├── layout.env                    # 该基线唯一真值：镜像路径 / 内核 / 允许符号 / 状态
├── MANIFEST.sha256               # 本目录所有文件校验和
└── target/linux/qualcommax/     # ★ 严格镜像上游路径，文件名即最终名
    ├── <DTS_DIR>/ipq5018-vs010.dts
    ├── <DTS_DIR>/ipq5018-rax3000q.dts
    ├── image/ipq50xx.mk          # Device 定义片段（追加片段，不是整份覆盖）
    └── ipq50xx/base-files/etc/board.d/02_network   # 注入片段
```

- **文件名就是最终名**：`ipq5018-vs010.dts`，不带 `.6.12`；与
  `Device/Default` 推导的 `DEVICE_DTS` 一一对应，同步时不改名。
- **上游目录一变立刻报错**：`board-sync.py` 按 `layout.env` 的单一路径
  `[ -d ]` / `[ -f ]` 严格校验，不再「三种布局探测兜底」（探测兜底正是隐患：
  布局变了它默默选另一个，然后到 make 才炸）。
- `ipq50xx.mk` 只做**逐段追加**：`board-sync.py` 按 `define Device/<name>`
  切段，上游已有的 Device 跳过（6.18 组 rax3000q），缺 `DEVICE_PACKAGES`
  打 `::warning::` 不擅改。

## 编译期流程

```
Run workflow → 解析 baseline.env → clone 上游
  → sh scripts/board-check.sh            # 纯仓库预检，clone 前，秒级
  → sh scripts/board-inject.sh … $BASELINE
       └─ board-sync.py：读 layout.env → 严格校验上游布局
                       → 镜像同步 DTS（零改名）
                       → sha256 / 花括号 / 跨基线符号校验
                       → 逐段追加 Device / 注入 02_network
                       → 落地断言
  → make
```

## 各基线状态

- `official-25.12`（**默认**）、`qosmio-25.12-nss`：`STATUS=stable`，
  DTS 为 r24 保守版（无 uniphy），6.12 布局已用 v25.12.6 / qosmio 实树核对。
- `official-main`：`STATUS=experimental`，滚动树不可复现；
  RAX3000Q 用 **openwrt main 原文**（含 `&uniphy0`，在 6.18 合法），
  VS010 由本仓补（main 全树 0 命中）。Run workflow 务必填 `source_ref` commit。
- `kuncy7-6.18-nss`：`STATUS=experimental` 且 `baseline.env` 的
  `REPO_KUNCY7_6_18_NSS` 为空 → `resolve-baseline.sh` 直接拒绝。
  填入地址后先跑 `sh scripts/board-check.sh kuncy7-6.18-nss`，
  再按实树跑 cpp 预检确认 DTS 绑定。

## 修改规矩

1. 改某基线的 DTS → 改它自己目录里的那份，**不要改别的基线**。
2. 改完 `sh scripts/board-check.sh` 重新生成/校验 MANIFEST（脚本会提示）。
3. 上游换布局 → 改该基线 `layout.env` 的 `DTS_DIR`/`MK`/`NET`，
   **不要**在 `board-sync.py` 里加探测兜底。
4. 旧的 `board/ipq5018-*.6.12.dts` / `board/ipq50xx.device.inc` /
   `board/02_network.inc` **已退役**，仅留作 r24 参考，编译期不再读取。

完整实证与推演见 `FIRMWARE.md` 第 25 轮、`docs/板级真值.md` r25 段。
