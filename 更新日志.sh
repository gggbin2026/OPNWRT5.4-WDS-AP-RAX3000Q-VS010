#!/bin/sh
# VS010-5.4 · 唯一日志维护入口（R199）
# 用法: sh 更新日志.sh R200 "标题" "改了什么/根因/实测结论"
# 效果: 幂等更新 修复日志.md 对应条目 + 同步 README 版本 + 重算 CHECKSUMS.sha256
#       ★ 不新建任何 核验报告-Rxxx.md / 清单-Rxxx.md，日志永远只有一份。
set -eu
V="${1:-}"; TITLE="${2:-}"; BODY="${3:-}"
[ -n "$V" ] && [ -n "$TITLE" ] || { echo "用法: sh 更新日志.sh R200 \"标题\" \"内容\""; exit 1; }
case "$V" in R[0-9]*) : ;; *) echo "版本号须为 R数字 (如 R200)"; exit 1;; esac
[ -f 修复日志.md ] || { echo "缺 修复日志.md（请在仓根执行）"; exit 1; }
TMP=$(mktemp); TMP2=$(mktemp); SUM=$(mktemp)
trap 'rm -f "$TMP" "$TMP2" "$SUM"' EXIT

# ① 删除同版本旧条目(从 "### <V>" 到下一个 "### " 或 "---" 之前)
awk -v v="$V" '
  /^### / { if (skip) { skip=0 }; if (index($0, "### " v " ·")==1 || index($0,"### " v " ")==1) { skip=1; next } }
  /^---$/ { if (skip) skip=0 }
  { if (!skip) print }
' 修复日志.md > "$TMP"

# ② 在「二、变更记录」的第一个 ### 之前插入新条目(倒序，最新在最前)
awk -v v="$V" -v title="$TITLE" -v body="$BODY" '
  BEGIN { done=0 }
  { if (!done && /^### /) {
      print "### " v " · " title
      print ""
      print "- " body
      print ""
      done=1
    }
    print
  }
  END { if (!done) { print "### " v " · " title; print ""; print "- " body } }
' "$TMP" > "$TMP2"
mv "$TMP2" 修复日志.md

# ③ 同步版本行（主日志头部 + README 标题）
sed "s/当前版本：R[0-9][0-9]*/当前版本：$V/" 修复日志.md > "$TMP"; mv "$TMP" 修复日志.md
if [ -f README.md ]; then
  sed "s/当前版本 R[0-9][0-9]*/当前版本 $V/" README.md > "$TMP"; mv "$TMP" README.md
fi

# ④ 重算 CHECKSUMS.sha256（受控集合：原有项 + 文档类，不扫全仓大文件）
{
  [ -f CHECKSUMS.sha256 ] && awk '{ $1=""; sub(/^  /,""); print }' CHECKSUMS.sha256
  for p in 修复日志.md 更新日志.sh README.md 0-先看我-怎么上传.txt 缺失文件清单-70项.md \
           VS010-54-需求配置界面基准清单.md 核验报告-R*.md 清单-R*.md 核验日志-R*.md; do
    [ -f "$p" ] && echo "$p"
  done
} | sed 's#^#./#' | sed 's#^\./\./#./#' | sort -u | while IFS= read -r p; do
  [ -f "${p#./}" ] && sha256sum "$p" 2>/dev/null
done > "$SUM"
mv "$SUM" CHECKSUMS.sha256
echo "[更新日志] $V 已写入 修复日志.md（幂等）, README 版本同步, CHECKSUMS $(wc -l < CHECKSUMS.sha256) 项重算完成"
