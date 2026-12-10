#!/bin/sh
# R104 · 把 openwrt/dl/ 里已下好的源码包登记进本仓 nwrt/vendor/dl/MANIFEST.sha256
# 用法（本地或成功 run 之后）：
#   cp openwrt/dl/*.tar.* nwrt/vendor/dl/     # 也可只挑反复失败的那几个
#   sh nwrt/scripts/ci/make-vendor-dl-manifest.sh
#   git add nwrt/vendor/dl && git commit -m "R104 vendor dl"
set -eu
WS=${1:-${GITHUB_WORKSPACE:-$(pwd)}}
VEND="$WS/nwrt/vendor/dl"; DL="$WS/openwrt/dl"
mkdir -p "$VEND"
OUT="$VEND/MANIFEST.sha256"
{
  echo '# VS010-6.18-R104 · 本仓离线源码包清单（sha256  文件名）'
  echo '# 生成：sh nwrt/scripts/ci/make-vendor-dl-manifest.sh'
  echo '# 编译期由 nwrt/scripts/ci/stage-vendor-dl.sh 校验后 cp 进 openwrt/dl/'
} > "$OUT"
N=0
for f in "$VEND"/*; do
  [ -f "$f" ] || continue
  case "${f##*/}" in MANIFEST.sha256|README.md|.*) continue ;; esac
  sha256sum "$f" | sed "s|$VEND/||" >> "$OUT"
  N=$((N+1))
done
echo "[vendor/dl] 已登记 $N 个包 -> $OUT"
if [ -d "$DL" ]; then
  echo "提示：当前 openwrt/dl/ 有 $(find "$DL" -maxdepth 1 -type f \( -name '*.tar.*' -o -name '*.tar' -o -name '*.xz' \) | wc -l) 个源码包，"
  echo "      把反复失败的几个 cp 进 $VEND 再跑一次本脚本即可。"
fi
