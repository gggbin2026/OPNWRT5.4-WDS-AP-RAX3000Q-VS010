#!/bin/sh
# r26 · DTS label 引用预检 wrapper。
#   sh scripts/dts-refs-check.sh                 # 四条基线全查
#   sh scripts/dts-refs-check.sh official-25.12 # 只查一条
set -eu
W=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
exec python3 "$W/scripts/dts-refs-check.py" "$W" "$@"
