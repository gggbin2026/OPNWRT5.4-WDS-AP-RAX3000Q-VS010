#!/bin/sh
# r29.65by · 清理根目录 11 份已合并归档的专项报告（原文在 vs010-custom/docs/archive/r29.65at-bx/）
# zip 增量包覆盖不了「删除已有文件」，解压后必须在仓库根跑一次本脚本。
set -e
for f in \
  "VS010-5.4-r29.65at-串口日志判读.md" \
  "VS010-5.4-r29.65at-配置设置界面清单.md" \
  "VS010-5.4-r29.65aw-三机型专用DTS-BDF与开机绿灯.md" \
  "VS010-5.4-r29.65ay-仓库体检报告.md" \
  "VS010-5.4-r29.65az-无限重启差异核验报告.md" \
  "VS010-5.4-r29.65ba-AP-WDS信道自动对账单.md" \
  "VS010-5.4-r29.65bb-WDS自动跟随主端信道对账单.md" \
  "VS010-5.4-r29.65bd-实机五症修复对账单.md" \
  "VS010-5.4-r29.65bg-wifi_fw线索核验与checksum修复对账单.md" \
  "VS010-5.4-r29.65bh-好固件与三台wifi_fw提取核验对账单.md" \
  "VS010-6.18-R106-三机全修好说明.md"; do
  [ -f "$f" ] || continue
  a="vs010-custom/docs/archive/r29.65at-bx/$f"
  if [ -f "$a" ] && cmp -s "$f" "$a"; then rm -f "$f"; echo "[merge] 已清理根目录散件: $f";
  else echo "[merge] ⚠ 归档与原件不一致，保留不删: $f"; fi
done
echo "[merge] ✅ 完成。索引见 vs010-custom/VS010-5.4-修复日志.md 的 r29.65by 节"
