#!/bin/bash
# ==========================================================================
# VS010-6.18-R104 · 编译前强制注入三机型 DTS
#
# 🔴 为什么必须有这个脚本：R86 起编译树是每次 checkout 的上游 FlyFish，
#    board-fallback.sh 的规则是「上游已有 → 一致跳过 / 不一致只 warning
#    不覆盖」。所以【只把改好的 DTS 存进 nwrt/board/*/dts/ 永远不会生效】。
#    本脚本在 Checkout 之后、make 之前【强制覆盖】编译树 DTS，并做值断言。
#
# 只覆盖 3 份 .dts，不碰 dtsi / 内核 / 驱动 / NSS / BDF / caldata：
# 上游对板级其它部分的修复照旧自动进固件。
# ==========================================================================
set -eu
WS=${GITHUB_WORKSPACE:-$(pwd)}
TREE="$WS/openwrt"
BOARD="$WS/nwrt/board"
DST="$TREE/target/linux/qualcommax/dts"
[ -d "$DST" ] || { echo "::error::R104-hotfix1 编译树缺 $DST（Checkout 上游没成功？）"; exit 1; }
# 🔴 上游 qualcommax/ipq50xx 树里【没有】ipq5018.dtsi（那是内核源码树的
#    arch/arm64/boot/dts/qcom/，不在 OpenWrt target/linux 目录）。实际存在且由
#    inject-pinned-upstream.sh 强制写回的是 ipq5018-qcn6122.dtsi。
#    R103 曾修过；R104 全量替换把旧断言带了回来，导致 6 个 job 全在 Step 10 停编。
[ -f "$DST/ipq5018-qcn6122.dtsi" ] || { echo "::error::R104-hotfix1 编译树不像 qualcommax/ipq50xx（缺 ipq5018-qcn6122.dtsi）"; exit 1; }

for pair in \
  'cucc_vs010|ipq5018-cucc-vs010.dts' \
  'cmcc_rax3000q|ipq5018-rax3000q.dts' \
  'cmcc_mr3000d-ci|ipq5018-mr3000d-ci.dts'; do
  dev=${pair%%|*}; fn=${pair##*|}
  src="$BOARD/$dev/dts/$fn"; dst="$DST/$fn"
  [ -s "$src" ] || { echo "::error::R104-hotfix1 本仓缺 DTS 存档 $src"; exit 1; }
  old=$(sha256sum "$dst" 2>/dev/null | cut -d' ' -f1 || echo 'missing')
  cp "$src" "$dst"
  echo "[dts] R104-hotfix1 强制注入 $fn（上游原 sha=${old:0:12}…）"
done

# 值断言：VS010 的红灯根因必须真被改掉
V="$DST/ipq5018-cucc-vs010.dts"
grep -q 'led-running = &led_status' "$V" || { echo "::error::R104-hotfix1 VS010 DTS led-running 未改指绿灯"; exit 1; }
grep -q 'LED_COLOR_ID_GREEN' "$V"        || { echo "::error::R104-hotfix1 VS010 DTS 缺绿灯 color 标签"; exit 1; }
grep -q 'LED_COLOR_ID_RED' "$V"          || { echo "::error::R104-hotfix1 VS010 DTS 缺红灯 color 标签"; exit 1; }
grep -q 'default-state = "on"' "$V"      || { echo "::error::R104-hotfix1 VS010 DTS 绿灯 default-state 缺失"; exit 1; }
grep -q 'default-state = "off"' "$V"     || { echo "::error::R104-hotfix1 VS010 DTS 红灯 default-state 缺失"; exit 1; }
for pair in 'cmcc_rax3000q|ipq5018-rax3000q.dts' 'cmcc_mr3000d-ci|ipq5018-mr3000d-ci.dts'; do
  fn=${pair##*|}; D="$DST/$fn"
  grep -q 'R106-LED-BOOT-GREEN' "$D" \
    || { echo "::error::R106-hotfix7 $fn 缺开机绿修复标记（上游 DTS 漂移？）"; exit 1; }
  grep -q 'led-boot = &led_status_green' "$D" \
    || { echo "::error::R106-hotfix7 $fn 的 led-boot 仍指红灯（开机红）"; exit 1; }
  grep -q 'led-running = &led_status_green' "$D" \
    || { echo "::error::R104-hotfix1 $fn 的 led-running 不再是绿灯（上游改动需复核）"; exit 1; }
  awk '/led_status_green:/,/};/' "$D" | grep -q 'default-state = "on"' \
    || { echo "::error::R106-hotfix7 $fn 绿灯节点未补 default-state on"; exit 1; }
  awk '/led_status_red:/,/};/' "$D" | grep -q 'default-state = "off"' \
    || { echo "::error::R106-hotfix7 $fn 红灯节点未补 default-state off"; exit 1; }
done
echo "[dts] R106-hotfix7 PASS：三份 DTS 开机全绿 / VS010 红灯根因已修 / 另两机 led-boot+默认态硬断言通过"
