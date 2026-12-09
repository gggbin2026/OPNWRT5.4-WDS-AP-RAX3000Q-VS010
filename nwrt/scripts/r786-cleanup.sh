#!/bin/sh
# R78.6 · 清理上传时 zip 覆盖「只增不删」留下的 39 个残留
#   26 份 docs 历史报告 + 13 个 R69/R71 旧界面与 mode 文件（与 r76-cleanup.sh 同口径）
# 用法： sh scripts/r786-cleanup.sh    （幂等；清单精确生成，只删下列文件，不递归、不碰 U-Boot/BDF/现行配置）
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1
n=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  if [ -f "$f" ]; then rm -f "$f" && n=$((n+1)); fi
done <<'LIST'
docs/R63-LED与STP口径变更.md
docs/R65-合并总说明.md
docs/R66-修复说明.md
docs/R67-分固件拆分说明.md
docs/R68-要求逐条核验与长稳修复.md
docs/R69-仿UBNT主题内嵌说明.md
docs/R70-基线对齐与长稳原则.md
docs/R71-上传核验与长稳优化.md
docs/R72-编译失败根因与修复.md
docs/R73-可关闭配置审查与精简.md
docs/R75-下载页失败根因与补发.md
docs/REF锁定勘误-R52.md
docs/修复日志-全量合并-R1-R74.md
docs/全链核查-R57.md
docs/包清单与卡顿排查-R48r2.md
docs/历史核验断言-R24-R68.md
docs/换基线-6.18NSS-R48.md
docs/无线根因与配置-R62.md
docs/无线根因勘误与登录页-R63.md
docs/机器狗残留清理-R58.md
docs/构建时间与精简-R47.md
docs/模式切换控件-R42.md
docs/界面崩溃与自动重启核查-R55.md
docs/界面按需与内存真相-R44.md
docs/编译失败18-根因实证与修复-R60.md
docs/高级界面登录修复-R64.md
files/etc/nwrt/default_mode
files/etc/nwrt/mode
files/usr/lib/lua/luci/view/admin_nwrt/switch.htm
files/www/ap/index.html
files/www/app.js
files/www/bridge/index.html
files/www/cgi-bin/apstatus
files/www/cgi-bin/bridge
files/www/cgi-bin/state
files/www/index.html
files/www/ubnt/index.html
files/www/vs010-ubnt-skin.js
files/www/vs010-ubnt.css
R78.6-核验说明.md
R78.7-编译页精简说明.md
R78.8-核验说明.md
LIST
# 通配兜底：以后每轮交付包自带的说明 md 都自动清掉，清单不必再逐轮补
for p in R78.*-核验说明.md R78.*-编译页精简说明.md R78.*-交付简报.md; do
  [ -f "$p" ] && { rm -f "$p"; n=$((n+1)); }
done
echo "[r786-cleanup] 已清 $n 个残留（U-Boot / BDF / 现行配置与界面一字未动）"
