#!/bin/sh
# R45 · 02_network（完整独立脚本，不是 case 片段）
# 实机日志：/bin/board_detect: /etc/board.d/02_network: line 6: syntax error: unexpected ")"
# 根因：旧版 inject-02network.py 把 6 行 case 片段插进上游脚本，片段第 1 行
#        `cucc,vs010|...)` 落在文件第 6 行且不在 case 语句内 → ash 语法错 →
#        /etc/board.json 未生成。R45 起由 board-sync.py 整体替换本文件。
. /lib/functions/uci-defaults.sh
board_config_update
case "$(board_name)" in
cucc,vs010|cmcc,rax3000q|cmcc,rax3000qy)
	# WDS/AP 纯二层：不设 WAN 逻辑接口。桥成员由 bridge-netfix 按 sysfs 补齐。
	# 不调用 ucidef_set_bridge 等函数：不同基线/DSA 版本函数名不一致。
	:   # 空分支最稳，静态 /etc/config/network 已下发，绝不因缺函数报错
	;;
esac
board_config_flush
exit 0
