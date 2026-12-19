# demo/（R191 补位）

旧编译线（#35 成功那份 workflow）的 Bridge 步会检查仓根三项：
`sourcebuild` / `reference` / `demo`。

R189 起定制层按 6.18 同款收敛到 `nwrt/`，Bridge 用
`ln -sfn nwrt/demo demo` 造兼容软链。但本仓 `nwrt/demo/` 原本不存在，
软链变成**悬空链**，`[ -e demo ]` 跟随目标判 false →
`::error::定制层软链缺失: demo` → 编译 5 秒判红（run 50264985275 #2 实证）。

此文件用于让 `nwrt/demo/` 成为**真实存在的目录**（网页上传时空目录不被 git 跟踪，
必须有一个实体文件），从而：
- `ln -sfn nwrt/demo demo` 不再是悬空链；
- `vs010-custom/demo → ../nwrt/demo` 同样有效；
- Bridge 三项检查全过，编译链 1400 行零改动。

R191 的 workflow 另加 `mkdir -p nwrt/demo` 双保险（CI workspace 内自愈）。
ZTJM 主题/界面由主题仓安装包在编译期装入，本目录不参与固件装配。
