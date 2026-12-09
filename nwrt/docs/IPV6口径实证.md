# CONFIG_IPV6（A 方案）口径实证 · R35

> 这份文档用来**收口挂了 4 轮的「A 方案欠账」**。它不是再改一个开关，而是把
> 「到底关了什么、会不会砸坏什么」在**上游 v25.12.6 真实源码树**上查清楚，
> 把仓里互相矛盾的三句旧断言统一，并让 CI 日志下次自动给出真值。

## 一、欠账的由来（为什么挂了 4 轮）

R31 记的是：「你早先选了 A 方案『先跑一次编译验证 DTS，确认出包后再改』」。
R32/R33/R34 每轮都写「`CONFIG_IPV6` 保留（A 方案欠账，说一声出 R3x）」，
理由是「不往刚验证过的编译链塞未实跑过 defconfig 的变量」。

**但盘点下来，这个账其实记歪了**：

| 说法 | 出处 | 实测 |
|---|---|---|
| 编译期 `CONFIG_IPV6=n` | `config/gen-config.sh:67` | ✅ 官方基线（NSS=0）**一直就是这么做的**，每次 defconfig 前都写 `# CONFIG_IPV6 is not set` |
| 「内核 IPv6 支持本来就在」 | FIRMWARE 第 28 轮 | ❌ 对默认基线不成立（下面实证） |
| 「NSS 基线保留 `CONFIG_IPV6` 内核符号」 | `gen-config.sh:69` 注释 | ❌ 措辞错：`CONFIG_IPV6` 是 build 全局项，内核符号叫 `KERNEL_IPV6` |
| `common.seed` 末尾 `# CONFIG_IPV6 is not set` | seed 第 79 行 | ⚠ 是**注释**，while 循环 `case '#'*) continue` 直接跳过，不生效；看起来像配置其实不是 |

所以真正欠的不是「改」，是**「在真实树上复验 + 把口径统一」**。

## 二、真实树实证（openwrt/openwrt @ v25.12.6，12391 条目的全树 tarball）

扫描方式：Python `tarfile` 流式读 `openwrt-25.12.6.tar.gz`，逐文件找
Makefile / Config.in / config-6.12 / Config-*.in 里的 IPV6 行；原文见
`tests/ipv6-impact.txt`（可离线复跑）。

### 2.1 两个符号的真实关系

```
config/Config-build.in:190
    config IPV6
        def_bool y                 ← 构建全局开关（默认 y）

config/Config-kernel.in:1130
    config KERNEL_IPV6
        def_bool IPV6              ← 直接跟随 IPV6！

target/linux/generic/config-6.12（内核模板）
    # CONFIG_IPV6 is not set
```

**结论 A**：`CONFIG_IPV6=n` 会连带 `KERNEL_IPV6=n`，**内核 IPv6 也一起关**。
R28 那句「`# CONFIG_IPV6 is not set` 只关了用户态全局项，内核 IPv6 支持本来就在」
是错的 —— 那条实机串口日志（`NET: Registered PF_INET6 protocol family`）来自
NSS 基线/更早的固件（NSS=1 分支不写 `is not set` → IPV6=y → KERNEL_IPV6=y），
不能推到默认 `official-25.12`。R35 纠正，不改动历史记录正文，只在第 35 轮立勘误。

### 2.2 关掉 IPV6 会不会砸坏本仓的 29 个 =y 包

全树 `DEPENDS` 含 `@IPV6` / `+IPV6` 共 **17 行**，落在 14 个包目录：
`464xlat / 6in4 / 6rd / 6to4 / ds-lite / map / nat46 / odhcp6c / odhcpd /
dnsmasq / firewall / gre / vti / iptables`。

逐条核对本仓 `common.seed` 的 29 个 `=y` 包：**无一命中**。

关键点逐条：

| 包 | 真实定义 | 对本仓 |
|---|---|---|
| `dnsmasq` | 默认变体 `nodhcpv6`，`DEFAULT_VARIANT:=1`，`DEPENDS:=+libubus +@BUSYBOX_CONFIG_PIDOF` | ✅ 不依赖 IPV6（R31 判断准确） |
| `dnsmasq-dhcpv6` | `DEPENDS+=@IPV6`（Makefile:60） | 本仓不编 |
| `dnsmasq-full` config | `depends on IPV6 && PACKAGE_dnsmasq_full_dhcp`（:106） | 本仓不编 |
| `odhcpd` | `DEPENDS+=@IPV6`（:57） | seed 已显式 `is not set` |
| `firewall` / `iptables` | `+IPV6:libip6tc` 等**条件**依赖 | firewall4/firewall 本仓已关；条件依赖不满足就少编，不报错 |
| `nftables` | Makefile 全文**无** IPV6 | ✅ `nftables-nojson` 不受影响 |
| `kmod-nft-core` | `+IPV6:kmod-nf-reject6 / +IPV6:kmod-nf-conntrack6 / +IPV6:kmod-nf-log6` | 条件依赖；关 IPV6 反而**少编 3 个 v6 模块**（省空间） |
| `kmod-nft-bridge` | `DEPENDS:=+kmod-nft-core`，仅此一条 | ✅ 不受影响 |

**结论 B**：官方基线编译期关 IPV6，**不影响任何 MUST 包、不影响二层 DHCP 防护**，
还顺带少编 3 个 v6 内核模块。这正是「占用最低」的口径。

### 2.3 DHCPv6 拦截在关 IPV6 后还灵不灵

`files/etc/init.d/l2-guard` 的规则是：

```
iifname { "wlan*", "phy*-ap*" } udp sport 67  udp dport 68  drop
iifname { "wlan*", "phy*-ap*" } udp sport 547 udp dport 546 drop
```

**纯 UDP 端口匹配，bridge 表里没有任何 `ip6` 家族表达式**。nft 的 payload 匹配
只读链路层/传输层头部，不要求内核注册 PF_INET6。所以
`CONFIG_IPV6=n` 下 DHCPv6 Offer/ACK 照样被丢。

**结论 C**：无线侧 DHCPv4/v6 防护与内核 IPv6 开关**正交**；
R23 那次「nftables 未进 .config」是裸符号幽灵问题，与 IPV6 无关，别混为一谈。

### 2.4 NSS 基线为什么保留

`gen-config.sh` 的 `NSS=1` 分支不写 `is not set` → `IPV6=y` → `KERNEL_IPV6=y`，
内核 IPv6 在；网络层由三层关死：

1. 编译期 seed 显式 `odhcpd / odhcpd-ipv6only / odhcp6c / luci-proto-ipv6` 全 `is not set`
2. `files/etc/sysctl.d/99-nwrt-no-ipv6.conf`：`disable_ipv6=1 / accept_ra=0 / autoconf=0`
3. `bridge-netfix` 删 `network.wan6`、`br_lan.ipv6='0'` / `lan.ipv6='0'`

老仓 `reference/old54/STANDARDS.md` 记「QSDK 12.2 / NSS 驱动有编译期依赖，
删 CONFIG_IPV6 会破坏无线与网口加速」—— 这是 5.4 闭源栈的口径。
**本仓未在 qosmio/openwrt-ipq @ 25.12-nss 真实树上实证过这条依赖**，
所以保留 NSS 分支不动，如实标注「按老仓口径保守保留，未实证」，不假装验证过。

## 三、R35 实际改了什么

| 文件 | 改动 | 是否改变生成的 `.config` |
|---|---|---|
| `config/gen-config.sh` | ① IPv6 段注释纠正（不再把 `CONFIG_IPV6` 叫「内核符号」）② 新增 **6.7) defconfig 后打印 `CONFIG_IPV6` / `CONFIG_KERNEL_IPV6` / `@IPV6` 影响面提示**，只打印、不新增停编点 | ❌ 不变 |
| `config/common.seed` | 删掉末尾那行**看起来像配置其实不生效**的 `# CONFIG_IPV6 is not set`，换成明确说明 | ❌ 不变（本来就被 `continue` 跳过） |
| `docs/IPV6口径实证.md` / `tests/ipv6-impact.txt` | 新增，真实树实证快照 | ❌ |
| `scripts/offline-check.sh` / `verify.sh` / `small-assets.manifest` | 新增断言与清单条目 | ❌ |
| 文档 / 汇总 | 第 35 轮、勘误、倒序汇总 R35、去掉累计欠账第 1 条 | ❌ |

**所以 `.config` / DTS / 内核补丁 / 插件 / 主题 / rootfs / workflow 全部零改动，
不需要重新编译**；只是下次 Run workflow 时 `gen-config.sh` 会在
`defconfig OK` 之后多打 4 行真值，把「在真实树跑 defconfig 复验」这个承诺
变成 CI 日志里看得见的事实。

## 四、CI 日志预期（下一次 Run workflow）

```
[gen-config] defconfig OK，丢弃幽灵包 N 个
[gen-config][IPV6] baseline=official-25.12 nss=0 期望=off（NSS 基线期望=on）
[gen-config][IPV6] .config 实际：CONFIG_IPV6=not-set  KERNEL_IPV6=not-set
[gen-config][IPV6] @IPV6 影响面 17 处，本仓 29 个 =y 包无一命中（见 tests/ipv6-impact.txt）
[gen-config][IPV6] 口径：官方基线编译期关（连带内核）；NSS 基线保留内核符号、网络层 sysctl 关死
```

如果 CI 里 `CONFIG_IPV6` 实际是 `y`（说明上游 Kconfig 改了或 seed 被覆盖），
日志会明明白白显示 `=y`，不再靠猜 —— 这就是 R31 承诺的「在 CI 真实树跑
defconfig 复验」的落地形式：**不新增停编点，只把真值摆出来**。

## 五、如实边界

1. 本轮实证是**真实 v25.12.6 全树的静态 Kconfig/DEPENDS 扫描**，不是在本地跑
   `make defconfig`（沙盒没有 install 过的 feeds，跑出来的包级结果不可信）。
   符号级的 `def_bool IPV6` 推导是确定的；CI 真值由新增的 6.7) 打印兜住。
2. **NSS 基线的「驱动编译期依赖 IPV6」未在 qosmio 真实树实证**，按老仓口径
   保守保留；不在本轮动它。
3. 6.18 两组仍 experimental、NSS feed 原文未实证、`luci-compat` 404、
   开机两次 `wifi reload`、完整 CI `make` 最后一次真实成功是 run #6，均未闭环。
