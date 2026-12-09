# WDS / AP 定制层（`nwrt/`）

> 这是新仓 `gggbin2026/OPENWRT6.18NSS-RAX3000Q-VS010` 里**唯一**属于我们的目录。
> 其余 11,340 个文件是上游 FlyFish-go/H3C-Magic-NSS 的 OpenWrt 源码树，**一个字节都不改**。
> 老仓 `gggbin2026-vs010-rax3000q-6.18` 已归档停用。

## 目录

| 路径 | 内容 |
|---|---|
| `files/` | 公共 rootfs overlay（59 文件）：UBNT 主题 CSS、LuCI 视图/控制器、init.d、usr/sbin、出厂 UCI |
| `files.wds/` `files.ap/` | 用途覆盖层：各自的 `setup.htm` / `user.cfg` / `product` / `profile` |
| `files.vs010/` `files.rax3000q/` | 机型覆盖层：`/etc/config/system` |
| `files.manifest` | 注入清单（59 条，与 `files/` 集合严格一致，禁止追加式写 UCI） |
| `config/` | 6 个编译片段：`common.seed` / `flyfish-6.18-nss.seed` / `wds-ap.fragment` / `gen-config.sh` / `small-assets.manifest` / `plugin-manifest.conf` |
| `scripts/` | 注入门禁、秒级 ci-gate、4 组合回归、下载页生成、上游同步、运行条目清理 |
| `.github/workflows/build.yml` | **workflow 快照副本**（供离线校验脚本读），真身在仓库根 `.github/workflows/build.yml`；`ci-gate` 校验两者 SHA256 一致 |
| `docs/` | 1 份合并日志 + 专题技术文档（配置清单 / BDF / NSS 稳定性 / LED / UBNT 主题 / 刷机 / 上游同步） |
| `baseline.env` `feeds.conf.default` | 基线溯源 + 人工对照 feeds（**不参与编译**，编译用源码树自带 feeds） |
| `board/` `reference/` `demo/` `patches/` `tests/` `最新UBOOT-*/` `VS010_RAX3000Q_612_BDF文件包/` | 历史资料与 U-Boot/BDF 归档，不参与编译 |
| `CHECKSUMS.sha256` | 本目录逐文件哈希（不含自身） |

## 现行口径（R78.14 → R79 未改一行运行时配置）

- **3 机型 × 2 用途 = 6 个分固件包**：VS010/RAX3000Q/MR3000D-CI × WDS/AP，每包 `factory.ubi` + `sysupgrade.bin`
- **WDS**：只开 5.8G `自动信道 / HE160 / 28dBm / CN / WDS-Z`（R109 对齐 5.4 老仓），4addr 网桥，2.4G 双 disabled + `wifi down` **不启动**；主 `.241` / 客 `.242`
- **AP**：双频 `AP-WIFI`，LAN 自动获取（DHCP 客户端），无 DHCP 回落 `172.10.10.241/22`，设备名 `AP-<IP末段>`；**本机 DHCP 服务端恒关**
- **界面**：UBNT 深色主题内嵌 LuCI、**无单独登录页**；常用设置 + 运行状态两页；总/↓/↑ 速率 **MB/s**；改动未保存标红、重启前拦截
- **出厂名兜底**：只修空 / `OpenWrt*` / `ImmortalWrt*` / `IMM*`，用户自定义 SSID/IP/信道/频宽/功率不碰
- **稳定**：NSS 12.2-156 + LOW、零 procd 常驻、THP=never、logd 64KB 环形 + quiet、`vm.*` 收敛、zram、`cfg-rev=4` 唯一标记、`/etc/nwrt/boot-report` 开机自检
- **时区**：`zonename Asia/Shanghai` + `zoneinfo-core/asia` 打勾

## 编译

```sh
sh nwrt/scripts/ci-gate.sh        # ✅ 15/15 PASS 才能 push
git add -A && git commit && git push
# Actions → Build WDS / AP 分固件（本仓定制） → Run workflow
#   device=both / profile=both
```

`workflow_dispatch`，**push 不触发编译**。编译日志看 `[base] PASS`、`[inject] PASS`、
`[squash] PASS：39 项配置全在`，最后 `Upload firmware` 出 4 个固件 + 下载页。

## 跟进上游内核/驱动

见 `docs/上游同步.md`：定制全在 `nwrt/`，`git merge upstream/h3c-magic` 几乎零冲突；
workflow 第二个 checkout 拉的是**本仓自己**，merge 后下次编译自动用新源码树。

> R84：根 `README.md` 已按本仓实际重写；仓库精简见 `scripts/prune-unrelated.sh`；编译前自动比对吸收上游见 `scripts/upstream-preflight.sh`。
