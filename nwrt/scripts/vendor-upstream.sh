#!/bin/sh
# R33：把「拉取好的上游」固化成单文件离线包，上传到本仓 Release 后，
#       Run workflow 填 vendor_url 即可完全不碰上游网络。
#
# 用法:
#   sh scripts/vendor-upstream.sh <openwrt-dir> <输出.tar.zst> [标签]
# 例:
#   sh scripts/vendor-upstream.sh openwrt /tmp/nwrt-vendor-v25.12.6.tar.zst v25.12.6
#   gh release create vendor-v25.12.6 /tmp/nwrt-vendor-v25.12.6.tar.zst \
#      --title "离线编译包 v25.12.6" --notes "源码树+feeds+dl，配合 vendor_url 使用"
#
# 为什么放 Release 而不是仓库目录：源码树 + feeds + dl 通常 1~2GB，
# GitHub 仓库单文件上限 100MB、仓库建议 <1GB；Release asset 单文件可到 2GB，
# 且 checkout 不会把它拖进工作区，才是最合适的「放自己仓库反复用」位置。
set -eu
SRC=${1:-openwrt}
OUT=${2:-/tmp/nwrt-vendor.tar.zst}
TAG=${3:-$(basename "$OUT" .tar.zst)}

[ -d "$SRC/.git" ] || { echo "::error::$SRC 不是完整的 OpenWrt 源码树（缺 .git）"; exit 1; }
[ -d "$SRC/feeds" ] || { echo "::error::$SRC/feeds 不存在，请先 ./scripts/feeds update -a"; exit 1; }
[ -d "$SRC/dl" ] || { echo "::error::$SRC/dl 不存在，请先 make download -j8"; exit 1; }

echo "[vendor] 打包 $SRC → $OUT（标签 $TAG）"
echo "[vendor] 包含：源码树 + feeds + dl；排除 build_dir / staging_dir / tmp / bin"
tar --zstd -cf "$OUT" \
  --exclude="$SRC/build_dir" \
  --exclude="$SRC/staging_dir" \
  --exclude="$SRC/tmp" \
  --exclude="$SRC/bin" \
  --exclude="$SRC/logs" \
  -C "$(dirname "$SRC")" "$(basename "$SRC")"

SZ=$(wc -c < "$OUT")
echo "[vendor] 完成：$SZ 字节（$(($SZ/1024/1024)) MiB）"
echo "[vendor] feeds 数=$(find "$SRC/feeds" -maxdepth 1 -type d | wc -l) | dl 源码包=$(find "$SRC/dl" -type f | wc -l)"
if [ "$SZ" -gt 2147483648 ]; then
  echo "::warning::超过 2GB（GitHub Release 单 asset 上限），请分卷或只打 feeds+dl"
else
  echo "[vendor] 上传到本仓 Release："
  echo "  gh release create $TAG $OUT --title '离线编译包 $TAG' --notes '源码树+feeds+dl'"
  echo "  然后 Run workflow 时把 asset 的浏览器直链填进 vendor_url 即可"
fi
