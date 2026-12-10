#!/bin/sh
# R84/R85 · 仓库精简：删「与 VS010 / RAX3000Q / MR3000D-CI 无关、且不影响编译」的文件。
#   默认 dry-run（只列清单，一个不删）；--apply 才真删；幂等。
#   --deep：额外删「只看不编」的资料档（界面预览 PNG / 归档旧脚本 / 离线示例），
#           默认【不删】，因为那是你自己的资料；省约 2~3 MB。
#   🔴 绝不删：.github/ci/ipq50xx 3 个 .config、qualcommax、generic、feeds、
#      package/ include/ scripts/ tools/ toolchain/ config/ Makefile/rules.mk/
#      Config.in/feeds.conf.default/.gitattributes/LICENSES/、nwrt/ 编译相关全部、
#      nwrt/最新UBOOT-*/（刷机要用的 U-Boot 实体文件）。
#   🔴 删工作树文件不会让 GitHub 的 repo size 变小（历史里还存着 blob）；
#      真瘦身用 sh nwrt/scripts/compact-repo.sh（压 73,488 条历史）。
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
MODE=dry; DEEP=0
for a in "$@"; do
  case "$a" in
    --apply) MODE=apply ;;
    --light) MODE=light ;;
    --deep) DEEP=1 ;;
    --root=*) ROOT=${a#--root=} ;;
    *) echo "[prune] 未知参数 $a"; exit 2 ;;
  esac
done
cd "$ROOT" || { echo "::error::[prune] 仓库根不存在：$ROOT"; exit 1; }
[ -f target/linux/qualcommax/Makefile ] || { echo "::error::[prune] 不像 OpenWrt 源码树，拒执行"; exit 1; }
[ -f nwrt/scripts/ci-gate.sh ] || { echo "::error::[prune] 定制层 nwrt/ 不在，拒执行"; exit 1; }

A_LIST='.devcontainer/ci-env .vscode .github/dependabot.yml .github/ISSUE_TEMPLATE SECURITY.md README.upstream.md README.ipq50xx.md'
KEEP='qualcommax generic feeds'
TOTAL=0; DELETED=0

echo "=== VS010-6.18-R85 精简清单（mode=$MODE deep=$DEEP） ==="
echo "--- A 档 · 杂项（编辑器 / CI 模板 / 上游旧说明） ---"
for p in $A_LIST; do
  [ -e "$p" ] || continue
  n=$(find "$p" -type f 2>/dev/null | wc -l); TOTAL=$((TOTAL+n))
  printf '  A  %-34s %3d 文件\n' "$p" "$n"
  case "$MODE" in
    apply|light) rm -rf "$p"; DELETED=$((DELETED+n)) ;;
  esac
done

echo "--- B 档 · target/linux 下无关平台（保留 qualcommax / generic / feeds） ---"
BN=0; BF=0
for d in target/linux/*/; do
  [ -d "$d" ] || continue
  name=$(basename "$d")
  case " $KEEP " in *" $name "*) continue ;; esac
  n=$(find "$d" -type f 2>/dev/null | wc -l)
  BN=$((BN+1)); BF=$((BF+n))
  printf '  B  %-30s %5d 文件\n' "target/linux/$name/" "$n"
  if [ "$MODE" = apply ]; then
    rm -rf "$d"; DELETED=$((DELETED+n))
  fi
done
echo "  B 档共 $BN 个平台 / $BF 文件"
TOTAL=$((TOTAL+BF))

echo "--- C 档 · 只看不编的资料（仅 --deep 生效，默认保留） ---"
C_LIST='nwrt/demo nwrt/archive/legacy nwrt/docs/固件下载页-示例.html'
CN=0; CF=0
for p in $C_LIST; do
  [ -e "$p" ] || continue
  n=$(find "$p" -type f 2>/dev/null | wc -l)
  CN=$((CN+1)); CF=$((CF+n))
  printf '  C  %-40s %3d 文件%s\n' "$p" "$n" "$( [ "$DEEP" = 1 ] && echo '  ← --deep 会删' || echo '  ← 保留')"
  if [ "$DEEP" = 1 ] && [ "$MODE" = apply ]; then
    rm -rf "$p"; DELETED=$((DELETED+n)); TOTAL=$((TOTAL+n))
  fi
done
[ "$DEEP" = 1 ] && echo "  C 档共 $CF 文件 / 约 2~3 MB（🔴 删了就没有界面预览图了）" \
                || echo "  C 档保留（要删加 --deep）"

echo "--- 🔴 保留（编译输入 / 刷机资料，删了必挂） ---"
for p in Makefile rules.mk Config.in feeds.conf.default .gitattributes \
         target/linux/Makefile target/linux/generic target/linux/qualcommax \
         .github/ci/ipq50xx/common.config .github/ci/ipq50xx/kmods-extra.config \
         .github/ci/ipq50xx/h3c.config \
         package include scripts tools toolchain config LICENSES nwrt .github/workflows \
         'nwrt/最新UBOOT-RAX3000Q-VS010X64'; do
  [ -e "$p" ] && echo "  ✅ $p" || echo "  ⚠ 未找到 $p（若本就没有可忽略）"
done

LEFT=$(find . -type f -not -path './.git/*' | wc -l)
WORK_MB=$(du -sm --exclude=.git . 2>/dev/null | awk '{print $1}')
GIT_MB=$(du -sm .git 2>/dev/null | awk '{print $1}')
echo
echo "  体积：工作树约 ${WORK_MB} MB ｜ .git 约 ${GIT_MB} MB ← 🔴 几百兆主要在这里"
echo "  GitHub 显示的 size 包含历史；删工作树文件不会让它变小。"
echo "  真瘦身： sh nwrt/scripts/compact-repo.sh            （先看数）"
echo "           sh nwrt/scripts/compact-repo.sh --apply --yes-i-understand"
echo
case "$MODE" in
  dry)
    echo "[prune] DRY-RUN：可删 $TOTAL 个文件，实际删除 0 个"
    echo "[prune] 真删请跑： sh nwrt/scripts/prune-unrelated.sh --apply"
    echo "[prune] 当前工作树 $LEFT 个文件 → 精简后约 $((LEFT-TOTAL)) 个" ;;
  light)
    echo "[prune] LIGHT：删 A 档 $DELETED 个文件（B/C 档保留），剩余 $LEFT 个" ;;
  apply)
    echo "[prune] APPLY：已删 $DELETED 个文件，剩余 $LEFT 个（幂等）"
    echo "[prune] 接着： sh nwrt/scripts/ci-gate.sh && git add -A && git commit && git push" ;;
esac
