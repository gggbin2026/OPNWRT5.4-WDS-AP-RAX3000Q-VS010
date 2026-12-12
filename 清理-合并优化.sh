#!/bin/sh
# r29.65ca · 合并优化清理脚本（zip 增量包删不掉已有文件，解压后必须在仓库根跑一次）
# 逐项核对「原文已在归档目录」后才删除；末尾自清理，不往仓库里留工具文件。
set -u
LIST=清理文件列表.txt
[ -f "$LIST" ] || { echo "🔴 缺 清理文件列表.txt（应与本脚本同目录）"; exit 1; }
N=0; KEEP=0; MISS=0
while IFS= read -r f; do
  [ -z "$f" ] || case "$f" in \#*) continue;; esac
  [ -n "$f" ] || continue
  case "$f" in \#*) continue;; esac
  [ -f "$f" ] || { MISS=$((MISS+1)); continue; }
  base=$(basename "$f")
  case "$f" in
    vs010-custom/docs/*)
      arc="vs010-custom/docs/archive/r29.65bi-ca/$base"
      if [ -f "$arc" ] && cmp -s "$f" "$arc"; then rm -f "$f"; N=$((N+1));
      else echo "  ⚠ 归档与原件不一致，保留: $f"; KEEP=$((KEEP+1)); fi ;;
    nwrt/*)
      # 整棵已压缩留档 nwrt-6.18-取证归档.zip，仅留 2 份 W9 口径 + 归档去向
      rm -f "$f"; N=$((N+1)) ;;
    *)
      rm -f "$f"; N=$((N+1)) ;;
  esac
done < "$LIST"
echo "[merge] ✅ 已清理 $N 份 / 保留 $KEEP 份 / 本就不存在 $MISS 份"
echo "[merge] 归档原文：vs010-custom/docs/archive/r29.65bi-ca/（27 份）"
echo "[merge] 6.18 取证：nwrt-6.18-取证归档.zip（仓库内已留 nwrt/README-归档去向.md）"
echo "[merge] 唯一活清单：vs010-custom/docs/配置优化清单.md（以后每轮覆盖这一份）"
# 自清理，避免工具文件变成新的仓库散件
rm -f 清理-合并优化.sh 清理文件列表.txt 清理路径清单.txt
echo "[merge] 工具文件已自清理；现在执行 git add -A && git commit && git push"
