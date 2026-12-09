#!/bin/sh
# R69 · 覆盖全量包后清理 R61~R68 遗留（zip 覆盖只增不删，旧文件必须手动清）
#   跑法：解压 R69 包到仓库根 → sh scripts/r69-cleanup.sh → sh verify.sh → push
set -u
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1
N=0
for f in \
  files/www/app.js files/www/vs010-ubnt-skin.js files/www/vs010-ubnt.css \
  files/www/cgi-bin/state files/www/index.html \
  files/www/bridge/index.html files/www/ap/index.html files/www/ubnt/index.html \
  files/www/cgi-bin/bridge files/www/cgi-bin/apstatus \
  files.wds/www/index.html files.ap/www/index.html \
  demo/登录界面-R68.html demo/登录界面-R68.png \
  demo/登录界面-R68-桌面-WDS.png demo/登录界面-R68-竖屏-AP.png \
  files/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  docs/历史核验断言-R24-R63.md ; do
  if [ -e "$f" ]; then rm -f "$f"; echo "  rm $f"; N=$((N+1)); fi
done
rmdir files/www/cgi-bin files.wds/www files.ap/www \
      files/www/bridge files/www/ap files/www/ubnt 2>/dev/null || true
echo "R69 清理完成：删除 $N 个遗留文件（独立页 / 单独登录窗口图 / 旧归档 / 公共混合模式模板）"
echo "下一步：sh verify.sh 应输出「✅ R69 核验全部通过」，再 git add -A && commit && push"
