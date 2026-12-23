#!/bin/sh
# R222/R231/R237 · 产物命名定版：<机型>+5.4+<系统版本>+<定版号>+<大小标识>-UBOOT.ubi / -SYS.ubi
#   机型     rax3000q / vs010 / mr3000d-ci （放在内核段之前，用户 R222 口径）
#   内核     5.4（本仓固定，不写 5.4.164 等细版本）
#   系统版本 24.10（用户态口径：opkg + ipk + Lua LuCI，主题仓 R346 实证；不是官方 24.10 发行版内核）
#   定版号   R237（版本段固定 24.10+R237；本仓修订轮次不进文件名）；主题包版本不进文件名，见 ztjm-pkgs-release / 下载页
#   大小标识 UBOOT 刷机包实际字节换算 MB（一位小数，如 8.3MB）；SYS 共用同一 TAG
# 一机型恰好两包 + SHA256SUMS；不分 AP/WDS 双固件（模式由主题包界面选）。
#
# R231（修 #18 刷机卡 Waiting for root device）：不再 `find | sort | head -1` 盲选。
#   上游 R1 树没有 cucc_vs010 / cmcc_mr3000d-ci 的 device 定义，make defconfig 会把
#   CONFIG_TARGET_PROFILE 回落到 cmcc_rax3000q → 三个 job 编出的 nand-factory.ubi
#   内 FIT 的 fdt 都是 ipq5000-rax3000q.dtb（Machine model: CMCC RAX3000Q），
#   旧脚本按 matrix 贴名出货，刷到 VS010 上 root=/dev/ubiblock0_1 起不来。
#   现在按【镜像内容】断言：factory 产物必须含本机型 model / FIT fdt description，
#   恰好 1 个；一个都没有 = 编错机型（检查 stage-local-devices.py 注入与
#   config/.config.<机型> 的 CONFIG_TARGET_PROFILE），直接判红，绝不贴错名出货。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
DEV="${1:-}"; STAMP="${2:-$(date -u +%Y%m%d-%H%M%S)}"
SYSVER="${4:-24.10}"   # 系统/用户态版本口径（5.4 QSDK 内核 + 24.10 opkg/ipk/Lua LuCI）
VER="${3:-R237}"    # 本仓定版号（固定版本段；R237 起不再停留在 R222，修订轮次不进文件名）
case "$DEV" in cucc_vs010) M=vs010; MODEL='CUCC VS010' ;;
             cmcc_mr3000d-ci) M=mr3000d-ci; MODEL='CMCC MR3000D-CI' ;;
             cmcc_rax3000q) M=rax3000q; MODEL='CMCC RAX3000Q' ;;
             *) echo "::error::[art] 未知机型 $DEV"; exit 1 ;; esac
DESC="ARM OpenWrt $DEV device tree blob"
cd "$WS/openwrt/bin/targets" || { echo "::error::缺 bin/targets"; exit 1; }
CANDS="$(find . -type f \( -name '*nand-factory.ubi' -o -name '*-factory.bin' \) | sort || true)"
[ -n "$CANDS" ] || {
  echo "::error::[art] 未找到任何 factory(UBOOT) 产物"
  # R239 诊断（#20 实证）：make success 但零 factory，多半是 device 定义没被实例化
  MK="$WS/openwrt/target/linux/ipq50xx/image/Makefile"
  if [ -f "$MK" ]; then
    ANCHOR=$(grep -n '^\$(eval \$(call BuildImage))' "$MK" | tail -1 | cut -d: -f1)
    DI=$(grep -n "^define Device/$DEV\$" "$MK" | tail -1 | cut -d: -f1)
    echo "::error::[art] 诊断: BuildImage 锚点行=${ANCHOR:-缺} / 本机型 define 行=${DI:-缺}（define 必须在锚点之前，否则 make 不实例化该设备、零 factory 产物）"
    echo "::error::[art] 检查 tools/stage-local-devices.py 是否把块插到 '\$(eval \$(call BuildImage))' 之前；R231 旧口径追加到文件末尾是错的（#20 根因）"
    grep -n "TARGET_DEVICES += $DEV\|^\$(eval \$(call BuildImage))" "$MK" | sed 's/^/  /' || true
  fi
  echo "::error::[art] .config profile: $(grep '^CONFIG_TARGET_PROFILE=' "$WS/openwrt/.config" 2>/dev/null || echo 缺)"
  find . -type f | head -20
  exit 1
}
# ---- R231 机型内容断言：FIT 内 fdt 子镜像未压缩，model/description 是明文 ----
FAC=""; HITS=0; LIST=''
for x in $CANDS; do
  LIST="$LIST
  $x"
  if grep -a -F -q "$MODEL" "$x" 2>/dev/null || grep -a -F -q "$DESC" "$x" 2>/dev/null; then
    FAC="$FAC $x"; HITS=$((HITS+1))
  fi
done
if [ "$HITS" -ne 1 ]; then
  echo "::error::[art] 期望恰好 1 个含【$MODEL / $DESC】的 factory 产物，实得 $HITS"
  echo "::error::[art] 候选:$LIST"
  echo "::error::[art] 诊断: 编译树出的不是 $DEV 机型。检查 tools/stage-local-devices.py 是否已注入 device 定义、make defconfig 后 CONFIG_TARGET_PROFILE 是否被 pin-target-profile.py 钉死、本仓 assets/dts 是否落位。"
  exit 1
fi
FAC="$(echo "$FAC" | xargs)"
echo "[art] ✅ 机型内容断言: $FAC 内含 $MODEL（不再是 rax3000q 串包）"
# SYS：优先按机型关键字，其次唯一候选；不参与内容断言（sysupgrade 镜像多不含 DTB）
SYS="$(find . -type f \( -name '*nand-sysupgrade*.ubi' -o -name '*-sysupgrade.bin' -o -name '*-sysupgrade.tar' \) | sort || true)"
SYS_HIT=""
for x in $SYS; do case "$x" in *"$DEV"*|*"$M"*) SYS_HIT="$x"; break ;; esac; done
if [ -z "$SYS_HIT" ] && [ "$(echo "$SYS" | wc -w)" = 1 ]; then SYS_HIT="$SYS"; fi
SYS="$SYS_HIT"
# 大小标识: UBOOT 产物字节 → MB 一位小数(>=0.1MB 一位小数, <0.1MB 两位小数)
SZ=$(wc -c < "$FAC" | tr -d ' ')
SIZETAG=$(awk -v b="$SZ" 'BEGIN{m=b/1048576; if(m<0.1) printf "%.2fMB",m; else printf "%.1fMB",m}')
TAG="${M}+5.4+${SYSVER}+${VER}+${SIZETAG}"
OUT="$WS/out"; rm -rf "$OUT"; mkdir -p "$OUT"
UB="${TAG}-UBOOT.ubi"; SY="${TAG}-SYS.ubi"
cp "$FAC" "$OUT/$UB"
echo "[art] UBOOT 刷机包: $UB ($SZ B)"
if [ -n "$SYS" ]; then
  cp "$SYS" "$OUT/$SY"; echo "[art] SYS 升级包: $SY ($(wc -c < "$SYS" | tr -d ' ') B)"
else
  cp "$FAC" "$OUT/$SY"
  echo "::warning::[art] 源码树无原生 sysupgrade, SYS 与 UBOOT 同镜像(仅用途/命令不同)"
fi
N=0; for f in "$OUT"/*; do [ -f "$f" ] && N=$((N+1)); done
[ "$N" = 2 ] || { echo "::error::本机型应恰好 2 包, 实得 $N"; exit 1; }
(cd "$OUT" && sha256sum * > SHA256SUMS)
[ -n "${GITHUB_OUTPUT:-}" ] && { echo "tag=$TAG" >> "$GITHUB_OUTPUT"; echo "uboot=$UB" >> "$GITHUB_OUTPUT"; echo "sys=$SY" >> "$GITHUB_OUTPUT"; }
echo "[art] ✅ $M 恰好 2 包: $UB + $SY (TAG=$TAG)"
