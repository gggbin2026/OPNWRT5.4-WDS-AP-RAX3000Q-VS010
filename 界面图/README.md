# R152 界面图（4 张 · 修复后 UBNT 深色主题预览）

按 R151 真实主题变量自绘 HTML，chromium 无头渲染，1000×760。
**这是预览示意，不是实机截图**；结构对照你贴的实机图25 / 图26。

| 文件 | 对应 | 看什么 |
|---|---|---|
| `WDS网桥界面.png` | WDS 网桥页 | WDS 主 / SSID WDS-Z / HE80 ch149 CN / 2.4G 关 / 28 dBm / 绿灯；端口状态真值面板 eth0·eth1 1G 全双工 |
| `AP接入点界面.png` | AP 页 | AP 接入点 / 双频 / 5G HE80 ch149 US / 2.4G HE40；同一套 UBNT 皮 |
| `高级后台-系统时间同步.png` | **实机图25** | 五个页签由「浅灰白 tab」→ 深色胶囊；输入框深底蓝边；删除按钮由红色块 → 深色负向按钮；候选 NTP 服务器原样 |
| `高级后台-状态总览.png` | **实机图26** | DHCPv6 租约 / 无线卡由白底淡字 → 深色卡（SSID WDS-Z · WDS 主 · HE80）；**端口状态面板回归**（原来没有网口信息）；已连接站点 |

根因一句话：`ubnt-dark.css` 全量补漏已并入 `cascade.css`/`main.css`/`login.css`；
`nwrt-port-status.js` 端点改 5.4 的 `/cgi-bin/vs010-state` 并挂到四套视图，端口白名单按 5.4 双 GMAC `eth0/eth1` 动态取。

🔴 图里「无线已开启 / WDS 主 / HE80」是 R151 预置档口径，实机是否协商到 80MHz 仍需 `iw dev wlan1 info` 验收；
网口面板真值来自 `port_detail`，不伪造数值。
