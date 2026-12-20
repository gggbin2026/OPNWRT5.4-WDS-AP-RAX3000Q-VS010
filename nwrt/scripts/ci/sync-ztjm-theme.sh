#!/bin/sh
# ============================================================
# R325 · 5.4 仓 nwrt/scripts/ci/sync-ztjm-theme.sh 替换版（保持原调用签名）
# ------------------------------------------------------------
# 与 R183 旧版的唯一实质差异：--profile 不再删 ap.htm / wds.htm。
#   我们的 12 页是同一套界面按模式显隐（applyMode / data-ztjm-role），
#   编译期删页只会让侧栏链接 404，并不能改变机器模式；模式真值由
#   /etc/vs010/role + 30_ztjm-role 继承 + ztjm-role boot 回灌负责。
# 默认改走单包接入：ztjm-install-suite.sh（ztjm-latest-fetch 固定清单，不拼 tag）。
# ZTJM_MODE=live/vendor 仍可设，但只影响版本戳与日志，不再决定"装旧皮还是新主题"。
# R339 主题包全责：根入口由包内 34 脚本单写；本脚本不写 uci / wireless，不删任何界面页。
# ============================================================
set -u
DEV=""; PROF=""; STRICT="1"   # R331：默认严格，忘传 --strict 也不静默回退旧皮
while [ $# -gt 0 ]; do
  case "$1" in
    --device)  DEV="${2:-}";   shift 2 ;;
    --profile) PROF="${2:-}";  shift 2 ;;
    --strict)  STRICT="1";     shift 1 ;;
    *) shift 1 ;;
  esac
done
[ -n "$PROF" ] || PROF=wds
case "$PROF" in wds|ap) : ;; *) PROF=wds ;; esac
WS="${GITHUB_WORKSPACE:-$(pwd)}"
HERE="$(cd "$(dirname "$0")" && pwd)"
echo "[ztjm-sync-5.4] device=${DEV:-unset} profile=$PROF strict=$STRICT 单包接入（不删模式页）"
# R336 修复：旧写法在 # 注释后写 \ ，反斜杠属于注释内容、不续行，
# 于是 ZTJM_FIRMWARE_PROFILE / ZTJM_STRICT 只赋值不导出，主件收不到（版本戳 profile=unset）。
ZTJM_FIRMWARE_PROFILE="$PROF" \
ZTJM_STRICT="${ZTJM_STRICT:-$STRICT}" \
ZTJM_KERNEL=5.4 \
ZTJM_FILES="${ZTJM_FILES:-$WS/openwrt/files}" \
ZTJM_DEST="${ZTJM_DEST:-$WS/openwrt/ztjm-latest}" \
sh "$HERE/ztjm-install-suite.sh" || exit 1
# 只记默认入口，不删文件：模式页全保留，运行期按 /etc/vs010/role 显隐
mkdir -p "${ZTJM_FILES:-$WS/openwrt/files}/etc"
echo "ZTJM_DEFAULT_ENTRY=$PROF" >> "${ZTJM_FILES:-$WS/openwrt/files}/etc/ztjm-release"
echo "[ztjm-sync-5.4] ✅ profile=$PROF 已写入版本戳；ap.htm/wds.htm/admin.htm 全部保留"
exit 0
