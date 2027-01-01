# WDS-K 模式 · 编译期配置片段（固件仓唯一真源）

| 项 | 值 |
| --- | --- |
| 角色 / 根入口 | `client` → wds.htm |
| 管理 IP / 掩码 | `172.10.10.242` / `255.255.252.0`（/22） |
| 设备名称 | `WDS-K`（AP 的 MAC 取设备自己，首次开机由 `90-mode-hostname` 生成） |
| 5G SSID / 密码 | `WDS-Z` / `WDS123456` |
| 2.4G | 整段关（仅 5G） |
| WDS | 4-address（sta + wds 1） |
| STP / Snooping | 1 / 不下发 |

IP 与设备名在系统后台改完可保存：编译期同时落 `/etc/ztjm/user-config` 标记，
主题包 `boot` 不 force 回灌；`cfgsave` 写入的用户值优先，升级靠 `keep.d/ztjm` 保留。

真源：5.4.213 三份实机备份（`5.4系统备份文件/编译固件用的备份文件/5.4内核备份文件/`）
+ 主题仓 `firmware-integration/最新配置与设置清单-R386.md`（含 R389~R403 附录）。
