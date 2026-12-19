#!/bin/sh
# ============================================================
# 清理仓库多余日志-一键.sh  ——  R204
# 自动清理 VS010-5.4 仓库根目录堆积的历史核验报告 / 清单占位 / 临时日志,
# 保留权威日志与最新报告, 并同步修正 CHECKSUMS.sha256。
#
# 用法:
#   sh 清理仓库多余日志-一键.sh                  # 预演(dry-run), 只列不删, 默认
#   sh 清理仓库多余日志-一键.sh --apply          # 真删(按预演清单)
#   sh 清理仓库多余日志-一键.sh --apply --keep 3 # 同类历史报告保留最近 3 份(默认 2)
#   sh 清理仓库多余日志-一键.sh --apply --fix-checksums  # 删完自动重算 CHECKSUMS
#   sh 清理仓库多余日志-一键.sh --repo /path/to/repo --apply
#
# 安全设计:
#   ① 默认 dry-run, 不加 --apply 绝不删任何文件;
#   ② 只动仓库**根目录**的文件, nwrt/ .github/ resources/ 等子目录一个不碰;
#   ③ 权威白名单硬编码(修复日志/README/0-先看我/CHECKSUMS/基准清单/最新报告/脚本/yml),
#      白名单内的文件即使长得像历史报告也不删;
#   ④ 同类历史报告按 R 编号倒序保留最近 --keep 份(默认 2), 不会把排障依据全清空;
#   ⑤ 删完可选自动把 CHECKSUMS.sha256 里已删条目剔掉并重算现存项, 保证 sha256sum -c 0 失败;
#   ⑥ 全程打印完整待删清单与统计, 可先预演核对再 --apply。
# ============================================================
set -u
ROOT="${REPO_ARG:-$(pwd)}"
APPLY=0; KEEP=2; FIXCK=0
while [ $# -gt 0 ]; do
  case "$1" in
    --apply) APPLY=1 ;;
    --keep) shift; KEEP="${1:-2}" ;;
    --fix-checksums) FIXCK=1 ;;
    --repo) shift; ROOT="${1:-$(pwd)}" ;;
    -h|--help) sed -n '2,26p' "$0"; exit 0 ;;
    *) echo "未知参数: $1"; exit 2 ;;
  esac; shift
done
case "$KEEP" in ''|*[!0-9]*) KEEP=2 ;; esac
[ -f "$ROOT/CHECKSUMS.sha256" ] || { echo "❌ $ROOT 不像是本仓(缺 CHECKSUMS.sha256), 拒绝执行"; exit 1; }
say(){ echo "[清理] $*"; }

# ---------- 权威白名单(绝不删) ----------
is_protected(){
  case "$1" in
    修复日志.md|README.md|0-先看我-怎么上传.txt|CHECKSUMS.sha256|\
    VS010-54-需求配置界面基准清单.md|更新日志.sh|vs010-build.yml|\
    逐行排查报告-R203.md|逐行排查报告-R204.md|逐行排查报告-R205.md|逐行排查报告-R206.md|逐行排查报告-R207.md|逐行排查报告-R208.md|逐行排查报告-R209.md|优化减量与中文显示-R210.md|清理重复镜像-一键.sh|编译修复速查日志-R204.md|\
    配置清单核验-R200.md|逐行排查报告-R202.md|清理仓库多余日志-一键.sh|\
      固定资产清单.md|固定资产核对-一键.sh|清单-R198.md|核验报告-R198.md|\
      R211-编译前一键自检.sh|优化后验收终检-R211.md) return 0 ;;
    *) return 1 ;;
  esac
}

# ---------- 分类 ----------
# A 类: 历史核验/清单报告(按 R 号保留最近 N 份)
# B 类: 明确的临时/日志残留(全删)
TMP="$ROOT/.cleanup-list.$$"; trap 'rm -f "$TMP"' EXIT
: > "$TMP"
for f in "$ROOT"/*; do
  [ -f "$f" ] || continue          # 只删根目录的文件, 不动任何子目录
  b="$(basename "$f")"
  is_protected "$b" && continue
  case "$b" in
    核验报告-R*.md|核验日志-R*.md|清单-R*.md|逐行排查报告-R*.md|配置清单核验-R*.md|*核验报告*.md|*修复建议-R*.md)
      printf 'A\t%s\t%s\n' "$b" "$(stat -c%s "$f" 2>/dev/null || echo 0)" >> "$TMP" ;;
    缺失文件清单-*.md|*.log|*~|*.tmp|*.r20*tmp|*.bak|*.orig|*.rej)
      printf 'B\t%s\t%s\n' "$b" "$(stat -c%s "$f" 2>/dev/null || echo 0)" >> "$TMP" ;;
  esac
done

# A 类按 R 编号倒序, 前 KEEP 份保留
A_TOTAL="$(grep -c '^A' "$TMP" 2>/dev/null)"; [ -n "$A_TOTAL" ] || A_TOTAL=0
KEEPLIST="$ROOT/.cleanup-keep.$$"
grep '^A' "$TMP" | awk -F'\t' '{n=$2; gsub(/[^0-9]/,"",n); print n"\t"$2"\t"$3}' \
  | sort -k1,1nr -k2,2 | awk -F'\t' -v k="$KEEP" 'NR>k{print $2}' > "$KEEPLIST"
# 注意: 上面按"数字列"是文件名去非数字后的拼接, 仅用于排序; 用更稳妥的 R 号提取重做
grep '^A' "$TMP" | awk -F'\t' '{r=""; if(match($2,/-R[0-9]+/)) r=substr($2,RSTART+2,RLENGTH-2)+0; print r"\t"$2"\t"$3}' \
  | sort -k1,1nr -k2,2 | awk -F'\t' -v k="$KEEP" 'NR>k{print $2}' > "$KEEPLIST"

DEL="$ROOT/.cleanup-del.$$"
: > "$DEL"
while IFS="$(printf '\t')" read -r c n s; do
  [ -n "$n" ] || continue
  if [ "$c" = A ]; then
    grep -qxF "$n" "$KEEPLIST" && printf 'A\t%s\t%s\n' "$n" "$s" >> "$DEL"
  else
    printf 'B\t%s\t%s\n' "$n" "$s" >> "$DEL"
  fi
done < "$TMP"

NA="$(grep -c '^A' "$DEL" 2>/dev/null)"; [ -n "$NA" ] || NA=0
NB="$(grep -c '^B' "$DEL" 2>/dev/null)"; [ -n "$NB" ] || NB=0
SZ="$(awk -F'\t' '{s+=$3} END{printf "%d",s+0}' "$DEL")"
say "仓库根: $ROOT"
say "历史报告类(A): 共 $A_TOTAL 个, 保留最近 $KEEP 份, 待清 $NA 个"
say "临时残留类(B): 待清 $NB 个"
say "合计待清 $((NA+NB)) 个 / ${SZ}B  ($([ "$APPLY" = 1 ] && echo '--apply 真删' || echo 'dry-run 预演, 不删'))"
echo
if [ -s "$DEL" ]; then
  echo "---------- 待清清单 ----------"
  awk -F'\t' '{printf "  [%s] %-58s %8sB\n",$1,$2,$3}' "$DEL"
  echo "------------------------------"
else
  say "✅ 没有多余文件, 仓库已干净"
fi
echo
echo "---------- 保留(白名单 + 最近 $KEEP 份历史报告) ----------"
for x in 修复日志.md README.md 0-先看我-怎么上传.txt CHECKSUMS.sha256 VS010-54-需求配置界面基准清单.md \
         逐行排查报告-R203.md 逐行排查报告-R205.md 逐行排查报告-R206.md 逐行排查报告-R207.md 逐行排查报告-R208.md 逐行排查报告-R209.md 编译修复速查日志-R204.md 配置清单核验-R200.md \
         清单-R198.md 核验报告-R198.md 固定资产清单.md 固定资产核对-一键.sh R211-编译前一键自检.sh 优化后验收终检-R211.md; do
  [ -f "$ROOT/$x" ] && echo "  [保护] $x"
done
grep '^A' "$TMP" | awk -F'\t' '{print $2}' | while read -r n; do grep -qxF "$n" "$KEEPLIST" || echo "  [保留] $n"; done
echo
if [ "$APPLY" != 1 ]; then
  say "预演结束。确认清单无误后执行: sh $(basename "$0") --apply [--keep $KEEP] [--fix-checksums]"
  rm -f "$KEEPLIST" "$DEL"; exit 0
fi

# ---------- 真删 ----------
DONE=0
while IFS="$(printf '\t')" read -r c n s; do
  [ -n "$n" ] || continue
  is_protected "$n" && { say "跳过(白名单): $n"; continue; }
  [ -f "$ROOT/$n" ] || continue
  if rm -f "$ROOT/$n"; then DONE=$((DONE+1)); else say "⚠ 删失败: $n"; fi
done < "$DEL"
say "✅ 实际清理 $DONE 个文件"

# ---------- 同步 CHECKSUMS ----------
if [ "$FIXCK" = 1 ]; then
  CK="$ROOT/CHECKSUMS.sha256"
  OUT="$ROOT/.ck.$$"; : > "$OUT"
  while IFS= read -r l; do
    [ -n "$l" ] || continue
    p="$(echo "$l" | sed 's/^.*  //')"
    [ -f "$ROOT/$p" ] || { say "  CHECKSUMS 剔除已删条目: $p"; continue; }
    sha="$(sha256sum "$ROOT/$p" | awk '{print $1}')"
    echo "$sha  $p" >> "$OUT"
  done < "$CK"
  # 补登记未被 CHECKSUMS 覆盖的现存文件
  for f in "$ROOT"/*; do
    [ -f "$f" ] || continue
    p="./$(basename "$f")"; [ "$p" = "./CHECKSUMS.sha256" ] && continue
    grep -qF "  $p" "$OUT" || { echo "$(sha256sum "$f"|awk '{print $1}')  $p" >> "$OUT"; say "  CHECKSUMS 补登记: $p"; }
  done
  mv -f "$OUT" "$CK"
  say "✅ CHECKSUMS.sha256 已同步 ($(wc -l < "$CK") 项)"
  (cd "$ROOT" && sha256sum -c CHECKSUMS.sha256 2>/dev/null | grep -vc ': OK' | xargs -I{} echo "  sha256sum -c 失败项: {}")
else
  say "提示: 删掉的文件若登记在 CHECKSUMS 里, sha256sum -c 会报缺; 加 --fix-checksums 可自动同步"
fi
rm -f "$KEEPLIST" "$DEL"
say "完成。权威日志 / 最新排查报告 / nwrt 与 .github 下的脚本配置均未改动。"
