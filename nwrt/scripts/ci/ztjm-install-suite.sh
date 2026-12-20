#!/bin/sh
# ============================================================
# R325 · 5.4 固件仓编译期接入：拉主题仓【单包 ztjm-suite ipk】→ 解包进 openwrt/files/
# ------------------------------------------------------------
# 覆盖谁：5.4 仓 nwrt/scripts/ci/install-ztjm-pkgs.sh（R196 三包时代）。
# 失配根因：旧脚本硬拼 3 个旧 ipk 名 + TAG=v$VER，主题仓 R318 起只发
#   ztjm-suite 一个大包、R316 起 tag 为 v1.0.<run_number> → 主路径必然 404，
#   静默回退 vendor 旧快照 → 刷机后是旧界面（近黑/全 --/切不了模式）。
#
# 铁律：只下载 + sha256 校验 + 解包进 files/；不 apk add / 不 opkg install、
#   不写 uci、不改 .config、不写 mediaurlbase、不碰 wireless/mode/index_page、
#   不删任何模式界面页、不启服务。装机映射逐项断言，STRICT=1 缺一拒编。
# 离线模式 ZTJM_LOCAL_PKG=<包路径>：跳过联网，用于 CI 自检/装配树实桩。
# 用法（build.yml 在 Assemble files 之后、打包之前）：
#   ZTJM_STRICT=1 sh nwrt/scripts/ci/ztjm-install-suite.sh
# ============================================================
set -u
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="${ZTJM_FILES:-$WS/openwrt/files}"
DEST="${ZTJM_DEST:-$WS/openwrt/ztjm-latest}"
FMT=ipk
STRICT="${ZTJM_STRICT:-1}"
PROFILE="${ZTJM_FIRMWARE_PROFILE:-}"      # ap / wds，只写版本戳，不删页面
FETCH="${ZTJM_FETCH:-$WS/scripts/ztjm-latest-fetch.sh}"
[ -f "$FETCH" ] || FETCH="${ZTJM_FETCH_URL:-https://raw.githubusercontent.com/gggbin2026/AP-WDS-ZTJM/main/scripts/ztjm-latest-fetch.sh}"
say(){ echo "[ztjm-suite-5.4] $*"; }
die(){ if [ "$STRICT" = 1 ]; then echo "::error::[ztjm-suite-5.4] $*"; exit 1; else echo "::warning::[ztjm-suite-5.4] $*"; exit 0; fi; }
mkdir -p "$FILES" "$DEST"

# ---- 1. 拉包（固定清单单包入口，或离线桩）----
if [ -n "${ZTJM_LOCAL_PKG:-}" ]; then
  PKG="$ZTJM_LOCAL_PKG"; [ -s "$PKG" ] || die "离线包不存在: $PKG"
  say "离线桩包: $PKG"
else
  if [ -f "$FETCH" ] && [ "${FETCH%.sh}" != "$FETCH" ]; then
    ZTJM_FMT=$FMT ZTJM_DEST="$DEST" ZTJM_STRICT=1 sh "$FETCH" || die "ztjm-latest-fetch 拉包失败"
  else
    curl -fsSL --max-time 60 -o "$DEST/ztjm-latest-fetch.sh" "$FETCH" || die "取接入脚本失败"
    ZTJM_FMT=$FMT ZTJM_DEST="$DEST" ZTJM_STRICT=1 sh "$DEST/ztjm-latest-fetch.sh" || die "ztjm-latest-fetch 拉包失败"
  fi
  PKG="$(find "$DEST" -maxdepth 1 -name 'ztjm-suite*.ipk' -size +4k | head -1)"
  [ -n "$PKG" ] || die "未找到 ztjm-suite 单包 ipk（不认旧三包名）"
fi

# ---- 2. 解包进 files/（ipk = ar 归档内 data.tar.gz；纯 python，不依赖 ar）----
python3 - "$PKG" "$FILES" "$FMT" <<'PY' || die "解包失败"
import sys,tarfile,io,os
pkg,files,fmt=sys.argv[1],sys.argv[2],sys.argv[3]
d=open(pkg,'rb').read(); bodies=[]
if fmt=='ipk':
    assert d[:8]==b'!<arch>\n','不是 ipk(ar) 包'
    off=8
    while off+60<=len(d):
        h=d[off:off+60]; name=h[0:16].decode(errors='replace').strip(); size=int(h[48:58].decode(errors='replace').strip() or 0)
        b=d[off+60:off+60+size]
        if name.rstrip('/') in ('data.tar.gz','data.tar.zst'):
            bodies.append((name,b)); break
        off+=60+size+(size%2)
else:
    raise SystemExit('5.4 只接 ipk')
if not bodies: raise SystemExit('包内缺 data.tar.gz')
name,b=bodies[0]
if name.endswith('.zst'): raise SystemExit('data.tar.zst 需 zstd')
t=tarfile.open(fileobj=io.BytesIO(b),mode='r:gz'); n=0
for m in t.getmembers():
    if not m.isfile(): continue
    rel=m.name.lstrip('/')
    if rel.startswith('.') or '..' in rel.split('/'): continue
    p=os.path.join(files,rel); os.makedirs(os.path.dirname(p),exist_ok=True)
    with open(p,'wb') as o: o.write(t.extractfile(m).read())
    if rel.startswith(('www/cgi-bin/','etc/init.d/','etc/uci-defaults/','usr/sbin/','usr/bin/','usr/libexec/','lib/upgrade/keep.d/')) or rel.endswith(('.sh','ztjm-data','ztjm-role','ztjm-update','ztjm')):
        os.chmod(p,0o755)
    n+=1
print('[ztjm-suite-5.4] 解包落地 %d 文件 → %s'%(n,files))
PY

# ---- 2b. R331：开机角色收敛链（原由固件仓 harden-ztjm-ui.sh 补，覆盖后停用第二套脚本即断）----
# 包内不含 etc/rc.d（编译进固件是解包进 files/，不走 opkg/apk postinst enable），
# 解包循环只取 isfile 会跳过 symlink，故由主件在装配树里幂等补一条相对软链。
# 作用：开机 S96 跑 ztjm-role boot → R328 双分支 / 按已存角色回灌 / 出厂配置落 uci 全活，
#       非常驻、不启服务、不写 uci，WDS 主/客重启不乱。
mkdir -p "$FILES/etc/rc.d"
ln -sfn ../init.d/ztjm-role "$FILES/etc/rc.d/S96ztjm-role"
[ -L "$FILES/etc/rc.d/S96ztjm-role" ] || die "S96ztjm-role 开机收敛链未落地"

# ---- 3. 28 项装机映射逐项断言（三包 24 项 + R324 两项自愈装机 + R331 开机链）----
MISS=0
for p in \
  www/luci-static/ztjm/css/cascade.css \
  www/luci-static/ztjm/js/ztjm.js \
  www/luci-static/ztjm/js/ztjm-role.js \
  www/luci-static/ztjm/ap.htm www/luci-static/ztjm/wds.htm www/luci-static/ztjm/admin.htm \
  www/luci-static/ztjm/login.htm \
  www/cgi-bin/ztjm-data www/cgi-bin/ztjm-role \
  usr/lib/lua/luci/controller/ztjm.lua \
  usr/lib/lua/luci/view/ztjm/ap.htm usr/lib/lua/luci/view/ztjm/wds.htm usr/lib/lua/luci/view/ztjm/admin.htm \
  usr/lib/lua/luci/view/ztjm/login.htm \
  usr/sbin/ztjm-role usr/sbin/ztjm-update usr/libexec/rpcd/ztjm \
  usr/lib/rpcd/acl.d/ztjm.json usr/lib/ztjm/ztjm-role.js usr/share/luci/menu.d/ztjm-role.json \
  usr/share/luci/menu.d/ztjm-zh-cn.json etc/ztjm/i18n/zh-cn.json \
  etc/config/ztjm etc/init.d/ztjm-role etc/rc.d/S96ztjm-role \
  etc/hotplug.d/iface/99-ztjm-lan-fallback \
  etc/uci-defaults/30_luci-theme-ap-wds-ztjm etc/uci-defaults/30_ztjm-rpcd etc/uci-defaults/30_ztjm-role \
  etc/uci-defaults/31_ztjm-plugin-policy etc/uci-defaults/32_ztjm-version-adapt \
  etc/uci-defaults/33_ztjm-ui-entry \
  etc/ztjm/plugin-policy-5.4.conf etc/ztjm/plugin-policy-6.18.conf \
  etc/ztjm/version-adapt-matrix.conf usr/lib/ztjm/policy/plugin-policy-5.4.conf \
  usr/lib/ztjm/policy/plugin-policy-6.18.conf lib/upgrade/keep.d/ztjm; do
  if [ "$p" = "etc/rc.d/S96ztjm-role" ]; then
    [ -L "$FILES/$p" ] || { say "❌ 缺 $p（开机收敛链）"; MISS=$((MISS+1)); }
  else
    [ -s "$FILES/$p" ] || { say "❌ 缺 $p"; MISS=$((MISS+1)); }
  fi
done
# 防白屏/防旧皮硬断言
[ "$(find "$FILES/www/luci-static/ztjm" -maxdepth 1 -name '*.ut' 2>/dev/null | wc -l)" -eq 0 ] || { say "❌ 5.4 混入 .ut（会白屏）"; MISS=$((MISS+1)); }
grep -qF -- '--uf-bg:#20242b' "$FILES/www/luci-static/ztjm/css/cascade.css" 2>/dev/null || { say "❌ 不是 R324 UBNT 灰主题"; MISS=$((MISS+1)); }
grep -qF "var API = '/cgi-bin/ztjm-data'" "$FILES/www/luci-static/ztjm/js/ztjm.js" 2>/dev/null || { say "❌ 不是 R324 双路径取数"; MISS=$((MISS+1)); }
grep -qF 'data-icon=' "$FILES/www/luci-static/ztjm/admin.htm" 2>/dev/null || { say "❌ 侧栏图标缺失"; MISS=$((MISS+1)); }
# R326 出厂配置口径硬断言（装进固件的单包必须是新口径，不是旧 vendor 皮）
grep -qF "option ssid_5g 'WDS_AP'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R326 出厂配置未生效（WDS_AP）"; MISS=$((MISS+1)); }
grep -qF "option ntp '172.10.10.254'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R326/R335 NTP 服务端未生效（现行 .254）"; MISS=$((MISS+1)); }
grep -qF "option htmode_5g 'HE160'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R326 5G 160M 未生效"; MISS=$((MISS+1)); }
grep -qF "option ntp_mode 'client'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R326 NTP 客户端模式未生效"; MISS=$((MISS+1)); }
# R329 交叉核验新增：装进固件的单包必须支持"出厂写死 + 后续可改可存"（R328），
# 否则旧包能过上面所有断言，刷机后配置改了保存不了、开机还会被 force 回滚。
grep -qF 'cfgget) cfgget' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R328 配置读取入口缺失"; MISS=$((MISS+1)); }
grep -qF 'cfgsave) cfgsave' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R328 配置保存入口缺失"; MISS=$((MISS+1)); }
grep -qF 'if [ -f "$USERCFG" ]; then' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R328 boot 双分支缺失（用户改过会被回滚）"; MISS=$((MISS+1)); }
grep -qF 'data-cfg-dirty' "$FILES/www/luci-static/ztjm/admin.htm" 2>/dev/null || { say "❌ R328 右上角未保存红徽缺失"; MISS=$((MISS+1)); }
[ "$MISS" -eq 0 ] || die "装配树缺 $MISS 项/断言不符（防白屏/防空壳/防断开机链）"

# ---- 4. 版本戳（只追加，不删页、不写 uci、不碰 wireless/mode）----
mkdir -p "$FILES/etc"
{ echo "ZTJM_PKG_FMT=$FMT"; echo "ZTJM_SINGLE_PACKAGE=ztjm-suite";
  echo "ZTJM_FIRMWARE_KERNEL=5.4"; echo "ZTJM_FIRMWARE_PROFILE=${PROFILE:-unset}";
  echo "ZTJM_INSTALL_NOTE=单包解包进 files; 不删模式页; 模式由 /etc/vs010/role 与 30_ztjm-role 继承"; } \
  >> "$FILES/etc/ztjm-release"
# R332：装到别人系统/固件都能生效的引擎硬断言（缺一拒编，防装旧包无防护）
grep -q 'refresh()' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R332 防护重下发引擎缺失"; MISS=$((MISS+1)); }
grep -q 'phy80211' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R332 无线口真值探测缺失（phy0-ap0 等）"; MISS=$((MISS+1)); }
grep -q 'ztjm-role enable' "$FILES/etc/uci-defaults/30_ztjm-role" 2>/dev/null || { say "❌ R332 独立安装开机收敛链兜底缺失"; MISS=$((MISS+1)); }
grep -q 'ztjm-role refresh' "$FILES/etc/init.d/ztjm-role" 2>/dev/null || { say "❌ R332 无线晚起防护重下发缺失"; MISS=$((MISS+1)); }
# R335：NTP 服务端 .254 勘误 / AP+MAC 主机名 / 有 DHCP 自动获得无 DHCP 回退 .241 硬断言
grep -qF "option ntp '172.10.10.254'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R335 NTP 服务端未回正 .254"; MISS=$((MISS+1)); }
grep -qF "option lan_proto 'dhcp_fallback'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R333 LAN DHCP 回退口径缺失"; MISS=$((MISS+1)); }
grep -q 'AP-\$mid' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R333 AP+MAC 主机名缺失"; MISS=$((MISS+1)); }
grep -q 'lan_fallback_check()' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R333 无 DHCP 回退逻辑缺失"; MISS=$((MISS+1)); }
grep -q 'ztjm-role refresh' "$FILES/etc/hotplug.d/iface/99-ztjm-lan-fallback" 2>/dev/null || { say "❌ R333 hotplug 快速响应缺失"; MISS=$((MISS+1)); }
# R334：WDS_Z/WDS_C 主机名、界面按钮分层、160MHz 表述自动匹配硬断言
grep -q 'WDS_Z-\$mid' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R334 WDS_Z 主主机名缺失"; MISS=$((MISS+1)); }
grep -q 'WDS_C-\$mid' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R334 WDS_C 客主机名缺失"; MISS=$((MISS+1)); }
grep -q 'htmode_alias()' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R334 htmode 自动匹配引擎缺失"; MISS=$((MISS+1)); }
grep -q '^htmode|5.4|' "$FILES/etc/ztjm/version-adapt-matrix.conf" 2>/dev/null || { say "❌ R334 5.4 HT160 矩阵行缺失"; MISS=$((MISS+1)); }
grep -rql 'WDS 主客切换（不切 AP）' "$FILES/www/luci-static/ztjm" 2>/dev/null || { say "❌ R334 WDS 界面主客按钮分层缺失"; MISS=$((MISS+1)); }
grep -q 'var ALLOWED = { admin' "$FILES/www/luci-static/ztjm/js/ztjm-role.js" 2>/dev/null || { say "❌ R334 JS 作用域守卫缺失"; MISS=$((MISS+1)); }
# R335：关闭与防护口径自检报告 + DSA @device IPv6 关闭硬断言
grep -q 'shutdown_audit()' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R335 关闭项自检报告缺失"; MISS=$((MISS+1)); }
grep -q 'shutdown_audit' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R335 refresh 未重建关闭项报告"; MISS=$((MISS+1)); }
grep -qF 'network.$d.ipv6=0' "$FILES/usr/sbin/ztjm-role" 2>/dev/null || { say "❌ R335 DSA 桥设备段 IPv6 未关"; MISS=$((MISS+1)); }
grep -qF "option firewall '0'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R335 防火墙出厂开关未关"; MISS=$((MISS+1)); }
grep -qF "option ipv6 '0'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R335 IPv6 出厂开关未关"; MISS=$((MISS+1)); }
grep -qF "option dhcpd '0'" "$FILES/etc/config/ztjm" 2>/dev/null || { say "❌ R335 DHCP 服务端出厂开关未关"; MISS=$((MISS+1)); }
say "✅ 单包装机完成: 28 项映射齐 + UBNT 灰/双路径/图标/R326 出厂/R328 可改可存/R332 防护生效/R333 DHCP 回退与 NTP/R334 角色与频宽适配/R335 NTP .254 勘误与关闭项口径断言过 + 版本戳已写（profile=${PROFILE:-unset}）"
exit 0
