# cucc_vs010-VS010实机满格档-5.4.164专用

**以你实机信号满格的那份 BDF 为唯一真源，逐字节复制，零构造、零改动。**

来源：本仓 `vs010-custom/reference/boards/vs010/5.4-line/`（5.4 线 VS010 冻结归档），
不是 6.18 仓的 VS010 payload，也不是 RAX3000Q / MR3000D-CI 的板数据。

| 文件 | 总线 | size | sha256 | 容器匹配键 | @493 | 用途 |
|---|---|---|---|---|---|---|
| `IPQ5018/hw1.0/board-2.bin` | IPQ5018 | 131156 B | `d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b` | `bus=ahb,qmi-chip-id=0,qmi-board-id=36` | 5 | 2.4G 射频，**实机日志 ① 正在加载的就是这份**，信号满格 |
| `QCN6122/hw1.0/board-2.bin` | QCN6122 | 131156 B | `b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090` | `bus=ahb,qmi-chip-id=0,qmi-board-id=96` | 3 | 5G 射频，**同档配对的 QCN6122 专属文件**（board-id=96），不是从 IPQ5018 复制过来的 |

🔴 两份 `@493` 都是 5.4 Q6 的 `phyrf_bdf.c` 合法值（5/3），不会触发 `:6245` 断言。
🔴 每份旁边的 `board-2.bin.meta` 写死机型 / 档位名 / 总线 / size / sha / 匹配键 / payload 来源 / `@493`——
   `board-2.bin` 是驱动固定文件名不能改，靠**目录名 + meta** 区分机型与档位。

## 为什么这份比之前那两份更该用

| 对比 | 本专用档（131156 B） | R150 里的 `...VS010专属-5.4.164移植档`（131133 B） |
|---|---|---|
| 真源 | 实机在用的 5.4 冻结档 | 6.18 仓 VS010 payload 移植实验 |
| 容器 | `magic + 28B QCA 头 + name_len + name + mmm + u32 + payload_len + payload` | 简版 `magic + u32 name_len + name + u32 payload_len + payload`，**少 23 字节头** |
| 实机验证 | ✅ 是（2.4G 满格、两个 phy 注册、两次 `qmi caldata downloaded: type: 2`） | ❌ 否 |
| 结论 | **默认可用** | 仅留作格式对照，不建议刷 |

日志 ① 的 `size=131156 / sha=d5e813cd… / variant=（空）` 与本目录 IPQ5018 那份**逐项吻合**；
日志 ① 标红的 `🔴 缺 /lib/firmware/ath11k/QCN6122/hw1.0/board-2.bin`，本目录 QCN6122 那份正是同档配对、
匹配键 `qmi-board-id=96` 与日志 `board_id 0x60` 对得上的原生文件——比「把 IPQ5018 复制过去」更对。

## 用法

```sh
python3 check-verified-bdf.py          # 刷前离线校验，RESULT: PASS
sha256sum -c CHECKSUMS.sha256
```

- **只读归档**：`install.sh` 会把它放到 `<仓库根>/vs010-custom/reference/boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用/`。
- **可选启用**：`sh compile/inject-verified-bdf.sh <仓库根>` 把两份放进注入层
  `<S>/files/lib/firmware/ath11k/{IPQ5018,QCN6122}/hw1.0/board-2.bin`，让编译出的固件开机就有 QCN6122 BDF，
  日志 ① 的红字消失。🔴 注入层新增 2 项，若 workflow 严格按 63 项 manifest 拷贝，
  需把生成的 `files.manifest.r151` 核对/合并进去；FROZEN54 冻结项逐字节锁定，本档用的就是本仓冻结档，不从上游 cp。

🔴 如实边界：
- 实机日志只证明 **IPQ5018 那份**在加载且 2.4G 满格；QCN6122 那份是**同档归档里的配对资产**，
  「补进去后 5G 是否命中 board-id=96」仍需实机验收（日志 ⑤ 已证明缺它时 5G 靠 `caldata_1.bin`/ART 也能起）。
- BDF 补不了 ART：逐机校准仍从本机 `0:ART` 取。
- 起不来立刻 `board_bdf=stable` 重编 + `sysupgrade -c`；这不是可刷的 `.ubi`。
