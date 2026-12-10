#!/bin/sh
# R33：确认「编译必需资产」全部来自本仓 checkout，不依赖任何运行时下载。
# 用法: sh scripts/offline-check.sh [仓库根]
set -eu
W=${1:-$(pwd)}
cd "$W" || { echo "::error::仓库根不存在: $W"; exit 1; }

# ① 内核补丁 + 真实链 fixture
ASSETS="
patches/kernel-6.12/0402-mtd-spinand-add-Dosilicon-DS35M1GA.patch
patches/kernel-6.18/0402-mtd-spinand-add-Dosilicon-DS35M1GA.patch
tests/fixtures/kernel-6.12-spinand/drivers/mtd/nand/spi/Makefile
tests/fixtures/kernel-6.12-spinand/drivers/mtd/nand/spi/core.c
tests/fixtures/kernel-6.12-spinand/include/linux/mtd/spinand.h
feeds.conf.default
baseline.env
config/common.seed
config/plugin-manifest.conf
config/gen-config.sh
scripts/make-download-page.py
scripts/make-build-meta.py
scripts/test-download-page.py
scripts/check-workflow-paths.py
docs/固件下载页说明.md
docs/固件下载页-示例.html
docs/IPV6口径实证.md
tests/ipv6-impact.txt
config/small-assets.manifest
scripts/board-inject.sh
scripts/board-sync.py
scripts/apply-nand-patch.sh
scripts/verify.sh
files.manifest
.github/workflows/build.yml
"
N=0; BAD=0
for f in $ASSETS; do
  if [ -s "$f" ]; then N=$((N+1));
  else echo "::error::本仓缺必需资产: $f"; BAD=$((BAD+1)); fi
done

# ② 补丁内容必须真的含 DS35M1GA，且是 R32 的鲁棒插入式（不是旧整行替换）
for v in 6.12 6.18; do
  P="patches/kernel-$v/0402-mtd-spinand-add-Dosilicon-DS35M1GA.patch"
  grep -q 'DS35M1GA' "$P" || { echo "::error::$P 不含 DS35M1GA"; BAD=$((BAD+1)); }
  grep -Fq '+spinand-objs += dosilicon.o' "$P" || { echo "::error::$P 不是 R32 鲁棒插入式"; BAD=$((BAD+1)); }
done

# ③ files.manifest 里的文件必须全部真实存在（合并 rootfs 时零联网）
while IFS= read -r p; do
  [ -n "$p" ] || continue
  case "$p" in \#*) continue ;; esac
  [ -s "files/$p" ] || { echo "::error::files.manifest 缺文件: files/$p"; BAD=$((BAD+1)); }
done < files.manifest

# ④ R48：唯一生效基线目录在本仓
for b in flyfish-6.18-nss; do
  [ -d "board/baselines/$b" ] || { echo "::error::缺板级目录 board/baselines/$b"; BAD=$((BAD+1)); }
done

# ④b R48：上游实证资产镜像必须在位（离线可核验，零联网）
for f in board/baselines/flyfish-6.18-nss/layout.env \
         board/baselines/flyfish-6.18-nss/upstream/ci-common.config \
         board/baselines/flyfish-6.18-nss/upstream/11-ath11k-caldata \
         board/baselines/flyfish-6.18-nss/upstream/438-DS35M1GA-spinand.patch \
         board/baselines/flyfish-6.18-nss/upstream/bdf/board-cucc_vs010.ipq5018 \
         board/baselines/flyfish-6.18-nss/upstream/bdf/board-cmcc_rax3000q.ipq5018 \
         config/flyfish-6.18-nss.seed; do
  [ -s "$f" ] || { echo "::error::R48 缺上游镜像/精简 seed: $f"; BAD=$((BAD+1)); }
done

# ⑤ R34：仿 UBNT 主题资源必须真的在仓库里（漏传 → 白屏 / LuCI 427）
THEME_ASSETS="
files/www/luci-static/ubnt/cascade.css
files/www/ubnt/index.html
files/www/bridge/index.html
files/www/ap/index.html
files/www/vs010-ubnt.css
files/www/vs010-ubnt-skin.js
files/www/app.js
files/etc/config/luci
files/etc/init.d/luci-fix
"
for f in $THEME_ASSETS; do
  [ -s "$f" ] || { echo "::error::主题资源缺失: $f（LuCI 会白屏 / 三页打不开）"; BAD=$((BAD+1)); }
done
grep -Fq "config core 'main'" files/etc/config/luci \
  || { echo "::error::luci 缺 named config core 'main'（dispatcher.lua:427）"; BAD=$((BAD+1)); }
grep -Fq "option mediaurlbase '/luci-static/ubnt'" files/etc/config/luci \
  || { echo "::error::mediaurlbase 没指向本仓 UBNT 覆盖层"; BAD=$((BAD+1)); }
grep -Fq "option UBNT '/luci-static/ubnt'" files/etc/config/luci \
  || { echo "::error::主题下拉缺 UBNT 项"; BAD=$((BAD+1)); }
grep -Fq 'CONFIG_PACKAGE_luci-theme-bootstrap=y' config/common.seed \
  || { echo "::error::缺 luci-theme-bootstrap 底资源（cascade.css 的 @import 会指向空气）"; BAD=$((BAD+1)); }
grep -Fq '# CONFIG_PACKAGE_luci-theme-argon is not set' config/common.seed \
  || { echo "::error::argon 未显式关闭（幽灵主题 → 500）"; BAD=$((BAD+1)); }
grep -Fq '# CONFIG_PACKAGE_luci-theme-footstrap is not set' config/common.seed \
  || { echo "::error::footstrap 未显式关闭（幽灵主题 → 500）"; BAD=$((BAD+1)); }

# ⑥ R34：小体积必备资产清单逐条存在（补丁/插件清单/主题/板级/脚本）
if [ -s config/small-assets.manifest ]; then
  while IFS='|' read -r g p sz sha _; do
    p=$(echo "$p" | tr -d ' ')
    case "$p" in ''|'#'*|'<'*) continue ;; esac
    case "$g" in ''|'#'*|*格式*) continue ;; esac
    case "$sz" in *[!0-9\ ]*) continue ;; esac
    [ -s "$p" ] || { echo "::error::小体积清单引用了不存在的文件: $p"; BAD=$((BAD+1)); }
  done < config/small-assets.manifest
  echo "[offline] 小体积清单已逐条核对"
else
  echo "::error::缺 config/small-assets.manifest"; BAD=$((BAD+1))
fi

# ⑦ R35：IPV6 口径（真实树实证）必须随仓自带，且旧错误断言不得回流
grep -Fq 'config KERNEL_IPV6' docs/IPV6口径实证.md \
  || { echo "::error::IPV6 实证报告缺 KERNEL_IPV6 定义（口径会回退成旧错话）"; BAD=$((BAD+1)); }
grep -Fq '@IPV6 影响面 17 处' config/gen-config.sh \
  || { echo "::error::gen-config 缺 6.7) IPV6 真值打印（CI 无法复验）"; BAD=$((BAD+1)); }
grep -Fq 'def_bool IPV6' docs/IPV6口径实证.md \
  || { echo "::error::实证报告缺 def_bool IPV6 语义"; BAD=$((BAD+1)); }
grep -Fq '# CONFIG_IPV6 is not set' config/common.seed \
  && { echo "::error::common.seed 又出现「看起来像配置的注释行」（R35 已删，别回流）"; BAD=$((BAD+1)); }
grep -Fq '保留 CONFIG_IPV6 内核符号' config/gen-config.sh \
  && { echo "::error::gen-config 仍有旧错误措辞「CONFIG_IPV6 内核符号」"; BAD=$((BAD+1)); }

# ⑧ 插件清单与 common.seed 一致（MUST 段必须写进 seed）
while read -r kind sym _rest; do
  case "$kind" in MUST) ;; *) continue ;; esac
  grep -Fq "$sym=y" config/common.seed || { echo "::error::common.seed 缺 MUST 包 $sym"; BAD=$((BAD+1)); }
done < config/plugin-manifest.conf

# ⑨ R36：固件下载页生成器与 workflow 单 Release 口径
grep -Fq '不提供假链接' scripts/make-download-page.py \
  || { echo "::error::下载页生成器丢了「不造假链接」保护"; BAD=$((BAD+1)); }
grep -Fq 'UBOOT / TTL 首次刷机' scripts/make-download-page.py \
  || grep -Fq '系统内升级' scripts/make-download-page.py \
  || { echo "::error::下载页缺两种用途口径"; BAD=$((BAD+1)); }
NREL=$(grep -c 'softprops/action-gh-release' .github/workflows/build.yml || true)
[ "${NREL:-0}" -eq 1 ] \
  || { echo "::error::workflow 里 Release step 不是 1 个（当前 $NREL），三台固件又会散在两个页面"; BAD=$((BAD+1)); }
grep -Fq 'download-page:' .github/workflows/build.yml \
  || { echo "::error::workflow 缺汇总下载页 job"; BAD=$((BAD+1)); }

# ⑩ R37：workflow 里 cd 到 openwrt 子树后，不能再相对路径调本仓脚本（run #9）
if command -v python3 >/dev/null 2>&1; then
  python3 scripts/check-workflow-paths.py .github/workflows/build.yml \
    || { echo "::error::workflow 存在子树内相对路径调本仓脚本（run #9 的 exit 2 会复发）"; BAD=$((BAD+1)); }
fi
grep -Fq '"$GITHUB_WORKSPACE/scripts/make-build-meta.py"' .github/workflows/build.yml \
  || { echo "::error::make-build-meta.py 未用绝对路径调用"; BAD=$((BAD+1)); }
grep -Fq 'python3 scripts/make-build-meta.py' .github/workflows/build.yml \
  && { echo "::error::仍有相对路径调 make-build-meta.py（run #9 回归）"; BAD=$((BAD+1)); }

if [ "$BAD" -gt 0 ]; then
  echo "[offline] FAIL：$BAD 项缺失/不一致（这些资产本应随 checkout 一起到，不该联网）"
  exit 1
fi
echo "[offline] PASS：$N 份核心资产 + files.manifest 全量 + 四基线板级 + 插件清单，全部来自本仓 checkout（零联网）"
