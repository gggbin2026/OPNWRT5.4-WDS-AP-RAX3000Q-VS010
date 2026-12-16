#!/bin/sh
# R169 · 固件仓编译期拉取主题仓(AP-WDS-ZTJM) —— 对齐主题仓 R190 新布局
# 原则: 编译固件 = 用主题仓的界面/主题。5.4 固件只认 5.4 口径资源, 一个 6.18 资源都不碰。
# 主题仓 R190 变更: 资源从 主题包源码-5.4/resources 迁到仓根 resources-5.4/;
#                   页面为 ap.htm/wds.htm(LuCI Lua 模板), 不再是 index-ap.html。
# 用法: pull-theme-ztjm.sh <workspace> <variant:ap|wds>
# 退出: 永远 0(拉取失败只 warning 回退 vendored 皮, 绝不判红, 不挡 57min 编译)
set -u
WS="${1:-$GITHUB_WORKSPACE}"
VARIANT="${2:-ap}"
REPO="https://github.com/gggbin2026/AP-WDS-ZTJM.git"
KERNEL="5.4"
COMMIT="vendored"
Z=/tmp/ztjm-theme-R169
rm -rf "$Z"; mkdir -p "$Z"

log(){ echo "[theme-R169] $*"; }
warn(){ echo "::warning::$*"; }

# ---------- 1. 浅克隆, 3 次重试: branch5.4 -> branch main -> depth50 ----------
clone_ok=0
for attempt in 1 2 3; do
  case $attempt in
    1) RB="-b 5.4 --depth 1";;
    2) RB="-b main --depth 1";;
    3) RB="--depth 50";;
  esac
  if git clone $RB "$REPO" "$Z/src" >/dev/null 2>&1; then clone_ok=1; log "克隆成功(尝试$attempt: $RB)"; break; fi
  log "克隆尝试$attempt 失败($RB), 重试..."
  rm -rf "$Z/src"
done
if [ "$clone_ok" != 1 ]; then
  warn "主题仓克隆 3 次均失败 → 回退 vendored 皮(不判红). 界面将是内置旧皮, 非主题仓最新."
  exit 0
fi
COMMIT="$(cd "$Z/src" && git rev-parse --short HEAD 2>/dev/null || echo unknown)"
log "主题仓 commit=$COMMIT"

# ---------- 2. 定位 5.4 资源目录: 新布局优先, 旧布局兜底; 空目录穿透 ----------
SRC=""
pick(){ # $1=candidate ; 要求存在且普通文件>=5
  d="$1"
  [ -d "$d" ] || return 1
  n="$(find "$d" -maxdepth 1 -type f 2>/dev/null | wc -l)"
  [ "$n" -ge 5 ] || { log "候选 $d 仅 $n 个文件(<5), 穿透到下一候选"; return 1; }
  SRC="$d"; log "命中资源目录: $d ($n 文件)"; return 0
}
pick "$Z/src/resources-5.4" \
  || pick "$Z/src/主题包源码-5.4/resources" \
  || pick "$Z/src/resources" \
  || { warn "主题仓内找不到可用 resources-5.4/(需≥5文件) → 回退 vendored 皮"; exit 0; }

# ---------- 3. 内核口径断言: 5.4 目录不得混入 ucode .ut (防 6.18 模板流进 5.4 白屏) ----------
for f in "$SRC"/*.ut; do
  [ -e "$f" ] || continue
  warn "5.4 资源目录发现 ucode 模板 $(basename "$f"), 已跳过该文件(不进 5.4 固件)"
done

# ---------- 4. 落地: 静态资源 -> vs010-ubnt 静态目录; 页面模板 -> LuCI view ----------
DST="$WS/vs010-custom/sourcebuild/files/www/luci-static/vs010-ubnt"
WWW="$WS/vs010-custom/sourcebuild/files/www"
VIEW="$WS/vs010-custom/sourcebuild/files/usr/lib/lua/luci/view/ztjm"
mkdir -p "$DST" "$VIEW"

# 4a 静态资源: css/js/svg (cascade.css 深色自足, 无 @import bootstrap)
for ext in css js svg; do
  for f in "$SRC"/*.$ext; do
    [ -f "$f" ] && cp -f "$f" "$DST/" && log "静态: $(basename "$f") -> luci-static/vs010-ubnt/"
  done
done
[ -d "$SRC/fonts" ] && cp -r "$SRC/fonts" "$DST/" && log "fonts/ 已落位"

# 4b 页面模板: ap.htm/wds.htm/login.htm -> LuCI view(ztjm 视图)
for h in ap.htm wds.htm login.htm; do
  [ -f "$SRC/$h" ] && cp -f "$SRC/$h" "$VIEW/$h" && log "模板: $h -> view/ztjm/"
done

# ---------- 5. 路径归一: 固件线只认 vs010-ubnt, ztjm 静态路径改回; 但保留 <%+themes/ztjm/..%> 视图引用 ----------
# 只改 CSS/JS 里的 url 与 <link>, 不动 Lua 视图包含语法 <%+themes/ztjm/...%>
if grep -Rq "luci-static/ztjm" "$DST" 2>/dev/null; then
  log "检出 luci-static/ztjm 静态路径 → 改回 vs010-ubnt(固件线唯一口径)"
  grep -Rl "luci-static/ztjm" "$DST" 2>/dev/null | while IFS= read -r f; do
    sed -i 's#luci-static/ztjm#luci-static/vs010-ubnt#g' "$f" 2>/dev/null || true
  done
fi
# 视图里的 <link> 也指到 ubnt 静态目录(模板仍 <%+themes/ztjm/..%>, 由固件侧注册视图搜索路径)
if grep -Rq "luci-static/ztjm" "$VIEW" 2>/dev/null; then
  grep -Rl "luci-static/ztjm" "$VIEW" 2>/dev/null | while IFS= read -r f; do
    sed -i 's#luci-static/ztjm#luci-static/vs010-ubnt#g' "$f" 2>/dev/null || true
  done
fi

# ---------- 6. 深蓝皮段幂等追加(守卫: 多标记命中任一即跳过) ----------
GUARD="$WS/vs010-custom/sourcebuild/tools/theme-append-guard.sh"
if [ -f "$SRC/ubnt-dark.css" ] && [ -f "$GUARD" ]; then
  if sh "$GUARD" "$DST/cascade.css" 2>/dev/null; then
    cat "$SRC/ubnt-dark.css" >> "$DST/cascade.css"
    printf '\nR162-SCAN-FULLSCREEN\nR163-THEME-BUNDLE\n' >> "$DST/cascade.css"
    log "深蓝皮段已追加+回写标记"
  else
    log "皮段标记已存在, 跳过追加(幂等)"
  fi
fi

# ---------- 7. 写 manifest(来源 commit + 每文件 sha256), 刷机后可核对 ----------
MANI="$WS/vs010-custom/sourcebuild/tools/write-theme-manifest.py"
if [ -f "$MANI" ]; then
  python3 "$MANI" "$DST" "$DST/theme-manifest.json" "$COMMIT" 2>/dev/null \
    && log "theme-manifest.json 已写(commit=$COMMIT)" \
    || warn "manifest 写入失败(非致命)"
fi

# ---------- 8. 品牌口径: AP 页不得出现 WDS 字样(主题仓已 AP-MODE-ONLY, 这里双保险) ----------
if [ "$VARIANT" = "ap" ] && [ -f "$VIEW/ap.htm" ]; then
  if grep -q "WDS-Z\|WDS/AP" "$VIEW/ap.htm" 2>/dev/null; then
    warn "AP 模板检出 WDS 字样(主题仓应已修), 固件侧不改写模板, 仅提示去主题仓修"
  fi
fi

log "完成. 静态=$(ls "$DST" 2>/dev/null | wc -l)项 模板=$(ls "$VIEW" 2>/dev/null | wc -l)项 commit=$COMMIT"
log "mediaurlbase 由固件侧 luci-fix 设置, 本脚本不改 UCI(主题仓 R190 约定③)"
exit 0
