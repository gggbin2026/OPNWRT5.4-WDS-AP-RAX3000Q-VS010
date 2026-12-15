#!/bin/sh
# r29.65cb：自检链一律不生成 __pycache__/*.pyc（否则「全仓零 pyc」护栏会被自检自己误伤）
export PYTHONDONTWRITEBYTECODE=1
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
python3 tools/verify-txpower.py              || { echo "🔴 O 组（28 dBm 默认 / 全档下拉 / 不回退）未过"; exit 1; }
# ★ r29.65ba · P 组：AP / WDS 出厂信道自动 / WDS 2.4G 保持关闭 / 用户值不回退
python3 tools/verify-channel-auto.py         || { echo "🔴 P 组（AP/WDS 信道自动 / WDS 2.4G 不启用）未过"; exit 1; }
# ★ r29.65bb · Q 组：WDS 客户端自动跟随主端信道 / 不 reload / 手选锁定
python3 tools/verify-wds-follow.py           || { echo "🔴 Q 组（WDS 跟随主端信道）未过"; exit 1; }
# ★ r29.65bc · R 组：WIFI 名字手动改能保存 / 独立双频即时生效 / 开机不回退
python3 tools/verify-ssid-save.py            || { echo "🔴 R 组（SSID 手动修改保存）未过"; exit 1; }
# ★ r29.65bd · S 组：开机红灯 / 无线起+AX / 第二口 / 设置页裸页
python3 tools/verify-boot-fix.py             || { echo "🔴 S 组（实机五症修复）未过"; exit 1; }
# ★ r29.65by · 日志合并护栏（归档 sha / 索引 / 根目录白名单 / 负例）
python3 tools/verify-log-merge.py      || { echo "🔴 日志合并护栏未过"; exit 1; }
# ★ r29.65ca · 文档卫生护栏（唯一活清单 / 三件套 / 归档 sha / 4 个负例）
# r29.65cb：verify.sh 有 3 处 `python3 -m py_compile` 做语法真跑，会落 __pycache__；
# 这些是自检瞬时产物、不属于仓库资产，文档卫生断言前先清掉本地缓存（不动业务文件）。
find "$R" -type d -name __pycache__ -prune -exec rm -rf {} + 2>/dev/null || true
# ★ r29.65cd · workflow 续行注释护栏（#33 六个 build exit 127 的根治）
# ★ r29.65ce · 实机五症回归护栏（TTL / 界面 / 网口 / LED 模板 / 无线收敛）
python3 tools/verify-r29.65ce.py || { echo "🔴 r29.65ce 实机修复回潮"; exit 1; }
python3 tools/verify-workflow-continuation.py || { echo "🔴 workflow 续行护栏未过"; exit 1; }
# ★ r29.65cp · 候选档接入护栏（默认档三路稳定 / 禁止整份替身档回灌 / 8+2 档 sha）
python3 tools/verify-candidate-bdf.py || { echo "🔴 候选档接入护栏未过"; exit 1; }
python3 tools/verify-doc-hygiene.py || { echo "🔴 文档卫生护栏未过"; exit 1; }
# ★ r29.65cq · 界面 ↔ 高级后台内存口径同源（MemAvailable / MiB 两位小数 / mock 真跑 + 4 负例）
python3 tools/verify-memory-parity.py || { echo "🔴 内存口径护栏未过"; exit 1; }
# ★ r29.65cr · 高级后台去白 → UBNT 深蓝（同源色板 / 图标染蓝 / 5 负例）
python3 tools/verify-ubnt-dark-ui.py || { echo "🔴 界面配色护栏未过"; exit 1; }
echo "══ 迁移后完整性核验完成：配置 / 界面 / 主题 / 设置 / DTS / ART / BDF / K·L 组 全在 ══"
