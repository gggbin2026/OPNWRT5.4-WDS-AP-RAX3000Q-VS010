#!/bin/sh
# R75 · #24 不重编补发：最多 6 个 build job 已 success、12 个 artifact 还在（90 天保留）。
#   本地跑这一条即可把「下载页 / 合并日志 / 校验和 / Release」补齐，省掉 1h45m 重编。
#
#   前提：装好 GitHub CLI 并登录（gh auth login，需 contents:write），
#         在本仓根目录执行： sh scripts/rescue-release.sh
#   可覆盖：REPO=owner/repo RUN=<run_id> sh scripts/rescue-release.sh
set -eu
REPO=${REPO:-gggbin2026/gggbin2026-vs010-rax3000q-6.18}
RUN=${RUN:-46840759176}
TAG="fw-6.18NSS-${RUN}-split"
command -v gh >/dev/null 2>&1 || { echo "需要 gh CLI：先 gh auth login"; exit 1; }
[ -f scripts/make-download-page.py ] || { echo "请在本仓根目录执行（R75 包要已覆盖到仓库根）"; exit 1; }
# R75.1：Windows 的 Git Bash 里通常只有 python.exe，没有 python3；
#        macOS/Linux 一般两者都有。自动探测，避免「command not found」。
PY=python3
command -v "$PY" >/dev/null 2>&1 || PY=python
command -v "$PY" >/dev/null 2>&1 || { echo "需要 Python 3（python3 或 python）"; exit 1; }
echo "[rescue] 使用 Python：$PY"
WORK=$(mktemp -d); trap 'rm -rf "$WORK"' EXIT HUP INT TERM
echo "[rescue] 下载 run $RUN 的全部 artifact …"
gh run download "$RUN" --repo "$REPO" --dir "$WORK/dl"
mkdir -p "$WORK/out-all" release
for d in "$WORK"/dl/*; do
  [ -d "$d" ] || continue
  cp -a "$d"/. "$WORK/out-all"/
done
echo "[rescue] out-all 收齐："
# R75.1：-printf 是 GNU find 专有，macOS 自带 BSD find 不支持；改用 ls，全平台一致。
ls -1 "$WORK/out-all" 2>/dev/null || true
NFW=$(find "$WORK/out-all" -maxdepth 1 -type f -name 'Nwrt-*' 2>/dev/null | wc -l)
NLOG=$(find "$WORK/out-all" -maxdepth 1 -type f -name 'build-*.log' 2>/dev/null | wc -l)
echo "[rescue] 固件=$NFW 日志=$NLOG"
[ "$NFW" -ge 2 ] || { echo "固件只有 $NFW 个：artifact 可能已过期（保留 90 天）或 gh 没权限"; exit 1; }
echo "[rescue] 生成下载页 / 合并日志 / 校验和 …"
# 不传 --build-stamp / --build-time：生成器从固件文件名自动提取批次戳并推人话时间
"$PY" scripts/make-download-page.py \
  --out-dir "$WORK/out-all" --logs-dir "$WORK/out-all" --release-dir release \
  --repo "$REPO" --run-id "$RUN" --tag "$TAG" \
  --baseline 'flyfish-6.18-nss' --mode 'both'
echo "[rescue] 产物："; ls -lh release
echo "[rescue] 创建 Release $TAG …"
gh release create "$TAG" --repo "$REPO" \
  --title "WDS / AP 分固件 6.18NSS · 批次 $RUN 补发" \
  --notes-file release/release-body.md \
  release/*.ubi release/*.bin release/*.html release/*.txt release/release-body.md
echo "[rescue] 完成：https://github.com/$REPO/releases/tag/$TAG"
