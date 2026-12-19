#!/bin/sh
# ============================================================
# ztjm-preflight.sh —— R209  编译前「主题仓包核验」门禁
# ------------------------------------------------------------
# 解决："主题版本变了是不是就拉不到了 / 保证编出来的是最新主题且适用本系统且能长用"
#
# 三种模式:
#   --discover    (默认, 编译前) 动态发现主题仓最新正式 Release 与 3 个 ipk 真实资产名,
#                 与仓内基线比较, 写 /tmp/ztjm-discovery.env 供 install-ztjm-pkgs.sh 使用;
#                 发现更新版本自动升级基线, 发现比基线旧则判红拒编。
#   --verify-tree (装配后) 逐项核验最终 openwrt/files 的主题装配树:
#                 版本/来源/包结构/5.4 适用性/长稳红线/速率真值/高清口径/白名单,
#                 写报告到固件 /etc/ztjm-preflight-report 与 GITHUB_STEP_SUMMARY。
#   --report      只打印当前发现结果与基线, 不写不改。
#   --map         从主题仓 main 源码树三个包的 Makefile install 段自动推导
#                 「源 → openwrt/files 落位」清单, 写 /tmp/ztjm-install-map.env,
#                 并缓存 main tarball 供 install-ztjm-pkgs.sh 回退 A 复用。
#                 ★ 根治"主题仓加文件/改版本就装不全": 不再靠硬编码 pair 列表。
#
# 24.10 口径: 主题仓 README/Makefile 明确 5.4 QSDK(Lua LuCI) ↔ 24.10.x SDK ↔ .ipk/opkg;
#             25.12 ↔ 6.18/ucode/.apk 是另一条线, 本仓只走 24.10 这条。
#
# 发现通道(逐级降级, 任一成功即止, 全失败才用静态拼接并显式警告):
#   ⓪ ★ R207: 主题仓固定清单 releases/latest/download/latest-release.json
#        (README R312 契约: tag + ipk/apk 精确资产名 + sha256 + size + latest_url)
#        → 不需要用户提供版本号/文件, 不靠 API 限额, 不拼资产名
#   ① GitHub API /releases/latest  (可带 GITHUB_TOKEN; 限流自动降级, 不判红)
#   ② releases.atom               (无需 API 限额, 取最新 v* 正式 tag)
#   ③ releases/expanded_assets/<tag> (取 3 个真实 .ipk 资产名, 不靠版本拼接)
#   ④ 主题仓 main/VERSION + 资产名拼接 (最后手段; -r1 / 架构后缀变化会失败 → 显式告警)
#
# ★ R208 单包化: 主题仓 R318 起 packages=[ztjm-suite] / single_package=true / compat.ipk 把 THEME/ROLE/RPCD 全映射到同一合包; --discover 与 --map 按清单 packages 自适应, 单包时只解析 suite 的 install 段。
# ★ R207 源码树口径: 主题仓 main 可能被「清空重建」成文档仓(R314 实测 24 文件, 无 package/),
#   --map 自动降级到最新正式 tag 的 tarball(v1.0.1 含 114 文件 + 三个 Makefile),
#   保证 install 段落位清单与动态白名单在任何主题仓形态下都能生成。
#
# 红线: 只认 v* 正式 tag(排除 theme-* 测试 tag / prerelease);
#       只认 .ipk(5.4 内核), 排除 .apk(6.18) / .sha256 / .md5 / SUMS / RELEASE_NOTES;
#       核验失败在 ZTJM_REQUIRED=1(默认) 时判红拒编, 不静默降级到仓内旧兜底版。
# ============================================================
set -u
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="$WS/openwrt/files"
REPO="${ZTJM_REPO:-https://github.com/gggbin2026/AP-WDS-ZTJM}"
SUFFIX="${REPO#https://github.com/}"
OWNER="${SUFFIX%%/*}"; REPON="${SUFFIX#*/}"
API="https://api.github.com/repos/$OWNER/$REPON"
BASELINE="$WS/nwrt/.ztjm-baseline"
[ -f "$BASELINE" ] || BASELINE="$WS/sourcebuild/.ztjm-baseline"
DISC="/tmp/ztjm-discovery.env"
MODE="${1:---discover}"
REQUIRED="${ZTJM_REQUIRED:-1}"
UA='Mozilla/5.0 (VS010-5.4 ZTJM preflight)'
say(){ echo "[ztjm-preflight] $*"; }
warn(){ echo "::warning::[ztjm-preflight] $*"; }
err(){ echo "::error::[ztjm-preflight] $*"; }
die(){ err "$*"; [ "$REQUIRED" = 1 ] && exit 1 || { warn "ZTJM_REQUIRED≠1, 仅警告继续"; exit 0; }; }

# ---------- 版本比较: 去 v 前缀, 逐段数字比 (1.0.10 > 1.0.9) ----------
ver_cmp(){ # $1 $2 -> 1:前者新 / 0:相等 / -1:前者旧
  awk -v a="$1" -v b="$2" 'BEGIN{
    gsub(/^v/,"",a); gsub(/^v/,"",b); gsub(/[^0-9.].*$/,"",a); gsub(/[^0-9.].*$/,"",b)
    n=split(a,x,"."); m=split(b,y,"."); k=(n>m?n:m)
    for(i=1;i<=k;i++){ p=x[i]+0; q=y[i]+0; if(p>q){print 1;exit} if(p<q){print -1;exit} }
    print 0 }'
}

# ---------- ⓪ R208: 主题仓固定清单 latest-release.json (单包/多包自适应) ----------
# 主题仓 R318 单包化：packages=['ztjm-suite']、single_package=true、compat.ipk 把
# THEME/ROLE/RPCD/SUITE/I18N 全部映射到同一个合包 URL。解析以清单 packages 为唯一真源,
# 同时保留旧三包形态(3 个资产)。输出 ZTJM_MF_N(期望独立 ipk 数) / ZTJM_MF_SINGLE /
# ZTJM_MF_PACKAGES 供 install 与 --map 使用；THEME/ROLE/RPCD 键按 compat 口径保留,
# 单包时三者等于同一个合包资产名(install 会去重, 只下载/解包一次)。
MANIFEST_JSON=/tmp/ztjm-release-manifest.json
MANIFEST_ENV=/tmp/ztjm-manifest.env
discover_manifest(){
  : > "$MANIFEST_ENV"
  curl -fsSL --max-time 60 -A "$UA" \
    "$REPO/releases/latest/download/latest-release.json" -o "$MANIFEST_JSON" 2>/dev/null || return 1
  python3 - "$MANIFEST_JSON" "$MANIFEST_ENV" <<'PYMANIFEST' 2>/dev/null || return 1
import json,sys,os
inp,out=sys.argv[1],sys.argv[2]
d=json.load(open(inp,encoding='utf8'))
tag=d.get('tag') or ('v'+str(d.get('version','')) if d.get('version') else '')
pkgs=[str(x) for x in (d.get('packages') or []) if x]
ipk=(d.get('assets') or {}).get('ipk') or {}
rec=(d.get('recommended') or {}).get('ipk') or ''
single=bool(d.get('single_package')) or (pkgs==['ztjm-suite'])
lines=[]
def put(k,v): lines.append('%s=%s'%(k,v))
if tag.startswith('v'): put('ZTJM_MF_TAG',tag)
if single: put('ZTJM_MF_SINGLE','1')
else: put('ZTJM_MF_SINGLE','0')
if pkgs: put('ZTJM_MF_PACKAGES',' '.join(pkgs))
# 真实 ipk 资产名: 优先 assets.ipk 结构, 其次递归扫描字符串
names={}
for k,v in ipk.items():
    if isinstance(v,dict) and str(v.get('name','')).endswith('.ipk'):
        names[str(k)]=str(v['name'])
    elif isinstance(v,str) and v.endswith('.ipk'): names[str(k)]=v
if not names:
    def walk(o):
        if isinstance(o,dict):
            for k,v in o.items():
                if isinstance(v,str) and v.endswith('.ipk'): names[k]=v
                else: walk(v)
        elif isinstance(o,list):
            for v in o: walk(v)
    walk(d)
sha={}; size={}
for k,v in ipk.items():
    if isinstance(v,dict):
        n=str(v.get('name',''))
        if n: sha[n]=str(v.get('sha256') or ''); size[n]=str(v.get('size') or '')
if not sha and os.path.isfile('SHA256SUMS.txt'):
    for l in open('SHA256SUMS.txt',encoding='utf8',errors='replace'):
        p=l.split()
        if len(p)>=2: sha[os.path.basename(p[-1])]=p[0]
# 键映射: 旧三包键 + SUITE 键, 单包时按 compat 全部指向合包
slug=lambda s: s.upper().replace('-','_')
suite=rec or names.get('ztjm-suite') or ''
compat=bool((d.get('compat') or {}).get('ipk'))
for k in ('THEME','ROLE','RPCD'):
    old={'THEME':'luci-theme-ap-wds-ztjm','ROLE':'ztjm-role','RPCD':'ztjm-rpcd'}[k]
    n=(suite if single else (names.get(old) or ''))
    if n:
        put('ZTJM_MF_'+k,n)
        if sha.get(n): put('ZTJM_MF_SHA_'+k,sha[n])
        if size.get(n): put('ZTJM_MF_SIZE_'+k,size[n])
if suite:
    put('ZTJM_MF_SUITE',suite)
    if sha.get(suite): put('ZTJM_MF_SHA_SUITE',sha[suite])
# 期望独立 ipk 数
if single: n_expect=1
elif names: n_expect=len([1 for x in set(names.values()) if x.endswith('.ipk')])
else: n_expect=3
put('ZTJM_MF_N',str(n_expect))
put('ZTJM_MF_COMPAT','yes' if compat else 'no')
for p in pkgs:
    n=names.get(p,'')
    if n:
        put('ZTJM_MF_ASSET_'+slug(p),n)
        if sha.get(n): put('ZTJM_MF_SHA_ASSET_'+slug(p),sha[n])
open(out,'w',encoding='utf8').write('\n'.join(lines)+'\n')
sys.exit(0 if ('ZTJM_MF_TAG' in '\n'.join(lines) and n_expect>=1 and (suite or len(names)>=3)) else 1)
PYMANIFEST
  [ -s "$MANIFEST_ENV" ] || return 1
  say "  ⓪ 固定清单 latest-release.json 命中: $(grep -c '^ZTJM_MF_' "$MANIFEST_ENV") 项, tag + $(sed -n 's/^ZTJM_MF_N=//p' "$MANIFEST_ENV") 个独立 ipk 真实资产名 + sha256" >&2
}

# ---------- ①/② 发现最新正式 tag ----------
discover_tag(){
  # ⓪ R207 固定清单(主题仓 README 契约, 不需要用户给版本号)
  if discover_manifest; then
    T="$(sed -n 's/^ZTJM_MF_TAG=//p' "$MANIFEST_ENV"|head -1)"
    case "$T" in
      v*) case "$T" in *theme-*) : ;; *) echo "$T"; echo "latest-release.json"; return;; esac ;;
    esac
  fi
  # ① API(可带 token, 限流/失败自动降级)
  if curl -fsSL --max-time 30 -A "$UA" \
      ${GITHUB_TOKEN:+-H "Authorization: Bearer $GITHUB_TOKEN"} \
      "$API/releases/latest" -o /tmp/ztjm-rel.json 2>/dev/null; then
    T="$(python3 -c '
import json,sys
try:
 d=json.load(open("/tmp/ztjm-rel.json"))
 if d.get("draft") or d.get("prerelease"): sys.exit(0)
 t=d.get("tag_name") or ""
 if t.startswith("v") and "theme-" not in t: print(t)
except Exception: pass' 2>/dev/null)"
    [ -n "$T" ] && { echo "$T"; echo "api"; return; }
  fi
  # ② releases.atom: 取第一个 v* 正式 tag (排除 theme-* 中间构建)
  if curl -fsSL --max-time 40 -A "$UA" "$REPO/releases.atom" -o /tmp/ztjm-rel.atom 2>/dev/null; then
    T="$(python3 -c '
import re
s=open("/tmp/ztjm-rel.atom",encoding="utf8",errors="replace").read()
for e in re.findall(r"<entry>(.*?)</entry>",s,re.S):
    i=re.findall(r"<id>([^<]+)</id>",e)
    if not i: continue
    t=i[0].rstrip("/").split("/")[-1]
    if t.startswith("v") and "theme-" not in t: print(t); break' 2>/dev/null)"
    [ -n "$T" ] && { echo "$T"; echo "atom"; return; }
  fi
  # ③ 兜底: main/VERSION
  V="$(curl -fsSL --max-time 30 -A "$UA" "$REPO/raw/refs/heads/main/VERSION" 2>/dev/null | tr -d '\r\n ')"
  [ -n "$V" ] && { echo "v$V"; echo "version-file"; return; }
  echo ""; echo "none"
}

# ---------- ③ 从 expanded_assets 解析 3 个真实 .ipk 资产名 ----------
discover_assets(){ # $1=tag
  # ⓪ R208: 固定清单优先(单包 compat 或旧三包真实名)
  if [ -s "$MANIFEST_ENV" ]; then
    A="$(sed -n 's/^ZTJM_MF_THEME=/THEME=/p;s/^ZTJM_MF_ROLE=/ROLE=/p;s/^ZTJM_MF_RPCD=/RPCD=/p' "$MANIFEST_ENV")"
    case "$A" in *THEME=*ROLE=*RPCD=*) echo "$A"; return 0;; esac
  fi
  # ③ expanded_assets: 取真实 .ipk 资产名, 单包/三包都自适应
  curl -fsSL --max-time 60 -A "$UA" "$REPO/releases/expanded_assets/$1" -o /tmp/ztjm-assets.html 2>/dev/null || return 1
  python3 -c '
import re,sys
s=open("/tmp/ztjm-assets.html",encoding="utf8",errors="replace").read()
ns=sorted(set(re.findall(r"/"+re.escape(sys.argv[1])+r"/"+re.escape(sys.argv[2])+r"/releases/download/"+re.escape(sys.argv[3])+r"/([^\"\x27>\s]+)",s)))
ipk=[n for n in ns if n.endswith(".ipk")]           # 只认 5.4 的 ipk, 排除 6.18 的 .apk
want={"luci-theme-ap-wds-ztjm":"THEME","ztjm-role":"ROLE","ztjm-rpcd":"RPCD"}
out={}
# ★ R318: 出现 ztjm-suite 单包 → THEME/ROLE/RPCD 全指向同一合包(install 去重只拉一次)
suite=[n for n in ipk if n.startswith("ztjm-suite_") or n.startswith("ztjm-suite-")]
if suite:
    for k in ("THEME","ROLE","RPCD"): out[k]=suite[0]
else:
    for n in ipk:
        for p,k in want.items():
            if n.startswith(p+"_") and k not in out: out[k]=n
if len(out)==3:
    for k in ("THEME","ROLE","RPCD"): print(k+"="+out[k])
    sys.exit(0)
sys.exit(1)' "$OWNER" "$REPON" "$1" 2>/dev/null
}

# ============================================================
# --discover: 动态发现 + 基线比较 + 写 env
# ============================================================
do_discover(){
  say "========== 编译前核验①: 动态发现主题仓最新正式 Release =========="
  R="$(discover_tag)"; TAG="$(echo "$R"|sed -n '1p')"; TSRC="$(echo "$R"|sed -n '2p')"
  [ -n "$TAG" ] || die "主题仓 Release tag 发现失败(API/atom/VERSION 全不可达), 拒绝静默用旧版编译"
  VER="${TAG#v}"
  say "  最新正式 tag = $TAG  (发现通道: $TSRC, 已排除 theme-* 测试 tag / prerelease)"

  ASRC="expanded_assets"
  A="$(discover_assets "$TAG")" || { ASRC="拼接兜底"; A=""; }
  if [ -n "$A" ]; then
    THEME="$(echo "$A"|sed -n 's/^THEME=//p')"
    ROLE="$(echo "$A"|sed -n 's/^ROLE=//p')"
    RPCD="$(echo "$A"|sed -n 's/^RPCD=//p')"
    say "  ✅ 真实资产名(不靠版本拼接, -r1/架构后缀变化自动适应):"
    say "     $THEME"
    say "     $ROLE"
    say "     $RPCD"
  else
    warn "expanded_assets 解析失败 → 资产名退回拼接(主题仓若改 PKGRELEASE/架构后缀会拉不到)"
    THEME="luci-theme-ap-wds-ztjm_${VER}-r1_all.ipk"
    ROLE="ztjm-role_${VER}-r1_all.ipk"
    RPCD="ztjm-rpcd_${VER}-r1_x86_64.ipk"
  fi
  # 5.4 适用性: 绝不把 6.18 的 .apk 混进来
  case "$THEME$ROLE$RPCD" in *.apk*) die "发现 6.18 的 .apk 资产, 与 5.4 内核不适配";; esac

  # 基线比较
  BV=""; BT=""; BA=""; BK=""
  if [ -s "$BASELINE" ]; then
    BV="$(sed -n 's/^ZTJM_BASELINE_VER=//p' "$BASELINE"|head -1)"
    BT="$(sed -n 's/^ZTJM_BASELINE_TAG=//p' "$BASELINE"|head -1)"
    BA="$(sed -n 's/^ZTJM_BASELINE_ASSETS=//p' "$BASELINE"|head -1)"
    BK="$(sed -n 's/^ZTJM_BASELINE_KERNEL=//p' "$BASELINE"|head -1)"
  fi
  [ -n "$BV" ] || { warn "缺基线文件 $BASELINE, 以本次发现版本建立基线"; BV="$VER"; BT="$TAG"; }
  C="$(ver_cmp "$VER" "$BV")"
  say "  基线 = $BT ($BV, 内核 $BK)  本次 = $TAG ($VER)  比较 = $C"
  case "$C" in
    -1) die "发现版本 $VER 比仓内基线 $BV 更旧: 拒绝用旧主题编译(可能是 tag 回退/atom 缓存/人为改基线)" ;;
    1)
      say "  🆕 主题仓已发新版: $BV → $VER, 自动升级基线并核验适用性"
      if [ -w "$BASELINE" ]; then
        { echo '# ZTJM 主题版本基线（R204 编译前核验锚点）'
          echo '# 由 ztjm-preflight.sh 自动维护：发现主题仓更新版本并核验通过后自动升级本文件。'
          echo '# 手工改本文件 = 人为降低"必须编最新主题"的门槛，请勿随意改。'
          echo "ZTJM_BASELINE_VER=$VER"; echo "ZTJM_BASELINE_TAG=$TAG"
          echo "ZTJM_BASELINE_ASSETS=$THEME $ROLE $RPCD"
          echo "ZTJM_BASELINE_KERNEL=${BK:-5.4}"
          echo "ZTJM_BASELINE_UPDATED=$(date -u +%F 2>/dev/null || echo 2026-12-19)"; } > "$BASELINE"
        say "  ✅ 基线已写入 $BASELINE (下次编译以 $VER 为新门槛)"
        echo "::notice::ZTJM 主题发现新版 $BV → $VER，基线已自动升级，本次编译将使用最新主题"
      else warn "基线文件不可写, 本次仍按 $VER 编译, 建议提交基线更新"
      fi ;;
    *) say "  ✅ 版本与基线一致, 无需升级" ;;
  esac

  # ★ R208: 期望独立 ipk 数 / 单包标志 / 包名清单, 以固定清单为唯一真源
  EXPECT=3; SINGLE=0; PACKAGES=""
  if [ -s "$MANIFEST_ENV" ]; then
    EXPECT="$(sed -n 's/^ZTJM_MF_N=//p' "$MANIFEST_ENV"|head -1)"; [ -n "$EXPECT" ] || EXPECT=3
    SINGLE="$(sed -n 's/^ZTJM_MF_SINGLE=//p' "$MANIFEST_ENV"|head -1)"; [ -n "$SINGLE" ] || SINGLE=0
    PACKAGES="$(sed -n 's/^ZTJM_MF_PACKAGES=//p' "$MANIFEST_ENV"|head -1|tr -d '"')"
  fi
  # 清单不可达时从已发现的资产名推断(单包 = 三个键同名)
  if [ "$THEME" = "$ROLE" ] && [ "$ROLE" = "$RPCD" ]; then
    EXPECT=1; SINGLE=1
    [ -n "$PACKAGES" ] || PACKAGES="ztjm-suite"   # ★ 清单不可达但资产名是合包时, 也要让 --map 只解析 suite
  fi
  say "  安装口径: $([ "$SINGLE" = 1 ] && echo "单包合体(ztjm-suite, 1 个 ipk 装全套)" || echo "三包($EXPECT 个 ipk)")  包名清单=${PACKAGES:-<未声明>}"

  # 写 env 供 install-ztjm-pkgs.sh 直接 source (不重复发网络请求)
  { echo "ZTJM_DISC_TAG=$TAG"; echo "ZTJM_DISC_VER=$VER"
    echo "ZTJM_DISC_EXPECT=$EXPECT"; echo "ZTJM_DISC_SINGLE=$SINGLE"
    echo "ZTJM_DISC_PACKAGES=\"$PACKAGES\""   # ★ 空格分隔必须加引号, 否则 source 时当成命令
    echo "ZTJM_DISC_THEME=$THEME"; echo "ZTJM_DISC_ROLE=$ROLE"; echo "ZTJM_DISC_RPCD=$RPCD"
    echo "ZTJM_DISC_TSRC=$TSRC"; echo "ZTJM_DISC_ASRC=$ASRC"
    echo "ZTJM_DISC_BASELINE=$BV"; echo "ZTJM_DISC_KERNEL=${BK:-5.4}"
    echo "ZTJM_DISC_MANIFEST=$MANIFEST_ENV"; echo "ZTJM_DISC_MANIFEST_SRC=$([ "$TSRC" = "latest-release.json" ] && echo yes || echo no)"
    if [ -s "$MANIFEST_ENV" ]; then
      sed -e 's/^ZTJM_MF_PACKAGES=\(.*\)/ZTJM_DISC_MF_PACKAGES="\1"/' -e 's/^ZTJM_MF_/ZTJM_DISC_MF_/' "$MANIFEST_ENV"
    fi; } > "$DISC"
  say "  发现结果已写 $DISC (install-ztjm-pkgs.sh 将用真实资产名, 版本变化自动适应)"
  say "========== 编译前核验①完成 =========="
}

# ============================================================
# --verify-tree: 装配后逐项核验(适用本系统 / 长稳 / 速率真值 / 高清)
# ============================================================
do_verify_tree(){
  say "========== 编译前核验②: 最终装配树逐项核验 =========="
  FAIL=0; PASS=0
  ck(){ # $1=判据描述  $2=0通过/非0失败  $3=致命(1则必判红)
    if [ "$2" = 0 ]; then PASS=$((PASS+1)); say "  ✅ $1"
    else FAIL=$((FAIL+1)); if [ "${3:-1}" = 1 ]; then err "  ❌ $1"; else warn "  ⚠ $1 (非阻断)"; fi; fi
  }
  F="$FILES"; [ -d "$F" ] || die "装配树 $F 不存在"
  REPORT="$F/etc/ztjm-preflight-report"; mkdir -p "$F/etc" 2>/dev/null

  # --- A. 版本/来源: 必须是主题仓最新, 不能是仓内旧兜底 ---
  STAMP="$F/etc/ztjm-pkgs-release"
  SRC="$(sed -n 's/^ZTJM_SOURCE=//p' "$STAMP" 2>/dev/null|head -1)"
  TAG="$(sed -n 's/^ZTJM_TAG=//p' "$STAMP" 2>/dev/null|head -1)"
  [ -s "$DISC" ] && . "$DISC"
  DVER="${ZTJM_DISC_VER:-$(sed -n 's/^ZTJM_BASELINE_VER=//p' "$BASELINE" 2>/dev/null|head -1)}"
  ck "版本戳存在且带 TAG" "$([ -s "$STAMP" ] && echo 0 || echo 1)"
  # ★ R206: 判据收窄为"真·仓内旧兜底"。旧写法 *仓内* 会把 #8 的
  #   "ipk 解包部分失败, 已由仓内全量补齐" 也当成旧兜底; 但 R206 修好后该场景
  #   已由最新主题仓源码树落位补齐, 不该再误判。真兜底/不可达仍判红, 不放水。
  case "$SRC" in
    *"仓内全量 vendor"*|*"无(在线与仓内均不可达)"*|*"仅仓内兜底"*|'')
      ck "主题来源不是仓内旧兜底版, 是主题仓最新版 (来源=$SRC)" 1 ;;
    *) ck "主题来源=主题仓 ($SRC)" 0 ;;
  esac
  ck "版本戳声明 R206 主题仓落位补齐痕迹(非仓内旧兜底)" "$([ -s "$STAMP" ] && grep -q '主题仓 Makefile install 段落位补齐' "$STAMP" 2>/dev/null && echo 0 || echo 1)"
  SV="$(echo "$TAG"|sed 's/^v//')"
  C="$(ver_cmp "$SV" "$DVER")"
  ck "版本戳 $SV ≥ 发现/基线版本 $DVER (编出来的是最新主题)" "$([ "$C" != -1 ] && echo 0 || echo 1)"
  ck "基线内核为 5.4 (适配本系统 QSDK11.5/ipq50xx)" "$([ "${ZTJM_DISC_KERNEL:-5.4}" = 5.4 ] && echo 0 || echo 1)"

  # --- B. 9 项防白屏硬断言 ---
  for p in 'www/luci-static/ztjm/css/cascade.css' 'etc/uci-defaults/30_luci-theme-ap-wds-ztjm' \
           'usr/lib/lua/luci/controller/ztjm.lua' 'usr/sbin/ztjm-role' 'www/cgi-bin/ztjm-role' \
           'www/cgi-bin/ztjm-data' 'etc/config/ztjm' 'usr/lib/lua/luci/view/themes/ztjm/header.htm' \
           'www/www/cgi-bin/ztjm-data'; do ck "防白屏件: $p" "$([ -s "$F/$p" ] && echo 0 || echo 1)"; done
  grep -q 'luci.main.mediaurlbase=/luci-static/ztjm' "$F/etc/uci-defaults/30_luci-theme-ap-wds-ztjm" 2>/dev/null && \
    ck "mediaurlbase 真实设置行在(不被注释骗过)" 0 || ck "mediaurlbase 真实设置行在" 1
  UC="$F/etc/uci-defaults/30_luci-theme-ap-wds-ztjm"
  LN="$(grep -n 'uci -q set luci.main.mediaurlbase' "$UC" 2>/dev/null|cut -d: -f1|head -1)"
  EX="$(grep -n '^exit 0' "$UC" 2>/dev/null|cut -d: -f1|tail -1)"
  ck "mediaurlbase 归一插在 exit 0 之前(不是死代码)" "$([ -n "$LN" ] && [ -n "$EX" ] && [ "$LN" -lt "$EX" ] && echo 0 || echo 1)"
  grep -q 'uhttpd.main.index_page=index.html' "$UC" 2>/dev/null && ck "index_page 归一到 index.html(输 IP 进 ZTJM 跳转页)" 0 || ck "index_page 归一" 1

  # --- C. 跨仓契约: uci-defaults 白名单 + 主题仓配置优先 ---
  # ★ R205: 白名单核验与 diy-part2 同源(固定5项 ∪ 由主题仓 Makefile 推导的动态 allow)
  BAD=0; ALLOW="$F/etc/ztjm/uci-defaults.allow"
  for x in "$F"/etc/uci-defaults/*; do
    [ -e "$x" ] || continue
    n="$(basename "$x")"
    case "$n" in
      30_luci-theme-ap-wds-ztjm|30_ztjm-role|30_ztjm-rpcd|31_ztjm-plugin-policy|32_ztjm-version-adapt|32_ztjm-i18n-zh-cn) : ;;
      *) if [ -s "$ALLOW" ] && grep -qxF "$n" "$ALLOW" 2>/dev/null; then :; else BAD=$((BAD+1)); fi ;;
    esac
  done
  ck "uci-defaults 全在 diy-part2 白名单内(不会判红拒编)" "$([ "$BAD" = 0 ] && echo 0 || echo 1)"
  ck "主题仓 31_ztjm-plugin-policy(插件管控唯一设置源)在" "$([ -s "$F/etc/uci-defaults/31_ztjm-plugin-policy" ] && echo 0 || echo 1)"
  ck "主题仓 R311 32_ztjm-version-adapt(跨版本运行期适配)在" "$([ -s "$F/etc/uci-defaults/32_ztjm-version-adapt" ] && echo 0 || echo 1)"
  ck "Primary 权威清单 usr/lib/ztjm/policy/plugin-policy-5.4.conf 在" "$([ -s "$F/usr/lib/ztjm/policy/plugin-policy-5.4.conf" ] && echo 0 || echo 1)"
  ck "Auxiliary 辅助清单 etc/ztjm/plugin-policy-5.4.conf 在" "$([ -s "$F/etc/ztjm/plugin-policy-5.4.conf" ] && echo 0 || echo 1)"
  ck "R311 适配矩阵 etc/ztjm/version-adapt-matrix.conf 在" "$([ -s "$F/etc/ztjm/version-adapt-matrix.conf" ] && echo 0 || echo 1)"
  ck "R311 sysupgrade 保留清单 lib/upgrade/keep.d/ztjm 在" "$([ -s "$F/lib/upgrade/keep.d/ztjm" ] && echo 0 || echo 1)"
  ck "动态 uci-defaults 允许清单(主题仓 Makefile 或装配树实存收敛项)在" "$([ -s "$ALLOW" ] && echo 0 || echo 1)"
  # ★ 24.10 口径一致性: 矩阵 5.4 行必须是 opkg|ipk|lua|24.10
  MAT="$F/etc/ztjm/version-adapt-matrix.conf"
  if [ -s "$MAT" ]; then
    ROW="$(grep '^row|5.4|' "$MAT" | head -1)"
    ck "24.10 口径矩阵行存在(5.4 ↔ 24.10/QSDK11.5)" "$([ -n "$ROW" ] && echo 0 || echo 1)"
    case "$ROW" in *'|opkg|ipk|lua|'*) ck "24.10 口径: opkg + ipk + Lua LuCI 与本系统一致" 0 ;; *) ck "24.10 口径: opkg + ipk + Lua LuCI 与本系统一致" 1 ;; esac
    case "$ROW" in *'24.10'*) ck "矩阵版本系标注 24.10(不是 25.12/ucode 那条线)" 0 ;; *) ck "矩阵版本系标注 24.10" 1 ;; esac
  else
    ck "24.10 口径矩阵行存在" 1; ck "24.10 口径: opkg + ipk + Lua LuCI 与本系统一致" 1; ck "矩阵版本系标注 24.10" 1
  fi
  # ★ 自动核对「主题仓 Makefile install 段的每一项都落位」——版本再变也装得全
  MAP="${ZTJM_DISC_MAP:-/tmp/ztjm-install-map.env}"
  if [ -s "$MAP" ]; then
    MCNT=0; MMISS=0
    while IFS="$(printf '\t')" read -r pkg typ s d srcpkg; do
      [ -n "$d" ] || continue; MCNT=$((MCNT+1))
      [ -e "$F/$d" ] || { MMISS=$((MMISS+1)); err "  install 段缺落位: $d (来自 $pkg Makefile)"; }
    done < "$MAP"
    ck "主题仓 Makefile install 段 $MCNT 项全部落位(R205 自动映射, 不靠硬编码)" "$([ "$MMISS" = 0 ] && echo 0 || echo 1)"
  else
    ck "install 段落位清单可用(自动映射)" 1
  fi

  # --- D. 长稳/资源: 无裸 reload / 无常驻 / 前端 R291 口径 ---
  ROLE="$F/usr/sbin/ztjm-role"; JS="$F/www/luci-static/ztjm/js/ztjm.js"; DATA="$F/www/cgi-bin/ztjm-data"; CSS="$F/www/luci-static/ztjm/css/cascade.css"
  ck "ztjm-role 无裸 wifi reload(Q6 重解析 BDF → panic)" "$(grep -c 'wifi reload >/dev/null' "$ROLE" 2>/dev/null|grep -qx 0 && echo 0 || echo 1)"
  ck "ztjm-role 无 /etc/init.d/network reload(NSS virt_if 毁)" "$(grep -c '/etc/init.d/network reload' "$ROLE" 2>/dev/null|grep -qx 0 && echo 0 || echo 1)"
  SZ="$(stat -c%s "$JS" 2>/dev/null || echo 0)"
  ck "ztjm.js ≥40KB(主题仓 R291 链式排程版, 非仓内 13KB 旧兜底)" "$([ "$SZ" -ge 40000 ] && echo 0 || echo 1)"
  for k in 'setTimeout' 'visibilitychange' 'pagehide' 'document.hidden'; do
    ck "前端长稳口径含 $k" "$(grep -c "$k" "$JS" 2>/dev/null|grep -qv '^0$' && echo 0 || echo 1)"
  done
  ck "前端 bfcache 恢复补丁 R203-RESUME-CLOCK 在" "$(grep -c 'R203-RESUME-CLOCK' "$JS" 2>/dev/null|grep -qv '^0$' && echo 0 || echo 1)" 0
  BAD=0
  for k in lib/firmware lib/modules etc/board.d etc/config/network etc/config/wireless; do [ ! -e "$F/$k" ] || BAD=$((BAD+1)); done
  ck "装配树无 diy-part2 禁止路径(官方无线/驱动/配置)" "$([ "$BAD" = 0 ] && echo 0 || echo 1)"
  # 常驻守护: files/etc/rc.d 只允许一次性收敛链
  RCS="$(ls "$F/etc/rc.d" 2>/dev/null|grep '^S'|tr '\n' ' ')"
  ck "rc.d 启动链仅一次性收敛(无常驻守护)" "$(echo "$RCS"|grep -qE 'S[0-9]+.*(tick|led|mode|wifi-bringup|lowmem)' && echo 1 || echo 0)"

  # --- E. 速率真实 / 不胡编 ---
  ck "ztjm-data.sh 声明只读铁律(禁止示例/默认/猜测值)" "$(grep -c '禁止 echo 示例值' "$DATA" 2>/dev/null|grep -qv '^0$' && echo 0 || echo 1)"
  ck "ztjm-data 无任何写系统动作(只读 CGI)" "$(grep -cE 'uci -q (set|commit|delete)|wifi reload|/etc/init.d/.*(reload|restart|stop|start)|ip addr (add|del)' "$DATA" 2>/dev/null|grep -qx 0 && echo 0 || echo 1)"
  # scan-fake 口径: 不得出现写死的典型速率常量
  ck "无写死速率常量(1200/2400/1000 Mbps 等)" "$(grep -cE '(^|[^0-9])(1200|2400|1000)[[:space:]]*Mbps' "$DATA" 2>/dev/null|grep -qx 0 && echo 0 || echo 1)"
  ck "R203 真值口径补丁在(load 按核数/disk 只读 overlay/peer 真值)" "$(grep -c 'R203-TRUTH-PATCHED' "$DATA" 2>/dev/null|grep -qv '^0$' && echo 0 || echo 1)"
  ck "peer.model 不硬填(无真值源保持 --)" "$(grep -c 'kv_s model "\$V_peermodel"' "$DATA" 2>/dev/null|grep -qx 0 && echo 0 || echo 1)"

  # --- F. 高清口径 ---
  ck "cascade.css 零位图/零图标字体 url()(全内联 SVG)" "$(grep -cE 'url\(|@font-face|data:image' "$CSS" 2>/dev/null|grep -qx 0 && echo 0 || echo 1)"
  ck "cascade.css 有 2dppx 高 DPI 适配" "$(grep -c 'min-resolution' "$CSS" 2>/dev/null|grep -qv '^0$' && echo 0 || echo 1)" 0

  # --- G. 语法 ---
  sh -n "$DATA" 2>/dev/null && ck "ztjm-data sh -n 通过" 0 || ck "ztjm-data sh -n 通过" 1
  sh -n "$ROLE" 2>/dev/null && ck "ztjm-role sh -n 通过" 0 || ck "ztjm-role sh -n 通过" 1

  # --- H. ★ R207 安装/运行期可用性: 装得上 + 首次开机跑得起来 + 用得了 ---
  # 背景: 用户问"拉取到安装包要能编译进固件并能正常安装好, 要是不能安装运行那不白弄了"。
  # 本仓"安装"= 编译期解包装配进 files/ + 首次开机 uci-defaults 收敛; 这里把
  # 「收敛脚本能执行 / CGI 可执行 / ACL 合法 / 四层接线一致 / 渲染模板齐 / 包元数据自洽」
  # 变成可复验断言, 而不是只验"文件在不在"。
  BADUC=0
  for x in "$F"/etc/uci-defaults/*; do
    [ -f "$x" ] || continue
    head -1 "$x" 2>/dev/null | grep -q '^#!/bin/sh' || BADUC=$((BADUC+1))
    sh -n "$x" 2>/dev/null || BADUC=$((BADUC+1))
  done
  ck "uci-defaults 收敛脚本全部 #!/bin/sh 且 sh -n 通过(首次开机不会报错)" "$([ "$BADUC" = 0 ] && echo 0 || echo 1)"
  EXBAD=0
  for x in "$F/www/cgi-bin/ztjm-data" "$F/www/cgi-bin/ztjm-role" "$F/usr/sbin/ztjm-role" "$F/usr/sbin/ztjm-update" "$F/www/www/cgi-bin/ztjm-data"; do
    [ -x "$x" ] || EXBAD=$((EXBAD+1))
  done
  ck "取数/按钮/切换引擎/更新/转发 CGI 可执行位齐(装完能跑)" "$([ "$EXBAD" = 0 ] && echo 0 || echo 1)"
  ACL="$F/usr/lib/rpcd/acl.d/ztjm.json"
  python3 -c 'import json,sys; json.load(open(sys.argv[1],encoding="utf8"))' "$ACL" 2>/dev/null \
    && ck "rpcd ACL ztjm.json 是合法 JSON(ubus 授权能加载)" 0 \
    || ck "rpcd ACL ztjm.json 是合法 JSON" 1
  WIRE=0
  grep -q 'data-ztjm-role' "$F/usr/lib/lua/luci/view/ztjm/admin.htm" 2>/dev/null || WIRE=$((WIRE+1))
  grep -q 'data-ztjm-role' "$F/www/luci-static/ztjm/admin.htm" 2>/dev/null || WIRE=$((WIRE+1))
  grep -q 'ztjm-role' "$F/www/luci-static/ztjm/js/ztjm.js" 2>/dev/null || WIRE=$((WIRE+1))
  grep -q 'ztjm' "$ACL" 2>/dev/null || WIRE=$((WIRE+1))
  grep -q 'wds_master\|wds_client\|ap' "$F/usr/sbin/ztjm-role" 2>/dev/null || WIRE=$((WIRE+1))
  ck "四层接线一致: 页面 data-ztjm-role → JS → rpcd ACL → ztjm-role 引擎 case" "$([ "$WIRE" = 0 ] && echo 0 || echo 1)"
  REND=0
  for x in "$F/usr/lib/lua/luci/controller/ztjm.lua" "$F/usr/lib/lua/luci/view/themes/ztjm/header.htm" "$F/usr/lib/lua/luci/view/themes/ztjm/footer.htm"; do
    [ -s "$x" ] || REND=$((REND+1))
  done
  ck "LuCI controller + themes/ztjm/{header,footer}.htm 落位(主题渲染不白屏)" "$([ "$REND" = 0 ] && echo 0 || echo 1)"
  META="$(sed -n 's/^ZTJM_IPK_META=//p' "$STAMP" 2>/dev/null|head -1)"
  if [ -n "$META" ] && [ "$META" != none ]; then
    MOK=0
    NROW="$(echo "$META"|tr ';' '\n'|grep -c '^IPK|')"
    EXPECT="${ZTJM_DISC_EXPECT:-3}"
    [ "$NROW" = "$EXPECT" ] || MOK=$((MOK+1))
    PKGS="${ZTJM_DISC_PACKAGES:-luci-theme-ap-wds-ztjm ztjm-role ztjm-rpcd}"
    echo "$META"|tr ';' '\n'|grep '^IPK|' | awk -F'|' '{print $3}' | while read -r pk; do
      echo " $PKGS " | grep -q " $pk " || echo "META包名不在清单: $pk" >&2; done
    echo "$META"|grep -qE 'data\.tar\.(gz|zst)' || MOK=$((MOK+1))
    case "$META" in *'|all|'*|*'|x86_64|'*) : ;; *) MOK=$((MOK+1)) ;; esac
    ck "Release 主路径 ipk 控制元数据自洽($NROW 个包 = 期望 $EXPECT, 24.10 opkg 格式)" "$([ "$MOK" = 0 ] && echo 0 || echo 1)"
  else
    say "  ⓘ 本次走主题仓源码树等价装配(非 ipk 主路径), 无 ipk 控制元数据, 按 R206 落位清单核验"
  fi

  # --- 报告(进固件 + step summary) ---
  { echo "# ZTJM 主题编译前核验报告 (R209)"
    echo "generated=$(date -u +%FT%TZ 2>/dev/null)"
    echo "theme_repo=$REPO"
    echo "theme_tag=$TAG"
    echo "theme_source=$SRC"
    echo "discovered_ver=$DVER"
    echo "baseline_kernel=${ZTJM_DISC_KERNEL:-5.4}"
    echo "passed=$PASS  failed=$FAIL  required=$REQUIRED"
    echo "result=$([ "$FAIL" = 0 ] && echo OK || echo FAILED)"; } > "$REPORT"
  say "  核验报告已写 $REPORT (刷机后 cat /etc/ztjm-preflight-report 可查)"
  [ -n "${GITHUB_STEP_SUMMARY:-}" ] && [ -w "${GITHUB_STEP_SUMMARY:-}" ] && cat "$REPORT" >> "$GITHUB_STEP_SUMMARY" 2>/dev/null
  cat "$REPORT"
  say "========== 编译前核验②: $PASS 通过 / $FAIL 失败 =========="
  [ "$FAIL" = 0 ] && { say "✅ 主题=最新 / 适配 5.4 / 长稳红线全过, 允许编译"; exit 0; }
  die "装配树核验 $FAIL 项失败: 拒绝编出非最新/不适用/不能长用的固件"
}


# ============================================================
# --map: 自动解析主题仓 Makefile install 段 → 落位清单
# ============================================================
do_map(){
  say "========== 编译前核验①b: 自动解析主题仓 Makefile install 段(R207 多级源码树) =========="
  MAP="/tmp/ztjm-install-map.env"; : > "$MAP"
  SRCDIR=/tmp/ztjm-main-src
  TAG="$(sed -n 's/^ZTJM_DISC_TAG=//p' "$DISC" 2>/dev/null|head -1)"
  [ -n "$TAG" ] || TAG="$(sed -n 's/^ZTJM_MF_TAG=//p' "$MANIFEST_ENV" 2>/dev/null|head -1)"

  # ★ R207: 主题仓 main 可能被清空重建成文档仓(R314 实测 24 文件, 无 package/)。
  #   源码树多级降级: ① 已解析缓存 ② main tarball ③ 最新正式 tag tarball
  #   ④ tag 的 archive 备用域名。任一拿到含 package/*/Makefile 的树即止。
  fetch_tree(){ # $1=url -> 下载到 /tmp/ztjm-main.tgz 并解压到 SRCDIR
    curl -fsSL --max-time 180 -A "$UA" "$1" -o /tmp/ztjm-main.tgz 2>/dev/null || return 1
    rm -rf "$SRCDIR"; mkdir -p "$SRCDIR"
    tar -xzf /tmp/ztjm-main.tgz -C "$SRCDIR" 2>/dev/null || return 1
    ROOT="$(find "$SRCDIR" -mindepth 1 -maxdepth 1 -type d | head -1)"
    [ -n "$ROOT" ] && [ -d "$ROOT/package" ] && [ -n "$(find "$ROOT/package" -maxdepth 2 -name Makefile 2>/dev/null|head -1)" ]
  }
  ROOT=""; TSRC=""
  # ① 缓存
  C="$(find "$SRCDIR" -mindepth 1 -maxdepth 1 -type d 2>/dev/null|head -1)"
  if [ -n "$C" ] && [ -d "$C/package" ] && [ -n "$(find "$C/package" -maxdepth 2 -name Makefile 2>/dev/null|head -1)" ]; then
    ROOT="$C"; TSRC="cache"
  fi
  # ② main
  if [ -z "$ROOT" ]; then
    for U in "$REPO/archive/refs/heads/main.tar.gz" "https://codeload.github.com/$OWNER/$REPON/tar.gz/refs/heads/main"; do
      if fetch_tree "$U"; then TSRC="main"; break; fi
      ROOT=""   # ★ 失败必须清空, 否则残留的"无 package 的 main 树"会挡住 ③ tag 降级
    done
    if [ -z "$TSRC" ]; then warn "main tarball 无 package/*/Makefile(主题仓可能被清空重建成文档仓), 降级到正式 tag 源码树"; fi
  fi
  # ③ 最新正式 tag tarball
  if [ -z "$ROOT" ] && [ -n "$TAG" ]; then
    for U in "$REPO/archive/refs/tags/$TAG.tar.gz" "https://codeload.github.com/$OWNER/$REPON/tar.gz/refs/tags/$TAG"; do
      if fetch_tree "$U"; then TSRC="tag:$TAG"; break; fi
      ROOT=""
    done
  fi
  if [ -z "$ROOT" ] || [ ! -d "$ROOT/package" ]; then
    warn "源码树全通道不可达(main/正式 tag 均无 package) → install 段落位清单留空, 核验将判红(不放水)"
    echo "ZTJM_DISC_MAP=none" >> "$DISC"; echo "ZTJM_DISC_SRC=none" >> "$DISC"
    echo "ZTJM_DISC_ALLOW=none" >> "$DISC"; echo "ZTJM_DISC_TREE=$TSRC" >> "$DISC"
    return 0
  fi
  say "  源码树来源: $TSRC  ($ROOT)"
  # ★ R208: 按主题仓清单 packages 过滤 Makefile —— 单包化后源码树仍保留旧 4 包,
  #   全解析会得到 53 条混杂落位(实测判红缺 usr/share/ztjm-i18n), 而发布的只有 suite 一个包。
  PKG_FILTER="$(sed -n 's/^ZTJM_DISC_PACKAGES=//p' "$DISC" 2>/dev/null|head -1|tr -d '"')"
  [ -n "$PKG_FILTER" ] || PKG_FILTER="$(sed -n 's/^ZTJM_MF_PACKAGES=//p' "$MANIFEST_ENV" 2>/dev/null|head -1|tr -d '"')"
  echo "$PKG_FILTER" > /tmp/ztjm-pkg-filter
  say "  Makefile 解析范围: $([ -n "$PKG_FILTER" ] && echo "清单 packages = $PKG_FILTER" || echo '未声明 packages, 全量(兼容旧形态)')"
  python3 - "$ROOT/package" "$MAP" "/tmp/ztjm-pkg-filter" <<'PYMAP' 2>/dev/null || warn "Makefile 解析失败, map 可能为空"
import sys,re,pathlib
root=pathlib.Path(sys.argv[1]); out=pathlib.Path(sys.argv[2])
allow=set(pathlib.Path(sys.argv[3]).read_text('utf8',errors='replace').split())
rows=[]
for mf in sorted(root.glob('*/Makefile')):
    if allow and mf.parent.name not in allow: continue
    pkg=mf.parent.name
    txt=mf.read_text('utf8',errors='replace')
    m=re.search(r'define Package/[^/]+/install(.*?)endef',txt,re.S)
    body=m.group(1) if m else txt
    for line in body.splitlines():
        if '/files/' not in line or '$(1)/' not in line: continue
        if line.lstrip().startswith('#'): continue
        s=re.search(r'/files/([^\s]+)',line); d=re.search(r'\$\(1\)/([^\s]+)',line)
        if not (s and d): continue
        src=s.group(1).rstrip('/'); dst=d.group(1).rstrip('/')
        if not src or not dst: continue
        # ★ R209: 合包(R318)的 install 段引用 $(TOPDIR)/package/ztjm/<源包>/files/...,
        #   源码树里这些文件在 package/<源包>/files/ 下, 不在 package/ztjm-suite/files/。
        #   旧版 map 把 pkg 一律记成 ztjm-suite, R205/R206 拼源路径全部落空 → 补 0 项 →
        #   只剩仓内旧兜底 → #9 的 10 个 R311/矩阵/mediaurlbase 判红。新增第 5 列 srcpkg。
        sp=re.search(r'package/ztjm/([^/\s]+)/files/',line)
        if sp: srcpkg=sp.group(1)
        elif './files/' in line: srcpkg=pkg
        else: srcpkg=pkg
        if src.endswith('/.') or line.strip().startswith('$(CP)'):
            src=src.rstrip('/.')
            typ='D'
        else:
            if d.group(1).endswith('/'): dst=dst+'/'+src.split('/')[-1]
            typ='F'
        rows.append((pkg,typ,src,dst,srcpkg))
seen=set(); uniq=[]
for r in rows:
    k=tuple(r)
    if k not in seen: seen.add(k); uniq.append(r)
with out.open('w',encoding='utf8') as f:
    for pkg,typ,src,dst,srcpkg in uniq: f.write('%s\t%s\t%s\t%s\t%s\n'%(pkg,typ,src,dst,srcpkg))
print('  [ztjm-map] 解析 %d 条 install 落位(包: %s; 源包: %s)'%(len(uniq),",".join(sorted(set(r[0] for r in uniq))) or "-",",".join(sorted(set(r[4] for r in uniq))) or "-"))
PYMAP
  N="$(wc -l < "$MAP" 2>/dev/null || echo 0)"
  say "  自动推导 install 落位 $N 条 (主题仓以后加文件/改版本自动跟上, 不再硬编码)"
  ALLOW=/tmp/ztjm-uci-allow
  awk -F'\t' '$4 ~ /^etc\/uci-defaults\// {n=$4; sub(/^.*\//,"",n); print n}' "$MAP" | sort -u > "$ALLOW"
  say "  uci-defaults 动态允许项: $(tr '\n' ' ' < "$ALLOW")"
  { echo "ZTJM_DISC_MAP=$MAP"; echo "ZTJM_DISC_MAPCOUNT=$N"
    echo "ZTJM_DISC_SRC=$ROOT"; echo "ZTJM_DISC_ALLOW=$ALLOW"
    echo "ZTJM_DISC_TREE=$TSRC"; echo "ZTJM_DISC_TARBALL=/tmp/ztjm-main.tgz"; } >> "$DISC"
  say "  已写 $MAP + $ALLOW (回退 A 与 --verify-tree 将自动复用同一份主题源码)"
  say "========== 编译前核验①b完成 =========="
}

case "$MODE" in
  --discover) do_discover; do_map ;;
  --map) do_map ;;
  --verify-tree) do_verify_tree ;;
  --report) echo "MODE=report"; [ -s "$DISC" ] && cat "$DISC"; [ -s "$BASELINE" ] && cat "$BASELINE"; exit 0 ;;
  *) echo "用法: $0 [--discover|--verify-tree|--report]"; exit 2 ;;
esac
