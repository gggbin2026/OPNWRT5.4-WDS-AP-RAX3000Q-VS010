#!/bin/sh
# ==========================================================================
# VS010-6.18-R104 · 编译前「本仓已验证关键文件」强制注入
#
# 🔴 这次为什么又编译失败（结构根因，不是某一个文件偶尔坏）：
#   R86 起编译树是每次 `actions/checkout` 上游 FlyFish 6.18NSS；
#   board-fallback.sh 的规则是「上游已有 → 哈希一致跳过 / 不一致只 warning
#   **不覆盖**」，inject-dts.sh 只强制覆盖 3 份 DTS。
#   于是 feeds.conf.default / 三片段 .config / config-6.18 / ipq-wifi Makefile /
#   image-ipq50xx.mk / caldata / 02_network / BDF / dtsi 这 20 多份「反复用、
#   最容易一改就编挂」的文件，**每次都完全看上游那次拉下来是什么**。
#   上游一改 feeds 或丢一个 config 片段，本仓的硬断言就停编 —— 这就是
#   「又拉出来个文件错误」。
#
# R104 做法（用户点名：重要/反复拉/易失败的文件进本仓，编译期引用）：
#   ① workflow 把 checkout 的 ref 锁到 baseline.env 的已验证 PIN（不可变 commit）
#   ② 本脚本在 Checkout 之后、Feeds / Assemble .config 之前，把本仓
#      nwrt/board/baselines/flyfish-6.18-nss/upstream/ 里 25 份**已验证快照**
#      强制写回编译树；上游一致就跳过，漂移就覆盖并留报告。
#   ③ 覆盖后跑既有 check-upstream-fixes.py 红线体检，确保没回退 NSS/LOW/caldata
#      修复；冲突就明确停编，不静默。
#
# 分级：CRITICAL 目标路径不存在 → 停编（说明 checkout 的不是对的上游树）；
#       OPTIONAL 目标路径不存在 → 只 warning 跳过（上游改目录不新增失败）。
# 位置：必须在 Feeds 之前（feeds.conf.default）与 Assemble .config 之前（三片段）。
# ==========================================================================
set -eu
WS=${1:-${GITHUB_WORKSPACE:-$(pwd)}}
TREE="$WS/openwrt"
BASE="$WS/nwrt/board/baselines/flyfish-6.18-nss/upstream"
REPORT="$WS/pinned-drift.txt"
: > "$REPORT"
[ -d "$TREE" ]  || { echo "::error::R104 编译树 $TREE 不存在（Checkout 上游失败）"; exit 1; }
[ -d "$BASE" ]  || { echo "::error::R104 本仓缺 $BASE（离线快照没上传全？）"; exit 1; }
[ -s "$BASE/feeds.conf.default" ] || { echo "::error::R104 本仓缺 feeds.conf.default 快照"; exit 1; }

N=0; SAME=0; DRIFT=0; SKIP=0
pin(){ # <本仓快照相对 BASE> <编译树相对 TREE> <critical|optional>
  case "$1" in /*) src="$1" ;; *) src="$BASE/$1" ;; esac
  dst="$TREE/$2"; lvl="$3"
  [ -s "$src" ] || { echo "::error::R104 本仓缺已验证快照 $1"; echo "MISSING src $1" >> "$REPORT"; exit 1; }
  if [ ! -e "$dst" ]; then
    if [ "$lvl" = critical ]; then
      echo "::error::R104 编译树缺关键路径 $2（checkout 的不是 FlyFish 6.18NSS 树 / 上游改了目录）"
      echo "MISSING dst $2" >> "$REPORT"; exit 1
    fi
    echo "::warning::R104 上游树无 $2（路径可能已改），跳过不覆盖，不阻断编译"
    echo "SKIP $2 (path absent)" >> "$REPORT"; SKIP=$((SKIP+1)); return 0
  fi
  a=$(sha256sum "$src" | awk '{print $1}')
  b=$(sha256sum "$dst" | awk '{print $1}')
  if [ "$a" = "$b" ]; then SAME=$((SAME+1)); return 0; fi
  mkdir -p "$(dirname "$dst")"
  cp "$src" "$dst"
  ob=$(printf '%.12s' "$b"); oa=$(printf '%.12s' "$a")
  printf 'DRIFT %s  upstream=%s… -> pinned=%s…\n' "$2" "$ob" "$oa" >> "$REPORT"
  echo "::warning::R104 [pinned] 上游 $2 已漂移 $ob… → 用本仓已验证版 $oa… 覆盖"
  DRIFT=$((DRIFT+1)); N=$((N+1))
}

# ── CRITICAL：feeds / 三片段 / 内核 config / 两个 Makefile ───────────
pin 'feeds.conf.default'        'feeds.conf.default'                                        critical
pin 'ci-common.config'          '.github/ci/ipq50xx/common.config'                      critical
pin 'ci-kmods-extra.config'     '.github/ci/ipq50xx/kmods-extra.config'                  critical
pin 'ci-h3c.config'             '.github/ci/ipq50xx/h3c.config'                         critical
pin 'config-6.18'               'target/linux/qualcommax/config-6.18'                    critical
pin 'ipq-wifi-Makefile'         'package/firmware/ipq-wifi/Makefile'                     critical
pin 'image-ipq50xx.mk'          'target/linux/qualcommax/image/ipq50xx.mk'               critical

# ── OPTIONAL：板级/固件/Makefile/补丁，上游改路径不新增失败 ──────────
pin 'ci-256m.config'            '.github/ci/ipq50xx/256m.config'                        optional
pin 'ci-std.config'             '.github/ci/ipq50xx/std.config'                         optional
pin '02_network'                'target/linux/qualcommax/ipq50xx/base-files/etc/board.d/02_network' optional
pin '11-ath11k-caldata'         'target/linux/qualcommax/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata' optional
pin 'qualcommax-Makefile'       'target/linux/qualcommax/Makefile'                      optional
pin 'ath11k-firmware-Makefile'  'package/firmware/ath11k-firmware/Makefile'             optional
pin 'ipq5018-qcn6122.dtsi'      'target/linux/qualcommax/dts/ipq5018-qcn6122.dtsi'     optional

# BDF 六份（board-fallback 只补不覆盖，这里按已验证版强制统一）
# 🔴 源用 nwrt/board/<机型>/bdf/（6 份齐全），不是 baselines/*/upstream/bdf/
#    （后者只有 vs010 / rax3000q 共 4 份，早期照它写会在 CI 里因缺 mr3000d-ci 停编）
for dev in cucc_vs010 cmcc_rax3000q cmcc_mr3000d-ci; do
  for ext in ipq5018 qcn6122; do
    b="$WS/nwrt/board/$dev/bdf/board-$dev.$ext"
    if [ ! -s "$b" ]; then
      echo "::warning::R104 本仓缺 BDF $b，跳过（不阻断编译）"
      echo "SKIP BDF/$dev.$ext (local absent)" >> "$REPORT"; SKIP=$((SKIP+1)); continue
    fi
    pin "$b" "package/firmware/ipq-wifi/files/board-$dev.$ext" optional
  done
done

# 438 spinand 补丁：上游文件名带版本号，按 glob 找，找不到只 warning
PATCH_SRC=$(find "$BASE" -maxdepth 1 -type f -name '438-DS35M1GA-spinand.patch' | head -1)
if [ -n "$PATCH_SRC" ]; then
  PATCH_DST=$(find "$TREE/target/linux/generic" -maxdepth 3 -type f -name '438-*DS35M1GA*' 2>/dev/null | head -1)
  if [ -n "$PATCH_DST" ]; then
    a=$(sha256sum "$PATCH_SRC" | awk '{print $1}'); b=$(sha256sum "$PATCH_DST" | awk '{print $1}')
    if [ "$a" != "$b" ]; then
      cp "$PATCH_SRC" "$PATCH_DST"
      echo "::warning::R104 [pinned] 438 spinand 补丁已用本仓已验证版覆盖"
      echo "DRIFT 438-spinand" >> "$REPORT"; DRIFT=$((DRIFT+1)); N=$((N+1))
    else SAME=$((SAME+1)); fi
  else
    echo "::warning::R104 上游未找到 438 spinand 补丁（可能已并入内核），跳过"
    echo "SKIP 438-spinand (absent)" >> "$REPORT"; SKIP=$((SKIP+1))
  fi
fi

# ── 红线保护：pinned 之后必须仍满足上游修复体检 ─────────────────────
if [ -f "$WS/nwrt/scripts/check-upstream-fixes.py" ]; then
  python3 "$WS/nwrt/scripts/check-upstream-fixes.py" "$TREE" || {
    echo "::error::R104 本仓 pinned 快照与上游红线体检冲突（别拿旧快照硬编，先复核再更新快照）"
    exit 1; }
fi

echo "[pinned] R104 PASS：强制覆盖 $N 份 / 一致跳过 $SAME 份 / 路径不存在跳过 $SKIP 份 / 漂移 $DRIFT 份"
if [ "$DRIFT" -gt 0 ]; then
  echo "::warning::R104 本次上游有 $DRIFT 份文件漂移，已全部回退到本仓已验证版；明细见 pinned-drift.txt"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    { echo '### R104 上游漂移（已用本仓已验证版覆盖）'; echo '```'; cat "$REPORT"; echo '```'; } >> "$GITHUB_STEP_SUMMARY"
  fi
else
  echo "[pinned] 上游与已验证快照逐字节一致，本次零漂移 ✅"
fi
exit 0
