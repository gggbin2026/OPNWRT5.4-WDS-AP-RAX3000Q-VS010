# FlyFish-go/H3C-Magic-NSS @ 1ccf836（6.18 主线）只读取证

取法：`git fetch --depth 1 --filter=blob:none origin 1ccf836b4a6...`（h3c-magic 分支）。
只作原理对照，**任何文件都不注入 5.4 QSDK 编译链**。

| 文件 | 对 5.4 的可用原理 |
|---|---|
| `nss-wifi-netifd.hotplug` | ath11k 在 netifd 读完 `/etc/config/wireless` 之后才注册 phy → 全新配置下 netifd 不认识 radio，默认开启的 Wi-Fi 起不来。修法：phy 出现 → 清 `/tmp/luci-indexcache.*` → **`ubus call network reload`**（只让 netifd 重读，不碰驱动）→ 后台等 netifd 空闲后对仍 down 的 radio 做一次 `network.wireless retry`。r29.58 搬的就是这条。 |
| `11-ath11k-caldata-ipq50xx` | `cmcc,rax3000q` 已改 **raw extract**（注释实证：`ath11k_patch_mac` 改写的 0x0e-0x13 属 RF tables，Q6 在 `phyrf_reset.c` 断言 → `wmi unified ready -110` 双 radio 挂）；`cucc,vs010` case **仍带 MAC patch**（6.18 用 VS010 原厂 BDF，栈不同，不跟它一致）。6.18 请求的 FIRMWARE 是 `ath11k/IPQ5018/hw1.0/cal-ahb-c000000.wifi.bin`；**5.4 QSDK QMI 请求的是裸名 `caldata.bin` / `caldata_1.bin`** —— r29.58 修的就是 r29.52 只匹配带路径名的漏网。 |
| `ipq5018-cucc-vs010.dts` | 6.18 主线 DTS（stmmac + DSA），**不可照搬**到 5.4 闭源 qca-ssdk 栈。 |
| `README.ipq50xx.md` | NSS 拓扑 / 256MB 调整说明，原理参考。 |

## 🔴 BDF 实证（本轮新增，别踩）

6.18 仓库 `package/firmware/ipq-wifi/files/` 里 **VS010 与 3000Q 各有一套 BDF**：

| | body sha256 前 16 | `@493` | 与另一套差异 |
|---|---|---|---|
| 6.18 `board-cucc_vs010.ipq5018` | `d7b80fd8a5f0776a` | `0x06` | 660 B |
| 6.18 `board-cmcc_rax3000q.ipq5018` | `3535a9dc59285255` | `0x05` | — |
| 6.18 `board-cucc_vs010.qcn6122` | `36fd4be0c0313900` | `0x06` | 2220 B |
| 6.18 `board-cmcc_rax3000q.qcn6122` | `6d6ca70630436b02` | `0x03` | — |
| **咱 5.4 `board-cucc_vs010.*`（r29.44 起）** | **= 3000Q 那套** | `0x05/0x03` | — |

即：**咱用的确实是 3000Q BDF**（r29.44 为治 Q6 `phyrf_bdf.c:6245` 崩溃换的）。
6.18 能用 VS010 原厂 BDF（`@493=0x06`）是因为它的 WLAN FW / ath11k 栈与 5.4 QSDK 闭源 Q6
不同。**不能把 6.18 的 VS010 BDF 搬回 5.4**，否则大概率请回重启循环。**结论：不搬**。r29.58 保持 BDF 不动。
