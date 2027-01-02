#!/bin/sh
# ============================================================
# R445 单轨化 · 6.18 固件仓编译期接入：按模式拉主题仓【对应模式主题包 apk】→ 解包进 openwrt/files/
# 🔴 R405 主题仓建议：每内核出三个模式主题包，主题包不再下发任何配置（不写 uhttpd /
#   /www/index.html / shadow / wireless / 网络），全部配置由固件仓编译期固化。
# ------------------------------------------------------------
# 覆盖谁：6.18 仓 nwrt/scripts/ci/ztjm-fetch-apk.sh（R170 三包时代）。
# 失配根因：旧脚本按 /releases 找 3 个旧 apk 名（luci-theme-ap-wds-ztjm/ztjm-rpcd/ztjm-role），主题仓 R318 起只发
#   ztjm-suite 一个大包、R316 起 tag 为 v1.0.<run_number> → 主路径必然 404，
#   die() 非 STRICT 时 exit 0 仅告警 → 回退 files 层 v1.0.1 静态界面 + vendor 旧包 → 刷机后是旧界面。
#
# 铁律：只下载 + sha256 校验 + 解包进 files/；不 apk add / 不 opkg install、
#   主题包全责（34 脚本单写 index_page）；不改 .config、不写 mediaurlbase、不碰 wireless/mode、
#   不删任何模式界面页、不启服务。装机映射逐项断言，STRICT=1 缺一拒编。
# 离线模式 ZTJM_LOCAL_PKG=<包路径>：跳过联网，用于 CI 自检/装配树实桩。
# 用法（build.yml 在 Assemble files 之后、打包之前）：
#   ZTJM_STRICT=1 sh nwrt/scripts/ci/ztjm-install-suite.sh
# ============================================================
set -u
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="${ZTJM_FILES:-$WS/openwrt/files}"
DEST="${ZTJM_DEST:-$WS/openwrt/ztjm-latest}"
FMT=apk
STRICT="${ZTJM_STRICT:-1}"
PROFILE="${ZTJM_FIRMWARE_PROFILE:-}"      # ap / wds，只写版本戳，不删页面
TRACK="${ZTJM_PACKAGE_TRACK:-}"
FW_MODE="${ZTJM_FIRMWARE_MODE:-${NWRT_MODE:-}}"
MODE_PKG="${ZTJM_MODE_PACKAGE:-}"
FETCH="${ZTJM_FETCH:-$WS/scripts/ztjm-latest-fetch.sh}"
[ -f "$FETCH" ] || FETCH="${ZTJM_FETCH_URL:-https://raw.githubusercontent.com/gggbin2026/AP-WDS-ZTJM/main/scripts/ztjm-latest-fetch.sh}"
say(){ echo "[ztjm-suite-6.18] $*"; }
die(){ if [ "$STRICT" = 1 ]; then echo "::error::[ztjm-suite-6.18] $*"; exit 1; else echo "::warning::[ztjm-suite-6.18] $*"; exit 0; fi; }
mkdir -p "$FILES" "$DEST"

# ---- 1. 拉包（固定清单单包入口，或离线桩）----
if [ -n "${ZTJM_LOCAL_PKG:-}" ]; then
  PKG="$ZTJM_LOCAL_PKG"; [ -s "$PKG" ] || die "离线包不存在: $PKG"
  say "离线桩包: $PKG"
else
  if [ -f "$FETCH" ] && [ "${FETCH%.sh}" != "$FETCH" ]; then
    ZTJM_FMT=$FMT ZTJM_KERNEL=6.18 ZTJM_DEST="$DEST" ZTJM_STRICT=1 sh "$FETCH" || die "ztjm-latest-fetch 拉包失败"
  else
    curl -fsSL --max-time 60 -o "$DEST/ztjm-latest-fetch.sh" "$FETCH" || die "取接入脚本失败"
    ZTJM_FMT=$FMT ZTJM_KERNEL=6.18 ZTJM_DEST="$DEST" ZTJM_STRICT=1 sh "$DEST/ztjm-latest-fetch.sh" || die "ztjm-latest-fetch 拉包失败"
  fi
  PKG="$(find "$DEST" -maxdepth 1 -name 'ztjm-suite*.apk' -size +4k | head -1)"
  [ -n "$PKG" ] || die "未找到 ztjm-suite 单包 apk（不认旧三包名）"
fi

# R405 双轨判定：转发版 ztjm-fetch-apk.sh 原签名不变，靠继承环境变量传 track。
if [ -z "$TRACK" ]; then
  case "$(basename "$PKG")" in ztjm-theme-*.apk) TRACK=mode ;; esac
fi
[ "$TRACK" = "mode" ] || die "R445 单轨收敛：主题包轨=$TRACK 不是 mode（拒编，绝不回退 34 项映射合包轨）"
[ -n "$MODE_PKG" ] || MODE_PKG="$(basename "$PKG")"
say "R405 轨=$TRACK / 模式=${FW_MODE:-unset} / 包名=$MODE_PKG"

# ---- R336：包体格式硬断言（内核↔格式，别把 6.18 的 apk 装进 5.4 / 反之）----
python3 - "$PKG" "$FMT" <<'PY' || die "包体格式与内核不符（拒绝把错格式包装进固件）"
import sys
p,fmt=sys.argv[1],sys.argv[2]
d=open(p,'rb').read()
if fmt=='ipk':
    import io,tarfile,gzip
    # R346：24.10 的 scripts/ipkg-build 产 gzip(tar of debian-binary/data.tar.gz/control.tar.gz)，
    # 头 1f8b08...（gzip -n）是合法 opkg ipk；不能把 gzip 头一律当 6.18 的 apk v2。
    AR = d[:8]==b'!<arch>\n'
    GZ = d.startswith(b'\x1f\x8b\x08')
    assert AR or GZ, '5.4/24.10 期望 ipk(ar 或 24.10 gzip-tar)，实得未知包体'
    ctl=b''; container=''
    if AR:
        assert b'debian-binary' in d[:4096] and b'control.tar.gz' in d[:4096] and b'data.tar.gz' in d[:65536], '缺 24.10 opkg 控制元数据'
        off=8
        while off+60<=len(d):
            h=d[off:off+60]; name=h[0:16].decode(errors='replace').strip(); size=int(h[48:58].decode(errors='replace').strip() or 0)
            b=d[off+60:off+60+size]
            if name.rstrip('/')=='control.tar.gz': ctl=b; break
            off+=60+size+(size%2)
        container='ar'
    else:
        raw=gzip.GzipFile(fileobj=io.BytesIO(d)).read()
        t=tarfile.open(fileobj=io.BytesIO(raw))
        names={m.name.lstrip('./').lstrip('/'):m for m in t.getmembers()}
        assert {'debian-binary','control.tar.gz','data.tar.gz'} <= set(names), \
            'gzip 头但 tar 内无 24.10 opkg 三件套（很可能拉到了 6.18 的 apk v2 段）'
        ctl=t.extractfile(names['control.tar.gz']).read()
        container='gzip-tar(24.10 opkg)'
    assert ctl, 'ipk 缺 control.tar.gz'
    t=tarfile.open(fileobj=io.BytesIO(ctl),mode='r:gz')
    c=t.extractfile('./control' if './control' in t.getnames() else 'control').read().decode(errors='replace')
    assert 'Architecture: all' in c, '控制元数据不是 Architecture: all（noarch 口径被破坏）'
    print('[ztjm-suite-%s] 包体校验 OK: ipk %s / debian-binary / control.tar.gz / Architecture: all'%(fmt,container))
else:
    # R344：25.12 现行 apk-tools v3 ADB 容器（ADBd）；旧 v2 gzip-tar 段仍兼容
    assert d[:4]==b'ADBd' or (d.startswith(b'\x1f\x8b\x08') and not d.startswith(b'!<arch>\n')), \
        '6.18/25.12 期望 apk v3 ADB 容器(ADBd) 或 v2 gzip-tar 段，实得非 apk 包（ipk 内 control.tar.gz 也带 gzip 头，必须排除 ar 头）'
    print('[ztjm-suite-%s] 包体校验 OK: apk %s'%(fmt,'v3 ADB 容器(ADBd)' if d[:4]==b'ADBd' else 'v2 gzip-tar 段'))
PY

# ---- 2. 解包进 files/（ipk = ar 归档内 data.tar.gz；纯 python，不依赖 ar）----
python3 - "$PKG" "$FILES" "$FMT" <<'PY' || die "解包失败/格式不支持: $(basename "$PKG")（前 16 字节 hex=$(head -c 16 "$PKG" | od -An -tx1 | tr -d ' \n')；file=$(file -b "$PKG")；期望 ipk=!<arch> ar / apk=ADBd(v3) 或 gzip-tar(v2)）"
import sys,tarfile,io,os
pkg,files,fmt=sys.argv[1],sys.argv[2],sys.argv[3]
d=open(pkg,'rb').read(); bodies=[]
# ---- R344：apk-tools v3 ADB 容器（ADBd）不能用 gzip-tar 段扫描解包 ----
# 25.12 的 .apk 是 adb 块序列（apk mkpkg 产出），官方口径用 apk extract 解；
# 优先 25.12 SDK 自带的 staging_dir/host/bin/apk，其次 PATH / ZTJM_APK_BIN。
if fmt=='apk' and d[:4]==b'ADBd':
    import subprocess,shutil
    cand=[os.environ.get('ZTJM_APK_BIN','')]
    sdk=os.environ.get('ZTJM_SDK_DIR','')
    if sdk: cand.append(os.path.join(sdk,'staging_dir','host','bin','apk'))
    cand += [shutil.which('apk') or '', shutil.which('apk.static') or '']
    exe=next((c for c in cand if c and os.path.isfile(c) and os.access(c,os.X_OK)),None)
    if not exe: raise SystemExit('apk v3 ADB 容器需 apk-tools 3 的 apk extract：设 ZTJM_APK_BIN 或 ZTJM_SDK_DIR（25.12 SDK 自带 staging_dir/host/bin/apk）')
    os.makedirs(files,exist_ok=True)
    r=subprocess.run([exe,'extract','--allow-untrusted','--destination',files,pkg],capture_output=True,text=True)
    if r.returncode!=0: raise SystemExit('apk extract 失败: '+(r.stderr or r.stdout)[:300])
    n=0
    for dp,_,fn in os.walk(files):
        for f in fn:
            q=os.path.join(dp,f); rel=os.path.relpath(q,files)
            if rel.startswith(('www/cgi-bin/','etc/init.d/','etc/uci-defaults/','usr/sbin/','usr/bin/','usr/libexec/','lib/upgrade/keep.d/')) or f.endswith(('.sh','ztjm-data','ztjm-role','ztjm-update','ztjm')):
                os.chmod(q,0o755)
            n+=1
    print('[ztjm-suite-6.18] apk v3 ADB 容器 extract 落地 %d 文件 → %s（%s）'%(n,files,exe))
    raise SystemExit(0 if n else 'apk extract 解包为空')
if fmt=='ipk' and d[:8]==b'!<arch>\n':
    off=8
    while off+60<=len(d):
        h=d[off:off+60]; name=h[0:16].decode(errors='replace').strip(); size=int(h[48:58].decode(errors='replace').strip() or 0)
        b=d[off+60:off+60+size]
        if name.rstrip('/') in ('data.tar.gz','data.tar.zst'):
            bodies.append((name,b)); break
        off+=60+size+(size%2)
elif fmt=='ipk' and d.startswith(b'\x1f\x8b\x08'):
    # R346：24.10 opkg ipk = gzip(外层 tar 含 debian-binary/data.tar.gz/control.tar.gz)，
    # 取外层 tar 里的 data.tar.gz 成员再按 gzip tar 解出真正装机文件。
    import gzip
    raw=gzip.GzipFile(fileobj=io.BytesIO(d)).read()
    outer=tarfile.open(fileobj=io.BytesIO(raw))
    got=None
    for m in outer.getmembers():
        n=m.name.lstrip('./').lstrip('/')
        if n=='data.tar.gz': got=outer.extractfile(m).read(); break
    assert got, '24.10 opkg ipk 外层 tar 缺 data.tar.gz'
    bodies.append(('data.tar.gz',got))
    print('[ztjm-suite] 识别 24.10 opkg ipk 的 gzip-tar 容器（R346）')
else:
    import gzip
    pos=0; n=0
    while True:
        i=d.find(b'\x1f\x8b\x08',pos)
        if i<0: break
        try:
            raw=gzip.GzipFile(fileobj=io.BytesIO(d[i:])).read()
            tt=tarfile.open(fileobj=io.BytesIO(raw))
            for m in tt.getmembers():
                if not m.isfile(): continue
                rel=m.name.lstrip('/')
                if rel.startswith('.') or '..' in rel.split('/'): continue
                p=os.path.join(files,rel); os.makedirs(os.path.dirname(p),exist_ok=True)
                with open(p,'wb') as o: o.write(tt.extractfile(m).read())
                if rel.startswith(('www/cgi-bin/','etc/init.d/','etc/uci-defaults/','usr/sbin/','usr/bin/','usr/libexec/','lib/upgrade/keep.d/')) or rel.endswith(('.sh','ztjm-data','ztjm-role','ztjm-update','ztjm')):
                    os.chmod(p,0o755)
                n+=1
            pos=i+len(raw)
        except Exception: pos=i+3
        if pos>=len(d): break
    print('[ztjm-suite-6.18] 解包落地 %d 文件 → %s'%(n,files))
    raise SystemExit(0 if n else 'apk 解包为空')
if not bodies: raise SystemExit('包内缺 data.tar.gz')
name,b=bodies[0]
if name.endswith('.zst'): raise SystemExit('data.tar.zst 需 zstd')
t=tarfile.open(fileobj=io.BytesIO(b),mode='r:gz'); n=0
for m in t.getmembers():
    if not m.isfile(): continue
    rel=m.name.lstrip('/')
    # R346：24.10 ipkg-build 的 data.tar.gz 成员名是 ./xxx（tar -cf - .），
    # 不归一化会被 startswith('.') 全跳过、落地 0 文件。
    while rel.startswith('./'): rel=rel[2:]
    if rel.startswith('.') or '..' in rel.split('/'): continue
    p=os.path.join(files,rel); os.makedirs(os.path.dirname(p),exist_ok=True)
    with open(p,'wb') as o: o.write(t.extractfile(m).read())
    n+=1
print('[ztjm-suite-6.18] 解包落地 %d 文件 → %s'%(n,files))
PY

# ---- R445 单轨 mode：主题包只装界面，配置全由固件仓固化 ----
  MMISS=0
  # 🔴 R449：按主题仓 v1.0.72 三模式包真实装机树逐项断言（Makefile install 段 14 文件）。
  #   R434/R435/R436/R437：删独立 admin.htm 面板（系统后台改走 ?admin=1 登录闸 → LuCI），
  #   新增 menu.d/ztjm-mode-link.json、两个重定向视图、随包图标 CSS。
  #   旧断言按 v1.0.62 的 11 文件树写死 admin.htm，拉到 v1.0.72 必在装配步死。
  for p in www/ztjm.html \
    www/luci-static/ztjm/css/cascade.css www/luci-static/ztjm/js/ztjm.js \
    www/luci-static/ztjm/login.htm \
    www/luci-static/ztjm/ztjm-menu-icons.css \
    www/cgi-bin/ztjm-data www/cgi-bin/ztjm-entry \
    usr/lib/ztjm/ztjm-entry-index.html \
    www/luci-static/resources/view/ztjm/mode.js \
    www/luci-static/resources/view/ztjm/upgrade.js \
    etc/ztjm/i18n/zh-cn.json usr/share/luci/menu.d/ztjm-zh-cn.json \
    usr/share/luci/menu.d/ztjm-mode-link.json; do
    [ -s "$FILES/$p" ] || { say "❌ R449 模式包缺 $p"; MMISS=$((MMISS+1)); }
  done
  # R434 零独立后台面板：包内不得再装 admin.htm（模式页与登录链已改走真 LuCI 后台）
  [ ! -s "$FILES/www/luci-static/ztjm/admin.htm" ] \
    || { say "❌ R434 主题包仍带 admin.htm 独立面板（与 v1.0.72 口径不符）"; MMISS=$((MMISS+1)); }
  # 按模式页：AP → ap.htm；WDS 主/客 → wds.htm（主题仓三模式包各自只带本模式界面）
  case "$FW_MODE" in
    ap) MP=ap.htm ;; wds-master|wds-client) MP=wds.htm ;; *) MP=ap.htm ;;
  esac
  [ -s "$FILES/www/luci-static/ztjm/$MP" ] || { say "❌ R407 模式包缺本模式界面 $MP"; MMISS=$((MMISS+1)); }
  # R435：模式页「系统后台」必须走 ?admin=1 登录闸，不再裸跳 admin.htm / /cgi-bin/luci/
  grep -qF 'href="/cgi-bin/ztjm-entry?admin=1"' "$FILES/www/luci-static/ztjm/$MP" 2>/dev/null \
    || { say "❌ R435 模式页 $MP 缺 ?admin=1 登录闸（进后台不弹登录界面）"; MMISS=$((MMISS+1)); }
  ! grep -qF 'admin.htm' "$FILES/www/luci-static/ztjm/$MP" 2>/dev/null \
    || { say "❌ R434 模式页 $MP 仍引用 admin.htm（包内已删，会 404）"; MMISS=$((MMISS+1)); }
  # R436/R437：真后台菜单 → 回模式界面 / 系统更新，两个视图只做重定向
  grep -qF 'admin/ztjm/upgrade' "$FILES/usr/share/luci/menu.d/ztjm-mode-link.json" 2>/dev/null \
    || { say "❌ R437 menu.d 缺系统更新节点"; MMISS=$((MMISS+1)); }
  grep -qF "location.replace('/cgi-bin/luci/admin/system/flash')" "$FILES/www/luci-static/resources/view/ztjm/upgrade.js" 2>/dev/null \
    || { say "❌ R437 upgrade.js 未指向 LuCI 原生备份/升级页"; MMISS=$((MMISS+1)); }
  grep -q 'ztjm-entry' "$FILES/www/ztjm.html" 2>/dev/null || { say "❌ R407 /www/ztjm.html 未指向 ztjm-entry"; MMISS=$((MMISS+1)); }
  # R407 交叉核验：包固化根入口 CGI 的 302 目标必须是【本次 FW_MODE 的界面页】，
  #   直接证明拉到的是 compat.apk.MODE 对应的那个模式包，不是别的模式/旧合包。
  grep -qF "/luci-static/ztjm/$MP" "$FILES/www/cgi-bin/ztjm-entry" 2>/dev/null \
    || { say "❌ R407 ztjm-entry 未固化到 $MP（拉错模式包/拿旧合包）"; MMISS=$((MMISS+1)); }
  # 主题包不再下发任何配置：不许装 /www/index.html、不许写 uhttpd / 配置 / 34 入口守卫 / 切换引擎
  for p in www/index.html etc/config/uhttpd etc/config/ztjm etc/uci-defaults/34_ztjm-entry-guard \
    www/cgi-bin/ztjm-role usr/sbin/ztjm-role etc/init.d/ztjm-role; do
    [ ! -s "$FILES/$p" ] || { say "❌ R407 主题包混入 $p（零配置/无切换引擎，应全归固件仓）"; MMISS=$((MMISS+1)); }
  done
  [ "$MMISS" -eq 0 ] || die "R449 模式包装配树缺/混入 $MMISS 项（按 v1.0.72 真包 14 文件树核验）"
  # ---- R437：UBNT 皮左侧菜单彩色图标覆盖层（幂等、只追加 CSS、缺皮不拦编译）----
  # 与主题仓 6.18 接线主件 R437 段同口径：@import 放末尾无效，*.ut/*.htm 一律不注入。
  # 本仓现行真后台用 ztjm 皮、无 ubnt/cascade.css 时只跳过覆盖层，不影响界面/数值/登录。
  UBNT_CSS="$FILES/www/luci-static/ubnt/cascade.css"
  ZTJM_ICONS="$FILES/www/luci-static/ztjm/ztjm-menu-icons.css"
  ZTJM_ICON_MARK='ZTJM_R437_MENU_ICONS'
  if [ -s "$ZTJM_ICONS" ] && [ -f "$UBNT_CSS" ]; then
    if ! grep -q "$ZTJM_ICON_MARK" "$UBNT_CSS" 2>/dev/null; then
      { printf '\n/* %s · R437 左侧菜单彩色图标覆盖层（追加，不改模板） */\n' "$ZTJM_ICON_MARK"
        cat "$ZTJM_ICONS"; } >> "$UBNT_CSS" 2>/dev/null
      say "R437 UBNT 皮左侧菜单彩色图标覆盖层已追加（一项一色一图标）"
    fi
  else
    say "⚠ R437 图标覆盖层跳过：ubnt/cascade.css 或随包 CSS 缺失（不拦编译）"
  fi
  mkdir -p "$FILES/etc"
  { echo "ZTJM_PKG_FMT=$FMT"; echo "ZTJM_SINGLE_PACKAGE=$MODE_PKG";
    echo "ZTJM_PACKAGE_TRACK=mode"; echo "ZTJM_FIRMWARE_MODE=${FW_MODE:-unset}";
    echo "ZTJM_FIRMWARE_KERNEL=6.18"; echo "ZTJM_PKG_MANAGER=apk";
    echo "ZTJM_INSTALL_NOTE=R405 主题包只装界面；uhttpd/shadow/wireless/network/主机名/NTP/时区全由固件仓编译期固化"; } \
    >> "$FILES/etc/ztjm-release"
  say "✅ R449 模式包装机完成：$MODE_PKG / 模式=${FW_MODE:-unset} / 界面=$MP / ztjm.html 入口 / ztjm-entry 固化目标核对 / 零配置下发（34 项映射不适用）"
  exit 0
