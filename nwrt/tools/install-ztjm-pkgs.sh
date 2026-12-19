#!/bin/sh
# ============================================================
# install-ztjm-pkgs.sh  ——  R209  编译期拉取主题仓【最新安装包】进固件
#                          （动态发现版本/资产名 + 在线三路免疫 + 仓内全量兜底 + 编译前核验）
# 主题来源(唯一): https://github.com/gggbin2026/AP-WDS-ZTJM
#
# ★ R209 (#9 修复 + 借鉴 6.18 仓稳定编译机制 17e6f8f):
#   根因: 主题仓 R318 合包 ztjm-suite/Makefile 的 install 段引用
#   $(TOPDIR)/package/ztjm/<源包>/files/... (如 ztjm-role/files/etc/uci-defaults/31_...),
#   而 --map 旧版把 pkg 一律记 ztjm-suite → R205/R206 拼源路径全落空 → 补 0 项 →
#   只剩仓内旧兜底 → 10 个 R311/矩阵/mediaurlbase 判红(#9 实测同款)。
#   借鉴 6.18 仓: ① ztjm-fetch-apk.sh 遍历解包目录【全量落地】而不拼 install 段源路径;
#   ② unpack() 格式自适应(gzip member 逐个解); ③ ztjm-fill-vendor.sh 预置层兜底必件;
#   ④ preflight 锁 tag 避免编译中途发版错乱(5.4 已有 ZTJM_DISC_TAG 等价机制)。
#   落地: map 增第 5 列 srcpkg + 主路径按真实 data 成员名解包 + 解包失败时 R206
#   覆盖式补齐(在线源码树权威) + 源码树全量落位兜底(不依赖 map)。
# ★ R208: 主题仓 R318 单包化 —— packages=[ztjm-suite] / single_package=true,
#   compat.ipk 把 THEME/ROLE/RPCD 全映射到同一个合包 URL。本脚本用 ZTJM_DISC_EXPECT
#   与去重后的资产列表, 单包时只下载/校验/解包【一次】, 三包形态仍兼容; 不重复解包。
# ★ R207: 主题仓 main 可能被清空重建成文档仓 → 源码树由 preflight --map 自动降级到
#   最新正式 tag tarball; 固定清单 latest-release.json(README R312 契约)提供真实资产名
#   与 sha256, 不需要用户提供版本号/文件。主路径解包时读 control.tar.gz 的
#   Package/Version/Architecture 做"装得上"实证, 元数据写进固件版本戳可查。
# 主路径 : 拉 Release v<VERSION> 的 3 个 .ipk 安装包 → 解包(ar/data.tar.gz)
#          直接铺进 openwrt/files/ → 刷机开 LuCI 就是 ZTJM 主题与界面。
#          解包进 files/ 不经 opkg，故 ztjm-rpcd 的 x86_64 架构标记
#          对 5.4.164 / ipq50xx(32-bit arm) 不构成安装障碍(纯 shell 包)。
# 回退 A : Release 资产 CDN 不可达时，拉主题仓 main tarball，按三个包
#          Makefile 的 install 段把 package/*/files/ 源码等价铺进 files/。
# 回退 B : 仓内自带 nwrt/vendor/ztjm-theme/resources-5.4 (12 文件, 零联网)。
# R196  : 在线三路(Release ipk / codeload 源码树 / 仓内全量)任一环节异常都不再
#         让 set -e 静默退出; 三路之后统一从 nwrt/vendor/ztjm-full/ 补齐缺项,
#         只补缺不覆盖在线拉到的新版, 补齐后才跑断言 → 刷机必有主题+界面不白屏。
# 断言   : cascade.css / uci-defaults(mediaurlbase=/luci-static/ztjm) /
#          三按钮(ztjm-role) / 取数(ztjm-data) / lua controller 全在,
#          ZTJM_REQUIRED=1 时缺任一 → 判红拒编(防白屏/防空壳界面)。
# ============================================================
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="$WS/openwrt/files"
REPO="${ZTJM_REPO:-https://github.com/gggbin2026/AP-WDS-ZTJM}"
SUFFIX="${REPO#https://github.com/}"
OWNER="${SUFFIX%%/*}"; REPON="${SUFFIX#*/}"
# ★ R204: 版本/资产名不再靠 VER 拼接写死(-r1 / all / x86_64 后缀一变就拉不到)。
#   优先 source ztjm-preflight.sh --discover 的发现结果(真实 Release 资产名),
#   发现通道全失败才退回静态拼接, 并打显式警告(不静默降级到旧版)。
DISC=/tmp/ztjm-discovery.env
[ -s "$DISC" ] && . "$DISC"
VER="${ZTJM_VER:-${ZTJM_DISC_VER:-${ZTJM_DISC_MF_TAG:-}}}"
[ -n "$VER" ] || VER="$(curl -fsSL --max-time 30 "$REPO/raw/refs/heads/main/VERSION" 2>/dev/null | tr -d '\r\n ')"
[ -n "$VER" ] || { echo "[ztjm-pkgs] 🔴 版本无法确定(discovery/manifest/VERSION 全不可达), 拒绝静默用默认版本"; exit 1; }
VER="${VER#v}"
TAG="${ZTJM_TAG:-${ZTJM_DISC_TAG:-v$VER}}"
BASE="https://github.com/$OWNER/$REPON/releases/download/$TAG"
TARBALL="https://codeload.github.com/$OWNER/$REPON/tar.gz/refs/heads/main"
THEME="${ZTJM_DISC_THEME:-luci-theme-ap-wds-ztjm_${VER}-r1_all.ipk}"
ROLE="${ZTJM_DISC_ROLE:-ztjm-role_${VER}-r1_all.ipk}"
RPCD="${ZTJM_DISC_RPCD:-ztjm-rpcd_${VER}-r1_x86_64.ipk}"
[ -s "$DISC" ] || echo "[ztjm-pkgs] ⚠ 无 preflight 发现结果(资产名退回拼接), 主题仓改 PKGRELEASE/架构后缀会拉不到"
# ★ R208: 去重后的独立 ipk 资产列表(单包时 3 个键同值 → 1 个)
ASSETS="$(printf '%s\n' "$THEME" "$ROLE" "$RPCD" | awk '!seen[$0]++' | tr '\n' ' ')"
EXPECT="${ZTJM_DISC_EXPECT:-3}"
SINGLE="${ZTJM_DISC_SINGLE:-0}"
PKGS_LIST="${ZTJM_DISC_PACKAGES:-}"
DISC_NOTE="  动态发现: TAG=$TAG 资产源=${ZTJM_DISC_ASRC:-拼接兜底} tag源=${ZTJM_DISC_TSRC:-unknown} 口径=$([ "$SINGLE" = 1 ] && echo '单包合体' || echo '多包') 期望=$EXPECT"
TMP="$(mktemp -d /tmp/ztjm-pkgs.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
say(){ echo "[ztjm-pkgs] $*"; }
mkdir -p "$FILES"
[ -n "${DISC_NOTE:-}" ] && say "$DISC_NOTE"
say "  资产($EXPECT 个独立 ipk): $ASSETS"

# ---- ★ R207: ipk 控制元数据核验(实证"装得上") ----
# 读 ar 归档里 control.tar.gz → ./control, 取 Package/Version/Architecture;
# 要求是 24.10 口径 opkg 包(Architecture: all/x86_64, 不是 .apk)。
# 结果累积到 /tmp/ztjm-ipk-meta.env, 由版本戳写进固件, 刷机后 `cat /etc/ztjm-pkgs-release` 可查。
IPKMETA=/tmp/ztjm-ipk-meta.env
: > "$IPKMETA"
ipk_meta(){ # $1=ipk 路径 $2=资产名
  python3 - "$1" "$2" "$IPKMETA" <<'PYMETA' 2>/dev/null || return 1
import sys,tarfile,io
p,asset,out=sys.argv[1],sys.argv[2],sys.argv[3]
d=open(p,'rb').read()
if d[:8]!=b'!<arch>\n': sys.exit('不是 ipk(ar) 归档')
off=8; ctrl=b''; data=''
while off+60<=len(d):
    hdr=d[off:off+60]; name=hdr[0:16].decode().strip().rstrip('/')
    size=int(hdr[48:58].decode().strip()); body=d[off+60:off+60+size]
    if name=='control.tar.gz': ctrl=body
    if name.startswith('data.tar'): data=name
    off+=60+size+(size%2)
if not ctrl: sys.exit('缺 control.tar.gz(不是完整 opkg 包)')
if data not in ('data.tar.gz','data.tar.zst'): sys.exit('data 成员格式异常: '+str(data))
tf=tarfile.open(fileobj=io.BytesIO(ctrl),mode='r:gz')
c=''
for m in tf.getmembers():
    if m.name.lstrip('./')=='control': c=tf.extractfile(m).read().decode('utf8','replace'); break
if not c: sys.exit('control.tar.gz 内缺 control 文件')
kv={}
for l in c.splitlines():
    if ':' in l: k,v=l.split(':',1); kv[k.strip()]=v.strip()
pkg=kv.get('Package',''); ver=kv.get('Version',''); arch=kv.get('Architecture','')
if not pkg or not ver: sys.exit('control 缺 Package/Version')
if arch not in ('all','x86_64','ipq50xx','aarch64_cortex-a53'): sys.exit('架构非 24.10 口径: '+arch)
if not asset.startswith(pkg+'_') and not asset.startswith(pkg+'-'): sys.exit('资产名与控制文件 Package 不一致: '+asset+' vs '+pkg)
with open(out,'a',encoding='utf8') as f:
    f.write('IPK|%s|%s|%s|%s|%s\n'%(asset,pkg,ver,arch,data))
print('  [ipk-meta] %s: Package=%s Version=%s Arch=%s data=%s'%(asset,pkg,ver,arch,data))
PYMETA
}

# ---- 主路径: 拉 3 个 ipk 安装包 ----
PKG_OK=0
say "========== 主题来源(唯一) =========="
say "  $REPO  Release $TAG"
say "====================================="
for f in $ASSETS; do
  curl -fsSL --max-time 90 -o "$TMP/$f" "$BASE/$f" 2>/dev/null || { say "⚠ 下载失败: $f"; PKG_OK=0; break; }
  sz=$(stat -c%s "$TMP/$f" 2>/dev/null || echo 0)
  [ "$sz" -gt 4096 ] || { say "⚠ 文件过小(疑 403 页): $f ${sz}B"; PKG_OK=0; break; }
  # ★ R207: sha256 三重口径 —— 固定清单(强校验) / Release .sha256 / 都没有才放行
  got=$(sha256sum "$TMP/$f" | awk '{print $1}')
  case "$f" in
    "$THEME") msha="${ZTJM_DISC_MF_SHA_THEME:-}" ;;
    "$ROLE")  msha="${ZTJM_DISC_MF_SHA_ROLE:-}" ;;
    "$RPCD")  msha="${ZTJM_DISC_MF_SHA_RPCD:-}" ;;
    *) msha="" ;;
  esac
  if [ -n "$msha" ]; then
    [ "$msha" = "$got" ] || { say "🔴 固定清单 sha256 不符: $f (清单=$msha 实拉=$got)"; PKG_OK=0; break; }
    say "  ✅ 固定清单 sha256 校验通过: $f"
  elif curl -fsSL --max-time 30 -o "$TMP/$f.sha256" "$BASE/$f.sha256" 2>/dev/null; then
    want=$(awk '{print $1}' "$TMP/$f.sha256" | head -1)
    [ "$want" = "$got" ] || { say "⚠ sha256 不符: $f"; PKG_OK=0; break; }
  fi
  # ★ R207: 读 control.tar.gz 的 control 文件, 实证这是 24.10 口径的 opkg 包(不是 apk/zst 错配)
  ipk_meta "$TMP/$f" "$f" || { say "🔴 ipk 控制元数据异常: $f (装不上, 拒编)"; PKG_OK=0; break; }
  say "✅ 安装包: $f (${sz}B)"
done
# 用文件数判定(循环内不置位, 三个齐才算主路径成功)
n=$(find "$TMP" -maxdepth 1 -name '*.ipk' -size +4k | wc -l)
if [ "$n" -eq "$EXPECT" ]; then PKG_OK=1; else PKG_OK=0; fi
if [ "$PKG_OK" = 1 ]; then
  if [ "$SINGLE" = 1 ]; then say "解包 1 个 ipk 到固件 files/ (ar → data.tar.gz → files/; R318 单包一次铺齐全套)"
  else say "解包 $EXPECT 个 ipk 到固件 files/ (ar → data.tar.gz → files/)"; fi
  UNPACK_OK=1
    for f in $ASSETS; do
      # ★ R209 借鉴 6.18 unpack(): 24.10.8 SDK 可能产 data.tar.zst, 写死 .gz 会静默
      #   解包失败; ipk_meta 已记录真实成员名(IPKMETA 第 6 列), 按它选解压方式。
      DMEM="$(awk -F'|' -v a="$f" '$1=="IPK" && $2==a {print $6; exit}' "$IPKMETA" 2>/dev/null)"
      case "$DMEM" in data.tar.zst) : ;; *) DMEM=data.tar.gz ;; esac
      if command -v ar >/dev/null 2>&1; then
        # ★ R196: 原写法无 ||, 任一 ipk 成员名/压缩格式不符 → set -e 静默退出,
        #   CI 上只留 "安装包拉取脚本失败" 无诊断。改成显式降级, 由统一补齐兜底。
        if [ "$DMEM" = data.tar.zst ] && command -v zstd >/dev/null 2>&1; then
          ar p "$TMP/$f" data.tar.zst | zstd -dc | tar -x -C "$FILES" || { say "⚠ 解包失败(ar/zstd): $f"; UNPACK_OK=0; break; }
        else
          ar p "$TMP/$f" "$DMEM" | tar -xz -C "$FILES" || { say "⚠ 解包失败(ar): $f (成员=$DMEM)"; UNPACK_OK=0; break; }
        fi
      ar p "$TMP/$f" data.tar.gz | tar -xz -C "$FILES" || { say "⚠ 解包失败(ar): $f"; UNPACK_OK=0; break; }
    else  # 无 ar 时用 python 解 ar 归档
      python3 - "$TMP/$f" "$FILES" <<'PY'
import sys, tarfile, io
p, dest = sys.argv[1], sys.argv[2]
d = open(p,'rb').read()
assert d[:8] == b'!<arch>\n', '不是 ipk(ar) 包'
off = 8
while off + 60 <= len(d):
    hdr = d[off:off+60]; name = hdr[0:16].decode().strip(); size = int(hdr[48:58].decode().strip())
    body = d[off+60:off+60+size]
    if name.rstrip('/') in ('data.tar.gz','data.tar.zst'):
        if name.endswith('.gz'):
            tarfile.open(fileobj=io.BytesIO(body), mode='r:gz').extractall(dest)
        else:
            raise SystemExit('data.tar.zst 需 zstd 支持')
        break
    off += 60 + size + (size % 2)
else: raise SystemExit('ipk 内缺 data.tar.gz')
PY
      [ $? -eq 0 ] || { say "⚠ 解包失败(python): $f"; UNPACK_OK=0; break; }
    fi
  done
  if [ "$UNPACK_OK" = 1 ]; then
    if [ "$SINGLE" = 1 ]; then SRC="$TAG (ztjm-suite 单包合体, 1 个 ipk 装全套)"
    else SRC="$TAG ($EXPECT 个 ipk 安装包)"; fi
  else say "⚠ 主路径解包不完整 → 交给 R206 统一落位补齐(最新主题仓源码树, 不再是仓内旧快照)"; SRC="$TAG (ipk 解包部分失败)"; fi
else
  # ---- 回退 A: 主题仓 main tarball 源码树, 按 Makefile install 段铺 ----
  say "⚠ Release 安装包不可达 → 回退: 拉主题仓源码树按 Makefile install 段等价装包"
  # ★ R205: 源码树三级复用, 保证「发现版本 / Makefile 解析 / 铺文件」三者同源:
  #   ① preflight --map 已解压并解析过的源码目录(最可信, 与落位清单逐字节同源)
  #   ② preflight 缓存的 main tarball  ③ 自己现拉
  Z=""
  if [ -d "${ZTJM_DISC_SRC:-/none}/package" ]; then
    Z="$ZTJM_DISC_SRC"
    say "  复用 preflight 已解析的主题仓源码树(与 install 段落位清单同源)"
  else
    if [ -s "${ZTJM_DISC_TARBALL:-/none}" ]; then
      cp -f "$ZTJM_DISC_TARBALL" "$TMP/src.tgz" 2>/dev/null || :
      say "  复用 preflight 缓存的主题仓 main tarball(与发现版本同源)"
    fi
    if [ ! -s "$TMP/src.tgz" ]; then
      curl -fsSL --max-time 120 -o "$TMP/src.tgz" "$TARBALL" 2>/dev/null || :
    fi
    if [ -s "$TMP/src.tgz" ] && tar -xzf "$TMP/src.tgz" -C "$TMP" 2>/dev/null; then
      Z="$(find "$TMP" -maxdepth 1 -type d -name '*-main' | head -1)"
    fi
  fi
  if [ -n "$Z" ] && [ -d "$Z/package" ]; then
    P="$Z/package"
    mk(){ mkdir -p "$FILES/$(dirname "$1")"; }
    cpf(){ mk "$2"; cp -f "$1" "$FILES/$2"; case "$2" in
      usr/sbin/*|usr/bin/*|usr/libexec/*|etc/init.d/*|etc/uci-defaults/*|www/cgi-bin/*|*.sh) chmod 755 "$FILES/$2" ;; esac; }
    # luci-theme-ap-wds-ztjm: files/www/luci-static/ztjm/. + controller/. + view/ztjm/. + uci-defaults
    TB="$P/luci-theme-ap-wds-ztjm/files"
    if [ -d "$TB/www/luci-static/ztjm" ]; then
      mkdir -p "$FILES/www/luci-static/ztjm" "$FILES/usr/lib/lua/luci/controller" \
               "$FILES/usr/lib/lua/luci/view/ztjm" "$FILES/etc/uci-defaults"
      cp -R "$TB/www/luci-static/ztjm/." "$FILES/www/luci-static/ztjm/"
      cp -R "$TB/usr/lib/lua/luci/controller/." "$FILES/usr/lib/lua/luci/controller/"
      cp -R "$TB/usr/lib/lua/luci/view/ztjm/." "$FILES/usr/lib/lua/luci/view/ztjm/"
      cp -f "$TB/etc/uci-defaults/30_luci-theme-ap-wds-ztjm" "$FILES/etc/uci-defaults/"
      chmod 755 "$FILES/etc/uci-defaults/30_luci-theme-ap-wds-ztjm"
    fi
    # ztjm-role: 按 Makefile install 段逐项映射
    RB="$P/ztjm-role/files"
    [ -d "$RB" ] && {
      for pair in \
        'usr/sbin/ztjm-role:usr/sbin/ztjm-role' \
        'usr/libexec/rpcd/ztjm:usr/libexec/rpcd/ztjm' \
        'usr/lib/rpcd/acl.d/ztjm.json:usr/lib/rpcd/acl.d/ztjm.json' \
        'usr/lib/ztjm/ztjm-role.js:usr/lib/ztjm/ztjm-role.js' \
        'usr/share/luci/menu.d/ztjm-role.json:usr/share/luci/menu.d/ztjm-role.json' \
        'www/cgi-bin/ztjm-role:www/cgi-bin/ztjm-role' \
        'etc/config/ztjm:etc/config/ztjm' \
        'etc/init.d/ztjm-role:etc/init.d/ztjm-role' \
        'etc/uci-defaults/30_ztjm-role:etc/uci-defaults/30_ztjm-role' \
        'etc/uci-defaults/31_ztjm-plugin-policy:etc/uci-defaults/31_ztjm-plugin-policy' \
        'etc/uci-defaults/32_ztjm-version-adapt:etc/uci-defaults/32_ztjm-version-adapt' \
        'usr/sbin/ztjm-update:usr/sbin/ztjm-update'; do
        s="${pair%%:*}"; d="${pair#*:}"; [ -f "$RB/$s" ] && cpf "$RB/$s" "$d"
      done; }
    # ★ R203: 主题仓 R309/R310 插件管控清单(Primary 权威 + Auxiliary 辅助),
    #   与 ztjm-role Makefile install 段等价; 旧回退A漏装 → 主题仓配置不生效/31 走 fallback。
    for pair in \
      'etc/ztjm/plugin-policy-5.4.conf:etc/ztjm/plugin-policy-5.4.conf' \
      'etc/ztjm/plugin-policy-6.18.conf:etc/ztjm/plugin-policy-6.18.conf' \
      'etc/ztjm/plugin-policy-5.4.conf:usr/lib/ztjm/policy/plugin-policy-5.4.conf' \
      'etc/ztjm/plugin-policy-6.18.conf:usr/lib/ztjm/policy/plugin-policy-6.18.conf' \
      'etc/ztjm/version-adapt-matrix.conf:etc/ztjm/version-adapt-matrix.conf' \
      'lib/upgrade/keep.d/ztjm:lib/upgrade/keep.d/ztjm'; do
      s="${pair%%:*}"; d="${pair#*:}"; [ -f "$RB/$s" ] && cpf "$RB/$s" "$d"
    done
    # ztjm-rpcd: ztjm-data.sh → www/cgi-bin/ztjm-data
    DB="$P/ztjm-rpcd/files"
    [ -f "$DB/usr/bin/ztjm-data.sh" ] && cpf "$DB/usr/bin/ztjm-data.sh" 'www/cgi-bin/ztjm-data'
    [ -f "$DB/etc/uci-defaults/30_ztjm-rpcd" ] && cpf "$DB/etc/uci-defaults/30_ztjm-rpcd" 'etc/uci-defaults/30_ztjm-rpcd'
    # ★ R205: 自动铺「主题仓 Makefile install 段的全部落位」——主题仓以后新增
    #   uci-defaults / 配置 / keep.d 清单都自动跟上, 不再靠手工补 pair 列表。
    MAP="${ZTJM_DISC_MAP:-/tmp/ztjm-install-map.env}"
    AUTO=0
    if [ -s "$MAP" ]; then
      while IFS="$(printf '\t')" read -r pkg typ s d srcpkg; do
        [ -n "$d" ] || continue
        src="$P/${srcpkg:-$pkg}/files/$s"   # ★ R209: 源包≠发布包(合包引用其它包 files/)
        if [ "$typ" = D ]; then
          [ -d "$src" ] || continue
          mkdir -p "$FILES/$d"; cp -R "$src/." "$FILES/$d/" 2>/dev/null && AUTO=$((AUTO+1))
        else
          [ -f "$src" ] || continue
          mkdir -p "$FILES/$(dirname "$d")"; cp -f "$src" "$FILES/$d" 2>/dev/null || continue
          case "$d" in
            usr/sbin/*|usr/bin/*|usr/libexec/*|etc/init.d/*|etc/uci-defaults/*|www/cgi-bin/*|*.sh) chmod 755 "$FILES/$d" 2>/dev/null || : ;;
          esac
          AUTO=$((AUTO+1))
        fi
      done < "$MAP"
      say "  [R205] 按主题仓 Makefile install 段自动落位 $AUTO 项(含 32_ztjm-version-adapt / 适配矩阵 / keep.d)"
      # 把动态白名单写进装配树, 供 diy-part2 安全网放行(严格格式校验在 diy-part2 侧)
      ALLOW="${ZTJM_DISC_ALLOW:-/tmp/ztjm-uci-allow}"
      if [ -s "$ALLOW" ]; then
        mkdir -p "$FILES/etc/ztjm"
        cp -f "$ALLOW" "$FILES/etc/ztjm/uci-defaults.allow"
        say "  [R205] 写动态 uci-defaults 允许清单: $(tr '\n' ' ' < "$ALLOW")"
      fi
    else
      say "  ⚠ 无 install 段落位清单(自动解析不可用), 仅靠上面的静态 pair 兜底"
    fi
    TREE="${ZTJM_DISC_TREE:-main}"
    case "$TREE" in
      tag:*) SRC="$TAG 正式 tag 源码树(等价 install 段, 零 Release 依赖; main 已清空重建)" ;;
      *)     SRC="main 源码树(等价 install 段, 零 Release 依赖)" ;;
    esac
  else
    # ---- 回退 B(R196): 仓内全量 24 项, 零联网, 三按钮/取数/模板全齐 ----
    say "⚠ 主题仓 tarball 也不可达 → 回退仓内全量 vendor/ztjm-full"
    V="$WS/nwrt/vendor/ztjm-full"
    [ -d "$V" ] || V="$WS/sourcebuild/vendor/ztjm-full"
    if [ -d "$V" ]; then
      (cd "$V" && find . -type f) | while read -r p; do
        p="${p#./}"; [ -n "$p" ] || continue
        [ -s "$FILES/$p" ] && continue
        mkdir -p "$FILES/$(dirname "$p")"; cp -f "$V/$p" "$FILES/$p" 2>/dev/null || true
      done
      SRC="仓内全量 vendor/ztjm-full(零联网, 24 项)"
    else
      say "⚠ 仓内全量目录也不存在, 交给统一补齐/断言兜底"
      SRC="无(在线与仓内均不可达)"
    fi
  fi
fi

# ---- ★ R193: 补齐 LuCI 主题模板 + 取数端点口径(两仓对接断点) ----
# ① 主题包 uci-defaults 写 mediaurlbase=/luci-static/ztjm, 但三包只装了
#    usr/lib/lua/luci/view/ztjm/*.htm(用 <%+header%>), 没有 themes/ztjm/header.htm。
#    LuCI 5.4(Lua) dispatcher 按 mediaurlbase basename 找
#    view/themes/<name>/header.htm, 缺则 /cgi-bin/luci/ 与 /cgi-bin/luci/ztjm/*
#    渲染报错(固件仓 r29.17 实机踩过)。补纯 HTML 最小模板(不嵌 Lua 表达式, 零渲染风险), 只引本主题 CSS。
mkdir -p "$FILES/usr/lib/lua/luci/view/themes/ztjm"
cat > "$FILES/usr/lib/lua/luci/view/themes/ztjm/header.htm" <<'HDR'
<!DOCTYPE html>
<html lang="zh-CN">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>ZTJM</title>
<link rel="stylesheet" href="/luci-static/ztjm/css/cascade.css">
</head>
<body class="ztjm-luci">
HDR
cat > "$FILES/usr/lib/lua/luci/view/themes/ztjm/footer.htm" <<'FTR'
</body>
</html>
FTR
say "  ✅ 补 LuCI 主题模板 themes/ztjm/{header,footer}.htm (mediaurlbase=ztjm 不再报错)"

# ② ztjm.js 硬编码 API='/www/cgi-bin/ztjm-data', 而包装的是 www/cgi-bin/ztjm-data
#    → HTTP 实际是 /cgi-bin/ztjm-data; uhttpd 默认 home=/www 时
#    /www/cgi-bin/ztjm-data 会落到 /www/www/... → 404 → 界面数值全 "--"。
#    补一层同名转发(不改建包内容、不动 uhttpd 配置), 两个 URL 都能取数。
mkdir -p "$FILES/www/www/cgi-bin"
cat > "$FILES/www/www/cgi-bin/ztjm-data" <<'FWD'
#!/bin/sh
# R193: 兼容 ztjm.js 的 /www/cgi-bin/ztjm-data 口径 → 转发到真实取数 CGI
exec /www/cgi-bin/ztjm-data "$@"
FWD
chmod 755 "$FILES/www/www/cgi-bin/ztjm-data"
say "  ✅ 补取数转发 www/www/cgi-bin/ztjm-data (两处 URL 均可取数, 数值不再全 --)"

# ---- ★ R206 统一落位补齐: 三路之后, 从【最新主题仓源码树】按 Makefile install 段只补缺 ----
#   背景(#8 实测): CDN 在 GitHub runner 上可达 → 3 个 ipk 下载成功但解包部分失败 →
#   旧逻辑只走 R196 的仓内全量 vendor/ztjm-full(R190 旧快照 24 项), 而 R205 的自动落位
#   只写在回退 A 分支里 → 装配树缺 31/32/Primary/Auxiliary/适配矩阵/keep.d/allow,
#   --verify-tree 判红拒编(5 job × 10 errors = 50 errors)。
#   修法: 与走哪条路径无关, 在 R193 补丁后、R196 vendor 补齐前, 无条件按 --map 生成的
#   install 段落位清单从【主题仓最新 main 源码树】只补缺(不覆盖 ipk 主路径解包出的最新正式版);
#   并写动态 uci-defaults 允许清单。之后 vendor 只补 map 未覆盖的残余项, 不再有机会铺旧快照。
FILLSRC=""
[ -d "${ZTJM_DISC_SRC:-/none}/package" ] && FILLSRC="${ZTJM_DISC_SRC}/package"
[ -n "$FILLSRC" ] || { [ -d "${P:-/none}" ] && FILLSRC="$P"; }
MAP206="${ZTJM_DISC_MAP:-/tmp/ztjm-install-map.env}"
case "$MAP206" in none|'') MAP206="";; esac
FILLED206=0
  # ★ R209 借鉴 6.18 预置层: 主路径 ipk 解包未成功时, 装配树里若已有仓内旧兜底/回退B
  #   铺的旧版文件, "只补缺"会让旧版占位、新版进不来(#9 实锤)。在线源码树是权威 →
  #   覆盖式补齐; 主路径全解包成功(UNPACK_OK=1)时仍只补缺, 不覆盖在线正式 ipk 版。
  OW206=0; [ "${UNPACK_OK:-0}" = 1 ] || OW206=1
  say "  [R209] 落位模式: $([ "$OW206" = 1 ] && echo '覆盖式(主路径解包未成功, 在线源码树权威)' || echo '只补缺(ipk 已全解包)')"
if [ -n "$FILLSRC" ] && [ -n "$MAP206" ] && [ -s "$MAP206" ]; then
  DL="$TMP/r206-dirlist"
  while IFS="$(printf '\t')" read -r pkg typ s d srcpkg; do
    [ -n "$d" ] || continue
    src="$FILLSRC/${srcpkg:-$pkg}/files/$s"   # ★ R209: 按源文件真实所在包定位
    if [ "$typ" = D ]; then
      [ -d "$src" ] || continue
      (cd "$src" && find . -type f | sed 's#^\./##') > "$DL" 2>/dev/null || : > "$DL"
      while IFS= read -r rel; do
        [ -n "$rel" ] || continue
          [ "$OW206" = 0 ] && [ -s "$FILES/$d/$rel" ] && continue
        mkdir -p "$FILES/$d/$(dirname "$rel")" 2>/dev/null || continue
        if cp -f "$src/$rel" "$FILES/$d/$rel" 2>/dev/null; then FILLED206=$((FILLED206+1)); fi
      done < "$DL"
    else
      [ -f "$src" ] || continue
      [ "$OW206" = 0 ] && [ -s "$FILES/$d" ] && continue
      mkdir -p "$FILES/$(dirname "$d")" 2>/dev/null || continue
      cp -f "$src" "$FILES/$d" 2>/dev/null || continue
      case "$d" in
        usr/sbin/*|usr/bin/*|usr/libexec/*|etc/init.d/*|etc/uci-defaults/*|www/cgi-bin/*|*.sh) chmod 755 "$FILES/$d" 2>/dev/null || : ;;
      esac
      FILLED206=$((FILLED206+1))
    fi
  done < "$MAP206"
  say "  [R206] 按主题仓 Makefile install 段从最新源码树补齐 $FILLED206 项(只补缺, 不覆盖 ipk 解包出的在线新版)"
else
  say "  [R206] ⚠ 主题仓源码树/落位清单不可用, 只剩仓内兜底(核验将判红, 不放水)"
fi
# 动态 uci-defaults 允许清单: 无条件写(与主路径 ipk 全解包成功时也必须有, diy-part2 才能放行)
ALLOW206="${ZTJM_DISC_ALLOW:-/tmp/ztjm-uci-allow}"
if [ -s "$ALLOW206" ]; then
  mkdir -p "$FILES/etc/ztjm"
  cp -f "$ALLOW206" "$FILES/etc/ztjm/uci-defaults.allow" 2>/dev/null || :
  say "  [R206] 写动态 uci-defaults 允许清单: $(tr '\n' ' ' < "$ALLOW206")"
elif [ -n "$MAP206" ] && [ -s "$MAP206" ]; then
  mkdir -p "$FILES/etc/ztjm"
  awk -F'\t' '$4 ~ /^etc\/uci-defaults\// {n=$4; sub(/^.*\//,"",n); print n}' "$MAP206" | sort -u > "$FILES/etc/ztjm/uci-defaults.allow" 2>/dev/null || :
  say "  [R206] 从 install 段落位清单现推动态允许清单"
fi
# ★ R207: 最后兜底 —— 从【已装进固件的实存收敛脚本】现场生成 allow。
#   真值来自装配树本身(不是猜), 保证 main 被清空 / map 与清单都不可达时,
#   diy-part2 白名单与 --verify-tree 的动态 allow 项仍不会误判红。
if [ ! -s "$FILES/etc/ztjm/uci-defaults.allow" ]; then
  mkdir -p "$FILES/etc/ztjm"
  for x in "$FILES"/etc/uci-defaults/*; do
    [ -f "$x" ] || continue
    n="$(basename "$x")"
    case "$n" in [0-9][0-9]_ztjm-*|30_luci-theme-ap-wds-ztjm) echo "$n" ;; esac
  done | sort -u > "$FILES/etc/ztjm/uci-defaults.allow" 2>/dev/null || :
  say "  [R207] 从装配树实存收敛项现场生成动态允许清单: $(tr '\n' ' ' < "$FILES/etc/ztjm/uci-defaults.allow" 2>/dev/null)"
fi

  # ---- ★ R209 借鉴 6.18 仓 ztjm-fill-vendor.sh / ztjm-fetch-apk.sh unpack(): ----
  #   6.18 仓"编译很正常"的关键: 安装包落地失败不靠 Makefile install 段拼源路径,
  #   而是遍历解包目录【全量落地】 + 仓内预置层 nwrt/files/ 兜底必件 → 断言必过。
  #   5.4 等价做法(源用在线最新源码树而非仓内旧快照, 保留"不放水"口径):
  #   主路径 ipk 解包未成功(OW206=1)时, 直接遍历主题仓源码树 package/*/files/
  #   全量落地到装配树, 保证 R311 五件套/矩阵/keep.d/中文/新版 JS 一定进固件。
  if [ "${OW206:-0}" = 1 ] && [ -n "$FILLSRC" ] && [ -d "$FILLSRC" ]; then
    ALL209=0
    DL209="$TMP/r209-all-files"
    (cd "$FILLSRC" && find . -path '*/files/*' -type f | sed 's#^\./##') > "$DL209" 2>/dev/null || : > "$DL209"
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      case "$rel" in */files/*) : ;; *) continue ;; esac
      dst="${rel#*/files/}"
      [ -n "$dst" ] || continue
      src="$FILLSRC/$rel"
      mkdir -p "$FILES/$(dirname "$dst")" 2>/dev/null || continue
      cp -f "$src" "$FILES/$dst" 2>/dev/null || continue
      case "$dst" in
        usr/sbin/*|usr/bin/*|usr/libexec/*|etc/init.d/*|etc/uci-defaults/*|www/cgi-bin/*|*.sh) chmod 755 "$FILES/$dst" 2>/dev/null || : ;;
      esac
      ALL209=$((ALL209+1))
    done < "$DL209"
    # 两个改名映射(合包 install 段特有, 源码树目录里没有自然对应):
    # ztjm-rpcd/files/usr/bin/ztjm-data.sh → www/cgi-bin/ztjm-data (取数 CGI 真身)
    if [ -f "$FILLSRC/ztjm-rpcd/files/usr/bin/ztjm-data.sh" ]; then
      mkdir -p "$FILES/www/cgi-bin"
      cp -f "$FILLSRC/ztjm-rpcd/files/usr/bin/ztjm-data.sh" "$FILES/www/cgi-bin/ztjm-data" 2>/dev/null && chmod 755 "$FILES/www/cgi-bin/ztjm-data" 2>/dev/null
      ALL209=$((ALL209+1))
    fi
    say "  [R209] 借鉴 6.18 全量落地: 主题仓源码树 $ALL209 项进装配树(在线最新源, 非仓内旧快照)"
  fi

# 如实记录补齐来源(核验判据据此区分"最新主题仓"与"真·仓内旧兜底", 不是放水)
if [ -n "$FILLSRC" ] && [ -s "$FILES/etc/ztjm/uci-defaults.allow" ]; then
  SRC="$SRC + 主题仓 Makefile install 段落位补齐 ${FILLED206} 项"
else
  SRC="$SRC + 仅仓内兜底(主题仓源码树/落位清单不可用)"
fi

# ---- ★ R196 统一补齐: 三路之后, 从仓内全量把缺项补上(只补缺, 不覆盖在线新版) ----
FULL="$WS/nwrt/vendor/ztjm-full"
[ -d "$FULL" ] || FULL="$WS/sourcebuild/vendor/ztjm-full"
FILLED=0
if [ -d "$FULL" ]; then
  for p in $(cd "$FULL" && find . -type f | sed 's#^\./##'); do
    [ -n "$p" ] || continue
    [ -s "$FILES/$p" ] && continue
    mkdir -p "$FILES/$(dirname "$p")"
    if cp -f "$FULL/$p" "$FILES/$p" 2>/dev/null; then FILLED=$((FILLED+1)); fi
  done
  say "  [R196] 仓内全量补齐 $FILLED 项(在线已拉到的未被覆盖)"
else
  say "  [R196] ⚠ 仓内全量目录缺失: $FULL (将只靠断言判定)"
fi

# ---- ★ R200: 装配期"系统丝滑/页面流畅/长稳"幂等加固 ----
#   只动 openwrt/files 装配树; 锚点不匹配/新版主题仓 → 只警告不判红(继承 R196 免疫原则)
HARD="$(dirname "$0")/harden-ztjm-ui.sh"
[ -f "$HARD" ] || HARD="$WS/nwrt/tools/harden-ztjm-ui.sh"
[ -f "$HARD" ] || HARD="$WS/sourcebuild/tools/harden-ztjm-ui.sh"
if [ -f "$HARD" ]; then
  GITHUB_WORKSPACE="$WS" sh "$HARD" || say "  [R200] ⚠ 加固异常但非阻断(已保留原装配树)"
else
  say "  [R200] ⚠ 缺 harden-ztjm-ui.sh, 加固跳过(不判红)"
fi

# ---- 防白屏 / 防空壳界面断言 ----
MISS=0
for p in \
  'www/luci-static/ztjm/css/cascade.css' \
  'etc/uci-defaults/30_luci-theme-ap-wds-ztjm' \
  'usr/lib/lua/luci/controller/ztjm.lua' \
  'usr/sbin/ztjm-role' \
  'www/cgi-bin/ztjm-role' \
  'www/cgi-bin/ztjm-data' \
  'etc/config/ztjm' \
  'usr/lib/lua/luci/view/themes/ztjm/header.htm' \
  'www/www/cgi-bin/ztjm-data'; do
  [ -s "$FILES/$p" ] && say "  ✅ $p" || { say "  ❌ 缺 $p"; MISS=$((MISS+1)); }
done
# ★ R203: 旧断言只 grep '/luci-static/ztjm', 主题仓新版 R292 的**注释**里就有这串
#   (第 8 行 "/luci-static/ztjm/*.htm") → 断言被注释骗过, 根本没验 mediaurlbase 口径。
#   改成检查装配期归一后的真实设置行(R203 harden 在 exit 0 前写入)。
grep -q 'luci.main.mediaurlbase=/luci-static/ztjm' "$FILES/etc/uci-defaults/30_luci-theme-ap-wds-ztjm" 2>/dev/null \
  || { say "  ❌ mediaurlbase 口径不是 /luci-static/ztjm(主题仓 R292 不写, 需装配期归一)"; MISS=$((MISS+1)); }
# 版本戳(编译日志/刷机后都能看到主题从哪来)
mkdir -p "$FILES/etc"
{ echo "ZTJM_REPO=$REPO"; echo "ZTJM_TAG=$TAG"; echo "ZTJM_SOURCE=$SRC";
  echo "ZTJM_VER=$VER"; echo "ZTJM_ASSETS=$THEME $ROLE $RPCD"
  echo "ZTJM_DISC_SOURCE=${ZTJM_DISC_TSRC:-unknown}/${ZTJM_DISC_ASRC:-拼接兜底}"
  echo "ZTJM_BASELINE=${ZTJM_DISC_BASELINE:-unknown}"
  echo "ZTJM_FILL=R206:主题仓Makefile落位补齐 ${FILLED206:-0} 项(只补缺不覆盖在线版)"
  echo "ZTJM_DISC_TREE=${ZTJM_DISC_TREE:-unknown}"
  echo "ZTJM_MANIFEST=${ZTJM_DISC_MANIFEST_SRC:-no}"
  echo "ZTJM_SINGLE=$SINGLE"; echo "ZTJM_EXPECT=$EXPECT"
  echo "ZTJM_PACKAGES=${PKGS_LIST:-unknown}"; echo "ZTJM_ASSET_LIST=$ASSETS"
  echo "ZTJM_IPK_META=$([ -s "$IPKMETA" ] && tr '\n' ';' < "$IPKMETA" || echo none)"
  echo "ZTJM_PKGS=$ASSETS"; echo "ZTJM_BUILT=$(date -u +%FT%TZ)"; } > "$FILES/etc/ztjm-pkgs-release"
say "版本戳: $(cat "$FILES/etc/ztjm-pkgs-release" | tr '\n' ' ')"
if [ "$MISS" -gt 0 ]; then
  if [ "${ZTJM_REQUIRED:-1}" = 1 ]; then
    say "🔴 补齐后仍缺 $MISS 项(防白屏/防空壳), ZTJM_REQUIRED=1 判红拒编"; say "🔴 来源=$SRC 在线主键=$BASE 仓内全量=$FULL"; exit 1
  fi
  say "⚠ 缺 $MISS 项, ZTJM_REQUIRED≠1 仅警告继续"; exit 0
fi
say "✅ 主题+界面已进固件: 静态主题 / lua controller+view / uci-defaults 切 ztjm / 三按钮(ztjm-role) / 取数(ztjm-data)"

# ---- ★ R204: 编译前最后一道门禁 —— 核验「最新 / 适配 5.4 / 能长用」 ----
PRE="$(dirname "$0")/ztjm-preflight.sh"
[ -f "$PRE" ] || PRE="$WS/nwrt/tools/ztjm-preflight.sh"
[ -f "$PRE" ] || PRE="$WS/sourcebuild/tools/ztjm-preflight.sh"
if [ -f "$PRE" ]; then
  GITHUB_WORKSPACE="$WS" sh "$PRE" --verify-tree || {
    say "🔴 编译前核验未通过, 拒编(见上方 ❌ 项)"; exit 1; }
else
  say "⚠ 缺 ztjm-preflight.sh, 编译前核验跳过(建议补齐, 不判红)"
fi
