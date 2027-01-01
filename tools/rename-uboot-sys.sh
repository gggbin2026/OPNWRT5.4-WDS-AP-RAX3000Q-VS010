#!/bin/sh
# R406 · 唯一现行命名（六段式，采纳 6.18 仓同款口径；不带大小标识）
#   <机型>-<5.4>-<AP|W-Z|W-K>-<版本号>-<YYYYMMDDHHmm>-<UBOOT.ubi|SYS.bin>
#   机型    vs010 / rax3000q / mr3000d-ci （三机型真名）
#   内核系  5.4（本仓固定；版本号段 5.4.213 来自 5.4.213 实机备份口径）
#   模式    AP / W-Z（WDS 主）/ W-K（WDS 客），由 matrix.mode 映射
#   时间    YYYYMMDDHHmm 北京时间精确到分，meta 一次算好 9 套共用；不标识大小
#   用途    UBOOT = U-Boot 救援页首次刷（.ubi UBI 卷）；SYS = 系统内升级（.bin）
#   例      vs010-5.4-AP-5.4.213-202612280746-UBOOT.ubi / -SYS.bin
#   历史归档（非现行）：R252 <机型>+5.4+24.10+<批次>+<模式>+<大小标识>-UBOOT.ubi / -SYS.ubi
# 每模式恰好两包 + SHA256SUMS；三机型 × 三模式 = 9 套共 18 包，刷机即定型。
#
# 🔴 R242 · 来源扩展名契约（按 6.18 仓 R213 同思路核验「刷入语义」）：
#   上游 PIN ec46e0e 的 Device/UbiFit 是 KERNEL_IN_UBI := 1 / IMAGE/nand-factory.ubi := append-ubi
#   → 首次刷入镜像是【UBI 卷镜像】，U-Boot 救援页按 UBI 卷写进不用的系统槽；
#   上游 IMAGE/nand-sysupgrade.bin := sysupgrade-tar | append-metadata 是【tar 容器】，
#   IMAGE/sysupgrade.bin 同理，都不是 UBI 卷。
#   旧口径把 CANDS 的 *-factory.bin 与 SYS 的 *-sysupgrade.bin / *.tar 一律贴成 .ubi 出货，
#   字节没变但刷入语义变了（与 6.18 R204 把 factory.ubi 改名 -factory.bin 同型反向错误）。
#   R410 根修：注入块（stage-local-devices.py）已改成上游 h3c_nx30_hw_d 同款
#   IMAGES := nand-factory.ubi sysupgrade.bin + IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata，
#   编译树真出 sysupgrade-tar 容器；本脚本不再有「复制 FAC 充 SYS」兜底——
#   找不到原生 sysupgrade 产物直接判红，绝不把 UBI 卷镜像贴成 -SYS.bin 冒充系统内升级包。
#   UBOOT 来源必须 nand-factory.ubi（UBI 卷）；SYS 来源是 sysupgrade 容器（.bin/.ubi/.tar）。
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
DEV="${1:-}"; STAMP="${2:-$(TZ=Asia/Shanghai date +%Y%m%d%H%M)}"
MODE="${3:-AP}"      # matrix.mode：AP / WDS-Z / WDS-K
VER="${4:-5.4.213}"  # 版本号段（5.4 实机内核口径）；不进文件的系统用户态 24.10 口径属历史归档
# R406 硬校验：时间必须是 12 位北京时间戳（meta 一次算好 9 套共用），带横线旧批次一律拒编
case "$STAMP" in
  [0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9][0-9]) ;;
  *) echo "::error::[art] R406 时间必须是 YYYYMMDDHHmm（北京时间 12 位），实得 '$STAMP'；由 meta job 统一生成"; exit 1 ;;
esac
# R406 模式映射：AP / W-Z（WDS 主）/ W-K（WDS 客）
case "$MODE" in
  AP) MCODE=AP ;;
  WDS-Z) MCODE=W-Z ;;
  WDS-K) MCODE=W-K ;;
  *) echo "::error::[art] R406 未知模式 '$MODE'（应 AP / WDS-Z / WDS-K）"; exit 1 ;;
esac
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
# ---- R242 来源扩展名契约：UBOOT 必须是 UBI 卷镜像，禁止 raw .bin 冒充 ----
case "$FAC" in
  *nand-factory.ubi) : ;;
  *-factory.bin|*.bin)
    echo "::error::[art] UBOOT 来源是 raw/tar 容器 ($FAC)，不是 nand-factory.ubi（UBI 卷镜像）；"
    echo "::error::[art] U-Boot 救援页必须按 UBI 卷写进不用的系统槽，禁止把 .bin 改名 .ubi 或整片写 mtd（6.18 R213 同型错误）"
    exit 1 ;;
  *)
    echo "::error::[art] UBOOT 来源扩展名不在契约内: $FAC（应 *nand-factory.ubi）"; exit 1 ;;
esac
echo "[art] ✅ 来源扩展名契约: $FAC 是 UBI 卷镜像（nand-factory.ubi）→ U-Boot 救援页写进不用的系统槽，不是 raw .bin"
echo "[art] ✅ 机型内容断言: $FAC 内含 $MODEL（不再是 rax3000q 串包）"
# ---- R241 启动契约只读诊断（刷机后无法开机的定位信息；只打印不判红、不改产物） ----
#   U-Boot 真正依赖：UBI 的 kernel 卷 / FIT config@mp02.1 / DTB bootargs 的 ubi.block=0,1。
#   三项在 .ubi 中都是明文，出货时留痕；缺项由自检桩 test-boot-contract.py 判红。
python3 "$WS/tools/test-boot-contract.py" --image "$FAC" --device "$DEV" || {
  echo "::warning::[art] 启动契约诊断未跑完（不阻断出货，请贴 TTL 日志定位）"
}
# SYS：优先按机型关键字，其次唯一候选；不参与内容断言（sysupgrade 镜像多不含 DTB）
SYS="$(find . -type f \( -name '*nand-sysupgrade*.ubi' -o -name '*-sysupgrade.bin' -o -name '*-sysupgrade.tar' \) | sort || true)"
SYS_HIT=""
for x in $SYS; do case "$x" in *"$DEV"*|*"$M"*) SYS_HIT="$x"; break ;; esac; done
if [ -z "$SYS_HIT" ] && [ "$(echo "$SYS" | wc -w)" = 1 ]; then SYS_HIT="$SYS"; fi
SYS="$SYS_HIT"
# R406 六段式：不带大小标识；大小只进日志，不进文件名
SZ=$(wc -c < "$FAC" | tr -d ' ')
TAG="${M}-5.4-${MCODE}-${VER}-${STAMP}"
OUT="$WS/out"; rm -rf "$OUT"; mkdir -p "$OUT"
UB="${TAG}-UBOOT.ubi"
cp "$FAC" "$OUT/$UB"
echo "[art] UBOOT 刷机包: $UB ($SZ B · $(awk -v b="$SZ" 'BEGIN{printf "%.1fMB", b/1048576}')) · UBI 卷镜像"
# R406 统一 SYS 出货名 -SYS.bin（字节不变）；来源是 .ubi/.tar 时留痕，绝不冒充 UBI 卷镜像
case "$SYS" in
  "") echo "::error::[art] 源码树无原生 sysupgrade 产物，拒绝把 factory UBI 卷复制成 -SYS.bin 冒充系统内升级包";
     echo "::error::[art] 检查 tools/stage-local-devices.py 注入块是否含 sysupgrade.bin / IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata"; exit 1 ;;
  *.bin) : ;;
  *.ubi|*.tar) echo "::warning::[art] R406 SYS 来源是 $(basename "$SYS")，按六段式统一出 -SYS.bin；系统内升级走 sysupgrade，勿按 UBI 卷整片写 mtd" ;;
  *) echo "::error::[art] SYS 来源扩展名不在契约内: $SYS"; exit 1 ;;
esac
SY="${TAG}-SYS.bin"
# 🔴 R412 内容级硬闸：SYS 必须是 sysupgrade-tar 容器、UBOOT 必须是 UBI 卷、两者字节不同。
#   只按文件名认 SYS 不够——出同名 UBI 卷照样「能升级」是空话；判红点名注入块与升级形态。
TOOLS="$(cd "$(dirname "$0")" && pwd)"
python3 "$TOOLS/test-sysupgrade-image.py" --uboot "$FAC" --sys "$SYS" --device "$DEV" --mode "$MODE" || {
  echo "::error::[art] R412 两包语义硬闸未过：SYS 非 sysupgrade-tar 容器或与 UBOOT 同镜像，拒绝出货";
  exit 1;
}
cp "$SYS" "$OUT/$SY"
echo "[art] SYS 升级包: $SY ($(wc -c < "$OUT/$SY" | tr -d ' ') B) · 来源 $(basename "$SYS")（sysupgrade 容器，不是 UBI 卷镜像）"
N=0; for f in "$OUT"/*; do [ -f "$f" ] && N=$((N+1)); done
[ "$N" = 2 ] || { echo "::error::本机型应每模式恰好 2 包, 实得 $N"; exit 1; }
(cd "$OUT" && sha256sum * > SHA256SUMS)
[ -n "${GITHUB_OUTPUT:-}" ] && { echo "tag=$TAG" >> "$GITHUB_OUTPUT"; echo "uboot=$UB" >> "$GITHUB_OUTPUT"; echo "sys=$SY" >> "$GITHUB_OUTPUT"; }
echo "[art] ✅ $M 每模式恰好 2 包: $UB + $SY (TAG=$TAG)"
