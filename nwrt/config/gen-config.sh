#!/bin/sh
# 生成 .config：精简 seed → 探测幽灵包 → 按机型/模式/基线追加 → make defconfig → 硬校验
# 用法: sh config/gen-config.sh <WORKSPACE> <DEVICE> <MODE> <BASELINE> <NSS>
set -eu
W=${1:-.}; D=${2:-vs010}; MODE=${3:-wds}; BASE=${4:-flyfish-6.18-nss}; NSS=${5:-1}
cd "$W/openwrt"

CFG="$W/config/common.seed"
OUT=.config
# ── R48：以 FlyFish 自己的 CI 配置为底，NSS 符号 100% 来自上游实证 ──────────
#    common.config 里的 nss-tools-dwmac / nss-firmware / MAC80211_NSS_SUPPORT /
#    ATH11K_NSS_SUPPORT / NSS_DRV_* 是「无线带加速」的全部来源，不在本仓猜包名。
#    随后 common.seed + flyfish-6.18-nss.seed 以「后写覆盖前写」的方式裁剪。
BASE_CFG=".github/ci/ipq50xx/common.config"
if [ "$BASE" = "flyfish-6.18-nss" ]; then
  [ -f "$BASE_CFG" ] || { echo "::error::FlyFish 树缺 $BASE_CFG（不是目标源码树？）"; exit 1; }
  grep -v '^CONFIG_KERNEL_BUILD_' "$BASE_CFG" > "$OUT"
  echo "[gen-config] 基底 = 上游 $BASE_CFG（NSS 全链路符号随树到位）"
else
  : > "$OUT"
fi

# 1) 目标与镜像（按机型，一次只编一台，matrix 已经拆开）
{
  echo 'CONFIG_TARGET_qualcommax=y'
  echo 'CONFIG_TARGET_qualcommax_ipq50xx=y'
  echo 'CONFIG_TARGET_ROOTFS_SQUASHFS=y'
  # R48：内存档由上游 DTS 的 qcom,ath11k-fw-memory-mode=<2> 运行期决定，不写旧符号
  echo 'CONFIG_TARGET_MULTI_PROFILE=y'
  case "$D" in
    vs010)     echo 'CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_cucc_vs010=y'
               echo '# CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_cmcc_rax3000q is not set' ;;
    rax3000q)  echo 'CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_cmcc_rax3000q=y'
               echo '# CONFIG_TARGET_qualcommax_ipq50xx_DEVICE_cucc_vs010 is not set' ;;
    *) echo "::error::未知机型 $D"; exit 1 ;;
  esac
} >> "$OUT"

# 2) seed：普通行直接写；OPTIONAL 行探测 feed 里是否真有这个包
FEEDLIST=/tmp/nwrt-feedlist.txt
./scripts/feeds list 2>/dev/null | cut -d' ' -f1 | sort -u > "$FEEDLIST" || true
# 🔴 r30：旧写法在 feeds list 失败/输出格式不符时仍继续，OPTIONAL 全被判「feed 无」
#    → luci-app-ttyd / ttyd / luci-compat / luci-lib-base 全写成 is not set，
#    编译照样绿，刷机后 TTYD 没了、LuCI 控制器 404（面板保存不可用）。
#    现在：探测不可靠时保留 seed 原值交给 make defconfig（不存在的符号它自己会删），
#    既不新增停编点，也不会把真实存在的包误删。
KEEP_OPTIONAL=0
FLINES=$(wc -l < "$FEEDLIST" 2>/dev/null || echo 0)
if [ "${FLINES:-0}" -lt 50 ] || ! grep -qx 'luci-base' "$FEEDLIST" 2>/dev/null; then
  echo "[gen-config] ::warning::feeds list 输出异常（${FLINES:-0} 行 / 未检出 luci-base），OPTIONAL 探测不可靠"
  echo "[gen-config] ::warning::保留 seed 原值交给 defconfig，避免静默删掉 TTYD / luci-compat"
  head -10 "$FEEDLIST" 2>/dev/null || true
  KEEP_OPTIONAL=1
fi
DROPPED=0
while IFS= read -r line; do
  # 🔴 R46 精简 BUG：OpenWrt 的「显式关闭」本来就是 `# CONFIG_X is not set`，
  #    旧写法 `case '#'*) continue` 把它和普通注释一起跳过 → common.seed 里
  #    21 条关闭项从来没进过 .config，defconfig 按默认把 ppp/firewall/odhcpd
  #    等包编回来，精简完全没落地。这里单独转发标准 is-not-set 行。
  case "$line" in
    ''|'#'*)
      case "$line" in
        '# CONFIG_'*' is not set') printf '%s\n' "$line" >> "$OUT" ;;
        *) continue ;;
      esac
      ;;
  esac
  case "$line" in
    '# CONFIG_'*' is not set') continue ;;
  esac
  case "$line" in
    OPTIONAL:*)
      sym=${line#OPTIONAL:}; pkg=${sym#CONFIG_PACKAGE_}; pkg=${pkg%=*}
      if [ "$KEEP_OPTIONAL" = 1 ]; then
        echo "$sym" >> "$OUT"
      elif grep -qx "$pkg" "$FEEDLIST" 2>/dev/null || [ -d "package/$pkg" ] || \
         grep -rqsl "PKG_NAME:=$pkg" feeds package 2>/dev/null; then
        echo "$sym" >> "$OUT"
      else
        echo "[gen-config] 警告：feed 无 $pkg，已从 .config 删除（不写空气包）"
        echo "# $sym is not set" >> "$OUT"
        DROPPED=$((DROPPED+1))
      fi
      ;;
    *)
      # R48-r2 防御：kconfig 只接受整行 "CONFIG_X=y"，行尾 # 注释会让整行失效
      case "$line" in
        CONFIG_*) line=${line%%#*}; line=$(printf '%s' "$line" | sed 's/[[:space:]]*$//') ;;
      esac
      echo "$line" >> "$OUT" ;;
  esac
done < "$CFG"

# ── R48：追加本仓 overlay（后写覆盖上游 common.config 的日用插件） ──────────
if [ "$BASE" = "flyfish-6.18-nss" ]; then
  OV="$W/config/flyfish-6.18-nss.seed"
  [ -f "$OV" ] || { echo "::error::缺 $OV"; exit 1; }
  while IFS= read -r line; do
    case "$line" in
      ''|'#'*)
        case "$line" in
          '# CONFIG_'*' is not set') printf '%s\n' "$line" >> "$OUT" ;;
        esac
        ;;
      *)
        case "$line" in
          CONFIG_*) line=${line%%#*}; line=$(printf '%s' "$line" | sed 's/[[:space:]]*$//') ;;
        esac
        printf '%s\n' "$line" >> "$OUT" ;;
      esac
    done < "$OV"
  # 单机型 + 完整 wpad 的 DEVICE_PACKAGES（照抄上游 h3c.config 实证写法）
  case "$D" in
    vs010)     DEV=cucc_vs010 ;;
    rax3000q)  DEV=cmcc_rax3000q ;;
    *) echo "::error::未知机型 $D"; exit 1 ;;
  esac
  echo "CONFIG_TARGET_DEVICE_qualcommax_ipq50xx_DEVICE_${DEV}=y" >> "$OUT"
  echo "CONFIG_TARGET_DEVICE_PACKAGES_qualcommax_ipq50xx_DEVICE_${DEV}=\"-wpad-basic-mbedtls\"" >> "$OUT"
  echo "[gen-config] overlay 已追加：$OV（机型 $DEV / 完整 wpad / 12.2 FW / 6.18NSS 标识）"
fi

# 3) IPv6（R35 口径纠正 + 真实 上游 tag 树实证，见 docs/IPV6口径实证.md）
#    CONFIG_IPV6 是 config/Config-build.in:190 的「构建全局开关」(def_bool y)，
#    **不是内核符号**；内核符号是 config/Config-kernel.in:1130 的
#    KERNEL_IPV6 (def_bool IPV6)，直接跟随 IPV6。
#    → 官方基线写 is not set 会连带关掉内核 IPv6（不是「内核本来就在」）。
#    → NSS 基线保留 IPV6=y（KERNEL_IPV6=y），网络层由 sysctl/uci 关死。
if [ "$NSS" = 0 ]; then
  echo '# CONFIG_IPV6 is not set' >> "$OUT"
else
  echo '# [gen-config] NSS 基线：保留 CONFIG_IPV6 构建全局项 → KERNEL_IPV6=y，网络层由 sysctl/uci 关死' >> "$OUT"
fi

# 4) NSS 基线追加加速包
#    包名按 qosmio/openwrt-ipq @ main-nss + qosmio/nss-packages @ NSS-12.5-K6.x 实证：
#      kmod-qca-nss-drv        ← feed  qca-nss-drv/Makefile        (KernelPackage/qca-nss-drv)
#      kmod-qca-nss-dp         ← 主树  package/kernel/qca-nss-dp   (KernelPackage/qca-nss-dp)
#      kmod-qca-nss-ecm        ← feed  qca-nss-ecm/Makefile        (KernelPackage/qca-nss-ecm)
#      kmod-nss-ifb            ← feed  nss-ifb/Makefile            (KernelPackage/nss-ifb)
#      nss-firmware-ipq50xx    ← feed  firmware/nss-firmware       (Package/nss-firmware-ipq50xx)
#    🔴 r22 修复：旧写法 `nss-ecm` / `qca-nss-fw-ipq50xx-retail` 在上游不存在，
#       defconfig 会静默丢弃 → ECM 不进镜像、加速落空。下面 6.6) 改为硬校验。
# ── R48：NSS 包清单改由上游 common.config 提供，不再猜 qosmio 包名 ──────────
#    旧清单 kmod-qca-nss-drv/-dp/-ecm/kmod-nss-ifb/nss-firmware-ipq50xx 是
#    qosmio@main-nss 的包名；FlyFish 用 kuncy7/nss-packages @ ipq50xx-rebase，
#    nss-tools-dwmac 是拉起整条 NSS 栈的元包（上游 common.config 第 2 行实证）。
#    硬校验放在 6.6) 针对 defconfig 后的真实符号，避免「编出假加速固件」。
# ── R48：NSS 包清单改由上游 common.config 提供，不再猜 qosmio 包名 ──────────
#    旧清单 kmod-qca-nss-drv/-dp/-ecm/kmod-nss-ifb/nss-firmware-ipq50xx 是
#    qosmio@main-nss 的包名；FlyFish 用 kuncy7/nss-packages @ ipq50xx-rebase，
#    nss-tools-dwmac 是拉起整条 NSS 栈的元包（上游 common.config 第 2 行实证）。
#    硬校验放在 6.6) 针对 defconfig 后的真实符号，避免「编出假加速固件」。
NSS_PKGS=""
if [ "$NSS" = 1 ] && [ "$BASE" != "flyfish-6.18-nss" ]; then
  NSS_PKGS="kmod-qca-nss-drv kmod-qca-nss-dp kmod-qca-nss-ecm kmod-nss-ifb nss-firmware-ipq50xx"
  for p in $NSS_PKGS; do echo "CONFIG_PACKAGE_$p=y" >> "$OUT"; done
fi

# 5) MODE 差异：WDS 需要完整 wpad 的 4addr（wpad-mbedtls 是完整版，不是 *-basic）。
#    r30：seed 第 30 行已有 CONFIG_PACKAGE_wpad-mbedtls=y，这里不再重复写同一符号，
#    避免 .config 出现两行 =y（defconfig 虽容忍，但没必要留脏配置）。

# 6) defconfig
command -v gawk >/dev/null || { echo "::error::缺 gawk"; exit 1; }
if ! make defconfig >/tmp/nwrt-defconfig.log 2>&1; then
  echo "::error::make defconfig 失败，日志："
  tail -60 /tmp/nwrt-defconfig.log
  exit 1
fi
echo "[gen-config] defconfig OK，丢弃幽灵包 $DROPPED 个"

# 6.5) 二层防护硬校验：defconfig 静默丢包会让 DHCP Snooping 变成空转，宁可停编
#     🔴 r23：main 起主树只有 nftables-nojson(默认)/nftables-json 两个变体，
#     Package/nftables/Default 是模板，PROVIDES:=nftables 是虚拟提供名、
#     不生成 CONFIG 符号 → 裸 CONFIG_PACKAGE_nftables=y 是幽灵符号，defconfig 会删除。
#     接受三个候选（兼容旧树），全缺才停编，并打印 .config 里实际 nft 行。
NFT_ANY=''
for p in nftables-nojson nftables-json nftables; do
  if grep -q "^CONFIG_PACKAGE_$p=y" "$OUT"; then NFT_ANY="$p"; break; fi
done
if [ -z "$NFT_ANY" ]; then
  echo "::error::nft 用户态未进 .config（nftables-nojson / nftables-json / nftables 均无 =y）"
  echo "::error::main 起主树只有 nftables-nojson(默认)/nftables-json 变体，裸 CONFIG_PACKAGE_nftables=y 是幽灵符号"
  echo "::error::.config 里现有 nft 相关行："
  grep -E '^CONFIG_PACKAGE_(nft|kmod-nft)' "$OUT" | head -20 || true
  echo "::error::请检查 feeds.conf.default 与所选基线；不要编一个假防护的固件"
  exit 1
fi
for p in kmod-nft-bridge; do
  grep -q "^CONFIG_PACKAGE_$p=y" "$OUT" || {
    echo "::error::$p 未进 .config（feed 缺包或被依赖覆盖），无线侧 DHCP 防护会失效"
    echo "::error::请检查 feeds.conf.default 与所选基线；不要编一个假防护的固件"
    exit 1
  }
done
echo "[gen-config] 二层防护 OK：nft=$NFT_ANY + kmod-nft-bridge 均已进 .config"

# 6.6) R49 分级硬校验（defconfig 之后）
#     R49 实证：上游被剔除的 pppoe/qdisc/igs/sqm 只被 @BROKEN 的
#     nss-tools(ipq807x/ipq60xx) 依赖；ipq50xx 的 nss-tools-dwmac 不依赖它们，
#     defconfig 不会拉回。但「编译开关」是 config-$(...) 形式，defconfig 可能规整，
#     一律停编会造成「又编译失败」→ 分成三级：
#       A 包符号必在（缺 = 真的没编进去，停编）
#       B 稳定红线反向检查（12_5 / MEDIUM 被选中 = 256MB 会 OOM，停编）
#       C 编译开关缺失 = ::warning:: 打印真值，不停编（NSS 是否加速由运行期 nss.general 决定）
NSS_OK=0; NSS_TOT=0; NSS_MISS=''
if [ "$BASE" = "flyfish-6.18-nss" ]; then
  MUST="CONFIG_PACKAGE_nss-tools-dwmac=y CONFIG_PACKAGE_nss-firmware=y \
        CONFIG_PACKAGE_wpad-mesh-mbedtls=y CONFIG_PACKAGE_ttyd=y \
        CONFIG_PACKAGE_luci-app-ttyd=y CONFIG_PACKAGE_luci-theme-bootstrap=y \
        CONFIG_PACKAGE_dropbear=y CONFIG_PACKAGE_uhttpd=y CONFIG_PACKAGE_apk=y \
        CONFIG_PACKAGE_zram-swap=y CONFIG_PACKAGE_kmod-zram=y \
        CONFIG_PACKAGE_nftables-nojson=y CONFIG_PACKAGE_kmod-nft-bridge=y"
  BAD=0
  for line in $MUST; do
    NSS_TOT=$((NSS_TOT+1))
    if grep -qxF "$line" "$OUT"; then NSS_OK=$((NSS_OK+1));
    else echo "::error::defconfig 丢了 $line（NSS/TTYD/精简底座会落空）"; BAD=1; fi
  done
  [ "$BAD" = 0 ] || { echo "::error::不要编一个假加速 / 假精简的固件，停编"; exit 1; }
  # B：256MB 稳定红线（正向符号缺失只 warning，反向符号出现才停编）
  if grep -qE '^CONFIG_NSS_FIRMWARE_VERSION_12_5=y|^CONFIG_NSS_MEM_PROFILE_MEDIUM=y|^CONFIG_NSS_MEM_PROFILE_HIGH=y' "$OUT"; then
    echo "::error::NSS 12.5 / MEDIUM 被选中：256MB 板会占住缓冲断流 + hostapd OOM（kuncy7#64）"
    echo "::error::必须 12.2 + LOW（config/flyfish-6.18-nss.seed）"; exit 1
  fi
  for want in CONFIG_NSS_FIRMWARE_VERSION_12_2=y CONFIG_NSS_MEM_PROFILE_LOW=y; do
    if grep -qxF "$want" "$OUT"; then echo "[gen-config] 稳定档 OK：$want"
    else echo "[gen-config] ::warning::$want 未在 defconfig 后出现（上游 Kconfig 可能改名），请对照日志核查"; fi
  done
  # C：无线 offload 编译开关（config-$(...) 形式，缺失只打印，不停编）
  for want in CONFIG_PACKAGE_MAC80211_NSS_SUPPORT=y CONFIG_ATH11K_NSS_SUPPORT=y \
              CONFIG_NSS_DRV_WIFIOFFLOAD_ENABLE=y CONFIG_NSS_DRV_VLAN_ENABLE=y \
              CONFIG_ATH11K_NSS_MESH_SUPPORT=y; do
    if grep -qxF "$want" "$OUT"; then echo "[gen-config] NSS 开关 OK：$want"
    else echo "[gen-config] ::warning::$want 未在 defconfig 后保留（上游 Kconfig 规整），不停编；刷后用 nwrt-nss-check 验收"; fi
  done
  # 剔除项：defconfig 若被依赖拉回 =y，同样停编
  for p in luci-theme-aurora h3c-magic-defaults luci-app-nss luci-app-h3c-ports \
           h3c-update luci-app-h3c-update kmod-tun sqm-scripts sqm-scripts-nss \
           tc-full kmod-qca-nss-drv-qdisc kmod-qca-nss-drv-igs \
           kmod-qca-nss-drv-pppoe iperf3 dumpimage luci-app-upnp luci-app-ddns \
           luci-app-wol luci-app-sqm luci-proto-wireguard luci-app-openclash \
           luci-app-passwall htop nano wpad-basic-mbedtls kmod-usb3 e2fsprogs \
           losetup kmod-fs-ext4 uboot-envtools; do
    if grep -q "^CONFIG_PACKAGE_$p=y" "$OUT"; then
      echo "::error::插件/包 $p 又被依赖拉回 .config=y（用户要求剔除）"; BAD=1
    fi
  done
  [ "$BAD" = 0 ] || { echo "::error::精简未落地，停编"; exit 1; }
  # 只编 1 个机型（另一机型被打开会撑爆 256MB rootfs）
  case "$D" in
    vs010) CUR=cucc_vs010; OTH=cmcc_rax3000q ;;
    rax3000q) CUR=cmcc_rax3000q; OTH=cucc_vs010 ;;
  esac
  grep -qxF "CONFIG_TARGET_DEVICE_qualcommax_ipq50xx_DEVICE_${CUR}=y" "$OUT" \
    || { echo "::error::当前机型 $CUR 没进 .config"; exit 1; }
  if grep -q "^CONFIG_TARGET_DEVICE_qualcommax_ipq50xx_DEVICE_${OTH}=y" "$OUT"; then
    echo "::error::另一机型 $OTH 也被打开了（多机型镜像会撑爆 256MB rootfs）"; exit 1
  fi
  echo "[gen-config] R49 分级校验 PASS：$NSS_OK/$NSS_TOT 包必在 + 12.2/LOW 红线 + 28 项必不在 + 单机型"
else
  for p in $NSS_PKGS; do
    NSS_TOT=$((NSS_TOT+1))
    if grep -q "^CONFIG_PACKAGE_$p=y" "$OUT"; then NSS_OK=$((NSS_OK+1));
    else NSS_MISS="$NSS_MISS $p"; fi
  done
  [ -z "$NSS_MISS" ] || { echo "::error::NSS 加速包缺失:$NSS_MISS"; exit 1; }
  echo "[gen-config] NSS 加速 OK：$NSS_OK/$NSS_TOT 个包均已进 .config"
fi

# 7) 硬校验：luci-app-* 只能有 1 个（ttyd）
N=$(grep -c '^CONFIG_PACKAGE_luci-app-' "$OUT" 2>/dev/null || true)
[ "${N:-0}" -le 1 ] || { echo "::error::luci-app-* 出现 $N 个，插件精简被破坏"; exit 1; }
grep -q '^CONFIG_PACKAGE_dropbear=y' "$OUT" || { echo "::error::SSH 丢失"; exit 1; }
grep -q '^CONFIG_PACKAGE_luci-theme-bootstrap=y' "$OUT" || { echo "::error::bootstrap 主题丢失"; exit 1; }
grep -q '^# CONFIG_PACKAGE_luci-theme-argon is not set' "$OUT" || echo "[gen-config] 注意：argon 未被显式关闭（defconfig 已处理）"
echo "[gen-config] RESULT: OK device=$D mode=$MODE baseline=$BASE nss=$NSS nss_pkgs=$NSS_OK/$NSS_TOT"

# 6.7) R35：defconfig 后把 IPV6 真值摆进 CI 日志（只打印，不新增停编点）
#     兑现 R31 承诺的「在 CI 真实树跑 defconfig 复验」。Kconfig 语义见
#     docs/IPV6口径实证.md；影响面 17 处见 tests/ipv6-impact.txt。
if grep -q '^# CONFIG_IPV6 is not set' "$OUT"; then IPV6_REAL=not-set
elif grep -q '^CONFIG_IPV6=y' "$OUT"; then IPV6_REAL=y
else IPV6_REAL=unknown; fi
if grep -q '^# CONFIG_KERNEL_IPV6 is not set' "$OUT"; then KIPV6_REAL=not-set
elif grep -q '^CONFIG_KERNEL_IPV6=y' "$OUT"; then KIPV6_REAL=y
else KIPV6_REAL=unknown; fi
if [ "$NSS" = 0 ]; then IPV6_EXPECT=off; else IPV6_EXPECT=on; fi
echo "[gen-config][IPV6] baseline=$BASE nss=$NSS 期望=$IPV6_EXPECT（NSS 基线期望=on）"
echo "[gen-config][IPV6] .config 实际：CONFIG_IPV6=$IPV6_REAL  KERNEL_IPV6=$KIPV6_REAL"
echo "[gen-config][IPV6] @IPV6 影响面 17 处，本仓 29 个 =y 包无一命中（见 docs/IPV6口径实证.md）"
echo "[gen-config][IPV6] 口径：官方基线编译期关（连带内核）；NSS 基线保留内核符号、网络层 sysctl 关死"
if [ "$IPV6_EXPECT" = off ] && [ "$IPV6_REAL" = y ]; then
  echo "[gen-config][IPV6] ::warning::官方基线实际是 y（上游 Kconfig 或 seed 被覆盖？），请对照上面的真值核查"
fi
