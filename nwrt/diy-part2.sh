#!/bin/sh
# DIY part 2：.config 与 files/ 已就位之后执行（在 openwrt/ 下）。
set -eu
echo "[diy-p2] 源码编译线配置核对"

# 🔴 安全网：files 大法里绝不放官方无线/驱动/配置目录（由编译期包提供）
for k in lib/firmware lib/modules etc/board.d etc/config/network etc/config/wireless; do
  [ ! -e "files/$k" ] || { echo "::error::files/ 含禁止路径 $k"; exit 1; }
done
# ★ R203: 主题仓 ztjm-role 的 Makefile install 段还会装 31_ztjm-plugin-policy
#   (R309/R310 插件管控唯一设置源, 主题仓配置优先), 主路径 ipk 成功时必带。
#   旧白名单只有 3 项 → ipk 可达即判红拒编, 属跨仓契约断裂, 这里精确放行第 4 项;
#   其它任何 uci-defaults 仍然判红, 护栏不松。
# ★ R208: 兼容主题仓独立中文包形态(32_ztjm-i18n-zh-cn); 单包合体口径不用它。
# ★ R205: 主题仓 R311 又新增第 5 个 uci-defaults(32_ztjm-version-adapt, 跨版本运行期
#   适配探测)。固定白名单扩到 5 项; 并支持 files/etc/ztjm/uci-defaults.allow ——
#   由 install-ztjm-pkgs.sh 从【主题仓 Makefile install 段】自动推导, 主题仓以后再加
#   第 6/第 7 个收敛脚本也自动放行, 不必每轮手工改这里。
#   动态项做严格格式校验(只允许 NN_ztjm-* / 30_luci-theme-ap-wds-ztjm), 防止被绕过。
#   其它任何 uci-defaults 仍然判红, 护栏不松。
ALLOW=files/etc/ztjm/uci-defaults.allow
is_allowed(){
  case "$1" in
    30_luci-theme-ap-wds-ztjm|30_ztjm-role|30_ztjm-rpcd|31_ztjm-plugin-policy|32_ztjm-version-adapt|32_ztjm-i18n-zh-cn) return 0 ;;
  esac
  [ -s "$ALLOW" ] || return 1
  case "$1" in
    [0-9][0-9]_ztjm-*|30_luci-theme-ap-wds-ztjm) : ;; *) return 1 ;;
  esac
  while IFS= read -r a; do
    a="${a%%#*}"; a="$(echo "$a" | tr -d '\r\n ' )"
    [ -n "$a" ] && [ "$a" = "$1" ] && return 0
  done < "$ALLOW"
  return 1
}
if [ -d files/etc/uci-defaults ]; then
  for f in files/etc/uci-defaults/*; do
    [ -e "$f" ] || continue
    is_allowed "$(basename "$f")" || { echo "::error::files/etc/uci-defaults 含非 ZTJM 项: $(basename "$f")"; exit 1; }
  done
fi

# 记录当前配置要点（日志简洁）
grep -E '^CONFIG_TARGET_PROFILE|^CONFIG_LINUX_5_4|^CONFIG_PACKAGE_(kmod-ath11k|luci-theme-argon|luci-app-ttyd|ttyd|ethtool|swconfig)=' .config \
  | sed 's/^/[cfg] /' || true
echo "[cfg] R198 单一主题: ZTJM 由主题仓安装包编译期拉入, 不编 Argon/UBNT 皮"
echo "[cfg] 常驻守护：仅 vs010-tick（NTP/Snooping/WDS 分频）"
echo "[cfg] 内存：关 autoreboot / firewall 菜单 / bootstrap / odhcpd-ipv6only / dnsmasq 冗余特性"

# ── r25 验收标准（以后每版都按此自检，见 STANDARDS.md）────────────────
for k in CONFIG_PACKAGE_dropbear=y CONFIG_PACKAGE_ttyd=y CONFIG_PACKAGE_luci-app-ttyd=y \
         CONFIG_PACKAGE_ethtool=y CONFIG_PACKAGE_swconfig=y \
         CONFIG_PACKAGE_kmod-ath11k=y CONFIG_PACKAGE_kmod-qca-nss-dp=y; do
  grep -Fxq "$k" .config || { echo "::error::[STANDARDS] 缺必备项 $k（SSH/串口/TTYD/速率/无线）"; exit 1; }
done
grep -Fxq '# CONFIG_PACKAGE_autocore-arm is not set' .config \
  || { echo "::error::[STANDARDS] autocore-arm 未关，内存不达标"; exit 1; }
echo "[STANDARDS] OK  SSH(dropbear) + 串口(ttyMSM0) + TTYD + 速率 + 无线 + 低内存"

# ── r29.4：编译期物理删除 PPP / IPv6 协议包（在 make defconfig 之前）──
W="${GITHUB_WORKSPACE:-$(cd .. && pwd)}/sourcebuild"
[ -f "$W/tools/strip-protocols.sh" ] || { echo "::error::缺 strip-protocols.sh"; exit 1; }
sh "$W/tools/strip-protocols.sh"
# ── r29.5：保守裁内核 L3 协议（必须在 make defconfig 之前改 target/linux/config-5.4*）──
[ -f "$W/tools/slim-kernel.sh" ] || { echo "::error::缺 slim-kernel.sh"; exit 1; }
sh "$W/tools/slim-kernel.sh"
# ── r29.65an：开机硬前提（5.4.164 主线 UBI 不自动建 ubiblock）──────────
# 仓库 DTS 是 FROZEN54 冻结基线，只在已注入的源码树副本上追加 ubi.block=0,1。
[ -f "$W/tools/ensure-ubi-boot.py" ] || { echo "::error::缺 ensure-ubi-boot.py"; exit 1; }
python3 "$W/tools/ensure-ubi-boot.py" --root .

# ★ r29.65aw · 三机型各自专用：DTS/BDF 已由 diy-part1 按机型注入；
#   这里只在【编译期副本】上做 ART / LED 名 / 一次性 prime，仓库冻结文件零改动。
[ -f "$W/tools/apply-per-board-runtime.py" ] || { echo "::error::缺 apply-per-board-runtime.py"; exit 1; }
python3 "$W/tools/apply-per-board-runtime.py" .

echo "[diy-p2] ✅ 完成"
