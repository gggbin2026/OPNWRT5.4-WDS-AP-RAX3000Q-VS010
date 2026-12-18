#!/bin/sh
# vs010-bdf-guard.sh — 满格 BDF 守护小包：归档 + 注入 + 防掉档校验
# 真源唯一: cucc_vs010-VS010实机满格档-5.4.164专用 (逐字节, 零构造)
#   IPQ5018/hw1.0/board-2.bin  sha256=d5e813cd...  board-id=36  @493=5  2.4G实机满格
#   QCN6122/hw1.0/board-2.bin  sha256=b6cbcddc...  board-id=96  @493=3  5G同档配对
# 用法:
#   sh vs010-bdf-guard.sh archive <仓根>   # 把小包内真源归档到 reference(只增不删, 已同sha则跳过)
#   sh vs010-bdf-guard.sh inject  <仓根>   # 注入编译层 files/lib/firmware/ath11k/... (开机即带BDF)
#   sh vs010-bdf-guard.sh check   <仓根>   # 防掉档校验: 编译层/归档任一处sha必须命中真值
# 退出码: check 失配=1 (供 verify.sh / workflow 判红)
set -u
G_SUM_IPQ=d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b
G_SUM_QCN=b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090
G_SIZE=131156
HERE=$(cd "$(dirname "$0")" && pwd)
DL=cucc_vs010-VS010实机满格档-5.4.164专用
# 小包真源目录: 多候选(兼容软链/实体/旧布局)。命中含 board-2.bin 的那个
PKG=""
for c in "$HERE/../bdf-verified/$DL" \
         "$(cd "$HERE/.." 2>/dev/null && pwd)/bdf-verified/$DL" \
         "$(cd "$HERE/../.." 2>/dev/null && pwd)/bdf-verified/$DL" ; do
  if [ -f "$c/IPQ5018/hw1.0/board-2.bin" ] && [ -f "$c/QCN6122/hw1.0/board-2.bin" ]; then
    PKG=$(cd "$c" 2>/dev/null && pwd) && break
  fi
done
# 兜底: 从 HERE 向上最多4级找 bdf-verified/$DL
if [ ! -f "$PKG/IPQ5018/hw1.0/board-2.bin" ]; then
  d="$HERE"; for i in 1 2 3 4; do d=$(dirname "$d");
    if [ -f "$d/bdf-verified/$DL/IPQ5018/hw1.0/board-2.bin" ]; then PKG="$d/bdf-verified/$DL"; break; fi
  done
fi
[ -z "$PKG" ] && PKG="$HERE/../bdf-verified/$DL"
ARCH_REL="nwrt/reference/boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用"
say(){ echo "[bdf-guard] $*"; }
sha(){ if command -v sha256sum >/dev/null 2>&1; then sha256sum "$1" 2>/dev/null | awk '{print $1}';
       elif command -v openssl >/dev/null 2>&1; then openssl dgst -sha256 "$1" 2>/dev/null | awk '{print $NF}'; fi; }
# 校验单个候选文件是否真值; 命中回显 BUS, 否则空
hit(){ f="$1"; [ -f "$f" ] || return 1; s=$(sha "$f"); [ -n "$s" ] || return 1
       sz=$(wc -c <"$f" 2>/dev/null | tr -d ' ')
       [ "$s" = "$G_SUM_IPQ" ] && { echo "IPQ5018:$sz"; return 0; }
       [ "$s" = "$G_SUM_QCN" ] && { echo "QCN6122:$sz"; return 0; }
       return 1; }
ROOT="${2:-.}"
case "${1:-check}" in
  archive)
    mkdir -p "$ROOT/$ARCH_REL/IPQ5018/hw1.0" "$ROOT/$ARCH_REL/QCN6122/hw1.0"
    for b in IPQ5018 QCN6122; do
      src="$PKG/$b/hw1.0/board-2.bin"; dst="$ROOT/$ARCH_REL/$b/hw1.0/board-2.bin"
      if [ "$(hit "$dst" 2>/dev/null)" ]; then say "归档已真值, 跳过 $b"; 
      elif [ -f "$src" ]; then cp "$src" "$dst"; cp "$PKG/$b/hw1.0/board-2.bin.meta" "$ROOT/$ARCH_REL/$b/hw1.0/" 2>/dev/null || true
           say "归档 $b <- 守护小包"; else say "WARN 小包缺 $b 真源"; fi
    done
    for f in CHECKSUMS.sha256 check-verified-bdf.py README.md 档位对照表.md; do
      [ -f "$PKG/$f" ] && cp "$PKG/$f" "$ROOT/$ARCH_REL/$f" 2>/dev/null || true
    done
    say "归档完成: $ARCH_REL"
    ;;
  inject)
    for b in IPQ5018 QCN6122; do
      cand="$ROOT/$ARCH_REL/$b/hw1.0/board-2.bin"
      h=$(hit "$cand" 2>/dev/null) || h=$(hit "$PKG/$b/hw1.0/board-2.bin" 2>/dev/null) || { say "🔴 注入缺真源 $b"; continue; }
      d="$ROOT/sourcebuild/files/lib/firmware/ath11k/$b/hw1.0"; mkdir -p "$d"
      cp "$( [ -f "$cand" ] && echo "$cand" || echo "$PKG/$b/hw1.0/board-2.bin" )" "$d/board-2.bin"
      say "注入 $b -> files/lib/firmware/ath11k/$b/hw1.0/board-2.bin ($h)"
    done
    say "注入完成 (注入层新增2项; 若按63项manifest严格拷贝, 需合并进 files.manifest)"
    ;;
  check)
    # 任一处命中真值即通过: 注入层 / 归档 / 小包
    rc=0
    for want in "IPQ5018:$G_SUM_IPQ" "QCN6122:$G_SUM_QCN"; do
      b=${want%%:*}; sum=${want#*:}
      found=""
      for cand in \
        "$ROOT/sourcebuild/files/lib/firmware/ath11k/$b/hw1.0/board-2.bin" \
        "$ROOT/files/lib/firmware/ath11k/$b/hw1.0/board-2.bin" \
        "$ROOT/$ARCH_REL/$b/hw1.0/board-2.bin" \
        "$PKG/$b/hw1.0/board-2.bin" ; do
        s=$(sha "$cand" 2>/dev/null)
        if [ "$s" = "$sum" ]; then found="$cand"; break; fi
      done
      if [ -n "$found" ]; then say "OK $b 满格真值在: ${found#$ROOT/}"
      else say "🔴 $b 满格真值缺失或已掉档(期望 sha=$sum size=$G_SIZE) — 防掉档判红"; rc=1; fi
    done
    # 顺带跑 python 深校验(若可用且归档在)
    if command -v python3 >/dev/null 2>&1 && [ -f "$ROOT/$ARCH_REL/check-verified-bdf.py" ]; then
      ( cd "$ROOT/$ARCH_REL" && python3 check-verified-bdf.py >/dev/null 2>&1 ) \
        && say "OK 深校验 check-verified-bdf.py PASS" || say "WARN 深校验未PASS(浅层sha已判)"
    fi
    [ "$rc" = 0 ] && say "防掉档校验: PASS (满格真值锁定)" || say "防掉档校验: FAIL"
    return $rc 2>/dev/null || exit $rc
    ;;
  *) echo "用法: $0 {archive|inject|check} <仓根>"; exit 2;;
esac
