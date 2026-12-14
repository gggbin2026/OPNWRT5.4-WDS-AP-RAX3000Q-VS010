# VS010 · 从「好机器」导出 BDF（r29.41）

> 你问的两件事：**能不能导** → 能；**怎么操作** → 下面照抄即可。
> 但先把最容易白忙的一句放前面：**备份包里其实已经导好了，而且我们用过、实机照样崩**。
> 真正缺的不是"再导一次"，而是"同栈同格式、实机验证不崩"的那一份。

---

## ① 为什么「从好固件导出的 VS010 BDF」不能直接救回来

| | 好固件（备份里那个） | 我们编译的固件 |
|---|---|---|
| 内核 / 栈 | `5.4.213` · QSDK 12.2 · **闭源 qca-wifi** | `5.4.164` · **开源 ath11k** |
| BDF 形态 | 裸 `bdwlan.b10` / `qcn6122/bdwlan.b60`，各 131072 B | `board-2.bin` **容器**：84 B 头（`QCA-ATH11K-BOARD` + `qmi-board-id`）+ 131072 B body |
| 加载来源 | `0:ART` 分区 @`0x1000`（2.4G）/ @`0x26800`（5G） | `ipq-wifi-cucc_vs010` 包把容器放进 `/lib/firmware/ath11k/.../board-2.bin` |
| dmesg 实证 | `Downloading BDF: IPQ5018/bdwlan.b10, size: 131072` | `qmi failed to load CAL data file:caldata.bin` → `phyrf_bdf.c:6245 Assertion axis_value == ANTENNACHAIN_AXIS_Z failed` |

🔴 **把闭源栈的裸 BDF 塞进 ath11k 容器，Q6 WLAN 固件（`WLAN.HK.2.7.0.1`）解析天线链段时就会断言失败**：
`param0/1/2 :zero` → `remoteproc crash` → `ath11k_core_ssr_notifier_cb` 里 `BUG()` → `Kernel panic` → 3 秒重启。
这是**格式与加载栈不同**，不是"校准数据丢了"。所以再导一次同样的 ART，结果不会变。

## ② 备份包里已经有什么（不用再导）

```
3000Q-VS010-固件/
├── VS010-smem_0-ART.bin                        1 MiB  ← 这台机器 0:ART 全分区
├── ATR文件/d83dcc685b5a-VS010-smem_0-ART.bin   1 MiB  ← 同一份的备份副本
├── reference/vs010-oem/
│   ├── 0-ART.bin                               1 MiB
│   ├── bdwlan.b10                              131072 B  ← 2.4G 裸 BDF（好机器）
│   ├── qcn6122_bdwlan.b60                      131072 B  ← 5G 裸 BDF（好机器）
│   ├── board-cucc_vs010.ipq5018                131156 B  ← 84B 头 + ART body（OEM 档）
│   └── board-cucc_vs010.qcn6122                131156 B
└── reference/vs010-6.4-baseline/bdf/variants/
    ├── board-cucc_vs010.boardid16.ipq5018      ← 2.4G 换 board-id=16 的备选
    └── board-cucc_vs010.boardid96.qcn6122      ← 5G 换 board-id=96 的备选
```

`sourcebuild/tools/make-vs010-bdf.py --art <ART.bin>` 就是把上面这份 ART 切成 body、套 84B 头生成容器。**r29.32 之前用的就是它**，实机崩；r29.32 换成 whmzsu 通用档（5G 那份其实是 `qcn6102`，硬件是 QCN6122），实机也崩。**两档都判负**。

## ③ 你手上现在最值钱的那台：RAX3000Q 固件刷进 VS010、不操作就不重启

这份固件用的是 `ipq-wifi-cmcc_rax3000q` 容器 —— **和我们的编译线同栈、同格式**，而且你实测它不会让 Q6 崩。
从这台导出「它正在用的 board-2.bin」，才是能做 A/B 对照、真正推进根治的东西。

### 导出步骤（TTL 串口或 SSH，全程只读）

```sh
# 1) 看它到底加载了哪几个 BDF / 有没有崩
dmesg | grep -iE 'board|bdf|bdwlan|caldata|ath11k|qmi|phyrf|fatal' | tail -40

# 2) 列出固件里所有 BDF 文件（ath11k 栈是 board-2.bin / board.bin）
find /lib/firmware -type f \( -name 'board*.bin' -o -name 'bdwlan*' -o -name 'caldata*' \) \
  -printf '%s %p\n' 2>/dev/null | sort -n

# 3) 把两份容器读出来（路径按第 2 步实际结果改）
ls -l /lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin \
      /lib/firmware/ath11k/qcn6122/hw1.0/board-2.bin

# 4) 顺便留一份 ART（判断是不是板级校准差异）
cat /proc/mtd | grep -i art
dd if=/dev/mtd13 of=/tmp/art.bin bs=1M count=1     # 分区号按 /proc/mtd 实际改

# 5) 传出来：串口用 base64 分段贴回给我（每份 131 KB → 约 180 KB 文本）
base64 /lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
base64 /lib/firmware/ath11k/qcn6122/hw1.0/board-2.bin

#    有网口/SSH 的话更快（PC 上先 nc -l -p 9999 > board2_ipq5018.bin）：
#    nc <PC-IP> 9999 < /lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
```

> ⚠️ **第 5 步别只给 sha256**：我要的是**内容**，因为要逐段对比天线链段（`axis_value` 那块）到底差在哪几个字节。

## ④ 拿到之后我怎么做（不用你手工改）

1. 用 `make-vs010-bdf.py` 的 84B 头（`qmi-board-id=36` / `96`，保持 VS010 的 DTS 真值）+ 你导出的 body，生成 `board-cucc_vs010.ipq5018/.qcn6122`；
2. 只改 `sourcebuild/package/ipq-wifi/` 两个容器，**不动 `.config` / DTS / 内核 / workflow**（不引入编译失败）；
3. 先出补丁包给你推，再 `Run workflow`；刷入后 TTL 录 `phyrf_bdf.c` 之后到 `Kernel panic` 之间的全文，确认 Q6 不再断言。

## ⑤ 同时别忽略另一半：触发点是「操作」不是「上电」

你发现「不操作不重启、一操作就重启」，和串口日志完全对得上：

```
静置         → Q6 不重新解析 BDF → 不崩
点保存/切模式 → vs010-apply-config 的 /sbin/wifi reload → Q6 重载 BDF → 断言 → panic
```

r29.41 已装 **wifi reload 守卫**：`phy=0` / `dmesg` 有 `phyrf_bdf` / `remoteproc` 非 running 时，
**只写 UCI、跳过 reload**，页面会提示「🛡 射频未就绪，已跳过 wifi reload，配置已保存」。
所以就算 BDF 还没修好，操作界面也不会再把它踢进重启循环。

---

**一句话**：备份里的好机器 BDF 早就有、也用过、不管用；请从「RAX3000Q 固件刷 VS010 那台能稳定跑的机器」按 ③ 导出两份 `board-2.bin` 贴回来，我按 ④ 定点修。这轮没动任何 BDF。

---

## 🔴 r29.44 结论：不用导了

用户 010 刷 `ByteArray0/Actions-OpenWrt-RAX3000Q` 固件后 `iw dev` 实证 **phy#0 wlan0 + phy#1 wlan1 双 AP up**，Q6 固件与本编译线逐字相同（`WLAN.HK.2.7.0.1-01744 / 2022-08-04 13:28`），`board_id 0x24/0x60` 与容器头一致。ByteArray0 是 kkstone 同树 fork，它的 BDF 就是本仓 `sourcebuild/reference/upstream/kkstone/board-cmcc_rax3000q.*`。

**r29.44 起编译用容器已整份对齐该档**，实机验证无线可用。本文上面所有「从好机器导出 / base64 贴回」步骤**全部作废**，不要再导、不要再放备份目录、不要再导全盘。回退命令仍保留在 `make-vs010-bdf.py --generic / --oem / --art`。

---

## r29.51 更正 · caldata 重新列入导出清单

本文 r29.44 之前写过「caldata 不是缺件，别再导了」，依据是**闭源 OEM 好固件**
`cnss[2]: WARN: Caldata not present. Skipping caldata download`。🔴 **这个推论是错的**：
那是 cnss / qca-wifi 栈，不是我们这条 ath11k 栈。

真正的同栈对照（同一块 010、同一份 Q6 `WLAN.HK.2.7.0.1`、同一份 3000Q BDF）：

- ByteArray0 `cmcc_rax3000q` 固件：`qmi caldata downloaded: type: 2` ×2，`iw dev` txpower **25 / 24 dBm**
- 我们 `cucc_vs010` 固件：`qmi failed to load CAL data file:caldata.bin` / `caldata_1.bin` ×2

用户实机反馈「无线能启动，信号非常差」→ **请重新导 caldata，但只导这两个小文件**：

```sh
find /lib/firmware -type f -iname '*caldata*' -printf '%s %p\n'
dmesg | grep -i caldata
base64 <2.4G 的 caldata 路径>
base64 <5G 的 caldata 路径>
```

从「010 刷 3000Q 固件、有线能启动」那台导（它就有 caldata）。
🔴 仍然**不要导** `board-2.bin` / `bdwlan.*` / `0:ART` / 全盘：本文上面「从好机器导出 BDF」
的全部步骤在 r29.44 起已作废，BDF 与 ART 仓库里早有且已整份对齐。

放进 `sourcebuild/reference/caldata/`（见该目录 README.md），重编自动注入；
槽空时零影响。刷后 `dmesg | grep -i caldata` 验。

---

## r29.52 最终更正 · caldata **不用导了**

r29.51 本节说「请重新导 caldata，只导两个小文件」—— **作废**。进一步检索发现：

1. 用户仓库里能找到的 caldata 在 **6.12 仓库** `calfix/立即验证/` 的 `cal-ahb-*.wifi.bin`，实测是「PZ-L8 通用版 board-2.bin」偏移 220 的 131072 B **BDF body**，属 6.12 开源 ath11k 命名，**5.4 QSDK 不认、不能用**（该包文档自己写「别互相套」「长期别用」）。
2. 5.4 QSDK 的 caldata 根本**不是固件里的静态文件**：`11-ath11k-caldata` hotplug 从 **每台自己的 `0:ART`** @`0x1000` / @`0x26800` 各切 `0x20000` 现场生成 `caldata.bin` / `caldata_1.bin`。只是官方脚本漏了 `cucc,vs010` 的 case，才让驱动走 `booting with minimal performance` → 信号差。
3. **r29.52 已内置 `12-vs010-caldata`** 补上这个 case，开机自动从本机 ART 生成，属每台专属校准。

🔴 所以本文上面所有「从好机器导出 / base64 贴回 / 放进 caldata 槽」步骤**全部作废**。`sourcebuild/reference/caldata/` 槽保留为兜底实验通道，默认空槽；注入工具已按 sha256 拒绝 6.12 那两个 BDF body 文件，防止误投把重启循环请回来。

