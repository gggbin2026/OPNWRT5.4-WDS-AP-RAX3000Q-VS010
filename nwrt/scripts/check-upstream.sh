#!/bin/sh
# R79 · 只读体检：上游有没有新 commit、动了哪些关键文件、本地落后多少
set -eu
cd "$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)"
UP=https://github.com/FlyFish-go/H3C-Magic-NSS.git
BR=h3c-magic
BASE=$(grep -m1 '^PIN_FLYFISH_6_18_NSS=' nwrt/baseline.env | cut -d= -f2)
echo "[upstream] 本仓 fork 基线 PIN : ${BASE:-未知}"
echo "[upstream] 本仓 HEAD            : $(git rev-parse --short HEAD)"
echo "[upstream] 远端 $BR      :"
git ls-remote "$UP" "refs/heads/$BR" 2>/dev/null | awk '{print "                 "$1}' || \
  echo "                 （取不到，检查网络 / rate limit）"
echo "[upstream] 本地最近 8 条涉及内核/无线/板级的提交："
git log --oneline -8 -- target/linux/qualcommax package/firmware/ath11k-firmware \
  package/kernel/qca-nss-drv 2>/dev/null || true
echo "[upstream] 定制层文件数: $(find nwrt -type f | wc -l)"
echo "[upstream] 若远端 SHA ≠ 本地 HEAD，跑 sh nwrt/scripts/sync-upstream.sh --merge"
