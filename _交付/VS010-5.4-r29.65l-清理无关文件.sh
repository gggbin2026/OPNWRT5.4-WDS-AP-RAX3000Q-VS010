#!/bin/sh
# VS010-5.4-r29.65l · 删除与 RAX3000Q/VS010 无关、且不参与编译的文件（保守 A 类）
# 用法：sh VS010-5.4-r29.65l-清理无关文件.sh --apply   （不带 --apply 只列不删）
set -u
DRY=1; [ "${1:-}" = "--apply" ] && DRY=0
L="
docs/images/hardware-research-v1
docs/images/luci-overview.png
docs/images/r6-throughput-dark.png
docs/images/r6-throughput-light.png
docs/H3C-IPQ50xx-Hardware-Research-v1.0.md
docs/HW-ABCD-CLASSIFICATION.md
vs010-custom/sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/H3C-RT3000-Product-R1-main.zip
"
for p in $L; do
  [ -e "$p" ] || continue
  if [ "$DRY" -eq 1 ]; then echo "[DRY] 可删 $p ($(du -sh "$p" | cut -f1))"
  else rm -rf -- "$p" && echo "[DEL] 已删 $p"; fi
done
echo
echo "🔴 以下绝对不能删（编译链 / 自检 / 上游 CI 引用）："
echo "   vs010-custom/sourcebuild/vendor/dl/backports-*.tar.xz      (prefetch 离线槽，自检 15 命中)"
echo "   vs010-custom/sourcebuild/vendor/argon-2.4.3/Screenshots/   (自检 8 命中)"
echo "   vs010-custom/demo/ · docs/ · README-r29.64f.md             (自检 43/4/1 命中)"
echo "   rt3000-machine-b/ · rt3000-machine-c/ · tests/              (上游 ci.yml 引用)"
echo "   target/ · package/ · include/ · tools/ · toolchain/ · scripts/ (构建链)"
echo "   files.manifest 63 项 · FROZEN54 12 项 · BDF/ART/caldata · .config"
[ "$DRY" -eq 1 ] && echo "（只列不删；确认后加 --apply）"
