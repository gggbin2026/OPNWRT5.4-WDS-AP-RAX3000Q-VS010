#!/bin/sh
# ============================================================
# R325 · 6.18 仓 nwrt/scripts/ci/ztjm-fetch-apk.sh 替换版（保持原调用签名/环境变量）
# ------------------------------------------------------------
# 与 R170 旧版的实质差异：
#   ① want 从 3 个旧包（luci-theme-ap-wds-ztjm / ztjm-rpcd / ztjm-role）
#      改为单包 ztjm-suite（R318 起每内核只发一个大包）；
#   ② 不再按 /releases 自行枚举资产名，改走主题仓 ztjm-latest-fetch.sh 的
#      latest-release.json 固定清单（精确资产名 + sha256 + size，schema=5）；
#   ③ 不拼 tag、不猜版本、不认旧三包名；STRICT=1 缺一拒编（旧版非 STRICT 静默 exit 0）。
# 保留：6.18 业务 .htm→.ut、根级不许有业务 .htm（login.htm 例外）、
#   css/js 双份、静态界面页放 /www/ztjm/、不装 theme 的 uci-defaults、不写 mediaurlbase。
# R339 主题包全责：不写 uci / 不改 .config / 不碰 wireless/mode / 不删模式页；根入口由包内 34 脚本单写。
# ============================================================
set -u
WS="${GITHUB_WORKSPACE:-$(pwd)}"
HERE="$(cd "$(dirname "$0")" && pwd)"
STRICT="${ZTJM_PKG_STRICT:-${ZTJM_STRICT:-1}}"   # R331：默认严格，忘传环境变量也不回退旧皮
echo "[ztjm-fetch-6.18] 单包接入 ztjm-suite（tag=${ZTJM_PKG_TAG:-latest} strict=$STRICT）"
ZTJM_STRICT="$STRICT" \
ZTJM_FILES="${ZTJM_FILES:-$WS/openwrt/files}" \
ZTJM_DEST="${ZTJM_DEST:-$WS/openwrt/ztjm-latest}" \
ZTJM_FIRMWARE_PROFILE="${MODE:-${ZTJM_FIRMWARE_PROFILE:-wds}}" \
sh "$HERE/ztjm-install-suite.sh" || exit 1
echo "[ztjm-fetch-6.18] ✅ 单包落地；.ut 三页 / css+js 双份 / www/ztjm 静态页 / 全部配置齐"
exit 0
