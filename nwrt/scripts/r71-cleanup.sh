#!/bin/sh
# R71 · 覆盖全量包后清理仓库侧旧残留（zip 覆盖只增不删，必须手动跑一次）
#   线上核验实证：R70 上传后仍多出 13 个 R61~R68 文件 → sh verify.sh 报 13 FAIL。
#   这些不进固件，但仓库口径混乱、本地核验不过。跑本脚本后 verify 应全绿。
#   跑法：解压 R71 包到仓库根 → sh scripts/r71-cleanup.sh → sh verify.sh → commit/push
set -u
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1
N=0
for f in \
  files/etc/nwrt/mode files/etc/nwrt/default_mode \
  files/usr/lib/lua/luci/view/admin_nwrt/switch.htm \
  files/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  files/www/index.html files/www/app.js \
  files/www/vs010-ubnt.css files/www/vs010-ubnt-skin.js \
  files/www/cgi-bin/state files/www/cgi-bin/bridge files/www/cgi-bin/apstatus \
  files/www/bridge/index.html files/www/ap/index.html files/www/ubnt/index.html \
  files.wds/www/index.html files.ap/www/index.html \
  demo/登录界面-R68.html demo/登录界面-R68.png \
  demo/登录界面-R68-桌面-WDS.png demo/登录界面-R68-竖屏-AP.png \
  docs/历史核验断言-R24-R63.md ; do
  if [ -e "$f" ]; then rm -f "$f"; echo "  rm $f"; N=$((N+1)); fi
done
rmdir files/www/cgi-bin files.wds/www files.ap/www \
      files/www/bridge files/www/ap files/www/ubnt 2>/dev/null || true
echo "R71 清理完成：删除 $N 个旧残留（mode/switch.htm/独立页/单独登录图/公共混合模板）"
echo "下一步：sh verify.sh 应输出「✅ R71 核验全部通过」，再 git add -A && commit && push"
