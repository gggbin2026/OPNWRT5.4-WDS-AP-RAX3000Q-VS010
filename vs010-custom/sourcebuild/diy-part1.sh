#!/bin/sh
# DIY part 1：feeds update 之前，在 openwrt/ 源码树里执行。
# 只做「源码树注入」，不碰 feeds（feeds update -a 会覆盖 feeds/ 下的改动）。
#
# r25：源码线全部文件隔离在仓库 sourcebuild/ 下；融合线已移除，
#      仓库里只有一个 workflow，不再有同名冲突。
set -eu
D=${1:-cmcc_rax3000q}
W="$GITHUB_WORKSPACE/sourcebuild"
echo "[diy-p1] device=$D / 源码树注入（r24 隔离路径）"
case "$D" in
  cucc_vs010)
    echo "[diy-p1] 🔴 VS010：注入实机 GPIO/LED/bootargs DTS + Device + board.d + 板级 BDF"
    echo "[diy-p1]    BDF body 来自本机 0:ART（r24 备份实证），头沿用 kkstone 84B"
    python3 "$W/target/inject-vs010.py" "$W"
    sh "$W/tools/preflight-vs010.sh" "$W"
    ;;
  cmcc_mr3000d-ci)
    echo "[diy-p1] ✅ 3000D-CI（CMCC MR3000D-CI / 512 MiB）：按 fork 仓库 define Device/cmcc_mr3000d-ci 注入 5.4 树"
    echo "[diy-p1]    Device / DTS / board.d / 2 个 BDF / ipq-wifi-cmcc_mr3000d-ci 包注册，同 VS010 注入范式"
    python3 "$W/target/inject-3000d-ci.py" "$W"
    echo "[diy-p1]    512M 由 .config.3000d-ci 的 CONFIG_ATH11K_MEM_PROFILE_512M 驱动（不动 DTS）"
    ;;
  cmcc_rax3000q)
    echo "[diy-p1] ✅ RAX3000Q：注入 5.4 线专用 DTS + 2 个专属 BDF（r29.65at 三机型各自专用）"
    python3 "$W/target/inject-rax3000q.py" "$W" "${VS010_BOARDS:-../vs010-custom/reference/boards}"
    ;;
  *)
    echo "[diy-p1] 其他机型沿用源码树原生定义"
    ;;
esac
echo "[diy-p1] ✅ 完成"
