# VS010-5.4 · R188（按 6.18 目录 + 运行方式，GitHub 云端手动编译）

## 目录（和 6.18 仓同款）
```
.github/workflows/build.yml    ← GitHub 唯一认的位置，Actions 页的按钮从这来
nwrt/VERSION                   ← R188
nwrt/files.manifest            ← 63 项
nwrt/config/                   ← 三机型 .config
nwrt/scripts/ci/               ← 编译期脚本（assemble-config.sh / sync-ztjm-theme.sh 等）
nwrt/tools/                    ← 注入/校验/满格BDF守护
nwrt/vendor/ztjm-theme/        ← resources-5.4（扁平12文件，供自行拉取对照）
nwrt/bdf-verified/             ← 满格真源 d5e813cd / b6cbcddc
nwrt/reference/ nwrt/target/ nwrt/package/   ← DTS/BDF/取证
ATR文件/  5.4系统备份文件/
VS010-54-需求配置界面基准清单.md   ← 你的原配置清单
```

## 上传（**别把压缩包传上去**）
见 `0-先看我-怎么上传.txt`：先解压，再把解压出来的**文件和文件夹**拖进 GitHub 上传框。

## 手动编译
GitHub 只认默认分支下 `.github/workflows/*.yml`。
传进去后 Actions 页出现 "Build WDS / AP 分固件（本仓定制 · 5.4 · R188）"，
点 Run workflow → 选 device / profile / image → 点 Run。**push 不会自动编**。

## 运行方式（参考 6.18）
workflow_dispatch → matrix 展开 → checkout 本仓+软链 nwrt →
checkout 上游 `FlyFish-go/H3C-RT3000-Product-R1@ec46e0e` 到 openwrt →
预检回退 → diy-part1 注入 DTS/BDF → feeds 容错 →
主题步（默认跳过）→ assemble .config → 满格BDF守护 + diy-part2 →
make defconfig + make -j V=s → 产物改名 → 上传 → keep-five（留5）

## 兼容层
摆放定制层步额外 `ln -sfn nwrt sourcebuild`。仓内 47 个脚本写死
`$GITHUB_WORKSPACE/sourcebuild`（verify.sh 178 处），靠这条链零改动可用。

## 主题
编译**不编主题包**，但编译期自动拉主题仓 Release 的 3 个 ipk 安装包解包进固件
（`install-ztjm-pkgs.sh`，三层回退 + 防白屏断言 + 版本戳）。
刷机后 LuCI 即 ZTJM 主题、AP/WDS/后台三套界面、后台三按钮切换与实时取数。
