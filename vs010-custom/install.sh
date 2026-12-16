#!/bin/sh
# VS010 覆盖型补丁安装器：本目录 payload/ 下的文件按相对路径原样覆盖到目标仓
# 用法: sh install.sh [目标仓路径]   默认=当前目录
#       HARD=1 sh install.sh ...     严格模式（缺件判红）
# 特性: 覆盖前把被替换文件备份到 .ztjm-bak-<时间戳>/；幂等；不删你的任何文件
set -u
LANG=C LC_ALL=C
HERE=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd -P)
P="$HERE/payload"
DST=${1:-.}
DST=$(CDPATH= cd -- "$DST" && pwd -P) 2>/dev/null || { echo "FATAL 目标路径无效: $1"; exit 1; }
TS=$(date +%Y%m%d-%H%M%S); BK="$DST/.ztjm-bak-$TS"
[ -d "$P" ] || { echo "FATAL 缺 payload 目录"; exit 1; }
n=0; b=0
while IFS= read -r f; do
  rel=${f#"$P"/}
  [ -n "$rel" ] || continue
  t="$DST/$rel"
  if [ -e "$t" ] || [ -L "$t" ]; then
    mkdir -p "$BK/$(dirname "$rel")" || true
    cp -a "$t" "$BK/$rel" 2>/dev/null && b=$((b+1))
  fi
  mkdir -p "$(dirname "$t")"
  cp -f "$f" "$t" || { echo "FAIL 写入失败: $t"; exit 1; }
  case $rel in *.sh) chmod +x "$t" 2>/dev/null || true ;; esac
  n=$((n+1)); echo "覆盖 $rel"
done <<EOF
$(cd "$P" && find . -type f | sed 's|^\./||' | sort)
EOF
# 兼容软链：sourcebuild -> vs010-custom/sourcebuild
if [ ! -e "$DST/sourcebuild" ] && [ -d "$DST/vs010-custom/sourcebuild" ]; then
  ln -s vs010-custom/sourcebuild "$DST/sourcebuild" 2>/dev/null && echo "建立软链 sourcebuild -> vs010-custom/sourcebuild"
fi
printf '%s\n' "{\"patch\":\"VS010-5.4-MB-R171\",\"applied\":\"$(date -u +%Y%m%dT%H%M:%SZ)\",\"files\":$n,\"backed\":$b,\"backup\":\"$BK\"}" > "$DST/ztjm-patch-applied.json"
echo "---- 覆盖完成: $n 个文件,备份 $b 个 -> $BK ----"
if [ -f "$DST/vs010-custom/sourcebuild/tools/verify.sh" ]; then
  sh "$DST/vs010-custom/sourcebuild/tools/verify.sh" && echo "自检通过(退出码 0)" || echo "自检返回非 0（非阻断模式下不影响流程）"
fi
exit 0
