#!/bin/sh
# ═══════════════════════════════════════════════════════════════════
# 清理 Actions 历史「运行条目」：只保留最近 N 次（默认 5），其余已结束的全删。
#
#   sh scripts/prune-runs.sh                # dry-run：只列会删谁，一个都不删
#   sh scripts/prune-runs.sh --apply        # 真删（需 gh auth login 或 GH_TOKEN）
#   KEEP_RUNS=3 sh scripts/prune-runs.sh --apply          # 改保留条数
#   KEEP_LAST_SUCCESS=1 sh scripts/prune-runs.sh --apply  # 额外保住最近 1 次成功 run
#   ACTIONS_CLEANUP_TOKEN=ghp_xxx sh scripts/prune-runs.sh --apply  # PAT 兜底（CI 同款）
#
# ★ 每次编译由 workflow 的 stamp job 自动带 --apply 调用，不用手动跑。
# ★ 绝不删除：当前 run、任何进行中/排队中的 run、最近 KEEP_RUNS 条。
# ★ 删除失败一律忽略（404 / 权限不足都算成功），清理永不阻断编译。
# ⚠ 删 run 会连带删它的日志与 artifact，不可恢复；要旧固件先下载到本地。
# ═══════════════════════════════════════════════════════════════════
set -u
REPO="${GITHUB_REPOSITORY:-gggbin2026/gggbin2026-vs010-rax3000q-6.18}"
CUR="${GITHUB_RUN_ID:-}"
KEEP="${KEEP_RUNS:-5}"
KEEP_SUCCESS="${KEEP_LAST_SUCCESS:-0}"
APPLY=0
if [ "${1:-}" = "--apply" ]; then APPLY=1; fi

if ! command -v gh >/dev/null 2>&1; then echo "[prune] 缺少 gh CLI，跳过（不影响编译）"; exit 0; fi
LIST=$(mktemp); trap 'rm -f "$LIST"' EXIT
TOKEN="${GH_TOKEN:-}"
if [ -n "${ACTIONS_CLEANUP_TOKEN:-}" ]; then TOKEN="$ACTIONS_CLEANUP_TOKEN"; fi
export GH_TOKEN="$TOKEN"
if ! gh api "repos/$REPO/actions/runs?per_page=100" --paginate \
     --jq '.workflow_runs[] | [.databaseId,.run_number,(.conclusion // "")] | @tsv' \
     > "$LIST" 2>/tmp/prune-list.err; then
  echo "[prune] 拉取 run 列表失败：$(tail -1 /tmp/prune-list.err)"; exit 0
fi
sort -t "$(printf '\t')" -k2,2nr "$LIST" -o "$LIST"

# 语义：保住第一个「将因超出 KEEP 而被删」的成功 run（带固件 artifact 的那次）；
# 若最近成功本就在保留区，无需额外动作，这里自然取到更靠后的一条。
EXTRA=
if [ "$KEEP_SUCCESS" = 1 ]; then
  EXTRA=$(tail -n +$((KEEP+1)) "$LIST" | awk -F'\t' '$3=="success"{print $1;exit}' || true)
fi

echo "[prune] 仓库 $REPO · 保留最近 $KEEP 条"
n=0; del=0; shown=0
while IFS="$(printf '\t')" read -r id num concl; do
  if [ -z "$id" ]; then continue; fi
  n=$((n+1))
  if [ "$n" -le "$KEEP" ]; then continue; fi
  if [ "$id" = "$CUR" ]; then continue; fi
  if [ -n "$EXTRA" ] && [ "$id" = "$EXTRA" ]; then continue; fi
  case "$concl" in ''|null) continue ;; esac   # 进行中/排队中不删
  printf '  #%-4s %-12s %-18s → %s\n' "$num" "$id" "$concl" \
    "$(if [ "$APPLY" = 1 ]; then echo 删除; else echo 待删除; fi)"
  del=$((del+1))
  if [ "$APPLY" = 1 ]; then
    if gh api -X DELETE "repos/$REPO/actions/runs/$id" >/dev/null 2>/tmp/prune-del.err; then :
    elif [ "$shown" = 0 ]; then
      echo "[prune] 删除失败（同类错误只报一次）：$(tail -1 /tmp/prune-del.err)"; shown=1
    fi
  fi
done < "$LIST"

if [ "$APPLY" = 1 ]; then
  echo "[prune] 共 $n 条，已清理 $del 条；当前 run / 进行中 / 最近 $KEEP 条原样保留。"
  if [ "$del" = 0 ] && [ "$n" -gt "$KEEP" ]; then
    echo "[prune] ⚠ 0 条被删：token 缺 Actions: write。用 gh auth login（自己账号），"
    echo "[prune]   或 ACTIONS_CLEANUP_TOKEN=<PAT> sh scripts/prune-runs.sh --apply"
  fi
else
  echo "[prune] dry-run：共 $n 条，以上 $del 条会被清理（一个都没删）。确认后加 --apply。"
fi
exit 0
