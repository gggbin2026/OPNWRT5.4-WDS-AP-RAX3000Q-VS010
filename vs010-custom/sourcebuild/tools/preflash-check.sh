#!/bin/sh
# VS010 / RAX3000Q / MR3000D-CI 刷机前自检（在路由器上以 root 运行）
#
# 用法：
#   sh preflash-check.sh            # 常规自检
#   sh preflash-check.sh --strict   # 任一 FAIL 即退出 1（适合脚本调用）
#
# 只做只读检查，不写任何分区、不改 U-Boot 环境。
# 检查项对应仓库 r30 修订：16 分区大 rootfs 前置、ubi 挂载、ART/MAC 备份。

STRICT=0
[ "$1" = "--strict" ] && STRICT=1

FAIL=0
WARN=0

pass() { printf '  [PASS] %s\n' "$1"; }
warn() { printf '  [WARN] %s\n' "$1"; WARN=$((WARN + 1)); }
fail() { printf '  [FAIL] %s\n' "$1"; FAIL=$((FAIL + 1)); }
info() { printf '  [INFO] %s\n' "$1"; }
head() { printf '\n== %s ==\n' "$1"; }

printf 'VS010 5.4 刷机前自检 · %s\n' "$(date '+%Y-%m-%d %H:%M:%S')"

head '1. 机型识别'
board=$(cat /tmp/sysinfo/board_name 2>/dev/null || echo unknown)
case "$board" in
  cucc,vs010|cmcc,rax3000q|cmcc,mr3000d-ci)
    pass "board_name = $board（本补丁支持系统内升级）"
    ;;
  *)
    warn "board_name = $board（不在三机型名单；若是 6.x 原厂/其它固件，刷前请确认分区口径）"
    ;;
esac

head '2. MTD 分区布局（16 分区大 rootfs 是硬前置）'
if [ ! -r /proc/mtd ]; then
  fail "读不到 /proc/mtd，请在真实设备上运行"
else
  n=$(grep -c '^mtd' /proc/mtd)
  info "当前分区数 = $n"
  root_line=$(grep '"rootfs"' /proc/mtd | head -1)
  if [ -n "$root_line" ]; then
    root_idx=$(echo "$root_line" | sed -n 's/^mtd\([0-9]*\):.*/\1/p')
    root_size=$(echo "$root_line" | sed -n 's/.*size: \([0-9a-fA-F]*\).*/\1/p')
    pass "找到 rootfs = mtd$root_idx（size=0x$root_size）"
    # 0x6e00000 = 110 MiB，小于此值多半是 24 分区小 rootfs 的原厂布局
    if [ -n "$root_size" ]; then
      dec=$((16#$root_size))
      if [ "$dec" -lt 115343360 ]; then
        fail "rootfs 只有 $((dec / 1048576)) MiB（<110 MiB）：疑似 24 分区小 rootfs，必须先刷大分区 U-Boot + MIBIB"
      else
        pass "rootfs 容量 $((dec / 1048576)) MiB，满足 16 分区档要求"
      fi
    fi
  else
    fail "找不到名为 rootfs 的 MTD 分区（本固件无法 sysupgrade）"
  fi
  if [ "$n" -gt 16 ]; then
    warn "检测到 $n 个分区（本 5.4 线按 16 分区出包）；若为 3000D-CI 21 分区/双 rootfs，首次试刷必须 TTL 在手边"
  fi
fi

head '3. UBI 挂载状态'
if [ -r /sys/class/ubi/ubi0/mtd_num ] && [ -n "$root_idx" ]; then
  ubi_mtd=$(cat /sys/class/ubi/ubi0/mtd_num 2>/dev/null)
  if [ "$ubi_mtd" = "$root_idx" ]; then
    pass "ubi0 已挂在 mtd$root_idx（rootfs），nand_do_upgrade 可正常工作"
  else
    warn "ubi0 挂在 mtd$ubi_mtd，而 rootfs 是 mtd$root_idx；升级前脚本会自动 ubidetach/ubiformat，但建议先确认"
  fi
  vols=$(ls /sys/class/ubi/ubi0_*/name 2>/dev/null | wc -l)
  info "ubi0 卷数 = $vols"
  for v in kernel ubi_rootfs rootfs rootfs_data; do
    if grep -ql "$v" /sys/class/ubi/ubi0_*/name 2>/dev/null; then
      pass "卷 $v 存在"
    else
      warn "卷 $v 未找到（不同镜像卷名可能不同，请按实际确认）"
    fi
  done
else
  warn "无法读取 ubi0 状态；若当前不是本线固件可忽略"
fi

head '4. ART / 校准数据备份（刷机前必做）'
art_found=0
for p in /proc/mtd; do
  grep '"art"' "$p" >/dev/null 2>&1 && art_found=1
done
if [ "$art_found" = 1 ]; then
  pass "找到 art 分区（刷 U-Boot/MIBIB 前务必 dd 备份，内含本机 MAC）"
  info "建议：dd if=/dev/mtdX of=/tmp/art.bin（X 按上面 grep art 的 mtd 号）"
  info "建议：同时备份 mtd1 / mtd10 / mtd11 / mtd12 / mtd13 与 MIBIB"
else
  warn "未在 /proc/mtd 中直接找到名为 art 的分区；请按机型文档核对 ART 槽位后再备份"
fi

head '5. 系统内升级工具链'
for c in sysupgrade ubiformat ubiattach ubidetach ubimkvol ubiupdatevol; do
  if command -v "$c" >/dev/null 2>&1; then
    pass "$c 可用"
  else
    fail "$c 缺失：sysupgrade -c 无法完成升级"
  fi
done

head '6. 结论'
printf '  FAIL=%d  WARN=%d\n' "$FAIL" "$WARN"
if [ "$FAIL" -gt 0 ]; then
  echo '  🔴 存在 FAIL：先解决后再刷机。首次刷机/救砖请 TTL 串口在手边。'
  [ "$STRICT" = 1 ] && exit 1
elif [ "$WARN" -gt 0 ]; then
  echo '  🟡 仅有 WARN：核对每一条后再刷；3000D-CI 请全程 TTL。'
else
  echo '  ✅ 全部通过：可用 Release 的 nand-sysupgrade.ubi 走 sysupgrade -c 升级。'
fi
exit 0
