# R104 · 离线 feeds 兜底（vendor/feeds）

> `./scripts/feeds update -a && install -a` 是编译失败的第一大来源：
> 6 个 feed 仓库任一网络抖动 / 上游删包 / 分支改了，就整轮停在编译前。

## 本轮已落地的三层防护（都在 `build.yml`）

1. **feeds.conf.default 不再看上游脸色**：`inject-pinned-upstream.sh` 在 Checkout
   之后把本仓 `nwrt/board/baselines/flyfish-6.18-nss/upstream/feeds.conf.default`
   强制写回编译树（已验证的 6 个 repo/branch 组合），上游改了也覆盖回来。
2. **三次重试 + 精确诊断**：失败时打印 `feeds.conf.default` 全文、`feeds/` 目录、
   缺哪个包，不再只报一句「三次都失败」。
3. **本仓离线快照兜底**：若你把一次成功编译的 `openwrt/feeds/` 打包放进
   `nwrt/vendor/feeds/snapshot/`，三次失败后会自动 `cp -a` 回去再
   `feeds install -a`，成功就继续编译。

## 一次性填充（可选，做了才真离线）

```sh
mkdir -p nwrt/vendor/feeds/snapshot
cp -a openwrt/feeds/. nwrt/vendor/feeds/snapshot/   # 成功编译后执行
git add nwrt/vendor/feeds/snapshot && git commit -m "R104 离线 feeds 快照"
```

⚠️ 完整 feeds 快照通常几十 MB；只想防「某个包被上游删了」，也可以只放
`feeds/packages/utils/zoneinfo`、`feeds/luci/...` 等**必备包目录**，兜底脚本按
目录存在即恢复，缺的仍走外网。

## `feeds.conf.pinned`

本仓已验证的 repo/branch 组合（= 上游快照，供人工比对）。
🔴 **未锁 commit**：6 个 feed 的固定 sha 只能从一次成功编译的
`feeds/<name>/*.tmp/.git` 里取，本仓没有这些 sha，不编造。
要彻底锁死，成功一次后执行：

```sh
for d in openwrt/feeds/*/; do git -C "$d" rev-parse HEAD 2>/dev/null; done
```

把 sha 写进 `feeds.conf.pinned` 的 `^<sha>`，再让 `inject-pinned-upstream.sh`
用它替换 `feeds.conf.default`。这一步留给你确认后再动（基准清单第 11 节）。
