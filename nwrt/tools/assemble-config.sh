#!/bin/bash
# ============================================================
# assemble-config.sh —— 编译模式参考 6.18仓 nwrt/scripts/ci/assemble-config.sh (R162)
# 6.18: build.yml 调 --device/--profile/--image, 适配层翻译成 gen-config.sh 位置参数
# 5.4 : 同样签名, 翻译成"选哪份 .config.<机型>" + 模式取舍(variant/*.exclude)
# 好处: workflow 与定制层解耦, 换 .config 不用改 workflow (6.18 同款模式)
# ============================================================
set -uo pipefail
DEVICE=""; PROFILE=""; IMAGE="both"; STRICT="0"
while [ $# -gt 0 ]; do
  case "$1" in
    --device)   DEVICE="${2:-}";   shift 2 ;;
    --profile)  PROFILE="${2:-}";  shift 2 ;;
    --image)    IMAGE="${2:-both}"; shift 2 ;;
    --strict)   STRICT="1";        shift 1 ;;
    *) echo "[assemble] ::warning::未知参数 $1，忽略"; shift 1 ;;
  esac
done
WS="${GITHUB_WORKSPACE:-$(pwd)}"                 # 仓根(workflow注入, 软链不迷路)
SB="$WS/nwrt"                                    # 6.18 同款定制层
[ -d "$SB" ] || SB="$WS/sourcebuild"                 # 兼容旧 Bridge 软链
OPENWRT="${OPENWRT_DIR:-$WS/openwrt}"
log(){ echo "[assemble] $*"; }; die(){ echo "::error::[assemble] $*"; exit 1; }

# ---- 机型映射: workflow短名 → .config 后缀/device id (同6.18适配层思路) ----
case "$DEVICE" in
  vs010)       CFG=.config.vs010;       DID=cucc_vs010 ;;
  rax3000q)    CFG=.config.rax3000q;    DID=cmcc_rax3000q ;;
  mr3000d-ci)  CFG=.config.3000d-ci;    DID=cmcc_mr3000d-ci ;;
  "") die "未指定 --device" ;;
  *)  log "::warning::未知机型 $DEVICE，回退 vs010"; CFG=.config.vs010; DID=cucc_vs010 ;;
esac
case "$PROFILE" in wds|ap) : ;; "") PROFILE=wds; log "未指定 --profile，默认 wds" ;; *) PROFILE=wds ;; esac
log "device=$DEVICE($DID) profile=$PROFILE image=$IMAGE"
log "sourcebuild=$SB  openwrt=$OPENWRT"

[ -f "$SB/$CFG" ] || die "缺 $CFG（资产包未传全）"
[ -f "$OPENWRT/Makefile" ] || die "缺上游源码树 $OPENWRT/Makefile"

# ---- 装 .config (5.4 是完整 defconfig, 不像6.18用seed/fragment拼) ----
cp -f "$SB/$CFG" "$OPENWRT/.config"
log "已装 $CFG ($(stat -c%s "$SB/$CFG") B)"

# ---- 主题注册(对齐6.18 theme-ztjm.fragment / CONFIG_PACKAGE_luci-theme-ztjm=y) ----
# 5.4 主题是静态直装(vendor), 不编 luci-theme-ztjm 包; 仅保证 LuCI 基础在
grep -q '^CONFIG_PACKAGE_luci=y' "$OPENWRT/.config" || echo 'CONFIG_PACKAGE_luci=y' >> "$OPENWRT/.config"
log "LuCI 基础已确认"

# ---- 模式取舍(AP/WDS 差异, 同6.18 wds-ap.fragment 的口径) ----
EX="$SB/variant/${PROFILE}.exclude"
if [ -f "$EX" ]; then
  log "模式取舍清单: $EX ($(wc -l < "$EX") 项)"
  # files/ 装配树里删掉该模式排除的页面
  while IFS= read -r rel; do
    [ -z "$rel" ] || [ "${rel#\#}" != "$rel" ] && continue
    rm -f "$OPENWRT/files/$rel" 2>/dev/null || true
  done < "$EX"
fi
( cd "$OPENWRT" && make defconfig >/dev/null 2>&1 ) || log "::warning::make defconfig 非0, 编译步会重试"
log "✅ .config 就绪 ($DEVICE/$PROFILE)"
