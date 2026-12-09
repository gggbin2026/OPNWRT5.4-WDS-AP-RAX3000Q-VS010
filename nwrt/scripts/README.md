# 新仓脚本入口（`nwrt/scripts/`）

> R79 迁仓后，**日常只用这三个**；其余是老仓历史断言/辅助脚本，保留供审计，
> 路径假设是「老仓根」，在新仓直接跑可能报找不到文件，不参与任何门禁。

| 命令 | 作用 |
|---|---|
| `sh nwrt/scripts/ci-gate.sh` | **编译前必跑**，17 项硬门禁（约 4s）：YAML / 17 run 块 `bash -n` / 21000 红线 / 4 组合注入真跑 / 39 项镜像回读 / NSS 红线 / 零常驻 / 配置注入链路 70 checks / workflow 双份一致 / 命名空间隔离 |
| `sh nwrt/scripts/sync-upstream.sh --init\|--check\|--merge` | 跟进 FlyFish 上游内核/驱动修复 |
| `sh nwrt/scripts/prune-runs.sh --apply` | 本机清 Actions 历史运行条目（CI 内 stamp job 也会自动清，但需 `actions: write` 权限） |

**编译期由 workflow 直接调用的**：
`ci/inject-rootfs.sh`（rootfs 注入 + 门禁）、`make-build-meta.py`、`make-download-page.py`。

**回归脚本**（ci-gate 内部会跑，也可单独跑）：
`verify-inject-once.py`（49 checks，防多个 br-lan / 漏注入）、
`verify-bootchain.py`（70 checks，首启/升级/污染名/phy 晚到/客户端）、
`verify-r788.py`（三级镜像回读）、`verify-r789.py`（运行条目清理）、
`check-workflow-{vars,expr-len,paths}.py`。

**归档**：`../archive/legacy/verify.sh` 是老仓 1307 行全量文档审计，引用了已合并精简的
日志文件名，在新仓跑会出误导性 FAIL，**不要用它当门禁**。
