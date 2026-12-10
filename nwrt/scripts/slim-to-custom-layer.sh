#!/bin/sh
# R86 · 把 fork 整树仓清成「纯定制层仓」（编译树改由 workflow 直接 checkout 上游）。
#
#   🔴 这是唯一允许「清空」的场景：编译不再依赖本仓源码树。
#      前置防呆：workflow 第二次 checkout 必须已指向 FlyFish-go/H3C-Magic-NSS，
#      否则拒绝执行（防止清空后编译必挂）。
#   默认 dry-run（只列清单，0 删除）；真删必须 --apply + --yes-i-understand。
#   只动工作树，不动 .git；压历史用 sh nwrt/scripts/compact-repo.sh。
#   🔴 之后 .github/ci/ipq50xx 的 3 个 .config 也不在本仓了 —— 它们来自
#      openwrt/（上游 checkout），CI_DIR 是相对编译树的路径。
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
MODE=dry; YES=0
for a in "$@"; do
  case "$a" in
    --apply) MODE=apply ;;
    --yes-i-understand) YES=1 ;;
    --root=*) ROOT=${a#--root=} ;;
    *) echo "[slim] 未知参数 $a"; exit 2 ;;
  esac
done
cd "$ROOT" || { echo "::error::[slim] 仓库根不存在"; exit 1; }
[ -f nwrt/scripts/ci-gate.sh ] || { echo "::error::[slim] 定制层 nwrt/ 不在，拒执行"; exit 1; }
WF="$ROOT/.github/workflows/build.yml"
[ -f "$WF" ] || { echo "::error::[slim] 缺 .github/workflows/build.yml"; exit 1; }

# ── 🔴 防呆：编译树必须是上游 checkout ────────────────────────────────
grep -q 'repository: FlyFish-go/H3C-Magic-NSS' "$WF" || {
  echo "::error::[slim] workflow 第二次 checkout 仍指向本仓自己，清空源码树会让编译必挂。"
  echo "::error::[slim] 先覆盖上传 R86 增量包（build.yml 已改为拉上游），再跑本脚本。"
  exit 1; }
grep -q 'path: openwrt' "$WF" || { echo "::error::[slim] workflow 缺 path: openwrt"; exit 1; }

KEEP='nwrt .github/workflows/build.yml README.md README.wds-ap.md UPSTREAM-SYNC.md CHECKSUMS.sha256 .gitignore .gitattributes'
is_keep() {
  for k in $KEEP; do [ "$1" = "$k" ] && return 0; done
  return 1
}
count_files() { find "$1" -type f 2>/dev/null | wc -l; }

echo "=== VS010-6.18-R86 纯定制层精简（mode=$MODE） ==="
echo "  🔴 前置检查 PASS：workflow 第二次 checkout 指向上游 FlyFish-go/H3C-Magic-NSS"
echo
echo "--- 保留（白名单） ---"
for k in $KEEP; do
  [ -e "$k" ] && echo "  ✅ $k" || echo "  ⚠ 未找到 $k"
done
echo
echo "--- 将删除（本仓源码树 + 上游杂项） ---"
DEL=0; KEEP_N=0
for p in ./* ./.[!.]* ./..[!.]*; do
  [ -e "$p" ] || continue
  p=${p#./}
  case "$p" in .git) continue ;; esac
  if [ "$p" = .github ]; then
    n=$(find .github -type f ! -path '.github/workflows/build.yml' 2>/dev/null | wc -l)
    printf '  D  %-42s %6d 文件（只留 workflows/build.yml）\n' '.github/ 内其余' "$n"
    DEL=$((DEL+n))
    if [ "$MODE" = apply ]; then
      find .github -type f ! -path '.github/workflows/build.yml' -delete 2>/dev/null || true
      find .github -depth -type d -empty ! -path .github -delete 2>/dev/null || true
    fi
    KEEP_N=$((KEEP_N+1))
    continue
  fi
  if is_keep "$p"; then KEEP_N=$((KEEP_N+1)); continue; fi
  if [ -d "$p" ]; then n=$(count_files "$p"); else n=1; fi
  printf '  D  %-42s %6d 文件\n' "$p" "$n"
  DEL=$((DEL+n))
  if [ "$MODE" = apply ]; then rm -rf "$p"; fi
done

echo
printf '  将删约 %d 个文件；保留白名单 %d 项\n' "$DEL" "$KEEP_N"
echo "  ⚠ 删完本仓不再含 Makefile / target/ / package/ / .github/ci/ipq50xx 等源码树文件"
echo "     → 它们由「Checkout 上游源码树」步骤拉到 openwrt/ 当编译树"
echo
if [ "$MODE" = dry ]; then
  echo "[slim] DRY-RUN：实际删除 0 个"
  echo "[slim] 真删： sh nwrt/scripts/slim-to-custom-layer.sh --apply --yes-i-understand"
  echo "[slim] 删完接着： sh nwrt/scripts/compact-repo.sh --apply --yes-i-understand（压历史）"
  exit 0
fi
[ "$YES" = 1 ] || { echo "::error::[slim] --apply 必须同时带 --yes-i-understand"; exit 1; }

echo "[slim] 精简后顶层："
ls -A "$ROOT" | grep -v '^\.git$' | tr '\n' ' '; echo
echo "[slim] ✅ 已清成纯定制层。接着按顺序："
echo "  1) sh nwrt/scripts/ci-gate.sh           # ✅ 22/22"
echo "  2) sh nwrt/scripts/compact-repo.sh --apply --yes-i-understand   # 压 73,488 条历史"
echo "  3) git add -A && git commit && git push"
echo "  4) Actions → Run workflow（device=both / profile=both → 一次三台 6 包）"
