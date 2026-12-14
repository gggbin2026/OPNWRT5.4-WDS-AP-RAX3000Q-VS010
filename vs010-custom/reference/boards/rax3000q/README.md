# CMCC RAX3000Q / QY · 板级资产

## 5.4-line（真正进固件）
| 文件 | 大小 | sha256 | 说明 |
|---|---|---|---|
| `ipq5000-rax3000q.dts` | 10465 | `11e8b4d8…` | **直系上游 R1 @ ec46e0e 原档**，与编译树逐字节 0 差异 |
| `image-Makefile` | 12638 | `64c366df…` | 5.4 `target/linux/ipq50xx/image/Makefile` |
| `board-cmcc_rax3000q.ipq5018` | 131156 | `d5e813cd…` | 2.4G BDF（与 VS010 共用） |
| `board-cmcc_rax3000q.qcn6122` | 131156 | `b6cbcddc…` | 5G BDF（与 VS010 共用） |

## official-6.x（新备份，两份 DTS 来源不同）
| 文件 | 大小 | sha256 | 来源 |
|---|---|---|---|
| `ipq5018-rax3000q.openwrt.dts` | 6208 | `2bc93b68…` | `openwrt/openwrt @ 60c7bca6` |
| `ipq5018-rax3000q.magic-nss.dts` | 6513 | `3605504f…` | `H3C-Magic-NSS @ h3c-magic 1ccf836b` |
| `board-cmcc_rax3000q.ipq5018` | 131244 | `c092b58f…` | **`variant=CMCC-RAX3000Q` 专属 BDF** |
| `board-cmcc_rax3000q.qcn6122` | 131244 | `c6bb2e41…` | 同上 |

两份 6.x DTS 大小不同（6208 / 6513），是**两条独立维护的线**，都留着备查，别混。

## 边界
🔴 6.x 资产只作长期备查 / 移植参考，不进 5.4 编译链；ART 逐机校准仍从本机 `0:art` 取。
