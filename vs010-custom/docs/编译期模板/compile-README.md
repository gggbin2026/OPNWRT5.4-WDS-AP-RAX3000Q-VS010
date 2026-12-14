# 编译期 / DTS 硬修复（开机有线「不插拔就通」的根，必须一起上）

`files/etc/init.d/vs010-lan-ready` 是**运行期兜底**（主动软重训），但日志里的真根在编译期。只上脚本 = 每次开机靠兜底；三件一起上 = preinit 就不需要兜底。

## ① SSDK 提前到 `modules-boot.d`（消 preinit 四次红字）

日志对照：

```
3.420109 kmodloader: loading kernel modules from /etc/modules-boot.d/*
3.454667 kmodloader: done
3.460245 init: - preinit -
Failed to connect to the switch ... ×4
8.612830 kmodloader: loading kernel modules from /etc/modules.d/*
8.665453 ssdk_switch_device_num_init[1238]: ess-switch dts node number: 2
```

`qca-ssdk` 落在 `/etc/modules.d/`，比 preinit 晚 5 秒，所以 preinit 的 `swconfig` 连不上、`/etc/board.d` 的交换芯片初始化被跳过 → 端口状态被 netifd 固化成 down，`eth0` 开机即 `NO-CARRIER`。

做法：把 `qca-ssdk` 及其依赖（`qca-nss-dp` 之前即可，GMAC 在 14.38s 属另一条链）加进 `/etc/modules-boot.d/`，用 `40-qca-ssdk` 这类数字前缀排在 `modules.d` 之前。`kmodloader` 对已加载模块幂等，不会二次加载。
落地：`inject-compile-fixes.sh` 往注入层写 `etc/modules-boot.d/40-qca-ssdk`（内容 `qca-ssdk`）；`modules-boot.d-ssdk.conf` 是给 workflow 看的模块清单。
验收：开机日志 `3.4x` 段出现 `ssdk_switch_device_num_init`，且 preinit 不再有 `Failed to connect to the switch`。

## ② 补 `phy-reset-gpio`（消 gpio26 -517）

日志对照：

```
1.231813 qca-mdio 88000.mdio: Could not find phy-reset-gpio
1.460821 qca-mdio 90000.mdio: Could not find phy-reset-gpio
12.634212 OF: /soc/ess-instance/ess-switch1@1: could not get #gpio-cells for /soc/phy@86000
12.639223 qca_ar8327_gpio_reset[3715]:ERROR:gpio26 request failed, ret:-517
14.368739 regi_init[3794]:INFO:Initializing ISISC Done!!
```

`-517` 是 `EPROBE_DEFER`：开关芯片的复位 GPIO 没拿到，后面虽然重试成功了（14.36s ISISC Done），但**这一轮 defer 期间的 PHY link 事件没有重报到 netifd**，正是「要插拔一下」的机理。

做法：给 `ess-switch1@1` 补 `reset-gpios = <&tlmm 26 GPIO_ACTIVE_LOW>`（或该板 DTS 里对应的 gpio 控制器 phandle），给两个 `mdio` 节点补 `phy-reset-gpio`；`dts-phy-reset-gpio.patch` 是按日志定位的模板，**phandle 名与 gpio 极性必须按你仓 `vs010-custom` 里 FROZEN54 冻结的 VS010 实机 DTS 校正后再用**（冻结项逐字节锁定，不从上游 cp 板级文件）。
验收：`qca_ar8327_gpio_reset` 无 `ret:-517`，`Could not find phy-reset-gpio` 消失。

## ③ 清 `192.168.1.1/24` 残留（已在运行期脚本做）

`ip a` 实测 br-lan 同时挂 `192.168.1.1/24` 与 `172.10.10.241/22`。仓库口径是「U-Boot failsafe 的 192.168.1.1 是救砖页，Linux 内已彻底清除」，实测没清干净。电脑手动设 `172.10.10.10/22` 时，这个冗余地址会污染 ARP/网关判定，是插拔才通的帮凶。`vs010-lan-ready` 只删这一个地址，不动管理地址。

## 验收（3 次冷启动，全程不插拔）

```sh
dmesg | grep -E 'Failed to connect to the switch|gpio26|phy-reset-gpio'   # 应为空
ip -br addr show br-lan        # 只有 172.10.10.241/22
ip -br link | grep eth         # eth0/eth1 都 UP，无 NO-CARRIER
ping -c2 -I br-lan 172.10.10.10
```

## 回退

三处都在注入层/编译树，不动板级冻结项；回退 = 删 `etc/modules-boot.d/40-qca-ssdk` + 撤 DTS patch + 停 `vs010-lan-ready`，`sysupgrade -c` 保配置。
