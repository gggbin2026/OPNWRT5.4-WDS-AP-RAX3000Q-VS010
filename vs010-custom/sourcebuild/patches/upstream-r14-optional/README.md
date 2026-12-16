# 上游 r14 同线修复 · 可选集（默认不进编译链）

> 直系上游 = **FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e（r14）· Linux 5.4.164 / QSDK 11.5 / 32-bit arm**
> 本仓库根目录 9392 个文件就是它的完整快照；编译链仍锁 `kkstone/immortalwrt-ipq50xx @ e1ea5628`
> （同为 21.02 / 5.4 QSDK），靠 `patches/` 把上游修复以「编译期新增补丁文件」落位。

## 为什么只有 2 条默认启用

`patches/` 根目录里的 2 个 `VS010-5.4-r14-0*.patch` 是**新增文件型 git patch**，
`git apply --check` 零上下文依赖；它们作用的内核源码与上游是同一个 QSDK ref
（`d5fcb18e5420670c8734c6a659873e73adab6dac`，`target/linux/ipq50xx/Makefile` 与上游逐字节一致）。

本目录的文件**不自动应用**：hostapd / netifd / iwinfo / NAND / init.d 的源码在 kkstone 里来自
外部 tar 或由其它补丁动态生成，版本未逐字节锁定；直接放进根目录会让 `make` 阶段补丁失败 →
编译判红。要启用：先试编验证上下文，再把单个文件 `mv` 到 `../`（即 `patches/` 根）。

## 逐项评估

| 文件 | 上游 commit | 收益 | 不默认启用的原因 |
|---|---|---|---|
| `371-ap_sta_update_follow_uplink_width.patch` | 0212887 | WDS/中继 AP 跟随上行信道时保住 160/80MHz 频宽 | hostapd 源码来自外部 tar，版本未锁 |
| `100-wireless-do-not-force-ap-isolation.patch` | 18ba5cc | 同 AP 客户端互通（NSS offload 绕过桥 hairpin 时失效） | netifd 源码来自外部 tar，版本未锁 |
| `100-nl80211-scan-on-ap-interface.patch` | 1bf8bb8 | AP 接口可发起扫描 | kkstone 无 `iwinfo/patches/` 目录，源码外部下载 |
| `ath11k-recovery` | 9e33431 | Q6 崩溃 3 秒自恢复、不整机重启 | 开机后台最多 60s；与「单常驻 tick、零用户态守护」口径冲突，且 `set_fw_recovery` debugfs 节点未在本线验证 |
| `431-mtd-h3c-honor-uboot-nand-handoff.patch` | 3b7c9bf | 用 U-Boot 识别的 spare/ECC（含 DS35M1GA） | 依赖 H3C U-Boot `nandspare=/nandeccbits=` 命令行 + HW-D gate，本机串口没有这些参数；改 nand_ids.c 有已正常挂载 rootfs 的回归风险 |
| `430-mtd-hwd-accept-ecc4-spare64-nands.patch` | be342f1 | 多种 ECC4/spare64 NAND | 明确是 H3C NX30 HW-D 专用 |
| `216-ath11k-dont-enable-bss-color-collision...patch`（不在本目录） | bdd49ae 同批 | HE BSS color | **kkstone 基线已逐字节存在**，无需重复注入 |

## 已评估、明确不动

- `7b5d830` / `1a0411a`（ECM 桥加速、删 618 行 Disable-bridge-feature）：会改变已实机验证的
  WDS 桥行为，且 `bridge-nf` 类改动踩本仓库 NSS 红线。
- `fe770a7`（WAN PHY 跟踪）、`9127e44`（H3C 首启 wifi 策略）：H3C 板专用；我们已有自己的
  `99-vs010-zfinalize`，叠加会冲突。
- `9137e2d`（backports 构建路径可复现）：非功能性，不夹带。

## 启用方法（逐条试，别一次全开）

```sh
cd vs010-custom/sourcebuild/patches
mv upstream-r14-optional/371-ap_sta_update_follow_uplink_width.patch .
# Actions → Run workflow（先单选一套试编）；日志出现 [patch] ✅ 且编译绿 → 再试下一条
```
不通过就 `git apply --check` 会精确报哪行上下文不匹配；移回 optional 即可，无残留。
