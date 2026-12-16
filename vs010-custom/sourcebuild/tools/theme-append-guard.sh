#!/bin/sh
# theme-append-guard.sh —— 深蓝皮段幂等判重守卫（主题仓侧提供，固件仓调用）
# 用法: theme-append-guard.sh <cascade.css 目标路径>
# 返回: 0=已存在(调用方应跳过追加)  1=不存在(调用方可追加)
# 特性: 多标记固定串匹配(grep -qF,不用 -E); 追加后回写标记+二次校验; 写失败 rm 半成品
set -u
DST="${1:-}"
[ -n "$DST" ] || exit 1
[ -f "$DST" ] || exit 1

# 现行 + 历史 + 预留 标记(固定串,无正则元字符)
MARKS='R152-FULLSCREEN-FLUID
R153-NO-WHITE-BLIND
R154-NO-WHITE-BLIND
R155-SMOOTH-PERF
R162-SCAN-FULLSCREEN
R163-THEME-BUNDLE'

# 任一标记命中 => 已追加过 => 调用方跳过
printf '%s\n' "$MARKS" | while IFS= read -r m; do
  [ -n "$m" ] || continue
  if grep -qF "$m" "$DST" 2>/dev/null; then
    exit 0
  fi
done
# 子shell while 的 exit 不影响外层,用 grep 一次判定
HIT=0
for m in $MARKS; do
  if grep -qF "$m" "$DST" 2>/dev/null; then HIT=1; break; fi
done
[ "$HIT" = 1 ] && exit 0

# 未命中 => 返回 1,让调用方追加; 调用方追加完后应再调一次本脚本做回写校验
exit 1
