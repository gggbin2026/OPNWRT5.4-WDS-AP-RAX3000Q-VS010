#!/bin/sh
# R76 · 合并精简清理（zip 覆盖只增不删，上传后必须跑一次）
#   ① 26 份单轮/旧口径文档 → 已并入 docs/修复日志-全量合并-R1-R76.md
#   ② 13 个 R61~R68 独立页 / 模式切换残留（兼容没跑过 r71-cleanup 的仓库）
#   幂等：不存在就跳过；绝不碰 U-Boot / BDF 资料与现行文件。
set -u
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1
N=0
for f in '修复日志-全量合并-R1-R74.md' '历史核验断言-R24-R68.md' 'R63-LED与STP口径变更.md' 'R65-合并总说明.md' 'R66-修复说明.md' 'R67-分固件拆分说明.md' 'R68-要求逐条核验与长稳修复.md' 'R69-仿UBNT主题内嵌说明.md' 'R70-基线对齐与长稳原则.md' 'R71-上传核验与长稳优化.md' 'R72-编译失败根因与修复.md' 'R73-可关闭配置审查与精简.md' 'R75-下载页失败根因与补发.md' 'REF锁定勘误-R52.md' '全链核查-R57.md' '包清单与卡顿排查-R48r2.md' '换基线-6.18NSS-R48.md' '无线根因与配置-R62.md' '无线根因勘误与登录页-R63.md' '界面崩溃与自动重启核查-R55.md' '编译失败18-根因实证与修复-R60.md' '机器狗残留清理-R58.md' '高级界面登录修复-R64.md' '界面按需与内存真相-R44.md' '构建时间与精简-R47.md' '模式切换控件-R42.md'; do
  [ -e "docs/$f" ] && { rm -f "docs/$f"; N=$((N+1)); echo "删文档 docs/$f"; }
done
for f in 'files/etc/nwrt/mode' 'files/etc/nwrt/default_mode' 'files/usr/lib/lua/luci/view/admin_nwrt/switch.htm' 'files/www/index.html' 'files/www/app.js' 'files/www/vs010-ubnt.css' 'files/www/vs010-ubnt-skin.js' 'files/www/cgi-bin/state' 'files/www/cgi-bin/bridge' 'files/www/cgi-bin/apstatus' 'files/www/bridge' 'files/www/ap' 'files/www/ubnt'; do
  [ -e "$f" ] && { rm -rf "$f"; N=$((N+1)); echo "删残留 $f"; }
done
echo "[r76-cleanup] 共清理 $N 项"
[ -s docs/修复日志-全量合并-R1-R76.md ] || { echo "缺合并日志，包没覆盖对"; exit 1; }
[ -s scripts/r76-cleanup.sh ] || { echo "缺清理脚本"; exit 1; }
echo "[r76-cleanup] OK：合并日志与索引在，可以跑 sh verify.sh"
