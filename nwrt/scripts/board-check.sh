#!/bin/sh
# r25 · 板级镜像纯仓库预检（不依赖上游树，秒级）。
#   sh scripts/board-check.sh                 # 四条基线全查
#   sh scripts/board-check.sh official-main  # 只查一条
#   sh scripts/board-check.sh --fix          # 重算 MANIFEST.sha256
set -eu
W=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
exec python3 "$W/scripts/board-check.py" "$@"
