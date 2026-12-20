#!/bin/sh
# R214 · 干净版：只做一件事 —— 拿主题仓最新 Release 的 .ipk 安装包, 解包装进固件 files/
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
    elif isinstance(x,str) and x.endswith('.ipk'): yield x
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
say "资产: $ASSETS"

BASE="$REPO/releases/download/$TAG"
TMP="$(mktemp -d /tmp/ztjm.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
for a in $ASSETS; do
  curl -fsSL --retry 3 --max-time 300 "$BASE/$a" -o "$TMP/$a" || {
    echo "::error::[ztjm] 下载失败: $a (tag=$TAG)"; exit 1; }
  [ "$(stat -c%s "$TMP/$a")" -gt 4096 ] || { echo "::error::[ztjm] 资产过小: $a"; exit 1; }
  say "  ✅ $a ($(stat -c%s "$TMP/$a")B)"
done

# 解包: ar → data.tar.gz / data.tar.zst → files/ (24.10 opkg 格式, 不跑 opkg install)
UNPACKED=0
for a in $ASSETS; do
  MEM="$(ar t "$TMP/$a" 2>/dev/null | grep -E '^data\.tar\.(gz|zst)$' | head -1 || true)"
  [ -n "$MEM" ] || { echo "::error::[ztjm] $a 不是 24.10 opkg ipk(缺 data.tar.gz/zst)"; exit 1; }
  case "$MEM" in
    data.tar.gz) ar p "$TMP/$a" data.tar.gz | tar -xz -C "$FILES" || { echo "::error::[ztjm] 解包失败 $a"; exit 1; } ;;
    data.tar.zst) command -v zstd >/dev/null 2>&1 || { echo "::error::[ztjm] 需 zstd 解 $a"; exit 1; }
                  ar p "$TMP/$a" data.tar.zst | zstd -dc | tar -x -C "$FILES" || { echo "::error::[ztjm] 解包失败 $a"; exit 1; } ;;
  esac
  UNPACKED=$((UNPACKED+1)); say "  ✅ 解包 $a ($MEM)"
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
