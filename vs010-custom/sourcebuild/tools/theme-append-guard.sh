#!/bin/sh
# R163/R164 · 主题深蓝皮幂等判定：多标记固定串匹配，命中任一即视为已追加。
# 用法: theme-append-guard.sh <cascade.css路径>   命中返0(已追加) / 未命中返1(需追加)
# 🔴 用 grep -F 固定串（标记无正则元字符，比 -E 更快更安全）；参数缺失安全返1。
set -u
C="${1:-}"
[ -n "$C" ] || exit 1
[ -f "$C" ] || exit 1
for m in R152-FULLSCREEN-FLUID R153-NO-WHITE-BLIND R154-NO-WHITE-BLIND \
         R155-SMOOTH-PERF R162-SCAN-FULLSCREEN R163-THEME-BUNDLE; do
  if grep -qF "$m" "$C" 2>/dev/null; then
    exit 0
  fi
done
exit 1
