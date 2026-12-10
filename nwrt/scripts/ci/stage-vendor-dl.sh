#!/bin/sh
# ==========================================================================
# VS010-6.18-R104 · 编译前把本仓 vendor/dl/ 的源码包预置进 openwrt/dl/
#
#   make download 是第二大类「反复从外网拉、拉不到/校验失败就整轮编译挂」的点。
#   本仓不凭空造二进制（Linux/backports/ath11k-firmware 等 tarball 几十 MB，
#   只能从一次成功的编译里取），但把**机制**完整落地：
#     ① 用户把成功 run 的 openwrt/dl/*.tar.* 拷进 nwrt/vendor/dl/
#     ② 跑 sh nwrt/scripts/ci/make-vendor-dl-manifest.sh 生成 MANIFEST.sha256
#     ③ 以后每次编译，本脚本按 sha 校验后 cp -n 进 dl/，make download 直接命中本地
#   目录为空时只 warning + 给出填充方法，绝不阻断编译。
#
#   另解决一个真坑：上次失败留下的 dl/*.dl 锁文件会让下次 download 跳过/继续失败，
#   这里在预置前清掉残留。
# ==========================================================================
set -eu
TREE=${1:-openwrt}
WS=${2:-${GITHUB_WORKSPACE:-$(pwd)}}
VEND="$WS/nwrt/vendor/dl"
DL="$TREE/dl"
mkdir -p "$DL"
# 清上次失败残留的 .dl 锁（不删已下好的 tarball）
find "$DL" -maxdepth 1 -type f -name '*.dl' -delete 2>/dev/null || true

MAN="$VEND/MANIFEST.sha256"
if [ ! -s "$MAN" ]; then
  echo "::warning::R104 [vendor/dl] 本仓尚无离线源码包清单；当前仍走外网 make download"
  echo "  要彻底零外网：把一次成功编译的 openwrt/dl/*.tar.* 拷进 nwrt/vendor/dl/，"
  echo "  再执行 sh nwrt/scripts/ci/make-vendor-dl-manifest.sh，push 后即生效"
  exit 0
fi
N=0; BAD=0; MISS=0
while IFS= read -r line; do
  case "$line" in ''|'#'*) continue ;; esac
  # sha256sum 输出是「hash  filename」（双空格）；用 set -- 按空白取字段，
  # 避免 ${line#* } 留下前导空格导致路径拼接失败（真跑测试抓到的坑）
  set -- $line
  h=$1; fn=${2:-}
  [ -n "$h" ] && [ -n "$fn" ] || continue
  src="$VEND/$fn"
  if [ ! -s "$src" ]; then
    echo "::warning::R104 [vendor/dl] 清单登记但文件缺：$fn"; MISS=$((MISS+1)); continue
  fi
  got=$(sha256sum "$src" | awk '{print $1}')
  if [ "$got" != "$h" ]; then
    echo "::error::R104 [vendor/dl] $fn sha256 不符（本地 $got / 清单 $h），拒绝用坏包编译"; BAD=$((BAD+1)); continue
  fi
  if [ ! -s "$DL/$fn" ]; then cp "$src" "$DL/$fn"; N=$((N+1)); fi
done < "$MAN"
[ "$BAD" = 0 ] || { echo "::error::R104 [vendor/dl] $BAD 个包校验失败，先修清单/文件再编译"; exit 1; }
echo "[vendor/dl] R104 PASS：预置 $N 个源码包 / 清单缺文件 $MISS 个 / sha 校验全过"
[ "$MISS" = 0 ] || echo "::warning::R104 [vendor/dl] 清单有 $MISS 个缺文件，这几项仍需外网下载"
exit 0
