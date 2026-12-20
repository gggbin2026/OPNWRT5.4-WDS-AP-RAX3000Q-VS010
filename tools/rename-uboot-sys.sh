#!/bin/sh
# R222 · 产物命名定版：<机型>+5.4+<版本>+<大小标识>-UBOOT.ubi / -SYS.ubi
#   机型     rax3000q / vs010 / mr3000d-ci （放在内核段之前，用户 R222 口径）
#   内核     5.4（本仓固定，不写 5.4.164 等细版本）
#   版本     本仓定版版本号（R222）；主题包版本不进文件名，见 ztjm-pkgs-release / 下载页
#   大小标识 UBOOT 刷机包实际字节换算 MB（一位小数，如 8.3MB）；SYS 共用同一 TAG
# 一机型恰好两包 + SHA256SUMS；不分 AP/WDS 双固件（模式由主题包界面选）。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
DEV="${1:-}"; STAMP="${2:-$(date -u +%Y%m%d-%H%M%S)}"
VER="${3:-R222}"
case "$DEV" in cucc_vs010) M=vs010 ;; cmcc_mr3000d-ci) M=mr3000d-ci ;; *) M=rax3000q ;; esac
cd "$WS/openwrt/bin/targets" || { echo "::error::缺 bin/targets"; exit 1; }
FAC="$(find . -type f \( -name '*nand-factory.ubi' -o -name '*-factory.bin' \) | sort | head -1 || true)"
SYS="$(find . -type f \( -name '*nand-sysupgrade*.ubi' -o -name '*-sysupgrade.bin' \) | sort | head -1 || true)"
[ -n "$FAC" ] || { echo "::error::未找到 factory(UBOOT) 产物"; find . -type f | head -20; exit 1; }
# 大小标识: UBOOT 产物字节 → MB 一位小数(>=0.1MB 一位小数, <0.1MB 两位小数)
SZ=$(wc -c < "$FAC" | tr -d ' ')
SIZETAG=$(awk -v b="$SZ" 'BEGIN{m=b/1048576; if(m<0.1) printf "%.2fMB",m; else printf "%.1fMB",m}')
TAG="${M}+5.4+${VER}+${SIZETAG}"
OUT="$WS/out"; rm -rf "$OUT"; mkdir -p "$OUT"
UB="${TAG}-UBOOT.ubi"; SY="${TAG}-SYS.ubi"
cp "$FAC" "$OUT/$UB"
echo "[art] UBOOT 刷机包: $UB ($SZ B)"
if [ -n "$SYS" ]; then
  cp "$SYS" "$OUT/$SY"; echo "[art] SYS 升级包: $SY ($(wc -c < "$SYS" | tr -d ' ') B)"
else
  cp "$FAC" "$OUT/$SY"
  echo "::warning::[art] 源码树无原生 sysupgrade, SYS 与 UBOOT 同镜像(仅用途/命令不同)"
fi
N=0; for f in "$OUT"/*; do [ -f "$f" ] && N=$((N+1)); done
[ "$N" = 2 ] || { echo "::error::本机型应恰好 2 包, 实得 $N"; exit 1; }
(cd "$OUT" && sha256sum * > SHA256SUMS)
[ -n "${GITHUB_OUTPUT:-}" ] && { echo "tag=$TAG" >> "$GITHUB_OUTPUT"; echo "uboot=$UB" >> "$GITHUB_OUTPUT"; echo "sys=$SY" >> "$GITHUB_OUTPUT"; }
echo "[art] ✅ $M 恰好 2 包: $UB + $SY (TAG=$TAG)"
