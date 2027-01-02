#!/bin/sh
# R408 · 编译期永远拉主题仓【权威最新】三模式主题包（不锁任何版本号）
#   每次编译都走「权威 latest tag 锚定 → 固定资产名清单 → 精确资产 → 具体 tag 直链」：
#     ① 权威锚：GitHub API /releases/latest 的 tag_name（no-cache），API 403 时退 releases.atom 首条 title；
#        两路都不通即判红停编，绝不拿可能缓存的老清单冒充最新；
#     ② 清单：/releases/latest/download/latest-release.json（no-cache + ts 防 CDN 缓存）；
#     ③ 自动追新：清单 tag != 权威 tag 即判定 CDN 缓存老清单，自动改从
#        /releases/download/<权威 tag>/latest-release.json 重取该 tag 的清单（主题仓每版都上传），
#        重取后仍不符才判红——绝不装老包、也绝不因缓存停编；
#     ④ 契约从清单动态读 tag / version / 精确资产名 / sha256 / size / url / latest_url，
#        代码里不出现任何具体版本号，主题仓下次发版无需改本仓一行；
#     ⑤ R416：下载候选链（具体 tag 直链 → latest_url 仅兜底 → 换 query key 破缓存）逐候选 sha 校验，
#        全部带 no-cache + 唯一 ts；命中清单 sha 才采用，全不命中才判红并给交叉诊断。
#   线上清单契约（schema 5 / R405 三模式）：mode_packages 三包名数组、single_package=false、
#   assets.ipk.<pkg>、recommended.ipk.<pkg>、compat.ipk.MODE、formats.ipk(5.4/opkg/magic_actual)。
#   5.4/24.10 只接 .ipk(opkg)；不再找 ztjm-suite、不按 v<VERSION> 拼固定名。
#   主题包不下发任何配置：全部配置由本仓 apply-mode-config.sh 编译期固化。
#   自检注入（仅离线桩用）：ZTJM_API_TAG=权威 tag、ZTJM_API_MANIFEST=该 tag 的清单文件、
#        ZTJM_DL_FIXTURE_DIR=cand1..3 候选响应体（R416 缓存串档自愈桩）；
#        非注入路径绝不联网猜测资产名，只从清单精确资产名取包。
set -eu
MODE="${1:-}"
case "$MODE" in
  AP)    PKG=ztjm-theme-ap; PAGE=ap.htm ;;
  WDS-Z) PKG=ztjm-theme-wds-master; PAGE=wds.htm ;;
  WDS-K) PKG=ztjm-theme-wds-client; PAGE=wds.htm ;;
  *) echo "::error::[r408] 模式必须是 AP / WDS-Z / WDS-K，实得 '$MODE'"; exit 1 ;;
esac
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="${ZTJM_FILES:-$WS/openwrt/files}"
REPO="${ZTJM_REPO:-https://github.com/gggbin2026/AP-WDS-ZTJM}"
API_REPO="${ZTJM_API_REPO:-gggbin2026/AP-WDS-ZTJM}"
MAN="$REPO/releases/latest/download/latest-release.json"
say(){ echo "[r408] $*"; }
mkdir -p "$FILES"

# ---- ① 权威最新锚定：API 的 tag_name 是唯一新旧判据（不受 latest/download CDN 缓存影响）----
AUTH_TAG=''
if [ -n "${ZTJM_API_TAG:-}" ]; then
  AUTH_TAG="$ZTJM_API_TAG"; say "权威 latest tag=$AUTH_TAG（自检注入）"
elif curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' \
     "https://api.github.com/repos/$API_REPO/releases/latest" -o /tmp/ztjm-r408-api.json 2>/dev/null; then
  AUTH_TAG="$(python3 - <<'PYAPI'
import json
try: print(str(json.load(open('/tmp/ztjm-r408-api.json',encoding='utf8')).get('tag_name') or '').strip())
except Exception: print('')
PYAPI
)"
  [ -n "$AUTH_TAG" ] && say "权威 latest tag=$AUTH_TAG（GitHub API）"
fi
# 兼容锚：API 被限流/403 时，releases.atom 首条 entry 的 title 同样是权威最新 tag
if [ -z "$AUTH_TAG" ] && curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' \
     "$REPO/releases.atom" -o /tmp/ztjm-r408-atom.xml 2>/dev/null; then
  AUTH_TAG="$(python3 - <<'PYATOM'
import re
try:
    s=open('/tmp/ztjm-r408-atom.xml',encoding='utf8').read()
    m=re.search(r'<entry>.*?<title>\s*(v\d+\.\d+\.\d+)\s*</title>',s,re.S)
    print(m.group(1) if m else '')
except Exception: print('')
PYATOM
)"
  [ -n "$AUTH_TAG" ] && say "权威 latest tag=$AUTH_TAG（releases.atom 兼容锚）"
fi
# 离线自检桩：清单即权威最新，锚定不联网（生产路径绝不走此分支）
if [ -z "$AUTH_TAG" ] && [ -n "${ZTJM_MANIFEST_LOCAL:-}" ]; then
  AUTH_TAG='__SELFTEST_MANIFEST_TAG__'
  say "权威锚=本地桩清单自带 tag（自检专用，零联网）"
fi
if [ -z "$AUTH_TAG" ]; then
  echo "::error::[r408] 权威 latest tag 双路（GitHub API + releases.atom）都不可达，拒绝拿可能缓存的老清单当最新"; exit 1
fi

# ---- ② 固定资产名清单 ----
if [ -n "${ZTJM_MANIFEST_LOCAL:-}" ]; then
  cp "$ZTJM_MANIFEST_LOCAL" /tmp/ztjm-r408-manifest.json
  say "清单来源=本地同构桩（自检，字段与线上真清单一致）"
else
  curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' \
    "${MAN}?ts=$(date +%s)$$" -o /tmp/ztjm-r408-manifest.json || {
    echo "::error::[r408] 拉不到主题仓 latest-release.json（R405 三模式包清单）"; exit 1; }
  say "清单来源=$MAN"
fi
SRC_MAN='fixed-latest'

# ---- ③ 自动追新：清单 tag 老于权威 tag 时，自动重取权威 tag 的清单 ----
MTAG="$(python3 - <<'PYMTAG'
import json
try: print(str(json.load(open('/tmp/ztjm-r408-manifest.json',encoding='utf8')).get('tag') or '').strip())
except Exception: print('')
PYMTAG
)"
if [ "$AUTH_TAG" = '__SELFTEST_MANIFEST_TAG__' ]; then
  AUTH_TAG="$MTAG"
  say "权威锚落地=本地桩清单 tag=$AUTH_TAG（不触发追新）"
fi
if [ -n "$AUTH_TAG" ] && [ -n "$MTAG" ] && [ "$MTAG" != "$AUTH_TAG" ]; then
  say "⚠ 清单 tag=$MTAG != 权威 latest=$AUTH_TAG（CDN 缓存老清单），自动追新到权威 tag 的清单"
  NEW_OK=0
  if [ -n "${ZTJM_API_MANIFEST:-}" ] && [ -f "$ZTJM_API_MANIFEST" ]; then
    cp "$ZTJM_API_MANIFEST" /tmp/ztjm-r408-authoritative.json && NEW_OK=1
    say "追新清单来源=自检注入（权威 tag 同构桩）"
  elif curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' \
       "$REPO/releases/download/$AUTH_TAG/latest-release.json" -o /tmp/ztjm-r408-authoritative.json 2>/dev/null; then
    NEW_OK=1; say "追新清单来源=$REPO/releases/download/$AUTH_TAG/latest-release.json"
  fi
  if [ "$NEW_OK" = 1 ] && python3 - /tmp/ztjm-r408-authoritative.json "$AUTH_TAG" <<'PYNEW'
import json,sys
d=json.load(open(sys.argv[1],encoding='utf8')); want=sys.argv[2]
t=str(d.get('tag') or '').strip()
if t!=want: raise SystemExit('追新清单 tag=%s != 权威 %s（主题仓该 tag 未上传清单）'%(t,want))
print('[r408] ✅ 追新清单 tag=%s 与权威一致'%t)
PYNEW
  then
    cp /tmp/ztjm-r408-authoritative.json /tmp/ztjm-r408-manifest.json
    SRC_MAN='authoritative-tag'
    say "✅ 已切到权威最新清单（$AUTH_TAG），后续资产/sha/版本戳全部取自它"
  else
    echo "::error::[r408] 权威 latest=$AUTH_TAG 但拉不到该 tag 的清单，拒绝装老清单 $MTAG（不静默降级）"; exit 1
  fi
elif [ -n "$AUTH_TAG" ] && [ "$MTAG" = "$AUTH_TAG" ]; then
  say "✅ 清单 tag=$MTAG 与权威 latest 一致"
fi

# ---- ④ 清单契约硬核验（全部字段动态读，不出现任何具体版本号）----
if ! python3 - /tmp/ztjm-r408-manifest.json "$MODE" "$PKG" "$PAGE" <<'PYCONTRACT'
import json, sys, re
d = json.load(open(sys.argv[1], encoding='utf8'))
mode, pkg, page = sys.argv[2], sys.argv[3], sys.argv[4]
FMT = 'ipk'                      # 5.4/24.10/opkg 硬口径，不靠 runner 猜
PKGS = ['ztjm-theme-ap', 'ztjm-theme-wds-master', 'ztjm-theme-wds-client']
def die(m): raise SystemExit(m)
if d.get('schema') != 5: die('清单 schema=%s != 5（拉到的不是主题仓现行发布清单）' % d.get('schema'))
if d.get('single_package') is not False: die('single_package != false（仍是 ztjm-suite 单包老清单）')
mp = d.get('mode_packages')
if not isinstance(mp, list) or len(mp) != 3 or sorted(mp) != sorted(PKGS):
    die('mode_packages 必须是三个模式包名数组，实得 %s' % mp)
if pkg not in mp: die('mode_packages 不含 %s' % pkg)
if d.get('packages') and sorted(d['packages']) != sorted(PKGS):
    die('packages 与 mode_packages 不一致（清单串档）')
tag, ver = str(d.get('tag') or ''), str(d.get('version') or '')
if not re.fullmatch(r'v\d+\.\d+\.\d+', tag) or not re.fullmatch(r'\d+\.\d+\.\d+', ver) or tag != 'v'+ver:
    die('tag/version 不是 v<版本号>/<版本号> 同版对: tag=%s version=%s' % (tag, ver))
assets = (d.get('assets') or {}).get(FMT)
if not isinstance(assets, dict): die('assets.%s 缺位（5.4 只接 ipk）' % FMT)
a = assets.get(pkg)
if not isinstance(a, dict): die('assets.%s.%s 缺位' % (FMT, pkg))
name = str(a.get('name') or ''); url = str(a.get('url') or ''); latest = str(a.get('latest_url') or '')
sha = str(a.get('sha256') or ''); size = str(a.get('size') or '')
if not name.startswith(pkg) or not name.endswith('.ipk') or 'ztjm-suite' in name:
    die('精确资产名不是本模式 .ipk（禁止 ztjm-suite / 拼版本名）: %s' % name)
if '/releases/download/'+tag+'/' not in url or not url.endswith('/'+name):
    die('assets.url 不是本 tag 的具体 tag 直链（防 CDN 缓存老清单）: %s' % url)
if '/releases/latest/download/' not in latest or not latest.endswith('/'+name):
    die('assets.latest_url 不是 latest/download/<精确资产名>: %s' % latest)
if not re.fullmatch(r'[0-9a-f]{64}', sha): die('assets.sha256 不是 64 位 hex: %s' % sha)
if not size.isdigit() or int(size) < 24*1024: die('assets.size < 主题仓 MIN_PKG 24KiB（空壳/半包）: %s' % size)
rec = ((d.get('recommended') or {}).get(FMT) or {}).get(pkg)
if rec != name: die('recommended.%s.%s=%s 与精确资产名 %s 不符（清单串档）' % (FMT, pkg, rec, name))
cm = ((d.get('compat') or {}).get(FMT) or {}).get('MODE')
if not isinstance(cm, dict) or sorted(cm.keys()) != sorted(PKGS):
    die('compat.%s.MODE 缺位/不全（MODE 在 ipk/apk 分组内，不是顶层）: %s' % (FMT, cm))
if cm.get(pkg) != latest: die('compat.%s.MODE[%s] 与 latest_url 不符: %s' % (FMT, pkg, cm.get(pkg)))
f = ((d.get('formats') or {}).get(FMT) or {})
if f.get('kernel_series') != '5.4' or f.get('package_manager') != 'opkg':
    die('formats.%s 内核/包管理器不符 5.4/opkg: %s' % (FMT, f))
magic = str(f.get('magic_actual') or '')
allowed = {'ar:!<arch>+debian-binary+control.tar.gz+data.tar.gz', 'ipk:gzip-tar(24.10 opkg)'}
if magic not in allowed: die('formats.%s.magic_actual=%s 不在 ipk 双容器允许集' % (FMT, magic))
if magic not in (f.get('magic_allowed') or allowed): die('magic_actual 不在 magic_allowed 集')
if f.get('magic_ok') is False: die('清单自述 magic_ok=false')
print('[r408] 清单契约: tag=%s schema=5 single_package=false mode_packages=%s' % (tag, mp))
print('[r408] ✅ %s → %s / recommended=%s / compat.ipk.MODE 一致 / formats.magic=%s' % (mode, name, rec, magic))
open('/tmp/ztjm-r408-want','w').write(
 'WANT_URL=%s\nWANT_LATEST=%s\nWANT_SHA=%s\nWANT_SIZE=%s\nWANT_NAME=%s\n'
 'WANT_PKG=%s\nWANT_TAG=%s\nWANT_VER=%s\nWANT_PAGE=%s\n'
 % (url, latest, sha, size, name, pkg, tag, ver, page))
# magic_actual 含空格/括号，不进 shell 点文件；单独纯文本传 PYUNPACK
open('/tmp/ztjm-r408-magic','w').write(magic)
PYCONTRACT
then
  echo "::error::[r408] 清单契约不符（不静默回退 ztjm-suite、不猜包名、不装老包）"; exit 1
fi
. /tmp/ztjm-r408-want
# 收口：权威 tag 存在时，最终清单 tag 必须等于它（追新后的清单也不许串档）
if [ -n "$AUTH_TAG" ] && [ "$WANT_TAG" != "$AUTH_TAG" ]; then
  echo "::error::[r408] 最终清单 tag=$WANT_TAG != 权威 latest=$AUTH_TAG（拒绝装非最新版本）"; exit 1
fi

TMP="$(mktemp -d /tmp/r408.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
# ---- ⑤ 下载（R416 候选链逐候选 sha 校验；治主题仓发版瞬间资产缓存串档）----
# 旧逻辑「具体 tag 直链 HTTP 200 即认定包体」在主题仓刚发版、CDN 边缘还是老内容时，
# 会拿旧字节流去比新清单 sha → `[r408] 包体 sha256 与清单不符` 停编（#43 实证）。
# 现行：每个候选都带 no-cache + 唯一 query key，下载后**立刻**与清单 sha 比对，
# 命中才采用；全不命中才判红。sha 校验不放宽、版本不锁死、资产名仍全从清单动态读。
TS="$(date +%s)$$"
C1="$WANT_URL?ts=$TS"                 # ① 具体 tag 直链（权威优先）
C2="$WANT_LATEST?ts=${TS}b"           # ② latest/download 兜底
C3="$WANT_URL?nocache=${TS}c"         # ③ 换 query key 破 CDN 同 URL 缓存
SRC_DL=''; SRC_URL=''; GOT=''; DIAG=''
i=0
for C in "$C1" "$C2" "$C3"; do
  i=$((i+1))
  case "$i" in 1) LBL='tag-direct' ;; 2) LBL='latest-url' ;; *) LBL='tag-direct-nocache' ;; esac
  rm -f "$TMP/pkg.try"
  if [ -n "${ZTJM_LOCAL_PKG:-}" ]; then
    cp "$ZTJM_LOCAL_PKG" "$TMP/pkg.try"
    [ "$i" -eq 1 ] && { SRC_DL='local-selftest'; SRC_URL="$WANT_URL"; }
    OK=1
  elif [ -n "${ZTJM_DL_FIXTURE_DIR:-}" ]; then
    # 仅离线桩：按候选序号喂响应体，模拟「候选1 缓存旧包 / 候选2 正确包」
    if [ -f "$ZTJM_DL_FIXTURE_DIR/cand$i" ]; then
      cp "$ZTJM_DL_FIXTURE_DIR/cand$i" "$TMP/pkg.try"; OK=1
    else
      : > "$TMP/pkg.try"; OK=0
    fi
  else
    if curl -fsSL --retry 3 --max-time 300 \
         -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' "$C" -o "$TMP/pkg.try" 2>/dev/null; then
      OK=1
    else
      OK=0
    fi
  fi
  if [ "$OK" = 1 ]; then
    TRY_SHA="$(sha256sum "$TMP/pkg.try" | awk '{print $1}')"
    TRY_SIZE="$(stat -c%s "$TMP/pkg.try")"
    DIAG="$DIAG\n  · 候选$i($LBL): ${TRY_SIZE}B sha=$(printf '%.16s' "$TRY_SHA")…"
    if [ "$TRY_SHA" = "$WANT_SHA" ]; then
      mv "$TMP/pkg.try" "$TMP/pkg.ipk"
      GOT="$TRY_SHA"; SRC_DL="$LBL"
      case "$i" in 1) SRC_URL="$WANT_URL" ;; 2) SRC_URL="$WANT_LATEST" ;; *) SRC_URL="$WANT_URL" ;; esac
      say "✅ 候选$i($LBL) sha 与清单一致，采用（tag=$WANT_TAG / 资产=$WANT_NAME）"
      break
    fi
    say "⚠ 候选$i($LBL) sha 不符（疑似 CDN 缓存老包体），继续下一候选"
    GOT="$TRY_SHA"
  else
    DIAG="$DIAG\n  · 候选$i($LBL): 下载失败"
    say "⚠ 候选$i($LBL) 下载失败，继续下一候选"
  fi
done
if [ -z "$SRC_DL" ] || [ "$GOT" != "$WANT_SHA" ]; then
  echo "::error::[r408] 包体 sha256 与清单不符: 期望 $WANT_SHA 实得 ${GOT:-未取到}"
  printf '[r408] 候选诊断:%b\n' "$DIAG"
  echo "[r408] 清单 tag=$WANT_TAG / 权威=${AUTH_TAG:-不可用} / 清单来源=$SRC_MAN / 资产=$WANT_NAME"
  # 交叉诊断（不判红、不改判定）：区分「主题仓清单/SUMS 串档」与「CDN 缓存老包体」
  for S in "$REPO/releases/download/$WANT_TAG/SHA256SUMS.txt" \
           "$REPO/releases/download/$WANT_TAG/$WANT_NAME.sha256"; do
    if curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' "$S" -o "$TMP/sums.txt" 2>/dev/null; then
      SS="$(awk -v n="$WANT_NAME" '{gsub(/^\.\//,"",$2); if($2==n && $1 ~ /^[0-9a-fA-F]{64}$/){print $1; exit}
            if(NR==1 && $1 ~ /^[0-9a-fA-F]{64}$/ && NF==1){print $1; exit}}' "$TMP/sums.txt")"
      [ -z "$SS" ] && SS="$(grep -oE '[0-9a-f]{64}' "$TMP/sums.txt" | head -1)"
      if [ -n "$SS" ]; then
        if [ "$SS" = "$WANT_SHA" ]; then
          echo "[r408] 交叉诊断: $(basename "$S") 与清单 sha 一致 → 清单没错，多为 CDN/下载路径缓存，请重跑 Run"
        else
          echo "::warning::[r408] 交叉诊断: $(basename "$S")=$SS != 清单 $WANT_SHA → 主题仓该 tag 资产与其校验文件串档，需主题仓重发/修清单"
        fi
      fi
    fi
  done
  echo "::error::[r408] 全部候选均未命中清单 sha，拒绝用未核验包体继续编译（不静默降级/不放宽校验）"
  exit 1
fi
[ "$(stat -c%s "$TMP/pkg.ipk")" = "$WANT_SIZE" ] || { echo "::error::[r408] 包体 size 与清单不符: 期望 $WANT_SIZE"; exit 1; }
case "$WANT_NAME" in *.apk) echo "::error::[r408] 5.4/24.10 只接 .ipk(opkg)，拉到 6.18 的 .apk"; exit 1 ;; esac
say "✅ $MODE → $WANT_NAME ($WANT_SIZE B / sha $(printf '%.16s' "$GOT")… / tag $WANT_TAG / 命中 $SRC_DL / 权威 ${AUTH_TAG:-不可用})"

# 解包前清空 files/（R249 防混存；apply-mode-config.sh 在其后写配置，顺序不变）
rm -rf "$FILES"; mkdir -p "$FILES"
# 解包：24.10 opkg ipk 双容器（gzip-tar 三件套 / ar）+ 通用 ar + 魔数自适应 + 清单 magic 对照
if ! ZTJM_FILES="$FILES" ZTJM_MODE="$MODE" ZTJM_PKG="$WANT_PKG" ZTJM_TAG="$WANT_TAG" \
     ZTJM_VER="$WANT_VER" ZTJM_ASSET="$WANT_NAME" ZTJM_SHA="$WANT_SHA" ZTJM_URL="$SRC_URL" \
     ZTJM_AUTH_TAG="$AUTH_TAG" ZTJM_SOURCE_MANIFEST="$SRC_MAN" ZTJM_DL_SOURCE="$SRC_DL" \
     ZTJM_MAGIC="$(cat /tmp/ztjm-r408-magic)" ZTJM_PAGE="$WANT_PAGE" python3 - "$TMP/pkg.ipk" <<'PYUNPACK'
import sys, io, os, tarfile, gzip, hashlib, lzma, subprocess
pkg = sys.argv[1]
files = os.environ['ZTJM_FILES']
d = open(pkg,'rb').read()
print('[r408-unpack] diag: size=%d sha=%s magic=%s' % (len(d), hashlib.sha256(d).hexdigest()[:16], d[:8].hex()))
IPK_MEMBERS = {'debian-binary','control.tar.gz','data.tar.gz'}
body, ctl, container, members = None, b'', '', []
if d.startswith(b'!<arch>\n'):
    container='ar:!<arch>+debian-binary+control.tar.gz+data.tar.gz'; off=8; longtable=b''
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
    container='ipk:gzip-tar(24.10 opkg)'
    raw = gzip.GzipFile(fileobj=io.BytesIO(d)).read()
    outer = tarfile.open(fileobj=io.BytesIO(raw))
    for m in outer.getmembers():
        nm=m.name.lstrip('./'); members.append(nm)
        b=outer.extractfile(m).read() if m.isfile() else b''
        if nm=='control.tar.gz': ctl=b
        if nm=='data.tar.gz': body=b
    if not IPK_MEMBERS.issubset(set(members)):
        raise SystemExit('gzip 但无 24.10 opkg 三件套，很可能拉到 6.18 的 apk v2 段')
else:
    raise SystemExit('魔数不是 ipk 双容器之一（ADBd/apk v3 或坏包）')
print('[r408-unpack] 容器=%s 成员=%s' % (container, members))
if container != os.environ['ZTJM_MAGIC']:
    raise SystemExit('包体容器 %s 与清单 formats.ipk.magic_actual=%s 不符（清单说谎/串包）' % (container, os.environ['ZTJM_MAGIC']))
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
    open(dst,'wb').write(data.extractfile(m).read())
    # R415：还原 ipk 内 tar 权限位（主题包 Makefile 用 $(INSTALL_BIN) 装两个 CGI）。
    #   旧写法只写内容、不 chmod → files/ 里 CGI 落成 0644，刷机后 uhttpd 执行 CGI 失败，
    #   13 段取数全 '--'。这是「界面在、数值读不出来」的本仓真根因之一。
    os.chmod(dst, m.mode & 0o777)
    n+=1
print('[r408-unpack] ✅ 解出 %d 文件进 %s（R415 已还原包内权限位；不改包内任何配置）' % (n,files))
# R441 · 模式包 10 项装机映射逐项回读（缺一拒编，防编译绿/刷机无界面）
#   主题仓 R437 版起按 R434 口径不再装独立 admin.htm 面板，
#   ztjm-entry 的 ADMIN 改指 /cgi-bin/luci/ 真 LuCI 后台；
#   旧 KEY 硬要 admin.htm 会把新版主题包判成缺件、9 个 job 全挂在拉包步（与 #51 同型）。
KEY=['www/ztjm.html','www/luci-static/ztjm/css/cascade.css','www/luci-static/ztjm/js/ztjm.js',
     'www/luci-static/ztjm/login.htm','www/luci-static/ztjm/'+os.environ['ZTJM_PAGE'],
     'www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry',
     'usr/lib/ztjm/ztjm-entry-index.html','etc/ztjm/i18n/zh-cn.json',
     'usr/share/luci/menu.d/ztjm-zh-cn.json']
miss=[k for k in KEY if not os.path.isfile(os.path.join(files,k))]
if miss: raise SystemExit('R441 模式包缺装机件(%d/10): %s' % (len(miss), ', '.join(miss)))
# 系统后台入口能力：认"后台可达"不认具体文件名（新/老形态二选一，真缺件才拒编）
entry=open(os.path.join(files,'www/cgi-bin/ztjm-entry'),'r',encoding='utf8',errors='ignore').read()
login=open(os.path.join(files,'www/luci-static/ztjm/login.htm'),'r',encoding='utf8',errors='ignore').read()
new_backend = '/cgi-bin/luci/' in entry and '<form' in login \
              and 'luci_username' in login and 'luci_password' in login
legacy_panel = os.path.isfile(os.path.join(files,'www/luci-static/ztjm/admin.htm'))
if not (new_backend or legacy_panel):
    raise SystemExit('R441 系统后台入口不可达：ztjm-entry 无 /cgi-bin/luci/ 真后台 + 登录页不可提交，且无 admin.htm 老面板')
print('[r441-unpack] ✅ 系统后台入口=%s（真 LuCI 后台 + 可提交登录页 / 老静态面板）'
      % ('真LuCI后台' if new_backend else '老admin.htm面板'))
print('[r408-unpack] ✅ R441 10 项装机映射齐全（含模式页 %s / 只读取数 / 中文词表 / 包固化入口）' % os.environ['ZTJM_PAGE'])
# R415：取数/分流 CGI 必须可执行（uhttpd cgi_prefix=/cgi-bin 直接 exec）
CGI=['www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry']
for k in CGI:
    p=os.path.join(files,k)
    if not (os.stat(p).st_mode & 0o111):
        raise SystemExit('R415 CGI 不可执行（%s）→ 界面数值会全 --；检查主题包 INSTALL_BIN 或解包权限' % k)
print('[r415-cgi] ✅ 取数/分流 CGI 均可执行（13 段遥测真值链 / 根分流入口）')
os.makedirs(os.path.join(files,'etc'), exist_ok=True)
open(os.path.join(files,'etc','ztjm-pkgs-release'),'w').write(
 'ZTJM_TAG=%s\nZTJM_VERSION=%s\nZTJM_MODE=%s\nZTJM_PKG=%s\nZTJM_ASSET=%s\n'
 'ZTJM_SHA256=%s\nZTJM_URL=%s\nZTJM_SCHEMA=5\nZTJM_SINGLE_MODE_PACKAGE=1\n'
 'ZTJM_AUTH_TAG=%s\nZTJM_SOURCE_MANIFEST=%s\nZTJM_DL_SOURCE=%s\n'
 % (os.environ['ZTJM_TAG'],os.environ['ZTJM_VER'],os.environ['ZTJM_MODE'],
    os.environ['ZTJM_PKG'],os.environ['ZTJM_ASSET'],os.environ['ZTJM_SHA'],os.environ['ZTJM_URL'],
    os.environ['ZTJM_AUTH_TAG'],os.environ['ZTJM_SOURCE_MANIFEST'],os.environ.get('ZTJM_DL_SOURCE','unknown')))
PYUNPACK
then
  echo "::error::[r408] 解包失败（详见 [r408-unpack] 诊断）"; exit 1
fi
say "✅ $MODE 当前权威最新包已固化进 files/（配置全部由固件仓编译期解决 / 版本戳 $WANT_TAG / 来源 $SRC_MAN）"
