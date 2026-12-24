#!/bin/sh
# R227 · 只做一件事 —— 拿主题仓最新 Release 的 .ipk 安装包, 解包装进固件 files/
# R227: 对齐主题仓 R346「24.10 opkg ipk 真口径」—— 24.10 scripts/ipkg-build 产出的合法
#   .ipk 是 gzip(tar of ./debian-binary ./data.tar.gz ./control.tar.gz)，头 1f8b08(gzip -n)，
#   不是 ar。R226 把 gzip 头一律判「拉到 6.18 的 apkg 错配」→ #13 把 v1.0.37 合法包误杀。
#   现按【外层 tar 成员】区分 24.10 opkg 三件套与 6.18 apk v2 段，两种 ipk 容器都验
#   control.tar.gz 的 Architecture: all；修 ./ 前缀归一化真缺口（旧循环会落地 0 文件）。
# R226: 修 v1.0.33 解包失败 —— 解包器升级为「通用 ar + 按魔数自适应解压 + R336 契约强校验」:
#   · ar 兼容 GNU 长名表(//、/N) / BSD 长名(#1/N) / 带或不带 / 后缀；data 段按 body 魔数
#     选 gz/zstd/xz/bz2/裸 tar，不再只看扩展名（SDK 换压缩器/改地址都不停编）。
#   · 清单 formats 段硬隔离（主题仓 R336：5.4=ipk=opkg=ar）+ 清单 sha256 强校验。
#   · 拉到 6.18 的 apk 体、sha 不符、包体坏 → 明确判红并打印诊断，不再含糊报"格式不支持"。
# R221 推倒: 拉包后【不改包内任何配置】(不归一 conffile / 不写 wireless / 不回灌 uci)。
#   配置 100% 由主题包安装文件自带, 保证别人单独用主题安装包也不缺配置。
# R218 · 对齐主题仓 R318 单包化 / latest-release.json schema 5：
#   清单递归只收【纯资产名】(过滤 latest_url/url 等完整 URL)，并校验恰好 1 个 ztjm-suite*.ipk
# R223: 修 v1.0.32 SDK ipk 的 ar 成员名带 / 后缀导致的解包误判(对齐主题仓 R325 主件口径)。
# 不做任何 Rxxx 兜底/补齐/加固/54 项核验; 拉不到或解包不全就判红(不放水)。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="$WS/openwrt/files"
REPO="${ZTJM_REPO:-https://github.com/gggbin2026/AP-WDS-ZTJM}"
SUF="${REPO#https://github.com/}"; OWNER="${SUF%%/*}"; REPON="${SUF#*/}"
say(){ echo "[ztjm] $*"; }
mkdir -p "$FILES"

# 最新正式 Release: 固定清单 → GitHub API → atom → expanded_assets, 只认 v* 与 .ipk
TAG=""; ASSETS=""; SRC=""
MAN="$REPO/releases/latest/download/latest-release.json"
if curl -fsSL --max-time 30 "$MAN" -o /tmp/ztjm-manifest.json 2>/dev/null; then
  TAG="$(python3 - /tmp/ztjm-manifest.json <<'PY'
import json,sys
try: d=json.load(open(sys.argv[1],encoding='utf8'))
except Exception: raise SystemExit(0)
t=str(d.get('tag') or d.get('tag_name') or '')
if not t.startswith('v'): raise SystemExit(0)
def walk(x):
    if isinstance(x,dict):
        for v in x.values(): yield from walk(v)
    elif isinstance(x,list):
        for v in x: yield from walk(v)
    elif isinstance(x,str) and x.endswith('.ipk') and '/' not in x: yield x
print(t)
for a in sorted(set(walk(d))): print(a)
PY
)"
  [ -n "$TAG" ] && { SRC=manifest; ASSETS="$(echo "$TAG"|tail -n +2|tr '\n' ' ')"; TAG="$(echo "$TAG"|head -1)"; }
fi
if [ -z "$TAG" ]; then
  API="https://api.github.com/repos/$OWNER/$REPON/releases/latest"
  if curl -fsSL --max-time 30 -H 'Accept: application/vnd.github+json' "$API" -o /tmp/ztjm-api.json 2>/dev/null; then
    TAG="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf8"));t=str(d.get("tag_name",""));print(t if t.startswith("v") else "")' /tmp/ztjm-api.json)"
    ASSETS="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf8"));print(" ".join(a["name"] for a in d.get("assets",[]) if a["name"].endswith(".ipk")))' /tmp/ztjm-api.json)"
    [ -n "$TAG" ] && [ -n "$ASSETS" ] && SRC=api
  fi
fi
if [ -z "$TAG" ]; then
  TAG="$(curl -fsSL --max-time 30 "$REPO/releases.atom" 2>/dev/null \
        | grep -oE '<title>v[0-9][^<]*</title>' | head -1 | sed -e 's/<[^>]*>//g' -e 's/^ *//' -e 's/ *$//' || true)"
  [ -n "$TAG" ] && SRC=atom
fi
if [ -z "$ASSETS" ] && [ -n "$TAG" ]; then
  ASSETS="$(curl -fsSL --max-time 30 "$REPO/releases/expanded_assets/$TAG" 2>/dev/null \
        | grep -oE '[A-Za-z0-9_.+-]+\.ipk' | awk '!s[$0]++' | tr '\n' ' ')"; SRC=expanded_assets
fi
[ -n "$TAG" ] && [ -n "$ASSETS" ] || { echo "::error::[ztjm] 拿不到主题仓最新 Release 安装包(清单/API/atom/expanded_assets 全失败)"; exit 1; }
N=0; for a in $ASSETS; do N=$((N+1)); done
say "最新主题: $TAG / $N 个 ipk / 发现源=$SRC"
# R218：主题仓 R318 硬护栏 CNT=1（每内核 1 个 ztjm-suite 大包），本仓只认纯资产名且恰好 1 个
[ "$N" -eq 1 ] || { echo "::error::[ztjm] 单包化契约被破: 期望 1 个 ipk, 实得 $N 个 ($ASSETS)"; exit 1; }
case "$ASSETS" in
  ztjm-suite*) : ;;
  *) echo "::error::[ztjm] 资产不是主题仓单包 ztjm-suite: $ASSETS"; exit 1 ;;
esac
say "  ✅ 单包化契约对齐(主题仓 R318 / schema5): $ASSETS"
say "资产: $ASSETS"

# ---- R336 契约核验（主题仓 latest-release.json formats 段：内核↔格式硬隔离 + sha256 强校验）----
# 只在固定清单/API JSON 实读成功时硬断言；atom / expanded_assets 降级路径只软提示（不判红、不猜）。
rm -f /tmp/ztjm-want-sha256
CJ=""
[ -s /tmp/ztjm-manifest.json ] && CJ=/tmp/ztjm-manifest.json
[ -z "$CJ" ] && [ -s /tmp/ztjm-api.json ] && CJ=/tmp/ztjm-api.json
if [ -n "$CJ" ]; then
  python3 - "$CJ" <<'PYCONTRACT' || { echo "::error::[ztjm] 主题仓清单 formats 契约与 5.4 内核不符（R336 双内核格式硬隔离）"; exit 1; }
import json,sys
d=json.load(open(sys.argv[1],encoding='utf8'))
f=(d.get('formats') or {}).get('ipk')
if isinstance(f,dict):
    ks=str(f.get('kernel_series','')); pm=str(f.get('package_manager','')); em=str(f.get('expected_magic',''))
    print('[ztjm] R336 formats.ipk: kernel_series=%s / package_manager=%s / expected_magic=%s' % (ks,pm,em))
    if ks and ks!='5.4': raise SystemExit('formats.ipk.kernel_series=%s != 5.4（拉到 6.18 口径的发布）' % ks)
    if pm and pm!='opkg': raise SystemExit('formats.ipk.package_manager=%s != opkg' % pm)
    # R346: ipk 两种合法容器 = ar:!<arch>+…(基准) 与 ipk:gzip-tar(24.10 opkg)(现行)
    okmagic = (not em) or ('ar' in em.lower()) or ('24.10 opkg' in em) or ('gzip-tar' in em.lower())
    if not okmagic: raise SystemExit('formats.ipk.expected_magic=%s 不在 ipk 双容器允许集（5.4 只接 ar 或 24.10 gzip-tar opkg）' % em)
    ma = f.get('magic_actual',''); al = f.get('magic_allowed') or []
    if ma or al: print('[ztjm] R346 formats.ipk: magic_actual=%s / magic_allowed=%s' % (ma, ' | '.join(map(str,al))))
    if ma and ma not in ('ar:!<arch>+debian-binary+control.tar.gz+data.tar.gz','ipk:gzip-tar(24.10 opkg)'):
        raise SystemExit('formats.ipk.magic_actual=%s 不是 ipk 双容器之一（清单说谎/串包）' % ma)
else:
    print('[ztjm] ℹ 清单无 formats.ipk 段（老 schema），跳过格式硬隔离断言')
# 资产 sha256：R336 新结构 assets.ipk.ztjm-suite / 旧结构 ipk.ztjm-suite 都认
a=None
for path in (('assets','ipk','ztjm-suite'),('ipk','ztjm-suite')):
    x=d
    for k in path:
        x=x.get(k) if isinstance(x,dict) else None
    if isinstance(x,dict) and x.get('sha256'): a=x['sha256']; break
if a:
    open('/tmp/ztjm-want-sha256','w').write(str(a).strip()+'\n')
    print('[ztjm] ✅ 清单 sha256 已取，下载后强校验')
else:
    print('[ztjm] ℹ 清单未给 sha256，跳过（不猜、不判红）')
PYCONTRACT
  say "  ✅ R336 契约核验完成（5.4/ipk/opkg/ar + 清单 sha256）"
fi

BASE="$REPO/releases/download/$TAG"
TMP="$(mktemp -d /tmp/ztjm.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
for a in $ASSETS; do
  curl -fsSL --retry 3 --max-time 300 "$BASE/$a" -o "$TMP/$a" || {
    echo "::error::[ztjm] 下载失败: $a (tag=$TAG)"; exit 1; }
  [ "$(stat -c%s "$TMP/$a")" -gt 4096 ] || { echo "::error::[ztjm] 资产过小: $a"; exit 1; }
  if [ -s /tmp/ztjm-want-sha256 ]; then
    WANT="$(head -1 /tmp/ztjm-want-sha256)"; GOT="$(sha256sum "$TMP/$a" | awk '{print $1}')"
    [ "$GOT" = "$WANT" ] || { echo "::error::[ztjm] 包体 sha256 与清单不符: 期望 $(printf '%.16s' "$WANT")… 实得 $(printf '%.16s' "$GOT")…（CDN 给错内容/清单与产物不同步）"; exit 1; }
    say "  ✅ 包体 sha256 与清单一致 ($(printf '%.16s' "$GOT")…)"
  fi
  say "  ✅ $a ($(stat -c%s "$TMP/$a")B)"
done

# 解包: R227 对齐主题仓 R346 —— ipk 双容器(ar / 24.10 gzip-tar) + 通用 ar + 魔数自适应
#   根因: 主题仓 v1.0.32 起用 24.10 SDK 出 ipk, ar 成员名带 / 后缀(如 data.tar.gz/),
#         旧写法 `ar t | grep -E '^data.tar.(gz|zst)$'` 匹配不上 → 误判"不是 opkg ipk" → 停编。
#   兼容: 带/不带 / 后缀的 data.tar.gz / data.tar.zst; zst 走 zstd -dc; 拒绝路径穿越; 执行位同官方主件。
#   铁律不变: 只解包进 files/, 不改包内任何配置, 不跑 opkg install。
UNPACKED=0
for a in $ASSETS; do
  python3 - "$TMP/$a" "$FILES" <<'PYUNPACK' || { echo "::error::[ztjm] 解包失败/格式不支持: $a（详见上方 [ztjm-unpack] 诊断）"; exit 1; }
import sys, io, os, tarfile, subprocess, hashlib, lzma, gzip
pkg, files = sys.argv[1], sys.argv[2]
d = open(pkg, 'rb').read()
print('[ztjm-unpack] diag: size=%d sha256=%s magic=%s' %
      (len(d), hashlib.sha256(d).hexdigest()[:16], d[:8].hex()))
def die(m):
    print('::error::[ztjm-unpack] ' + m)
    raise SystemExit(1)
AR = d[:8] == b'!<arch>\n'
GZ = d.startswith(b'\x1f\x8b\x08')
IPK_MEMBERS = {'debian-binary','control.tar.gz','data.tar.gz'}
name, body, ctl, container, members = '', None, b'', '', []
if AR:
    # 通用 ar：GNU // 长名表与 /N 引用、BSD #1/N 长名、/ 后缀
    off, longtable = 8, b''
    while off + 60 <= len(d):
        h = d[off:off+60]
        raw = h[0:16].decode(errors='replace').strip()
        try: size = int(h[48:58].decode(errors='replace').strip() or 0)
        except ValueError: break
        b = d[off+60:off+60+size]
        nm = raw
        if raw.startswith('#1/'):
            k = int(raw[3:]) if raw[3:].isdigit() else 0
            nm = b[:k].decode(errors='replace').rstrip('\x00').rstrip('/'); b = b[k:]
        elif raw in ('//', '/'):
            longtable = b; nm = ''
        elif raw.startswith('/') and raw[1:].isdigit() and longtable:
            k = int(raw[1:]); e = longtable.find(b'\n', k)
            nm = longtable[k:(e if e >= 0 else len(longtable))].decode(errors='replace').rstrip('/')
        else:
            nm = raw.rstrip('/')
        if nm:
            members.append(nm)
            if nm == 'control.tar.gz' and not ctl: ctl = b
            if nm in ('data.tar.gz','data.tar.zst','data.tar.xz','data.tar.bz2','data.tar'):
                name, body = nm, b
                break
        off += 60 + size + (size % 2)
    container = 'ar'
elif GZ:
    # R346/R227：24.10 scripts/ipkg-build 的合法 opkg ipk =
    #   gzip(tar of ./debian-binary ./data.tar.gz ./control.tar.gz)，按 tar 成员区分 apk v2 段
    try:
        raw = gzip.GzipFile(fileobj=io.BytesIO(d)).read()
        outer = tarfile.open(fileobj=io.BytesIO(raw))
    except Exception as e:
        die('gzip 头但外层 tar 无法解: %s（很可能拉到 6.18 的 apk v2 段）' % e)
    names = {}
    for m in outer.getmembers():
        n = m.name.lstrip('/')
        while n.startswith('./'): n = n[2:]
        names[n] = m
    members = sorted(names)
    if not IPK_MEMBERS <= set(names):
        die('gzip 头但 tar 内无 24.10 opkg 三件套（debian-binary/control.tar.gz/data.tar.gz）→ '
            '很可能拉到 6.18 的 apk v2 段，5.4 只接 ipk（R346 内核格式硬隔离）')
    body = outer.extractfile(names['data.tar.gz']).read()
    ctl = outer.extractfile(names['control.tar.gz']).read()
    name, container = 'data.tar.gz', 'gzip-tar(24.10 opkg)'
    print('[ztjm-unpack] 识别 24.10 opkg ipk 的 gzip-tar 容器（主题仓 R346 / 本仓 R227）')
else:
    if d[:4] == b'ADBd':
        die('内核格式错配：拉到 6.18 的 apk v3 ADB 容器(ADBd)，5.4 只接 ipk(ar 或 24.10 gzip-tar)')
    die('不是 opkg ipk 包（magic=%s），可能是 CDN 错误页，请核对清单 sha256' % d[:8].hex())
print('[ztjm-unpack] 容器=%s / 成员: %s' % (container, ', '.join(members) if members else '(空)'))
if body is None:
    die('包内缺 data.tar.* 成员（GNU // 表 / BSD #1/ 长名 / / 后缀 / 24.10 gzip-tar 均已兼容）')
# R336/R346 自洽项：ipk 两种容器都必须验 control.tar.gz 的 Architecture: all
if not ctl: die('ipk 缺 control.tar.gz')
try:
    ct = tarfile.open(fileobj=io.BytesIO(ctl), mode='r:gz')
    cn = './control' if './control' in ct.getnames() else 'control'
    c = ct.extractfile(cn).read().decode(errors='replace')
except Exception as e:
    die('control.tar.gz 解析失败: %s' % e)
if 'Architecture: all' not in c:
    die('控制元数据不是 Architecture: all（noarch 口径被破坏，拒绝编固件）')
print('[ztjm-unpack] 控制段校验 OK: Architecture: all')
# 按 data 段 body 魔数选解压器，不只看扩展名（SDK 换压缩器也能编）
if body[:4] == b'\x28\xb5\x2f\xfd':
    try: raw = subprocess.run(['zstd','-dc'],input=body,capture_output=True,check=True).stdout
    except Exception as e: die('data 段为 zstd，需 zstd: %s' % e)
    tf = tarfile.open(fileobj=io.BytesIO(raw), mode='r:'); comp='zstd(魔数自适应)'
elif body[:6] == b'\xfd7zXZ\x00':
    try: raw = lzma.decompress(body)
    except Exception as e: die('data 段为 xz: %s' % e)
    tf = tarfile.open(fileobj=io.BytesIO(raw), mode='r:'); comp='xz(魔数自适应)'
elif body[:2] == b'\x1f\x8b':
    tf = tarfile.open(fileobj=io.BytesIO(body), mode='r:gz'); comp='gzip'
elif body[:3] == b'BZh':
    tf = tarfile.open(fileobj=io.BytesIO(body), mode='r:bz2'); comp='bzip2'
else:
    tf = tarfile.open(fileobj=io.BytesIO(body), mode='r:'); comp='裸 tar / 未知(按 tar 头校验)'
print('[ztjm-unpack] data 成员=%s / 压缩=%s / %dB' % (name, comp, len(body)))
cnt = 0
for m in tf.getmembers():
    if not m.isfile(): continue
    rel = m.name.lstrip('/')
    # R346 真缺口：24.10 ipkg-build 的 data.tar.gz 成员名是 ./xxx，不归一化会全跳过、落地 0 文件
    while rel.startswith('./'): rel = rel[2:]
    if rel.startswith('.') or '..' in rel.split('/'): continue
    dst = os.path.join(files, rel)
    os.makedirs(os.path.dirname(dst) or files, exist_ok=True)
    with open(dst, 'wb') as o: o.write(tf.extractfile(m).read())
    # R247: 主题包 Makefile 对 etc/hotplug.d/iface/99-ztjm-lan-fallback 用 INSTALL_BIN(0755),
    #   旧白名单未含该目录且文件名不以 .sh 结尾 → 落地按 umask 0644, 与包内权限不一致。
    if rel.startswith(('www/cgi-bin/', 'etc/init.d/', 'etc/uci-defaults/',
                       'etc/hotplug.d/', 'usr/sbin/', 'usr/bin/', 'usr/libexec/', 'lib/upgrade/keep.d/')) \
       or rel.endswith(('.sh', 'ztjm-data', 'ztjm-role', 'ztjm-update', 'ztjm')):
        os.chmod(dst, 0o755)
    cnt += 1
if not cnt: die('data 段解出 0 个文件（包体异常）')
print('[ztjm]   解包 %d 文件 (%s / %s / %s)' % (cnt, container, name, comp))
PYUNPACK
  UNPACKED=$((UNPACKED+1)); say "  ✅ 解包 $a (R227 R346 双容器 + 通用 ar + 魔数自适应 + 契约)"
done

# R247 最小断言: 主题/界面/配置/取数/切换 五类关键件齐 + 根入口分流链三件
#   (主题仓 R338 CGI / R339 34 唯一写者 / R370 hotplug 第二触发点), 缺一项判红。
#   防拉到旧包/半包还显示编译绿: 8 项 → 11 项, 均为主题仓 34 项装机映射的子集。
MISS=0
for p in 'www/luci-static/ztjm/css/cascade.css' 'www/luci-static/ztjm/js/ztjm.js' \
         'etc/config/ztjm' 'www/cgi-bin/ztjm-data' 'usr/sbin/ztjm-role' \
         'usr/lib/rpcd/acl.d/ztjm.json' 'etc/uci-defaults/30_ztjm-role' \
         'etc/uci-defaults/31_ztjm-plugin-policy' 'www/cgi-bin/ztjm-entry' \
         'etc/uci-defaults/34_ztjm-entry-guard' \
         'etc/hotplug.d/iface/99-ztjm-lan-fallback'; do
  [ -s "$FILES/$p" ] && say "  ✅ $p" || { say "  ❌ 缺 $p"; MISS=$((MISS+1)); }
done
[ "$MISS" = 0 ] || { echo "::error::[ztjm] 主题安装包缺 $MISS 项, 拒绝编出空壳固件"; exit 1; }

for x in "$FILES"/www/cgi-bin/* "$FILES"/usr/sbin/* "$FILES"/etc/uci-defaults/*; do
  [ -f "$x" ] && chmod 755 "$x" 2>/dev/null || :
done
mkdir -p "$FILES/etc"
{ echo "ZTJM_REPO=$REPO"; echo "ZTJM_TAG=$TAG"; echo "ZTJM_SOURCE=$SRC";
  echo "ZTJM_ASSETS=$ASSETS"; echo "ZTJM_UNPACKED=$UNPACKED"; echo "ZTJM_BUILT=$(date -u +%FT%TZ)"; } \
  > "$FILES/etc/ztjm-pkgs-release"
say "✅ 主题安装包 $UNPACKED 个全部解包装进固件 files/（配置/界面/切换/取数一律由主题包提供）"
