# VS010-5.4 · 固件包名 / BUILD-ID 规范（r29.65at · 清单 K 组）

**精确内核名 `Linux5.4.164`、`QSDK11.5`、内存档 `256M|512M`、镜像实测大小 `N MiB` 全写进 `.ubi` 文件名**；
`Nwrt-QSDK12.2-` 只是沿用至今的文件名字符串，**不代表内核版本**。

```
Nwrt-QSDK12.2-<机型>-5.4NSS-<AP|WDS>-UBNT-Linux5.4.164-QSDK11.5-<256M|512M>-<批次戳>-<N>MiB-squashfs-nand-<factory|sysupgrade>.ubi
```
示例：
```
Nwrt-QSDK12.2-VS010-5.4NSS-AP-UBNT-Linux5.4.164-QSDK11.5-256M-20261208-101500-32MiB-squashfs-nand-factory.ubi
```

| 段 | 含义 | 区分作用 |
|---|---|---|
| `Linux5.4.164` | 精确内核 | 与 5.4.213 历史留档 / 6.x 线分开 |
| `QSDK11.5` | QSDK 11.5.0.5 | 与 QSDK 12.2 / 6.x 栈分开 |
| `256M`/`512M` | 板级 DRAM | 3000D-CI 实验档一眼识别 |
| `N MiB` | **镜像实测字节数**四舍五入（最小 1） | 同内核不同配置体积差异一眼可见 |
| 批次戳 | `YYYYMMDD-HHMMSS` 整批唯一 | 同天多次编译不混 |

新段插在 `-UBNT-` 后、`-squashfs-` 前 → publish `PREFIX` 不动、`gen-release-notes.py` 正则 `.+?-squashfs-` 不动，
不触发 r29.62b「改命名必须同步 publish 前缀」的历史坑。刷前仍以 `sha256sums.txt` 为准。
