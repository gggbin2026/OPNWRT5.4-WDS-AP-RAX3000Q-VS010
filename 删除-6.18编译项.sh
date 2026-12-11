#!/bin/sh
# r29.65bq · 删掉 Actions 左侧第二个编译项（6.18 老 workflow）
# 用法：在仓库根目录执行  sh 删除-6.18编译项.sh
# 说明：zip 增量包只能覆盖文件、不能删除文件，所以这一步必须显式跑一次。
set -e
rm -f .github/workflows/build.yml
echo "已删除 .github/workflows/build.yml"
echo "当前编译项："
ls -1 .github/workflows/*.yml
