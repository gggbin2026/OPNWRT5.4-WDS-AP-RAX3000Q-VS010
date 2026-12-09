#!/bin/sh
# ═══════════════════════════════════════════════════════════════════
# R78.5 · 上传后一键预检（在仓库根执行）
#
#   sh scripts/r784-preflight.sh
#
# ① 清 39 个历史残留（26 份旧报告 + 13 个旧界面文件）
# ② ★ 秒级编译前门禁（含 GitHub 21000 解析红线，只能在本地查）
# ③ 全仓 verify.sh 人工审计
# ④ 提示：workflow 是 workflow_dispatch，push 不触发编译，必须手动 Run
#
# 幂等、只读核验，绝不碰 U-Boot / BDF 资料与现行文件。
# ═══════════════════════════════════════════════════════════════════
set -u
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1

echo "===== R78.5 预检 ①/4：清理历史残留 ====="
[ -x scripts/r76-cleanup.sh ] || { echo "缺 scripts/r76-cleanup.sh"; exit 1; }
sh scripts/r76-cleanup.sh || exit 1
echo

echo "===== R78.5 预检 ②/4：秒级编译前门禁（★ 必须） ====="
echo "  #26/#28 的 21000 表达式限制发生在 job 启动【之前】，CI 里查不到，只能本地挡。"
[ -x scripts/ci-gate.sh ] || { echo "缺 scripts/ci-gate.sh，包没覆盖对"; exit 1; }
sh scripts/ci-gate.sh || exit 1
echo

echo "===== R78.5 预检 ③/4：全仓核验 ====="
sh verify.sh || exit 1
echo

echo "===== R78.5 预检 ④/4：下一步 ====="
echo "  ✅ 源码侧全部就绪（含 4 组合注入门禁真跑 + 22 项回读）。"
echo "  ⚠ workflow 是 on: workflow_dispatch，push 不触发编译 —— 必须手动点。"
echo "  → git add -A && git commit && git push"
echo "  → Actions → Build WDS / AP 分固件 → Run workflow（device=both / profile=both）"
echo "  → 看 Step Summary「R78.4 固件内容回读」22 项全过、4 个 fw + 下载页再下载。"
echo
echo "  刷完跑： nwrt-rf-check   /   free   /   logread | grep -iE 'WARN|FAILED'"
echo "[r784-preflight] OK"
