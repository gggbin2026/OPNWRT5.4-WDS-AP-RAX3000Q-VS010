#!/bin/sh
# MODE3 · 可传入模式（AP / WDS-Z / WDS-K）；主题仓按模式给对应主题包，
# 当前线上为单包 ztjm-suite（含 ap.htm / wds.htm / admin.htm），
# 由 apply-mode-config.sh 按模式固化角色与根入口，运行期无需切换。
ZTJM_MODE="${1:-AP}"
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
#   （历史归档·R405 前单包合包链）配置 100% 由主题包安装文件自带。
#   R405 起现行拉包链是 tools/fetch-mode-theme.sh：主题包只给界面/后台/只读取数，
#   配置全归固件仓 config/mode/<模式> 编译期固化；本脚本仅作旧线留档，workflow 不再调用。
# R218 · 对齐主题仓 R318 单包化 / latest-release.json schema 5：
#   清单递归只收【纯资产名】(过滤 latest_url/url 等完整 URL)，并校验恰好 1 个 ztjm-suite*.ipk
# R223: 修 v1.0.32 SDK ipk 的 ar 成员名带 / 后缀导致的解包误判(对齐主题仓 R325 主件口径)。
# R249 · 修「主题仓说拉到的不是最新、是混存老包」两个真因：
#   ① /releases/latest/download/latest-release.json 走 CDN，主题仓刚发新版后的短窗口内
#      可能仍返回【旧 tag 的清单】；旧清单的 tag / 资产名 / sha 完全自洽 → 编译绿灯但装老包。
#      现先取 API /releases/latest 的权威 tag（API 限流时退 releases.atom），与清单 tag 硬比对，
#      不等即判红并点名「CDN 缓存老清单」，绝不静默用旧包；资产名版本串也必须与权威 tag 一致。
#      下载优先用 API 给的 browser_download_url（具体 tag 的资产直链），不再依赖 latest 重定向。
#   ② 旧口径 mkdir -p "$FILES" 后直接覆盖解包，旧包解出而新包已删的文件会残留 → 新旧混存。
#      现解包前清空 files/（step7 是 files/ 唯一写入者，接线 step8 在其后），杜绝混存。
# R250 · 把「一定拉最新」做成硬保证（用户明确要求：宁可拒编，不装老包）：
#   ① API 与 atom 权威 latest 都不可达 → 无法证明清单是最新，直接判红；
#      确需离线编才显式设 ZTJM_ALLOW_UNAUTH=1 放行，并打 ::warning:: 留痕。
#   ② API 成功时，资产名必须属于该 tag 的 API assets 列表（防清单 tag 对、资产错档）。
#   ③ 解包时把 control.tar.gz 的 Version 与权威版本号硬比对（防清单+包体一起缓存老包）。
#   ④ 下载仍优先 API browser_download_url 具体 tag 直链；files/ 解包前清空防混存。
#   降级口径：仅 ① 可由 ZTJM_ALLOW_UNAUTH=1 显式放行，且永远留痕。
# B（一次性）三处：① 拉 latest-release.json 用 curl no-cache 头 + 时间戳、每次覆盖写；
#   ② 缓存 key 绑 tag+sha 或直接不缓存（本仓 build.yml 零 actions/cache、包体 mktemp + trap 清，
#      天然不缓存那几 MB 包，D31 护栏锁死）；③ 解包前清空目录、解后 sha256sum -c 不过 exit 1。
# 不做任何 Rxxx 兜底/补齐/加固/54 项核验; 拉不到或解包不全就判红(不放水)。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="$WS/openwrt/files"
REPO="${ZTJM_REPO:-https://github.com/gggbin2026/AP-WDS-ZTJM}"
SUF="${REPO#https://github.com/}"; OWNER="${SUF%%/*}"; REPON="${SUF#*/}"
say(){ echo "[ztjm] $*"; }
mkdir -p "$FILES"

# R249 · 权威 latest tag（API 优先，atom 兜底）：不把 CDN 上的 latest/download 清单当唯一真值
AUTH_TAG=""; AUTH_SRC=""
API="${ZTJM_API_URL:-https://api.github.com/repos/$OWNER/$REPON/releases/latest}"
if curl -fsSL --max-time 30 -H 'Accept: application/vnd.github+json' -H 'Cache-Control: no-cache' "$API" -o /tmp/ztjm-api.json 2>/dev/null; then
  AUTH_TAG="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf8"));t=str(d.get("tag_name",""));print(t if t.startswith("v") else "")' /tmp/ztjm-api.json 2>/dev/null || true)"
  [ -n "$AUTH_TAG" ] && AUTH_SRC=api
  [ -n "$AUTH_TAG" ] && printf '%s\n' "$AUTH_TAG" > /tmp/ztjm-auth-tag
fi
if [ -z "$AUTH_TAG" ]; then
  AUTH_TAG="$(curl -fsSL --max-time 30 -H 'Cache-Control: no-cache' "$REPO/releases.atom" 2>/dev/null \
        | grep -oE '<title>v[0-9][^<]*</title>' | head -1 | sed -e 's/<[^>]*>//g' -e 's/^ *//' -e 's/ *$//' || true)"
  [ -n "$AUTH_TAG" ] && AUTH_SRC=atom
  [ -n "$AUTH_TAG" ] && printf '%s\n' "$AUTH_TAG" > /tmp/ztjm-auth-tag
fi
if [ -z "$AUTH_TAG" ]; then
  if [ "${ZTJM_ALLOW_UNAUTH:-0}" != "1" ]; then
    echo "::error::[ztjm] R250 严格最新口径：API 与 atom 权威 latest 均不可达，无法证明 /releases/latest/download 清单是最新 Release（可能仍是 CDN 缓存的老清单）→ 拒绝编译；请重跑或稍后再试，确需离线编才显式设 ZTJM_ALLOW_UNAUTH=1"
    exit 1
  fi
  echo "::warning::[ztjm] ZTJM_ALLOW_UNAUTH=1 显式放行：仅按清单自洽编译，装机版本不保证是最新（R250 默认严格模式已旁路）"
else
  say "权威 latest: $AUTH_TAG / 来源=$AUTH_SRC"
fi

# 最新正式 Release: 固定清单 → GitHub API → atom → expanded_assets, 只认 v* 与 .ipk
TAG=""; ASSETS=""; SRC=""
MAN="$REPO/releases/latest/download/latest-release.json"
# B①（一次性）：拉清单用 no-cache 头 + 时间戳 query 绕过 CDN，且每次显式覆盖写，
#     不让上一次 run 残留的旧清单被 CJ 逻辑读走（curl -o 失败时旧文件仍在）。
rm -f /tmp/ztjm-manifest.json
if curl -fsSL --max-time 30 \
     -H 'Cache-Control: no-cache' -H 'Pragma: no-cache' \
     "${MAN}?ts=$(date +%s)$$" -o /tmp/ztjm-manifest.json 2>/dev/null; then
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
  API="${ZTJM_API_URL:-https://api.github.com/repos/$OWNER/$REPON/releases/latest}"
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
# R249 交叉校验 ①：清单 tag 必须等于权威 latest tag（防 CDN 缓存老清单）
if [ -n "$AUTH_TAG" ] && [ "$TAG" != "$AUTH_TAG" ]; then
  echo "::error::[ztjm] 清单 tag=$TAG 与最新 Release=$AUTH_TAG 不一致（发现源=$SRC / 权威源=$AUTH_SRC）→ /releases/latest/download CDN 缓存了老清单，禁止用老包编译"; exit 1
fi
# R249 交叉校验 ②：资产名版本串必须与权威 tag 一致（防清单/资产串档）
VER="$(printf '%s' "${AUTH_TAG:-$TAG}" | sed 's/^v//')"
case "$ASSETS" in
  *"$VER"*) : ;;
  *) echo "::error::[ztjm] 资产名不含权威版本 $VER: $ASSETS（清单与资产串档，禁止编固件）"; exit 1 ;;
esac
say "  ✅ R249 版本交叉校验: 清单=$TAG / 权威=${AUTH_TAG:-不可达(放行)} / 资产版本=$VER"
# R250 交叉校验 ③：API 成功时，资产名必须属于该 tag 的 API assets 列表
if [ "$AUTH_SRC" = "api" ] && [ -s /tmp/ztjm-api.json ]; then
  python3 - /tmp/ztjm-api.json "$ASSETS" <<'PYR250A' || { echo "::error::[ztjm] R250 资产不在权威 tag 的 Release 资产列表内，拒绝编固件"; exit 1; }
import json,sys
d=json.load(open(sys.argv[1],encoding='utf8'))
names=[a.get('name','') for a in d.get('assets',[]) if a.get('name','').endswith('.ipk')]
want=sys.argv[2].split()
print('[ztjm] R250 API 该 tag 的 ipk 资产:', ', '.join(names))
if str(d.get('tag_name','')) != open('/tmp/ztjm-auth-tag','r').read().strip():
    raise SystemExit('API tag_name 与权威 tag 不一致')
if len(names)!=1 or any(a not in names for a in want):
    raise SystemExit('资产 %s 不属于权威 tag 的 ipk 资产 %s' % (want,names))
PYR250A
  say "  ✅ R250 资产归属权威 tag 的 Release 资产列表"
fi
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

# R249 防混存：解包前清空 files/（step7 是 files/ 唯一写入者，接线 step8 在其后）
rm -rf "$FILES"; mkdir -p "$FILES"
BASE="$REPO/releases/download/$TAG"
TMP="$(mktemp -d /tmp/ztjm.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
for a in $ASSETS; do
  # R249：优先用 API 里具体 tag 的资产直链，绕开 /releases/latest/download 的 CDN 缓存重定向
  DL="$BASE/$a"
  if [ -s /tmp/ztjm-api.json ]; then
    BU="$(python3 -c 'import json,sys;d=json.load(open(sys.argv[1],encoding="utf8"));print(next((x.get("browser_download_url","") for x in d.get("assets",[]) if x.get("name")==sys.argv[2]),""))' /tmp/ztjm-api.json "$a" 2>/dev/null || true)"
    case "$BU" in *"/releases/download/$TAG/"*) DL="$BU"; say "  ✅ 用 API 具体 tag 资产直链（不经 latest 缓存）" ;; esac
  fi
  curl -fsSL --retry 3 --max-time 300 "$DL" -o "$TMP/$a" || {
    echo "::error::[ztjm] 下载失败: $a (tag=$TAG / url=$DL)"; exit 1; }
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
  ZTJM_WANT_VER="$VER" python3 - "$TMP/$a" "$FILES" "$TMP/$a.landed.sha256" <<'PYUNPACK' || { echo "::error::[ztjm] 解包失败/格式不支持: $a（详见上方 [ztjm-unpack] 诊断）"; exit 1; }
import sys, io, os, tarfile, subprocess, hashlib, lzma, gzip
pkg, files, landed_list = sys.argv[1], sys.argv[2], sys.argv[3]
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
# R250：包内 Version 是包自身真值，不依赖清单/CDN；防清单与包体一起缓存成老版本
import re as _re
_want=os.environ.get('ZTJM_WANT_VER','')
_m=_re.search(r'^Version:\s*(\S+)', c, _re.M)
_got=_m.group(1) if _m else ''
if _want and _got.split('-')[0] != _want:
    die('包内 control Version=%s 与权威版本 %s 不符（清单/包体串档为老包，拒绝装）' % (_got,_want))
print('[ztjm-unpack] 控制段校验 OK: Architecture: all / Version=%s（R250 权威=%s）' % (_got,_want or '不可达'))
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
landed = []
for m in tf.getmembers():
    if not m.isfile(): continue
    rel = m.name.lstrip('/')
    # R346 真缺口：24.10 ipkg-build 的 data.tar.gz 成员名是 ./xxx，不归一化会全跳过、落地 0 文件
    while rel.startswith('./'): rel = rel[2:]
    if rel.startswith('.') or '..' in rel.split('/'): continue
    dst = os.path.join(files, rel)
    os.makedirs(os.path.dirname(dst) or files, exist_ok=True)
    _data = tf.extractfile(m).read()
    with open(dst, 'wb') as o: o.write(_data)
    landed.append('%s  %s\n' % (hashlib.sha256(_data).hexdigest(), dst))
    # R247: 主题包 Makefile 对 etc/hotplug.d/iface/99-ztjm-lan-fallback 用 INSTALL_BIN(0755),
    #   旧白名单未含该目录且文件名不以 .sh 结尾 → 落地按 umask 0644, 与包内权限不一致。
    if rel.startswith(('www/cgi-bin/', 'etc/init.d/', 'etc/uci-defaults/',
                       'etc/hotplug.d/', 'usr/sbin/', 'usr/bin/', 'usr/libexec/', 'lib/upgrade/keep.d/')) \
       or rel.endswith(('.sh', 'ztjm-data', 'ztjm-role', 'ztjm-update', 'ztjm')):
        os.chmod(dst, 0o755)
    cnt += 1
if not cnt: die('data 段解出 0 个文件（包体异常）')
with open(landed_list, 'w') as f: f.writelines(landed)
print('[ztjm]   解包 %d 文件 (%s / %s / %s) / 落地清单 %s' % (cnt, container, name, comp, landed_list))
PYUNPACK
  # B③（一次性）：解后逐文件 sha256sum -c，落地字节与包内真值不符 / 半包 / 被覆盖 → exit 1
  LANDED_N="$(wc -l < "$TMP/$a.landed.sha256")"
  sha256sum -c "$TMP/$a.landed.sha256" > /tmp/ztjm-landed-check.log 2>&1 || {
    echo "::error::[ztjm] 解包后 sha256sum -c 失败（落地文件与包内真值不符/半包/混存覆盖）："; cat /tmp/ztjm-landed-check.log; exit 1; }
  say "  ✅ 解后 sha256sum -c: $LANDED_N 文件 0 失败（B③ 落盘完整性）"
  UNPACKED=$((UNPACKED+1)); say "  ✅ 解包 $a (R227 R346 双容器 + 通用 ar + 魔数自适应 + 契约)"
done

# ---- R271 入口页只补缺（对齐主题仓 R393 主件 228 行）----
#   R393 起合包不再装机 /www/index.html（运行期 opkg 装与 luci-base 冲突），
#   模板随包落 /usr/lib/ztjm/ztjm-entry-index.html，由「接线主件解包后从模板补写」。
#   本仓没有 nwrt/ 接入主件，编译期解包进 files/ 后必须在此自补，否则：
#     ① step10 接线 --tree（R268_MAP 硬断言 www/index.html）判红；
#     ② step12 --image 镜像内回读判红；
#     ③ 刷机后根入口先落 luci-base 原生页，要等 34 脚本开机补。
#   只补缺 / 非本仓入口页才覆盖，与 33/34/postinst/引擎四层同口径；
#   零 uci、零服务、零运行期写者，纯编译期静态资源落地（配置仍 100% 归主题包）。
IDX="$FILES/usr/lib/ztjm/ztjm-entry-index.html"
if [ -s "$IDX" ]; then
  mkdir -p "$FILES/www"
  for EP in "$FILES/www/index.html" "$FILES/www/ztjm.html"; do
    if [ ! -e "$EP" ] || ! grep -q 'ztjm-entry' "$EP" 2>/dev/null; then
      cp -f "$IDX" "$EP" 2>/dev/null || { echo "::error::[ztjm] R271 入口页补写失败: ${EP#$FILES/}"; exit 1; }
      say "  ✅ R271 从随包模板补入口页: ${EP#$FILES/}"
    fi
  done
  # 硬判红只落在「新包形态（模板在）」：老包自带合规 index.html、桩包/半包由 R247 关键件
  # 与 step10 --tree 断言覆盖，不叠加门禁、零桩回归（R249/test-brush-contract 形态不变）。
  if ! grep -q 'ztjm-entry' "$FILES/www/index.html" 2>/dev/null; then
    echo "::error::[ztjm] R271 根入口页补写后仍未指向分流 CGI（随包模板不含 ztjm-entry）"; exit 1
  fi
  say "  ✅ R271 根入口页由随包模板补写并指向分流 CGI（R393+ 新包形态）"
else
  say "  ℹ R271 无随包入口模板（老包/桩形态），根入口由包内自带页与 step10 --tree 断言覆盖"
fi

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
  echo "ZTJM_AUTH_TAG=${AUTH_TAG:-self}"; echo "ZTJM_AUTH_SOURCE=${AUTH_SRC:-self}";
  echo "ZTJM_STRICT_LATEST=$([ "${ZTJM_ALLOW_UNAUTH:-0}" = "1" ] && echo 0 || echo 1)";
  echo "ZTJM_ASSETS=$ASSETS"; echo "ZTJM_UNPACKED=$UNPACKED"; echo "ZTJM_BUILT=$(date -u +%FT%TZ)"; } \
  > "$FILES/etc/ztjm-pkgs-release"
echo "::notice::[ztjm] 装机主题包 = $TAG / 资产 = $ASSETS / 发现源=$SRC / 权威=${AUTH_SRC:-self} / 版本交叉校验通过 / 解包 $UNPACKED 个 / files 已清空防混存"
[ -n "$AUTH_TAG" ] || echo "::warning::[ztjm] 本次为 ZTJM_ALLOW_UNAUTH=1 放行编译，装机版本不保证最新；默认严格模式会在权威不可达时拒编"
say "✅ 主题安装包 $UNPACKED 个全部解包装进固件 files/（配置/界面/切换/取数一律由主题包提供）"
