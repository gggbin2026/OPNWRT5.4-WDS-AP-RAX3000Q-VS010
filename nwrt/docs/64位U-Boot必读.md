# 🔴 64 位 U-Boot 必读（刷机前第一件事）

## 一句话

**本仓库编译出来的固件是 64 位（aarch64 / ARM64）系统。刷固件之前，必须先把路由器里的 U-Boot 换成
本仓库 `最新UBOOT-RAX3000Q-VS010X64/` 目录里的 64 位 U-Boot（IPQ50XX-Uboot）。**

32 位原厂 U-Boot **引导不了 64 位内核**。这不是「固件坏了」，也不是编译失败，是引导程序的位数不对。

## 为什么要换

| | 5.4 老仓 / 原厂 | 本仓 6.18NSS |
|---|---|---|
| 内核架构 | 32-bit arm | **64-bit aarch64（ARM64）** |
| U-Boot | 32 位 | **必须 64 位** |
| 跳转台词 | — | `Jumping to AARCH64 kernel via monitor` |

上游 `FlyFish-go/H3C-Magic-NSS` 的 README 也写明：VS010 / RAX3000Q 这批机型属于
「刷了 **IPQ50XX-Uboot** 的其他 IPQ50xx 机型」，才能引导 OpenWrt main / 6.18 的 aarch64 内核。

## 要下哪个文件（都在本仓库这个目录里）

目录：`最新UBOOT-RAX3000Q-VS010X64/`
链接：[打开 64 位 U-Boot 文件夹](https://github.com/gggbin2026/gggbin2026-vs010-rax3000q-6.18/tree/main/最新UBOOT-RAX3000Q-VS010X64)

| 机型 | 文件 |
|---|---|
| 联通 VS010 | `VS010/ipq5018_cucc_vs010.mbn`、`VS010/ipq5018_cucc_vs010-ram.uimg` |
| 移动 RAX3000Q / QY | `RAX3000Q/ipq5018_cmcc_rax3000q.mbn`、`RAX3000Q/ipq5018_cmcc_rax3000q-ram.uimg` |

同目录还有刷写教程：`刷UBOOT教程.doc`、`中国移动 RAX3000Q - IPQ50XX-Uboot.pdf`。
**机型不能混刷**：VS010 刷 VS010 的 U-Boot，RAX3000Q 刷 RAX3000Q 的 U-Boot；固件同理。

> 如实边界：目录名标 `X64`、上游 README 称 IPQ50XX-Uboot，本轮**没有反汇编这几个二进制去实测指令集**；
> 「64 位」按目录名、上游说明与实机成功日志（见下）标注。

## 怎么确认 U-Boot 已经是 64 位（串口 115200n8）

成功日志里会出现这两行（取自本仓 6.12 实机串口日志，6.18 同理）：

```
Jumping to AARCH64 kernel via monitor
[    0.000000] Booting Linux on physical CPU 0x0000000000 [0x51af8014]
```

看到 `Jumping to AARCH64 kernel via monitor` → U-Boot 是 64 位，可以继续。
看不到、且停在 `Starting kernel ...` 不动 → 先回去刷 64 位 U-Boot，别反复重刷固件。

## 刷错 U-Boot 的现象（别误判成固件问题）

- 卡在 `Starting kernel ...` 之后再无任何内核输出
- 亮红灯 / 一直不进系统、**WDS 固件** `ping 172.10.10.241` 全超时
  （R76 起 **AP 固件是 DHCP 自动获取**，请到上级租约表按 `AP-<IP末段>` 找，别 ping `.241` 判断）
- 反复回到 U-Boot 提示符、或自动进 Web failsafe
- 串口里没有 `Jumping to AARCH64 kernel via monitor`

这些都不是 `factory.ubi` 坏了，换 64 位 U-Boot 后同一份固件就能起。

## 其它两条硬前提（别漏）

1. **VS010 串口是 1.8V 电平**：只有 3.3V USB-TTL 必须加 1.8V↔3.3V 电平转换，**禁止直连 TX/RX**（有烧 SoC UART 的风险）。RAX3000Q 接之前同样先量板子电平。波特率 115200n8。
2. 首次刷**不要勾「保留配置」**；`factory.ubi`（U-Boot / TTL 首次刷、救砖）与 `sysupgrade.bin`（系统内升级）别互串；`VS010 刷 VS010、RAX3000Q 刷 RAX3000Q`。

## 给当前这批固件用的「可直接粘贴」片段

如果某次 Release 已经生成、还没带上这条警示，把下面这段**贴到 Release 正文最顶部**即可（不用重新编译）：

```markdown
> # 🔴 刷之前必看：本固件是 **64 位（aarch64 / ARM64）**
>
> **必须先刷本仓库 `最新UBOOT-RAX3000Q-VS010X64/` 目录里的 64 位 U-Boot（IPQ50XX-Uboot），再刷本页固件。**
> VS010 → `VS010/ipq5018_cucc_vs010.mbn`（+ `-ram.uimg`）；RAX3000Q → `RAX3000Q/ipq5018_cmcc_rax3000q.mbn`（+ `-ram.uimg`）；教程见目录内 `刷UBOOT教程.doc` / `中国移动 RAX3000Q - IPQ50XX-Uboot.pdf`。
> **32 位原厂 U-Boot 引导不了 64 位内核**：会卡在 `Starting kernel ...` / 亮红灯 / 反复回 U-Boot，不是固件坏了。
> 串口 **1.8V 电平**（VS010），3.3V 模块必须加电平转换、禁止直连。详见 [`docs/64位U-Boot必读.md`](https://github.com/gggbin2026/gggbin2026-vs010-rax3000q-6.18/blob/main/docs/64位U-Boot必读.md)。```

## 这份提示会出现在哪些地方

| 位置 | 生效时机 |
|---|---|
| 仓库 `README.md` 标题正下方、`FLASHING.md` 第 0 节、本文件 | 覆盖仓库后**立即生效** |
| 每次编译生成的 `固件下载页.html` 最顶部、Release 正文顶部、Actions Step Summary | **下次 Run workflow** 生效（只改生成脚本，编译链零改动） |
| 三界面 `/ubnt/` `/bridge/` `/ap/` 顶部红条、根跳转页、串口/SSH 登录 banner | **重新编译并刷入**后才在设备上出现 |

## 按上游 README 精确化（R62，避免说满）

上面写「32 位原厂 U-Boot 引导不了 64 位内核」是**保守口径**。上游
`FlyFish-go/H3C-Magic-NSS @ v0.1.0-pre.8` README 的原文是：

> 这些机型推荐先刷 **IPQ50XX-Uboot（v0.2.0 或更新）** 再用救援页安装，
> **固件本身也能由原厂 U-Boot 启动（未验证）**。

也就是：

| 情况 | 上游口径 |
|---|---|
| 刷了 IPQ50XX-Uboot **v0.2.0+** | ✅ 推荐路径，救援页写另一个系统槽 |
| 原厂 U-Boot | ⚠ 上游标注「未验证」，不保证 |

#21 实机日志里的 U-Boot 是 `U-Boot 2016.01-v0.2.0-3d259d66bfe4`（2026-11-15），
且出现 `Jumping to AARCH64 kernel via monitor` 后 6.18.64 内核正常启动 —— 说明这台
**已经刷了 v0.2.0 的 64 位 U-Boot**，所以「刷机亮红灯 / 卡 Starting kernel」不是引导程序位数问题。
本仓仍按推荐路径写警示（因为未验证的路径不该让用户去试），但因果要如实：
「亮红灯」优先查 **系统槽选择 / 内核校准数据 / 无线驱动**，不要一律归到 U-Boot。
