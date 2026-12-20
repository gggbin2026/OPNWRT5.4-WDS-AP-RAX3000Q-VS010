#!/bin/sh
# R214 · 干净版：一个机型只出两包 —— UBOOT(factory) + SYS(sysupgrade)。不分 AP/WDS。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
DEV="${1:-}"; STAMP="${2:-$(date -u +%Y%m%d-%H%M%S)}"
case "$DEV" in cucc_vs010) D=VS010 ;; cmcc_mr3000d-ci) D=3000D-CI ;; *) D=RAX3000Q ;; esac
cd "$WS/openwrt/bin/targets" || { echo "::error::缺 bin/targets"; exit 1; }
FAC="$(find . -type f \( -name '*nand-factory.ubi' -o -name '*-factory.bin' \) | sort | head -1 || true)"
SYS="$(find . -type f \( -name '*nand-sysupgrade*.ubi' -o -name '*-sysupgrade.bin' \) | sort | head -1 || true)"
[ -n "$FAC" ] || { echo "::error::未找到 factory(UBOOT) 产物"; find . -type f | head -20; exit 1; }
OUT="$WS/out"; rm -rf "$OUT"; mkdir -p "$OUT"
TAG="VS010-5.4-clean-${D}-${STAMP}"
cp "$FAC" "$OUT/${TAG}-UBOOT.ubi"
echo "[art] UBOOT 刷机包: ${TAG}-UBOOT.ubi ($(du -h "$FAC"|cut -f1))"
if [ -n "$SYS" ]; then
  cp "$SYS" "$OUT/${TAG}-SYS.ubi"; echo "[art] SYS 升级包: ${TAG}-SYS.ubi ($(du -h "$SYS"|cut -f1))"
else
  cp "$FAC" "$OUT/${TAG}-SYS.ubi"
  echo "::warning::[art] 源码树无原生 sysupgrade, SYS 与 UBOOT 同镜像(仅用途/命令不同)"
fi
N=0; for f in "$OUT"/*; do [ -f "$f" ] && N=$((N+1)); done
[ "$N" = 2 ] || { echo "::error::本机型应恰好 2 包, 实得 $N"; exit 1; }
(cd "$OUT" && sha256sum * > SHA256SUMS)
echo "[art] ✅ $D 恰好 2 包: UBOOT + SYS"
