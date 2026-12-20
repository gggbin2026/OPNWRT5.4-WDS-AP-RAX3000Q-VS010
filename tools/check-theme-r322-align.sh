#!/bin/sh
# R222-2 · 定版契约复核（含页面/下载页可点直链）（静态断言，零联网、零改文件、非常驻）
# 定版口径：本仓只出精简固件 + 编译期硬链 + 拉包 + 2 条接线；
#           所有运行期配置 100% 由主题包安装文件自带（别人单装主题包也不缺配置）。
set -u
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1
fail=0
ok(){ echo "OK  $1"; }
bad(){ echo "FAIL $1"; fail=1; }
ck(){ if eval "$1" >/dev/null 2>&1; then ok "$2"; else bad "$2"; fi; }
M=tools/minimal-defaults.sh; F=tools/fetch-ztjm-clean.sh
B=.github/workflows/build.yml; R=tools/rename-uboot-sys.sh
RD=README.md; RN=RELEASE_NOTES.md; CL=配置与模式清单.md; LG=变更日志.md

echo "== R222-2 定版契约复核 =="
# ---- A. 固件侧零运行期配置写入（推倒核心） ----
ck "[ \$(grep -cE '^[^#]*uci (-q )?(set|commit|add_list|delete|batch)' '$M') -eq 0 ]" "接线脚本零 uci 写入"
ck "[ \$(grep -cE '^[^#]*uci-defaults' '$M') -eq 0 ]" "不再生成 99_vs010-minimal uci-defaults"
ck "[ \$(grep -cE '^[^#]*set wireless\.' '$M') -eq 0 ]" "零 wireless.* 写入"
ck "[ \$(grep -cE '^[^#]*ztjm\.global' '$M') -eq 0 ]" "零 ztjm.global.* 回灌"
ck "[ \$(grep -c '/sys/class/leds' '$M') -eq 0 ]" "零 LED sysfs 运行期绑定(开机绿灯归编译期 DTS)"
ck "[ \$(grep -c 'radio-cap-done' '$M') -eq 0 ]" "零射频档收敛戳"
ck "[ \$(grep -cE '^[^#]*(wifi reload|network reload|ip addr flush)' '$M') -eq 0 ]" "零 reload / 零地址 flush"
ck "! grep -q 'mediaurlbase' '$M'" "不写 mediaurlbase（主题仓 R292）"
ck "! grep -qE '^[^#]*(index_page=|uhttpd\.main|/etc/config/uhttpd)' '$M'" "不动 etc/config/uhttpd（R193 实证：改根页即生效）"
ck "! grep -q 'KERNEL_SERIES\|ZTJM_KERNEL_ADAPT\|内核归一' '$F'" "拉包后不改主题包内任何配置"
ck "grep -q '不写任何运行期配置\|零配置写入' '$M'" "推倒口径声明在"
# ---- B. 编译期硬链（只出固件 / 关IPv6 / 满速 / 满格 / DTS 绿灯） ----
for f in tools/slim-config.sh tools/ensure-fullspeed.sh tools/apply-led-dts-mode.py \
         tools/ensure-deps.sh tools/check-no-protocols.py tools/stage-vendor-dl.sh \
         tools/pin-backports-offline.py tools/rename-uboot-sys.sh \
         config/.config.vs010 config/.config.3000d-ci config/.config.rax3000q \
         assets/dts/ipq5000-vs010.dts assets/dts/ipq5000-rax3000q.dts assets/dts/ipq5000-mr3000d-ci.dts; do
  ck "[ -s '$f' ]" "编译期固定资产在位: $f"
done
ck "grep -q 'CONFIG_IPV6' tools/slim-config.sh" "编译期关 IPv6 链在"
ck "[ \$(grep -c 'd5e813cd\|b6cbcddc' tools/ensure-fullspeed.sh) -ge 2 ]" "满格 BDF 真值 sha 硬链在（本仓 assets/boards）"
ck "grep -q 'CONFIG_PACKAGE_kmod-qca-nss-ecm-standard' tools/ensure-fullspeed.sh" "13 个有线/无线满速件硬链在"
ck "grep -q '绝不\|die ' tools/ensure-fullspeed.sh" "掉档拒编(不放水/不回退 stable)"
ck "[ \$(ls assets/boards/cucc_vs010/5.4-line/*/IPQ5018/hw1.0/board-2.bin 2>/dev/null | wc -l) -ge 1 ]" "满速满格 BDF 真源在本仓(不取上游)"
ck "[ \$(ls assets/dts/*.dts | wc -l) -eq 3 ]" "开机绿灯 DTS 真源三份在本仓(不取上游)"
# ---- C. 两条接线（不是配置） ----
ck "grep -q 'S96ztjm-role' '$M'" "接线① 主题包 init.d 开机收敛链在(配置能生效的前提)"
ck "grep -q 'luci-static/ztjm/ap.htm' '$M'" "接线② 根跳转进主题界面在"
ck "grep -q 'USE_PROCD=0' '$M'" "接线① 先校验主题包 init.d 真身"
ck "grep -q '::error::\[wire\]' '$M'" "缺主题包 init.d 判红(不静默出空壳)"
# ---- D. 拉包链（只拿包，不改包） ----
ck "grep -qF 'not in x' '$F'" "清单递归只收纯资产名（过滤 latest_url/url）"
ck "grep -q '单包化契约被破' '$F'" "CNT=1 硬校验在"
ck "grep -q 'ztjm-suite\*)' '$F'" "单包名前缀校验在"
ck "grep -q 'etc/uci-defaults/31_ztjm-plugin-policy' '$F'" "8 项关键件断言未缩水"
ck "! grep -qE 'R206|R209|install-ztjm-pkgs|harden-ztjm-ui|restore-package-baseline' '$F'" "没把旧线补齐/加固带回来"
ck "grep -q 'ztjm-pkgs-release' '$F'" "版本戳留痕在"
# ---- E. 形态 ----
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' '$B' | grep -c '^      - name:') -eq 13 ]" "build job 仍 13 步（release 汇总 job 不并入计数）"
# ---- F. 产物命名 + 下载页说明 ----
ck "grep -q 'M=rax3000q' '$R'" "机型前缀 rax3000q 在(内核段之前)"
ck "grep -q '\+5\.4\+' '$R'" "命名格式 <机型>+5.4+<版本>+<大小标识> 在"
ck "grep -q 'VER=\"\${3:-R222}\"' '$R'" "版本段默认 R222(本仓定版号)"
ck "grep -q 'SIZETAG' '$R'" "大小标识按 UBOOT 实际字节换算在"
ck "grep -q 'steps.art.outputs.tag' '$B'" "artifact 名 = TAG"
ck "grep -q 'GITHUB_STEP_SUMMARY' '$B'" "下载页说明写进 run Summary"
ck "grep -q 'RELEASE_NOTES.md' '$B'" "下载页说明模板已接线"
ck "grep -q 'ztjm-pkgs-release' '$B'" "Summary 标注主题包版本戳"
# ---- F2. 下载页 / 一个 Release / 介绍页可点直链（R222-2 对齐 6.18 仓） ----
ck "[ -s tools/make-download-page.py ]" "下载页生成器在位"
ck "[ -s tools/test-download-page.py ]" "下载页 27 项自检脚本在位"
ck "grep -q '^  release:' '$B'" "CI 有 release 汇总 job（一个 Release 全找齐）"
ck "grep -q 'contents: write' '$B'" "release job 有 contents:write 发布权限"
ck "grep -q 'gh release create' '$B'" "gh release create 发布链在"
ck "grep -q 'make-download-page.py' '$B'" "汇总 job 调用下载页生成器"
ck "grep -q 'release-body.md' '$B'" "Release 介绍页正文接线在"
ck "grep -q 'step-summary.md' '$B'" "Actions 汇总页可点直链接线在"
ck "grep -q 'ztjm-version.txt' '$B'" "主题包版本戳副本随 artifact 传给汇总 job"
ck "grep -q 'a.btn' tools/make-download-page.py" "HTML 卡片下载按钮样式在"
ck "grep -q '⬇ 下载' tools/make-download-page.py" "可点下载按钮文案在"
ck "grep -q '不提供假链接' tools/make-download-page.py" "只给真实固件出直链(缺的如实标注)"
ck "grep -q 'releases/download' tools/make-download-page.py" "直链形式 = releases/download/<tag>/<文件>"
ck "grep -q '实际 IP 是主题仓库安装包里的 IP' tools/make-download-page.py" "下载页写清实际 IP 归主题包"
for d in "$RD" "$RN" "$CL"; do
  ck "grep -q '直链' '$d'" "$d 写明介绍页可点直链"
done
ck "grep -q '一个 Release 全找齐' '$RD'" "README 写明一个 Release 全找齐"
ck "grep -q '下载页面' '$RD'" "README 有下载页面章节"
ck "[ \$(grep -c '^## ' '$RD') -ge 6 ]" "README 分区直观(>=6 个二级标题)"
ck "grep -q '这个仓库是什么' '$RD'" "README 有 6.18 同款「这个仓库是什么」总表"
# ---- G. 文档合并删减 + 口径一致(防歧义) ----
ck "[ \$(ls *.md 2>/dev/null | wc -l) -eq 4 ]" "根目录 md 恰好 4 份(合并删减后)"
ck "[ \$(ls 修复日志-*.md 核验报告-*.md 2>/dev/null | wc -l) -eq 0 ]" "旧日志/报告/重复清单已删"
for d in "$RD" "$RN" "$CL"; do
  ck "grep -q '172.10.10.241' '$d'" "$d 写明实际 IP"
  ck "grep -q '主题仓' '$d'" "$d 写明 IP 归主题仓库"
  ck "grep -q 'rax3000q+5.4+' '$d'" "$d 写明新命名规则"
  ck "grep -q 'DHCP' '$d'" "$d 写明 DHCP 口径"
done
ck "grep -q 'WDS 主' '$CL'" "清单有三模式矩阵: WDS 主"
ck "grep -q 'WDS 客' '$CL'" "清单有三模式矩阵: WDS 客"
ck "grep -q 'WDS_AP' '$CL'" "清单有模式 SSID"
ck "grep -q '12345678' '$CL'" "清单有模式密码"
ck "grep -q 'HE80' '$CL'" "清单锁定 5.4 内核 HE80 目标"
ck "grep -q '防歧义' '$CL'" "清单有防歧义口径表"
ck "grep -q '三模式全部关闭' '$CL'" "清单写明 DHCP 服务端不随模式变"
ck "[ \$(grep -c '192.168.1.1' '$CL') -ge 1 ]" "清单写明开机默认 IP 与登录页排查"
ck "[ \$(grep -c 'R222' '$LG') -ge 1 ]" "变更日志含本轮"
ck "! grep -qE '编译期归一|出厂四件事|boot 跳过 wifi reload' '$RD'" "README 无过时结论"
ck "grep -q 'check-theme-r322-align.sh' '$B'" "复核脚本已接进 CI"
ck "[ \$(grep -c 'UBOOT' tools/rename-uboot-sys.sh) -ge 1 ]" "一机型 UBOOT+SYS 两包形态在"
sh -n "$M" >/dev/null 2>&1 && ok "minimal-defaults.sh sh -n" || bad "minimal-defaults.sh sh -n"
sh -n "$F" >/dev/null 2>&1 && ok "fetch-ztjm-clean.sh sh -n" || bad "fetch-ztjm-clean.sh sh -n"
sh -n "$R" >/dev/null 2>&1 && ok "rename-uboot-sys.sh sh -n" || bad "rename-uboot-sys.sh sh -n"
python3 -m py_compile tools/make-download-page.py >/dev/null 2>&1 && ok "make-download-page.py py_compile" || bad "make-download-page.py py_compile"
python3 -m py_compile tools/test-download-page.py >/dev/null 2>&1 && ok "test-download-page.py py_compile" || bad "test-download-page.py py_compile"
sh -n tools/check-theme-r322-align.sh >/dev/null 2>&1 && ok "本脚本 sh -n" || bad "本脚本 sh -n"
[ $fail -eq 0 ] && echo "OK  R222-2 定版契约全过：只出固件，配置全归主题包，介绍页可点直链" || echo "FAIL R222-2 复核有失败项"
exit $fail
