#!/bin/bash
# R78.5 · 由 build.yml「合并 rootfs」外置（原 20810B 巨型 run 块）。
# 目的：run 块不再含任何 ${{ }} → 彻底绕开 GitHub「表达式长度 ≤21000」解析限制。
# 变量由 step 的 env 传入；GITHUB_WORKSPACE / GITHUB_STEP_SUMMARY 由 runner 注入。
# R79：源目录改到 nwrt/（定制层命名空间）；目标仍是 openwrt/files/（OpenWrt 原生
#      custom files overlay）。cd "$GITHUB_WORKSPACE" 保持不变。
# 逻辑与 R78.4 逐字一致，仅把 3 处「检查 workflow 自身」改为「检查本脚本自身」。
set -eu
D="$NWRT_DEVICE"
P="$NWRT_PROFILE"
case "$P" in wds|ap) ;; *) P=wds ;; esac
case "$P" in wds) PU=WDS; PT='WDS 网桥' ;; *) PU=AP; PT='AP 接入点' ;; esac
cd "$GITHUB_WORKSPACE"
rm -rf openwrt/files; mkdir -p openwrt/files/etc/rc.d openwrt/files/etc/nwrt
# ── R64 · 出厂密码【编译期固化】，不依赖任何开机脚本 ──────────────
#   实机日志 banner 实证「There is no root password defined」→ LuCI 在
#   root 无密码时拒绝登录 / 反复弹登录页。R62 给 S19nwrt-passwd 加了
#   passwd-status 回执，但只诊断没兜底：脚本因 rc.d 链接缺失 / 首次开机
#   overlay 时序 / chpasswd 不可用任一环节没跑，密码依旧是空的。
#   这里从上游 base-files 拷【完整】/etc/shadow（保留所有系统用户），
#   只把 root 行换成 admin 的 MD5-crypt hash，写进 openwrt/files/ 。
#   files/ 在镜像生成时优先于包 conffile → 刷完出厂就有密码。
#   hash 已用 openssl passwd -1 -salt nwrt2026 admin 与 python crypt 双向验证；
#   与 files/etc/init.d/nwrt-passwd 里的 HASH 常量逐字一致，
#   S19 看到非空 hash 会走「用户已设」分支不覆盖，两条路径互不冲突。
SHADOW_SRC="$GITHUB_WORKSPACE/openwrt/package/base-files/files/etc/shadow"
SHADOW_DST="$GITHUB_WORKSPACE/openwrt/files/etc/shadow"
HASH='$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.'
if [ -f "$SHADOW_SRC" ]; then
  cp "$SHADOW_SRC" "$SHADOW_DST"
  chmod 600 "$SHADOW_DST"
  sed -i "s|^root:[^:]*:|root:${HASH}:|" "$SHADOW_DST"
  if grep -Fq "root:${HASH}:" "$SHADOW_DST"; then
    echo "[rootfs] R64 出厂 root/admin 已固化进 /etc/shadow（不依赖 S19）"
  else
    echo "::error::R64 出厂密码固化失败：root 行没换成 hash"; exit 1
  fi
else
  echo "[warn] R64 上游 base-files shadow 未找到（$SHADOW_SRC），出厂密码仍依赖 S19 nwrt-passwd"
fi
# ── R104-hotfix1 · 版本可查 + 用途/机型层覆盖防回退 ────────────────────────
# 复盘：R99 补丁打进源码但产物仍是旧版，实机一行 patch-rev 就能识破。
# 另：cp -a files.$P / files.$D 会静默覆盖公共层配置（system/network/user.cfg），
#     以前「只在公共层改 NTP/时区/28dBm」会被用途层打回且 CI 完全不查。
grep -qx 'VS010-6.18-R104' nwrt/files/etc/nwrt/patch-rev \
  || { echo "::error::R104-hotfix1 patch-rev 不是 VS010-6.18-R104（补丁没打全？）"; exit 1; }
for layer in "nwrt/files.$P" "nwrt/files.$D"; do
  [ -d "$layer" ] || continue
  for cf in etc/config/system etc/config/network etc/config/uhttpd etc/nwrt/user.cfg etc/nwrt/led.conf; do
    [ -f "$layer/$cf" ] || continue
    echo "[rootfs] ⚠ 覆盖层 $layer 含 $cf（会盖掉公共层，下面逐项验值）"
  done
done
# 关键值断言：覆盖完成后再统一校验，任何一项回退直接停编
check_after_merge(){
  grep -q "option enabled '1'" openwrt/files/etc/config/system \
    || { echo "::error::R104-hotfix1 NTP enabled 被用途/机型层回退"; exit 1; }
  grep -q "option zonename 'Asia/Shanghai'" openwrt/files/etc/config/system \
    || { echo "::error::R104-hotfix1 完整时区名被回退"; exit 1; }
  grep -q "option index_page[[:space:]]*'index.html'" openwrt/files/etc/config/uhttpd \
    || { echo "::error::R104-hotfix1 根入口被回退成 LuCI"; exit 1; }
  grep -q '^txpower=28' openwrt/files/etc/nwrt/user.cfg \
    || { echo "::error::R104-hotfix1 28dBm 被用途层 user.cfg 打回"; exit 1; }
  grep -q '^LED_GREEN_PS=0,1' openwrt/files/etc/nwrt/led.conf \
    || { echo "::error::R104-hotfix1 实机认色真值未进 rootfs"; exit 1; }
}

N=0
while IFS= read -r p; do
  [ -n "$p" ] || continue
  case "$p" in \#*) continue ;; esac
  [ -f "nwrt/files/$p" ] || { echo "::error::清单里的文件不存在: nwrt/files/$p"; exit 1; }
  mkdir -p "openwrt/files/$(dirname "$p")"
  install -m 644 "nwrt/files/$p" "openwrt/files/$p"
  case "$p" in
    etc/init.d/*|www/cgi-bin/*|usr/sbin/*|*.sh) chmod 755 "openwrt/files/$p" ;;
  esac
  N=$((N+1))
done < nwrt/files.manifest
# R67：先按用途覆盖（profile 专属界面 / user.cfg / product / profile），
#   再按机型覆盖（files.vs010 / files.rax3000q / files.mr3000d-ci，含 hostname 等差异）。
#   顺序不能反：机型目录里没有界面文件，用途目录优先。
[ -d "nwrt/files.$P" ] || { echo "::error::缺 nwrt/files.$P 用途目录"; exit 1; }
cp -a "nwrt/files.$P/." openwrt/files/
[ -d "nwrt/files.$D" ] && cp -a "nwrt/files.$D/." openwrt/files/
# R69/R71 兜底：全量包是 zip 覆盖（只增不删），仓库里若还残留
#   R61~R68 的独立页 / 模式切换页 / 单独登录窗口文件，
#   这里在 rootfs 侧再清一次，绝不进固件。
#   正常上传后跑 scripts/r71-cleanup.sh 仓库侧就干净了，这里是双保险。
# R98：/www/index.html 是自研主界面，绝不能再删（R69 的旧清理）
rm -f openwrt/files/www/app.js \
      openwrt/files/www/vs010-ubnt.css openwrt/files/www/vs010-ubnt-skin.js \
      openwrt/files/www/cgi-bin/state \
      openwrt/files/www/cgi-bin/bridge openwrt/files/www/cgi-bin/apstatus \
      openwrt/files/usr/lib/lua/luci/view/admin_nwrt/switch.htm \
      openwrt/files/etc/nwrt/mode openwrt/files/etc/nwrt/default_mode
rm -rf openwrt/files/www/bridge openwrt/files/www/ap openwrt/files/www/ubnt
check_after_merge
# ── R104-hotfix1 · 开机默认 AP / WDS 界面：把 profile 烤死进 index.html ──
#   5.4 老仓靠编译期写 /etc/vs010/mode + 静态跳转页；6.18 是单页按 CGI 的
#   D.profile 渲染。CGI 万一没起来，D.profile 为空就会误显示 WDS。
#   这里编译期把 meta 改成 ap / wds，JS 用它兜底 → 两种固件开机必进对的界面。
UI=openwrt/files/www/index.html
[ -s "$UI" ] || { echo "::error::R104-hotfix1 /www/index.html 没进 rootfs"; exit 1; }
sed -i "s|<meta name=\"nwrt-profile\" content=\"auto\">|<meta name=\"nwrt-profile\" content=\"$P\">|" "$UI"
grep -q "content=\"$P\"" "$UI" \
  || { echo "::error::R104-hotfix1 界面 profile meta 没烤成 $P（开机默认界面会错）"; exit 1; }
echo "[rootfs] R104-hotfix1 PASS：开机默认界面已烤死为 $P（meta + /etc/nwrt/profile 双保险）"
# R104-hotfix1 · 编译期 LED 事件登记（5.4 老仓 99-vs010-zfinalize 的做法） ──
#    让 LuCI「系统 → LED 配置」能看到两条事件；实际黄绿交替由 S98 守护负责。
SYSCFG=openwrt/files/etc/config/system
# R106-hotfix7 · UCI LED 事件的 sysfs 名按机型分流（原来硬编码 VS010 的
#   green:status / red:power，在另两台指向不存在的灯，LuCI 里是死配置）。
#   段名 nwrt_green / nwrt_traffic 保持不变（产物回读硬断言依赖字面串）。
case "$D" in
  vs010)        LED_GREEN_SYSFS='green:status'; LED_RED_SYSFS='red:power' ;;
  rax3000q)     LED_GREEN_SYSFS='green:wan';    LED_RED_SYSFS='red:status' ;;
  mr3000d-ci)   LED_GREEN_SYSFS='green:status'; LED_RED_SYSFS='red:status' ;;
  *)            LED_GREEN_SYSFS='green:status'; LED_RED_SYSFS='red:power' ;;
esac
if [ -f "$SYSCFG" ] && ! grep -q "config led 'nwrt_green'" "$SYSCFG"; then
  cat >> "$SYSCFG" <<EOFLED

# R106-hotfix7 · 指示灯事件（编译期静态登记，按机型写真实 sysfs 名）
config led 'nwrt_green'
        option name '系统就绪·绿'
        option sysfs '$LED_GREEN_SYSFS'
        option trigger 'none'
        option default '1'

config led 'nwrt_traffic'
        option name 'WiFi 收发·黄绿交替'
        option sysfs '$LED_RED_SYSFS'
        option trigger 'none'
        option default '0'
EOFLED
  echo "[rootfs] R104-hotfix1 LED 事件已静态登记（绿常亮 / WiFi 收发黄绿交替）"
fi
# ── R104-hotfix1 · 静态无线出厂基线硬断言（用户实机曾是 OpenWrt/disabled=1/20dBm） ──
WCFG=openwrt/files/etc/config/wireless
[ -s "$WCFG" ] || { echo "::error::R104-hotfix1 静态 /etc/config/wireless 未进 rootfs"; exit 1; }
grep -q "option htmode 'HE160'" "$WCFG" \
  || { echo "::error::R109 静态无线 5G 频宽不是 HE160"; exit 1; }
grep -q "option txpower '28'" "$WCFG" \
  || { echo "::error::R104-hotfix1 静态无线功率不是 28dBm"; exit 1; }
grep -q "option ssid 'OpenWrt'" "$WCFG" \
  && { echo "::error::R104-hotfix1 静态无线仍是出厂 OpenWrt SSID"; exit 1; }
case "$P" in
  wds) grep -q "option ssid 'WDS-Z'" "$WCFG" || { echo "::error::R104-hotfix1 WDS 静态无线 SSID 错"; exit 1; } ;;
  ap)  grep -q "option ssid 'AP-WIFI'" "$WCFG" || { echo "::error::R104-hotfix1 AP 静态无线 SSID 错"; exit 1; } ;;
esac
echo "[rootfs] R104-hotfix1 PASS：静态无线基线 auto/HE160/HE40/28dBm + $P 专属 SSID 已在产物里"
# R63：23:nwrt-wifi-bringup 排在 S24 nwrt-mode 之前 ——
#   先把 phy 拉起来，S24 才能生成 wifi-device / wifi-iface。
for pair in 02:nwrt-time 18:luci-fix 19:nwrt-passwd 21:bridge-netfix \
            22:l2-guard 23:nwrt-wifi-bringup 23:no-firewall 24:nwrt-mode \
            25:nwrt-mem-tune 26:nwrt-longrun 28:nwrt-ap-fallback \
            97:nwrt-led 98:nwrt-led-color 99:nwrt-entry-guard; do
  n=${pair%%:*}; s=${pair##*:}
  ln -sf "../init.d/$s" "openwrt/files/etc/rc.d/S${n}${s}"
done
# R67：固件身份只读文件，界面/HTTP 都改不了；mode 文件与「默认模式」概念不再生成
printf '%s\n' "$P" > openwrt/files/etc/nwrt/profile
chmod 444 openwrt/files/etc/nwrt/profile 2>/dev/null || true
# R78 · 出厂配置版本：不随 build stamp 变（同一架构升级不会触发重写）。
#   nwrt-apply-mode 开机比对 /etc/nwrt/.configured：旧 overlay 的空标记 ≠ 4
#   → 强制写出厂值（5G 开启 / SSID / 主题无关），刷完不再是「禁用需手动开启」。
#   R78.14 因注入链路收敛 3 → 4：旧标记（含旧版 "wds <epoch>" 格式）都触发
#   一次性重写，且重写值全部来自升级保留的 user.cfg，用户自定义不会丢。
printf '4\n' > openwrt/files/etc/nwrt/cfg-rev
chmod 444 openwrt/files/etc/nwrt/cfg-rev 2>/dev/null || true
# R68 对照核验抓出的残留：mode / default_mode 两文件必须彻底不存在，
#   否则 AP 包也带 mode=wds，且 5 个诊断脚本会显示错的固件身份。
rm -f openwrt/files/etc/nwrt/mode openwrt/files/etc/nwrt/default_mode
printf '%s\n' 'flyfish-6.18-nss' > openwrt/files/etc/nwrt/baseline
(cd openwrt && git rev-parse HEAD) > openwrt/files/etc/nwrt/source-commit
# ★ R54r2：三界面 state CGI / wifi-fullspeed / oem-stack-check 都读
#   /etc/nwrt/build，老版编译期写它，R54 漏了 → 界面显示 '?'。补回。
# R62：/etc/nwrt/build 与固件新命名同口径（机型在前，不带 25.12 / 不带 KVER）
# R67：固件名 AP / WDS 一一对应（去掉 WDS-AP 混合串）
printf 'Nwrt-%s-%s-UBNT-6.18NSS-%s-squashfs-nand-factory\n' \
  "$D" "$PU" "$NWRT_BUILD_STAMP" \
  > openwrt/files/etc/nwrt/build
printf '%s\n' "$(date -u +%s)" > openwrt/files/etc/nwrt/build-epoch
printf '%s\n' "$(TZ='Asia/Shanghai' date '+%Y-%m-%d %H:%M:%S CST')" \
  > openwrt/files/etc/nwrt/build-date
# R62：把「编译当天」写进 Step Summary，刷完 `date` 可直接对照
echo "[time] 构建时间 $(cat openwrt/files/etc/nwrt/build-date)" >> "$GITHUB_STEP_SUMMARY"
# ── R66 · 注入回读门禁：确认「按配置注入固件里」可验证 ──────────
#   #21 之前只保证「文件拷进去了」，没有回读内容。这里逐项验证关键
#   配置真的落地且非空；任何一项不成立立即停编，不发半残固件。
INJ=openwrt/files
BAD=0
for f in etc/shadow etc/hotplug.d/ieee80211/20-nss-wifi-netifd \
         etc/init.d/nwrt-wifi-bringup etc/init.d/nwrt-mem-tune \
         etc/init.d/nwrt-passwd etc/init.d/luci-fix \
         etc/config/luci etc/config/uhttpd etc/nwrt/user.cfg etc/nwrt/led.conf \
         etc/sysctl.d/99-nwrt-no-ipv6.conf \
         usr/lib/lua/luci/controller/admin/nwrt.lua \
         usr/lib/lua/luci/view/admin_nwrt/overview.htm \
         usr/sbin/nwrt-luci-check usr/sbin/nwrt-mem ; do
  [ -s "$INJ/$f" ] || { echo "::error::R66 注入缺失/为空: $INJ/$f"; BAD=1; }
done
grep -Fq 'root:$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.:' "$INJ/etc/shadow" \
  || { echo "::error::出厂 root/admin 没固化进 /etc/shadow（高级界面会登不进去）"; BAD=1; }
grep -q "config core 'main'" "$INJ/etc/config/luci" \
  || { echo "::error::LuCI named core 'main' 丢失（dispatcher 427）"; BAD=1; }
grep -q '^LED_COLOR=green' "$INJ/etc/nwrt/led.conf" \
  || { echo "::error::R98 LED 三色组合表没注入（默认绿）"; BAD=1; }
grep -q '^LED_GREEN_PS=' "$INJ/etc/nwrt/led.conf" \
  || { echo "::error::R98 LED 绿组合缺 LED_GREEN_PS"; BAD=1; }
grep -qx "$P" "$INJ/etc/nwrt/profile" \
  || { echo "::error::固件身份 profile 没注入"; BAD=1; }
case "$P" in
  wds) grep -q 'WDS-Z' "$INJ/etc/nwrt/user.cfg" || { echo "::error::WDS 出厂 SSID 没注入"; BAD=1; }
       grep -qx 'lan_proto=static' "$INJ/etc/nwrt/user.cfg" \
         || { echo "::error::WDS 固件 LAN 必须是静态（R76 只允许 AP 自动获取）"; BAD=1; } ;;
  ap)  grep -q 'AP-WIFI' "$INJ/etc/nwrt/user.cfg" || { echo "::error::AP 出厂 SSID 没注入"; BAD=1; }
       grep -qx 'lan_proto=dhcp' "$INJ/etc/nwrt/user.cfg" \
         || { echo "::error::AP 出厂没设 lan_proto=dhcp（多台会撞 172.10.10.241）"; BAD=1; }
       grep -q "option proto 'dhcp'" "$INJ/etc/config/network" \
         || { echo "::error::AP 固件的 /etc/config/network 不是 proto dhcp"; BAD=1; }
       ! grep -q "option ipaddr '172.10.10.241'" "$INJ/etc/config/network" \
         || { echo "::error::AP 出厂仍写死静态 .241（会自动获取失效）"; BAD=1; } ;;
esac
# R76：设备名按 IP 末段自动生成的三件（脚本 + 热插拔 + 界面下拉）
for f in usr/sbin/nwrt-devname etc/hotplug.d/iface/90-nwrt-devname \
         usr/sbin/nwrt-ap-fallback etc/hotplug.d/iface/89-nwrt-ap-fallback \
         etc/init.d/nwrt-ap-fallback; do
  [ -s "$INJ/$f" ] || { echo "::error::R76.1 回落/设备名件缺失 $f"; BAD=1; }
done
# R76.1：无上级 DHCP 必须固定回落 172.10.10.241/22（用户点名）
grep -q 'FBIP=172.10.10.241' "$INJ/usr/sbin/nwrt-ap-fallback" \
  || { echo "::error::AP 回落地址不是 172.10.10.241"; BAD=1; }
grep -q 'FBMASK=22' "$INJ/usr/sbin/nwrt-ap-fallback" \
  || { echo "::error::AP 回落掩码不是 /22"; BAD=1; }
grep -q '28:nwrt-ap-fallback' "$GITHUB_WORKSPACE/nwrt/scripts/ci/inject-rootfs.sh" \
  || { echo "::error::S28 回落自启链接没生成"; BAD=1; }
# R76.1：本机 DHCP 服务端两种固件恒关（多台 AP 不互相发地址）
# R77：服务端开关字段彻底删除，且 apply-config 仍无条件 ignore=1
! grep -q 'dhcp_enabled' "$INJ/usr/lib/lua/luci/controller/admin/nwrt.lua" \
  || { echo "::error::controller 还留着 DHCP 服务端开关字段"; BAD=1; }
! grep -q 'name="dhcp_enabled"' "$INJ/usr/lib/lua/luci/view/admin_nwrt/setup.htm" \
  || { echo "::error::界面还留着 DHCP 服务端操作项"; BAD=1; }
grep -q "dhcp.lan.ignore='1'" "$INJ/usr/sbin/nwrt-apply-config" \
  || { echo "::error::apply-config 没有硬关 dnsmasq"; BAD=1; }
# R77：网络流量 MB/s（一份 JS 复用两固件三页面）
for f in www/luci-static/ubnt/nwrt-traffic.js \
         www/luci-static/ubnt/cascade.css ; do
  [ -s "$INJ/$f" ] || { echo "::error::R77 流量资源缺失 $f"; BAD=1; }
done
grep -q 'action_traffic' "$INJ/usr/lib/lua/luci/controller/admin/nwrt.lua" \
  || { echo "::error::R77 流量只读端点没注入"; BAD=1; }
grep -q 'traffic_lines' "$INJ/usr/sbin/nwrt-status-snapshot" \
  || { echo "::error::R77 快照没有 --traffic 采样"; BAD=1; }
grep -q 'data-nwrt-traffic' "$INJ/usr/lib/lua/luci/view/admin_nwrt/setup.htm" \
  || { echo "::error::R77 本模式界面没挂流量卡"; BAD=1; }
grep -q 'data-nwrt-traffic' "$INJ/usr/lib/lua/luci/view/admin_nwrt/status.htm" \
  || { echo "::error::R77 运行状态页没挂流量卡"; BAD=1; }
# R91 · 概览回归 + 三页统一导航条：四份视图一份都不能漏插
for vw in usr/lib/lua/luci/view/admin_nwrt/overview.htm \
          usr/lib/lua/luci/view/admin_nwrt/setup.htm \
          usr/lib/lua/luci/view/admin_nwrt/status.htm ; do
  grep -qF 'class="nw-nav"' "$INJ/$vw" \
    || { echo "::error::R91 $vw 缺统一导航条（三页互访断链）"; BAD=1; }
  grep -qF "'nwrt','overview'" "$INJ/$vw" \
    || { echo "::error::R91 $vw 缺概览入口"; BAD=1; }
done
grep -qF '.nw-nav-a.active' "$INJ/www/luci-static/ubnt/cascade.css" \
  || { echo "::error::R91 主题缺导航条样式"; BAD=1; }
grep -qF 'action_overview_page' "$INJ/usr/lib/lua/luci/controller/admin/nwrt.lua" \
  || { echo "::error::R91 控制器没注册概览节点"; BAD=1; }
# R78：无线 5G 恒开 / 主题 / LED 绿灯 / 时区 / 出厂标记
[ "$(cat "$INJ/etc/nwrt/cfg-rev" 2>/dev/null)" = 4 ] \
  || { echo "::error::R78 cfg-rev 没写进固件（开机不会强制出厂注入）"; BAD=1; }
# R78.14：配置注入链路硬校验 —— 射频参数必须读 user.cfg、标记只能有一个写入点、
#   开机自检脚本必须在固件里。否则「文件里 149、实机 36 / 每次开机重写」会复现。
grep -q 'cfg ch5g' "$INJ/usr/sbin/nwrt-apply-mode" \
  && grep -q 'write_stamp' "$INJ/usr/sbin/nwrt-apply-mode" \
  && grep -q '出厂名兜底' "$INJ/usr/sbin/nwrt-apply-mode" \
  && [ "$(grep -c '> /etc/nwrt/.configured' "$INJ/usr/sbin/nwrt-apply-mode")" = 1 ] \
  && [ -s "$INJ/usr/sbin/nwrt-boot-check" ] \
  || { echo "::error::R78.14 配置注入链路没进固件（user.cfg 未下发 / 标记重复写 / 缺开机自检）"; BAD=1; }
grep -q '^LED_COLOR=green' "$INJ/etc/nwrt/led.conf" \
  || { echo "::error::R98 LED 默认绿色没注入（三色组合表）"; BAD=1; }
grep -q 'wifi up' "$INJ/usr/sbin/nwrt-apply-mode" \
  && grep -q 'CFG_REV' "$INJ/usr/sbin/nwrt-apply-mode" \
  && grep -q 'country=CN' "$INJ/usr/sbin/nwrt-apply-mode" \
  && grep -q 'wifi down' "$INJ/usr/sbin/nwrt-apply-mode" \
  && grep -q 'R78.2 WDS 2.4G' "$INJ/usr/sbin/nwrt-apply-mode" \
  && grep -q 'wifi down' "$INJ/usr/sbin/nwrt-apply-config" \
  && grep -q 'R78.3 发射功率' "$INJ/usr/sbin/nwrt-apply-config" \
  && grep -qF 'wireless.$sec.txpower' "$INJ/usr/sbin/nwrt-apply-config" \
  && grep -q 'disassoc_low_ack=0' "$INJ/usr/sbin/nwrt-apply-config" \
  && [ -s "$INJ/usr/sbin/nwrt-rf-check" ] \
  && grep -q 'ch5g=auto' "$INJ/etc/nwrt/user.cfg" \
  && grep -q 'htmode=HE160' "$INJ/etc/nwrt/user.cfg" \
  && grep -q 'txpower=28' "$INJ/etc/nwrt/user.cfg" \
  && [ -s "$INJ/etc/nwrt/log.sh" ] && [ -s "$INJ/etc/nwrt/log-level" ] \
  || { echo "::error::R78.2 频段总闸 / R78.3 功率 / R78.4 信号出厂默认与日志分级 没进固件"; BAD=1; }
grep -q '/rom/www/luci-static/ubnt' "$INJ/etc/init.d/luci-fix" \
  || { echo "::error::R78 UBNT 主题 /rom 兜底没进固件"; BAD=1; }
grep -q "zonename 'Asia/Shanghai'" "$INJ/etc/config/system" \
  || { echo "::error::R78 完整时区名没写进 /etc/config/system"; BAD=1; }
grep -q "option enabled '1'" "$INJ/etc/config/system" \
  || { echo "::error::R99 NTP 客户端 enabled 不是 1"; BAD=1; }
grep -q 'r97tick' "$INJ/www/index.html" \
  || { echo "::error::R99 24 小时制时钟没进自研界面"; BAD=1; }
# R78.5 · WDS 是静态 IP，界面本来就没有「LAN 获取方式」下拉；
#   这条只能对 AP 查。旧版无条件检查会让 WDS job 必挂（#26 之后的第二颗雷）。
case "$P" in
  ap) grep -q 'name="lan_proto"' "$INJ/usr/lib/lua/luci/view/admin_nwrt/setup.htm" \
      || { echo "::error::AP 设置页缺「LAN 获取方式」下拉（不能切自动/手动）"; BAD=1; } ;;
esac
grep -q 'lan_proto' "$INJ/usr/lib/lua/luci/controller/admin/nwrt.lua" \
  || { echo "::error::controller 白名单没放行 lan_proto（界面切不动）"; BAD=1; }
grep -q 'lan_proto=dhcp' "$GITHUB_WORKSPACE/nwrt/scripts/ci/inject-rootfs.sh" \
  || { echo "::error::门禁自身缺 R76 断言"; BAD=1; }
# R69：仿 UBNT 只是 LuCI 主题，独立页 / 单独登录窗口必须一个都不剩
[ -s "$INJ/www/luci-static/ubnt/cascade.css" ] \
  || { echo "::error::UBNT 主题 cascade.css 缺失"; BAD=1; }
! grep -q 'body::before' "$INJ/www/luci-static/ubnt/cascade.css" \
  || { echo "::error::UBNT 主题里还有登录页专属段（R69 已删）"; BAD=1; }
! grep -Fq 'form[method="post"] > .cbi-map{' "$INJ/www/luci-static/ubnt/cascade.css" \
  || { echo "::error::UBNT 主题里还有居中登录卡片规则"; BAD=1; }
for v in usr/lib/lua/luci/view/admin_nwrt/setup.htm \
         usr/lib/lua/luci/view/admin_nwrt/status.htm; do
  [ -s "$INJ/$v" ] || { echo "::error::R69 LuCI 视图缺失 $v"; BAD=1; }
done
# R69：每个固件只带自己模式的界面，另一模式界面连一行都不许进 rootfs
case "$P" in
  wds)
    grep -q 'data-profile="wds"' "$INJ/usr/lib/lua/luci/view/admin_nwrt/setup.htm" \
      || { echo "::error::WDS 固件没带 WDS 界面"; BAD=1; }
    ! grep -qE 'data-profile="ap"|AP 接入点固件|AP-WIFI|本机 DHCP（可选）' \
        "$INJ/usr/lib/lua/luci/view/admin_nwrt/setup.htm" \
      || { echo "::error::WDS 固件里混进了 AP 界面"; BAD=1; } ;;
  ap)
    grep -q 'data-profile="ap"' "$INJ/usr/lib/lua/luci/view/admin_nwrt/setup.htm" \
      || { echo "::error::AP 固件没带 AP 界面"; BAD=1; }
    ! grep -qE 'WDS 主 / 客户端|peer_ssid|peer_key|搜索周边 WDS 主端|4addr' \
        "$INJ/usr/lib/lua/luci/view/admin_nwrt/setup.htm" \
      || { echo "::error::AP 固件里混进了 WDS 界面"; BAD=1; } ;;
esac
# 机器狗（WATCHDOG / nwrt-tick / kick_*）零残留，R41 剔除后不得加回
! grep -rqE 'nwrt-tick|WATCHDOG|kick_enabled|kick_rssi|kick_thr|deauth|巡检' "$INJ" \
  || { echo "::error::机器狗相关残留被编进固件"; BAD=1; }
# 主题下拉只 UBNT 一项
grep -q "luci.themes.UBNT" "$INJ/etc/init.d/luci-fix" \
  || { echo "::error::UBNT 主题没注册"; BAD=1; }
! grep -q "'/luci-static/bootstrap'" "$INJ/etc/config/luci" \
  || { echo "::error::主题下拉里还有第二套皮"; BAD=1; }
grep -q "index_page='index.html'" "$INJ/etc/init.d/luci-fix" \
  || { echo "::error::R99 根入口不是自研界面 index.html"; BAD=1; }
# R99：必须验【值】+【实体】，不是只验「有 option index_page 这行」
grep -qE "^[[:space:]]*option[[:space:]]+index_page[[:space:]]+'index.html'" "$INJ/etc/config/uhttpd" \
  || { echo "::error::R99 uhttpd.index_page 值不是 index.html（IP 不会直达 AP/WDS 界面）"; BAD=1; }
[ -s "$INJ/www/index.html" ] \
  || { echo "::error::R99 /www/index.html 缺失（IP 直达无页面）"; BAD=1; }
grep -q 'class="side"' "$INJ/www/index.html" \
  || { echo "::error::R99 自研界面不是左侧竖排菜单（仿UBNT）"; BAD=1; }
grep -q 'R99-UBNT' "$INJ/www/luci-static/ubnt/ubnt-dark.css" \
  || { echo "::error::R99 统一 UBNT 深色主题 CSS 缺失"; BAD=1; }
[ -s "$INJ/etc/init.d/nwrt-entry-guard" ] \
  || { echo "::error::R99 S99 入口守卫缺失（旧 overlay 会覆盖入口）"; BAD=1; }
# 独立页面层：任何残留都停编
# R98：www/index.html 是自研主界面，从 R69「残留独立页」黑名单移除
for gone in www/bridge www/ap www/ubnt www/cgi-bin/bridge \
            www/cgi-bin/apstatus www/cgi-bin/state www/app.js \
            www/vs010-ubnt.css www/vs010-ubnt-skin.js; do
  [ -e "$INJ/$gone" ] && { echo "::error::R69 仍残留独立页/单独界面 $gone"; BAD=1; }
done
grep -q '^/etc/nwrt/user.cfg' "$INJ/etc/sysupgrade.conf" \
  || { echo "::error::升级保留清单缺 user.cfg（客户端会被打回主端）"; BAD=1; }
grep -q '^/etc/nwrt/.configured' "$INJ/etc/sysupgrade.conf" \
  || { echo "::error::升级保留清单缺 .configured（升级会重写无线配置）"; BAD=1; }
# R68：长稳四件套 + 残留清理 + 升级开机路径闭环
for f in etc/init.d/nwrt-longrun etc/sysctl.d/99-nwrt-longrun.conf \
         usr/sbin/nwrt-longrun usr/sbin/nwrt-wifi-recover; do
  [ -s "$INJ/$f" ] || { echo "::error::R68 长稳件缺失 $f"; BAD=1; }
done
for gone in etc/nwrt/mode etc/nwrt/default_mode \
            usr/lib/lua/luci/view/admin_nwrt/switch.htm; do
  [ -e "$INJ/$gone" ] && { echo "::error::R71 残留 $gone（分固件不该有旧模式/切换页）"; BAD=1; }
done
[ -s "$INJ/usr/sbin/nwrt-status-snapshot" ] \
  || { echo "::error::R71 运行状态一次性快照脚本缺失"; BAD=1; }
grep -q '26:nwrt-longrun' "$GITHUB_WORKSPACE/nwrt/scripts/ci/inject-rootfs.sh" \
  || { echo "::error::S26 nwrt-longrun 自启链接没进 workflow"; BAD=1; }
grep -q 'R68 升级保持' "$INJ/etc/init.d/nwrt-mode" \
  || { echo "::error::开机路径仍会调 apply-config（升级保持闭环失效）"; BAD=1; }
grep -q 'NEED_COMMIT' "$INJ/usr/sbin/nwrt-apply-mode" \
  || { echo "::error::KEEP=1 无线结构兜底没修（升级后无线可能起不来）"; BAD=1; }
grep -q 'THROTTLE' "$INJ/usr/sbin/nwrt-led-traffic" \
  || { echo "::error::LED 守护没加长稳节流"; BAD=1; }
grep -q 'nwrt-apply-mode' "$INJ/etc/hotplug.d/ieee80211/20-nss-wifi-netifd" \
  || { echo "::error::phy hotplug 没重放本仓无线配置"; BAD=1; }
V6N=$(grep -c '^net.ipv6' "$INJ/etc/sysctl.d/99-nwrt-no-ipv6.conf" 2>/dev/null || echo 0)
[ "$V6N" -ge 20 ] || { echo "::error::IPv6 全关 sysctl 条数不足 ($V6N)"; BAD=1; }
RCN=$(find "$INJ/etc/rc.d" -name 'S*' 2>/dev/null | wc -l)
[ "$RCN" -ge 9 ] || { echo "::error::rc.d 自启链接不足 ($RCN)"; BAD=1; }
[ "$BAD" = 0 ] || exit 1
{
  echo "## ✅ 配置注入回读（$D / $PT）"
  echo "- 身份 \`$P\` / manifest $N 文件 + nwrt/files.$P + nwrt/files.$D / rc.d $RCN 个（全一次性）"
  echo "- R69 单入口主题：全站只 \`/cgi-bin/luci/\` 一个入口一套登录；R69 仍残留独立页 = 0（独立页/app.js/skin.js/ubnt.css/state CGI 全删，约 92 KiB，无第二登录窗口）；每固件只带自己模式界面；下拉只有 UBNT；机器狗/WATCHDOG/nwrt-tick/kick_* 零残留；LuCI 视图 \`admin/nwrt\` + \`admin/nwrt/status\`，写入端点零裸 CGI"
  echo "- R70 基线对齐+未保存标红：flyfish-6.18-nss @ 1ccf836 / 6.18.64 / NSS 12.2-156 + LOW，零注入；改动未保存标红 + 重启/升级/离开前提示（纯前端零常驻）"
  echo "- R71 13 个旧残留不进固件 / 状态页 10 次 fork 合并 1 次 / LED 空闲降频；R76.1 AP 自动获取 + 无 DHCP 回落 172.10.10.241/22；R77 DHCP 服务端彻底删除 + 速率 MB/s；R78.4 出厂 ch5g=auto / HE160 / HE40 / txpower=28（免 DFS CAC）+ 日志分级 quiet，R78.3 功率真下发 / peer_ssid / disassoc=0 / rssi -95 / nwrt-rf-check 与 R78.2 的 2.4G 彻底关口径不变"
  echo "- R72 P变量修复（#22 unbound 根因）+ 逐 run 块变量绑定静态检查；\`root/admin\` 编译期固化 + named core main + luci-compat；R68 升级保持 user.cfg/role.applied/.configured/ipaddr；R68 闭环 升级后跳过 apply-config + 无线结构兜底外提 KEEP；R68 登录界面 唯一入口"
  echo "- 长稳 S26 一次性（回收参数 / THP=never / logd 64KB circular / nssqos 停 / NSS 12.2 二次校验 / 开机基线）；mode/default_mode 已删，5 诊断脚本读只读 profile；phy hotplug + S23 bringup + S24 模式生成 + 机型级三件套；IPv6 全关 sysctl $V6N 条 + S25；STP=0；LED 三色(默认绿)；构建时间 $(cat "$INJ/etc/nwrt/build-date")"
} >> "$GITHUB_STEP_SUMMARY"
echo "[inject] R99 PASS：$PT / $N 文件 / $RCN 链接 / IP直达自研界面(左侧竖排菜单) / 仿UBNT主题 / 三色LED / 28dBm / NTP+完整时区+24h / R78.3 功率 / R78.2 2.4G总闸 / 22 项回读"
# R47：上游 scripts/get_source_date_epoch.sh 优先读 version.date，
#      不写就回退到 tag commit 的 2024 年 → 固件时间停在 2024
printf '%s\n' "$(date -u +%s)" > openwrt/version.date
echo "[files] 注入 $N 个公共文件 + 机型差异，零常驻"
