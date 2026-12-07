# VS010 caldata 注入槽（r29.51 · 默认空槽 = 零影响）

> ## 🔴 r29.52 重要更正：这个槽现在**不需要放文件**了
>
> 用户仓库里检索到的 caldata 在 **6.12 仓库** `gggbin2026-vs010-rax3000q-6.12-25.12`
> 的 `VS010_RAX3000Q_612_BDF文件包/calfix/立即验证/files/.../cal-ahb-*.wifi.bin`
> （各 131072 B）。逐字节核验：它们**就是「通用版 PZ-L8 board-2.bin」偏移 220 处的
> BDF body**，是 6.12 开源 ath11k 的 caldata 占位数据，**不是 5.4 QSDK 的 caldata**。
> 该包自己的《诊断与修复.md》明确写：「5.4.164 那套 QSDK 走的是另一套 BDF/ART 加载链，
> 别把这两轮的结论互相套」「这是参考板数据，MAC/功率不是你这块板的，长期别用」。
>
> 🔴 **不要把这两个 `cal-ahb-*.wifi.bin` 改名放进本槽**：5.4 QSDK 驱动请求的是
> `caldata.bin` / `caldata_1.bin`，把一整份 BDF body 灌进 `bdf_addr+128K` 可能重新触发
> `phyrf_bdf.c:6245` 崩溃 → 重启循环。r29.52 起注入工具按 sha256 直接拒绝这两份。
>
> **真正的修复已内置**：`files/etc/hotplug.d/firmware/12-vs010-caldata` 开机时从
> **每台机器自己的 `0:ART`** @`0x1000` / @`0x26800` 各切 `0x20000`，生成
> `ath11k/IPQ5018/hw1.0/caldata.bin` 与 `ath11k/qcn6122/hw1.0/caldata_1.bin`。
> 本机专属校准，不需要导任何外部文件。本槽保留仅为「万一 ART 不可读」的兜底实验通道。
>
> 🔴 r29.53 / r29.54 通用禁令（历史样本 `calfix/hotplug/12-vs010-rax3000q-caldata`
> 属已弃用分支，仅作取证）：凡给 `cucc,vs010` 写了 `ath11k_patch_mac` /
> `ath11k_remove_regdomain` / `ath11k_set_macflag` 的 caldata hotplug，
> 6.18 主线最新 commit `1ccf836` 实证 `0x0e-0x13` 属 RF tables，会触发 Q6
> `phyrf_reset.c:1191` 断言 → 重启循环。**一律改成 raw extract only，别搬进 5.4**。
> 用户已弃用 6.12 线、换成 6.18 参考源；本仓库只修 5.4。


## 为什么需要

r29.44 把编译用 BDF 整份对齐到 `board-cmcc_rax3000q.*`（同栈实机验证档），
无线终于能起、不再 panic。但**这是 RAX3000Q 板子的功率表 / 板级校准**，不是 VS010
本机 ART —— r29.44 交付时已如实写过这个代价。用户实机反馈「无线能启动，信号非常差」。

🔴 更关键的同栈 A/B 变量（r29.51 新发现，纠正之前一处误判）：

| 固件 | 同板 010 · 同 Q6 `WLAN.HK.2.7.0.1` · 同 3000Q BDF | caldata |
|---|---|---|
| ByteArray0 `cmcc_rax3000q` | `iw dev` 双 radio up · **txpower 25 / 24 dBm** | `qmi caldata downloaded: type: 2` ×2 |
| 我们 `cucc_vs010` | 双 radio up，但信号差 | `qmi failed to load CAL data file:caldata.bin` / `caldata_1.bin` ×2 |

之前把**闭源 OEM 好固件**的 `cnss[2]: WARN: Caldata not present. Skipping caldata download`
当成「ath11k 栈也不需要 caldata」，那是另一个栈（cnss / qca-wifi），不能作证。
**同栈对照里唯一变量就是这两个 caldata 文件**，Q6 拿不到本机校准 → 默认/零校准 → 发射功率被压低。

## 放什么 / 怎么命名

从「010 刷 3000Q 固件、有线能启动」那台（很可能就是 ByteArray0 固件）进系统：

```sh
find /lib/firmware -type f -iname '*caldata*' -printf '%s %p\n'
dmesg | grep -i caldata
```

把找到的两个小文件（通常几 KB ~ 几十 KB）按下面名字放进**本目录**：

```
sourcebuild/reference/caldata/IPQ5018-caldata.bin      ← 2.4G（日志里的 caldata.bin）
sourcebuild/reference/caldata/qcn6122-caldata_1.bin   ← 5G （日志里的 caldata_1.bin）
```

🔴 **不要放** `board-2.bin` / `bdwlan.*` / ART / 全盘 —— BDF 与 ART 仓库里早有，
r29.44 起已经整份对齐，再导一次不会变。只要 caldata。

如果 `find` 显示的实际路径不是下面 4 个候选，把**每一行完整路径**写进本目录的
`paths.txt`（一行一个），注入工具会优先按它写入，不再猜。

## 注入工具会写到哪

`sourcebuild/tools/inject-vs010-caldata.py` 由 workflow 的
`Optional - Inject VS010 caldata` step 调用（在 `Assemble files` 之后、`make` 之前），
写进 `openwrt/files/`：

```
lib/firmware/ath11k/IPQ5018/hw1.0/caldata.bin      （ath11k 标准路径）
lib/firmware/ath11k/qcn6122/hw1.0/caldata_1.bin
lib/firmware/IPQ5018/caldata.bin                   （QSDK 扁平路径，闭源日志用这个）
lib/firmware/qcn6122/caldata_1.bin
```

4 个候选全写，确保无论这版 ath11k 用哪套命名都能命中；`paths.txt` 存在时以它为准。
槽为空 → 打印 NOTE、`exit 0`、**一个字节都不写**，编译产物与 r29.50 逐字节相同。

## 边界（如实）

- caldata 是否真因**尚未实机验证**。请先跑「零成本诊断」：`iw dev` 看 txpower
  是否明显低于 25 / 24 dBm；若本来就是 25/24，那信号差更可能来自 HT160 / 信道 /
  功率表跨机型，别只盯着 caldata。
- 注入后若 `dmesg` 出现 `caldata ... invalid` / Q6 fatal，**删掉本目录两个 .bin 重编**
  即逐字节回到 r29.50，无需改任何代码。
- 本轮**默认产物零改动**：BDF / `.config` / DTS / board.d / make / 时间 / 网页 / 常驻
  全不动。只有你主动把文件放进这个槽，编译链才多 2 个小文件。
