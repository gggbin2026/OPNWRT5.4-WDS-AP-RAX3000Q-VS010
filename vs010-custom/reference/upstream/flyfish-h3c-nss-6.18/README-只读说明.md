# FlyFish-go/H3C-Magic-NSS 6.18 参考留档（只读）

来源：`https://github.com/FlyFish-go/H3C-Magic-NSS`，分支 `h3c-magic`，
HEAD `1ccf836b4a649ea1170a9b492a5170d3b3cd4561`（2026-11-29），
最新 commit：`qualcommax: ipq50xx: CMCC RAX3000Q: load the caldata unchanged`。

🔴 **本目录是只读参考资料，不参与本仓库编译**：
文件不在 `sourcebuild/files/`、不在 `sourcebuild/files.manifest`、不在
`.github/workflows/` 的任何注入路径。`verify.sh` 有断言防止误注入。

内核 6.18 + OpenWrt main，用**上游 stmmac/DSA + NSS offload**，
与本仓库的 **5.4 QSDK（swconfig + qca-nss-dp + qca-ssdk）是两套栈**。
DTS、hotplug、image.mk、config **一律不得照搬**到 5.4 编译链。
可借鉴的只有「实证结论」，见
`docs/porting/VS010-6.18主线NSS实机对照.md`。

文件清单：

| 文件 | 用途 |
|---|---|
| `README.ipq50xx.md` | NSS offload 在 IPQ5018 的完整移植说明（72 KB） |
| `ipq5018-cucc-vs010.dts` | 6.18 的 VS010 板级 DTS |
| `ipq50xx.mk` | `Device/cucc_vs010` / `Device/cmcc_rax3000q` 定义 |
| `11-ath11k-caldata` | 6.18 的 caldata hotplug（含最新 commit 后的状态） |
| `commit-1ccf836-...patch` | 「caldata 原样加载」实证 diff |
| `common.config` / `h3c.config` / `kmods-extra.config` | CI 配置（NSS/ath11k/256MB 开关） |
