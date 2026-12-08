# VS010 · 5.4 原生 BDF 派生档（r29.65aw）

🔴 **本目录不是新造的 BDF**。二进制全部来自仓库里本来就有、线上 main 一直在的两份 5.4 资产，
本目录只是编译期只读派生，`build-vs010-5.4-bdf.py --check` 可离线逐字节重算。

| 唯一源 | 路径 | 内容 |
|---|---|---|
| A · VS010 5.4 档 | `reference/vs010-oem/board-cucc_vs010.{ipq5018,qcn6122}` | 131156 B = 84 B 5.4 头（`qmi-board-id=36/96`）+ 本机 `0-ART.bin` @`0x1000`/@`0x26800` 的 131072 B |
| B · 当前编译档 | `reference/boards/vs010/5.4-line/board-cucc_vs010.*` | 131156 B，r29.44 起整份对齐 `cmcc_rax3000q`；`@493` 为 5.4 Q6 认的合法值 5 / 3 |

| 派生档 | 组成 | `@493` | 用途 |
|---|---|---|---|
| `vs010-native.*` | = A 整份（零加工） | **6** | 用户记忆里那份「5.4 的 VS010 BDF」；⚠ 历史 r29.32/r29.44 实机判负（`phyrf_bdf.c:6245`），但当时 caldata 层尚未修好 |
| `vs010-hybrid.*` | B 的 84 B 头 + body 前 1024 B（合法结构区）+ A 的 body[1024:]（VS010 功率表段） | **5 / 3** | r29.51 仓库自述的正解：「结构区必须保持 3000Q 的合法值，射频功率表段才是可以动的地方」 |

🔴 **零 6.x**：上一轮用 `official-6.x/` payload 做的 `5.4-line-ported/` 已整体作废删除 ——
仓库 r29.58「6.18 BDF 实证：不搬」写得很清楚，6.x 官方 body 的 `@493=0x06`
正是 `axis_value == ANTENNACHAIN_AXIS_Z` 断言点。

🔴 **DTS 不用改**：`reference/vs010-6.4-baseline/dts/ipq5000-vs010.dts`、
`reference/boards/vs010/5.4-line/ipq5000-vs010.dts`、编译用
`sourcebuild/target/ipq50xx/ipq5000-vs010.dts` 三份的 `qcom,board_id` 都是 `0x24` / `0x60`，
与 5.4 容器头 `qmi-board-id=36/96` 天然匹配。原厂闭源栈 DTB 的 `0x10` 是另一条栈，
`variants/board-cucc_vs010.boardid16.ipq5018` 是给那条栈备的，5.4 ath11k 线用不上。

🔴 **逐机校准不丢**：BDF 里的功率表是板级模板；每台机器自己的校准仍由运行期
`12-vs010-caldata` 从**本机** `0:ART` @`0x1000`/@`0x26800` 原样提取（日志实证
`qmi caldata downloaded: type: 2` ×2），BDF 补不了也替代不了 ART。
