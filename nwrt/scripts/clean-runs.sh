#!/bin/sh
# R78.9 兼容入口：旧命令仍可用，口径已统一到 prune-runs.sh
#   （每次编译由 workflow 的 stamp job 自动带 --apply 执行，保留最近 5 条）
exec sh "$(CDPATH= cd -- "$(dirname "$0")" && pwd)/prune-runs.sh" "$@"
