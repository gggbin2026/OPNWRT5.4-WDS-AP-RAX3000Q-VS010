# BDF 与无线修复 · R46（VS010 + RAX3000Q 两台都要起）

> 资料来自用户新仓库 `gggbin2026-vs010-rax3000q-6.12-25.12` 的
> `VS010_RAX3000Q_612_BDF文件包/VS010_RAX3000Q_6.12_BDF/`，以及老仓库
> `gggbin2026/WDS-AP-5.4-VS010-RAX3000Q` 的 `reference/`、`sourcebuild/`。

## 🔴 先作废 R45 内部草案（重要，别再用）

R45 曾把 5.4 QSDK 的 `bdwlan.b10` / `qcn6122_bdwlan.b60`（131072 B 单 BDF）
转封装成 `board-2.bin` + `board.bin` 塞进 6.12。**这是错的、有破坏性的**：

> 用户新仓库《安装说明.md》原文：
> 「**别把 5.4 QSDK 那份 BDF 拿来用**。`bdwlan.b10` / `qcn6122_bdwlan.b60` /
> ART 裸切片是 WLAN.HK **2.5 布局**，配 **2.7 固件**会触发
> `phyrf_bdf.c:6245 Assertion axis_value == ANTENNACHAIN_AXIS_Z` →
> **Q6 crash → kernel BUG → 3 秒循环重启**。」

实机 6.12 日志里 Q6 固件是 `WLAN.HK.2.7.0.1-01744-QCAHKSWPL_SILICONZ-1`，
正是 2.7。所以 R46 **删掉全部 `board.bin` 和自制容器**，改用用户提供的 2.7 布局文件。

## 根因（与新仓库《安装说明.md》一致）

实机 `find /lib/firmware/ath11k -maxdepth 3 -type f` 只有 `Notice.txt` +
`m3_fw.*` / `q6_fw.*`；`strings board-2.bin` 报 **No such file**。
`dmesg` 三跳全落空后 `-12`：

```
failed to fetch board data for bus=ahb,qmi-chip-id=0,qmi-board-id=255,variant=CMCC-PZ-L8
failed to fetch board data for bus=ahb,qmi-chip-id=0,qmi-board-id=255
failed to fetch board.bin from IPQ5018/hw1.0
qmi failed to fetch board file: -12
```

- `ath11k-firmware-ipq5018-qcn6122` 只装 q6/m3，**不含 board-2.bin**
- `board-2.bin` 由 `ipq-wifi-*` 提供，而官方 `ipq-wifi/Makefile` 的
  `ALLWIFIBOARDS` 里 `cmcc_pz-l8` / `cmcc_rax3000q` / `cucc_vs010` **全 0 命中**
- 本仓 `DEVICE_PACKAGES` 为避免引用不存在的包，把 ipq-wifi 整个去掉 → 镜像天生缺 BDF
- `-12` 与 256M 内存 / OOM / Q6 crash 无关，纯粹是三条查找全落空

## R46 方案：通用版两份，两台通吃

来源：`openwrt/firmware_qca-wireless` PR #106，commit `f7ad5fee…`，
从 **CMCC PZ-L8 官方固件 501.11** 提取的 `board-cmcc_pz-l8.ipq5018/.qcn6122`，
官方 `ath11k-bdencoder` 重建。同芯片（IPQ5018 + QCN6122 + QCA8337）参考板数据，
**2.7 布局、body 16-bit XOR = 0xffff、bdencoder -i 解码通过**，与实机 Q6 固件配套。

| 文件 | 字节 | SHA256 |
|---|---|---|
| `通用版/IPQ5018.board-2.bin` | 131292 | `de2eae3dc3c14a2813d080931074aa03e24651d09dcef7acf00f57de62288db7` |
| `通用版/QCN6122.board-2.bin` | 131292 | `e12d699aa280f6181cda76012f04affc83b24c3ecd9b8d7338c5700dd97a9393` |

容器内挂 **3 个 name**（本地真解析验证）：

```
bus=ahb,qmi-chip-id=0,qmi-board-id=255,variant=CMCC-PZ-L8      ← VS010 DTS 第一跳命中
bus=ahb,qmi-chip-id=0,qmi-board-id=255,variant=CMCC-RAX3000Q   ← RAX3000Q DTS 第一跳命中
bus=ahb,qmi-chip-id=0,qmi-board-id=255                         ← 无 variant 兜底
```

**两台都修**：VS010 的 6.12 DTS 写 `variant = "CMCC-PZ-L8"`，RAX3000Q 写
`"CMCC-RAX3000Q"`；「原版PZ-L8」只有第一个 name，**RAX3000Q 用它会落空**，
所以必须用通用版。落点：

```
files/lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin
files/lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin
```

`files.manifest` 收录 → 构建时进 `openwrt/files/` → 固件 `/lib/firmware/`。
**不改 `.config` / 内核 / DTS / workflow 编译步骤 / 新建 ipq-wifi 包**。
校验：`python3 scripts/check-bdf.py`（哈希 + 魔数 + 内外层 IE + 3 name + 131072 B data）。

### 绝不放 board.bin

驱动 `core.c:1418` 的 API1 单文件兜底会读 `board.bin`。若放 5.4 的 2.5 布局
单 BDF 进去，第一跳命中后直接送进 Q6 → 断言崩溃 → 3 秒循环重启。
**R46 明确禁止 `board.bin` 存在**，`check-bdf.py` 会拦。

## 那份「VS010 刷 RAX3000Q 固件无线无法启动」日志怎么读

新仓库 `VS010刷RAX3000Q固件5.4.164后的相关无线无法启动的日志-6.12内核.txt`
（5491 B）实际是 **5.4.164 ImmortalWrt、无线成功起来**的参考样本：

```
ath11k c000000.wifi: board_id 0x24 / wifi1: board_id 0x60
qmi caldata downloaded: type: 2
iw dev → phy#0 (2.4G ch1) + phy#1 (5G ch40 HE80) 都是 AP、txpower 24/25 dBm
```

- 5.4 走的是 **QMI 下发 ART caldata**（`0:ART` 切片），不是 `board-2.bin` 容器；
  `board_id 0x24/0x60` 是有效值，6.12 那台是 `0xff`（NVMEM 没读到后的通配）。
- `qdss_trace_config.bin failed -12` 是 QDSS trace 可选配置，**无害**，
  后面 `bss color param set on vdev 0` 说明 vdev 已创建。
- 这份日志说明「ART 本机校准」在 5.4 可用，但**不能直接搬到 6.12**
  （ART 裸切片同属 2.5 布局）。用户新仓库给的
  `caldata/11-ath11k-caldata-片段.txt` 是**可选**的，只有 BDF 起来后
  MAC 每次变 / 功率不对才用；`ART_CALIBRATION=0` 默认不装。

## 现场热修（不重编，串口验证）

`VS010-6.12-R46-现场热修.zip` 里的脚本把两个 `board-2.bin` 传到
`/lib/firmware/ath11k/{IPQ5018,QCN6122}/hw1.0/`，`sync; reboot`。
验收：

```sh
dmesg | grep -iE 'ath11k|board|bdf' | tail -30   # 不再有 failed to fetch board data / -12
iw dev                                          # phy0 + phy1
wifi status
```

## 如实边界

- PZ-L8 是**同芯片参考板数据**，不是 VS010/RAX3000Q 逐台本机校准。
  能解决「无线起不来」，功率/天线细节仍是参考值；要本机校准走可选 caldata 片段。
- `ART_CALIBRATION=0` / `Caldata not present` / `Failed to find NVMEM device`
  ⇒ 校准数据未装配，**能 probe ≠ 满速**。
- VS010 / RAX3000Q 的 6.12 线尚无公开实机验证记录；**未实机复验**。
- `sysupgrade` 会丢 overlay 上的临时 BDF；固化必须重编（本包已固化）。
- 别 `apk upgrade`（官方 cheat sheet 警告会变砖）。
