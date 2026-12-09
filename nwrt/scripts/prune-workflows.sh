#!/bin/sh
# R81 · Actions 左侧只保留 1 个 workflow（默认 dry-run，一个都不删）
#
# 删的 3 个都是 fork 自带的上游 workflow，与我们的编译无关：
#   build-h3c.yml       上游编 15 机型的入口（workflow_dispatch）
#   github-release.yml  只在 push v* tag 时建 draft release（我们 Release 由 build.yml 自己建）
#   nss-tools.yml       上游 NSS 工具（workflow_dispatch）
# ⚠ 注意：nss-tools.yml 是 workflow 文件，和包名 nss-tools-dwmac 毫无关系；
#   删它【不影响】6.18 上 ath11k 的加载触发者，别顺手去改 .config 或脚本。
#
# 保留：.github/workflows/build.yml（我们唯一的编译入口，workflow_dispatch）
#       .github/ci/ipq50xx/*.config（.config 拼接输入，绝对不能删）
#       nwrt/.github/workflows/build.yml（ci-gate 第⑯ 的快照副本）
set -eu
cd "$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)" || exit 1
KEEP=".github/workflows/build.yml"
SNAP="nwrt/.github/workflows/build.yml"
CFG=".github/ci/ipq50xx/h3c.config"
for p in "$KEEP" "$SNAP" "$CFG" targets_dummy; do :; done
[ -f "$KEEP" ] || { echo "❌ $KEEP 不存在，拒绝执行（别把唯一编译入口弄没了）"; exit 1; }
[ -f "$SNAP" ] || { echo "❌ $SNAP 不存在，拒绝执行（ci-gate ⑯ 会挂）"; exit 1; }
[ -f "$CFG" ]  || { echo "❌ $CFG 不存在，拒绝执行（.config 拼不出来）"; exit 1; }
DEL=".github/workflows/build-h3c.yml .github/workflows/github-release.yml .github/workflows/nss-tools.yml"
echo "== R81 · 待删（3 个上游 workflow） =="
for p in $DEL; do [ -e "$p" ] && echo "  $p" || echo "  （已不在）$p"; done
echo "== 保留（1 个） =="; echo "  $KEEP"
case "${1:-}" in
  --apply)
    for p in $DEL; do [ -e "$p" ] && { rm -f -- "$p"; echo "已删 $p"; }; done
    echo "[done] Actions 左侧现在只该有 1 个 workflow；回 GitHub Desktop 提交即可" ;;
  *) echo "[dry-run] 未删除任何文件。确认后：sh nwrt/scripts/prune-workflows.sh --apply" ;;
esac
