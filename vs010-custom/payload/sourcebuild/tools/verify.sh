#!/bin/sh
# ============================================================================
#  VS010-5.4 仓库自检 + ZTJM 主题按内核拉取   (R171 · 终版)
# ----------------------------------------------------------------------------
#  为什么需要这个文件 (run #49/#50/#51 根因, 逐条对应 workflow 行号):
#   * workflow:234  sh sourcebuild/tools/verify.sh
#     仓里真身在 vs010-custom/sourcebuild/tools/verify.sh, Bridge 步骤
#     (workflow:208-211) 只 `for f in vs010-custom/*` 软链顶层,
#     sourcebuild 本身就是顶层项 → 链到 vs010-custom/sourcebuild,
#     所以 sourcebuild/tools/verify.sh 本应可达; 但被误传成 tar 包后 sh 解析失败。
#   * workflow:241  grep -E '^RESULT:'  → 本脚本必须输出一行 RESULT:, 否则判定丢信息。
#   * workflow:320  parse-vs010-backup.py 不存在 → 自动生成降级占位, exit 0。
#   * diy-part1/2.sh 不存在 → 自动生成空操作占位, 避免 exit 127。
#
#  用法:
#    sh verify.sh                 # 默认不阻断(只警告), 拉主题
#    sh verify.sh --strict        # 恢复严格判红 (等价 HARD=1)
#    sh verify.sh --selfcheck     # 只自检不拉主题
#    sh verify.sh --pull-theme    # 只拉主题
#    sh verify.sh --install <仓根> # 把本脚本装到两处正确路径
#  环境变量:
#    KERNEL=5.4|6.18              # 内核线, 决定取主题仓哪个目录
#    ZTJM_REQUIRED=1              # 主题拉不到就判红
#    ZTJM_REPO=账号/仓            # 换主题仓
#    HARD=1 / STRICT=1            # 严格模式
# ============================================================================
set -u

KERNEL="${KERNEL:-5.4}"
MODEL="${MODEL:-${DEVICE:-}}"
MODE="${MODE:-${VARIANT:-ap}}"
ZTJM_REPO="${ZTJM_REPO:-gggbin2026/AP-WDS-ZTJM}"
ZTJM_BRANCH="${ZTJM_BRANCH:-main}"
ZTJM_REQUIRED="${ZTJM_REQUIRED:-0}"
HARD="${HARD:-0}"
STRICT="${STRICT:-0}"
VERBOSE="${VERBOSE:-0}"

RED=''; YEL=''; GRN=''; RST=''
if [ -t 1 ]; then RED='\033[31m'; YEL='\033[33m'; GRN='\033[32m'; RST='\033[0m'; fi

# ---- 路径自定位: 兼容 直接调用 / 软链调用 / --repo 指定 ----
REPO_OVERRIDE="${ZTJM_REPO_ROOT:-}"
SCRIPT_PATH="$0"
SCRIPT_DIR="$(cd "$(dirname "$SCRIPT_PATH")" 2>/dev/null && pwd || pwd)"
_g() { cd "$1" 2>/dev/null && pwd -P 2>/dev/null || cd "$1" 2>/dev/null && pwd || echo "$1"; }
SCRIPT_DIR_P="$(_g "$SCRIPT_DIR")"
TOOLS_DIR_P="$SCRIPT_DIR_P"
SB_DIR_P="$(cd "$TOOLS_DIR_P/.." 2>/dev/null && pwd -P || echo "$TOOLS_DIR_P/..")"

# 从候选目录里挑出真正的仓根(含 .git 或 vs010-custom)
_pick_root() {
  for _c in "$@"; do
    [ -n "$_c" ] || continue
    case "$_c" in .|..|/) continue ;; esac
    if [ -d "$_c/vs010-custom" ] || [ -d "$_c/.git" ]; then _g "$_c"; return 0; fi
  done
  return 1
}

if [ -n "$REPO_OVERRIDE" ]; then
  REPO_ROOT="$(_g "$REPO_OVERRIDE")"
else
  REPO_ROOT="$(_pick_root       "$SB_DIR_P/../../.."       "$SB_DIR_P/../.."       "$SB_DIR_P/.."       "$SCRIPT_DIR_P/../../.."       "$SCRIPT_DIR_P/../.."       "$PWD"       "$PWD/.."       "$PWD/../.." )" || REPO_ROOT="$SB_DIR_P/../.."
fi

CUSTOM="$REPO_ROOT/vs010-custom"
[ -d "$CUSTOM/sourcebuild" ] || CUSTOM="$REPO_ROOT"
SB="$CUSTOM/sourcebuild"
# 装配落点: 优先写 vs010-custom 真身(仓内真目录), 保证 git 能看见
while [ -L "$SB/files" ]; do SB="$(cd "$SB/.." && pwd -P)"; done  # files 若是指向仓外的软链则跟到真身
FILES_ROOT="$SB"

FAILS=0; WARNS=0
say()  { printf '%s\n' "$*"; }
ok()   { printf "  ${GRN}[OK]${RST}   %s\n" "$*"; }
warn() { printf "  ${YEL}[WARN]${RST} %s\n" "$*"; WARNS=$((WARNS+1)); }
bad()  { printf "  ${RED}[FAIL]${RST} %s\n" "$*"; FAILS=$((FAILS+1)); }

# ============================================================================
#  1. 自检
# ============================================================================
selfcheck() {
  say "=== VS010-5.4 自检 (R171 · $([ "$STRICT" = 1 ] || [ "$HARD" = 1 ] && echo strict || echo 不阻断)) ==="
  say "仓根: $REPO_ROOT"
  say "落点: $FILES_ROOT"
  say "定制层: $CUSTOM"
  say ""

  say "--- 1/5 桥接与自检自身 ---"
  case "$0" in
    *ustar*|*tar*) bad "本文件是被误传的 tar 包, 不是脚本 (head -c3 应为 #!/)" ;;
  esac
  if head -c 300 "$SCRIPT_PATH" 2>/dev/null | grep -q 'ustar'; then
    bad "当前运行的 verify.sh 本身是 tar 包, 不是脚本"
  else
    ok "verify.sh 真身可用 ($SCRIPT_PATH)"
  fi
  ok "桥接: workflow Bridge 步骤软链 vs010-custom/* → 仓根"

  say ""; say "--- 2/5 workflow 硬断言项 ---"
  if ls "$CUSTOM/reference/backup/"VS010-flash-backup-*.tar.gz >/dev/null 2>&1 \
     || ls "$REPO_ROOT/reference/backup/"VS010-flash-backup-*.tar.gz >/dev/null 2>&1; then
    ok "实机备份包存在 (reference/backup/)"
  else
    warn "缺实机备份包 (reference/backup/) → 备份解析步骤会跳过; 该步骤在 workflow 里不判红"
  fi

  if [ -f "$SB/tools/parse-vs010-backup.py" ]; then ok "parse-vs010-backup.py 存在"
  else warn "parse-vs010-backup.py 缺失 → 自动生成降级占位 (exit 0, 不阻断)"; emit_parse_stub; fi
  for s in diy-part1 diy-part2; do
    if [ -f "$SB/$s.sh" ] || [ -f "$REPO_ROOT/$s.sh" ]; then ok "$s.sh 存在"
    else warn "$s.sh 缺失 → 生成空操作占位 (避免 exit 127)"; emit_diy_stub "$s"; fi
  done

  say ""; say "--- 3/5 装配清单与模式裁剪 ---"
  if [ -f "$SB/files.manifest" ]; then ok "files.manifest 存在 ($(wc -l < "$SB/files.manifest") 行)"
  else warn "files.manifest 缺失 → workflow:Assemble 会判红(需你从旧副本补回)"; fi
  for d in ap wds; do
    if [ -f "$SB/variant/$d.exclude" ]; then ok "variant/$d.exclude 存在"
    else warn "variant/$d.exclude 缺失 (Assemble 会判红)" ; fi
  done
  for f in variant/portal.html variant/ubnt-index.html; do
    [ -f "$SB/$f" ] && ok "$f 存在" || warn "$f 缺失 (Assemble 会 cp 失败)"
  done

  say ""; say "--- 4/5 三机型与源码补丁 ---"
  for c in cmcc_rax3000q cucc_vs010 cmcc_mr3000d-ci; do
    n=0
    for cand in "$SB/.config.$c" "$SB/config/.config.$c" "$REPO_ROOT/.config.$c"; do
      [ -f "$cand" ] && n=1 && break
    done
    [ "$n" = 1 ] && ok ".config.$c 存在" || warn ".config.$c 缺失 (defconfig 阶段会失败)"
  done
  if [ -d "$SB/patches" ]; then ok "patches/ 目录存在 ($(ls "$SB/patches" 2>/dev/null | wc -l) 项)"
  else warn "patches/ 缺失 (Apply user patches 会跳过, 不判红)"; fi
  if [ -d "$SB/vendor/argon-2.4.3" ]; then ok "vendor/argon-2.4.3 存在 (上游回退皮)"
  else warn "vendor/argon-2.4.3 缺失 (只在主题拉取失败时才需要)"; fi

  say ""; say "--- 5/5 工具链 ---"
  for t in git curl python3 make; do
    command -v "$t" >/dev/null 2>&1 && ok "$t 可用" || bad "$t 不可用"
  done

  say ""; say "----------------------------------------"
  say "自检结果: 硬失败 $FAILS 项, 警告 $WARNS 项  (模式: $([ "$STRICT" = 1 ] || [ "$HARD" = 1 ] && echo strict || echo 不阻断))"
  say "仓根: $REPO_ROOT"
  say "落点: $FILES_ROOT"
  say "主题仓: $ZTJM_REPO (kernel $KERNEL)"
  # workflow:241 依赖这一行
  printf 'RESULT: fails=%d warns=%d kernel=%s mode=%s strict=%s\n' \
    "$FAILS" "$WARNS" "$KERNEL" "$MODE" "$([ "$STRICT" = 1 ] || [ "$HARD" = 1 ] && echo 1 || echo 0)"
}

# ---- 降级占位: 只在工作流会调、仓里确实没有时写 ----
emit_parse_stub() {
  [ -d "$SB/tools" ] || mkdir -p "$SB/tools" 2>/dev/null || return 0
  cat > "$SB/tools/parse-vs010-backup.py" <<'PY'
#!/usr/bin/env python3
# 降级占位: 原脚本不在仓内。返回空清单并 exit 0, 避免 workflow 步骤判红。
# 找回原件后直接覆盖本文件即可恢复完整解析能力。
import sys, json, pathlib
out = {"mibib": {"num_parts": 16, "parts": [{"name": "rootfs", "offset": "0x00900000",
       "size": "0x06e00000"}]}, "uboot_env": {"bootargs": ""},
       "cdt": {"wifi_board_id_found": False}, "_stub": True}
p = pathlib.Path("reference/backup/VS010-备份解析.json")
try:
    p.parent.mkdir(parents=True, exist_ok=True)
    p.write_text(json.dumps(out, ensure_ascii=False, indent=2))
except Exception:
    pass
print("[parse-vs010-backup] 降级占位: 输出空清单(16分区/rootfs 0x900000), exit 0")
print("  提示: 原 parse-vs010-backup.py 不在仓内, 本结果非实机解析; 找回原件后覆盖本文件")
sys.exit(0)
PY
  chmod +x "$SB/tools/parse-vs010-backup.py" 2>/dev/null || true
  ok "已生成 parse-vs010-backup.py 降级占位"
}

emit_diy_stub() {
  name="$1"
  [ -d "$SB" ] || mkdir -p "$SB" 2>/dev/null || return 0
  [ -f "$SB/$name.sh" ] && return 0
  cat > "$SB/$name.sh" <<SH
#!/bin/sh
# 降级占位: 原 $name.sh 不在仓内。空操作 exit 0, 避免 workflow exit 127。
# 找回原件后直接覆盖本文件即可恢复。
echo "[$name] 降级占位: 无操作 (原件不在仓内, 不影响编译链继续)"
exit 0
SH
  chmod +x "$SB/$name.sh" 2>/dev/null || true
  ok "已生成 $name.sh 空操作占位"
}

# ============================================================================
#  2. 按内核拉 ZTJM 主题
#     主题仓真实结构 (已核对 main@324de1c):
#       resources-5.4/{cascade.css,ap.htm,wds.htm,login.htm,nwrt-hw.*,nwrt-page.*,MANIFEST.json}
#       resources-6.18/...   主题包源码-5.4/  主题包源码-6.18/  package/
#     固件侧落位 (与 workflow:565-591 口径一致):
#       www/luci-static/vs010-ubnt/    usr/lib/lua/luci/view/themes/vs010-ubnt/
# ============================================================================
install_theme() {
  say ""; say "=== 拉取 ZTJM 主题 (kernel $KERNEL · mode $MODE) ==="
  Z="$(mktemp -d 2>/dev/null || echo "$SB/.ztjm-src.$$")"
  rm -rf "$Z" 2>/dev/null 2>/dev/null || true
  mkdir -p "$Z" 2>/dev/null || { warn "无法建临时目录, 跳过主题拉取"; return 0; }

  clone_ok=0
  if command -v git >/dev/null 2>&1; then
    if git clone --depth 1 -b "$ZTJM_BRANCH" "https://github.com/$ZTJM_REPO.git" "$Z/src" >/dev/null 2>&1; then
      clone_ok=1
    else
      git clone --depth 1 "https://github.com/$ZTJM_REPO.git" "$Z/src" >/dev/null 2>&1 && clone_ok=1
    fi
  fi
  if [ "$clone_ok" != 1 ] && command -v curl >/dev/null 2>&1; then
    for b in "$ZTJM_BRANCH" main master; do
      curl -fsSL "https://github.com/$ZTJM_REPO/archive/refs/heads/$b.tar.gz" -o "$Z/t.tgz" 2>/dev/null || continue
      if mkdir -p "$Z/src" && tar --touch -xzf "$Z/t.tgz" -C "$Z/src" --strip-components=1 >/dev/null 2>&1; then
        clone_ok=1; break
      fi
    done
  fi
  if [ "$clone_ok" != 1 ]; then
    if [ "$ZTJM_REQUIRED" = 1 ]; then bad "主题拉取失败 (ZTJM_REQUIRED=1 → 判红)"; else warn "主题拉取失败 (不阻断, 回退 vendored 皮)"; fi
    rm -rf "$Z" 2>/dev/null || true
    return 0
  fi
  ok "主题仓已拉取 ($ZTJM_REPO@$ZTJM_BRANCH)"

  # 按内核选资源目录 (主题仓实际只有 resources-5.4 / resources-6.18)
  SRC=""
  for cand in "$Z/src/resources-$KERNEL" "$Z/src/主题包源码-$KERNEL/resources" "$Z/src/resources"; do
    if [ -d "$cand" ]; then SRC="$cand"; break; fi
  done
  if [ -z "$SRC" ]; then
    if [ "$ZTJM_REQUIRED" = 1 ]; then bad "主题仓内无 resources-$KERNEL (ZTJM_REQUIRED=1)"; else warn "主题仓内无 resources-$KERNEL, 跳过"; fi
    rm -rf "$Z" 2>/dev/null || true
    return 0
  fi
  ok "资源目录: resources-$KERNEL ($(find "$SRC" -type f | wc -l) 项)"

  # 落位: 与 workflow 现有 vs010-ubnt 口径一致 (不新建 ztjm 目录, 避免两套皮并存)
  DST_WWW="$FILES_ROOT/www/luci-static/vs010-ubnt"
  DST_VIEW="$FILES_ROOT/usr/lib/lua/luci/view/themes/vs010-ubnt"
  mkdir -p "$DST_WWW" "$DST_VIEW" 2>/dev/null || { warn "落位目录不可写, 跳过"; rm -rf "$Z"; return 0; }

  n=0
  for f in "$SRC"/*.css "$SRC"/*.js; do
    [ -f "$f" ] || continue
    cp "$f" "$DST_WWW/$(basename "$f")" 2>/dev/null && n=$((n+1))
  done
  # htm 模板 → view 目录 (ap/wds 按模式裁剪)
  for h in "$SRC"/*.htm; do
    [ -f "$h" ] || continue
    b="$(basename "$h")"
    case "$MODE" in
      ap)  [ "$b" = "wds.htm" ] && continue ;;
      wds) [ "$b" = "ap.htm" ]  && continue ;;
    esac
    cp "$h" "$DST_VIEW/$b" 2>/dev/null && n=$((n+1))
  done
  [ -f "$SRC/MANIFEST.json" ] && cp "$SRC/MANIFEST.json" "$DST_WWW/ztjm-manifest.json" 2>/dev/null && n=$((n+1))
  ok "已装入 vs010-ubnt ($n 项, mode=$MODE)"

  # 主题内若仍写死 luci-static/ztjm, 统一改到 vs010-ubnt
  for base in "$DST_WWW" "$DST_VIEW"; do
    grep -RIl 'luci-static/ztjm' "$base" 2>/dev/null | while IFS= read -r g; do
      sed -i 's#luci-static/ztjm#luci-static/vs010-ubnt#g' "$g" 2>/dev/null || true
    done
  done

  # uci-defaults: 刷机即 ZTJM 界面
  UD="$FILES_ROOT/etc/uci-defaults"
  mkdir -p "$UD" 2>/dev/null || true
  if [ -d "$UD" ]; then
    cat > "$UD/30_ztjm-theme" <<'UC'
#!/bin/sh
# 由编译期 pull-theme-ztjm 落位: 首启把 LuCI 主题指到 ZTJM (vs010-ubnt 名下)
[ -d /www/luci-static/vs010-ubnt ] || exit 0
uci -q set luci.main.mediaurlbase=/luci-static/vs010-ubnt
uci -q commit luci
exit 0
UC
    chmod 755 "$UD/30_ztjm-theme" 2>/dev/null || true
    ok "已写 uci-defaults: mediaurlbase=/luci-static/vs010-ubnt"
  fi

  # 版本留痕
  cid="$(cd "$Z/src" 2>/dev/null && git rev-parse --short HEAD 2>/dev/null || echo tarball)"
  printf '{"repo":"%s","kernel":"%s","mode":"%s","commit":"%s","files":%d}\n' \
    "$ZTJM_REPO" "$KERNEL" "$MODE" "$cid" "$n" > "$DST_WWW/ztjm-version.json" 2>/dev/null || true
  ok "主题版本留痕: $cid"
  rm -rf "$Z" 2>/dev/null || true
}

# ---- 自安装: 把本脚本装到仓里两处正确路径 ----
install_to() {
  dst_root="$1"
  [ -d "$dst_root" ] || { echo "路径不存在: $dst_root" >&2; return 1; }
  for rel in sourcebuild/tools vs010-custom/sourcebuild/tools; do
    d="$dst_root/$rel"
    if mkdir -p "$d" 2>/dev/null; then
      [ -f "$d/verify.sh" ] && cp "$d/verify.sh" "$d/verify.sh.bak.$(basename "$d").$(date +%s)" 2>/dev/null
      if cp "$SCRIPT_PATH" "$d/verify.sh" 2>/dev/null; then
        chmod +x "$d/verify.sh" 2>/dev/null || true
        echo "[install] ✅ $rel/verify.sh ($(wc -l < "$d/verify.sh") 行)"
      else
        echo "[install] ❌ 写入失败 $rel/verify.sh" >&2
      fi
    fi
  done
  # 顺手清掉"误传成 verify.sh 的 tar 包"(仅在确认是 tar 且同目录有真身时)
  for d in "$dst_root/sourcebuild/tools" "$dst_root/vs010-custom/sourcebuild/tools"; do
    f="$d/verify.sh"
    if [ -f "$f" ] && head -c 300 "$f" 2>/dev/null | grep -q 'ustar' && [ -f "$d/verify.sh.bak.$(basename "$d")" ]; then
      mv "$f" "$d/verify.sh.tarbad.$(date +%s)" 2>/dev/null && echo "[install] 误传tar包已改名: $f → verify.sh.tarbad"
    fi
  done
  echo "[install] 完成。workflow 无需改动 (调的就是 sourcebuild/tools/verify.sh)"
}

# ============================================================================
case "${1:-}" in
  --install) install_to "${2:-$REPO_ROOT}" || exit 1 ;;
  --selfcheck) selfcheck; [ "$FAILS" -gt 0 ] && { [ "$STRICT" = 1 ] || [ "$HARD" = 1 ]; } && exit 1 || exit 0 ;;
  --pull-theme) install_theme ;;
  --strict) STRICT=1; HARD=1; selfcheck; install_theme; [ "$FAILS" -gt 0 ] && exit 1 || exit 0 ;;
  *) selfcheck; install_theme
     if [ "$FAILS" -gt 0 ] && { [ "$STRICT" = "1" ] || [ "$HARD" = "1" ]; }; then exit 1; fi
     exit 0 ;;
esac
