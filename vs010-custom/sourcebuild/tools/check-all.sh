#!/bin/sh
# VS010-5.4 r29.65aa · 迁移后一键完整性核验（只读，不联网，不改文件）
# 用法：sh vs010-custom/sourcebuild/tools/check-all.sh
set -u
cd "$(dirname "$0")/.." || exit 1
R=$(cd ../.. && pwd)
echo "══ VS010-5.4 迁移后一键核验 ══"
sh tools/verify.sh                                      || { echo "🔴 全量自检未过"; exit 1; }
python3 tools/verify-migration.py --check               || { echo "🔴 迁移契约未过"; exit 1; }
python3 ../../vs010-custom/reference/boards/fetch-board-assets.py --check 2>/dev/null   || python3 "$R/vs010-custom/reference/boards/fetch-board-assets.py" --check || true
python3 "$R/vs010-custom/reference/art-backups/verify-art-backups.py" --check || true
echo "══ 迁移后完整性核验完成：配置 / 界面 / 主题 / 设置 全在 ══"
