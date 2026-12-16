# 直系上游 mac80211 取证（长期留档，只读）

- 来源：`FlyFish-go/H3C-RT3000-Product-R1` @ `ec46e0e179bc1f8577c77cf311365f46aabe810f`
- 文件：`package/kernel/mac80211/Makefile`（20872 B，2026-12-06 经 GitHub API 取原文）
- 用途：`tools/pin-backports-offline.py` 的 4 个锚点以本文件为准，长期可复核

## ipq50xx 分支关键行

```
L14  PKG_VERSION:=20210222-$(LINUX_VERSION)
L15  PKG_SOURCE_PROTO:=generate-backports
L18  PKG_MIRROR_HASH:=skip          ← 最终包无哈希校验，dl/ 里有就直接用
L26  PKG_SOURCE:=backports-$(PKG_VERSION).tar.xz
     → backports-20210222-5.4-qsdk-11.5.0.5.tar.xz（即仓库 vendor/dl/ 里那份）

L503 BACKPORTS_SOURCE_VERSION:=v5.12.19-1
L508 URL:=https://git.kernel.org/pub/scm/linux/kernel/git/backports/backports.git
L512 MIRROR_HASH:=skip
L514 $(eval $(call Download,backports-source))       ← run #9 的 404 就来自这里

L522 URL:=https://git.codelinaro.org/clo/qsdk/kvalo/ath.git
L526 MIRROR_HASH:=skip
L528 $(eval $(call Download,ath-kernel))            ← 历史 503

L530 $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(BACKPORTS_SOURCE_SOURCE)
L531 $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(ATH_KERNEL_SOURCE)
     ↑ 致命依赖：最终包已在 dl/ 也照样去下两个中间包
```

`MIRROR_HASH:=skip` 是双刃剑：既让仓库固化的最终包能被直接采用，也让两个中间包
有「外部 git 生成」的下载规则。r29.65ak 的做法是 **stage 最终包 + 注释 4 行**，
把这条外网链从根上切断，而不是去赌 git.kernel.org / codelinaro 当次可达。

中间包 `backports-source-v5.12.19-1.tar.xz` 是 git archive 生成物、无固定哈希，
上游源站在 CI 里偶发 404；**不固化一份可能内容不对的替代品**，直接让编译不需要它。
