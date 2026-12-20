#!/bin/sh
# R223 · 只做一件事 —— 拿主题仓最新 Release 的 .ipk 安装包, 解包装进固件 files/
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

BASE="$REPO/releases/download/$TAG"
TMP="$(mktemp -d /tmp/ztjm.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
for a in $ASSETS; do
  curl -fsSL --retry 3 --max-time 300 "$BASE/$a" -o "$TMP/$a" || {
    echo "::error::[ztjm] 下载失败: $a (tag=$TAG)"; exit 1; }
  [ "$(stat -c%s "$TMP/$a")" -gt 4096 ] || { echo "::error::[ztjm] 资产过小: $a"; exit 1; }
  say "  ✅ $a ($(stat -c%s "$TMP/$a")B)"
done

# 解包: R223 对齐主题仓 R325 官方接线主件口径 —— 纯 python 读 ar 头, 不依赖 ar t 输出。
#   根因: 主题仓 v1.0.32 起用 24.10 SDK 出 ipk, ar 成员名带 / 后缀(如 data.tar.gz/),
#         旧写法 `ar t | grep -E '^data.tar.(gz|zst)$'` 匹配不上 → 误判"不是 opkg ipk" → 停编。
#   兼容: 带/不带 / 后缀的 data.tar.gz / data.tar.zst; zst 走 zstd -dc; 拒绝路径穿越; 执行位同官方主件。
#   铁律不变: 只解包进 files/, 不改包内任何配置, 不跑 opkg install。
UNPACKED=0
for a in $ASSETS; do
  python3 - "$TMP/$a" "$FILES" <<'PYUNPACK' || { echo "::error::[ztjm] 解包失败/格式不支持: $a"; exit 1; }
import sys, io, os, tarfile, subprocess
pkg, files = sys.argv[1], sys.argv[2]
d = open(pkg, 'rb').read()
if d[:8] != b'!<arch>\n':
    raise SystemExit('不是 opkg ipk(ar) 包')
off, name, body = 8, '', None
while off + 60 <= len(d):
    h = d[off:off+60]
    n = h[0:16].decode(errors='replace').strip().rstrip('/')
    try:
        size = int(h[48:58].decode(errors='replace').strip() or 0)
    except ValueError:
        break
    b = d[off+60:off+60+size]
    if n in ('data.tar.gz', 'data.tar.zst'):
        name, body = n, b
        break
    off += 60 + size + (size % 2)
if body is None:
    raise SystemExit('包内缺 data.tar.gz / data.tar.zst（含 / 后缀成员名已兼容）')
if name.endswith('.zst'):
    try:
        raw = subprocess.run(['zstd', '-dc'], input=body, capture_output=True, check=True).stdout
    except Exception as e:
        raise SystemExit('data.tar.zst 需 zstd: %s' % e)
    tf = tarfile.open(fileobj=io.BytesIO(raw), mode='r:')
else:
    tf = tarfile.open(fileobj=io.BytesIO(body), mode='r:gz')
cnt = 0
for m in tf.getmembers():
    if not m.isfile():
        continue
    rel = m.name.lstrip('/')
    if rel.startswith('.') or '..' in rel.split('/'):
        continue
    dst = os.path.join(files, rel)
    os.makedirs(os.path.dirname(dst) or files, exist_ok=True)
    with open(dst, 'wb') as o:
        o.write(tf.extractfile(m).read())
    if rel.startswith(('www/cgi-bin/', 'etc/init.d/', 'etc/uci-defaults/',
                       'usr/sbin/', 'usr/bin/', 'usr/libexec/', 'lib/upgrade/keep.d/')) \
       or rel.endswith(('.sh', 'ztjm-data', 'ztjm-role', 'ztjm-update', 'ztjm')):
        os.chmod(dst, 0o755)
    cnt += 1
print('[ztjm]   解包 %d 文件 (%s)' % (cnt, name))
PYUNPACK
  UNPACKED=$((UNPACKED+1)); say "  ✅ 解包 $a (纯 python ar 解析, 兼容 data.tar.gz/ 与 data.tar.zst/)"
done

# 最小断言: 主题/界面/配置/取数/切换 五类关键件齐, 缺一项判红
MISS=0
for p in 'www/luci-static/ztjm/css/cascade.css' 'www/luci-static/ztjm/js/ztjm.js' \
         'etc/config/ztjm' 'www/cgi-bin/ztjm-data' 'usr/sbin/ztjm-role' \
         'usr/lib/rpcd/acl.d/ztjm.json' 'etc/uci-defaults/30_ztjm-role' \
         'etc/uci-defaults/31_ztjm-plugin-policy'; do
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
