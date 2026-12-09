#!/bin/sh
# R78.11 · 本机一键清理：Actions 运行条目 + 日志页变干净，全程不需要 Settings → General
#
# 用法（GitHub Desktop → Repository → Open in Terminal，Git Bash）：
#   sh scripts/cleanup-all.sh             # 只清新仓库：保留最近 5 条，其余全删
#   sh scripts/cleanup-all.sh --old      # 连老仓库那 5 条一起清（🔴 #35 固件会一起删）
#   sh scripts/cleanup-all.sh --dry      # 只列会删谁，一个都不删
#
# 为什么不用找 Settings → Actions → General → Workflow permissions：
#   本机 gh 用你自己的账号，权限一定够；CI 里的 GITHUB_TOKEN 要开那个开关才能删 run。
#   页面若显示 Sign in / Sign up 或 "You can't perform that action at this time"，
#   说明浏览器已登出，先刷新重新登录；命令行不受影响。

set -u
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1

command -v gh >/dev/null 2>&1 || {
  echo "❌ 没装 GitHub CLI。Windows: winget install --id GitHub.cli ；macOS: brew install gh"; exit 1; }
gh auth status >/dev/null 2>&1 || {
  echo "❌ 没登录。先跑：gh auth login （浏览器授权，用你自己的账号）"; exit 1; }

MODE="${1:-}"
case "$MODE" in
  --dry) APPLY="" ;;
  --old) APPLY="--apply"; OLD=1 ;;
  "")    APPLY="--apply"; OLD=0 ;;
  *)     echo "用法: sh scripts/cleanup-all.sh [--dry|--old]"; exit 2 ;;
esac

NEW=gggbin2026/gggbin2026-vs010-rax3000q-6.18
OLDR=gggbin2026/WDS-AP-5.4-VS010-RAX3000Q

echo "=== ① 新仓库：保留最近 5 条（成功/失败一视同仁）==="
echo "    最近 5 条里若含 #30（R78.8 首次完整成功），它的 4 个固件 artifact 安全。"
echo "    #20 / #14 / #13 / #11 / #10 这些老成功 run 的固件会被一起删，要留先下载。"
GITHUB_REPOSITORY="$NEW" KEEP_RUNS=5 sh scripts/prune-runs.sh $APPLY

if [ "${OLD:-0}" = 1 ]; then
  echo
  echo "=== ② 老仓库：清掉跨 workflow 残留的 5 条（KEEP_RUNS=0）==="
  echo "    🔴 #35 是 12-03 成功 1h3m45s 的最新 5.4 固件，删 run 会连带删固件。"
  echo "    要保住它加 KEEP_LAST_SUCCESS=1；本脚本默认先提醒，不擅自替你决定。"
  GITHUB_REPOSITORY="$OLDR" KEEP_RUNS=0 KEEP_LAST_SUCCESS=1 \
    sh scripts/prune-runs.sh $APPLY
  echo "    （若确实要连 #35 一起清：GITHUB_REPOSITORY=$OLDR KEEP_RUNS=0 sh scripts/prune-runs.sh --apply）"
fi

echo
echo "=== 完成 ==="
echo "  刷新 Actions 页面（先确认右上角是头像，不是 Sign in）。"
echo "  历史失败 run 的日志页是旧快照，新代码改不了它 —— 删掉才是唯一让它消失的办法。"
echo "  新 run 的 Build step 从 R78.11 起只有心跳，不再整屏 truncated。"
echo "  Release 里的「固件构建日志.txt」是 最多 6 个 job 合并成 1 份，只有成功的 run 才有。"
