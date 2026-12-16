#!/bin/sh
# make-fullpkg.sh · 在你【线上仓库根】跑，打出当前真实全包（不含 .git）
# 用法: sh tools/make-fullpkg.sh            # 全仓打包
#       sh tools/make-fullpkg.sh --custom   # 只打定制层(vs010-custom + workflow + 根md)
# 产出: VS010-5.4-R175-<当前|定制层>全包-<时间戳>.tar.gz  (放仓库上一级目录)
set -eu
ROOT="$(pwd)"
TS="$(date '+%Y%m%d-%H%M%S')"
MODE="${1:-full}"
OUT="$(cd .. && pwd)/VS010-5.4-R175-${MODE}-全包-${TS}.tar.gz"
NAME="VS010-5.4-R175"

case "$MODE" in
  --custom|custom)
    INC="vs010-custom .github/workflows"
    for f in README.md README-VS010.md README.wds-ap.md README_EN.md \
             VS010-定制总日志.md VS010-迁移说明.md CHECKSUMS.sha256 \
             CHANGELOG.md STANDARDS.md .gitattributes .gitignore; do
      [ -e "$ROOT/$f" ] && INC="$INC $f"
    done
    TAG="定制层"
    ;;
  *)
    INC="."
    TAG="线上current"
    ;;
esac

echo "== $NAME 打全包 =="
echo "  模式 : $TAG"
echo "  源   : $ROOT"
echo "  输出 : $OUT"
echo

# 排除规则: .git / 编译中间物 / __pycache__ / 上游大树(若有)
EXC="--exclude=./.git --exclude=.git"
EXC="$EXC --exclude=__pycache__ --exclude=*.pyc"
EXC="$EXC --exclude=openwrt --exclude=build_dir --exclude=staging_dir --exclude=dl"
EXC="$EXC --exclude=*.ubi --exclude=*.bin --exclude=*.img"
EXC="$EXC --exclude=$OUT"

# shellcheck disable=SC2086
tar -czf "$OUT" $EXC -C "$ROOT" $INC 2>/dev/null

# 校验和 + 清单
(cd "$(dirname "$OUT")" && sha256sum "$(basename "$OUT")" > "${NAME}-${TAG}-全包.sha256")
{
  echo "# $NAME 全包清单"
  echo "# 时间: $(date '+%F %T')"
  echo "# 模式: $TAG"
  echo "# commit: $(git rev-parse --short HEAD 2>/dev/null || echo n/a)"
  echo "# branch: $(git rev-parse --abbrev-ref HEAD 2>/dev/null || echo n/a)"
  echo "# 文件数: $(tar -tzf "$OUT" | wc -l)"
  echo
  echo "## 关键文件核对"
  for f in vs010-custom/sourcebuild/tools/verify.sh \
           vs010-custom/sourcebuild/tools/check-all.sh \
           vs010-custom/sourcebuild/tools/pull-theme-ztjm.sh \
           .github/workflows/vs010-build.yml ; do
    if tar -tzf "$OUT" | grep -q "^${f#./}$\|${f}$"; then echo "  [有] $f"; else echo "  [缺] $f"; fi
  done
} > "$(dirname "$OUT")/${NAME}-${TAG}-全包清单.txt"

echo
echo "✅ 完成"
echo "  包   : $OUT  ($(du -h "$OUT" | cut -f1))"
echo "  校验 : $(dirname "$OUT")/${NAME}-${TAG}-全包.sha256"
echo "  清单 : $(dirname "$OUT")/${NAME}-${TAG}-全包清单.txt"
echo
echo "解包:  tar -xzf $(basename "$OUT") -C <空仓库>"
exit 0
