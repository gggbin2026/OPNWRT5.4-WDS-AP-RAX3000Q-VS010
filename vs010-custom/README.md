# VS010-5.4-MB-R171 清空重建全包 + 覆盖补丁基底

## 两步走
1. GitHub 网页删仓里旧文件（保留 .git 与 .github/workflows/vs010-build.yml）
2. 把本包全部内容上传到仓根 → 触发编译

## 包内
- rebuild.sh              : 本地一键重建骨架（用不上传也行）
- overlay/                : 要上传到仓根的目录（原样对应仓内路径）
- patch/install.sh + patch/payload/ : 以后每次补丁都这个结构，下载→解压→ sh install.sh <仓路径> 即覆盖

## 覆盖补丁规则（以后所有补丁照此）
- payload/ 下路径 = 仓内相对路径，install.sh 逐文件覆盖，不删文件
- 覆盖前自动备份到 .ztjm-bak-<时间戳>/
- 补丁名: VS010-5.4-MB-R<号>-<用途>-overlay.tar.gz
