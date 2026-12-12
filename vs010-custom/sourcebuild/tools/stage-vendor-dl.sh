#!/bin/sh
# r29.65ak · 仓库固化源码包装配器（用户原则：反复用 / 易失败的包放自己仓库，编译从仓库引用）
#
# 背景（run 47646448614 / cucc_vs010,wds 唯一失败）：
#   直系上游 R1@ec46e0e 的 package/kernel/mac80211/Makefile 对 ipq50xx 走
#   PKG_SOURCE_PROTO:=generate-backports，需要两个外部 git 源码包：
#     backports-source-v5.12.19-1.tar.xz   ← git.kernel.org，本次 curl 404
#     ath-kernel-2021-02-22-b157d227.tar.xz ← codelinaro，历史 503
#   而【编译真正要用的最终产物】backports-20210222-5.4-qsdk-11.5.0.5.tar.xz
#   （PKG_MIRROR_HASH:=skip，无哈希校验）早就固化在仓库 sourcebuild/vendor/dl/，
#   却只在 prefetch-ath-kernel.sh 的「非早退分支」才被装配；命中 ath-kernel
#   actions/cache 时脚本提前 exit 0 → 仓库里的包一次都没用上 → make 只能去外网
#   重生成 → 6 个 job 里 5 个侥幸下到、1 个 404 判红。
#
# 本脚本职责：把 vendor/dl/ 里【所有】经 MANIFEST.sha256 校验的 .tar.xz
#   原样复制进 openwrt/dl/。无条件执行、幂等、零外网；任一异常只 warning。
#   🔴 不删旧逻辑：prefetch / actions/cache / 多镜像 / git 回退全部保留作兜底。
set -u
ROOT=${1:-.}
VENDOR_DL=${2:-${VENDOR_DL:-}}
cd "$ROOT" || { echo "::warning::[stage-dl] cd $ROOT 失败，跳过"; exit 0; }
mkdir -p dl
if [ -z "$VENDOR_DL" ] || [ ! -d "$VENDOR_DL" ]; then
  echo "::notice::[stage-dl] 未找到仓库固化槽 $VENDOR_DL，跳过（不影响编译）"
  exit 0
fi
MF="$VENDOR_DL/MANIFEST.sha256"
N=0
for f in "$VENDOR_DL"/*.tar.xz; do
  [ -f "$f" ] || continue
  b=$(basename "$f")
  # sha256 校验（清单里登记的条目）
  if [ -f "$MF" ] && grep -q "  $b\$" "$MF" 2>/dev/null; then
    want=$(grep "  $b\$" "$MF" | awk '{print $1}')
    got=$(sha256sum "$f" | awk '{print $1}')
    if [ "$want" != "$got" ]; then
      echo "::warning::[stage-dl] $b sha256 不匹配（仓库副本可能损坏），跳过该份"
      continue
    fi
  else
    echo "::notice::[stage-dl] $b 未在 MANIFEST 登记，仍按原样装配"
  fi
  if ! xz -t "$f" 2>/dev/null || ! tar -tJf "$f" 2>/dev/null | grep -q .; then
    echo "::warning::[stage-dl] $b 不是可解的 xz tarball，跳过"
    continue
  fi
  if cmp -s "$f" "dl/$b"; then
    echo "::notice::[stage-dl] $b 已在 dl/ 且与仓库逐字节一致（幂等）"
  else
    cp -f "$f" "dl/$b"
    echo "::notice::[stage-dl] ✅ 从仓库固化槽装配 $b（零外网）"
  fi
  N=$((N+1))
done
echo "[stage-dl] 仓库固化槽共装配 $N 份源码包"
exit 0
