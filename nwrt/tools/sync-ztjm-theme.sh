#!/bin/sh
# ZTJM 主题落地 (5.4 版 · 对齐 6.18 nwrt-sync-ztjm-theme.sh · R183)
# 机制与 6.18 完全一致, 只把内核族/模板格式换成 5.4:
#   - 默认 ZTJM_MODE=vendor: 用仓内自带 sourcebuild/vendor/ztjm-theme/resources-5.4 (零联网, 最稳)
#   - ZTJM_MODE=live: 联网拉主题仓 AP-WDS-ZTJM 的 resources-5.4 (最新)
# 落地: files/www/luci-static/ztjm ; 不写 mediaurlbase (交固件侧 luci-fix/mode-sync 设)
# 防白屏: 5.4 删所有 .ut(ucode模板), 用 ipk 格式; cascade.css 缺则判红
set -eu
# ---- 6.18 同款签名: --device/--profile/--strict (R187) ----
DEV=""; PROF=""; STRICT="0"; ARGS=""
while [ $# -gt 0 ]; do
  case "$1" in
    --device)  DEV="${2:-}";   shift 2 ;;
    --profile) PROF="${2:-}";  shift 2 ;;
    --strict)  STRICT="1";     shift 1 ;;
    *)         ARGS="$ARGS $1"; shift 1 ;;
  esac
done
[ -n "$PROF" ] || PROF=wds
OWD="$(pwd)"
ROOT="$OWD"; [ -d "$ROOT/openwrt" ] && ROOT="$ROOT/openwrt"
VENDOR="$(cd "$(dirname "$0")/../.." && pwd)/vendor/ztjm-theme"
[ -d "$VENDOR/resources-5.4" ] || VENDOR="$ROOT/../sourcebuild/vendor/ztjm-theme"
DEST="$ROOT/files/www/luci-static/ztjm"
REPO="${ZTJM_REPO:-https://github.com/gggbin2026/AP-WDS-ZTJM}"

_cp_tree(){ _s="$1"; _d="$2"; mkdir -p "$_d"; for _f in "$_s"/*; do [ -e "$_f" ] || [ -L "$_f" ] || continue; _b=$(basename "$_f"); if [ -d "$_f" ]; then _cp_tree "$_f" "$_d/$_b"; else cp -f "$_f" "$_d/$_b"; fi; done; }
_flatten(){ [ -f "$1/cascade.css" ] && return 0; for _r in "$1"/resources/luci-static/ztjm "$1"/luci-static/ztjm; do [ -f "$_r/cascade.css" ] && { _cp_tree "$_r" "$1"; return 0; }; done; find "$1" -name cascade.css -exec dirname {} \; 2>/dev/null | head -1 | while IFS= read -r _c; do [ -n "$_c" ] && [ "$_c" != "$1" ] && _cp_tree "$_c" "$1"; done; return 0; }

# 5.4 固定内核族
FAM=5.4; FMT=ipk
mkdir -p "$DEST"

if [ "${ZTJM_MODE:-vendor}" = "live" ]; then
  echo "[ztjm] live模式: 联网拉最新 resources-$FAM  来源=$REPO"
  T="$(mktemp -d)"; B=""
  for b in main master; do
    curl -fsSL --max-time 120 -o "$T/t.tgz" "$REPO/archive/refs/heads/$b.tar.gz" && break
  done
  if [ -s "$T/t.tgz" ] && tar xzf "$T/t.tgz" -C "$T" 2>/dev/null; then
    B="$(find "$T" -maxdepth 3 -type d -name "resources-$FAM" 2>/dev/null | head -1)"
    [ -n "$B" ] && cp -r "$B/." "$DEST/" && echo "[ztjm] 联网取到 resources-$FAM"
  fi
  rm -rf "$T"
  [ -f "$DEST/cascade.css" ] || { echo "[ztjm] 联网未取到, 回退仓内自带包"; _cp_tree "$VENDOR/resources-$FAM" "$DEST"; }
else
  echo "[ztjm] vendor模式: 用仓内自带包 resources-$FAM (零联网)"
  _cp_tree "$VENDOR/resources-$FAM" "$DEST"; _flatten "$DEST"
fi

# 5.4 防白屏: 删所有 .ut (ucode模板是6.x的, 5.4混进去会白屏)
find "$DEST" -maxdepth 1 -name '*.ut' -delete
_flatten "$DEST"; rm -rf "$DEST/resources"

# 硬断言
[ -f "$DEST/cascade.css" ] || { echo "::error::[ztjm] cascade.css缺失,主题不完整(白屏风险)"; exit 1; }
[ -f "$DEST/login.htm" ] || echo "::warning::[ztjm] login.htm缺失,登录页可能异常"
BAD="$(find "$DEST" -maxdepth 1 -name '*.ut' | head -1)"
[ -z "$BAD" ] || { echo "::error::[ztjm] 5.4混入ucode模板$BAD,会白屏"; exit 1; }

# 版本戳
SZ="$(du -sk "$DEST"|cut -f1)"; NB="$(du -sb "$DEST"|cut -f1)"; NF="$(find "$DEST" -type f|wc -l)"
{ echo "ZTJM_KERNEL=$FAM"; echo "ZTJM_LINUX_FULL=5.4.164"; echo "ZTJM_PKG_FMT=$FMT"
  echo "ZTJM_THEME_SIZE_KB=$SZ"; echo "ZTJM_THEME_SIZE_BYTES=$NB"; echo "ZTJM_THEME_FILES=$NF"
  echo "ZTJM_THEME_VER=1.0.1"; echo "ZTJM_FIRMWARE_VARIANT=VS010-5.4"
  echo "ZTJM_SOURCE=${ZTJM_MODE:-vendor}"; echo "ZTJM_REPO=$REPO"
  echo "ZTJM_NOTE=不写mediaurlbase,由luci-fix/mode-sync设(/luci-static/ztjm)"
} > "$DEST/.ztjm-kernel"
mkdir -p "$ROOT/files/etc"; cp "$DEST/.ztjm-kernel" "$ROOT/files/etc/ztjm-release"
echo "[ztjm] ✅ 已就位:$DEST (kernel=$FAM fmt=$FMT size=${SZ}KB files=$NF src=${ZTJM_MODE:-vendor})"
echo "[ztjm] 主题来源(唯一): $REPO"

# ---- 6.18 同款: 按 profile 保留对应界面页(AP删wds.htm / WDS删ap.htm) ----
if [ -n "$PROF" ]; then
  case "$PROF" in
    ap)  rm -f "$DEST/wds.htm" "$DEST/wds.ut" 2>/dev/null || true ;;
    wds) rm -f "$DEST/ap.htm" "$DEST/ap.ut" 2>/dev/null || true ;;
  esac
  echo "[ztjm] profile=$PROF 界面页已取舍"
fi
if [ "$STRICT" = "1" ] && [ ! -f "$DEST/cascade.css" ]; then
  echo "::error::[ztjm] strict模式: cascade.css缺失,防白屏拒编"; exit 1
fi
