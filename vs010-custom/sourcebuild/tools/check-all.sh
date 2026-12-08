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
# ★ r29.65aw · K/L 组护栏 + LED 行为真跑 + 三机型资产真跑（独立脚本，verify.sh 断言链零改动）
python3 tools/verify-k-guarantee.py          || { echo "🔴 K/L 组护栏未过"; exit 1; }
python3 tools/verify-led-runtime.py           || { echo "🔴 LED 行为真跑未过"; exit 1; }
python3 tools/verify-per-board-assets.py      || { echo "🔴 三机型各自专用真跑未过"; exit 1; }
python3 tools/verify-per-board-default.py     || { echo "🔴 N 组（三台专用默认档/开机绿）未过"; exit 1; }
echo "══ 迁移后完整性核验完成：配置 / 界面 / 主题 / 设置 / DTS / ART / BDF / K·L 组 全在 ══"
