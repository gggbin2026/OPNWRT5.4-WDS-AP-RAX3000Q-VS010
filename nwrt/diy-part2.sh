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
# ★ R192: ZTJM 主题仓安装包在编译期解包进 files/, 会带 3 个 uci-defaults
#   (主题切换 mediaurlbase / 三按钮 / 取数)。它们不是"官方无线/驱动/配置",
#   用精确白名单放行; 其它任何 uci-defaults 仍然判红, 护栏不松。
if [ -d files/etc/uci-defaults ]; then
  for f in files/etc/uci-defaults/*; do
    [ -e "$f" ] || continue
    case "$(basename "$f")" in
      30_luci-theme-ap-wds-ztjm|30_ztjm-role|30_ztjm-rpcd|31_ztjm-plugin-policy) : ;;
      *) echo "::error::files/etc/uci-defaults 含非 ZTJM 项: $(basename "$f")"; exit 1 ;;
    esac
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
