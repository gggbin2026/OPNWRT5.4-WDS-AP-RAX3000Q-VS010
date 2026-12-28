#!/bin/sh
# R405 · 按模式拉主题仓三模式主题包（ztjm-theme-ap / wds-master / wds-client）
#   固件仓每机型出三份固件（AP / WDS 主 / WDS 客），按模式拉对应包；
#   主题包不再下发任何配置，全部配置由固件仓编译期固化。
#   从 latest-release.json 读 mode_packages / assets.ipk.<包名>.latest_url /
#   recommended.ipk.<包名> / compat.MODE；不再找 ztjm-suite、不按 v<VERSION> 拼固定名。
#   5.4/24.10 只接 .ipk(opkg)，6.18/25.12 只接 .apk(apk)，不交叉。
set -eu
MODE="${1:-}"
case "$MODE" in
  AP)    PKG=ztjm-theme-ap ;;
  WDS-Z) PKG=ztjm-theme-wds-master ;;
  WDS-K) PKG=ztjm-theme-wds-client ;;
  *) echo "::error::[r405] 模式必须是 AP / WDS-Z / WDS-K，实得 '$MODE'"; exit 1 ;;
esac
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="${ZTJM_FILES:-$WS/openwrt/files}"
REPO="${ZTJM_REPO:-https://github.com/gggbin2026/AP-WDS-ZTJM}"
MAN="$REPO/releases/latest/download/latest-release.json"
say(){ echo "[r405] $*"; }
mkdir -p "$FILES"

# 清单：本地桩（自检）或线上固定入口（no-cache 防 CDN 老清单）
if [ -n "${ZTJM_MANIFEST_LOCAL:-}" ]; then
  cp "$ZTJM_MANIFEST_LOCAL" /tmp/ztjm-r405-manifest.json
  say "清单来源=本地桩（自检）"
else
  curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' \
    "${MAN}?ts=$(date +%s)$$" -o /tmp/ztjm-r405-manifest.json || {
    echo "::error::[r405] 拉不到主题仓 latest-release.json（R405 三模式包清单）"; exit 1; }
  say "清单来源=$MAN"
fi

# 契约核验：mode_packages / assets.ipk.<PKG> / recommended.ipk.<PKG> / compat.MODE
if ! python3 - /tmp/ztjm-r405-manifest.json "$MODE" "$PKG" <<'PYCONTRACT'
import json, sys
d = json.load(open(sys.argv[1], encoding='utf8'))
mode, pkg = sys.argv[2], sys.argv[3]
mp = d.get('mode_packages')
if not mp:
    raise SystemExit('主题仓尚未发布 R405 三模式包（清单无 mode_packages）；等主题仓发版后重编，不静默回退 ztjm-suite')
names = list(mp.values()) if isinstance(mp, dict) else list(mp)
if pkg not in names and not any(str(x).startswith(pkg) for x in names):
    raise SystemExit('mode_packages 不含 %s：%s' % (pkg, names))
c = d.get('compat', {})
cm = c.get('MODE') if isinstance(c, dict) else None
if cm and mode not in (cm if isinstance(cm, list) else [cm] if isinstance(cm, str) else (cm.keys() if isinstance(cm, dict) else [])):
    raise SystemExit('compat.MODE=%s 与本次模式 %s 不符' % (cm, mode))
a = ((d.get('assets') or {}).get('ipk') or {}).get(pkg)
if not isinstance(a, dict):
    raise SystemExit('assets.ipk.%s 缺位（5.4 只接 ipk）' % pkg)
url = str(a.get('latest_url') or '')
sha = str(a.get('sha256') or '')
size = str(a.get('size') or '')
if not url or not sha:
    raise SystemExit('assets.ipk.%s 缺 latest_url / sha256' % pkg)
rec = ((d.get('recommended') or {}).get('ipk') or {}).get(pkg)
if rec is None:
    raise SystemExit('recommended.ipk.%s 缺位' % pkg)
if 'ztjm-suite' in url or pkg not in url:
    raise SystemExit('latest_url 不是本模式精确资产名（禁止 ztjm-suite / 拼版本名）: %s' % url)
print('[r405] mode_packages=%s / compat.MODE=%s / recommended=%s' % (names, cm, rec))
print('[r405] ✅ 精确资产: %s / sha256=%s / size=%s' % (url, sha[:16], size))
open('/tmp/ztjm-r405-want', 'w').write('WANT_URL=%s\nWANT_SHA=%s\nWANT_SIZE=%s\nWANT_NAME=%s\n' % (url, sha, size, pkg))
PYCONTRACT
then
  echo "::error::[r405] R405 清单契约不符（不静默回退 ztjm-suite、不猜包名）"; exit 1
fi
. /tmp/ztjm-r405-want
# R249 教训：清单 tag 与 API 权威 latest tag 硬比对（CDN 缓存老清单当场判红）
if [ -z "${ZTJM_MANIFEST_LOCAL:-}" ] && curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' \
     "https://api.github.com/repos/gggbin2026/AP-WDS-ZTJM/releases/latest" -o /tmp/ztjm-r405-api.json 2>/dev/null; then
  if ! python3 - /tmp/ztjm-r405-manifest.json /tmp/ztjm-r405-api.json <<'PYTAG'
import json,sys
m=json.load(open(sys.argv[1],encoding='utf8')); a=json.load(open(sys.argv[2],encoding='utf8'))
mt=str(m.get('tag') or m.get('tag_name') or ''); at=str(a.get('tag_name') or '')
if mt and at and mt!=at: raise SystemExit('清单 %s != 权威 %s'%(mt,at))
print('[r405] ✅ 清单 tag=%s 与权威 latest=%s 一致'%(mt,at))
PYTAG
  then
    echo "::error::[r405] 清单 tag 与 API 权威 latest 不一致（CDN 缓存老清单）"; exit 1
  fi
fi

TMP="$(mktemp -d /tmp/r405.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
case "$WANT_URL" in
  http*) DL="$WANT_URL" ;;
  *)     DL="$REPO/releases/latest/download/$WANT_URL" ;;
esac
if [ -n "${ZTJM_LOCAL_PKG:-}" ]; then
  cp "$ZTJM_LOCAL_PKG" "$TMP/pkg.ipk"
  say "包体来源=本地桩（自检）"
else
  curl -fsSL --retry 3 --max-time 300 "$DL" -o "$TMP/pkg.ipk" || {
    echo "::error::[r405] 下载失败: $WANT_URL"; exit 1; }
fi
GOT="$(sha256sum "$TMP/pkg.ipk" | awk '{print $1}')"
[ "$GOT" = "$WANT_SHA" ] || { echo "::error::[r405] 包体 sha256 与清单不符: 期望 ${WANT_SHA}… 实得 $GOT"; exit 1; }
if [ -n "$WANT_SIZE" ] && [ "$(stat -c%s "$TMP/pkg.ipk")" != "$WANT_SIZE" ]; then
  echo "::error::[r405] 包体 size 与清单不符: 期望 $WANT_SIZE"; exit 1; fi
say "✅ $MODE → $WANT_NAME ($(stat -c%s "$TMP/pkg.ipk")B / sha $(printf '%.16s' "$GOT")…)"
case "$WANT_URL" in *.apk) echo "::error::[r405] 5.4/24.10 只接 .ipk(opkg)，拉到 6.18 的 .apk"; exit 1 ;; esac

# 解包：24.10 opkg ipk 双容器（gzip-tar 三件套 / ar）+ 通用 ar + 魔数自适应
if ! ZTJM_FILES="$FILES" ZTJM_MODE="$MODE" ZTJM_PKG="$WANT_NAME" python3 - "$TMP/pkg.ipk" <<'PYUNPACK'
import sys, io, os, tarfile, gzip, hashlib, lzma, subprocess
pkg = sys.argv[1]
files = os.environ['ZTJM_FILES']
d = open(pkg,'rb').read()
print('[r405-unpack] diag: size=%d sha=%s magic=%s' % (len(d), hashlib.sha256(d).hexdigest()[:16], d[:8].hex()))
IPK_MEMBERS = {'debian-binary','control.tar.gz','data.tar.gz'}
body, ctl, container, members = None, b'', '', []
if d.startswith(b'!<arch>\n'):
    container='ar'; off=8; longtable=b''
    while off+60 <= len(d):
        h=d[off:off+60]; raw=h[0:16].decode(errors='replace').strip()
        try: size=int(h[48:58].decode(errors='replace').strip() or 0)
        except ValueError: break
        b=d[off+60:off+60+size]; nm=raw
        if raw.startswith('#1/'):
            k=int(raw[3:]) if raw[3:].isdigit() else 0
            nm=b[:k].decode(errors='replace').rstrip('\x00').rstrip('/'); b=b[k:]
        elif raw in ('//','/'): longtable=b; nm=''
        elif raw.startswith('/') and raw[1:].isdigit() and longtable:
            k=int(raw[1:]); e=longtable.find(b'\n',k)
            nm=longtable[k:(e if e>=0 else len(longtable))].decode(errors='replace').rstrip('/')
        else: nm=raw.rstrip('/')
        if nm:
            members.append(nm)
            if nm=='control.tar.gz': ctl=b
            if nm=='data.tar.gz': body=b
        off += 60+size+(size%2)
elif d.startswith(b'\x1f\x8b\x08'):
    container='24.10 gzip-tar'
    raw = gzip.GzipFile(fileobj=io.BytesIO(d)).read()
    outer = tarfile.open(fileobj=io.BytesIO(raw))
    for m in outer.getmembers():
        nm=m.name.lstrip('./')
        members.append(nm)
        b=outer.extractfile(m).read() if m.isfile() else b''
        if nm=='control.tar.gz': ctl=b
        if nm=='data.tar.gz': body=b
    if not IPK_MEMBERS.issubset(set(members)):
        raise SystemExit('gzip 但无 24.10 opkg 三件套，很可能拉到 6.18 的 apk v2 段')
else:
    raise SystemExit('魔数不是 ipk 双容器之一（ADBd/apk v3 或坏包）')
print('[r405-unpack] 容器=%s 成员=%s' % (container, members))
if 'control.tar.gz' not in members or 'data.tar.gz' not in members:
    raise SystemExit('缺 control.tar.gz / data.tar.gz')
ctrl = gzip.GzipFile(fileobj=io.BytesIO(ctl)).read() if ctl.startswith(b'\x1f\x8b') else ctl
if b'Architecture: all' not in ctrl:
    raise SystemExit('noarch 口径被破坏（control 缺 Architecture: all）')
def decompress(b):
    if b.startswith(b'\x1f\x8b'): return gzip.GzipFile(fileobj=io.BytesIO(b)).read()
    if b.startswith(b'\xfd7zXZ'): return lzma.decompress(b)
    if b.startswith(b'\x28\xb5\x2f\xfd'): return subprocess.check_output(['zstd','-dc'],input=b)
    if b.startswith(b'BZh'): import bz2; return bz2.decompress(b)
    return b
data = tarfile.open(fileobj=io.BytesIO(decompress(body)))
os.makedirs(files, exist_ok=True)
n=0
for m in data.getmembers():
    if not m.isfile(): continue
    rel=m.name
    while rel.startswith('./'): rel=rel[2:]
    if rel.startswith('/') or '..' in rel.split('/'): raise SystemExit('路径穿越拒绝: '+rel)
    dst=os.path.join(files,rel); os.makedirs(os.path.dirname(dst),exist_ok=True)
    open(dst,'wb').write(data.extractfile(m).read()); n+=1
print('[r405-unpack] ✅ 解出 %d 文件进 %s（不改包内任何配置）' % (n,files))
KEY=['www/ztjm.html','www/luci-static/ztjm/css/cascade.css','www/luci-static/ztjm/js/ztjm.js',
     'www/luci-static/ztjm/admin.htm','www/cgi-bin/ztjm-data']
miss=[k for k in KEY if not os.path.isfile(os.path.join(files,k))]
if miss: raise SystemExit('R405 模式包缺关键界面件: '+', '.join(miss))
os.makedirs(os.path.join(files,'etc'), exist_ok=True)
open(os.path.join(files,'etc','ztjm-pkgs-release'),'w').write(
    'ZTJM_TAG=%s\nZTJM_MODE=%s\nZTJM_PKG=%s\nZTJM_SINGLE_MODE_PACKAGE=1\n' %
    (os.environ.get('ZTJM_BUILD_STAMP','r405'), os.environ['ZTJM_MODE'], os.environ['ZTJM_PKG']))
PYUNPACK
then
  echo "::error::[r405] 解包失败（详见 [r405-unpack] 诊断）"; exit 1
fi
say "✅ $MODE 模式包已固化进 files/（配置全部由固件仓编译期解决）"
