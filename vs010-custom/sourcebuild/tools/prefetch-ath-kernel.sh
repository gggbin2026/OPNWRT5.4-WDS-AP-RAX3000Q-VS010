#!/bin/sh
# r29.35：ath-kernel 源码包离线预取（修 run 46321965541 两个 job 同时挂在 Compile）
#
# 背景：ipq50xx 的 package/kernel/mac80211/Makefile 里 Download/ath-kernel 是
#   PROTO:=git  URL:=https://git.codelinaro.org/clo/qsdk/kvalo/ath.git
#   VERSION:=b157d227636eb4fd9854218c4802e8dab2eadf1b  MIRROR_HASH:=skip
# 上游源站 503 + sources-cdn/sources.immortalwrt.org 404 时，make 在编译到
# mac80211 才去下载 → 1h 白跑。MIRROR_HASH:=skip 意味着【无哈希校验】，
# 所以只要把内容正确的 tar.xz 放进 dl/，make 就直接采用，不再联网。
#
# ★ r29.36：四级兜底（用户明确要求「提前下载好备份到仓库，以后都从仓库引用」）
#   ⓪ 仓库内 sourcebuild/vendor/dl/ 槽：任一合法 .tar.xz 原样复制进 dl/
#      → 【零外网】，编译再也不看 codelinaro / CDN 脸色。槽空也完全正常。
#   ① dl/ 已有且 xz 可解 → 直接返回
#   ② 多镜像下载预生成 tarball（官方/immortalwrt/高校镜像）
#   ③ git clone 回退（codelinaro → kernel.org），git archive 生成同名包
# 全部失败只打印 warning 并 exit 0：不阻断 make，源站恢复后 make 自己会成功。
# PREFETCH_OFFLINE=1 供自检跳过网络。
set -u
ROOT=${1:-.}
VENDOR_DL=${2:-${VENDOR_DL:-}}
cd "$ROOT" || { echo "[prefetch] cd $ROOT 失败"; exit 0; }
MK=package/kernel/mac80211/Makefile
if [ ! -f "$MK" ]; then
  echo "::warning::[prefetch] 未找到 $MK（非 ipq50xx 树？）跳过"
  exit 0
fi

VARS=$(mktemp)
python3 - "$MK" > "$VARS" <<'PY'
import re,sys,pathlib
s=pathlib.Path(sys.argv[1]).read_text(errors='replace')
d=re.search(r'ATH_KERNEL_SOURCE_DATE:=(\S+)',s)
v=re.search(r'ATH_KERNEL_VERSION:=(\S+)',s)
if not (d and v):
    print('FILE='); print('SUBDIR='); print('VERSION=')
else:
    sub='ath-kernel-%s-%s'%(d.group(1),v.group(1)[:8])
    print('FILE="%s.tar.xz"'%sub)
    print('SUBDIR="%s"'%sub)
    print('VERSION="%s"'%v.group(1))
PY
. "$VARS"; rm -f "$VARS"
if [ -z "${FILE:-}" ] || [ -z "${SUBDIR:-}" ] || [ -z "${VERSION:-}" ]; then
  echo "::warning::[prefetch] 解析 ATH_KERNEL_* 失败，跳过"; exit 0
fi
mkdir -p dl
DEST="dl/$FILE"

valid() { # $1 = 文件；xz 完整 + tar 能列出至少一个条目
  [ -s "$1" ] || return 1
  xz -t "$1" 2>/dev/null || return 1
  tar -tJf "$1" 2>/dev/null | grep -q . || return 1
  return 0
}
if valid "$DEST"; then
  echo "::notice::[prefetch] $FILE 已在 dl/ 且校验可解，跳过联网"
  exit 0
fi

# ★ r29.35.1：第 0 级 —— 仓库内固化槽位（用户把 tarball 放进仓库后，永远零外网）。
#   actions/cache 命中时文件已在 dl/（上面已放行）；这里是「放进仓库」的终极形态。
VEND="${GITHUB_WORKSPACE:-}/sourcebuild/vendor/dl/$FILE"
if [ -n "${GITHUB_WORKSPACE:-}" ] && valid "$VEND"; then
  cp "$VEND" "$DEST"
  echo "::notice::[prefetch] $FILE 已从仓库内 sourcebuild/vendor/dl/ 复制（零外网）"
  exit 0
fi

TMP="$DEST.prefetch.$$"
cleanup() { rm -f "$TMP"; rm -rf "/tmp/ath-git.$$"; }
trap cleanup EXIT INT TERM

# ⓪ r29.36：仓库内 vendor 槽（最高优先级、零外网）。
#    槽里可放【最终产物】backports-20210222-5.4-qsdk-11.5.0.5.tar.xz（最省，
#    make 直接跳过整个 generate-backports），也可放 ath-kernel-*.tar.xz /
#    backports-source-*.tar.xz。名字不做假设，原样复制，由 make 自己按 PKG_SOURCE 取用。
if [ -n "$VENDOR_DL" ] && [ -d "$VENDOR_DL" ]; then
  STAGED=0
  for f in "$VENDOR_DL"/*.tar.xz; do
    [ -f "$f" ] || continue
    if valid "$f"; then
      cp -f "$f" "dl/$(basename "$f")"
      echo "::notice::[prefetch] 零外网：从仓库 vendor 槽装配 $(basename "$f")"
      STAGED=$((STAGED+1))
    else
      echo "::warning::[prefetch] vendor 槽里 $(basename "$f") 不是可解的 xz tarball，已跳过"
    fi
  done
  # 最终产物已在 dl/ → 连 ath-kernel 都不需要，直接收工
  # 🔴 r29.36.1：必须排除 backports-source-v5.12.19-1.tar.xz 这类中间包，
  #    否则只放了中间包也会被误判成「已有最终产物」而提前收工。
  if ls dl/backports-2021*.tar.xz >/dev/null 2>&1; then
    echo "::notice::[prefetch] dl/ 已有最终 backports 产物，跳过全部联网步骤"
    exit 0
  fi
  if valid "$DEST"; then
    echo "::notice::[prefetch] vendor 槽已补齐 $FILE，跳过联网"
    exit 0
  fi
  [ "$STAGED" -gt 0 ] && echo "::notice::[prefetch] vendor 槽已装配 $STAGED 份素材，继续兜底其余依赖"
fi

if [ "${PREFETCH_OFFLINE:-0}" = 1 ]; then
  echo "::warning::[prefetch] 离线自检模式：不联网；make 将自行尝试下载 $FILE"
  exit 0
fi

# ② 多镜像（MIRROR_HASH:=skip，任一内容正确的 xz 即可）
for U in \
  "https://sources.openwrt.org/$FILE" \
  "https://mirror2.openwrt.org/sources/$FILE" \
  "https://sources.immortalwrt.org/$FILE" \
  "https://sources-cdn.immortalwrt.org/$FILE" \
  "https://downloads.openwrt.org/sources/$FILE" \
  "https://mirrors.ustc.edu.cn/openwrt/sources/$FILE" \
  "https://mirrors.tuna.tsinghua.edu.cn/openwrt/sources/$FILE" \
  "https://mirror.nju.edu.cn/openwrt/sources/$FILE" \
  "https://mirror.sjtu.edu.cn/openwrt/sources/$FILE" ; do
  [ -z "$U" ] && continue
  curl -fsSL --connect-timeout 15 --max-time 180 --retry 2 -o "$TMP" "$U" 2>/dev/null || { rm -f "$TMP"; continue; }
  if valid "$TMP"; then
    mv "$TMP" "$DEST"
    echo "::notice::[prefetch] $FILE 已从镜像预置：$U"
    exit 0
  fi
  rm -f "$TMP"
done

# ③ git 回退：源站 503 时试上游 kernel.org；生成与 DownloadMethod/git 同构的包
for G in \
  "https://git.codelinaro.org/clo/qsdk/kvalo/ath.git" \
  "https://git.kernel.org/pub/scm/linux/kernel/git/kvalo/ath.git" ; do
  GD="/tmp/ath-git.$$"
  rm -rf "$GD"
  git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=30 clone --no-checkout --filter=blob:none "$G" "$GD" 2>/dev/null \
    || git -c http.lowSpeedLimit=1000 -c http.lowSpeedTime=30 clone --no-checkout "$G" "$GD" 2>/dev/null \
    || { rm -rf "$GD"; continue; }
  if ! git -C "$GD" cat-file -e "$VERSION^{commit}" 2>/dev/null; then
    rm -rf "$GD"; continue
  fi
  if git -C "$GD" archive --format=tar --prefix="$SUBDIR/" "$VERSION" 2>/dev/null | xz -T1 -c > "$TMP" && valid "$TMP"; then
    mv "$TMP" "$DEST"
    echo "::notice::[prefetch] $FILE 已由 git 回退生成：$G @ ${VERSION:0:8}"
    rm -rf "$GD"
    exit 0
  fi
  rm -f "$TMP"; rm -rf "$GD"
done

echo "::warning::[prefetch] $FILE 暂无法预取（codelinaro/CDN 全部不可用）；不阻断，make 稍后会重试，源站恢复即自动成功"
exit 0
