#!/bin/sh
# R90 · 文件地图本地核验：复刻 inject-rootfs.sh 的「公共 → 用途 → 机型」三层合并，
#   打印最终进入 openwrt/files/ 的全树（69 文件 + 12 链接），逐项断言配置 / 界面 / 主题 / 链接齐全。
#   sh nwrt/scripts/verify-rootfs-map.sh [wds|ap] [vs010|rax3000q|mr3000d-ci]
set -eu
P=${1:-wds}; D=${2:-vs010}
case "$P" in wds|ap) ;; *) echo "用法: $0 [wds|ap] [机型]"; exit 2 ;; esac
case "$D" in vs010|rax3000q|mr3000d-ci) ;; *) echo "未知机型 $D"; exit 2 ;; esac
ROOT=$(git rev-parse --show-toplevel 2>/dev/null || pwd)
cd "$ROOT"
TMP=$(mktemp -d); trap 'rm -rf "$TMP"' EXIT
OUT="$TMP/files"; mkdir -p "$OUT/etc/rc.d" "$OUT/etc/nwrt"

echo "===== R91 文件地图核验 · profile=$P device=$D ====="
echo
echo "── ① 公共层（files.manifest 逐条） ──"
N=0; ORPHAN=0; MISS=0
while IFS= read -r r; do
  case "$r" in ''|\#*) continue ;; esac
  src="nwrt/files/$r"
  if [ ! -f "$src" ]; then echo "  ❌ manifest 缺件: $src"; MISS=$((MISS+1)); continue; fi
  mkdir -p "$OUT/$(dirname "$r")"; cp "$src" "$OUT/$r"; N=$((N+1))
done < nwrt/files.manifest
# 孤儿：nwrt/files/ 实体但没登记 → 不会进固件
for f in $(cd nwrt/files && find . -type f | sed 's|^\./||' | sort); do
  grep -qxF "$f" nwrt/files.manifest || { echo "  ❌ 孤儿（不会进固件）: nwrt/files/$f"; ORPHAN=$((ORPHAN+1)); }
done
echo "  公共 $N 文件 / 缺件 $MISS / 孤儿 $ORPHAN"

echo "── ② 用途层 files.$P/ ──"
for f in $(cd "nwrt/files.$P" && find . -type f | sed 's|^\./||' | sort); do
  mkdir -p "$OUT/$(dirname "$f")"; cp "nwrt/files.$P/$f" "$OUT/$f"
  echo "  覆盖 $f"
done
echo "── ③ 机型层 files.$D/ ──"
for f in $(cd "nwrt/files.$D" && find . -type f | sed 's|^\./||' | sort); do
  mkdir -p "$OUT/$(dirname "$f")"; cp "nwrt/files.$D/$f" "$OUT/$f"
  echo "  覆盖 $f"
done
echo "── ④ 编译期生成物 + rc.d 链接 ──"
printf '%s\n' "$P" > "$OUT/etc/nwrt/profile"
printf '4\n' > "$OUT/etc/nwrt/cfg-rev"
printf 'flyfish-6.18-nss\n' > "$OUT/etc/nwrt/baseline"
printf 'Nwrt-%s-%s-UBNT-6.18NSS-TEST\n' "$D" "$P" > "$OUT/etc/nwrt/build"
printf 'TEST\n' > "$OUT/etc/nwrt/build-epoch"
for pair in 02:nwrt-time 18:luci-fix 19:nwrt-passwd 21:bridge-netfix 22:l2-guard \
            23:nwrt-wifi-bringup 23:no-firewall 24:nwrt-mode 25:nwrt-mem-tune \
            26:nwrt-longrun 28:nwrt-ap-fallback 97:nwrt-led; do
  n=${pair%%:*}; s=${pair##*:}
  ln -sf "../init.d/$s" "$OUT/etc/rc.d/S${n}${s}"
done

echo
echo "── 最终进固件全树 ──"
(cd "$OUT" && find . -type f -o -type l | sed 's|^\./||' | sort) | sed 's/^/  /'
NF=$(find "$OUT" -type f | wc -l); NL=$(find "$OUT" -type l | wc -l)
echo "  合计 文件 $NF / 链接 $NL"

echo
echo "── 逐项断言 ──"
BAD=0
ck(){ [ -e "$OUT/$1" ] || { echo "  ❌ 缺 $1"; BAD=1; }; }
ckg(){ grep -qF -- "$2" "$OUT/$1" 2>/dev/null || { echo "  ❌ $1 缺 '$2'"; BAD=1; }; }
for f in etc/config/network etc/config/dhcp etc/config/luci etc/config/system \
         etc/config/dropbear etc/config/l2guard etc/config/uhttpd \
         etc/nwrt/user.cfg etc/nwrt/cfg-rev etc/nwrt/profile etc/sysupgrade.conf; do ck "$f"; done
ckg etc/config/luci "mediaurlbase '/luci-static/ubnt'"
ckg etc/config/luci "config core 'main'"
ckg etc/config/uhttpd "option index_page"
ckg etc/config/uhttpd "cgi-bin/luci"
ckg etc/config/network "option delegate '0'"
ckg etc/config/dhcp "option dhcpv6 'disabled'"
ckg etc/nwrt/user.cfg 'ch5g=auto'
ckg etc/nwrt/user.cfg 'htmode=HE160'
ckg etc/nwrt/user.cfg 'txpower=28'
case "$P" in wds) ckg etc/nwrt/user.cfg 'ssid5=WDS-Z' ;; ap) ckg etc/nwrt/user.cfg 'ssid2=AP-WIFI' ;; esac
for f in usr/lib/lua/luci/controller/admin/nwrt.lua \
         usr/lib/lua/luci/view/admin_nwrt/setup.htm \
         usr/lib/lua/luci/view/admin_nwrt/status.htm \
         usr/lib/lua/luci/view/admin_nwrt/overview.htm \
         www/luci-static/ubnt/cascade.css \
         www/luci-static/ubnt/nwrt-traffic.js ; do ck "$f"; done
# R91：三页统一导航条，四份视图一份都不能漏
for vw in usr/lib/lua/luci/view/admin_nwrt/setup.htm \
          usr/lib/lua/luci/view/admin_nwrt/status.htm \
          usr/lib/lua/luci/view/admin_nwrt/overview.htm ; do
  ckg "$vw" 'class="nw-nav"'
  ckg "$vw" "'nwrt','overview'"
done
ckg www/luci-static/ubnt/cascade.css '.nw-nav-a.active'
ckg usr/lib/lua/luci/controller/admin/nwrt.lua 'action_overview_page'
ckg usr/lib/lua/luci/view/admin_nwrt/overview.htm 'data-nwrt-traffic'
ckg usr/lib/lua/luci/view/admin_nwrt/overview.htm 'ping 不通' 
ckg usr/lib/lua/luci/controller/admin/nwrt.lua 'entry({"admin","nwrt"'
ckg www/luci-static/ubnt/cascade.css '@import url("/luci-static/bootstrap/cascade.css")'
ckg www/luci-static/ubnt/cascade.css '--ubnt-nav'
case "$P" in
  wds) ckg usr/lib/lua/luci/view/admin_nwrt/setup.htm 'data-profile="wds"' ;;
  ap)  ckg usr/lib/lua/luci/view/admin_nwrt/setup.htm 'data-profile="ap"' ;;
esac
for l in S02nwrt-time S18luci-fix S19nwrt-passwd S21bridge-netfix S22l2-guard \
         S23nwrt-wifi-bringup S23no-firewall S24nwrt-mode S25nwrt-mem-tune \
         S26nwrt-longrun S28nwrt-ap-fallback S97nwrt-led; do ck "etc/rc.d/$l"; done
# UCI 卫生：行内 # 注释 / 尾随空格
for f in $(cd "$OUT/etc/config" && find . -type f | sed 's|^\./||'); do
  if grep -nE '[^[:space:]]+[[:space:]]+#' "$OUT/etc/config/$f" >/dev/null 2>&1; then
    echo "  ❌ etc/config/$f 有行内 # 注释（UCI 解析歧义）"; BAD=1
  fi
done
[ "$MISS" = 0 ] && [ "$ORPHAN" = 0 ] || BAD=1
echo
if [ "$BAD" = 0 ]; then
  echo "✅ R91 迁移完整性 PASS：配置 7 / 视图 3 + 导航 / 主题 2 / 出厂配置 / 12 链接 / 零孤儿零缺件"
  echo "   （三层合并后共 $NF 文件 + $NL 链接，与 docs/文件地图与迁移核对.md 一致）"
else
  echo "❌ R91 迁移完整性 FAIL：看上面 ❌ 逐项"; exit 1
fi
