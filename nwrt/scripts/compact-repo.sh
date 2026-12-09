#!/bin/sh
# R85 · 仓库「真瘦身」：把 73,488 个上游 commit 压成 1 个提交。
#
#   🔴 为什么需要它：GitHub 显示的 296.8 MB 里，工作树只有 74.78 MB
#      （R84 精简后 42.18 MB），剩下 220+ MB 全是 .git 历史对象。
#      删工作树文件【不会】让 size 变小 —— 历史 commit 里仍保存着那些 blob。
#
#   默认 dry-run（只报数，一个字节不改）；
#   真做必须同时给 --apply 和 --yes-i-understand，防手滑。
#   会先打本地备份 tag，再 orphan squash + push --force-with-lease。
#   保住仓库地址 / fork 标签 / 全部当前文件；丢的是上游 73,488 条历史。
#   R84 起同步走文件级（ls-remote + tarball），不依赖 git merge 历史。
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/../.." && pwd)
MODE=dry; YES=0
for a in "$@"; do
  case "$a" in
    --apply) MODE=apply ;;
    --yes-i-understand) YES=1 ;;
    --root=*) ROOT=${a#--root=} ;;
    *) echo "[compact] 未知参数 $a"; exit 2 ;;
  esac
done
cd "$ROOT" || { echo "::error::[compact] 仓库不存在"; exit 1; }
[ -d .git ] || { echo "::error::[compact] 不是 git 仓库（必须在本地克隆里跑，不能在 GitHub 网页跑）"; exit 1; }
[ -f nwrt/scripts/ci-gate.sh ] || { echo "::error::[compact] 定制层不在，拒执行"; exit 1; }
BR=$(git symbolic-ref --short HEAD 2>/dev/null || echo detached)
OLD=$(git rev-parse HEAD)
NCOMMIT=$(git rev-list --count HEAD)
NFILE=$(git ls-files | wc -l)
PACK=$(git count-objects -vH 2>/dev/null | sed -n 's/^size-pack: //p')
GITDU=$(du -sh .git 2>/dev/null | awk '{print $1}')

echo "=== VS010-6.18-R85 仓库历史压缩（mode=$MODE） ==="
echo "  分支        : $BR"
echo "  当前 HEAD   : $OLD"
echo "  commit 数   : $NCOMMIT"
echo "  跟踪文件    : $NFILE"
echo "  .git 体积   : $GITDU（pack $PACK）"
echo "  远端        : $(git remote get-url origin 2>/dev/null || echo '🔴 无 origin')"
echo
echo "  🔴 --apply 后果：上游 73,488 条历史会被压成 1 条，需要 --force-with-lease 强推；"
echo "     仓库地址、fork 标签、当前所有文件都不变；旧对象由 GitHub 后台 GC 后才释放。"
echo "     本地会打备份 tag backup-pre-compact-<短SHA>，可 git reset --hard 那个 tag 回退。"
echo

if [ "$MODE" = dry ]; then
  echo "[compact] DRY-RUN：以上只是体检，未做任何改动"
  echo "[compact] 先看工作树精简： sh nwrt/scripts/prune-unrelated.sh --apply"
  echo "[compact] 真压历史（确认已备份、已推过 R84）："
  echo "          sh nwrt/scripts/compact-repo.sh --apply --yes-i-understand"
  exit 0
fi

[ "$YES" = 1 ] || { echo "::error::[compact] --apply 必须同时带 --yes-i-understand"; exit 1; }
[ "$BR" != detached ] || { echo "::error::[compact] HEAD 处于 detached 状态，先切回分支"; exit 1; }
git remote get-url origin >/dev/null 2>&1 || { echo "::error::[compact] 没有 origin，拒执行"; exit 1; }
if git status --porcelain | grep -q .; then
  echo "::error::[compact] 工作区有未提交改动，先 commit 或 stash"; git status --short | head -20; exit 1
fi
echo "[compact] 前置门禁（20/20+ 才继续）..."
sh nwrt/scripts/ci-gate.sh || { echo "::error::[compact] 门禁没过，拒绝压历史"; exit 1; }
echo "[compact] 前置：若仍是整树 fork 先精简；R86 纯定制层仓自动跳过..."
if [ -f target/linux/qualcommax/Makefile ]; then
  sh nwrt/scripts/prune-unrelated.sh --apply | tail -4
else
  echo "[compact] 已是纯定制层仓（本仓无源码树），跳过 prune"
fi

TAG="backup-pre-compact-$(git rev-parse --short HEAD)"
git tag -f "$TAG" HEAD >/dev/null 2>&1 || true
echo "[compact] 本地备份 tag：$TAG（回退： git reset --hard $TAG）"

TMP=_r85_compact_tmp
git branch -D "$TMP" >/dev/null 2>&1 || true
git checkout -q --orphan "$TMP"
git add -A
git commit -q -m "VS010-6.18 R85：精简源码树单提交基线

上游 FlyFish-go/H3C-Magic-NSS h3c-magic @ 1ccf836 文件级对齐；
定制层 nwrt/（三机型 WDS/AP 分固件）完整保留。
历史压缩后由 nwrt/scripts/upstream-preflight.sh 编译前自动比对吸收上游修复。"
git branch -D "$BR" >/dev/null
git branch -m "$BR"
echo "[compact] 压缩完成：commit 数 $(git rev-list --count HEAD)，跟踪文件 $(git ls-files | wc -l)"

echo "[compact] 推送（--force-with-lease，检测到别人推过会拒绝）..."
git push --force-with-lease origin "$BR"
git branch --set-upstream-to="origin/$BR" "$BR" >/dev/null 2>&1 || true

echo
echo "[compact] ✅ 完成。接着做三件事："
echo "  1) GitHub → Settings 看 size（旧对象要等 GitHub 后台 GC，通常数小时~数天）"
echo "  2) Actions → 删掉旧 workflow runs / artifacts（固件 artifact 最占存储）"
echo "  3) 重新跑一次 sh nwrt/scripts/sync-upstream.sh --init 配好 upstream"
echo "  回退（仅在还没人基于新历史提交前）： git reset --hard $TAG && git push --force-with-lease origin $BR"
