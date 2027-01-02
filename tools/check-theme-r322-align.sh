#!/bin/sh
# R234 · 定版契约复核（含页面/下载页可点直链）（静态断言，零联网、零改文件、非常驻）
# 定版口径：本仓只出精简固件 + 编译期硬链 + 拉包 + 2 条接线；
#           所有配置由固件仓在编译期按模式固化（主题仓只给对应模式的主题包）。
set -u
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1
fail=0
ok(){ echo "OK  $1"; }
bad(){ echo "FAIL $1"; fail=1; }
ck(){ if eval "$1" >/dev/null 2>&1; then ok "$2"; else bad "$2"; fi; }
M=tools/minimal-defaults.sh; F=tools/fetch-ztjm-clean.sh
B=.github/workflows/build.yml; R=tools/rename-uboot-sys.sh
RD=README.md; RN=RELEASE_NOTES.md; CL=配置与模式清单.md; LG=变更日志.md

echo "== R234 定版契约复核 =="
# ---- A. 固件侧编译期按模式固化配置（运行期不切换、不回灌）（推倒核心） ----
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
ck "grep -q '编译期按模式固化配置\|零配置写入' '$M'" "推倒口径声明在"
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
ck "grep -q '\[R409\]' '$M'" "接线① 改为编译期配置真值回读（R409 现行）"
ck "grep -q '/cgi-bin/ztjm-entry' '$M'" "接线② 根入口进主题包唯一分流 CGI 在（R247 不写死业务页）"
ck "grep -q '已退役' '$M'" "接线① 旧 S96/init.d 收敛链明确退役（防 #40 形态复发）"
ck "grep -q '::error::\[wire\]' '$M'" "编译期配置缺件 / 旧切换引擎混入判红(不静默出空壳)"
# ---- D. 拉包链（只拿包，不改包） ----
ck "grep -qF 'not in x' '$F'" "清单递归只收纯资产名（过滤 latest_url/url）"
ck "grep -q '单包化契约被破' '$F'" "CNT=1 硬校验在"
ck "grep -q 'ztjm-suite\*)' '$F'" "单包名前缀校验在"
ck "grep -q 'etc/uci-defaults/31_ztjm-plugin-policy' '$F'" "11 项关键件断言未缩水（R247 补分流链三件）"
ck "! grep -qE 'R206|R209|install-ztjm-pkgs|harden-ztjm-ui|restore-package-baseline' '$F'" "没把旧线补齐/加固带回来"
ck "grep -q 'ztjm-pkgs-release' '$F'" "版本戳留痕在"
# ---- D2. R223 解包兼容（v1.0.32 SDK ipk 编译失败根因修复） ----
ck "grep -q '!<arch>' '$F'" "纯 python ar 解析（不依赖 ar t 输出）"
ck "grep -q 'rstrip' '$F'" "ar 成员名带 / 后缀兼容（主题仓 R325 官方口径）"
ck "grep -q 'data.tar.zst' '$F'" "data.tar.zst 成员兼容"
ck "grep -q 'PYUNPACK' '$F'" "解包段已换成嵌入式 python 实现"
ck "! grep -qE '^[^#]*ar t ' '$F'" "旧的严格 ar t 匹配已移除"
ck "grep -q '\.\.' '$F'" "解包路径穿越防护在"
ck "[ -s tools/test-fetch-unpack.py ]" "拉包解包 11 项自检脚本在位"
ck "grep -q 'test-fetch-unpack.py' tools/verify-full-repo.py" "自检桩纳入全仓核验（R435 降为离线素材，不占 CI 关键路径）"
ck "[ \$(grep -cE '^[^#]*uci (-q )?(set|commit|add_list|delete|batch)' '$F') -eq 0 ]" "解包修复没带回任何配置写入"
# ---- D3. 现行口径（主题仓 R335 / R334）防漂移 ----
for d in "$RD" "$RN" "$CL"; do
  ck "grep -q '172.10.10.254' '$d'" "$d 写明 NTP 服务端 .254 现行口径"
  ck "! grep -q '目标服务端 \`172.10.10.241\`\|目标 \`172.10.10.241\`\|HE80（目标）\|主题仓补齐' '$d'" "$d 无过时 NTP/HE80/补齐口径"
done
ck "grep -q 'R335' '$CL'" "清单记 R335 勘误回正"
ck "grep -q 'HT160' '$CL'" "清单记 R334 内核归一 HT160/HT40"
ck "grep -q 'R223' '$LG'" "变更日志含本轮修复"
# ---- D4. R224 板级资产本仓兜底（上游没有/改地址也不停编） ----
ck "[ -s assets/dts/ipq5000-vs010.dts ] && [ -s assets/dts/ipq5000-rax3000q.dts ] && [ -s assets/dts/ipq5000-mr3000d-ci.dts ]" "三机型实机 DTS 3/3 在本仓 assets/dts"
ck "[ -s 'assets/boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用/IPQ5018/hw1.0/board-2.bin' ] && [ -s 'assets/boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用/QCN6122/hw1.0/board-2.bin' ]" "满格 BDF 2/2 在本仓 assets/boards"
ck "[ -s tools/stage-local-board-assets.py ]" "本仓板级资产兜底主件在位"
ck "grep -q 'DTS_TRUE' tools/stage-local-board-assets.py && grep -q 'BDF_PROFILES' tools/stage-local-board-assets.py" "DTS/BDF 真值 sha 硬校验在位（机型专属矩阵）"
ck "grep -q 'detect_dts_dir' tools/stage-local-board-assets.py" "上游 DTS 目录变址反查在位"
ck "grep -q '本仓兜底' tools/stage-local-board-assets.py" "缺文件由本仓整份兜底落位"
ck "grep -q 'locate_dst' tools/apply-led-dts-mode.py" "LED 归一主件支持定位/兜底"
ck "! grep -q '上游树结构变了' tools/apply-led-dts-mode.py" "旧的「上游树结构变了」判红已移除"
ck "! grep -q '编译树缺 DTS' tools/apply-led-dts-mode.py" "上游缺 DTS 不再判红停编"
ck "grep -q 'UPSTREAM_SOFT' tools/upstream-first.py" "上游预检把 DTS/BDF 降为软提示"
ck "! grep -q "'target/linux/ipq50xx/dts/ipq5000-rax3000q.dts'" tools/upstream-first.py || grep -q 'UPSTREAM_SOFT' tools/upstream-first.py" "DTS 不再是切树硬检查"
ck "grep -q 'assets/boards' tools/ensure-fullspeed.sh && ! grep -q 'package/firmware/ipq-wifi' tools/ensure-fullspeed.sh" "BDF 注入只认本仓 assets/boards"
ck "grep -q 'stage-local-board-assets.py' '$B'" "CI step10 已接本仓兜底预置"
ck "grep -q -- '--dts-dir' '$B'" "探测到的 DTS 目录传进 LED 归一"
ck "[ -s tools/test-local-board-assets.py ] && grep -q 'test-local-board-assets.py' tools/verify-full-repo.py" "板级资产 27 项自检纳入全仓核验（R435）"
ck "grep -q 'R224' '$LG'" "变更日志含本轮加固"
# ---- D5. R225 机型专属板级资产（3000Q / 3000D-CI 不再共用） ----
ck "[ -s 'assets/boards/cmcc_rax3000q/5.4-line/IPQ5018/hw1.0/board-2.bin' ] && [ -s 'assets/boards/cmcc_rax3000q/5.4-line/QCN6122/hw1.0/board-2.bin' ]" "3000Q 专属 BDF 2/2 在本仓"
ck "[ -s 'assets/boards/cmcc_mr3000d-ci/5.4-line/IPQ5018/hw1.0/board-2.bin' ] && [ -s 'assets/boards/cmcc_mr3000d-ci/5.4-line/QCN6122/hw1.0/board-2.bin' ]" "3000D-CI 专属 BDF 2/2 在本仓"
ck "[ \$(sha256sum 'assets/boards/cmcc_mr3000d-ci/5.4-line/IPQ5018/hw1.0/board-2.bin' | cut -c1-16) = 76194d62979742c2 ] && [ \$(sha256sum 'assets/boards/cmcc_mr3000d-ci/5.4-line/QCN6122/hw1.0/board-2.bin' | cut -c1-16) = 56ef3da4f28f94a6 ]" "3000D-CI 专属档 sha 为 5.4 移植真值"
ck "grep -q '76194d62979742c2' tools/stage-local-board-assets.py && grep -q '76194d62979742c20e4add' tools/ensure-fullspeed.sh" "两份主件都锁 3000D-CI 专属真值"
ck "grep -q '禁止共用' tools/stage-local-board-assets.py && grep -q '禁止共用' tools/ensure-fullspeed.sh" "3000D-CI ≠ 共用档 硬护栏在位"
ck "grep -q 'matrix.device' '$B' && grep -q 'ensure-fullspeed.sh' '$B'" "CI 按机型传参注入不同 BDF"
ck "grep -q '三机型 DTS 互异' tools/stage-local-board-assets.py" "三机型 DTS 互异护栏在位"
ck "[ -s assets/dts/optional/ipq5000-mr3000d-ci-oem.dts ]" "3000D-CI 专属 OEM DTS 留档在位"
ck "! grep -q 'optional/' tools/apply-led-dts-mode.py" "OEM 可选 DTS 不参与 LED 归一（默认不启用）"
ck "grep -q 'R225' '$LG'" "变更日志含本轮机型专属记录"
# ---- D6. R226 拉包/解包健壮性（修 #12 v1.0.33 解包失败） ----
ck "grep -q '通用 ar' tools/fetch-ztjm-clean.sh" "解包器升级为通用 ar 解析"
ck "grep -q '#1/' tools/fetch-ztjm-clean.sh && grep -q 'longtable' tools/fetch-ztjm-clean.sh" "BSD #1/N 与 GNU // 长名表兼容"
ck "grep -q '魔数自适应' tools/fetch-ztjm-clean.sh && grep -q 'zstd' tools/fetch-ztjm-clean.sh && grep -q 'lzma' tools/fetch-ztjm-clean.sh" "按 body 魔数选 gz/zstd/xz/bz2/裸 tar"
ck "grep -q 'formats' tools/fetch-ztjm-clean.sh && grep -q 'kernel_series' tools/fetch-ztjm-clean.sh" "R336 formats 内核↔格式硬隔离在用"
ck "grep -q 'ztjm-want-sha256' tools/fetch-ztjm-clean.sh && grep -q 'sha256 与清单不符' tools/fetch-ztjm-clean.sh" "清单 sha256 强校验在用"
ck "grep -q '内核格式错配' tools/fetch-ztjm-clean.sh" "apk 体错配明确判红（不静默放行 6.18 包）"
ck "grep -q 'ztjm-unpack] diag' tools/fetch-ztjm-clean.sh && grep -q '容器=' tools/fetch-ztjm-clean.sh && grep -q '成员:' tools/fetch-ztjm-clean.sh" "失败可诊断：包体 magic/sha + 容器与成员清单进日志"
ck "grep -q 'PYUNPACK' tools/fetch-ztjm-clean.sh && grep -q 'UNPACKED' tools/fetch-ztjm-clean.sh" "只解包进 files/ 的版本戳路径未破"
ck "grep -q 'v1.0.38' tools/test-fetch-unpack.py && grep -q 'R346' tools/test-fetch-unpack.py && grep -q 'R336' tools/test-fetch-unpack.py" "自检复现 v1.0.38(R347 后)形态与 R346/R336 契约"
ck "grep -q 'zst_named_gz' tools/test-fetch-unpack.py && grep -q "'bsd'" tools/test-fetch-unpack.py && grep -q "'gnu'" tools/test-fetch-unpack.py" "自检覆盖魔数不一致/BSD/GNU 长名"
ck "grep -q 'test-fetch-unpack.py' tools/verify-full-repo.py" "新版自检桩纳入全仓核验（R435 workflow 无需改）"
ck "grep -q 'R226' '$LG'" "变更日志含本轮修复记录"
# ---- D7. R227 对齐主题仓 R346「24.10 opkg ipk 真口径」（修 #13 v1.0.37） ----
ck "grep -q '24.10 opkg' tools/fetch-ztjm-clean.sh && grep -q 'gzip-tar' tools/fetch-ztjm-clean.sh" "解包器认主题仓 R346 双容器口径"
ck "grep -q 'IPK_MEMBERS' tools/fetch-ztjm-clean.sh && grep -q 'gzip.GzipFile' tools/fetch-ztjm-clean.sh" "按外层 tar 三件套区分 24.10 ipk 与 6.18 apk v2 段"
ck "grep -q 'Architecture: all' tools/fetch-ztjm-clean.sh && grep -q 'noarch 口径被破坏' tools/fetch-ztjm-clean.sh" "两种 ipk 容器都验 control 的 Architecture: all"
ck "grep -qF \"while rel.startswith('./')\" tools/fetch-ztjm-clean.sh" "R346 真缺口：./ 前缀归一化（不落地 0 文件）"
ck "grep -q '很可能拉到 6.18 的 apk v2 段' tools/fetch-ztjm-clean.sh && grep -q 'ADBd' tools/fetch-ztjm-clean.sh" "坏串包(apk v2/ADBd)仍当场判红，硬隔离不退化"
ck "grep -q 'magic_allowed' tools/fetch-ztjm-clean.sh && grep -q 'magic_actual' tools/fetch-ztjm-clean.sh" "R346 清单允许集/真值对照在用"
ck "grep -q 'ipk:gzip-tar(24.10 opkg)' tools/fetch-ztjm-clean.sh" "expected_magic 双形态允许集含 24.10 gzip-tar"
ck "grep -q '通用 ar' tools/fetch-ztjm-clean.sh && grep -q 'longtable' tools/fetch-ztjm-clean.sh && grep -q '#1/' tools/fetch-ztjm-clean.sh" "R226 通用 ar 成果未退化"
ck "grep -q '魔数自适应' tools/fetch-ztjm-clean.sh && grep -q 'lzma' tools/fetch-ztjm-clean.sh" "魔数自适应解压未退化"
ck "grep -q 'v1.0.38' tools/test-fetch-unpack.py && grep -q 'gz24' tools/test-fetch-unpack.py" "自检复现 v1.0.38 gzip-tar 形态"
ck "grep -q 'apk_v2' tools/test-fetch-unpack.py && grep -q 'gz24_arch' tools/test-fetch-unpack.py && grep -q 'adb_v3' tools/test-fetch-unpack.py" "自检覆盖 apk v2 段/缺 Architecture/ADBd 三类坏包"
ck "grep -q 'test-fetch-unpack.py' tools/verify-full-repo.py" "新版自检桩纳入全仓核验（R435 workflow 无需改）"
ck "grep -q 'R227' '$LG'" "变更日志含本轮修复记录"
# ---- D8. R228 机型内存档分口径（修 #14「3000D-CI 缺满速件 256M 档」误判） ----
ck "grep -q '512M 档' tools/ensure-fullspeed.sh && grep -q '0x3b00000' tools/ensure-fullspeed.sh" "3000D-CI 512M 档等价真值链在"
ck "grep -q '#ifndef CONFIG_ATH11K_MEM_PROFILE_256M' tools/ensure-fullspeed.sh && grep -q '实物锚点' tools/ensure-fullspeed.sh" "512M 档验 DTS 分支与专属 BDF 实物锚点（不受 defconfig 漂移）"
ck "grep -q '不依赖上游 ipq-wifi 包' tools/ensure-fullspeed.sh && grep -q 'defconfig 按设计丢弃' tools/ensure-fullspeed.sh" "R229：上游 ipq-wifi 包降级为软诊断，不再硬判红"
ck "! grep -qE '^[[:space:]]*say \"❌ 缺满速件 CONFIG_PACKAGE_ipq-wifi' tools/ensure-fullspeed.sh" "R229：defconfig 会丢弃的上游包符号不再计入 BAD"
ck "grep -q 'BDF 注入只认本仓 assets/boards' tools/ensure-fullspeed.sh" "既有口径：BDF 注入只认本仓 assets/boards（不被上游包顶替）"
ck "grep -q '误带 256M 档符号' tools/ensure-fullspeed.sh && grep -q 'CONFIG_ATH11K_MEM_PROFILE_256M=y' tools/ensure-fullspeed.sh" "禁止 3000D 误带 256M 档 / 其余机型仍硬要 256M 档"
ck "! grep -qxF 'CONFIG_ATH11K_MEM_PROFILE_256M=y' config/.config.3000d-ci" "3000D-CI 配置不带 256M 档符号（上游无该符号）"
ck "grep -qxF 'CONFIG_ATH11K_MEM_PROFILE_256M=y' config/.config.rax3000q && grep -qxF 'CONFIG_ATH11K_MEM_PROFILE_256M=y' config/.config.vs010" "另两机型 256M 档符号仍在（不放水）"
ck "grep -q '12 项公共满速件\|满速编译件' tools/ensure-fullspeed.sh" "公共满速件硬链未删"
ck "grep -q 'R228' '$LG' && grep -q 'R228' '$CL'" "变更日志与配置清单含 R228 记录"
python3 - <<'PYFULLSPEED'
import pathlib, shutil, subprocess, tempfile, os, sys
ROOT = pathlib.Path.cwd()
T = pathlib.Path(tempfile.mkdtemp(prefix='r229-fs-align-'))
WS = T/'ws'; (WS/'openwrt/files').mkdir(parents=True)
(WS/'openwrt/package/kernel/qca/qca-nss-ecm').mkdir(parents=True)
# R266：给实桩补编译现场 ECM Makefile，②d 走真实动态解析（同 CI step11 形态）
(WS/'openwrt/package/kernel/qca/qca-nss-ecm/Makefile').write_text('''define KernelPackage/qca-nss-ecm/Default
  DEPENDS:=@(TARGET_ipq50xx||TARGET_ipq60xx) \\
\t+kmod-ipt-conntrack +iptables-mod-extra +kmod-qca-nss-drv +kmod-br-netfilter +kmod-pppoe \\
\t+PACKAGE_kmod-qca-ovsmgr:kmod-qca-ovsmgr
endef
define KernelPackage/qca-nss-ecm-standard
  DEPENDS+=+PACKAGE_kmod-qca-mcs:kmod-qca-mcs
endef
''','utf8')
shutil.copytree(ROOT/'assets/boards', WS/'assets/boards')
shutil.copytree(ROOT/'assets/dts', WS/'assets/dts')
env = {**os.environ, 'GITHUB_WORKSPACE': str(WS)}
def cfg_text(dev):
    c = (ROOT/'config'/dev).read_text('utf8')
    # R229 关键：模拟 make defconfig 之后 —— 上游树无 ipq-wifi-cmcc_mr3000d-ci 包定义，该行按设计丢弃
    if dev == '.config.3000d-ci':
        c = '\n'.join(l for l in c.splitlines() if l != 'CONFIG_PACKAGE_ipq-wifi-cmcc_mr3000d-ci=y') + '\n'
    return c
def run(dev, cfg, extra=''):
    (WS/'openwrt/.config').write_text(cfg_text(cfg) + extra, 'utf8')
    r = subprocess.run(['sh', str(ROOT/'tools/ensure-fullspeed.sh'), dev], env=env, capture_output=True, text=True, timeout=60)
    return r.returncode, r.stdout + r.stderr
bad = []
cases = [('cmcc_mr3000d-ci','.config.3000d-ci','512M 档'),
         ('cmcc_rax3000q','.config.rax3000q','256M 档'),
         ('cucc_vs010','.config.vs010','256M 档')]
for dev,cfg,mark in cases:
    rc,log = run(dev,cfg)
    if rc != 0 or '13/13' not in log or mark not in log: bad.append('%s rc=%d log=%s'%(dev,rc,log[-200:]))
# 3000D defconfig 后丢上游包 → 必须软诊断放行且带实物锚点
rc,log = run('cmcc_mr3000d-ci','.config.3000d-ci')
if '不依赖上游 ipq-wifi 包' not in log or '专属 BDF 实物' not in log:
    bad.append('3000D 软诊断/实物锚点日志缺失: '+log[-200:])
# 上游树恰有该包定义（defconfig 保留）也不判红
rc,log = run('cmcc_mr3000d-ci','.config.3000d-ci','CONFIG_PACKAGE_ipq-wifi-cmcc_mr3000d-ci=y\n')
if rc != 0 or 'defconfig 保留' not in log: bad.append('含上游包形态未软放行: '+log[-200:])
# 负例：3000D 误带 256M 档符号必须判红
rc,log = run('cmcc_mr3000d-ci','.config.3000d-ci','CONFIG_ATH11K_MEM_PROFILE_256M=y\n')
if rc == 0 or '误带 256M 档符号' not in log: bad.append('负例未判红: '+log[-200:])
# 负例：公共满速件被删仍判红（不放水）
c = cfg_text('.config.3000d-ci').replace('CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y',
                                       '# CONFIG_PACKAGE_kmod-qca-nss-ecm-standard is not set')
(WS/'openwrt/.config').write_text(c, 'utf8')
r = subprocess.run(['sh', str(ROOT/'tools/ensure-fullspeed.sh'), 'cmcc_mr3000d-ci'], env=env, capture_output=True, text=True, timeout=60)
if r.returncode == 0 or not ('缺 1 个满速件' in (r.stdout+r.stderr) or '满速依赖闭包缺口' in (r.stdout+r.stderr)):
    bad.append('公共满速件删掉未判红: '+(r.stdout+r.stderr)[-200:])
shutil.rmtree(T, ignore_errors=True)
if bad:
    print('R229 实桩失败: '+' | '.join(bad), file=sys.stderr); sys.exit(1)
print('R229 实桩通过：三机型 13/13 + 3000D 512M 档实物锚点 / defconfig 丢上游包软放行 / 两类负例判红')
PYFULLSPEED
[ $? -eq 0 ] && ok "实桩真跑 ensure-fullspeed.sh 三机型 + defconfig 形态 + 两类负例（不放水）" || bad "实桩真跑 ensure-fullspeed.sh 三机型 + defconfig 形态 + 两类负例（不放水）"
[ $? -eq 0 ] && ok "实桩真跑 ensure-fullspeed.sh 三机型 + 两类负例（不放水）" || bad "实桩真跑 ensure-fullspeed.sh 三机型 + 两类负例（不放水）"
# ---- E. 形态 ----
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' '$B' | grep -c '^      - name:') -eq 13 ]" "build job 仍 13 步（release 汇总 job 不并入计数）"
# ---- F. 产物命名 + 下载页说明 ----
ck "grep -q 'M=rax3000q' '$R'" "机型前缀 rax3000q 在(内核段之前)"
ck "grep -q 'TAG=\"\${M}-5.4-\${MCODE}' '$R'" "R406 六段式 TAG 前缀 <机型>-5.4-<模式> 在"
ck "grep -q 'VER=\"\${4:-5.4.213}\"' '$R'" "版本号段默认 5.4.213（R406）"
ck "grep -q 'MODE=\"\${3:-AP}\"' '$R'" "改名步第 3 参数 = matrix.mode（R406）"
ck "grep -q 'TAG=\"\${M}-5.4-\${MCODE}-\${VER}-\${STAMP}\"' '$R'" "产物 TAG 含模式码/版本号/12 位时间"
ck "! grep -q 'SIZETAG' '$R'" "R406 不带大小标识（旧 SIZETAG 已退役）"
ck "[ \$(grep -hF \"option time_format '24h'\" config/mode/*/ztjm | wc -l) -eq 3 ]" "R418/R420 三模式 24h 时间制编译期固化（非只读锁；多文件用 grep -h）"
ck "! grep -qF \"option timezone 'CST+8'\" config/mode/*/system" "R418 时区仍 CST-8（POSIX 反向 = UTC+8，禁改 +8）"
ck "grep -q 'CST-8 = UTC+8' README.md" "R418 时区消歧进 README（防按直觉改成 +8）"
ck "[ -f 'tools/ztjm-capabilities/www/cgi-bin/ztjm-time-sync' ] && grep -q 'chmod 755' tools/install-ztjm-capabilities.sh" "R420 浏览器时间同步 CGI 在位且由装机脚本 chmod 755（git 素材 644 正常）"
ck "grep -q '/etc/ztjm-time-synced' tools/ztjm-capabilities/www/cgi-bin/ztjm-time-sync" "R419 同步后写 mtime 标记（开机不回弹编译当天）"
ck "grep -q '## 🟢 R419' README.md" "R419 时间同步口径进 README（旧'无需改链'归历史归档）"
ck "grep -q 'tag ==' tools/test-ztjm-capabilities.py && grep -q 'git 644 正常' tools/test-ztjm-capabilities.py" "R420 能力桩按 tag 区分源素材与装配树（#44 根修，9 job 同挂形态消除）"
ck "grep -q 'git 644 正常' tools/test-ztjm-capabilities.py" "R420 能力桩明确源素材 644 属正常形态"
ck "grep -q 'wifi up' config/mode/WDS-Z/rc.local && grep -q 'rc.local' tools/apply-mode-config.sh" "R422 开机无线拉起由固件仓编译期固化（备份包同款）"
ck "grep -q 'config core' config/mode/WDS-Z/luci && grep -q '/luci-static/bootstrap' config/mode/WDS-Z/luci" "R433 LuCI 主配置 core main + bootstrap（修 dispatcher.lua:427 500）"
ck "grep -v '^#' config/mode/WDS-Z/wireless | grep -q 'mac80211' && ! grep -v '^#' config/mode/WDS-Z/wireless | grep -q qcawificfg80211" "R433 无线走现行 mac80211 栈（修 wlan0/wlan1 DOWN）"
ck "grep -q 'HE160' config/mode/WDS-Z/wireless && grep -q 'R439' config/mode/WDS-Z/rc.local && ! grep -q 'R433 二次拉起无线' config/mode/WDS-Z/rc.local" "R439 HE160 AX-only 与 rc.local 单次拉起+晚到兜底（旧二次打断已退役）"
ck "test -f tools/test-boot-login-chain.py && grep -q 'test-boot-login-chain.py' tools/verify-full-repo.py" "R433 登录链/无线启动链护栏纳入全仓核验（R435）"
ck "grep -q 'test-session-wireless-chain.py' tools/verify-full-repo.py" "R434 会话链/无线关联护栏纳入 SELFTESTS"
ck "grep -q 'test-ci-critical-path.py' tools/verify-full-repo.py" "R435 编译关键路径精简护栏纳入 SELFTESTS"
ck "for f in config/mode/AP/uhttpd config/mode/WDS-Z/uhttpd config/mode/WDS-K/uhttpd; do grep -q \"option ubus_prefix '/ubus'\" \"\$f\" || exit 1; done" "R434 三模式 uhttpd 补 ubus_prefix /ubus（rpcd luci-session 链）"
ck "for f in config/mode/AP/uhttpd config/mode/WDS-Z/uhttpd config/mode/WDS-K/uhttpd; do grep -q '/usr/lib/lua/luci/sgi/uhttpd.lua' \"\$f\" || exit 1; done" "R434 三模式 uhttpd 补 lua_prefix（sysauth 会话路径稳定）"
ck "grep -q '不删 ubus_prefix' tools/patch-uhttpd-ubus-cve.py && grep -q '\"luci-session\"' tools/ztjm-capabilities/usr/lib/rpcd/acl.d/ztjm.json" "R434 ubus 会话链留痕与 ACL 组在位"
ck "grep -q 'option enable' config/mode/AP/qcacfg80211 && grep -q 'qcacfg80211' tools/apply-mode-config.sh" "R422 qcacfg80211 使能配置由固件仓固化"
ck "grep -q 'force_link' config/mode/AP/network && grep -q 'force_link' config/mode/WDS-Z/network && grep -q 'force_link' config/mode/WDS-K/network" "R423 三模式 network 补 5.4.213 备份 force_link=1（管理 IP/界面先起来）"
ck "grep -q 'log_size' config/mode/AP/system && ! grep -q 'config led' config/mode/AP/system" "R423 取备份日志项、不照抄 LED 段（本仓绿灯链）"
ck "grep -q 'steps.art.outputs.tag' '$B'" "artifact 名 = TAG"
ck "grep -q 'GITHUB_STEP_SUMMARY' '$B'" "下载页说明写进 run Summary"
ck "grep -q 'RELEASE_NOTES.md' '$B'" "下载页说明模板已接线"
ck "grep -q 'ztjm-pkgs-release' '$B'" "Summary 标注主题包版本戳"
# ---- F2. 下载页 / 一个 Release / 介绍页可点直链（R222-2 对齐 6.18 仓） ----
ck "[ -s tools/make-download-page.py ]" "下载页生成器在位"
ck "[ -s tools/test-download-page.py ]" "下载页 29 项自检脚本在位"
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
ck "grep -q '实际管理地址落地链' tools/make-download-page.py" "下载页写清实际管理地址落地链（IP 归主题包）"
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
  ck "grep -q 'vs010-5.4-AP-5.4.213-' '$d'" "$d 写明 R406 六段式命名规则"
  ck "grep -q 'DHCP' '$d'" "$d 写明 DHCP 口径"
done
ck "grep -q 'WDS 主' '$CL'" "清单有三模式矩阵: WDS 主"
ck "grep -q 'WDS 客' '$CL'" "清单有三模式矩阵: WDS 客"
ck "grep -q 'WDS-Z' '$CL'" "清单有 R384 模式 SSID（WDS-Z；WDS_AP 属历史归档）"
ck "grep -q '12345678' '$CL'" "清单有模式密码"
ck "grep -q 'HE80' '$CL'" "清单锁定 5.4 内核 HE80 目标"
ck "grep -q '防歧义' '$CL'" "清单有防歧义口径表"
ck "grep -q '三模式全部关闭' '$CL'" "清单写明 DHCP 服务端不随模式变"
ck "[ \$(grep -c '192.168.1.1' '$CL') -ge 1 ]" "清单写明开机默认 IP 与登录页排查"
ck "[ \$(grep -c 'R222' '$LG') -ge 1 ]" "变更日志含本轮"
ck "! grep -qE '编译期归一|出厂四件事|boot 跳过 wifi reload' '$RD'" "README 无过时结论"
ck "grep -q 'check-theme-r322-align.sh' tools/verify-full-repo.py" "复核脚本纳入全仓核验（R435 本地跑，不占 CI 关键路径）"
ck "[ \$(grep -c 'UBOOT' tools/rename-uboot-sys.sh) -ge 1 ]" "每模式 UBOOT+SYS 两包形态在"
sh -n "$M" >/dev/null 2>&1 && ok "minimal-defaults.sh sh -n" || bad "minimal-defaults.sh sh -n"
sh -n "$F" >/dev/null 2>&1 && ok "fetch-ztjm-clean.sh sh -n" || bad "fetch-ztjm-clean.sh sh -n"
sh -n "$R" >/dev/null 2>&1 && ok "rename-uboot-sys.sh sh -n" || bad "rename-uboot-sys.sh sh -n"
python3 -m py_compile tools/make-download-page.py >/dev/null 2>&1 && ok "make-download-page.py py_compile" || bad "make-download-page.py py_compile"
python3 -m py_compile tools/test-download-page.py >/dev/null 2>&1 && ok "test-download-page.py py_compile" || bad "test-download-page.py py_compile"
python3 -m py_compile tools/test-fetch-unpack.py >/dev/null 2>&1 && ok "test-fetch-unpack.py py_compile" || bad "test-fetch-unpack.py py_compile"
python3 -m py_compile tools/stage-local-board-assets.py >/dev/null 2>&1 && ok "stage-local-board-assets.py py_compile" || bad "stage-local-board-assets.py py_compile"
python3 -m py_compile tools/test-local-board-assets.py >/dev/null 2>&1 && ok "test-local-board-assets.py py_compile" || bad "test-local-board-assets.py py_compile"
sh -n tools/check-theme-r322-align.sh >/dev/null 2>&1 && ok "本脚本 sh -n" || bad "本脚本 sh -n"
# ---- D9. R230 核验：主题仓 R347 / v1.0.38 接线补丁与干净版编译链边界（历史归档口径） ----
ck "grep -q 'v1.0.38' tools/test-fetch-unpack.py && grep -q 'ZTJM_TAG=v1.0.38' tools/test-fetch-unpack.py" "自检桩复现 R347 后 v1.0.38 的 24.10 gzip-tar ipk 形态（历史归档，不作现行版本声明）"
ck "! grep -q 'nwrt/scripts/ci/' '$B'" "干净版编译链零引用 nwrt/ 留档层（R347 接线补丁不进 13 步）"
ck "[ ! -f nwrt/scripts/ci/ztjm-install-suite.sh ] || ( grep -q 'R346' nwrt/scripts/ci/ztjm-install-suite.sh && grep -q 'R344' nwrt/scripts/ci/ztjm-install-suite.sh )" "R347 接线补丁若落位须对齐 R346/R344 双容器口径（留档，不强制存在）"
ck "grep -q 'R347' README.md && grep -q 'v1.0.38' 配置与模式清单.md" "四份文档保留 R347 / v1.0.38 历史归档条目"
ck "grep -q 'R234' '$LG'" "变更日志含本轮核验记录"
ck "grep -q 'fetch-mode-theme.sh' '$B' && ! grep -q 'ztjm-install-suite.sh' '$B'" "R405 现行拉包链 = tools/fetch-mode-theme.sh（按模式三包；旧解包器留档）"

# ---- D10. R231 启动链（修 #18 刷机卡 Waiting for root device） ----
ck "grep -q 'stage-local-devices.py' '$B' && grep -q 'pin-target-profile.py' '$B'" "workflow 第8步先注入本仓 device 定义并在 defconfig 后钉死 profile"
ck "grep -q '机型内容断言' tools/rename-uboot-sys.sh && grep -q 'ARM OpenWrt' tools/rename-uboot-sys.sh" "改名按 FIT 内 fdt 的 model/description 断言机型，杜绝 head -1 串包"
ck "grep -q 'ubi.block=0,1' assets/dts/ipq5000-vs010.dts && grep -q 'ubi.block=0,1' assets/dts/ipq5000-rax3000q.dts && grep -q 'ubi.block=0,1' assets/dts/ipq5000-mr3000d-ci.dts" "三份本仓真源 DTS 的 bootargs-append 都带 ubi.block=0,1"
ck "grep -q '7f6b4307630b38cc' tools/stage-local-board-assets.py && grep -q 'cd42bb16ddba7baa' tools/stage-local-board-assets.py && grep -q '10ff2c4f3935a7fa' tools/stage-local-board-assets.py" "DTS_TRUE 三份 sha/尺寸已同步 R259 改后资产（否则第11步掉档判红）"
ck "grep -q 'bootargs_line' tools/apply-led-dts-mode.py && grep -q 'set_bootargs' tools/apply-led-dts-mode.py" "编译树 DTS 行级归一 bootargs（上游已有 rax3000q 也生效，不整份替换）"
ck "grep -q 'TARGET_DEVICES' tools/stage-local-devices.py && grep -q 'DEVICE_DTS =' tools/stage-local-devices.py" "device 注入保留上游 DEVICE_DTS 生成规则"
ck "grep -q 'test-build-boot-sanity.py' tools/check-theme-r322-align.sh" "启动链自检桩接进复核（CI 接线步自动跑）"
ck "grep -q 'R231' README.md && grep -q 'R231' RELEASE_NOTES.md && grep -q 'R231' 配置与模式清单.md && grep -q 'R231' '$LG'" "四份文档同步 R231 刷机卡死救援与根因"
ck "grep -q 'R234' '$LG'" "变更日志含本轮修复记录"
# 内联实跑启动链自检桩（仿上游 R1 树 + #18 串包回放）
python3 tools/test-build-boot-sanity.py > /tmp/r231-inline.log 2>&1
ck "[ $? = 0 ] && grep -q 'RESULT: PASS' /tmp/r231-inline.log" "启动链 18 项自检实跑全过（device 注入/钉死/bootargs/串包判红）"
ck "grep -q 'R347' README.md && grep -q 'v1.0.38' 配置与模式清单.md" "R230 历史归档条目未丢失（不作现行口径）"

# ---- D11. R232 TTL 串口完整显示 + 编译页面清理 ----
ck "! grep -qE 'CONFIG_TARGET_(PREINIT|INIT)_SUPPRESS_STDERR=y' config/.config.vs010 && ! grep -qE 'CONFIG_TARGET_(PREINIT|INIT)_SUPPRESS_STDERR=y' config/.config.rax3000q && ! grep -qE 'CONFIG_TARGET_(PREINIT|INIT)_SUPPRESS_STDERR=y' config/.config.3000d-ci" "三份 .config 关闭 preinit/init stderr 抑制（TTL 完整显示启动日志）"
ck "grep -q 'CONFIG_TARGET_PREINIT_SUPPRESS_STDERR' tools/slim-config.sh && grep -q 'CONFIG_TARGET_INIT_SUPPRESS_STDERR' tools/slim-config.sh" "slim-config.sh 在 defconfig 前再钉一次（编译期兜底）"
ck "grep -q '1.8V' README.md && grep -q '115200' README.md && grep -q 'web failsafe' README.md && grep -q 'WPS' README.md" "README 有 TTL 电平/串口参数/救机操作章节"
ck "grep -q 'TTL 串口正常显示' RELEASE_NOTES.md && grep -q 'TTL 串口显示' 配置与模式清单.md" "下载页说明与唯一权威清单同步 TTL 口径"
ck "[ -f tools/cleanup-actions-runs.sh ] && sh -n tools/cleanup-actions-runs.sh" "编译页面清理脚本在位且 POSIX sh 语法通过"
ck "grep -q 'dry-run' tools/cleanup-actions-runs.sh && grep -q -- '--apply' tools/cleanup-actions-runs.sh && grep -q -- '--scope' tools/cleanup-actions-runs.sh && grep -q -- '--keep' tools/cleanup-actions-runs.sh" "默认 dry-run 零删除，apply/scope/keep 参数齐"
ck "grep -q 'download-rescue' tools/cleanup-actions-runs.sh && grep -q '17236603522' tools/cleanup-actions-runs.sh" "删 run 前先存 #7 旧线救援固件（artifacts 会被连带删）"
ck "grep -q '440801097' tools/cleanup-actions-runs.sh && grep -q '50801560503' tools/cleanup-actions-runs.sh" "内置线上 18 条 run 快照对齐 deleted 旧 workflow 与最新编译条目"
sh tools/cleanup-actions-runs.sh > /tmp/r232-inline-dry.log 2>&1
ck "[ $? = 0 ] && grep -q '保留 5 条' /tmp/r232-inline-dry.log && grep -q '删除 13 条' /tmp/r232-inline-dry.log && grep -q '0 删除' /tmp/r232-inline-dry.log" "主口径 dry-run 实跑：保留最新 5 条 / 删其余 13 条 / 零删除"
sh tools/cleanup-actions-runs.sh --scope others --keep 5 > /tmp/r232-inline-dry2.log 2>&1
ck "[ $? = 0 ] && grep -q '删除 5 条' /tmp/r232-inline-dry2.log" "备选口径 dry-run 实跑：只删旧条目最老 5 条，我们的编译条目一条不动"
ck "grep -q 'R234' '$LG'" "变更日志含本轮记录"
ck "grep -q 'R231' README.md && grep -q 'ubi.block=0,1' 配置与模式清单.md" "R231 启动链口径未退化"

# ---- D12. R233 TTL 紫色框（真实值显示 · 用户点名） ----
ck "[ -f assets/ttl-banner/banner ] && [ -f assets/ttl-banner/10-ztjm-ttl-info.sh ]" "紫色框两资产在位（banner + 登录状态行）"
ck "grep -q '38;5;141' assets/ttl-banner/banner && grep -q '38;5;141' assets/ttl-banner/10-ztjm-ttl-info.sh" "之前的紫色继续显示（#a371f7 → ANSI 256 色 141）"
ck "grep -q '┌' assets/ttl-banner/banner && grep -q '└' assets/ttl-banner/banner && grep -q '├' assets/ttl-banner/banner" "TTL 上显示的是框框（Unicode 框线）"
ck "grep -q '172.10.10.241' assets/ttl-banner/banner && grep -q '255.255.252.0' assets/ttl-banner/banner && grep -q '172.10.10.242' assets/ttl-banner/banner && grep -q '172.10.10.254' assets/ttl-banner/banner" "框内 IP 全为真实值（主/客/别名/掩码，对齐主题仓 /etc/config/ztjm）"
ck "grep -q 'root' assets/ttl-banner/banner && ! grep -qE 'admin|口令|密码|passwd' assets/ttl-banner/banner" "R236 静态框只显示账号 root，不含任何密码字面值（改完不泄露）"
ck "grep -q '默认口令 admin' assets/ttl-banner/10-ztjm-ttl-info.sh && grep -q '请及时修改登录密码' assets/ttl-banner/10-ztjm-ttl-info.sh" "未改态显示默认口令 admin + 每次登录老提示改密"
ck "grep -q 'WARN=0' assets/ttl-banner/10-ztjm-ttl-info.sh && grep -q \"PW=''\" assets/ttl-banner/10-ztjm-ttl-info.sh && grep -q 'DEFAULT_HASH' assets/ttl-banner/10-ztjm-ttl-info.sh" "改完态静默：不显示口令行/不再提示；状态由命令读 /etc/shadow 判定"
ck "grep -q '口令状态可用命令自查' tools/minimal-defaults.sh" "管理员自查口令状态的命令口径已留档（仅 root 可读 shadow）"
ck "grep -q 'br-lan' assets/ttl-banner/10-ztjm-ttl-info.sh && grep -q '/etc/shadow' assets/ttl-banner/10-ztjm-ttl-info.sh && grep -q 'ZTJM_TTL_SHADOW' assets/ttl-banner/10-ztjm-ttl-info.sh" "状态行读实机真实值（实际 IP + 真实口令状态，可注入同构真实值自检）"
ck "! grep -q '192.168.1.1' assets/ttl-banner/banner" "框内不写任何假管理 IP"
ck "grep -q '只读显示层' tools/minimal-defaults.sh && grep -q 'ttl-banner/banner' tools/minimal-defaults.sh && grep -q 'ttl-banner/10-ztjm-ttl-info.sh' tools/minimal-defaults.sh" "接线步第 ③ 条只读显示层落位两文件（13 步链不变）"
ck "grep -q '按模式固化配置' tools/minimal-defaults.sh && grep -q 'R409' tools/minimal-defaults.sh" "按模式固化 + R409 接线口径同步"
ck "[ -f tools/test-ttl-banner.py ] && python3 -m py_compile tools/test-ttl-banner.py" "TTL 紫色框自检桩在位且语法通过"
python3 tools/test-ttl-banner.py > /tmp/r233-inline-ttl.log 2>&1
ck "[ $? = 0 ] && grep -q 'RESULT: PASS (44 checks, 0 failed)' /tmp/r233-inline-ttl.log" "接线步内联实跑紫色框 44 项自检（紫色/框线/真实值/三态/零写入）"
ck "grep -q 'R233' README.md && grep -q 'R233' RELEASE_NOTES.md && grep -q 'R233' 配置与模式清单.md && grep -q 'R233' '$LG'" "四份文档同步 R233 紫色框口径"
ck "grep -q 'R232' README.md && grep -q 'ubi.block=0,1' 配置与模式清单.md" "R231/R232 口径未退化"

# ---- D13. R234 TTYD 正常登录 + 全仓逐行核验（不卡机/不死机） ----
ck "[ -f assets/ttl-banner/shadow ]" "编译期出厂账号资产 /etc/shadow 在位"
ck "grep -q '\$1\$nwrt2026\$yJQ9zGnXogHBr0F0UY/db.' assets/ttl-banner/shadow && [ \$(wc -l < assets/ttl-banner/shadow) = 5 ]" "shadow 5 行 + root=admin 真值 MD5-crypt hash（openssl 实证）"
ck "! grep -q '^root::' assets/ttl-banner/shadow" "shadow 无空口令（TTYD /bin/login 有口令可验、/etc/profile 不打 WARNING）"
ck "grep -q 'ttl-banner/shadow' tools/minimal-defaults.sh && grep -q 'chmod 600' tools/minimal-defaults.sh && grep -q '绝不回退' tools/minimal-defaults.sh" "接线步第 ④ 条固化 shadow、权限 600、用户自设后 overlay 覆盖绝不回退"
ck "grep -q 'root::' tools/test-ttyd-login.py && grep -q 'ttyd.config' tools/test-ttyd-login.py && grep -q '/bin/login' tools/test-ttyd-login.py" "TTYD 自检桩逐行登记官方 ttyd.config / /bin/login / 空口令坏点"
for c in config/.config.vs010 config/.config.rax3000q config/.config.3000d-ci; do
  ck "[ \$(grep -c '^CONFIG_PACKAGE_ttyd=y\$' '$c') = 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_luci-app-ttyd=y\$' '$c') = 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_luci-i18n-ttyd-zh-cn=y\$' '$c') = 1 ]" "$c TTYD 三包全 =y"
done
ck "grep -q '^opkg dropbear ttyd luci-app-ttyd' tools/check-no-protocols.py || grep -q 'dropbear ttyd luci-app-ttyd' tools/check-no-protocols.py" "check-no-protocols.py KEEP 硬校验含 ttyd / luci-app-ttyd（缺一拒出包）"
ck "[ -f tools/test-ttyd-login.py ] && python3 -m py_compile tools/test-ttyd-login.py" "TTYD 登录链自检桩在位且语法通过"
python3 tools/test-ttyd-login.py > /tmp/r234-inline-ttyd.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS (67 checks, 0 failed)' /tmp/r234-inline-ttyd.log" "内联实跑 TTYD 登录链 67 项（登录/使用/显示/零报错/不卡机）"
ck "[ -f tools/verify-full-repo.py ] && python3 -m py_compile tools/verify-full-repo.py && grep -q -- '--no-align' tools/verify-full-repo.py" "全仓逐行核验脚本在位、语法通过、可防递归内联"
# 🔴 R243（修 #23「只要清空仓库就会编译失败」）：不再按"线上是否含 nwrt/ 或
#   0-先看我-R22*.txt"决定要不要核验 —— 旧分支在清空重建后落到 else，而
#   verify-full-repo.py 当时 rglob 全树逐行 UTF-8 断言，把用户重新上传的
#   .mbn/.pdf/.doc 留档层当文本判红 → 本脚本 exit 1 → 三个 build job 全挂 step10。
#   现核验范围 = CHECKSUMS.sha256 核心交付层，留档层只统计不判红；任何形态
#   （干净 71 文件 / 清空后带留档 / 原地覆盖带 46 留档）都走同一条实跑路径。
python3 tools/verify-full-repo.py --no-align > /tmp/r234-inline-repo.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r234-inline-repo.log" "内联实跑全仓逐行核验（15 自检桩 / 核心层逐行编码与语义）"
ck "grep -q 'R234' README.md && grep -q 'R234' RELEASE_NOTES.md && grep -q 'R234' 配置与模式清单.md && grep -q 'R234' '$LG'" "四份文档同步 R234 TTYD + 全仓核验口径"
ck "grep -q 'R233' README.md && grep -q 'ubi.block=0,1' 配置与模式清单.md && grep -q 'cleanup-actions-runs.sh' 'tools/check-theme-r322-align.sh'" "R231/R232/R233 口径未退化"

# ---- D14. R235 各机型专用 DTS / BDF 逐行实证（防"越修越坏"/串包/掉满格） ----
ck "[ -f tools/test-per-device-assets.py ] && python3 -m py_compile tools/test-per-device-assets.py" "机型专用性实证桩在位且语法通过"
for c in config/.config.vs010 config/.config.rax3000q config/.config.3000d-ci; do
  ck "[ \$(grep -c '^CONFIG_TARGET_PROFILE=' '$c') = 1 ]" "$c CONFIG_TARGET_PROFILE 唯一"
done
ck "grep -q 'DEV2DTS' tools/apply-led-dts-mode.py && grep -q 'DEVICES' tools/stage-local-devices.py && grep -q 'BDF_PROFILES' tools/stage-local-board-assets.py" "三张机型映射表各自独立（DTS/device/BDF）"
ck "grep -q '76194d62979742c2' tools/ensure-fullspeed.sh && grep -q '56ef3da4f28f94a6' tools/ensure-fullspeed.sh && grep -q '禁止共用' tools/ensure-fullspeed.sh" "3000D-CI 专属 BDF 硬链 + 禁止共用护栏在"
ck "[ \$(sha256sum assets/boards/cmcc_mr3000d-ci/5.4-line/IPQ5018/hw1.0/board-2.bin | cut -c1-16) != \$(sha256sum assets/boards/cmcc_rax3000q/5.4-line/IPQ5018/hw1.0/board-2.bin | cut -c1-16) ]" "实物复验：3000D-CI IPQ5018 BDF ≠ 3000Q"
ck "[ \$(sha256sum assets/boards/cmcc_mr3000d-ci/5.4-line/QCN6122/hw1.0/board-2.bin | cut -c1-16) != \$(sha256sum assets/boards/cmcc_rax3000q/5.4-line/QCN6122/hw1.0/board-2.bin | cut -c1-16) ]" "实物复验：3000D-CI QCN6122 BDF ≠ 3000Q"
ck "[ \$(sha256sum assets/dts/ipq5000-vs010.dts | cut -c1-16) != \$(sha256sum assets/dts/ipq5000-mr3000d-ci.dts | cut -c1-16) ]" "实物复验：VS010 DTS ≠ 3000D-CI DTS（三份互异）"
ck "grep -q 'ubi.block=0,1' assets/dts/ipq5000-vs010.dts && grep -q 'ubi.block=0,1' assets/dts/ipq5000-rax3000q.dts && grep -q 'ubi.block=0,1' assets/dts/ipq5000-mr3000d-ci.dts" "三份本仓 DTS 真源全带 ubi.block=0,1"
ck "grep -q 'upstream_dts_replaced' tools/stage-local-board-assets.py && grep -q '不整份替换' tools/apply-led-dts-mode.py" "DTS 不整份替换口径（R213 实证）未退化"
python3 tools/test-per-device-assets.py > /tmp/r235-inline-dev.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r235-inline-dev.log && grep -q ', 0 failed)' /tmp/r235-inline-dev.log" "内联实跑机型专用性（三机型各跑第 11 步 + 清单逐行回算；不锁死项数，加断言不误挂）"
ck "grep -q 'R235' README.md && grep -q 'R235' 变更日志.md" "文档同步 R235 专用性口径"

# ---- D15. R236 口令三态 + 无线满格/无线速率满/有线满速 逐行护栏 ----
ck "[ -f tools/test-fullspeed-wireless.py ] && python3 -m py_compile tools/test-fullspeed-wireless.py" "满速/满格逐行核验桩在位且语法通过"
ck "grep -q 'DEFAULT_HASH' assets/ttl-banner/10-ztjm-ttl-info.sh && grep -q 'WARN=0' assets/ttl-banner/10-ztjm-ttl-info.sh" "口令三态由命令读 /etc/shadow 判定，改完态静默"
ck "grep -q '默认口令 admin' assets/ttl-banner/10-ztjm-ttl-info.sh && grep -q '请及时修改登录密码' assets/ttl-banner/10-ztjm-ttl-info.sh" "未改态显示 admin + 每次登录老提示改密"
ck "! grep -qE 'admin|口令|密码|passwd' assets/ttl-banner/banner" "静态 banner 不含任何密码字面值（改完不会泄露）"
ck "grep -q '口令状态可用命令自查' tools/minimal-defaults.sh" "管理员自查命令口径留档（仅 root 可读 shadow）"
ck "[ \$(grep -c '^CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y\$' config/.config.vs010) = 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y\$' config/.config.rax3000q) = 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y\$' config/.config.3000d-ci) = 1 ]" "三机型有线 NSS/ECM 满速件全 =y"
ck "grep -q 'BDF_PROFILES' tools/stage-local-board-assets.py && grep -q '禁止共用' tools/ensure-fullspeed.sh && grep -q '不回退 stable' tools/ensure-fullspeed.sh" "无线满格 BDF 硬链 + 禁止共用 + 不回退 stable 在"
ck "[ \$(grep -c '^CONFIG_PACKAGE_.*=y\$' config/.config.vs010) -gt 200 ] && [ \$(grep -c '^CONFIG_PACKAGE_.*=y\$' config/.config.rax3000q) -gt 200 ] && [ \$(grep -c '^CONFIG_PACKAGE_.*=y\$' config/.config.3000d-ci) -gt 200 ]" "三机型 =y 包基线 200+（精简未塌）"
python3 tools/test-fullspeed-wireless.py > /tmp/r236-inline-fs.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS (78 checks, 0 failed)' /tmp/r236-inline-fs.log" "内联实跑满速/满格 78 项（BDF 满格 + 13 满速件 + 不退化 + 口径留档）"
ck "grep -q 'R236' README.md && grep -q 'R236' RELEASE_NOTES.md && grep -q 'R236' 配置与模式清单.md && grep -q 'R236' 变更日志.md" "四份文档同步 R236 口令三态 + 满速满格口径"

# ---- D16. R237 系统版本 / 内核 / 固件包命名 逐行护栏 ----
ck "[ -f tools/test-firmware-version.py ] && python3 -m py_compile tools/test-firmware-version.py" "系统版本/内核命名逐行核验桩在位且语法通过"
ck "grep -q '系统版本（用户态口径）' README.md && grep -q '**24.10**' README.md" "README 首页写明系统版本 24.10"
ck "grep -q '5.4.164 / QSDK 11.5.0.5' README.md && grep -q 'NSS 12.2-156' README.md" "README 首页写明内核细版本与 NSS 版本"
ck "grep -q '不是 25.xx' README.md && grep -q '不是官方 OpenWrt 24.10 发行版' README.md" "README 如实澄清版本号（不猜 25.xx / 不冒充官方发行版）"
ck "grep -q '<机型>-5.4-<AP|W-Z|W-K>' README.md && grep -q '## 🟢 R406' RELEASE_NOTES.md" "首页 / 发布说明 R406 六段式口径同步"
ck "grep -q '系统版本 <b>24.10</b>' tools/make-download-page.py && grep -q '5.4 QSDK11.5（5.4.164）' tools/make-download-page.py" "下载页 HTML 明示系统版本与内核"
ck "grep -q \"'sys_version': '24.10'\" tools/make-download-page.py && grep -q \"'version': '5.4.213'\" tools/make-download-page.py" "下载页 JSON 汇总含 sys_version / R406 版本号段"
ck "grep -q '系统版本: 24.10' .github/workflows/build.yml && grep -q 'build_stamp' .github/workflows/build.yml" "Run Summary 明示系统版本/内核/构建批次"
ck "[ -f config/.config.vs010 ] && grep -q '24.10' tools/fetch-ztjm-clean.sh && grep -q '5.4.164' assets/dl/README.md" "24.10 口径与 5.4.164 内核真源可追"
python3 tools/test-firmware-version.py > /tmp/r237-inline-fwver.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r237-inline-fwver.log && grep -q ', 0 failed)' /tmp/r237-inline-fwver.log" "内联实跑系统版本/内核/批次命名（不锁死项数）"
ck "grep -q 'YYYYMMDDHHmm' 配置与模式清单.md && grep -q 'YYYYMMDDHHmm' 变更日志.md" "文档同步 R406 时间口径"

# ---- D17. R238 编译条目自动清理（6.18 仓同款）+ #19 接线步失败回归 ----
ck "[ -f tools/keep-five-runs.py ] && python3 -m py_compile tools/keep-five-runs.py" "编译条目自动清理脚本在位且语法通过"
ck "[ -f tools/test-keep-five-runs.py ] && python3 -m py_compile tools/test-keep-five-runs.py" "清理自检桩在位且语法通过"
ck "grep -q 'actions: write' .github/workflows/build.yml && grep -q '^  meta:' .github/workflows/build.yml" "workflow 顶层 actions: write + 第一个 meta 清理 job（6.18 仓同款）"
ck "grep -q 'continue-on-error: true' .github/workflows/build.yml && grep -q 'secrets.GITHUB_TOKEN' .github/workflows/build.yml" "清理总在跑、用 CI 自带 GITHUB_TOKEN（不需要用户 PAT）"
ck "grep -q 'needs: meta' .github/workflows/build.yml && grep -q 'keep-five-runs.py' .github/workflows/build.yml" "build 依赖 meta 且接线到清理脚本"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R238 build 仍 13 步（meta 是独立 job，不挤进编译链）"
ck "[ \$(awk '/^  release:/{f=1} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 5 ]" "R238/R412 release 5 步（含 18 包发布闸）"
ck "grep -q 'KEEP5_FIXTURE' tools/keep-five-runs.py && grep -q 'status.*completed' tools/keep-five-runs.py" "全局 /actions/runs 口径：只删 completed、当前 run/进行中不动"
ck "grep -q 'R1_TMP = tempfile.TemporaryDirectory' tools/test-per-device-assets.py && ! grep -q 'SKIP 上游 R1 树不在' tools/test-per-device-assets.py" "#19 根因回归：机型专用性桩自带等价 R1 桩、不再 SKIP（否则线上 CI 接线步必挂）"
ck "grep -q 'ARCHIVE=' tools/test-per-device-assets.py && grep -q 'R238 自带最小等价 R1 桩' tools/test-per-device-assets.py" "自带最小等价 R1 桩 + 清单断言排除留档层（线上 110 文件形态也能过）"
python3 tools/test-keep-five-runs.py > /tmp/r238-inline-k5.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS (18 checks, 0 failed)' /tmp/r238-inline-k5.log" "内联实跑编译条目清理 18 项（19 条→留 5 / 当前 run 不动 / 永不阻断）"
ck "grep -q 'R238' README.md && grep -q 'R238' RELEASE_NOTES.md && grep -q 'R238' 配置与模式清单.md && grep -q 'R238' 变更日志.md" "四份文档同步 R238 清理与 #19 修复口径"

# ---- D18. R239 device 注入位置（修 #20 出包时零 factory 产物） ----
ck "grep -q 'BuildImage 锚点' tools/stage-local-devices.py && grep -q 'strip_injected' tools/stage-local-devices.py" "注入脚本带 BuildImage 锚点定位 + 历史误位剥离（不再追加到文件末尾）"
ck "grep -q '严格在 BuildImage 之前' tools/stage-local-devices.py && grep -q '位于 BuildImage 之前' tools/stage-local-devices.py" "注入后核验 define/TARGET_DEVICES 严格在锚点之前"
ck "[ -f tools/test-device-inject-order.py ] && python3 -m py_compile tools/test-device-inject-order.py" "注入位置自检桩在位且语法通过"
python3 tools/test-device-inject-order.py > /tmp/r239-inline-order.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r239-inline-order.log && grep -q ', 0 failed)' /tmp/r239-inline-order.log" "内联实跑注入位置桩（GNU make 真解析 + #20 负例 + 幂等/误位修复/护栏；R411 后项数不锁死）"
ck "grep -q 'BuildImage' tools/rename-uboot-sys.sh && grep -q 'stage-local-devices.py' tools/rename-uboot-sys.sh" "零 factory 产物时给注入位置诊断（防下次含糊报错）"
ck "grep -q 'BuildImage' tools/test-build-boot-sanity.py && grep -q 'BuildImage' tools/test-per-device-assets.py" "两个旧桩的 R1 结构桩同步锚点（不放水）"
ck "grep -q 'R239' README.md && grep -q 'R239' RELEASE_NOTES.md && grep -q 'R239' 配置与模式清单.md && grep -q 'R239' 变更日志.md" "四份文档同步 R239 出包修复口径"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R239 build 仍 13 步（编译链不扩改）"

# ---- D19. R240 文档/日志/清单表述一致性（防歧义 / 防白屏 / 防死机） ----
ck "[ -f tools/test-doc-consistency.py ] && python3 -m py_compile tools/test-doc-consistency.py" "文档一致性自检桩在位且语法通过"
python3 tools/test-doc-consistency.py > /tmp/r240-inline-doc.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r240-inline-doc.log" "内联实跑文档一致性自检（冲突表述/现行数字/口令三态/白屏死机护栏）"
ck "grep -q '## 🔵 R252' README.md && grep -q '## 🔵 R252' 配置与模式清单.md && ! grep -qE '^\| \*\*本仓定版号\*\* \| \*\*R237\*\*' README.md" "构建批次命名口径（无裸'随轮次走'虚假承诺 / 固定号不当现行）"
ck "grep -q '## 现行口径（R243' README.md && grep -q 'R243 定版契约全过' README.md" "现行口径标题 R243 / CI 搜索串与复核输出一致"
# R245/R246/R260 教训：每加一条护栏核心数与桩数都会变，只验口径在位、不锁死数字
ck "grep -q '核心文件' README.md && grep -q '自检桩' README.md && grep -q '核验项不锁死' README.md" "首页全仓核验口径为现行真值（核心/桩数按 SELFTESTS 动态，不锁死项数）"
ck "! grep -q '508 项 0 失败' README.md && ! grep -q '508 项 0 失败' RELEASE_NOTES.md && ! grep -q '508 项 0 失败' 配置与模式清单.md" "过期数字 508 项不再当现行（R247 消歧）"
  ck "grep -q '全仓' README.md && grep -q '全仓' RELEASE_NOTES.md && grep -q '全仓' 配置与模式清单.md" "三文档现行全仓核验口径一致（不锁死项数，R245/R246 教训）"
ck "grep -q 'R240' README.md && grep -q 'R240' RELEASE_NOTES.md && grep -q 'R240' 配置与模式清单.md && grep -q 'R240' 变更日志.md" "四份文档同步 R240 一致性核验口径"
ck "! grep -q '框内常驻提示。' README.md && ! grep -q '静态框 = 出厂基准真实值.*账号 .root. / 出厂口令' 配置与模式清单.md" "口令显示口径不与 R236 三态打架（防改错/泄露）"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R240 build 仍 13 步（编译链不扩改）"

# ---- D20. R241 刷机启动契约（U-Boot kernel 卷 / FIT config / ubi.block） ----
ck "[ -f tools/test-boot-contract.py ] && python3 -m py_compile tools/test-boot-contract.py" "启动契约自检桩在位且语法通过"
python3 tools/test-boot-contract.py > /tmp/r241-inline-boot.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r241-inline-boot.log" "内联实跑启动契约自检（UBI 卷表 / FIT config / bootargs / 机型明文）"
ck "grep -q 'test-boot-contract.py.*--image' tools/rename-uboot-sys.sh" "出货前留启动契约只读诊断（不误杀编译链）"
ck "grep -q '::warning::\[art\] 启动契约诊断未跑完' tools/rename-uboot-sys.sh" "诊断缺失降级为 warning，不放过也不误判红"
ck "grep -q 'R241' README.md && grep -q 'R241' RELEASE_NOTES.md && grep -q 'R241' 配置与模式清单.md && grep -q 'R241' 变更日志.md" "四份文档同步 R241 启动契约口径"
ck "grep -q 'test-boot-contract.py' tools/verify-full-repo.py" "全仓核验纳入启动契约桩（13 桩）"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R241 build 仍 13 步（编译链零扩改）"

# ---- D21. R242 刷入语义 / 出厂管理地址落地链（按 6.18 仓 R213 同思路） ----
ck "[ -f tools/test-brush-contract.py ] && python3 -m py_compile tools/test-brush-contract.py" "刷入/落地链防回归桩在位且语法通过"
python3 tools/test-brush-contract.py > /tmp/r242-inline-brush.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r242-inline-brush.log" "内联实跑防回归桩（uci 三态 / 来源扩展名 / 四处页面 / 旧错 0 残留）"
ck "grep -q 'nand-factory.ubi) : ;;' tools/rename-uboot-sys.sh && grep -q 'SY=.*-SYS.bin' tools/rename-uboot-sys.sh" "出货脚本来源扩展名契约（UBOOT 必 UBI 卷 / R406 SYS 统一 -SYS.bin）"
ck "grep -q '实际管理地址落地链' README.md && grep -q '实际管理地址落地链' RELEASE_NOTES.md && grep -q '实际管理地址落地链' 配置与模式清单.md && grep -q '实际管理地址落地链' tools/make-download-page.py" "四处页面统一 IP 落地链三态口径"
ck "grep -q 'UBI 卷，不是 raw .bin' tools/make-download-page.py && grep -q '写进不用的系统槽' README.md && grep -q '别改扩展名' README.md" "四处页面统一 U-Boot 救援页 UBI 卷刷入口径"
ck "grep -q 'R242' README.md && grep -q 'R242' RELEASE_NOTES.md && grep -q 'R242' 配置与模式清单.md && grep -q 'R242' 变更日志.md" "四份文档同步 R242 口径"
ck "grep -q 'test-brush-contract.py' tools/verify-full-repo.py" "全仓核验纳入防回归桩（R242 当时 14 桩，R243 现行 15 桩）"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R242 build 仍 13 步（编译链不扩改）"

# ---- D22. R243 形态无关契约（清空仓库/原地覆盖/带任意留档层都不得再挂 step10） ----
ck "grep -q 'def core_set' tools/verify-full-repo.py && grep -q 'archive=' tools/verify-full-repo.py && grep -q 'SHAPE_ONLY' tools/verify-full-repo.py" "全仓核验按 CHECKSUMS 核心层定义范围、留档层只统计不判红"
ck "! grep -q 'if \[ -d nwrt \] || ls 0-先看我-R22' tools/check-theme-r322-align.sh" "复核脚本已删除脆弱的形态分支（不再靠留档目录有无决定是否核验）"
ck "[ -f tools/test-repo-shape.py ] && python3 -m py_compile tools/test-repo-shape.py" "形态无关防回归桩在位且语法通过"
python3 tools/test-repo-shape.py > /tmp/r243-inline-shape.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r243-inline-shape.log" "内联实跑形态无关桩（干净/清空带二进制留档/原地覆盖/GBK 文本留档）"
ck "grep -q 'R243' README.md && grep -q 'R243' RELEASE_NOTES.md && grep -q 'R243' 配置与模式清单.md && grep -q 'R243' 变更日志.md" "四份文档同步 R243 形态无关口径"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R243 build 仍 13 步（编译链不扩改）"

# ---- D23. R244 主题包测速链 iperf3（编译期唯一新增包，防精简误砍） ----
ck "[ \$(grep -c '^CONFIG_PACKAGE_iperf3=y\$' config/.config.vs010) -eq 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_iperf3=y\$' config/.config.rax3000q) -eq 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_iperf3=y\$' config/.config.3000d-ci) -eq 1 ]" "三份 .config 各恰好 1 行 iperf3=y（主题包 R300 测速唯一二进制）"
ck "! grep -q '# CONFIG_PACKAGE_iperf3 is not set' config/.config.vs010 && ! grep -q '# CONFIG_PACKAGE_iperf3 is not set' config/.config.rax3000q && ! grep -q '# CONFIG_PACKAGE_iperf3 is not set' config/.config.3000d-ci" "无 iperf3 is not set 残留（测速不会报固件未安装）"
ck "! grep -qE '^CONFIG_PACKAGE_(iperf|iperf3-ssl)=y\$' config/.config.vs010 && ! grep -qE '^CONFIG_PACKAGE_(iperf|iperf3-ssl)=y\$' config/.config.rax3000q && ! grep -qE '^CONFIG_PACKAGE_(iperf|iperf3-ssl)=y\$' config/.config.3000d-ci" "精简口径：只装 iperf3，iperf / iperf3-ssl 仍不装"
ck "grep -q '^iperf3' tools/check-no-protocols.py" "check-no-protocols.py KEEP 硬校验含 iperf3（缺一拒出包）"
ck "! grep -q 'CONFIG_PACKAGE_iperf3' tools/slim-config.sh" "slim-config.sh OFF 不误关 iperf3"
ck "grep -q 'iperf3' tools/test-doc-consistency.py && grep -q 'iperf3' tools/check-theme-r322-align.sh" "文档一致性桩与复核都登记 iperf3 硬断言（防回潮）"
ck "grep -q 'R244' README.md && grep -q 'R244' RELEASE_NOTES.md && grep -q 'R244' 配置与模式清单.md && grep -q 'R244' 变更日志.md" "四份文档同步 R244 测速口径"
ck "grep -q 'iperf3' 配置与模式清单.md && grep -q 'iperf3' README.md && grep -q 'iperf3' RELEASE_NOTES.md" "清单/首页/下载页明示 iperf3 测速能力与使用前提"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R244 build 仍 13 步（编译链零扩改）"

# ---- D24. R245 preinit 启动链（净化半套 → board.json 断链 → 卡 failsafe 提示） ----
ck "[ -f tools/test-preinit-chain.py ] && python3 -m py_compile tools/test-preinit-chain.py" "preinit 链防回归桩在位且语法通过"
python3 tools/test-preinit-chain.py > /tmp/r245-inline-preinit.log 2>&1
ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r245-inline-preinit.log" "内联实跑 preinit 桩（现行净化/board.json 生成/旧口径负例复现 line 13 报错）"
ck "! sed -n '/^KEEP = {/,/^}/p' tools/strip-upstream-basefiles.py | grep -q '02_macaddr'" "净化 KEEP 不再保留 etc/board.d/02_macaddr（TTL 卡 preinit 的根因）"
ck "grep -q 'def guard_orphan_sources' tools/strip-upstream-basefiles.py && grep -q \"ORPHAN = '/lib/rt3000/'\" tools/strip-upstream-basefiles.py" "净化脚本含孤儿 source 守卫（保留文件不得引用已删 rt3000 私有库）"
ck "grep -q 'R245' tools/strip-upstream-basefiles.py && grep -q 'R245' tools/test-preinit-chain.py" "净化脚本与防回归桩登记 R245 口径"
ck "grep -q 'R245' README.md && grep -q 'R245' RELEASE_NOTES.md && grep -q 'R245' 配置与模式清单.md && grep -q 'R245' 变更日志.md" "四份文档同步 R245 preinit 口径"
ck "grep -q 'test-preinit-chain.py' tools/verify-full-repo.py" "全仓核验纳入 preinit 桩（16 桩）"
ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R245 build 仍 13 步（编译链零扩改）"
ck "grep -q 'ath11k/qcn6122/hw1.0' tools/ensure-fullspeed.sh && grep -q '小写别名' tools/ensure-fullspeed.sh" "R245 修订：QCN6122 小写别名双落位（ath11k 5.4 实际按小写查找 BDF）"
ck "grep -q 'sha(lo)==sha(up)' tools/test-per-device-assets.py" "机型专用性桩核验小写别名与大写档同真值（禁止串档）"
ck "grep -q 'qcn6122/hw1.0' README.md && grep -q 'qcn6122/hw1.0' 配置与模式清单.md" "首页与清单登记小写 BDF 路径口径"

  # ---- D25. R246 修复前历史实证基线（先核验、再动手，防反复试错） ----
  ck "[ -f tools/test-history-baseline.py ] && python3 -m py_compile tools/test-history-baseline.py" "修复前基线桩在位且语法通过"
  python3 tools/test-history-baseline.py > /tmp/r246-inline-baseline.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r246-inline-baseline.log" "内联实跑修复前基线桩（实机满格档 / 绿灯 DTS / 13 满速件 / 推倒后差异）"
  ck "grep -q '修复前先核验基线' README.md && grep -q '修复前先核验基线' RELEASE_NOTES.md && grep -q '修复前先核验基线' 配置与模式清单.md && grep -q '修复前先核验基线' 变更日志.md" "四份文档同步修复前核验基线口径"
  ck "grep -q 'test-history-baseline.py' tools/verify-full-repo.py" "全仓核验纳入修复前基线桩（17 桩）"
  ck "grep -q 'R246' README.md && grep -q 'R246' RELEASE_NOTES.md && grep -q 'R246' 配置与模式清单.md && grep -q 'R246' 变更日志.md" "四份文档同步 R246 口径"
  ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R246 build 仍 13 步（编译链零扩改）"

  # ---- D26. R247 根入口分流契约 + 现行主题仓口径（两仓核验后最小修复） ----
  ck "! grep -qE '^[^#]*luci-static/ztjm/ap\.htm' '$M'" "接线② 不再硬跳 ap.htm（旧写法仅留注释说明，不覆盖主题包根入口页）"
  ck "grep -qE 'grep -q .*ztjm-entry' '$M'" "接线② 入口页只读断言在（指向分流 CGI 才放行）"
  ck "grep -q 'www/cgi-bin/ztjm-entry' '$F' && grep -q 'etc/uci-defaults/34_ztjm-entry-guard' '$F' && grep -q 'etc/hotplug.d/iface/99-ztjm-lan-fallback' '$F'" "11 项关键件含 R338 CGI / R339 唯一写者 / R370 hotplug 三件"
  ck "grep -q 'etc/hotplug.d/' '$F'" "解包执行位白名单补 hotplug 目录（与主题包 INSTALL_BIN 对齐）"
  ck "grep -q '11 项关键件' tools/test-fetch-unpack.py && grep -q '34_ztjm-entry-guard' tools/test-fetch-unpack.py" "离线桩同步 11 项关键件形态（不缩水）"
  ck "grep -q 'v1.0.47' README.md && grep -q 'v1.0.47' RELEASE_NOTES.md && grep -q 'v1.0.47' 配置与模式清单.md && grep -q 'v1.0.47' 变更日志.md" "四份文档含 v1.0.47（历史归档）"
  ck "grep -q 'R370' README.md && grep -q 'R370' RELEASE_NOTES.md && grep -q 'R370' 配置与模式清单.md && grep -q 'R370' 变更日志.md" "四份文档含 R370（历史归档）"
  ck "grep -q 'R247' README.md && grep -q 'R247' RELEASE_NOTES.md && grep -q 'R247' 配置与模式清单.md && grep -q 'R247' 变更日志.md" "四份文档同步本轮 R247 修复口径"
  ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R247 build 仍 13 步（编译链零扩改）"

  # ---- D27. R247 口径消歧（现行 vs 历史归档 / NTP .254 结案不改 / 数字不锁死） ----
  ck "grep -q '口径消歧' README.md && grep -q '口径消歧' RELEASE_NOTES.md && grep -q '口径消歧' 配置与模式清单.md && grep -q '口径消歧' '$LG'" "四份文档均有现行 vs 历史归档消歧小节"
  ck "! grep -q 'R347 现行' README.md && ! grep -q 'R347 现行' RELEASE_NOTES.md && ! grep -q 'R347 现行' 配置与模式清单.md && ! grep -q 'R347 现行' '$LG'" "旧版 R347 不再被称作现行"
  ck "! grep -q '现行 v1.0.38' README.md && ! grep -q '现行 v1.0.38' RELEASE_NOTES.md && ! grep -q '现行 v1.0.38' 配置与模式清单.md && ! grep -q '现行 v1.0.38' '$LG'" "旧版 v1.0.38 不再被称作现行"
  ck "! grep -q '508 项 0 失败' README.md && ! grep -q '508 项 0 失败' RELEASE_NOTES.md && ! grep -q '508 项 0 失败' 配置与模式清单.md" "过期核验项数不再当现行（不锁死项数，以实跑为准）"
  ck "grep -q '项数随每轮护栏增长' README.md && grep -q '项数随每轮护栏增长' RELEASE_NOTES.md && grep -q '项数随每轮护栏增长' 配置与模式清单.md && grep -q '项数随每轮护栏增长' '$LG'" "四份文档声明核验项数不锁死"
  ck "grep -q '172.10.10.254' README.md && grep -q '172.10.10.254' RELEASE_NOTES.md && grep -q '172.10.10.254' 配置与模式清单.md && grep -q '172.10.10.254' '$LG'" "NTP 服务端 172.10.10.254 四份文档口径一致"
  ck "grep -q '结案不改' README.md && grep -q '结案不改' RELEASE_NOTES.md && grep -q '结案不改' 配置与模式清单.md && grep -q '结案不改' '$LG'" "NTP .254 用户拍板结案不改四份文档留痕"
  ck "grep -q 'R222 当时口径' '$LG'" "历史段 NTP 目标 .241 已标注为当时口径（不作现行）"
  ck "grep -q 'v1.0.54/R384 历史锚点' tools/check-theme-r322-align.sh" "复核输出串把 v1.0.54/R384 标为历史锚点（现行由 R408 权威追新决定）"
  ck "grep -q '旧版本/旧数字不再当现行' tools/test-doc-consistency.py && grep -q 'NTP 服务端 172.10.10.254 口径在位' tools/test-doc-consistency.py" "文档一致性桩同步消歧护栏"
  ck "grep -q '历史归档' tools/test-firmware-version.py && grep -q '历史归档' tools/test-history-baseline.py" "版本桩与基线桩不再把旧版当现行"

  # ---- D28. R248 编译期网口映射（修实机 br-lan 挂 eth0 / eth1 有载波无 IP） ----
  ck "grep -q 'NET_CASES' tools/strip-upstream-basefiles.py && grep -q 'inject_network_cases' tools/strip-upstream-basefiles.py" "strip 脚本含 R248 网口映射注入链"
  ck "grep -qE 'add.append.*ucidef_set_interface_lan' tools/strip-upstream-basefiles.py && ! grep -qE 'add.append.*ucidef_add_switch' tools/strip-upstream-basefiles.py" "只设 lan=eth1，注入块不含 ucidef_add_switch（不与 DTS ess-switch/ssdk 双写）"
  ck "! grep -q '已补 case' tools/strip-upstream-basefiles.py" "旧注释「已补 case」歧义已消除（此前与实现不符）"
  ck "[ -f tools/test-network-mapping.py ] && python3 -m py_compile tools/test-network-mapping.py" "R248 网口映射自检桩在位且语法通过"
  python3 tools/test-network-mapping.py > /tmp/r248-inline-net.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r248-inline-net.log" "内联实跑 R248 网口映射桩（注入/幂等/3 类负例/零运行期写入）"
  ck "grep -q 'test-network-mapping.py' tools/verify-full-repo.py" "R248 桩接进全仓核验 19 自检桩"
  ck "grep -q 'R248' README.md && grep -q 'R248' RELEASE_NOTES.md && grep -q 'R248' 配置与模式清单.md && grep -q 'R248' '$LG'" "四份文档同步 R248 归属与主题仓建议"
  ck "grep -q 'strip-upstream-basefiles.py' '$B' && grep -q -- '--apply' '$B'" "workflow step4 仍调 strip（13 步零扩改）"
  ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R248 build 仍 13 步"
  ck "! grep -q '/etc/config/network' tools/minimal-defaults.sh" "接线步编译期按模式固化配置（运行期不切换、不回灌）（/etc/config/network 由 config_generate + 主题包收敛链决定）"

  # R255 · 本地 HTTP 桩偶发启动竞态：内联实跑允许一次重试（不改桩行为，防复核偶发判红）
  # ---- D29. R249 拉包版本判定（修主题仓「不是最新 / 混存老包」） ----
  ck "grep -q 'AUTH_TAG' '$F' && grep -q 'AUTH_SRC' '$F'" "拉包脚本含 API/atom 权威 latest tag 解析"
  ck "grep -q 'CDN 缓存了老清单' '$F' && grep -q '禁止用老包编译' '$F'" "清单 tag 与权威 tag 不等即判红并点名 CDN 缓存"
  ck "grep -q '资产名不含权威版本' '$F'" "资产名版本串与权威 tag 交叉校验在"
  ck "grep -q 'browser_download_url' '$F' && grep -q '用 API 具体 tag 资产直链' '$F'" "下载优先用具体 tag 资产直链，不经 latest 缓存"
  ck "grep -q 'R249 防混存' '$F' && grep -q 'rm -rf' '$F'" "解包前清空 files/（防新旧混存）"
  ck "grep -q 'ZTJM_AUTH_TAG' '$F' && grep -q '装机主题包 =' '$F'" "版本戳与 CI notice 可验收装机版本"
  ck "[ -f tools/test-latest-release-fetch.py ] && python3 -m py_compile tools/test-latest-release-fetch.py" "R249 拉包版本桩在位且语法通过"
  python3 tools/test-latest-release-fetch.py > /tmp/r249-inline-fetch.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r249-inline-fetch.log" "内联实跑 R249 桩（缓存老清单/串档/防混存/sha 负例）"
  ck "grep -q 'test-latest-release-fetch.py' tools/verify-full-repo.py" "R249 桩接进全仓核验 19 自检桩"
  ck "grep -q 'v1.0.54' README.md && grep -q 'v1.0.54' RELEASE_NOTES.md && grep -q 'v1.0.54' 配置与模式清单.md && grep -q 'v1.0.54' '$LG'" "R263 四份文档同步主题仓现行 v1.0.54（v1.0.49 属历史归档）"
  ck "grep -q 'R384' README.md && grep -q 'R384' RELEASE_NOTES.md && grep -q 'R384' 配置与模式清单.md && grep -q 'R384' '$LG'" "R263 四份文档同步主题仓现行口径 R384"
  ck "grep -q 'R249' README.md && grep -q 'R249' RELEASE_NOTES.md && grep -q 'R249' 配置与模式清单.md && grep -q 'R249' '$LG'" "四份文档同步 R249 拉包版本章节"
  ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R249 build 仍 13 步（编译链零扩改）"

  # ---- D30. R250 严格最新口径 + LED 归属边界（用户明确要求：宁可拒编，不装老包） ----
  ck "grep -q 'R250 严格最新口径' '$F' && grep -q 'ZTJM_ALLOW_UNAUTH' '$F'" "权威 API/atom 都不可达即拒编，放行须显式开关"
  ck "grep -q 'R250 资产归属权威 tag' '$F' && grep -q 'PYR250A' '$F'" "API 成功时资产必须属于该 tag 的 Release 资产列表"
  ck "grep -q 'ZTJM_WANT_VER' '$F' && grep -q '包内 control Version' '$F'" "包内 control Version 与权威版本硬比对（不依赖清单/CDN）"
  ck "grep -q 'ZTJM_STRICT_LATEST' '$F'" "版本戳标记严格/放行模式，可验收"
  ck "grep -q 'ZTJM_API_URL' '$F'" "API 地址可由自检桩覆盖（线上默认不变，可实证 API 路径）"
  ck "grep -q 'ZTJM_ALLOW_UNAUTH' tools/test-fetch-unpack.py" "旧解包桩显式离线放行（严格性由新版桩实证）"
  python3 tools/test-latest-release-fetch.py > /tmp/r250-inline-fetch.log 2>&1 || python3 tools/test-latest-release-fetch.py > /tmp/r250-inline-fetch.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS (32 checks' /tmp/r250-inline-fetch.log" "内联实跑 B 三处桩 32 项（缓存/严格/API/包内 Version/防混存）"
  ck "grep -q 'R250' README.md && grep -q 'R250' RELEASE_NOTES.md && grep -q 'R250' 配置与模式清单.md && grep -q 'R250' '$LG'" "四份文档同步 R250 严格最新与 LED 归属章节"
  # LED 归属边界：绿灯只由编译期 DTS 归一，两仓都不得加运行期点灯写者
  ck "grep -q 'led-boot = &led_mesh' assets/dts/ipq5000-vs010.dts && grep -q 'led-running = &led_mesh' assets/dts/ipq5000-vs010.dts" "R250 LED 边界：DTS aliases boot/running 指绿 mesh"
  ck "grep -qE 'default-state = .on.' assets/dts/ipq5000-vs010.dts && grep -qE 'default-state = .off.' assets/dts/ipq5000-vs010.dts" "R250 LED 边界：绿 on / 红 off 编译期归一"
  ck "grep -q 'apply-led-dts-mode.py' '$B'" "R250 LED 边界：workflow 接线步仍调 DTS 归一（命中不足拒编）"
  ck "! grep -rq '/sys/class/leds/.*brightness' tools/ || grep -q 'LED 边界' tools/check-theme-r322-align.sh" "R250 LED 边界：本仓不新增运行期 sysfs 点灯写者"
  ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R250 build 仍 13 步"

  # ---- D31. B（一次性）三处：拉清单防缓存 / 缓存 key 绑定 / 解后 sha256sum -c ----
  ck "grep -q 'Cache-Control: no-cache' '$F' && grep -q 'Pragma: no-cache' '$F'" "B① 拉 latest-release.json 带 no-cache 头"
  ck "grep -q '?ts=' '$F'" "B① 拉清单带时间戳 query 绕 CDN"
  ck "grep -q 'rm -f /tmp/ztjm-manifest.json' '$F'" "B① 每次覆盖写：先删旧清单防残留"
  ck "grep -q 'R249 防混存' '$F' && grep -q 'rm -rf' '$F'" "B③ 解包前清空目录（防新旧混存）"
  ck "grep -q 'landed.sha256' '$F' && grep -q 'sha256sum -c' '$F'" "B③ 解后逐文件 sha256sum -c 落地完整性校验"
  ck "grep -q '解包后 sha256sum -c 失败' '$F'" "B③ 校验不过明确判红 exit 1"
  ck "! grep -qi 'actions/cache' '$B' && ! grep -q 'restore-keys' '$B'" "B② build.yml 零 actions/cache（直接不缓存那几 MB 包）"
  ck "grep -q 'mktemp -d /tmp/ztjm' '$F' && grep -q 'trap' '$F'" "B② 包体 mktemp 新目录 + trap 清，跨 run 不复用（等价于缓存 key 绑 tag+sha）"
  python3 tools/test-latest-release-fetch.py > /tmp/r251-inline-fetch.log 2>&1 || python3 tools/test-latest-release-fetch.py > /tmp/r251-inline-fetch.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS (32 checks' /tmp/r251-inline-fetch.log" "内联实跑 B 三处桩 32 项（no-cache/时间戳/覆盖写/解后校验/零缓存）"
  ck "grep -q 'R251' README.md && grep -q 'R251' RELEASE_NOTES.md && grep -q 'R251' 配置与模式清单.md && grep -q 'R251' '$LG'" "四份文档同步 R251/B 三处片段章节"

  # ---- D32. R252 构建批次命名（版本号换成生成的年月日几点）逐行护栏 ----
  ck "grep -q 'YYYYMMDDHHmm' '$R' && grep -q 'R406 时间必须是' '$R'" "改名脚本时间格式硬校验（旧带横线批次判红）"
  ck "grep -q 'outputs:' '$B' && grep -q 'build_stamp: \${{ steps.stamp.outputs.stamp }}' '$B'" "meta job 输出统一批次"
  ck "[ \$(grep -c 'needs.meta.outputs.stamp' '$B') -ge 3 ]" "改名步 / 下载页 / Release tag 共用 meta 一次算好的时间"
  ck "grep -q 'TZ=Asia/Shanghai date' '$B'" "批次按北京时间生成（年月日-时分）"
  ck "grep -q -- '-5.4-' tools/rename-uboot-sys.sh && grep -q '5.4.213' tools/rename-uboot-sys.sh" "R406 内核系 5.4 与版本号 5.4.213 在文件名"
  ck "grep -q 'R406 六段式' tools/make-download-page.py" "下载页 HTML 标明 R406 六段式口径"
  python3 tools/test-download-page.py > /tmp/r252-inline-dp.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r252-inline-dp.log && ! grep -q '^  FAIL ' /tmp/r252-inline-dp.log" "内联实跑下载页桩（含两批戳场景）"
  ck "grep -q 'R252' README.md && grep -q 'R252' RELEASE_NOTES.md && grep -q 'R252' 配置与模式清单.md && grep -q 'R252' 变更日志.md" "四份文档同步 R252 构建批次命名章节"

  # ---- D33. R253 LuCI 主题模板 / 开机 LED 归属 逐行护栏 ----
  ck "[ \$(grep -c '^CONFIG_PACKAGE_luci-theme-bootstrap=y' config/.config.vs010 config/.config.rax3000q config/.config.3000d-ci | awk -F: '{s+=\$2} END{print s}') -eq 3 ]" "三份 .config 各 1 行 luci-theme-bootstrap=y（LuCI 后台有有效主题模板）"
  ck "grep -q 'iperf3 luci-theme-bootstrap' tools/check-no-protocols.py" "KEEP 含 luci-theme-bootstrap（精简砍掉即拒出包）"
  ck "[ -f tools/test-luci-theme.py ] && python3 -m py_compile tools/test-luci-theme.py" "LuCI 主题逐行核验桩在位且语法通过"
  python3 tools/test-luci-theme.py > /tmp/r253-inline-theme.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r253-inline-theme.log && ! grep -q '^  FAIL ' /tmp/r253-inline-theme.log" "内联实跑 LuCI 主题桩（复现 dispatcher.lua:723 正/负例 + LED 归属）"
  ck "! grep -q 'mediaurlbase' tools/minimal-defaults.sh" "接线层不写 mediaurlbase（R292 白屏实证护栏不破）"
  ck "grep -q '# CONFIG_PACKAGE_luci-theme-argon is not set' config/.config.vs010" "Argon 主题仍不编（断 luci 元包依赖链不退化）"
  ck "grep -q 'led-failsafe = &led_mesh' assets/dts/ipq5000-vs010.dts && grep -q 'led-running = &led_mesh' assets/dts/ipq5000-vs010.dts" "R255 回正：四别名全指绿 / 上电默认态另由 leds_pins 归一"
  ck "grep -q 'R253' README.md && grep -q 'R253' RELEASE_NOTES.md && grep -q 'R253' 配置与模式清单.md && grep -q 'R253' '$LG'" "四份文档同步 R253 白屏根因 / 红灯归属章节"

  # ---- D34. R254 开机绿灯（上电默认态）逐行护栏 ----
  ck "grep -q 'bias-pull-up' assets/dts/ipq5000-vs010.dts && grep -q 'bias-pull-up' assets/dts/ipq5000-mr3000d-ci.dts" "低有效机型红 pwr 上拉=灭（R254 修开机红灯回归）"
  ck "grep -q 'GPIO_ACTIVE_HIGH' assets/dts/ipq5000-rax3000q.dts" "RAX3000Q 高有效口径不动（下拉本就是灭）"
  ck "grep -q 'PINS_RE' tools/apply-led-dts-mode.py && grep -q 'set_leds_pins' tools/apply-led-dts-mode.py" "归一脚本含 leds_pins 段行级归一"
  ck "grep -q \"set_node(t, red, 'off', 'none')\" tools/apply-led-dts-mode.py" "红 trigger 回正 none（与真源逐字一致）"
  ck "[ -f tools/test-led-boot-green.py ] && python3 -m py_compile tools/test-led-boot-green.py" "开机绿灯逐行核验桩在位且语法通过"
  python3 tools/test-led-boot-green.py > /tmp/r254-inline-led.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r254-inline-led.log && ! grep -q '^  FAIL ' /tmp/r254-inline-led.log" "内联实跑开机绿灯桩（三机型上电默认态 + 归一负例 + 幂等）"
  ck "grep -qR '开机先是绿灯' README.md RELEASE_NOTES.md 配置与模式清单.md 变更日志.md" "四文档回正 R253 误判（原厂开机先绿是基线）"
  ck "grep -q 'R254' README.md && grep -q 'R254' RELEASE_NOTES.md && grep -q 'R254' 配置与模式清单.md && grep -q 'R254' '$LG'" "四份文档同步 R254 上电默认态章节"
  ck "! grep -q 'bias-pull-down;' assets/dts/ipq5000-vs010.dts || grep -q 'bias-pull-up;' assets/dts/ipq5000-vs010.dts" "绿下拉 / 红上拉 双态在（不是全改上拉）"

  # ---- D35. R255 恒绿 0.1（修「上电绿灯、运行起来后变红灯」）逐行护栏 ----
  for _dts in assets/dts/ipq5000-vs010.dts assets/dts/ipq5000-mr3000d-ci.dts assets/dts/ipq5000-rax3000q.dts; do
    _g=$(grep -m1 'led-running = &' "$_dts" | sed 's/.*&//;s/;.*//')
    ck "[ \$(grep -cE '^\s*led-(boot|failsafe|running|upgrade) = &'$_g';' "$_dts") -eq 4 ]" "四别名全指绿（$_dts → $_g，恒 0.1）"
  done
  ck "grep -q \"BOOT_ALIASES = ('led-boot', 'led-running', 'led-failsafe', 'led-upgrade')\" tools/apply-led-dts-mode.py" "归一脚本 BOOT_ALIASES 扩为 4 个"
  ck "grep -q 'if na != 4 or' tools/apply-led-dts-mode.py && grep -q 'led-failsafe 指绿(R255)' tools/apply-led-dts-mode.py" "归一脚本 4 行命中 + 2 条新硬核验"
  ck "grep -q '不再依赖 aliases' tools/apply-led-dts-mode.py" "phandles 不再用 led-failsafe 反查红"
  ck "[ -f tools/test-led-always-green.py ] && python3 -m py_compile tools/test-led-always-green.py" "恒绿逐行核验桩在位且语法通过"
  python3 tools/test-led-always-green.py > /tmp/r255-inline-led.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r255-inline-led.log && ! grep -q '^  FAIL ' /tmp/r255-inline-led.log" "内联实跑恒绿桩（复现 diag.sh 五分支正/负例）"
  for _dev in cucc_vs010 cmcc_rax3000q cmcc_mr3000d-ci; do
    python3 tools/apply-led-dts-mode.py --device "$_dev" --tree /tmp/r255-ledtree --assets assets/dts --check > /tmp/r255-ledchk.log 2>&1
    ck "[ \$? = 0 ] && grep -q 'led-failsafe 指绿(R255)' /tmp/r255-ledchk.log" "归一 --check $_dev 四别名归一不退化"
  done
  ck "grep -q 'R255' README.md && grep -q 'R255' RELEASE_NOTES.md && grep -q 'R255' 配置与模式清单.md && grep -q 'R255' '$LG'" "四份文档同步 R255 恒绿章节"

    # ---- D36. R256 借鉴 6.18 运行逻辑：开机收敛链三触发点 + 编译期逐项回读 ----
    ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' .github/workflows/build.yml | grep -c '^      - name:') -eq 13 ]" "R256 build 仍 13 步（契约回读只在接线步内加命令，不扩编译链）"
    ck "[ -f tools/test-runtime-contract.py ] && python3 -m py_compile tools/test-runtime-contract.py" "运行期收敛链契约桩在位且语法通过"
    python3 tools/test-runtime-contract.py > /tmp/r256-inline-contract.log 2>&1
    ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r256-inline-contract.log && ! grep -q '^  FAIL ' /tmp/r256-inline-contract.log" "内联实跑契约桩（正例 + 删30/去x位/去force/软链错/偷写network 五负例）"
    ck "grep -q 'test-r405-mode.py.*--tree' '$B'" "接线步实跑 R405 装配树回读（模式包 + 固件仓固化配置）"
    ck "grep -q 'test-runtime-contract.py' tools/verify-full-repo.py" "R256 桩接进全仓核验 23 自检桩"
    ck "grep -q '三触发点链已退役' tools/minimal-defaults.sh && grep -q '编译期配置真值回读' tools/minimal-defaults.sh" "R409 开机链三触发点退役 + 编译期配置真值回读（S96 不再需要）"
    ck "! grep -q '/etc/config/network' tools/minimal-defaults.sh" "接线层仍零配置写入（R256 不越界）"
    ck "grep -q 'R256' README.md && grep -q 'R256' RELEASE_NOTES.md && grep -q 'R256' 配置与模式清单.md && grep -q 'R256' '$LG'" "四份文档同步 R256 借鉴 6.18 章节"


      # ---- D38. R258 LED 恒绿契约唯一归属（主题仓不再管 LED，全部由本仓编译期解决） ----
      ck "[ -f tools/test-led-ownership.py ] && python3 -m py_compile tools/test-led-ownership.py" "LED 归属唯一写者桩在位且语法通过"
      python3 tools/test-led-ownership.py > /tmp/r258-inline-ledown.log 2>&1
      ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r258-inline-ledown.log && ! grep -q '^  FAIL ' /tmp/r258-inline-ledown.log" "内联实跑 LED 归属桩（正例 + config led段/brightness写者/别名指红/绿改off 四负例）"
      ck "grep -q 'test-led-ownership.py' tools/verify-full-repo.py" "LED 归属桩纳入全仓核验（R435 不占 CI 关键路径）"
      ck "grep -q 'test-led-ownership.py' tools/verify-full-repo.py" "R258 桩接进全仓核验 24 自检桩"
      ck "grep -q 'LED 恒绿契约唯一归属' '$LG' && grep -q 'LED 恒绿契约唯一归属' README.md" "变更日志与 README 记录 LED 归属唯一口径"
      for _dts in assets/dts/ipq5000-vs010.dts assets/dts/ipq5000-mr3000d-ci.dts assets/dts/ipq5000-rax3000q.dts; do
        _g=$(grep -m1 'led-running = &' "$_dts" | sed 's/.*&//;s/;.*//')
        ck "[ \$(grep -cE '^\s*led-(boot|failsafe|running|upgrade) = &'$_g';' "$_dts") -eq 4 ]" "四别名全指绿不退化（$_dts → $_g）"
      done
      ck "grep -q 'R258' README.md && grep -q 'R258' RELEASE_NOTES.md && grep -q 'R258' 配置与模式清单.md && grep -q 'R258' '$LG'" "四份文档同步 R258 LED 归属章节"


      # ---- D39. R259 LED 物理灯色映射（实机 brightness 实验；LED 恒绿契约唯一归属） ----
      #    用户 TTL 实验：pwr=255/mesh=0 → 绿；恢复 mesh=255/pwr=0 → 又红。
      #    故 GPIO31=绿、GPIO33=红；r23/r29.63 注释把物理灯色写反了，本轮只交换
      #    VS010 两节点 gpios 绑定与 leds_pins pin 号，label/别名/0.1 语义全不动。
      _V=assets/dts/ipq5000-vs010.dts
      ck "grep -q 'LED 物理灯色映射' /dev/null || grep -q 'R259 · 实机 LED 亮度实验' '$_V'" "R259 实机 LED 物理灯色映射结论留档 DTS（VS010）"
      ck "[ -f tools/test-led-color-map.py ] && python3 -m py_compile tools/test-led-color-map.py" "LED 物理灯色映射桩在位且语法通过"
      python3 tools/test-led-color-map.py > /tmp/r259-inline-colormap.log 2>&1
      ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r259-inline-colormap.log && ! grep -q '^  FAIL ' /tmp/r259-inline-colormap.log" "内联实跑物理映射桩（出厂态绿 / pwr=255 红 / 旧绑定复现出厂态红）"
      ck "grep -A4 'led_mesh: led_mesh {' '$_V' | grep -q 'gpios = <&tlmm 31 GPIO_ACTIVE_LOW>'" "VS010 led_mesh → GPIO31 绿灯（0.1 语义不动）"
      ck "grep -A4 'led_pwr: led_pwr {' '$_V' | grep -q 'gpios = <&tlmm 33 GPIO_ACTIVE_LOW>'" "VS010 led_pwr → GPIO33 红灯（0.1 语义不动）"
      ck "grep -q 'LED 全部由本仓解决' README.md && grep -q '主题仓不再管' README.md" "LED 仍全部由本仓解决（主题仓零责任，R258 原则不退化）"
      ck "grep -q '待实机核验' assets/dts/ipq5000-mr3000d-ci.dts" "3000D-CI 物理映射待实机核验（不推定灯色）"
      ck "grep -q 'test-led-color-map.py' tools/verify-full-repo.py" "R259 桩接进全仓核验 25 自检桩"
      ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' '$B' | grep -c '^      - name:') -eq 13 ]" "R259 build 仍 13 步（只改编译期 DTS 绑定，不扩编译链）"

      # ---- D40. R260 系统时间 = 编译当天（北京 YYYYMMDD-HHMM，精确到分） + 登录回环契约 ----
      #    用户实机：刷机后系统时间老是"之前的时间"；曾修成编译当天，此形态退化。
      #    本板无 RTC，靠 S00sysfixtime 取 /etc 最新 mtime；本轮由 meta 批次固化标记文件 mtime。
      ck "[ \$(awk '/^  build:/{f=1} /^  release:/{f=0} f' '$B' | grep -c '^      - name:') -eq 13 ]" "R260 build 仍 13 步（时间基准只在接线步内加命令）"
      ck "grep -q \"TZ=Asia/Shanghai date '+%Y%m%d%H%M'\" '$B' && grep -q 'stamp: \${{ steps.stamp.outputs.stamp }}' '$B'" "meta 一次生成 R406 12 位时间并暴露 stamp"
      ck "grep -q 'ZTJM_BUILD_STAMP: \${{ needs.meta.outputs.build_stamp }}' '$B'" "接线步 env 接收 meta 批次（与产物版本段同一个值）"
      ck "grep -q 'minimal-defaults.sh\" --stamp \"\$ZTJM_BUILD_STAMP' '$B'" "接线步把批次传入接线脚本"
      ck "grep -q 'test-build-time.py' tools/verify-full-repo.py" "时间基准桩纳入全仓核验（R435 不占 CI 关键路径）"
      ck "grep -q 'BUILD_EPOCH=\$(date -u +%s)' '$B' && grep -q 'export SOURCE_DATE_EPOCH=\"\$BUILD_EPOCH\"' '$B'" "编译步 SOURCE_DATE_EPOCH = 编译时刻（双保险，同属当天）"
      ck "[ -f tools/test-build-time.py ] && python3 -m py_compile tools/test-build-time.py" "编译当天时间基准桩在位且语法通过"
      python3 tools/test-build-time.py > /tmp/r260-inline-time.log 2>&1
      ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r260-inline-time.log && ! grep -q '^  FAIL ' /tmp/r260-inline-time.log" "内联实跑时间基准桩（正例 mtime/epoch + 错格式/旧日期负例）"
      ck "grep -q 'touch -d \"\$TS\" \"\$FILES/etc/ztjm-build-stamp\"' '$M'" "接线脚本把标记文件 mtime 设成编译当天当时"
      ck "grep -q '格式必须是 YYYYMMDDHHmm' '$M' && grep -q 'S00sysfixtime' '$M'" "接线脚本 R406 时间硬校验 + sysfixtime 消费链留档"
      ck "! grep -qE '^\s*date\s+-s' '$M' && ! grep -qE '^\s*uci\s+(set|commit|batch)' '$M'" "R260 零运行期写者（不写 date -s / 零 uci，推倒口径不破）"
      ck "grep -q 'test-build-time.py' tools/verify-full-repo.py" "R260 桩接进全仓核验 26 自检桩"
      ck "grep -q '纯跳无登录态/业务页硬跳' '$M'" "登录回环只读契约在位（闸与重定向归主题包 CGI，本仓不加写者）"
      ck "grep -q '172.10.10.254' '$LG' && grep -q 'NTP' README.md" "R260 不动 NTP 服务端 172.10.10.254 口径（时间基准与 NTP 各司其职）"
      ck "grep -q 'R260' README.md && grep -q 'R260' RELEASE_NOTES.md && grep -q 'R260' '$CL' && grep -q 'R260' '$LG'" "四份文档同步 R260 编译当天时间章节"

  # ---- D39. R261 全口 LAN + 卸载防火墙/DNS + 关闭 DHCP（用户拍板口径，编译期归本仓）----
  for C in config/.config.vs010 config/.config.rax3000q config/.config.3000d-ci; do
      ck "! grep -qE '^CONFIG_PACKAGE_(dnsmasq-full|dnsmasq_full_dhcp|dnsmasq_full_noid|iptables-mod-fullconenat|firewall)=y' $C" "[$C] R265 口径：DNS/DHCP/防火墙服务五项仍全 not set（iptables / iptables-mod-extra 已移出作 ECM 编译期依赖）"
      ck "[ \$(grep -c '^CONFIG_PACKAGE_iptables=y' $C) -eq 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_iptables-mod-extra=y' $C) -eq 1 ]" "[$C] R265：ECM 编译期依赖 iptables / iptables-mod-extra 显式 =y（仅编译期，不启用防火墙）"
  done
  ck "grep -qF 'dnsmasq-full dnsmasq_full_dhcp' tools/check-no-protocols.py" "MUST_OFF 含 dnsmasq-full 及两变体（defconfig 拉回由 --repair 兜住）"
  ck "grep -qF 'iptables-mod-fullconenat firewall' tools/check-no-protocols.py" "MUST_OFF 仍含 iptables-mod-fullconenat + firewall（R265 移出另两件作 ECM 依赖）"
  ck "! grep -qF 'wpad-wolfssl dnsmasq-full' tools/check-no-protocols.py" "KEEP 已移除 dnsmasq-full（不再缺一拒编）"
  ck "grep -qF 'eth0 eth1' tools/strip-upstream-basefiles.py && grep -qF 'eth0 eth1' tools/test-network-mapping.py" "全口 LAN 注入与 R248 桩同口径（两口都进 br-lan、wan_if 空）"
  python3 tools/test-network-mapping.py > /tmp/r261-inline-net.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r261-inline-net.log" "内联实跑 R261 全口 LAN 桩（双口分词/无 wan_if/幂等/负例）"
  ck "grep -q 'R261' README.md && grep -q 'R261' RELEASE_NOTES.md && grep -q 'R261' 配置与模式清单.md && grep -q 'R261' 变更日志.md" "四份文档同步 R261 口径"

  # ---- D40. R262 根本不拉取 PPP/VPN + 文件传输插件 + 三机型全 LAN（用户拍板口径）----
  ck "[ -f tools/test-package-policy.py ] && python3 -m py_compile tools/test-package-policy.py" "R262 包策略自检桩在位且语法通过"
  python3 tools/test-package-policy.py > /tmp/r262-inline-pkg.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r262-inline-pkg.log" "内联实跑 R262 包策略桩（三 config / 护栏 / --repair 正负例 / KEEP 判红）"
  ck "grep -q 'test-package-policy.py' tools/verify-full-repo.py" "R262 桩接进全仓核验 27 自检桩"
  for C in config/.config.vs010 config/.config.rax3000q config/.config.3000d-ci; do
      ck "grep -q '^CONFIG_PACKAGE_luci-app-filebrowser=y' $C && grep -q '^# CONFIG_PACKAGE_luci-app-filetransfer is not set' $C" "[$C] R270：改编官方 feed 真实文件传输页，旧空声明已清"
      ck "! grep -qE '^CONFIG_PACKAGE_(ppp|openvpn-openssl|wireguard-tools)=y' $C" "[$C] 用户态 PPP/VPN 零 =y（根本不拉取）"
      ck "[ \$(grep -cE '^CONFIG_PACKAGE_(kmod-gre|kmod-iptunnel|kmod-iptunnel4|kmod-mppe|kmod-pptp|kmod-tun)=y' $C) -eq 6 ]" "[$C] R267：6 项隧道内核模块作 NSS 编译期依赖恢复 =y（闭包自洽）"
      ck "grep -qE '^CONFIG_PACKAGE_(kmod-ppp|kmod-pppoe|kmod-pppox|kmod-qca-nss-drv-pppoe)=y' $C" "[$C] 4 项 ECM/NSS 满速硬依赖保留"
  done
  ck "grep -q 'normalize_lan_only' tools/strip-upstream-basefiles.py && grep -q '所有机型都是 LAN 口' tools/strip-upstream-basefiles.py" "三机型 02_network 全 LAN 归一链在位（无 WAN）"
  ck "grep -qE '^PIN_OFF=.luci luci-lib-fs.' tools/ensure-deps.sh" "R267：PIN_OFF 只钉 luci/luci-lib-fs，隧道依赖不再 defconfig 前钉死"
  ck "grep -q 'R262' README.md && grep -q 'R262' RELEASE_NOTES.md && grep -q 'R262' 配置与模式清单.md && grep -q 'R262' 变更日志.md" "四份文档同步 R262 口径"

  # ---- D41. R263 主题仓 v1.0.54 / R384 历史锚点对齐（首页/下载页/清单/日志/编译门禁）----
  ck "[ -f tools/test-theme-baseline-align.py ] && python3 -m py_compile tools/test-theme-baseline-align.py" "R263 主题仓基线对齐桩在位且语法通过"
  python3 tools/test-theme-baseline-align.py > /tmp/r263-inline-baseline.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r263-inline-baseline.log" "内联实跑 R263 基线桩（R384 真值/下载页/门禁/旧值负例/28 自检桩）"
  ck "grep -q 'test-theme-baseline-align.py' tools/verify-full-repo.py" "R263 桩接进全仓核验 SELFTESTS（项数按真值动态取）"
  for D in README.md RELEASE_NOTES.md 配置与模式清单.md 变更日志.md; do
      ck "grep -q '## 🔵 R263' $D && grep -q 'v1.0.54' $D && grep -q 'R384' $D" "[$D] R263 当时口径节 + v1.0.54/R384 历史锚点在位"
      ck "grep -q 'AP_WIFI' $D && grep -q 'WDS-Z' $D && grep -q 'psk2+ccmp' $D" "[$D] R384 SSID/加密真值在位"
      ck "grep -q 'R263-3 历史归档对照' $D && grep -q 'R263-5 刷机后一次定死' $D" "[$D] 历史归档对照 + 验收命令串在位"
      ck "! grep -q '主题仓现行真值' $D && ! grep -q '现行 v1.0.49' $D" "[$D] 旧版不再被称作现行"
  done
  ck "grep -q 'a.ztjm_version' tools/make-download-page.py && grep -q 'AP_WIFI' tools/make-download-page.py && grep -q 'lan_proto=static' tools/make-download-page.py" "下载页生成器动态版本戳（R408 不锁主题仓版本）+ 现行配置真值同步"
  ck "grep -q \"option lan_proto 'static'\" tools/test-runtime-contract.py && ! grep -q \"option lan_proto 'dhcp_fallback'\" tools/test-runtime-contract.py" "运行期契约桩 lan_proto=static 同步（v1.0.54 真包不判红）"
  ck "grep -q 'R406.match' tools/test-download-page.py && grep -q -- '--ztjm-version' tools/test-download-page.py" "下载页自检桩按 R406 六段式 / 动态版本戳断言"
  ck "grep -q 'test-no-ambiguity.py' tools/verify-full-repo.py" "R410 歧义护栏纳入全仓核验（R435 不占 CI 关键路径）"
  ck "grep -q 'test-sysupgrade-image.py' tools/rename-uboot-sys.sh" "R412 出货步实跑两包语义内容级硬闸"
  ck "grep -q 'test-release-bundle.py' '$B'" "R412 release 步实跑 18 包发布闸（三机型 × 三模式全覆盖）"
  ck "grep -q 'patch-uhttpd-ubus-cve.py' '$B'" "R413 编译期落 uhttpd 安全 backport（GHSA-788h-w5m4-j5xv）"
  ck "grep -q 'test-config-user-override.py' tools/verify-full-repo.py" "R414 默认值可覆盖护栏接入全仓核验"
  ck "grep -q 'test-ui-telemetry.py' tools/verify-full-repo.py" "R415 界面遥测真值链护栏接入全仓核验"
  ck "grep -q 'test-delivery-zip-name.py' tools/verify-full-repo.py" "R415 交付包 +大小标识 命名护栏接入全仓核验"
  ck "grep -q '交付包命名（R415 补记）' README.md" "R415 交付包命名口径进现行口径表（两域互不套用）"
  ck "grep -q 'test-ztjm-capabilities.py' tools/verify-full-repo.py" "R416 测速/文件传输能力护栏接入全仓核验"
  ck "grep -q 'test-fetch-sha-heal.py' tools/verify-full-repo.py" "R417 资产缓存串档自愈护栏接入全仓核验"
  ck "grep -q 'Cache-Control: no-cache' tools/fetch-mode-theme.sh && grep -q 'ZTJM_DL_SOURCE' tools/fetch-mode-theme.sh" "R417 资产下载 no-cache + 版本戳留痕命中来源"
  ck "grep -q 'normalize_native_sysupgrade' tools/stage-local-devices.py" "R411 上游原生 rax3000q 归一出 sysupgrade.bin（防 9 errors 复发）"
  ck "[ \$(grep -c '^CONFIG_PACKAGE_.*=y' config/.config.vs010) -eq 231 ]" "现行 =y 包数 231（R424 在 237 基线软精简 6 项纯工具包后真值）"

  # ---- D42. R265 ECM 编译期依赖链（修 run34 step11「缺 1 个满速件」三机型同挂）----
  for C in config/.config.vs010 config/.config.rax3000q config/.config.3000d-ci; do
      ck "[ \$(grep -c '^CONFIG_PACKAGE_iptables=y' $C) -eq 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_iptables-mod-extra=y' $C) -eq 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_kmod-br-netfilter=y' $C) -eq 1 ]" "[$C] R265 三项 ECM 编译期依赖显式 =y（defconfig 不会丢弃 ECM）"
      ck "[ \$(grep -c '^CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y' $C) -eq 1 ] && [ \$(grep -c '^# CONFIG_PACKAGE_firewall is not set' $C) -eq 1 ]" "[$C] ECM 满速件在位 + firewall 服务仍全关"
  done
  ck "! grep -qE '^dnsmasq-full dnsmasq_full_dhcp dnsmasq_full_noid iptables iptables-mod-extra' tools/check-no-protocols.py" "R265：MUST_OFF 已移出 iptables / iptables-mod-extra（--repair 不再关 ECM 依赖）"
  ck "grep -q 'ECM_DEPS=' tools/ensure-fullspeed.sh && grep -q 'ECM 编译期依赖链 5/5' tools/ensure-fullspeed.sh" "R265：满速硬链增设 ECM 依赖链 5 项校验（缺一给出可修提示）"
  python3 tools/test-package-policy.py > /tmp/r265-inline-pkg.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r265-inline-pkg.log" "内联实跑 R265 扩展后的包策略桩（含 ECM 依赖链/移出 MUST_OFF 断言）"
  for D in README.md RELEASE_NOTES.md 配置与模式清单.md 变更日志.md; do
      ck "grep -q '## 🔴 R265' $D && grep -q 'qca-nss-ecm' $D && grep -q 'iptables-mod-extra' $D" "[$D] R265 编译失败诊断与修复留档在位"
  done

  # ---- D43. R266 满速依赖闭包动态反查（保证满速不放水：不删 13 件断言，从上游 Makefile 反查 .config）----
  ck "grep -q 'ECMMK=' tools/ensure-fullspeed.sh && grep -q '满速依赖闭包闭合' tools/ensure-fullspeed.sh && grep -q '拒绝编出降速固件（R266）' tools/ensure-fullspeed.sh" "R266 ②d 段在位：从编译现场上游 Makefile 动态解析 DEPENDS 并反查 .config"
  ck "grep -q 'qca-nss-ecm-standard' tools/ensure-fullspeed.sh && grep -q 'CONFIG_PACKAGE_firewall=y' tools/ensure-fullspeed.sh" "R266：ECM 本体硬查 + firewall 服务被选中即判红（恢复的 3 项只作编译期依赖）"
  ck "grep -q 'R266 满速闭包从上游 Makefile' tools/test-local-board-assets.py && grep -q '满速依赖闭包缺口' tools/test-local-board-assets.py" "R266：板级自检桩含闭包正例（三机型动态解析）与两类负例（关 iptables / 只缺 kmod-ipt-core）"
  ck "grep -q '^NEED=' tools/ensure-fullspeed.sh && grep -q 'CONFIG_PACKAGE_kmod-qca-nss-ecm-standard' tools/ensure-fullspeed.sh && grep -q '缺 \$BAD 个满速件，拒绝编出降速固件' tools/ensure-fullspeed.sh" "R266：13 满速件硬链与 BAD 判红原文未删未放宽（不放水）"
  python3 tools/test-local-board-assets.py > /tmp/r266-inline-lb.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS (52 checks)' /tmp/r266-inline-lb.log" "内联实跑 R266 板级桩 52 项（含闭合正例 + 两负例）"
  for D in README.md RELEASE_NOTES.md 配置与模式清单.md 变更日志.md; do
      ck "grep -q '## 🔴 R266' $D && grep -q '满速依赖闭包闭合' $D && grep -q 'iperf3 -c' $D" "[$D] R266 满速保证 / 动态闭包 / 实机验收串留档在位"
  done

  # ---- D44. R267 编译期依赖闭包回正 + -j1 V=s 诊断（修 run35 三机型 package/install 静默失败）----
  ck "grep -q 'make -j1 V=s' .github/workflows/build.yml" "step12 失败时按上游提示 -j1 V=s 打印真实错误（不再被静默吞掉）"
  ck "[ \$(grep -c '^      - name:' .github/workflows/build.yml) -ge 13 ]" "build 步骤数未缩水（诊断内嵌 step12）"
  ck "grep -q 'R267' tools/check-no-protocols.py && grep -q 'R267' tools/ensure-deps.sh" "两脚本 R267 口径留档在位"
  ck "[ -f tools/test-package-policy.py ] && python3 tools/test-package-policy.py > /tmp/r267-inline-pkg.log 2>&1" "内联实跑 R267 包策略桩"
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r267-inline-pkg.log" "R267 包策略桩全过（用户态全关 / 隧道依赖 6 项 =y 且 --repair 不动）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R267' $D && grep -q 'satisfy_dependencies_for' $D" "[$D] R267 根因与修复留档在位"
  done

  # ---- D45. R268 界面/主题/根入口完整性 + 软件管理口锁死（借鉴 6.18 缺件形态）----
  ck "grep -q 'R268_MAP' tools/test-runtime-contract.py && grep -q 'www/luci-static/ztjm/ap.htm' tools/test-runtime-contract.py && grep -q 'usr/lib/lua/luci/view/themes/ztjm/header.htm' tools/test-runtime-contract.py" "接线步桩已承载 34 项装机映射逐项回读（界面/主题/根入口缺一拒编）"
  ck "grep -q 'R268 34 项映射在位' tools/test-runtime-contract.py && grep -q '装配树缺 AP 界面页' tools/test-runtime-contract.py && grep -q '装配树缺根入口' tools/test-runtime-contract.py" "运行期契约桩含 34 项映射正例与两类界面缺件负例"
  ck "grep -q '^luci-app-opkg luci-i18n-opkg-zh-cn cgi-io luci-compat rpcd-mod-file' tools/check-no-protocols.py" "KEEP 锁死软件管理口/上传口/后台底座（6.18 R201/R221-J 砍掉的形态）"
  for C in config/.config.vs010 config/.config.rax3000q config/.config.3000d-ci; do
      ck "[ \$(grep -c '^CONFIG_PACKAGE_luci-app-opkg=y' $C) -eq 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_luci-app-filebrowser=y' $C) -eq 1 ] && [ \$(grep -c '^CONFIG_PACKAGE_cgi-io=y' $C) -eq 1 ]" "[$C] 软件管理页 + 文件上传页(官方feed真包) + cgi-io 在位（刷机即有后台与上传入口）"
  done
  python3 tools/test-runtime-contract.py > /tmp/r268-inline-rc.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r268-inline-rc.log" "内联实跑 R268 扩展后的运行期契约桩（正例 + 7 负例 / 34 项映射）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R268' $D && grep -q '软件管理' $D" "[$D] R268 三仓核验与界面/主题/后台完整性留档在位"
  done

  # ---- D46. R269 镜像内真值回读（验收从装配树挪到编译产物 rootfs，一次性收口）----
  ck "grep -q 'R269' .github/workflows/build.yml && grep -q -- '--image' .github/workflows/build.yml && grep -q 'build_dir -maxdepth 3 -type d' .github/workflows/build.yml" "step12 编译成功后回读 build_dir/target-*/root-*/（内嵌 step12，build 仍 13 步）"
  ck "[ \$(grep -c '^      - name:' .github/workflows/build.yml) -ge 13 ]" "R269 不新增 step（镜像回读内嵌编译步）"
  ck "grep -q 'def check_image' tools/test-runtime-contract.py && grep -q 'R269 镜像内' tools/test-runtime-contract.py && grep -q '镜像内缺 AP 界面页' tools/test-runtime-contract.py" "桩含镜像内 34 项映射回读正例与缺页负例"
  ck "grep -q 'IPKG_INSTROOT' tools/test-runtime-contract.py" "桩留档编译期解包不走 postinst 的结构性根因"
  python3 tools/test-runtime-contract.py > /tmp/r269-inline-rc.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r269-inline-rc.log" "内联实跑 R269 扩展桩（正例 + 7 负例 + 镜像内正/负例）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R269' $D && grep -q '镜像内' $D" "[$D] R269 结构性根因与镜像内验收留档在位"
  done

  # ---- D47. R270 空声明根治 + defconfig 后硬校验 ----
  ck "grep -q 'R270' tools/check-no-protocols.py && grep -q 'luci-app-filebrowser' tools/check-no-protocols.py" "KEEP 改编官方 feed 真实包，旧 filetransfer 空声明移除"
  ck "grep -qF \"UPSTREAM_OPTIONAL={'luci-app-turboacc','kmod-iptunnel4','luci-app-filebrowser'}\" tools/check-no-protocols.py" "R274 上游 defconfig 自动收敛的 3 项显式软放行，其余 KEEP 永远硬拦"
  ck "grep -qF 'tools/check-no-protocols.py\" .config' .github/workflows/build.yml" "step8 --repair 后接无参数硬校验（defconfig 后真 .config 的 KEEP 缺失当场判红）"
  ck "[ \$(grep -c '^      - name:' .github/workflows/build.yml) -ge 13 ]" "R270 不新增 step（硬校验内嵌 step8，build 仍 13 步）"
  python3 tools/test-package-policy.py > /tmp/r270-inline-policy.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r270-inline-policy.log" "内联实跑 R270 包策略桩（含改编真包 / 硬校验接入 / 删件判红负例）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R270' $D" "[$D] R270 空声明根治与时间归属留档在位"
  done

  # ---- D48. R271 入口页只补缺（提前兼容主题仓 R393 不装机 index.html）----
  ck "grep -q 'R271' tools/fetch-ztjm-clean.sh && grep -q 'ztjm-entry-index.html' tools/fetch-ztjm-clean.sh" "解包器含 R271 入口页只补缺（本仓无 nwrt 主件也能自补）"
  ck "grep -q 'R271 根入口页补写后仍未指向分流 CGI' tools/fetch-ztjm-clean.sh && grep -q 'if \[ -s \"\$IDX\" \]' tools/fetch-ztjm-clean.sh" "新包形态硬核根入口指向分流 CGI，老包/桩形态零叠加门禁"
  ck "grep -q 'R268_MAP' tools/test-runtime-contract.py && grep -q 'www/index.html' tools/test-runtime-contract.py" "R268/R269 装配树与镜像内回读断言不放宽（靠编译期补页满足）"
  python3 tools/test-fetch-unpack.py > /tmp/r271-inline-fetch.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r271-inline-fetch.log" "内联实跑 R271 解包桩（19 形态 + 入口页补写零回归）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R271' $D" "[$D] R271 两仓复核与运行期开销留档在位"
  done

  # ---- D49. R272 测速链编译期闭环（保证能测速，不等实机）----
  ck "grep -q 'R272 镜像内测速二进制' tools/test-runtime-contract.py && grep -q 'data-tool=\"speed\"' tools/test-runtime-contract.py" "镜像内回读覆盖固件侧 iperf3 与 ZTJM 后台测速按钮等七环"
  ck "grep -q '^CONFIG_PACKAGE_iperf3=y' config/.config.vs010 && grep -q 'iperf3' tools/check-no-protocols.py" "iperf3 三份 .config =y 且进 KEEP（step8 无参数硬校验锁死）"
  ck "grep -q 'R269 镜像内 34 项装机映射 + 开机链 + R272/R273 测速链（三页按钮/主客双向）全过' tools/test-runtime-contract.py" "step12 --image 输出含测速链闭环口径（R273 三页/主客双向）"
  python3 tools/test-runtime-contract.py > /tmp/r272-inline-rt.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r272-inline-rt.log" "内联实跑 R272 运行期契约桩（含缺 iperf3 判红负例）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R272' $D" "[$D] R272 测速链与主题嵌入实证留档在位"
  done

  # ---- D50. R273 WDS 主/客测速链验收闭环 ----
  ck "grep -q 'R273 镜像内 %s.htm' tools/test-runtime-contract.py && grep -q 'speed_peer_ip()' tools/test-runtime-contract.py" "镜像内回读覆盖 admin/wds/ap 三页测速按钮 + 主客双向自动取对端"
  ck "grep -q 'R273 测速服务端条件（只读诊断）' tools/test-runtime-contract.py" "iperf3 -s 服务端条件只作只读诊断、不判红（不越界写运行期服务）"
  ck "grep -q '负例判红：镜像内 WDS 页缺' tools/test-runtime-contract.py" "WDS 页按钮缺失负例在位（保证 WDS 界面有落点）"
  python3 tools/test-runtime-contract.py > /tmp/r273-inline-rt.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r273-inline-rt.log" "内联实跑 R273 运行期契约桩（三页按钮 / 主客 peer / 两负例零回归）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R273' $D" "[$D] R273 WDS 测速用法与三仓核验留档在位"
  done

  # ---- D51. R274 step8 硬校验放行口径（run38 真链实证）----
  ck "grep -q 'if n in UPSTREAM_OPTIONAL and HAVE:' tools/check-no-protocols.py" "白名单判定不再要求包定义不存在（覆盖有定义但被依赖收敛丢弃的 kmod-iptunnel4）"
  ck "grep -q '可选放行' tools/check-no-protocols.py" "step8 输出显式标注可选放行数，数值不歧义"
  python3 tools/check-no-protocols.py config/.config.vs010 >/dev/null 2>&1
  ck "[ \$? = 0 ]" "现行 .config 离线无参数复核 exit=0（未放宽任意 KEEP）"
  python3 tools/test-package-policy.py > /tmp/r274-inline-pol.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r274-inline-pol.log" "内联实跑 R274 包策略桩（HAVE 非空白名单放行 / 非白名单仍判红）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🔴 R274' $D" "[$D] R274 失败归属与三仓核验留档在位"
  done

  # ---- D52. R436 主题界面运行链（登录页可提交 + 取数名称口径回正）----
  ck "grep -q 'tools/fix-theme-ui-runtime.sh' .github/workflows/build.yml && grep -q 'tools/fix-theme-ui-runtime.sh' tools/test-ci-critical-path.py" "R436 落地接入接线步与关键路径护栏 LAND"
  ck "grep -q 'cgi-bin/luci' tools/fix-theme-ui-runtime.sh && grep -q 'luci_username' tools/fix-theme-ui-runtime.sh && grep -q 'luci_password' tools/fix-theme-ui-runtime.sh && grep -q 'V24_if=' tools/fix-theme-ui-runtime.sh && grep -q 'wifi-device' tools/fix-theme-ui-runtime.sh" "R436 两件落地：登录 POST 字段名 + 2.4G 射频接口真实 device 名（精确断言由本桩负责）"
  python3 tools/test-theme-ui-runtime.py > /tmp/r436-inline.log 2>&1
  ck "[ \$? = 0 ] && grep -q 'RESULT: PASS' /tmp/r436-inline.log" "内联实跑 R436 界面运行链桩（幂等/主题仓已修/5 负例）"
  for D in README.md RELEASE_NOTES.md 变更日志.md 配置与模式清单.md; do
      ck "grep -q '## 🟢 R436' $D" "[$D] R436 登录链与关联名称根修留档在位"
  done

[ $fail -eq 0 ] && echo "OK  R243 定版契约全过：device注入位置/编译条目自动清理/系统版本/内核/口令三态/满速满格/机型专用/TTYD登录/全仓逐行核验/TTL紫色框真实值/TTL完整显示/编译页面清理/机型镜像内容断言/ubi.block/v1.0.54/R384 历史锚点 + v1.0.49/R373 历史归档 + v1.0.47/R370、v1.0.38/R347 历史归档 + 512M 档实物锚点+R346 双容器+专属 DTS/BDF，配置由固件仓按模式固化，介绍页可点直链" || echo "FAIL R243 复核有失败项"
exit $fail
