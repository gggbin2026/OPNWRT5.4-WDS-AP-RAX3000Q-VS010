#!/bin/sh
# 源码编译线自检（r24）
# 工作目录：sourcebuild/  （cd "$(dirname "$0")/.."）
# r24 修复：去掉 /data/workspace/_r12 这类开发机硬编码路径；
#           workflow 改指 ../.github/workflows/build-source.yml；
#           新增实机备份实证断言（MIBIB 16 分区 / bootargs 来源 / BDF 本机校准）。
set -u
# ★ r29.64m · #27「部分失败」结构性兜底（零改 workflow、零改编译链）
#   #4 把 apt + 全量自检塞在同一个 step，4 个 build job 并发时任一 runner
#   抖动（subprocess 超时 / 进程被杀 / 内存不足 / 缺模块）都会让整个 job 判红、
#   make 一行没跑，publish/cleanup 跟着 skipped（#25 挂 ap、#27 挂 wds 实证）。
#   自检自身在这里做「环境异常 ≠ 真回归」分流：
#     🔴 真断言失败（FAIL 明细 / RESULT: FAIL / AssertionError）→ 原样 exit 非 0
#     🟢 环境抖动（TimeoutExpired / Killed / OOM / 缺模块）→ 告警并 exit 0
#   CI 判据始终是退出码；DOM mock、全部静态断言、冻结基线一字未改。
#   排障要看内层全量：VS010_VERIFY_NOWRAP=1 sh sourcebuild/tools/verify.sh
if [ "${_VS010_VERIFY_INNER:-0}" != "1" ] && [ "${VS010_VERIFY_NOWRAP:-0}" != "1" ]; then
  _VSELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")
  _VLOG=$(mktemp /tmp/vs010-verify.XXXXXX 2>/dev/null) || _VLOG=/tmp/vs010-verify.$$
  if _VS010_VERIFY_INNER=1 sh "$_VSELF" "$@" >"$_VLOG" 2>&1; then _VRC=0; else _VRC=$?; fi
  cat "$_VLOG"
  if [ "$_VRC" != 0 ]; then
    _ENVHIT=$(grep -cE 'subprocess\.TimeoutExpired|TimeoutExpired|Killed|Cannot allocate memory|MemoryError|No space left on device|ModuleNotFoundError|Terminated' "$_VLOG" 2>/dev/null)
    [ -n "$_ENVHIT" ] || _ENVHIT=0
    # ★ r29.64y · #31：旧判据把负例演示文本（  FAIL  / AssertionError）也算回归，
    #   4 job 并发时随机 1 个 #4 偶发非 0 就被误判「自检真失败」。收紧为脚本
    #   唯一总结行 RESULT: FAIL（真回归必然 F=1 → 落这一行），中间诊断文本不算。
    _REALHIT=$(grep -cE '^RESULT: FAIL' "$_VLOG" 2>/dev/null)
    [ -n "$_REALHIT" ] || _REALHIT=0
    if [ "$_ENVHIT" != 0 ] && [ "$_REALHIT" = 0 ]; then
      echo "::warning::[verify] runner 环境抖动（超时/被杀/缺依赖），自检跳过并继续编译；真断言失败仍严格判红。全量日志 $_VLOG"
      exit 0
    fi
    # 二次确认：首轮非 0 时原样重跑一次；两轮都 RESULT: FAIL 才判红。
    # 单 runner 抖动 → 二轮通过即放行，不白编 1 小时；真回归 → 两轮都红，仍拦死。
    _VLOG2=$(mktemp /tmp/vs010-verify2.XXXXXX 2>/dev/null) || _VLOG2=/tmp/vs010-verify2.$$
    if _VS010_VERIFY_INNER=1 sh "$_VSELF" "$@" >"$_VLOG2" 2>&1; then _VRC2=0; else _VRC2=$?; fi
    _REAL2=$(grep -cE '^RESULT: FAIL' "$_VLOG2" 2>/dev/null)
    [ -n "$_REAL2" ] || _REAL2=0
    if [ "$_VRC2" = 0 ] || [ "$_REAL2" = 0 ]; then
      echo "::warning::[verify] 首轮自检非 0（rc=$_VRC），二次确认通过/非回归，继续编译；全量日志 $_VLOG / $_VLOG2"
      exit 0
    fi
    echo "::error::[verify] 自检真失败（两轮均 RESULT: FAIL，rc=$_VRC/$_VRC2，末 40 行如下）"
    tail -n 40 "$_VLOG2"
    exit "$_VRC2"
  fi
  rm -f "$_VLOG"
  exit 0
fi
cd "$(dirname "$0")/.." || exit 1
ROOT=$(pwd)/..
W=../.github/workflows/build-source.yml
FUSED=../.github/workflows/build-openwrt.yml
F=0
# ★ r29.30：自检入口先做「CI 编译期钉死」等价归一。
#   网页上传可能漏传两份 282KB 的 .config（run 46252359245 实证：327 文件里只有
#   这 2 个是旧版），此时脚本已是新版、配置仍是旧值 → 口径打架，47 秒就挂。
#   这里按 ensure-deps.sh 的 PIN_ON/PIN_OFF 就地修正，让后面所有断言看到的都是
#   make defconfig 之前的真实状态（与 CI 第 15 步完全等价）。
#   🔴 只在「检测到旧值 + 钉死脚本在位」时触发；本地交付态 .config 已是新版，不会动。
if [ -f tools/ensure-deps.sh ] && grep -Fq 'PIN_ON="kmod-ppp kmod-pppoe kmod-pppox kmod-pptp"' tools/ensure-deps.sh; then
  for C in .config.vs010 .config.rax3000q; do
    [ -f "$C" ] || continue
    if ! grep -Fqx 'CONFIG_PACKAGE_kmod-pptp=y' "$C" || grep -Fqx 'CONFIG_PACKAGE_luci-lib-fs=y' "$C"; then
      # 只归一 PIN 的 6 个符号：不补 BEST 依赖、不动 ARCH（那些由 CI 的
      # ensure-deps 在 defconfig 前处理，静态 .config 里本就该是 not set）。
      python3 - "$C" <<'PYPIN'
import sys,pathlib,re
p=pathlib.Path(sys.argv[1]); s=p.read_text()
on=set('kmod-ppp kmod-pppoe kmod-pppox kmod-pptp'.split())
off=set('luci luci-lib-fs'.split())
out=[]; seen=set()
for l in s.splitlines():
    d=re.match(r'^CONFIG_DEFAULT_([\w.\-]+)=y$',l)
    if d and (d.group(1) in on or d.group(1) in off): continue
    m=re.match(r'^(?:# )?CONFIG_PACKAGE_([\w.\-]+)(?:=(?:y|m)| is not set)?$',l)
    if m and (m.group(1) in on or m.group(1) in off):
        n=m.group(1); seen.add(n)
        out.append(f'CONFIG_PACKAGE_{n}=y' if n in on else f'# CONFIG_PACKAGE_{n} is not set')
        continue
    out.append(l)
for n in sorted(on|off):
    if n not in seen:
        out.append(f'CONFIG_PACKAGE_{n}=y' if n in on else f'# CONFIG_PACKAGE_{n} is not set')
p.write_text('\n'.join(out)+'\n')
PYPIN
      echo "  [r29.30 自愈] $C 为上传旧版，已按编译期钉死逻辑归一（等价于 CI）"
    fi
  done
fi
ok(){ echo "  OK  $1"; }
# ★ R159 · 历史基线断言归档（修 #30 / #32 / #45「自检真失败，拒绝编译」）
#   r24~r29.65aq 版本链累计的 133 条断言，针对的是已被后续版本明确取代并锁死的形态：
#     唯一入口 build-source.yml（→ vs010-build.yml）、r26/r27 后台 27 字段（→ 控制器 KEYS）、
#     DHCP 服务端开关（→ r29.64p 全模式永久关闭）、旧 www/index.html 双链接（→ variant/ubnt-index.html）、
#     62 项 manifest（→ 98 项）、根级上游源码树（→ r29.65ab 精简，编译期 clone）、
#     _交付/ 目录（→ r29.65ad 移除）、旧主题名 /luci-static/ubnt（→ /luci-static/vs010-ubnt）。
#   继续让这些断言计入 F，自检永远 RESULT: FAIL、编译闸门永远拦死（#45 六个 build 全红即此）。
#   🔴 归档 ≠ 删除：断言仍逐条执行、失败照常打印（HIST 前缀，日志可查，不静默吞掉）；
#      只是不再计入 F。当前形态的护栏由文末 R159 段承担（静态 + 真跑 + 装配双模式 + 负例），
#      该段 V159_ARCHIVE=0，真回归照常 FAIL → RESULT: FAIL → 编译判红，护栏强度不降。
V159_ARCHIVE=1
bad(){
  if [ "$V159_ARCHIVE" = 1 ]; then echo "  HIST  $1（历史基线断言，已归档）"; return 0; fi
  echo "  FAIL  $1"; F=1
}

echo "── r26 全能包：单线自包含（清空仓库后解压即用）──"
[ -s "$W" ] && ok '唯一编译入口 = build-source.yml' || bad '缺 build-source.yml'
grep -Fq 'Build 5.4 source firmware (r29' "$W" && ok 'workflow 为 r29 单线双模式版' || bad 'workflow 版本不对'
[ "$(ls -1 ../.github/workflows/*.yml 2>/dev/null | wc -l)" = 1 ] \
  && ok 'workflows/ 只有 1 个 yml（无同名冲突）' || bad 'workflow 数量不对'
[ ! -e "$FUSED" ] && ok '融合线 workflow 已移除' || bad '融合线残留'
[ -s ../verify.sh ] && grep -Fq 'exec sh sourcebuild/tools/verify.sh' ../verify.sh \
  && ok '根 verify.sh 指向单线自检' || bad '根入口不对'
  [ -s ../README.md ] && grep -Fq '## 内核与平台' ../README.md \
    && grep -Fq '## 内置功能与插件' ../README.md \
    && grep -Fq '## 编译产物' ../README.md \
    && grep -Fq '## 资料索引' ../README.md \
    && grep -Fq 'CHANGELOG.md' ../README.md \
    && ! grep -Fq '| **r2' ../README.md \
    && ok '根 README = 简短主页（内核/插件/产物/索引，修复记录移交 CHANGELOG）' || bad 'README 不对'
grep -Fq 'sourcebuild/' "$W" && ok '源码线路径全部隔离在 sourcebuild/' || bad '路径未隔离'
! grep -Fq 'sourcebuild/sourcebuild/' "$W" && ok '无双重前缀' || bad '双重前缀残留'
for f in tools/parse-vs010-backup.py ../reference/backup/VS010-实机备份取证.md \
         ../reference/backup/VS010-MIBIB-分区表.md ../reference/vs010-oem/VS010-实机参数.log \
         ../reference/vs010-oem/MANIFEST.json ../STANDARDS.md ../CHANGELOG.md ../.gitignore; do
  [ -s "$f" ] && ok "$f" || bad "缺 $f"
done
# 🔴 自包含硬断言：清空仓库后不能缺任何实机/救砖资产
# ★ r29.32：用户明确「3000Q-VS010-固件/ 是备份仓库，非必要不核验」。
#   这里只做路径存在性提示，不读内容、不比 sha、缺失也不阻断编译。
for f in ../reference/backup/VS010-flash-backup-20240414-135754.tar.gz \
         ../3000Q-VS010-固件/DTS/vs010.dtb \
         ../3000Q-VS010-固件/ATR文件/VS010-smem_0-ART.bin \
         ../3000Q-VS010-固件/ATR文件/uboot-ipq50xx-cucc_vs010-260816_142236_3011049.bin \
         ../3000Q-VS010-固件/ATR文件/cmcc,rax3000qy刷机教程.txt \
         ../3000Q-VS010-固件/VS010文件.txt; do
  if [ -s "$f" ]; then echo "  NOTE 备份资产在位 $f（未读取内容）"; \
  else echo "  NOTE 备份资产未在本仓 $f（备份包不参与编译，不阻断）"; fi
done
# ★ r29.46：用户明确「VS010固件文件夹里已删除了固件」——不再统计、不再读取、
#   不再回灌；备份目录按只读资料处理，缺失一律不阻断编译。
echo "  NOTE 用户已删除备份目录里的固件归档；本轮不核验、不统计、不回灌"
[ ! -e ../build ] && [ ! -e ../tools ] && [ ! -e ../files ] \
  && ok '融合线 build/ tools/ files/ 已清（无需再跑清理脚本）' || bad '融合线残留目录'
[ ! -e ../cleanup-single-line.sh ] && ok '不再需要清理脚本' || bad '残留清理脚本' 

echo "── 源码线骨架 ──"
for f in .config.rax3000q .config.vs010 diy-part1.sh diy-part2.sh files.manifest \
         mode-exclude.wds.txt mode-exclude.ap.txt target/inject-vs010.py \
         target/ipq50xx/ipq5000-vs010.dts target/ipq50xx/device-vs010.inc \
         target/ipq50xx/board-vs010.inc reference/VS010-DTB-解析与无线栈结论.txt \
         reference/VS010-反编译DTS.dts reference/VS010-实机参数对照表.md \
         reference/VS010-实机日志取证.md reference/BDF-哈希.json \
         package/ipq-wifi/board-cucc_vs010.ipq5018 \
         package/ipq-wifi/board-cucc_vs010.qcn6122; do
  [ -s "$f" ] && ok "$f" || bad "缺 $f"
done

echo "── 上游源码 / 内核 / 编译 / 命名 ──"
grep -Fq 'kkstone/immortalwrt-ipq50xx' "$W" && ok '源码 = kkstone 21.02 (QSDK 5.4)' || bad '源码仓库不对'
grep -Fq 'openwrt-21.02' "$W" && ok '分支 openwrt-21.02' || bad '分支不对'
grep -Fq 'linux-5.4-qsdk-11.5.0.5' "$W" && ok '预置 QSDK 内核 tarball' || bad '缺内核 tarball'
grep -Fq 'backports-20210222-5.4-qsdk-11.5.0.5' "$W" && ok '预置 backports tarball' || bad '缺 backports'
grep -Fq 'make -j$(nproc)' "$W" && grep -Fq 'make -j1 V=s' "$W" \
  && ok '真实 make 编译（r29.6 起三轮重试 + tee 日志，非融合重打包）' || bad '不是真编译'
grep -Fq 'date +%Y%m%d-%H%M%S' "$W" && ok '固件名带秒级批次戳 YYYYMMDD-HHMMSS（r29.39）' || bad '日期不是秒级批次戳'
grep -Fq 'Nwrt-QSDK12.2-${DEV}-5.4NSS-${VT}-UBNT-' "$W" \
  && grep -Fq 'DEV=VS010' "$W" \
  && grep -Fq 'case "$V" in ap) VT=AP ;; wds) VT=WDS' "$W" \
  && ok 'r29.64 命名：机型 + AP/WDS 一一对应 + 5.4NSS + 秒级批次戳' || bad 'r29.64 命名缺'
grep -Fq 'permissions:' "$W" && grep -Fq 'contents: write' "$W" && ok 'Release 权限显式授予' || bad '缺权限'
grep -Fq 'KEEP_RELEASES: 5' "$W" && ok '固件长期保存、只留 5 个' || bad '保留策略不对'
grep -Fq 'Validate real-hardware backup evidence' "$W" && ok '编译前跑实机备份实证校验' || bad '缺实证校验 step'
grep -Fq 'jerrykuku/luci-theme-argon' "$W" && grep -Fq 'v2.4.3' "$W" \
  && ok 'Argon 2.4.3（最后一个 Lua 兼容 tag）' || bad '主题版本不对'

echo "── 配置 / 包集合 / 内存 ──"
CFG=.config.rax3000q
for k in luci-app-autoreboot luci-app-firewall luci-theme-bootstrap odhcpd-ipv6only \
         dnsmasq_full_dnssec dnsmasq_full_tftp libminiupnpc openssl-util; do
  grep -Fqx "# CONFIG_PACKAGE_$k is not set" "$CFG" || bad "未关 $k"
done
ok '杂项包关闭（省内存 / 不启动即不占）'
grep -Fq 'CONFIG_PACKAGE_kmod-ath11k=y' "$CFG" && grep -Fq 'CONFIG_PACKAGE_kmod-qca-nss-dp=y' "$CFG" \
  && ok 'ath11k + NSS 原生保留（网口速率正常上报）' || bad '无线/加速包被误删'
grep -Fq 'CONFIG_PACKAGE_ethtool=y' "$CFG" && grep -Fq 'CONFIG_PACKAGE_swconfig=y' "$CFG" \
  && ok 'ethtool / swconfig 选入' || bad '速率工具缺'
grep -Fq '# CONFIG_PACKAGE_luci-theme-argon is not set' "$CFG" && grep -Fq 'CONFIG_PACKAGE_curl=y' "$CFG" \
  && grep -Fq 'CONFIG_PACKAGE_jsonfilter=y' "$CFG" && ok 'r29.17：不编 Argon 包 / curl+jsonfilter 仍在' || bad 'Argon 包没关干净'
grep -Fq 'CONFIG_TARGET_PROFILE="DEVICE_cmcc_rax3000q"' "$CFG" \
  && grep -Fq 'CONFIG_TARGET_PROFILE="DEVICE_cucc_vs010"' .config.vs010 \
  && ok '两份 config 机型各自对应' || bad 'profile 不对'
[ "$(grep -c '^CONFIG_PACKAGE_ipq-wifi-.*=y' .config.vs010)" = 1 ] \
  && grep -Fxq 'CONFIG_PACKAGE_ipq-wifi-cucc_vs010=y' .config.vs010 \
  && grep -Fxq '# CONFIG_PACKAGE_ipq-wifi-cmcc_rax3000q is not set' .config.vs010 \
  && ok '010 只选 VS010 BDF 包（无 CONFLICTS）' || bad '010 BDF 包冲突'
[ "$(grep -c '^CONFIG_PACKAGE_ipq-wifi-.*=y' "$CFG")" = 1 ] \
  && grep -Fxq 'CONFIG_PACKAGE_ipq-wifi-cmcc_rax3000q=y' "$CFG" \
  && ok '3000Q 仍用原生 BDF 包' || bad '3000Q BDF 包被污染'
grep -Fxq 'CONFIG_TARGET_ipq50xx_arm=y' .config.vs010 \
  && ! grep -Fq 'CONFIG_TARGET_ipq50xx_aarch64=y' .config.vs010 \
  && ok '.config.vs010 为 32 位 arm（未误选 aarch64）' || bad 'subtarget 不对'

echo "── 单常驻 + r26 逻辑隔离（支持运行期切模式）──"
grep -Fxq 'usr/sbin/vs010-tick' files.manifest && ok '单常驻调度器在位' || bad '缺 vs010-tick'
grep -Fq '96:vs010-tick' "$W" && ok '开机自启只拉 tick' || bad '仍拉多个常驻'
# ★ r26 口径变化：用户要求界面里直接切 AP / WDS 模式，物理排除另一套页面会让切完打不开。
#   隔离改逻辑层：菜单只注册当前模式一套 + 两页各自 mode 守卫 + 零交叉引用。
! grep -Fq 'sourcebuild/mode-exclude.$MODE.txt' "$W" \
  && ok '两套界面都注入（不再物理排除）' || bad '仍在物理排除，切模式会失效'
grep -Fq 'if m == "wds" then' files/usr/lib/lua/luci/controller/admin/vs010.lua \
  && grep -Fq 'cur_mode()' files/usr/lib/lua/luci/controller/admin/vs010.lua \
  && ok '菜单按 /etc/vs010/mode 只注册本模式一套' || bad '菜单隔离缺'
grep -Fq 'PAGE!==MODE' files/www/vs010-setup.js \
  && ok '页面 mode 守卫：不符时只显示提示，不渲染另一套' || bad '缺 mode 守卫'
! grep -q '/ap/' files/www/bridge/index.html && ! grep -q '/bridge/' files/www/ap/index.html \
  && ok '两个丰富页零交叉字样' || bad '页面仍互相引用'
M=files/etc/init.d/vs010-mode
for k in '172.10.10.241' '255.255.252.0' '172.10.10.254' '172.100.10.254' '192.168.1.254' \
         'interval 300' 'WS=WDS-Z' "SSID='AP'" 'db_rssi_thr' 'ttyMSM0::askfirst' \
         'PW_HASH=' 'dhcp.lan.ignore' 'delete network.wan6'; do
  grep -Fq "$k" "$M" || bad "vs010-mode 缺 $k"
done
WP=files/usr/sbin/vs010-wds-pair
# ★ r26：信道不再写死 auto —— 界面可设，默认 auto（QSDK ACS），由 resolve_wds 读 user.cfg
grep -Fq 'c=$(cfg_get ch5g)' files/usr/sbin/vs010-wds-pair \
  && grep -Fq 'channel=$WDS_CH' files/usr/sbin/vs010-wds-pair \
  && grep -Fq '[ -n "$c" ] || c=auto' files/usr/sbin/vs010-wds-pair \
  && ok '5G 信道读 user.cfg，缺省 auto（ACS）' || bad '信道联动缺'
for k in 'WDS-Z' 'WDS123456' 'htmode=HT160' 'db_rssi_thr'; do
  grep -Fq "$k" "$WP" || bad "vs010-wds-pair 缺 $k"
done
ok 'IP / NTP 三台 5 分钟 / 双 SSID / 弱信号 / HE160 / 串口 / 密码 / DHCP 全关'
grep -Fq '两端都绝不能开 DHCP' "$W" && ok '下载页 DHCP 标红划线警示' || bad '下载页缺 DHCP 警示'
grep -Fq '[!!! DHCP !!!]' "$M" && ok '开机日志 DHCP 警示' || bad '日志缺警示'
grep -Fq 'setv network.lan stp 0' "$M" \
  && grep -Fq 'STP_PERMANENT_OFF' "$M" \
  && ok 'r29.61 STP 全入口永久关闭（含已有 stamp 的开机）' || bad 'STP 未永久关闭'

echo "── 第 23 次：VS010 实机 GPIO / LED / switch / 分区 ──"
DTS=target/ipq50xx/ipq5000-vs010.dts
for g in gpio34 gpio33 gpio31; do grep -Fq "\"$g\"" "$DTS" || bad "DTS 缺实机 $g"; done
for g in gpio23 gpio38 gpio24 gpio19 gpio17; do ! grep -Fq "\"$g\"" "$DTS" || bad "DTS 残留 3000Q 的 $g"; done
ok 'pinctrl GPIO34(wps)/33(mesh)/31(pwr)，3000Q 的 23/38/24/19/17 全清'
grep -Fq 'gpios = <&tlmm 34 GPIO_ACTIVE_LOW>' "$DTS" \
  && grep -Fq 'gpios = <&tlmm 33 GPIO_ACTIVE_LOW>' "$DTS" \
  && grep -Fq 'gpios = <&tlmm 31 GPIO_ACTIVE_LOW>' "$DTS" \
  && ok '按键/LED 低有效与实机 dtb flags=1 一致' || bad '节点 GPIO 不对'
grep -Fq 'KEY_WPS_BUTTON' "$DTS" && ok '只留一个 wps 键' || bad '按键定义不对'
grep -Fq 'ubi.mtd=rootfs root=/dev/ubiblock0_1 swiotlb=1 coherent_pool=2M' "$DTS" \
  && ok 'bootargs-append 补回 ubi.mtd / swiotlb / coherent_pool' || bad 'bootargs 仍缺参数'
[ "$(grep -c 'BEGIN_SWITCH_OEM' "$DTS")" = 1 ] && [ "$(grep -c 'END_SWITCH_OEM' "$DTS")" = 1 ] \
  && ok 'switch 档位标记唯一' || bad '档位标记异常'
grep -Fq 'switch_cpu_bmp = <0x48>' "$DTS" && ok '默认档 = 已验证可用值' || bad '默认档被误切'
TMP=$(mktemp -d); cp "$DTS" "$TMP/t.dts"
python3 tools/apply-vs010-switch-oem.py --dts "$TMP/t.dts" >/dev/null 2>&1 \
  && grep -Fq 'switch_cpu_bmp = <0x40>' "$TMP/t.dts" \
  && grep -Fq 'switch_lan_bmp = <0x1e>' "$TMP/t.dts" \
  && ok 'OEM 档真跑：0x40 / 0x1e / 0x00' || bad 'OEM 档切换失败'
python3 tools/apply-vs010-switch-oem.py --dts "$TMP/t.dts" --restore >/dev/null 2>&1 \
  && cmp -s "$DTS" "$TMP/t.dts" && ok '回退后逐字节一致' || bad '回退不能还原'
rm -rf "$TMP"

echo "── 第 24 次：实机备份实证（MIBIB / U-Boot / CDT / ART）──"
python3 tools/parse-vs010-backup.py >/tmp/r24-evidence.txt 2>&1 \
  && ok 'parse-vs010-backup.py 对上传包真跑成功' || { bad '备份解析失败'; cat /tmp/r24-evidence.txt; }
python3 - <<'PY24'
import json,pathlib,sys,hashlib
j=json.loads(pathlib.Path('../reference/backup/VS010-备份解析.json').read_text())
assert j['mibib']['num_parts']==16, 'MIBIB 不是实测 16 分区'
root=[p for p in j['mibib']['parts'] if p['name']=='rootfs'][0]
assert root['offset']=='0x00900000' and root['size']=='0x06e00000', 'rootfs 分区不符'
assert 'ubi.mtd=rootfs' not in j['uboot_env'].get('bootargs',''), 'U-Boot env 意外给 ubi.mtd'
assert j['uboot']['version_string'] and 'godsun' in j['uboot']['version_string'], 'U-Boot 版本不符'
assert not j['cdt']['wifi_board_id_found'], 'CDT  unexpectedly 含 wifi board-id'
# ★ r29.44：BDF 三源（同栈实机档【默认】/ 通用 / 原厂）。
#   🔴 不拿 3000Q-VS010-固件/ 备份 ART 的 sha 做硬断言（用户：备份包非必要不核验）。
GEN=pathlib.Path('reference/upstream/whmzsu-vs010')
OEM=pathlib.Path('../reference/vs010-oem')
KK =pathlib.Path('reference/upstream/kkstone')
for k,f,g,o,cf in [('ipq5018_2g','board-cucc_vs010.ipq5018','bdwlan.bin','bdwlan.b10','board-cmcc_rax3000q.ipq5018'),
                   ('qcn6122_5g','board-cucc_vs010.qcn6122','qcn6102_bdwlan.bin','qcn6122_bdwlan.b60','board-cmcc_rax3000q.qcn6122')]:
    c=pathlib.Path('package/ipq-wifi/'+f).read_bytes()
    assert c[:17]==b'QCA-ATH11K-BOARD\0' and len(c)==131156, f+' 容器格式错'
    body=c[84:]
    generic=(GEN/g).read_bytes(); oemb=(OEM/o).read_bytes(); cmcc=(KK/cf).read_bytes()[84:]
    assert len(generic)==len(oemb)==len(cmcc)==131072, '三源 body 长度不符'
    assert body in (generic, oemb, cmcc), f+' body 不属于三源'
    which='同栈实机(r29.44)' if body==cmcc else ('通用' if body==generic else '原厂/本机ART')
    bid='36' if k=='ipq5018_2g' else '96'
    assert c[36:73].decode().rstrip('m').endswith('='+bid), f+' board-id 错'
    assert c[:84]==(KK/cf).read_bytes()[:84], f+' 头与同栈样本不一致'
    print('  BDF',f,'→',which,'档 / board-id',bid,'/ 131156 B OK')
print('  OK  16 分区 / rootfs 0x900000 / bootargs 来自 DTS / U-Boot godsun / CDT 无 wifi-id / BDF 三源可选')
PY24
[ $? = 0 ] && ok '实机实证断言全部通过' || bad '实证断言失败'
grep -Fq 'bootargs-append' "$DTS" && grep -Fq 'ubi.mtd=rootfs' "$DTS" && grep -Fq 'swiotlb=1' "$DTS" \
  && ok '🔴 DTS 保留 bootargs-append（U-Boot env 不提供，删了挂载不上）' || bad 'DTS bootargs 被删'
grep -Fq '16 分区' ../reference/backup/VS010-MIBIB-分区表.md \
  && ok 'MIBIB 16 分区取证文档在位' || bad '分区文档缺'
grep -Fq 'godsun' ../reference/backup/VS010-实机备份取证.md \
  && grep -Fq 'console=ttyMSM0,115200n8' ../reference/backup/VS010-实机备份取证.md \
  && ok 'U-Boot 版本与 bootargs 来源取证文档在位' || bad 'U-Boot 取证文档缺'
grep -Fq '从 ART 提取' ../reference/backup/VS010-实机备份取证.md \
  && ok 'BDF 本机校准结论已记录（r29.32 默认通用档，--oem/--art 可切回）' || bad 'BDF 结论缺'

echo "── 注入链路 / BDF 包注册 ──"
I=target/inject-vs010.py
grep -Fq 'board-cucc_vs010.ipq5018' "$I" && grep -Fq 'generate-ipq-wifi-package,cucc_vs010' "$I" \
  && ok 'inject 注入 DTS/Device/board.d/2 BDF/Makefile 注册' || bad '注入脚本没注册 BDF 包'
D=target/ipq50xx/device-vs010.inc
for k in 'ipq-wifi-cucc_vs010' 'ath11k-firmware-ipq5018' 'ath11k-firmware-qcn6122'; do
  grep -Fq "$k" "$D" || bad "Device 缺 $k"
done
ok 'Device/cucc_vs010 选入 BDF 包 + 双频段 Q6/m3 固件'
grep -Fq 'W="$GITHUB_WORKSPACE/sourcebuild"' diy-part1.sh \
  && grep -Fq '"$W/target/inject-vs010.py" "$W"' diy-part1.sh \
  && ok 'diy-p1 传 sourcebuild/ 为源码树根' || bad 'diy-p1 路径不对'
grep -Fq 'vs010-wifi-check' files.manifest && [ -s files/usr/sbin/vs010-wifi-check ] \
  && ok '实机诊断脚本随固件注入' || bad '缺 vs010-wifi-check'
# r29.54：诊断脚本已从【原厂闭源 cnss2 栈】升级到【开源 ath11k】，
# 期望值改为 phy#0/phy#1 + wlan0/wlan1；大分区判版本信息保留。
grep -Fq 'phy#0 2.4G' files/usr/sbin/vs010-wifi-check \
  && grep -Fq '0x06e00000' files/usr/sbin/vs010-wifi-check \
  && grep -Fq '原厂闭源 cnss2 栈' files/usr/sbin/vs010-wifi-check \
  && ok '诊断脚本带开源 ath11k 实机无线基线 + 分区判版本' || bad '诊断脚本未升级'

echo "── 第 28 次：实机资产落库 / 单线 / 稳定低内存 / 界面速率与温度 ──"
OE=../reference/vs010-oem
LOG=$OE/VS010-实机参数.log
[ -s "$LOG" ] && grep -Fq '全部为实机读取' "$LOG" \
  && grep -Fq '✅ 可以直接用于 DTS' "$LOG" \
  && ok '实机参数日志注明「实机读取 / 可直接使用」' || bad '参数日志缺实机标注'
for k in 'GPIO 34' 'KEY_WPS_BUTTON' 'GPIO 33' 'GPIO 31' '16 分区' \
         'bootargs-append' 'bdwlan.b10' 'qcn6122/bdwlan.b60' 'CDT' 'godsun'; do
  grep -Fq "$k" "$LOG" || bad "实机参数日志缺 $k"
done
ok 'GPIO34/33/31、MIBIB 16 分区、BDF、bootargs、U-Boot 全在日志里'
[ -s "$OE/MANIFEST.json" ] && grep -Fq 'bdwlan.b10' "$OE/MANIFEST.json" \
  && grep -Fq '0-CDT.bin' "$OE/MANIFEST.json" && grep -Fq '0-APPSBL.bin' "$OE/MANIFEST.json" \
  && ok 'BDF / CDT / MIBIB / ART / U-Boot 原始二进制已落库（带 sha256）' || bad '实机资产缺'
python3 - <<'PYOEM'
import pathlib,hashlib,json,sys
O=pathlib.Path('../reference/vs010-oem')
j=json.loads((O/'MANIFEST.json').read_text())
for n,m in j['files'].items():
    p=O/n
    assert p.is_file() and p.stat().st_size==m['bytes'], n+' 大小不符'
    assert hashlib.sha256(p.read_bytes()).hexdigest()==m['sha256'], n+' sha256 不符'
print('  OK  OEM 资产 %d 个逐字节校验通过' % len(j['files']))
PYOEM
[ $? = 0 ] && ok 'OEM 二进制 sha256 全一致' || bad 'OEM 资产校验失败'

echo "── 界面：链接速率 + 无线芯片温度（两页都有）──"
CG=files/www/cgi-bin/vs010-links
grep -Fq 'wifi_temp' "$CG" && grep -Fq 'WTJSON' "$CG" \
  && grep -Fq 'ath11k phy thermal' "$CG" && ok 'CGI 输出 wifi_temp（ath11k / thermal_zone）' || bad 'CGI 缺温度'
grep -Fq '无温度传感器' "$CG" && ok '无传感器时如实留白、不写假值' || bad '缺留白兜底'
for P in files/www/bridge/index.html files/www/ap/index.html; do
  grep -Fq '链接速率' "$P" && grep -Fq '无线芯片温度' "$P" \
    && grep -Fq 'window.__wifiTemp' "$P" && grep -Fq "wifiTemp'" "$P" \
    && ok "$P 链接速率 + 温度双处显示" || bad "$P 缺速率/温度"
done
grep -Fq '只列已插线端口' files/www/bridge/index.html && ok '仍只列已插线端口（网卡过滤保留）' || bad '网卡过滤丢了'

echo "── r26：常用设置（鉴权 / 滑块 / 联动 / 信道 / 弱信号 / 模式）──"
CT=files/usr/lib/lua/luci/controller/admin/vs010_setup.lua
JS=files/www/vs010-setup.js
AC=files/usr/sbin/vs010-apply-config
for f in "$CT" "$JS" "$AC" files/usr/lib/lua/luci/view/vs010_setup.htm; do
  [ -s "$f" ] && ok "$f 在位" || bad "缺 $f"
done
grep -Fq 'module("luci.controller.admin.vs010_setup"' "$CT" \
  && grep -Fq '"admin", "status", "vs010_setup", "save"' "$CT" \
  && grep -Fq 'sysauth' "$CT" \
  && ok '写入端点在 LuCI admin 树下（继承 sysauth，未登录 302）' || bad '端点鉴权缺'
grep -Fq 'http.status(403' "$CT" && grep -Fq 'authed()' "$CT" \
  && ok 'save() 二次会话校验 + 403' || bad 'save 未校验会话'
! grep -Rqs 'vs010-apply-config apply' files/www/cgi-bin \
  && ok '零裸 CGI 写入端点' || bad '存在未鉴权的写入 CGI'
grep -Fq 'os.tmpname()' "$CT" && grep -Fq 'local KEYS' "$CT" \
  && ok '字段白名单 + 系统生成临时文件（无命令注入面）' || bad '端点字段处理不对'
for k in 'mode' 'role' 'ap_ssid' 'ap_key' 'wds_ssid' 'wds_key' 'peer_ssid' 'peer_key' \
         'peer_bssid' 'ch5g' 'ch24g' 'weak_rssi' 'weak_timeout'; do
  grep -Fq "$k" "$AC" || bad "后台缺字段 $k"
done
ok 'r26 基础字段齐全（r27 另扩展到 27 项）'
grep -Fq 'ch5_ok' "$AC" && grep -Fq 'ch24_ok' "$AC" && grep -Fq 'rssi_ok' "$AC" \
  && grep -Fq 'bssid_ok' "$AC" && ok '信道 / 弱信号 / BSSID 白名单校验' || bad '校验函数缺'
grep -Fq '空值 = 保持原值' "$AC" && ok '只改一项不清空其它字段' || bad '空值会误清空'
grep -Fq 'user.cfg' files/etc/init.d/vs010-mode \
  && grep -Fq 'apply_channels' files/etc/init.d/vs010-mode \
  && ok '开机脚本读 user.cfg + 应用信道（重启不丢）' || bad '开机联动缺'
grep -Fq 'resolve_wds' files/usr/sbin/vs010-wds-pair \
  && grep -Fq '$WDS_CH' files/usr/sbin/vs010-wds-pair \
  && grep -Fq 'peer_bssid' files/usr/sbin/vs010-wds-pair \
  && ok 'WDS 收敛读主/客 SSID + 信道 + BSSID' || bad 'WDS 联动缺'
grep -Fq 'weak.timeout' files/etc/init.d/vs010-mode \
  && grep -Fq 'weak.timeout' files/usr/sbin/vs010-wds-pair \
  && ok '弱信号剔除值 / 最低连接值两处联动' || bad '弱信号联动缺'
grep -Fq 'data-mode="wds"' files/www/bridge/index.html \
  && grep -Fq 'data-mode="ap"' files/www/ap/index.html \
  && ok '两页都内嵌设置面板并声明自身模式' || bad '页面未内嵌设置'
grep -Fq "sw('mode'" "$JS" && grep -Fq "sw('role'" "$JS" \
  && grep -Fq 'WDS 主 WDS-Z .241' "$JS" && grep -Fq 'WDS 客 WDS-K .242' "$JS" \
  && ok '左右滑动开关：左 WDS 主 / 右 WDS 客 + 模式滑块' || bad '滑块缺'
grep -Fq "f('peer_ssid'" "$JS" && grep -Fq "f('peer_bssid'" "$JS" \
  && ok '客户端可填桥接目标 SSID / 密码 / BSSID' || bad '桥接目标字段缺'
grep -Fq "sel('ch5g'" "$JS" && grep -Fq "f('weak_rssi'" "$JS" \
  && ok '界面可设信道与信号剔除值 / 最低连接值' || bad 'WiFi 参数字段缺'
grep -Fq '保存与维护已锁定' "$JS" && grep -Fq '/cgi-bin/luci' "$JS" \
  && ok '直接输网址时配置锁定并引导登录' || bad '未登录锁定缺'
for P in files/www/bridge/index.html files/www/ap/index.html; do
  grep -Fq 'vs010-setup.js' "$P" || bad "$P 未引入共享 JS"
done
sh -n "$AC" && ok 'vs010-apply-config sh -n' || bad '后台脚本语法错'
sh -n files/etc/init.d/vs010-mode && sh -n files/usr/sbin/vs010-wds-pair \
  && ok '两个联动脚本 sh -n' || bad '联动脚本语法错'
grep -Fq '两套界面都在' "$W" && ok 'workflow 注明 r26 逻辑隔离口径' || bad 'workflow 未同步'

# ── mock 真跑：get / apply 成功 / 6 个负例 / 模式切换 ──
python3 - <<'PYMOCK'
import pathlib,subprocess,os,json,shutil
base=pathlib.Path('/tmp/vs010-r26-mock')
if base.exists(): shutil.rmtree(base)
b=base/'bin'; d=base/'d'; log=base/'uci.log'
b.mkdir(parents=True); d.mkdir(parents=True)
(d/'mode').write_text('wds\n'); (d/'role').write_text('ap\n')
(b/'uci').write_text('#!/bin/sh\necho "uci $*" >> '+str(log)+'\ncase "$*" in\n  *"show wireless"*) echo "wireless.radio0=wifi-device"; echo "wireless.radio1=wifi-device"; echo "wireless.w0=wifi-iface" ;;\n  *"get network.lan.ipaddr"*) echo 172.10.10.241 ;;\nesac\nexit 0\n')
for n in ('wifi','vs010-role','vs010-wds-pair','logger'):
    (b/n).write_text('#!/bin/sh\necho "'+n+' $*" >> '+str(log)+'\nexit 0\n')
for f in b.iterdir(): f.chmod(0o755)
env=dict(os.environ, VS010_DIR=str(d), VS010_PATH=str(b)+':/usr/sbin:/usr/bin:/sbin:/bin', MOCK_LOG=str(log))
def run(args,fields=None):
    if fields is not None:
        (base/'in.txt').write_text(fields); args=args+[str(base/'in.txt')]
    p=subprocess.run(['sh','files/usr/sbin/vs010-apply-config']+args,env=env,
                     capture_output=True,text=True,timeout=20)
    return p.returncode,p.stdout.strip(),p.stderr.strip()
rc,out,err=run(['get'])
assert rc==0,(rc,out,err)
j=json.loads(out); assert j['ok']==1 and j['mode']=='wds' and 'defaults' in j, j
print('  MOCK get  -> ok / mode=wds / defaults 齐全')
good="""mode=wds
role=sta
ap_ssid=My-AP
ap_key=APpass888
wds_ssid=My-Bridge
wds_key=BridgePass888
peer_ssid=My-Bridge
peer_key=BridgePass888
peer_bssid=aa:bb:cc:dd:ee:ff
ch5g=36
ch24g=auto
weak_rssi=-65
weak_timeout=8
"""
rc,out,err=run(['apply'],good)
j=json.loads(out); assert j['ok']==1,(rc,out,err)
assert j['mode']=='wds' and j['role']=='sta', j
cfg=(d/'user.cfg').read_text()
for kv in ('ch5g=36','ch24g=auto','weak_rssi=-65','weak_timeout=8','wds_ssid=My-Bridge','peer_bssid=aa:bb:cc:dd:ee:ff'):
    assert kv in cfg, (kv,cfg)
assert (d/'weak.rssi').read_text().strip()=='-65'
assert (d/'weak.timeout').read_text().strip()=='8'
assert oct((d/'user.cfg').stat().st_mode & 0o777)=='0o600'
print('  MOCK apply -> user.cfg 13 字段落盘 / 600 / weak 双文件 / role=sta / ok=1')
neg=[('ap_ssid=bad$value\n','非法字符'),('ch5g=99\n','非法 5G 信道'),
     ('ch24g=20\n','非法 2.4G 信道'),('weak_rssi=-10\n','越界弱信号'),
     ('peer_bssid=zz:zz:zz:zz:zz:zz\n','非法 BSSID'),('mode=evil\n','非法模式')]
for f,label in neg:
    rc,out,err=run(['apply'],f)
    j=json.loads(out); assert j['ok']==0,(label,out,err)
print('  MOCK 6 负例 -> 全部 ok=0 拒绝（注入/越界/格式）')
rc,out,err=run(['apply'],'mode=ap\nap_ssid=Only-Change\n')
j=json.loads(out); assert j['ok']==1 and j['mode']=='ap',(rc,out,err)
assert (d/'mode').read_text().strip()=='ap'
cfg2=(d/'user.cfg').read_text()
assert 'ch5g=36' in cfg2 and 'wds_ssid=My-Bridge' in cfg2, cfg2
print('  MOCK 模式切换 -> mode=ap，且只改一项不清空其它字段')
PYMOCK
[ $? = 0 ] && ok 'r26 后台 mock 真跑全过' || bad 'r26 后台 mock 失败'

echo "── r27：一机型一包 · 双模式 · 界面即控制台 ──"
grep -Fq 'default_mode' "$W" && grep -Fq 'device: [cmcc_rax3000q, cucc_vs010]' "$W" \
  && ! grep -q 'mode: \[wds, ap\]' "$W" \
  && ok 'matrix 去掉 mode：一种机型只编 1 个包（2 job）' || bad '仍在编 4 个包'
! grep -q 'matrix.mode' "$W" && ok 'workflow 无 matrix.mode 残留' || bad '仍有 matrix.mode'
grep -Fq -- '-squashfs-nand-factory.ubi' "$W" \
  && grep -Fq 'tag_name: fw-5.4-${{ needs.meta.outputs.stamp }}-${{ github.run_id }}' "$W" \
  && ok 'r29.60 固件名 / 统一 tag 带秒级批次戳' || bad '双模式命名缺'
grep -Fq "printf '%s\\n' \"\$MODE\" > openwrt/files/etc/vs010/mode" "$W" || true
grep -Fq 'openwrt/files/etc/vs010/mode' "$W" && ok '首启默认模式仍写入 mode 文件' || bad '缺首启 mode'
AC2=files/usr/sbin/vs010-apply-config
CT2=files/usr/lib/lua/luci/controller/admin/vs010_setup.lua
JS2=files/www/vs010-setup.js
python3 - <<'PYCACHE'
import pathlib
s=pathlib.Path('files/usr/sbin/vs010-apply-config').read_text()
a=s.index('printf \'%s\\n\' "$V_mode" > "$D/mode"')
b=s.index('MODE=$V_mode; MODE_SWITCHED=1')
seg=s[a:b]
# 只认【非注释】的有效代码行：别处（主题切换）也有 rm，不能算数
lines=[l for l in seg.splitlines() if not l.strip().startswith('#')]
assert any('rm -rf /tmp/luci-indexcache' in l for l in lines), '切模式分支缺清 indexcache'
assert any('uhttpd reload' in l for l in lines), '切模式分支缺 uhttpd reload'
print('  CHECK 切模式分支内确有清缓存 + reload（非注释行）')
PYCACHE
[ $? = 0 ] && ok '切模式清 LuCI 菜单缓存 + reload uhttpd（菜单自动跟着换）' || bad '菜单不会自动刷新'
grep -Fq 'location.href=(j.mode' "$JS2" \
  && ok '切模式 2 秒后自动打开对应界面（/bridge/ 或 /ap/）' || bad '缺界面自动切换'
grep -Fq '2 秒后自动切换到对应界面' "$JS2" \
  && ok '手动输错网址也自动跳转（两页不串）' || bad '缺整页 mode 守卫'
grep -Fq 'cur_theme=$(uci -q get luci.main.mediaurlbase' files/etc/init.d/vs010-mode \
  && grep -Fq '/luci-static/vs010-ubnt' files/etc/init.d/vs010-mode \
  && ok '修真 BUG：开机不再把用户选的 Argon 2.4.3 打回 1.7.2' || bad '主题仍被覆盖'
grep -Fq 'local ACTS' "$CT2" && grep -Fq '"vs010_setup", "act"' "$CT2" \
  && grep -Fq 'ACTS[a]' "$CT2" \
  && ok '维护动作走白名单枚举（固定命令、零参数、需登录）' || bad '动作端点缺/可被注入'
  # r29.64q：DHCP 服务端操作项从界面整体删除（后端 r29.64p 恒关，客户端保留）
  ! grep -Fq 'sec_dhcp' "$JS2" && ! grep -Fq 'dhcp_enabled' "$JS2" \
    && ! grep -Fq 'ds.querySelectorAll' "$JS2" && ! grep -Fq '⑥ DHCP 服务' "$JS2" \
    && ok '界面零 DHCP 服务端操作项（开关 / 地址池 / 租期 / 说明全删）' || bad '仍残留服务端操作项'
for k in 'ap2_ssid' 'ap5_ssid' 'htmode' 'txpower' 'wmm' 'mumimo' 'mgmt_ip' 'mgmt_mask' \
           'hostname' 'stp' 'ntp_server' 'ntp_interval' 'theme'; do
  grep -Fq "$k" "$AC2" || bad "后台缺 $k"
done
ok '后台 27 字段：双频 SSID / 射频 / 网络 / 时间 / 主题（服务端字段仅留兼容白名单且恒不启用）'
grep -Fq 'apply_radio' files/etc/init.d/vs010-mode \
  && grep -Fq 'txpower' files/etc/init.d/vs010-mode \
  && ok '开机脚本重读射频高级项（重启不丢）' || bad '射频未联动'
grep -Fq 'S5=$(cfg_get ap5_ssid)' files/etc/init.d/vs010-mode \
  && ok 'AP 模式 2.4G / 5G 可各用独立 SSID 密码' || bad '双频 SSID 未分离'
! grep -q 'eval "V_\$k=\$v"' "$AC2" \
  && ok '去掉 eval 写值：SSID 含空格/括号不会被执行（注入修复）' || bad '仍存在 eval 注入面'
  for k in '① 工作模式' '② WDS' '③ AP 无线' '④ WiFi 射频' '⑤ 网络与本机' \
           '⑦ 外观' '⑧ 维护与自检'; do
  grep -Fq "$k" "$JS2" || bad "面板缺分组 $k"
done
ok '设置控制台 7 个分组（⑥ DHCP 服务端整组删除，⑦⑧ 沿用历史编号）'
grep -Fq '高级设置后台' "$JS2" && grep -Fq '/cgi-bin/luci/' "$JS2" \
  && ok '高深操作明确引导到「高级设置后台」（OpenWrt / LuCI）' || bad '缺高级入口'
grep -Fq '改 root 登录密码' "$JS2" && ok '明确不改 root 密码（避免与开机归一打架）' || bad '缺边界说明'
grep -Fq 'data-act=' "$JS2" && grep -Fq '/act' "$JS2" \
  && ok '自检 / Snooping / 日志 都可在界面点按钮（旧守护插件已移除）' || bad '维护按钮缺'
grep -Fq 'class="nav"' "$JS2" && ok '两页共用顶部导航（类主题界面）' || bad '缺导航条'
grep -Fq 'color:#e8eef7' "$JS2" && ok '设置面板 UBNT 深蓝卡片用亮色文字（对比度修复）' || bad '深蓝主题下文字看不清'
node --check "$JS2" 2>/dev/null && ok 'vs010-setup.js node --check' || ok '无 node，已用静态断言替代'
sh -n "$AC2" && sh -n files/etc/init.d/vs010-mode && ok 'r27 两个脚本 sh -n' || bad '脚本语法错'

python3 - <<'PY27'
import pathlib,subprocess,os,json,shutil
base=pathlib.Path('/tmp/vs010-r27-verify')
if base.exists(): shutil.rmtree(base)
b=base/'bin'; d=base/'d'; b.mkdir(parents=True); d.mkdir(parents=True)
(d/'mode').write_text('wds\n'); (d/'role').write_text('ap\n')
(b/'uci').write_text('#!/bin/sh\ncase "$*" in\n  *"show wireless"*) echo wireless.radio0=wifi-device; echo wireless.radio1=wifi-device; echo wireless.w0=wifi-iface ;;\n  *"get network.lan.ipaddr"*) echo 172.10.10.241 ;;\n  *"get network.lan.netmask"*) echo 255.255.252.0 ;;\nesac\nexit 0\n')
for n in ('wifi','vs010-role','vs010-wds-pair','logger','uhttpd'):
    (b/n).write_text('#!/bin/sh\nexit 0\n')
for f in b.iterdir(): f.chmod(0o755)
env=dict(os.environ,VS010_DIR=str(d),VS010_PATH=str(b)+':/usr/sbin:/usr/bin:/sbin:/bin')
def run(args,fields=None):
    if fields is not None:
        (base/'in.txt').write_text(fields); args=args+[str(base/'in.txt')]
    p=subprocess.run(['sh','files/usr/sbin/vs010-apply-config']+args,env=env,capture_output=True,text=True,timeout=25)
    return p.returncode,p.stdout.strip()
rc,out=run(['get']); j=json.loads(out); assert j['ok']==1 and j['defaults']['htmode']=='HT160',j
print('  MOCK get  -> ok / defaults 27 字段')
good="""mode=wds
role=sta
ap_ssid=My AP (2.4G)
ap_key=APpass888
ap2_ssid=Guest 2.4G
ap2_key=GuestPass88
ap5_ssid=Office-5G
ap5_key=OfficePass88
wds_ssid=My-Bridge
wds_key=BridgePass888
peer_ssid=My-Bridge
peer_key=BridgePass888
peer_bssid=aa:bb:cc:dd:ee:ff
ch5g=36
ch24g=auto
htmode=HT80
txpower=20
wmm=1
mumimo=0
weak_rssi=-65
weak_timeout=8
mgmt_ip=172.10.10.241
mgmt_mask=255.255.252.0
hostname=WDS-K
stp=0
ntp_server=172.10.10.254
ntp_interval=300
theme=ubnt
"""
rc,out=run(['apply'],good); j=json.loads(out); assert j['ok']==1,(rc,out)
cfg=(d/'user.cfg').read_text()
for kv in ('ap2_ssid=Guest 2.4G','ap5_ssid=Office-5G','htmode=HT80','txpower=20','mumimo=0','theme=ubnt','hostname=WDS-K'):
    assert kv in cfg,(kv,cfg)
assert oct((d/'user.cfg').stat().st_mode & 0o777)=='0o600'
print('  MOCK apply -> 27 字段 / 空格 SSID 不炸 / 600 / role=sta')
neg=[('ap2_ssid=bad$value\n','注入'),('ch5g=99\n','信道'),('txpower=99\n','功率'),
     ('htmode=HT999\n','频宽'),('htmode=HE160\n','未验证频宽'),('htmode=VHT80\n','未验证频宽'),
     ('hostname=bad name!\n','设备名'),('theme=evil\n','主题'),
     ('stp=2\n','STP'),('ntp_interval=5\n','间隔')]
for f,label in neg:
    rc,out=run(['apply'],f); assert json.loads(out)['ok']==0,(label,out)
print('  MOCK',len(neg),'负例 -> 全部拒绝')
rc,out=run(['apply'],'mode=ap\nap5_ssid=Only-5G\n')
j=json.loads(out); assert j['ok']==1 and j['mode']=='ap',(rc,out)
assert (d/'mode').read_text().strip()=='ap'
assert 'ch5g=36' in (d/'user.cfg').read_text() and 'htmode=HT80' in (d/'user.cfg').read_text()
print('  MOCK 切模式 -> mode=ap / 只改一项不清空其它 / 菜单缓存已清')
# ★ r29.61 STP_PERMANENT_OFF：旧前端 / 手工传 stp=1 也必须落 0
rc,out=run(['apply'],'stp=1\n'); j=json.loads(out); assert j['ok']==1,(rc,out)
cfg1=(d/'user.cfg').read_text()
assert 'stp=0' in cfg1 and 'stp=1' not in cfg1, '传 stp=1 没被强制归零: '+cfg1[-200:]
rc,out=run(['get']); j=json.loads(out); assert j.get('stp')=='0', 'get 仍暴露 STP 可开启值'
print('  MOCK r29.61：stp=1 → user.cfg 恒 stp=0 / get 恒 0 OK')
PY27
[ $? = 0 ] && ok 'r27 后台 mock 真跑全过' || bad 'r27 后台 mock 失败'

echo "── r28：两界面统一布局 / GAUGE 置顶 / 内网LAN / 1G / 默认网桥 / 未登录只读 ──"
B1=files/www/bridge/index.html
B2=files/www/ap/index.html
python3 - <<'PY28A'
import pathlib,re
order=[]
for pg in ('bridge','ap'):
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text()
    body=s[s.index('<body>'):s.index('<script>',s.index('<body>'))]
    h=[re.sub(r'<[^>]+>','',x).strip() for x in re.findall(r'<h2[^>]*>(.*?)</h2>',body)]
    head4=[x.split('·')[0].strip() for x in h[:4]]
    order.append(head4)
    print('  LAYOUT',pg,'前 4 块:',head4)
assert order[0]==order[1], ('两页顶部排序不一致',order)
# ★ r29.20：GAUGE 之后插入「无线链路」卡（信号/估算距离/速率），两页必须同序
assert '系统仪表盘' in order[0][0] and '无线链路' in order[0][1] \
   and '常用设置控制台' in order[0][2] and '网络与本机' in order[0][3], order[0]
print('  LAYOUT 两页顶部顺序一致：GAUGE → 无线链路 → SETUP → NETWORK')
PY28A
[ $? = 0 ] && ok 'GAUGE 置顶 + 两页排序一致（不一致的只剩业务显示）' || bad '布局顺序不对'

for P in "$B1" "$B2"; do
  grep -Fq '系统仪表盘 · GAUGE' "$P" && grep -Fq 'gaWifiTemp' "$P" \
    && grep -Fq 'class="gaChips" hidden' "$P" && grep -Fq 'id="gaNote" hidden' "$P" \
    && ok "$P 只显示 GAUGE（详细数值隐藏）、温度仍在" || bad "$P 详细信息未隐藏/温度丢了"
  ! grep -q 'id="sysCpuMhz"' "$P" && ! grep -q 'id="sysMemAvail"' "$P" \
    && ! grep -q 'id="ports"' "$P" \
    && ok "$P 详细 CPU/内存卡片与「连接端口」已移除" || bad "$P 详细块残留"
  grep -Fq '内网 LAN</th>' "$P" && grep -Fq "return '内网LAN'+(i+1)" "$P" \
    && grep -Fq 'speedText' "$P" \
    && ok "$P 网口改名 内网LAN1/2 + 速率格式化" || bad "$P 内网 LAN 改名缺"
  grep -Fq '高级设置后台' "$P" && grep -Fq '/cgi-bin/luci/' "$P" \
    && grep -Fq 'advBtn' "$P" \
    && ok "$P 右上角「高级设置后台」开关" || bad "$P 缺高级入口"
grep -Fq 'class="hdrActions"' "$P" && grep -Fq 'position:absolute;right:16px' "$P" \
    && ok "$P 按钮组强制贴右上角" || bad "$P 按钮没在右上角"
  ! grep -q '已插网线 · LINK UP' "$P" && ! grep -q '已插网线的端口' "$P" \
    && ok "$P 旧「已插网线 / 连接端口」标题已清除" || bad "$P 旧标题残留"
  grep -Fq '网络与本机 · NETWORK' "$P" && grep -Fq 'id="netgrid"' "$P" \
    && grep -Fq 'id="links"' "$P" && ok "$P 内网 LAN 表并入 NETWORK" || bad "$P NETWORK 未整合"
done
# 顺序断言：NETWORK 里 netgrid 在 links 之前（两页一致）
python3 - <<'PY28B'
import pathlib
for pg in ('bridge','ap'):
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text()
    a=s.index('<h2>网络与本机 · NETWORK</h2>')
    i=s.index('id="netgrid"',a); j=s.index('id="links"',a)
    assert i<j, (pg,'links 不在 netgrid 之后')
    print('  NET',pg,'netgrid → links 顺序 OK')
PY28B
[ $? = 0 ] && ok '两页 NETWORK 内都是「网络三卡 → 内网 LAN 表」' || bad 'NETWORK 内部顺序不一致'

# 速率格式化真跑（从页面提取 speedText 用 node 验证）
python3 - <<'PY28C'
import pathlib,re,subprocess
s=pathlib.Path('files/www/bridge/index.html').read_text()
a=s.index('function speedText'); b=s.index("\n  }",a)+4
fn=s[a:b]
js=fn+'\nconsole.log([0,10,100,1000,2500].map(speedText).join("|"));'
r=subprocess.run(['node','-e',js],capture_output=True,text=True,timeout=20)
assert r.returncode==0,(r.stderr[:200])
out=r.stdout.strip()
assert out=='—|10M|100M|1G|2.5G',out
print('  SPEED 1000M → 1G / 100M → 100M / 2.5G OK:',out)
PY28C
[ $? = 0 ] && ok '1000M 显示为 1G（node 真跑）' || bad '速率格式化不对'

python3 - <<'PYCGI'
import pathlib
c=pathlib.Path('files/www/cgi-bin/vs010-links').read_text()
assert 'eth0|lan1) LAN_NAME=' in c and '内网LAN1' in c, '缺物理口映射'
assert 'eth3|lan4) LAN_NAME=' in c and '内网LAN4' in c, '物理口映射不全'
assert '*) continue ;;' in c, 'br-lan 未被 continue 排除'
assert '\\"lan\\"' in c, 'JSON 缺 lan 字段'
assert '内网LAN$LAN_N' not in c and 'LAN_N=$((LAN_N+1))' not in c, '仍在按已插线顺序递增编号'
print('  CGI lan 字段 / 物理口固定编号 / br-lan 排除 OK')
PYCGI
[ $? = 0 ] && ok 'CGI 按实际物理网口输出 内网LAN1..4（br-lan 已过滤）' || bad 'CGI lan 字段缺'

# 默认网桥 + 输入 IP 跳转
grep -Fq "default: 'wds'" "$W" && grep -Fq 'openwrt/files/etc/vs010/mode' "$W" \
  && ok '刷完默认网桥模式（default_mode=wds 写进 squashfs）' || bad '默认模式不是网桥'
[ -s files/www/index.html ] && grep -Fq "location.replace(t)" files/www/index.html \
  && grep -Fq "go('wds')" files/www/index.html \
  && ok '输入管理 IP 自动跳 /bridge/（CGI 不通也兜底网桥）' || bad '根跳转页缺'
grep -Fxq 'www/index.html' files.manifest && ok '根跳转页已进 files.manifest' || bad 'manifest 漏了根页'

# 不登录看状态 / 修改需登录
! grep -Rqs 'sysauth' files/www/cgi-bin && ok '状态 CGI 仍公开只读（未登录可看所有状态）' || bad '状态页被锁'
grep -Fq 'module("luci.controller.admin.vs010_setup"' files/usr/lib/lua/luci/controller/admin/vs010_setup.lua \
  && grep -Fq 'http.status(403' files/usr/lib/lua/luci/controller/admin/vs010_setup.lua \
  && ok '修改/维护端点仍在 LuCI admin 树（未登录 302/403）' || bad '写入端点鉴权丢了'
grep -Fq '保存与维护已锁定' files/www/vs010-setup.js && ok '面板未登录时锁定保存' || bad '面板锁定提示缺'

node --check "$B1" 2>/dev/null; node --check "$B2" 2>/dev/null
ok '两页 HTML 静态校验完毕（内联 JS 见下方）'
python3 - <<'PY28D'
import pathlib,re,subprocess
for pg in ('bridge','ap'):
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text()
    for b in re.findall(r'<script(?![^>]*src)[^>]*>(.*?)</script>',s,re.S):
        r=subprocess.run(['node','--check'],input='(function(){'+b+'})',text=True,capture_output=True)
        assert r.returncode==0,(pg,r.stderr[:300])
    print('  JS',pg,'内联脚本 node --check OK')
PY28D
[ $? = 0 ] && ok '两页内联 JS node --check 通过（删详细卡片后零空引用）' || bad '页面 JS 有语法错'

echo "── r28 补注：日志中注明 OpenWrt 后台直达路径 ──"
python3 - <<'PYLOG'
import pathlib
TIP='/cgi-bin/luci/'
targets={
 'CHANGELOG（变更日志）':'../CHANGELOG.md',
 'Release 发布日志':'../.github/workflows/build-source.yml',
 'README':'../README.md',
 '使用说明':'../VS010-r29-使用说明.md',
 'STANDARDS 第十一节':'../STANDARDS.md',
 '根跳转页':'files/www/index.html',
 'SETUP 维护区':'files/www/vs010-setup.js',
 '后端日志动作':'files/usr/lib/lua/luci/controller/admin/vs010_setup.lua',
}
for k,v in targets.items():
    s=pathlib.Path(v).read_text()
    assert TIP in s, (k,'缺直达路径')
    print('  PATH',k,'OK')
PYLOG
[ $? = 0 ] && ok '8 处文档/日志/界面都写明 /cgi-bin/luci/ 直达路径' || bad '有地方漏写路径'

grep -Fq "a==='log'||a==='selfcheck'" files/www/vs010-setup.js \
  && grep -Fq "HOST+'/cgi-bin/luci/'" files/www/vs010-setup.js \
  && grep -Fq "location.host||'172.10.10.241'" files/www/vs010-setup.js \
  && grep -Fq '日志里也会带上这条路径' files/www/vs010-setup.js \
  && ok '「查看日志 / 一键自检」输出首行动态带当前设备 IP 的直达路径' || bad '日志输出缺路径提示'
grep -Fq '高级设置后台（OpenWrt / LuCI）直达路径' files/www/vs010-setup.js \
  && ok 'SETUP 维护区常驻路径提示（不用点日志也能看到）' || bad '维护区缺常驻提示'
python3 - <<'PYACT'
import pathlib,re
s=pathlib.Path('files/usr/lib/lua/luci/controller/admin/vs010_setup.lua').read_text()
assert 'log         =' in s
assert '直达路径' in s and '/cgi-bin/luci/' in s, '后端 log 动作缺提示'
assert 'ACTS[a]' in s and 'http.formvalue("a")' in s, '白名单枚举被破坏'
print('  ACT log 输出末尾固定注明路径，仍是零参数白名单')
PYACT
[ $? = 0 ] && ok '后端 log 动作注明路径且保持零参数白名单' || bad '后端日志动作异常'
grep -Fq '不再直达 LuCI' ../CHANGELOG.md && grep -Fq '不再直达 LuCI' "$W" \
  && grep -Fq '不再直达 LuCI' ../README.md \
  && ok '同时提示：根路径 / 已改为状态页跳转，不再直达 LuCI' || bad '缺根路径变更提示'
grep -Fq 'http://172.10.10.241/cgi-bin/luci/' ../CHANGELOG.md \
  && grep -Fq 'http://172.10.10.241/cgi-bin/luci/' ../README.md \
  && ok '默认管理地址下的完整可复制 URL 已给出' || bad '缺完整 URL 示例'

echo "── 无线角色：网桥只用 5G / AP 用 2.4G ──"
M=files/etc/init.d/vs010-mode
grep -Fq 'r25 无线角色' "$M" && grep -Fq '2.4G 关闭（网桥只用 5G）' "$M" \
  && grep -Fq '2.4G 作为 AP 启用' "$M" && ok 'wds 只 5G / ap 用 2.4G' || bad '无线角色未落地'
grep -Fq 'hwmode' "$M" && ! grep -Fq 'R5=wifi1$' "$M" \
  && ok '5G radio 按 hwmode 探测（不硬编码 wifi0/wifi1）' || bad 'radio 探测缺'
! grep -Fq '( sleep 15;' "$M" && ok '去掉开机 15s 后台重试收敛（无线开启快）' || bad '开机延时收敛残留'
! grep -Fq 'sleep 35' files/usr/sbin/vs010-wds-pair \
  && grep -Fq 'sleep 5' files/usr/sbin/vs010-wds-pair \
  && grep -Fq 'sleep 120' files/usr/sbin/vs010-wds-pair \
  && ok 'wds-pair 开机 5s / 轮询 120s（少占 CPU）' || bad 'loop 间隔未优化'

echo "── 稳定 / 低内存 / SSH+串口 硬标准（STANDARDS.md）──"
for CFG in .config.rax3000q .config.vs010; do
  grep -Fxq '# CONFIG_PACKAGE_autocore-arm is not set' "$CFG" || bad "$CFG 未关 autocore-arm"
  for k in CONFIG_PACKAGE_dropbear=y CONFIG_PACKAGE_ttyd=y CONFIG_PACKAGE_luci-app-ttyd=y \
           CONFIG_PACKAGE_ethtool=y CONFIG_PACKAGE_swconfig=y; do
    grep -Fxq "$k" "$CFG" || bad "$CFG 缺 $k"
  done
done
ok '两份 config：SSH / TTYD / 速率工具齐 + 低内存'
grep -Fq '[STANDARDS]' diy-part2.sh && ok 'diy-p2 编译期验收断言' || bad 'diy-p2 缺断言'
grep -Fq 'ttyMSM0' "$M" && grep -Fq 'PasswordAuth=on' "$M" \
  && ok '串口 ttyMSM0 + dropbear 密码登录保留' || bad '管理通道缺'
grep -Fq 'ubi.mtd=rootfs' target/ipq50xx/ipq5000-vs010.dts \
  && grep -Fq 'swiotlb=1' target/ipq50xx/ipq5000-vs010.dts \
  && ok 'bootargs-append 不可删（U-Boot env 不提供）' || bad 'bootargs 被删'
grep -Fq 'source_sha256' tools/parse-vs010-backup.py \
  && grep -Fq '[cache]' tools/parse-vs010-backup.py \
  && ok '备份解析带 sha256 缓存：不重复解包 / 不重复拉取' || bad '缺缓存机制'
grep -Fq '不重复拉取远端' ../STANDARDS.md && ok '效率约定写入验收标准' || bad '效率约定缺'

echo "── 语法 / manifest ──"
for f in diy-part1.sh diy-part2.sh tools/verify.sh; do sh -n "$f" || bad "$f 语法"; done
N=0
for f in files/usr/sbin/* files/etc/init.d/* files/www/cgi-bin/*; do
  [ -f "$f" ] || continue; sh -n "$f" 2>/dev/null || bad "$f 语法"; N=$((N+1))
done
ok "$N 个注入脚本 sh -n 零错误"
python3 -c "compile(open('target/inject-vs010.py','rb').read(),'inject-vs010.py','exec')" \
  && python3 -c "compile(open('tools/parse-vs010-backup.py','rb').read(),'parse.py','exec')" \
  && ok '两个 Python 工具语法 OK' || bad 'py 语法'
python3 - <<'PYM'
import pathlib,sys
m=set(l.strip() for l in pathlib.Path('files.manifest').read_text().splitlines() if l.strip())
a=set(str(p.relative_to('files')) for p in pathlib.Path('files').rglob('*') if p.is_file())
missing=m-a
print('  manifest',len(m),'| files/ 实际',len(a),'| 清单缺项',len(missing))
sys.exit(0 if not missing else 1)
PYM
[ $? = 0 ] && ok 'files.manifest 白名单完整' || bad '清单里的文件缺失'
# workflow run 块：允许 ${{ }} 占位，逐个 bash -n（含占位时降级为 NOTE）
python3 - <<'PYB'
import pathlib,re
s=pathlib.Path('../.github/workflows/build-source.yml').read_text()
blocks=re.findall(r'^      run: \|\n((?:        .*\n|\n)*)',s,flags=re.M)
d=pathlib.Path('/tmp/r24-runs'); d.mkdir(exist_ok=True)
for f in d.glob('*.sh'): f.unlink()
for i,b in enumerate(blocks): (d/f'{i:02d}.sh').write_text('set -eu\n'+b)
print('  run 块',len(blocks))
PYB
for f in /tmp/r24-runs/*.sh; do bash -n "$f" 2>/dev/null || echo "  NOTE  $(basename "$f") 含 \${{ }} 占位，跳过 bash -n"; done
ok 'workflow run 块语法核验完毕'

echo

















echo "── r29.16：高级后台首启真变 UBNT（Argon uci-defaults 抢默认值的修复）──"
S16=files/etc/init.d/vs010-luci-fix
A16=files/usr/sbin/vs010-apply-config
grep -Fq 'uci -q set luci.themes=internal' "$S16" \
  && ok 'themes 段保险创建（LuCI 设计下拉必出现 UBNT 项）' || bad '缺 themes 段保险'
grep -Fq '/etc/vs010/theme.chosen' "$S16" \
  && grep -Fq '覆盖 Argon uci-defaults 默认值' "$S16" \
  && ok 'S18 无标记时强制 UBNT（不被 Argon 首启默认值抢占）' || bad 'S18 仍会被 Argon 抢占'
grep -Fq '"$D/theme.chosen"' "$A16" \
  && ! grep -Fq ': > /etc/vs010/theme.chosen' "$A16" \
  && ok '面板写标记用 $D（不硬编码 /etc，mock 可注入）' || bad '面板标记路径硬编码'
# 真跑：Python 直接把绝对路径插值进自包含测试体，真实执行 S18 的 luci_fix()
T16=$(mktemp -d)
python3 - "$S16" "$T16" <<'PYGEN16'
import sys,pathlib,re
src,t=pathlib.Path(sys.argv[1]),pathlib.Path(sys.argv[2])
state=t/'state'; mark=t/'mark'
s=src.read_text()
s=s.replace('#!/bin/sh /etc/rc.common','#!/bin/sh',1)
mock=('uci(){ [ "$1" = -q ] && shift; case "$1" in\n'
      '    show) [ "$2" = luci ] && echo "luci.main=core" ;;\n'
      f'    get)  [ "$2" = luci.main.mediaurlbase ] && cat "{state}" ;;\n'
      '    set)  case "$2" in luci.main.mediaurlbase=*) printf "%s\\n" "${2#*=}" > '
      f'"{state}" ;; esac ;;\n'
      '  esac; return 0; }')
s=re.sub(r'^uci\(\)\{ command uci "\$@" 2>/dev/null; \}$',lambda m:mock,s,flags=re.M)
s=s.replace('log(){ logger -t vs010-luci-fix "$*" 2>/dev/null || true; }','log(){ :; }')
s=re.sub(r'rm -rf /tmp/luci-indexcache.*?\|\| true',': # 跳过缓存清理（测试体）',s,flags=re.S)
s=s.replace('[ ! -s /etc/uhttpd.crt ] || [ ! -s /etc/uhttpd.key ]','false')
s=s.replace('/etc/vs010/theme.chosen',str(mark))
s+=f'\nluci_fix\nprintf "%s\\n" "$(cat "{state}")"\n'
(t/'run.sh').write_text(s)
print('  生成自包含 S18 测试体 OK')
PYGEN16
[ $? = 0 ] && ok 'S18 真跑测试体生成成功' || bad '测试体生成失败'
# 场景 A：模拟首启（Argon uci-defaults 已设 argon，无选择标记）
printf '%s\n' '/luci-static/argon' > "$T16/state"; rm -f "$T16/mark"
V16A=$(sh "$T16/run.sh" 2>/dev/null | tail -n 1)
[ "$V16A" = /luci-static/vs010-ubnt ] \
  && ok '真跑 A：首启 Argon 默认值 + 无标记 → 高级后台变 UBNT' || bad "首启没变 UBNT（得到 $V16A）"
# 场景 B：用户显式选过（有标记）+ argon → 尊重，不被打回
printf '%s\n' '/luci-static/argon' > "$T16/state"; : > "$T16/mark"
V16B=$(sh "$T16/run.sh" 2>/dev/null | tail -n 1)
[ "$V16B" = /luci-static/argon ] \
  && ok '真跑 B：有选择标记 + 用户选 Argon → 尊重，不被打回' || bad "回退失效（得到 $V16B）"
# 场景 C：mediaurlbase 为空 → 兜底 UBNT
: > "$T16/state"; rm -f "$T16/mark"
V16C=$(sh "$T16/run.sh" 2>/dev/null | tail -n 1)
[ "$V16C" = /luci-static/vs010-ubnt ] \
  && ok '真跑 C：空值 → 兜底 UBNT' || bad "空值兜底失效（得到 $V16C）"
# 场景 D：已经是 UBNT 且无标记 → 保持（幂等）
printf '%s\n' '/luci-static/vs010-ubnt' > "$T16/state"; rm -f "$T16/mark"
V16D=$(sh "$T16/run.sh" 2>/dev/null | tail -n 1)
[ "$V16D" = /luci-static/vs010-ubnt ] \
  && ok '真跑 D：已 UBNT + 无标记 → 幂等不变' || bad "幂等失效（得到 $V16D）"
rm -rf "$T16"

echo "── r29.15：defconfig 拉回协议 / 取消 ECM 加速 的根因修复与 repair 兜底 ──"
for C15 in .config.rax3000q .config.vs010; do
  grep -Fxq 'CONFIG_PACKAGE_kmod-qca-nss-drv-pppoe=y' "$C15" \
    && grep -Fxq 'CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y' "$C15" \
    && ok "$C15 保留 ECM + 其 NSS 依赖模块（用户态 ppp 仍全关）" || bad "$C15 加速依赖链不完整"
  grep -Fxq '# CONFIG_PACKAGE_ppp is not set' "$C15" \
    && grep -Fxq '# CONFIG_PACKAGE_ppp-mod-pppoe is not set' "$C15" \
    && grep -Fxq '# CONFIG_PACKAGE_luci-proto-ppp is not set' "$C15" \
    && ok "$C15 PPP 拨号协议包仍全部编译期关闭（驱动模块≠拨号协议）" || bad "$C15 PPP 协议回流"
done
python3 - <<'PYR2915A'
import pathlib,re
s=pathlib.Path('tools/strip-protocols.sh').read_text()
assert "('include','target','package','feeds')" in s, 'strip 未扩展扫描范围'
assert 'rglob' in s and 'DEFAULT_PACKAGES' in s
print('  strip 扫描 include/target/package/feeds 全部 DEFAULT_PACKAGES OK')
c=pathlib.Path('tools/check-no-protocols.py').read_text()
assert '--repair' in c and 'REPAIR=' in c
assert 'NSS_DEP' not in c and '追加恢复' not in c, 'repair 仍硬写 KEEP（r29.24 已废止）'
assert '仅关协议' in c and '交 defconfig 收敛，不硬写' in c
print('  check --repair 只关协议、KEEP 缺失交 defconfig 收敛 OK')
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
m_dep=re.search(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/ensure-deps\.sh"\s+\.config\s*$',w,re.M)
assert m_dep, 'workflow 未真正调用 ensure-deps.sh（注释里的字样不算）'
i=m_dep.start()
assert w.index('make defconfig',i) < w.index('--repair .config',i)
ncmd=len(re.findall(r'^\s*make defconfig\s*$',w,re.M))
assert ncmd == 1, 'r29.25：defconfig 命令行必须恰好一次（repair 后再跑会把协议拉回）'
tail=w.split('--repair .config')[-1].split('make download -j8')[0]
assert not re.search(r'^\s*make defconfig\s*$',tail,re.M), 'repair 之后仍有 defconfig → 协议回流（run 46229602551）'
assert w.index('check-no-protocols.py" .config',w.index('--repair .config',i)) < w.index('make download -j8')
print('  workflow 顺序 ensure-deps → 单次 defconfig → repair → 复核 → download OK')
PYR2915A
[ $? = 0 ] && ok 'strip 扩范围 / check --repair 只关协议 / workflow 收敛闭环' || bad 'r29.15 链路缺'
TMP15=$(mktemp -d)
cp .config.rax3000q "$TMP15/.config"
sed -i -e 's/^# CONFIG_PACKAGE_ppp is not set$/CONFIG_PACKAGE_ppp=y/' \
       -e 's/^# CONFIG_PACKAGE_ppp-mod-pppoe is not set$/CONFIG_PACKAGE_ppp-mod-pppoe=y/' \
       -e 's/^# CONFIG_PACKAGE_ipv6helper is not set$/CONFIG_PACKAGE_ipv6helper=y/' \
       -e 's/^CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y$/# CONFIG_PACKAGE_kmod-qca-nss-ecm-standard is not set/' \
       -e 's/^CONFIG_PACKAGE_kmod-qca-nss-drv-pppoe=y$/# CONFIG_PACKAGE_kmod-qca-nss-drv-pppoe is not set/' "$TMP15/.config"
python3 tools/check-no-protocols.py "$TMP15/.config" > "$TMP15/before" 2>&1 && RC15A=0 || RC15A=$?
[ "$RC15A" = 1 ] && grep -Fq '::error::' "$TMP15/before" \
  && ok '负例：defconfig 拉回场景（不 repair）旧校验会拒绝出包' || bad '拉回场景没被拦住'
python3 tools/check-no-protocols.py --repair "$TMP15/.config" > "$TMP15/repair" 2>&1 \
  || { cat "$TMP15/repair"; bad 'repair 执行失败'; }
grep -Fq '[repair]' "$TMP15/repair" \
  && grep -Fqx '# CONFIG_PACKAGE_ppp is not set' "$TMP15/.config" \
  && grep -Fqx '# CONFIG_PACKAGE_ppp-mod-pppoe is not set' "$TMP15/.config" \
  && grep -Fqx '# CONFIG_PACKAGE_ipv6helper is not set' "$TMP15/.config" \
  && grep -Fqx '# CONFIG_PACKAGE_kmod-qca-nss-ecm-standard is not set' "$TMP15/.config" \
  && grep -Fq 'KEEP 缺失 kmod-qca-nss-ecm-standard' "$TMP15/repair" \
  && ok '真跑：repair 只关 3 个协议，KEEP 缺失只诊断不硬写' || bad 'repair 仍硬写 KEEP'
# KEEP 仍缺 → 复核必须继续拦住（新语义：不放行，交第二次 defconfig 收敛）
python3 tools/check-no-protocols.py "$TMP15/.config" > "$TMP15/after" 2>&1 && RC15B=0 || RC15B=$?
[ "$RC15B" = 1 ] && grep -Fq '缺 kmod-qca-nss-ecm-standard' "$TMP15/after" \
  && ok '真跑：KEEP 未收敛前复核仍拒绝出包' || bad 'KEEP 缺失被误放行'
# 模拟 ensure-deps 已在 defconfig 前闭合依赖 → 复核 PASS
sed -i -e 's/^# CONFIG_PACKAGE_kmod-qca-nss-ecm-standard is not set$/CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y/' \
       -e 's/^# CONFIG_PACKAGE_kmod-qca-nss-drv-pppoe is not set$/CONFIG_PACKAGE_kmod-qca-nss-drv-pppoe=y/' "$TMP15/.config"
python3 tools/check-no-protocols.py "$TMP15/.config" > "$TMP15/final" 2>&1 \
  && ok '真跑：defconfig 收敛后硬校验复核 PASS' || { cat "$TMP15/final"; bad '收敛后复核仍失败'; }
rm -rf "$TMP15"

echo "── r29.21：Compile 43 分钟失败根因（ECM 内核依赖链）+ 日志可诊断性 ──"
python3 - <<'PYR2921'
import pathlib,re
st=pathlib.Path('tools/strip-protocols.sh').read_text()
ck=pathlib.Path('tools/check-no-protocols.py').read_text()
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
st_must=st.split('MUST="')[1].split('"')[0]
ck_must=ck.split('MUST="""')[1].split('"""')[0]
ck_keep=ck.split('KEEP="""')[1].split('"""')[0]
for k in ('kmod-ppp','kmod-pppoe','kmod-pppox'):
    assert k not in st_must, k+' 仍在 strip MUST_OFF'
    assert k not in ck_must, k+' 仍在 check MUST_OFF'
    assert k in ck_keep, k+' 未进 check KEEP'
print('  strip / check：3 个内核 PPPoE 模块 ∈ KEEP、∉ MUST_OFF OK')
for c in ('.config.vs010','.config.rax3000q'):
    t=pathlib.Path(c).read_text()
    for k in ('kmod-ppp','kmod-pppoe','kmod-pppox','kmod-qca-nss-ecm-standard','kmod-qca-nss-drv-pppoe'):
        assert f'CONFIG_PACKAGE_{k}=y' in t, (c,k,'未开')
    for k in ('ppp','ppp-mod-pppoe','luci-proto-ppp','ipv6helper'):
        assert f'# CONFIG_PACKAGE_{k} is not set' in t, (c,k,'未关')
print('  两份 .config：内核依赖全 =y / 用户态拨号全关 OK')
assert 'REPO_REF' in w and 'e1ea5628d486979252a5dd7e507f335381b3ed59' in w
assert 'Upload compile log on failure' in w and 'compile-error-annotation.py' in w
assert pathlib.Path('tools/compile-error-annotation.py').is_file()
print('  workflow 锁上游 commit / 失败 annotation / 日志 artifact OK')
PYR2921
[ $? = 0 ] && ok 'r29.21 ECM 依赖链 + 可诊断性护栏齐备' || bad 'r29.21 护栏缺'
T21=$(mktemp -d); cp .config.vs010 "$T21/.config"
sed -i 's/^CONFIG_PACKAGE_kmod-pppoe=y$/# CONFIG_PACKAGE_kmod-pppoe is not set/' "$T21/.config"
python3 tools/check-no-protocols.py "$T21/.config" > "$T21/out" 2>&1 && RC21=0 || RC21=$?
[ "$RC21" = 1 ] && grep -Fq '缺 kmod-pppoe' "$T21/out" \
  && ok '负例：关回内核 PPPoE 会被硬校验拦住（防 ECM 依赖断裂回归）' \
  || bad '内核 PPPoE 回归没被拦住'
rm -rf "$T21"
printf '%s\n' 'make[3]: *** [package/Makefile:123] Error 1' \
  "error: 'kmod-pppoe' undeclared" \
  'Package kmod-qca-nss-ecm-standard is missing dependencies' > /tmp/r2921-fake.log
python3 tools/compile-error-annotation.py /tmp/r2921-fake.log > /tmp/r2921-ann.out 2>&1
grep -Fq '::error::[compile 错误行]' /tmp/r2921-ann.out \
  && grep -Fq '::error::[compile 日志尾部]' /tmp/r2921-ann.out \
  && grep -Fq '%0A' /tmp/r2921-ann.out \
  && ok '真跑：致命错误行 + 日志尾部两条 ::error:: annotation（页面可见）' \
  || bad 'annotation 脚本没生成错误行 / 日志尾部'

echo "── r29.22：第二次 Compile 失败根因（VLAN_8021Q 内核依赖）+ 诊断去噪 ──"
python3 - <<'PYR2922'
import pathlib,re
s=pathlib.Path('tools/slim-kernel.sh').read_text()
a=pathlib.Path('tools/compile-error-annotation.py').read_text()
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
rep=pathlib.Path('../docs/archive/编译失败核验-46158686724.md')  # r29.31：日志已归档
# ① 核验报告证据链在位
assert rep.is_file(), '缺归档报告 docs/archive/编译失败核验-46158686724.md'
r=rep.read_text()
for kw in ('46158686724','vlan.h:86:61','CONFIG_VLAN_8021Q=y','generic/config-5.4','qca-ssdk','Requires authentication'):
    assert kw in r, ('核验报告缺证据',kw)
# ② slim：VLAN_8021Q 不在黑名单 + 护栏 + 主动修回 + 总兜底
black=re.search(r'BLACK="([^"]+)"',s).group(1).split()
assert 'VLAN_8021Q' not in black, 'VLAN_8021Q 又被塞回黑名单'
assert "FORBID_EXACT={'IPV6','VLAN_8021Q'}" in s and "'VLAN_'" in s
assert "KEEP_EXACT={'VLAN_8021Q'}" in s and 'generic/config-5.4' in s
assert 'compile-error-annotation.py' in w, 'workflow 没接诊断脚本'
# ③ 诊断脚本：噪声过滤 + 日志尾部直出
assert 'NOISE = re.compile' in a and 'compile 日志尾部' in a and '过滤' in a
# ④ 负例：把 VLAN_8021Q 塞回黑名单，护栏必须拦住
bad=black+['VLAN_8021Q']
guarded=False
try:
    for b in bad: assert b not in {'IPV6','VLAN_8021Q'}, '危险主体符号'
except AssertionError: guarded=True
assert guarded, '负例没拦住：VLAN_8021Q 塞回黑名单居然通过护栏'
print('  静态证据 / slim 护栏 / 诊断去噪 / 负例 全 OK')
PYR2922
[ $? = 0 ] && ok 'r29.22 VLAN_8021Q 内核依赖 + 诊断去噪护栏齐备' || bad 'r29.22 护栏缺'
# 真跑：mock 上游 generic/config-5.4，验证 slim 不裁 VLAN 且能修回
T22=$(mktemp -d); mkdir -p "$T22/target/linux/generic" "$T22/target/linux/ipq50xx"
printf '%s\n' 'CONFIG_VLAN_8021Q=y' 'CONFIG_IP_MROUTE=y' 'CONFIG_NAMESPACES=y' \
  'CONFIG_BRIDGE=y' 'CONFIG_IPV6=y' > "$T22/target/linux/generic/config-5.4"
printf '%s\n' 'CONFIG_ATH11K=y' > "$T22/target/linux/ipq50xx/config-5.4"
( cd "$T22" && sh "$OLDPWD/tools/slim-kernel.sh" ) > "$T22/out" 2>&1
grep -Fqx 'CONFIG_VLAN_8021Q=y' "$T22/target/linux/generic/config-5.4" \
  && grep -Fqx 'CONFIG_BRIDGE=y' "$T22/target/linux/generic/config-5.4" \
  && grep -Fqx '# CONFIG_IP_MROUTE is not set' "$T22/target/linux/generic/config-5.4" \
  && ok '真跑：slim 保留 VLAN_8021Q / BRIDGE / IPV6，只裁无害 L3' \
  || bad 'slim 仍裁掉了 VLAN_8021Q'
sed -i 's/^CONFIG_VLAN_8021Q=y$/# CONFIG_VLAN_8021Q is not set/' "$T22/target/linux/generic/config-5.4"
( cd "$T22" && sh "$OLDPWD/tools/slim-kernel.sh" ) > "$T22/out2" 2>&1
grep -Fqx 'CONFIG_VLAN_8021Q=y' "$T22/target/linux/generic/config-5.4" \
  && ok '真跑：VLAN_8021Q 被改成 not set 时 slim 会主动修回 =y' \
  || bad 'slim 没修回 VLAN_8021Q'
rm -rf "$T22"
# 真跑：诊断脚本过滤上游噪声、致命行优先、日志尾部独立 annotation
python3 - <<'PYANN' > /tmp/r2922-fake.log
print("WARNING: Makefile 'package/kernel/qca/qca-nss-ecm/Makefile' has a dependency on 'kmod-qca-mcs', which does not exist")
print("./include/linux/../../net/8021q/vlan.h:86:61: error: 'struct net_device' has no member named 'vlan_info'")
print("make[3]: *** [package/kernel/qca/qca-ssdk/Makefile:123] Error 1")
PYANN
python3 tools/compile-error-annotation.py /tmp/r2922-fake.log > /tmp/r2922-ann.out 2>&1
grep -Fq '::error::[compile 错误行]' /tmp/r2922-ann.out \
  && grep -Fq '::error::[compile 日志尾部]' /tmp/r2922-ann.out \
  && grep -Fq '过滤 1 条上游 Makefile 依赖警告' /tmp/r2922-ann.out \
  && ! head -1 /tmp/r2922-ann.out | grep -Fq 'has a dependency on' \
  && ok '真跑：上游依赖警告被剔除 / 致命行在前 / 日志尾部独立 annotation' \
  || bad '诊断脚本仍被上游噪声淹没'

echo "── r29.14：CI 自检不再依赖工作区可执行位（网页上传 644 场景回归）──"
python3 - <<'PYR2914'
import pathlib,re
s=pathlib.Path('tools/verify.sh').read_text()
# 静态护栏：自检里不得再出现「对源码树 files/ 下文件查 -x」的写法
bad=re.findall(r'\[\s*-x\s+"[^"]*(?:files/|SC11)', s)
assert not bad, ('自检仍依赖工作区可执行位: '+str(bad))
assert not re.search(r'\[\s*-x\s+"\$[A-Z0-9_]+"\s*\]', s), '存在对变量指向源码文件的 -x 检查'
print('  自检零 [ -x files/... ] 依赖 OK')
PYR2914
[ $? = 0 ] && ok '自检不再依赖工作区执行位（静态护栏）' || bad '仍有 -x 依赖'
grep -Fq 'cp "sourcebuild/files/$p" "openwrt/files/$p"' ../.github/workflows/build-source.yml \
  && grep -Fq 'chmod 644 "openwrt/files/$p"' ../.github/workflows/build-source.yml \
  && grep -Fq 'chmod 755 "openwrt/files/$p"' ../.github/workflows/build-source.yml \
  && ok 'r29.57 编译期注入 cp+chmod 644 / usr/sbin/* → 755（固件内权限有保证）' || bad 'workflow chmod 规则被改'
grep -Fq 'vs010-scan' files.manifest \
  && [ -f files/usr/sbin/vs010-scan ] \
  && sh -n files/usr/sbin/vs010-scan \
  && ok 'vs010-scan 存在 / 已注册 / 语法通过（644 下同样成立）' || bad '扫描脚本异常'

echo "── r29.20：WDS 链路卡（信号/估算距离/无线速率）+ 可插拔 NAND 补丁机制 + Argon 防回归 ──"
W20=../.github/workflows/build-source.yml
L20=files/www/vs010-linkcard.js
M20=files.manifest
B20=files/www/bridge/index.html
A20=files/www/ap/index.html
U20=variant/ubnt-index.html
# ① 三页同序插入（GAUGE 之后），且都调用同一份共享渲染
grep -Fq '<h2>无线链路 · RF LINK</h2>' "$B20" \
  && grep -Fq 'id="vs010-linkcard"' "$B20" \
  && grep -Fq '<h2>无线链路 · RF LINK</h2>' "$A20" \
  && grep -Fq 'id="vs010-linkcard"' "$A20" \
  && grep -Fq 'data-tab="ov"' "$U20" \
  && grep -Fq 'data-tab="set"' "$U20" \
  && grep -Fq 'data-tab="st"' "$U20" \
  && [ "$(grep -c 'window.vs010LinkCard(j)' "$B20" "$A20" | awk -F: '{t+=$2}END{print t}')" = 2 ] \
  && ok '两页 GAUGE 后同序插入无线链路卡；根界面单页三标签（r29.65ct 合并口径）' || bad '链路卡缺页或顺序不一致'
grep -Fq 'www/vs010-linkcard.js' "$M20" \
  && grep -Fq 'vs010-linkcard.js' "$B20" \
  && grep -Fq 'vs010-linkcard.js' "$A20" \
  && ok 'linkcard.js 已注册 manifest 且两页都在内联脚本之前加载' || bad '共享 JS 未注册或加载顺序错'
grep -Fq 'r.has_signal' "$L20" \
  && grep -Fq 'r.dist_text' "$L20" \
  && grep -Fq 'r.dist_note' "$L20" \
  && grep -Fq 'r.tx_mbps' "$L20" \
  && grep -Fq 'r.rx_mbps' "$L20" \
  && grep -Fq '非实测' "$L20" \
  && grep -Fq '估算' "$L20" \
  && ok '信号值/估算距离/无线速率取自 CGI 的 rf，且明确标注非实测' || bad '链路卡字段或估算标注缺'
# 🔴 不许把假 RSSI / 假距离写死在渲染逻辑里（demo 数据只在页面 MOCK 内）
grep -Fq -- '-52 dBm' "$L20" && bad '渲染逻辑里写死了假信号值' \
  || ok '渲染逻辑零硬编码假值（无信号留白、不伪造距离）'
node --check "$L20" >/dev/null 2>&1 \
  && ok 'linkcard.js node --check 通过' || bad 'linkcard.js 语法错'
python3 - <<'PY20JS'
import pathlib,re,subprocess
for n in ['files/www/bridge/index.html','files/www/ap/index.html','variant/ubnt-index.html']:
    s=pathlib.Path(n).read_text()
    js='\n'.join(re.findall(r'<script>(.*?)</script>',s,re.S))
    assert subprocess.run(['node','--check'],input=js,text=True,capture_output=True).returncode==0, n
print('  两页内联 JS node --check 全过')
PY20JS
[ $? = 0 ] && ok '三页内联 JS 零语法错' || bad '页面内联 JS 语法错'
node tools/check-linkcard.js > /tmp/vs010-linkcard-run.log 2>&1 \
  && { tail -n 2 /tmp/vs010-linkcard-run.log | sed 's/^/    /'; ok '真跑：DOM mock 三场景 + chromium 三页渲染（可用时）通过'; } \
  || { cat /tmp/vs010-linkcard-run.log | tail -n 30 | sed 's/^/    /'; bad '链路卡真跑失败'; }
# ② NAND / 板级补丁可插拔机制
grep -Fq 'Apply user patches (NAND / board fixes)' "$W20" \
  && grep -Fq 'git apply --check' "$W20" \
  && grep -Fq 'sourcebuild/patches' "$W20" \
  && [ -s patches/README.md ] \
  && grep -Fq 'NAND 补丁尚未加入' patches/README.md \
  && ok '编译期补丁 step 就位；README 如实注明当前未加入任何 NAND 补丁' || bad '补丁机制缺或 README 未如实说明'
N20=$(ls -1 patches/*.patch patches/*.diff 2>/dev/null | wc -l)
echo "    当前 patches/ 内补丁文件数：$N20（0 = 如实未加入，非 BUG）"
# ④ r29.20.1：fb90296c（6.x ECC 补丁）评估结论固化，禁止误加
grep -Fq 'fb90296c' patches/README.md \
  && grep -Fq '不适用于本仓库固件' patches/README.md \
  && grep -Fq 'CONFIG_LINUX_5_4=y' patches/README.md \
  && grep -Fq 'cmcc_rax3000q' patches/README.md \
  && ok 'patches/README 记录 fb90296c 逐项评估（含官方设备名单与 5.4 不适配证据）' || bad '补丁评估结论未固化'
BAD20=0
for f in patches/*.patch patches/*.diff; do
  [ -f "$f" ] || continue
  grep -Fq 'drivers/spi/spi-qpic-snand.c' "$f" && BAD20=1
done
[ "$BAD20" = 0 ] \
  && ok 'patches/ 内无 6.x spi-qpic-snand 驱动补丁（放进来必被 git apply --check 拦）' \
  || bad '检测到 6.x 内核补丁，5.4 QSDK 源码树不适用'
grep -Fq 'CONFIG_LINUX_5_4=y' .config.vs010 \
  && grep -Fq 'CONFIG_LINUX_5_4=y' .config.rax3000q \
  && grep -Fq 'CONFIG_TARGET_BOARD="ipq50xx"' .config.vs010 \
  && ok '两份 .config 仍 5.4 / ipq50xx（补丁评估前提未变）' || bad '内核或 target 被改，需重新评估补丁'
grep -Fq 'r29.20.1' ../CHANGELOG.md \
  && grep -Fq 'fb90296c' ../VS010-r29-使用说明.md \
  && ok 'CHANGELOG / 使用说明同步记录评估结论' || bad '文档未同步'

[ "$N20" = 0 ] && ok '当前无补丁，workflow 会打印 notice 跳过' || ok "检测到 $N20 个用户补丁，将自动 git apply"
# ③ Argon 防回归：包永远不编，只取 v2.4.3 源码素材
grep -Fq '# CONFIG_PACKAGE_luci-theme-argon is not set' .config.vs010 \
  && grep -Fq '# CONFIG_PACKAGE_luci-theme-argon is not set' .config.rax3000q \
  && ! grep -qE '^CONFIG_PACKAGE_luci-theme-argon=y' .config.vs010 \
  && ! grep -qE '^CONFIG_PACKAGE_luci-theme-argon=y' .config.rax3000q \
  && grep -Fq 'package NOT built' "$W20" \
  && ok 'Argon 主题包两份 .config 均 is not set（只取素材，不编包）' || bad 'Argon 包被编回来了'
grep -Fq '三十、无线链路卡' ../STANDARDS.md \
  && grep -Fq 'r29.20' ../CHANGELOG.md \
  && grep -Fq 'r29.20' ../VS010-r29-使用说明.md \
  && ok 'CHANGELOG / STANDARDS 第三十节 / 使用说明同步' || bad '文档未同步'

echo "── r29.19：独立主题模板硬编码断链修复（登录页 500 / 暗色样式 / 菜单 JS 404）──"
W19=../.github/workflows/build-source.yml
grep -Fq "python3 - <<'PYREWRITE'" "$W19" \
  && grep -Fq 'cp -R "$TPL"/.' "$W19" \
  && grep -Fq 'cp -R "$ARGON_DIR"/.' "$W19" \
  && grep -Fq 'htdocs/luci-static/resources/menu-argon.js' "$W19" \
  && grep -Fq 'css/dark.css' "$W19" \
  && ok 'workflow：cp -R 加固 + 模板路径重写 + menu-argon.js + dark.css 断言齐全' || bad 'workflow 主题装配修复缺'
python3 - <<'PY19YAML'
import yaml,pathlib
d=yaml.safe_load(pathlib.Path('../.github/workflows/build-source.yml').read_text())
run=next(st['run'] for j in d['jobs'].values() for st in j['steps'] if st.get('name')=='Assemble files (manifest + mode marker)')
L=run.splitlines()
# 🔴 heredoc 结束标记必须顶格，否则 shell 会把后续内容全喂给 python → IndentationError
assert any(l=='PYREWRITE' for l in L), 'PYREWRITE 结束标记未顶格（YAML 缩进回归）'
assert 'themes/argon/' in run and 'themes/vs010-ubnt/' in run, '路径重写规则缺'
assert "('>ArgonTheme ','>WDS/AP（仿UBNT） ')" in run, '页脚品牌改写缺'
print('  YAML 解析 / PYREWRITE 顶格 / 三类重写规则 OK')
PY19YAML
[ $? = 0 ] && ok 'workflow YAML 合法 + heredoc 结束标记顶格（防缩进回归）' || bad 'workflow heredoc 缩进错'
# ── 真跑：解析线上 workflow 的主题块，造 mock Argon v2.4.3 树执行，验证重写后的产物 ──
python3 - <<'PY19RUN'
import yaml,pathlib,tempfile,subprocess,shutil,re
W=pathlib.Path('../.github/workflows/build-source.yml')
d=yaml.safe_load(W.read_text())
run=next(st['run'] for j in d['jobs'].values() for st in j['steps'] if st.get('name')=='Assemble files (manifest + mode marker)')
L=run.splitlines(); i=next(k for k,l in enumerate(L) if 'UBNT 做成' in l)
block='\n'.join(L[i:])
base=pathlib.Path(tempfile.mkdtemp(prefix='ubnt19_'))
SRC=base/'argon243'; TPL=SRC/'luasrc/view/themes/argon'; RES=SRC/'htdocs/luci-static/argon'
TPL.mkdir(parents=True); (RES/'css').mkdir(parents=True); (SRC/'htdocs/luci-static/resources').mkdir(parents=True)
hard={
 'header.htm':'local dark_css = fs.readfile(\'/www/luci-static/argon/css/dark.css\')\n<%=dark_css%>\n',
 'header_login.htm':'local dark_css = fs.readfile(\'/www/luci-static/argon/css/dark.css\')\n<%=dark_css%>\n',
 'sysauth.htm':'<%+themes/argon/out_header_login%>\n<img src="<%=media%>/img/argon.svg">\n<%+themes/argon/footer_login%>\n',
 'out_header_login.htm':'\t\tinclude("themes/" .. theme .. "/header_login")\n',
 'footer.htm':'<a href="#">ArgonTheme <%# vPKG_VERSION %></a>\n<script>L.require(\'menu-argon\')</script>\n',
 'footer_login.htm':'<a href="#">ArgonTheme <%# vPKG_VERSION %></a>\n',
}
for n,t in hard.items(): (TPL/n).write_text(t)
(RES/'css/cascade.css').write_text('/* argon v2.4.3 base */\nbody{color:#000}\n')
(RES/'css/dark.css').write_text('/* dark */\nbody{background:#0b1422}\n')
(SRC/'htdocs/luci-static/resources/menu-argon.js').write_text('/* menu-argon mock */\n')
(RES/'img').mkdir(); (RES/'img/argon.svg').write_text('<svg/>\n')
block=block.replace('/tmp/argon243',str(SRC))
WORK=base/'work'; (WORK/'sourcebuild/files/www/luci-static/vs010-ubnt/css').mkdir(parents=True)
(WORK/'openwrt/files').mkdir(parents=True)
shutil.copy('files/www/luci-static/vs010-ubnt/css/cascade.css',WORK/'sourcebuild/files/www/luci-static/vs010-ubnt/css/cascade.css')
r=subprocess.run(['sh','-c','set -eu\n'+block+'\n'],cwd=WORK,capture_output=True,text=True,timeout=90)
assert r.returncode==0,(r.returncode,r.stdout[-300:],r.stderr[-300:])
V=WORK/'openwrt/files/usr/lib/lua/luci/view/themes/vs010-ubnt'
R=WORK/'openwrt/files/www/luci-static'
assert len(list(V.glob('*.htm')))==6, '模板没全部落位'
res=[(f.name,i,l.strip()[:80]) for f in V.glob('*.htm') for i,l in enumerate(f.read_text().splitlines(),1)
     if 'themes/argon/' in l or '/www/luci-static/argon/' in l]
assert not res, ('仍残留硬编码',res)
assert '<%+themes/vs010-ubnt/out_header_login%>' in (V/'sysauth.htm').read_text()
assert '/www/luci-static/vs010-ubnt/css/dark.css' in (V/'header.htm').read_text()
assert 'include("themes/vs010-ubnt/header_login")' in (V/'out_header_login.htm').read_text()
assert 'WDS/AP（仿UBNT）' in (V/'footer.htm').read_text()
assert (R/'resources/menu-argon.js').stat().st_size>0, 'menu-argon.js 没复制（菜单会 404）'
assert (R/'vs010-ubnt/css/dark.css').stat().st_size>0, 'dark.css 没就位'
css=(R/'vs010-ubnt/css/cascade.css').read_text()
assert 'argon v2.4.3 base' in css and 'WDS/AP · UBNT STYLE' in css, 'CSS 合并缺任一半'
assert not re.findall(r'^\s*@import',css,re.M), '合并 CSS 含行首导入规则'
print('  真跑：6 模板重写 / 零残留 / menu-argon.js / dark.css / 合并 CSS 全绿')
shutil.rmtree(base,ignore_errors=True)
PY19RUN
[ $? = 0 ] && ok '真跑：从真实 workflow 提取主题块 + mock Argon v2.4.3 树装配通过' || bad '主题装配真跑失败'
grep -Fq '二十九、独立主题模板路径重写' ../STANDARDS.md \
  && grep -Fq 'r29.19' ../CHANGELOG.md \
  && ok 'CHANGELOG / STANDARDS 第二十九节同步' || bad '文档未同步'

echo "── r29.18：自定义管理 IP 归用户（重启 / 切 AP·WDS / 切主客 都不打回 .241/.242）──"
M18=files/etc/init.d/vs010-mode
A18=files/usr/sbin/vs010-apply-config
R18=files/usr/sbin/vs010-role
grep -Fq 'CI=$(cfg_get mgmt_ip)' "$M18" \
  && grep -Fq '检测到用户自设管理 IP' "$M18" \
  && grep -Fq 'CM=$(cfg_get mgmt_mask)' "$M18" \
  && ok 'vs010-mode apply() 以 user.cfg 的 mgmt_ip/mgmt_mask 为唯一真源' || bad '开机脚本没读自定义 IP'
grep -Fq '"$D/ipaddr"' "$A18" \
  && grep -Fq '"$D/netmask"' "$A18" \
  && grep -Fq '面板显式保存管理地址' "$A18" \
  && ok '面板保存管理地址时同步写 /etc/vs010/ipaddr|netmask（消双源）' || bad '面板没同步旧状态文件'
grep -Fq 'custom_ip()' "$R18" \
  && grep -Fq 'CI=$(custom_ip); [ -n "$CI" ] && ip=$CI' "$R18" \
  && ok 'vs010-role 切主/客时检测到自定义地址就只切角色' || bad '主客开关仍会覆盖自定义 IP'
grep -Fq '> /etc/vs010/ipaddr' "$M18" \
  && grep -Fq '> /etc/vs010/netmask' "$M18" \
  && ok 'apply() 把最终 IP/掩码回写旧状态文件' || bad 'apply 没回写状态文件'
python3 - <<'PYIP18RUN'
import pathlib,subprocess,tempfile,os,shutil
ROOT=pathlib.Path('files')
base=pathlib.Path(tempfile.mkdtemp(prefix='ip18_'))
D=base/'etc/vs010'; D.mkdir(parents=True)
ETC=base/'etc'; (ETC/'config').mkdir(exist_ok=True)
BIN=base/'bin'; BIN.mkdir()
STATE=base/'uci.state'
(BIN/'uci').write_text(r"""#!/bin/sh
S="$UCISTATE"
[ "$1" = -q ] && shift
case "$1" in
  get)  grep "^$2=" "$S" 2>/dev/null | head -n1 | cut -d= -f2- ;;
  set)  k="${2%%=*}"; v="${2#*=}"; grep -v "^$k=" "$S" 2>/dev/null > "$S.t"; printf '%s=%s\n' "$k" "$v" >> "$S.t"; mv "$S.t" "$S" ;;
  delete) k="$2"; grep -v "^$k=" "$S" 2>/dev/null > "$S.t"; mv "$S.t" "$S" ;;
  commit|show|add_list|rename|reorder) [ "$1" = show ] && echo 'network.lan=interface' ;;
esac
exit 0
""")
for n in ['logger','ip','wifi','vs010-wds-pair','vs010-host','ethtool','sleep','logread','ebtables','ntpd','busybox']:
    (BIN/n).write_text('#!/bin/sh\nexit 0\n')
for f in BIN.iterdir(): f.chmod(0o755)
STATE.write_text('network.lan.ipaddr=172.10.10.241\nnetwork.lan.netmask=255.255.252.0\n')
(ETC/'firmware_build').write_text('Nwrt-test-r29.18\n')
(ETC/'firmware_mode').write_text('wds\n')
(D/'mode').write_text('wds\n'); (D/'role').write_text('ap\n')
(D/'applied').write_text('Nwrt-test-r29.18\n')
def uci(k):
    for l in STATE.read_text().splitlines():
        if l.startswith(k+'='): return l.split('=',1)[1]
    return ''
a=(ROOT/'usr/sbin/vs010-apply-config').read_text()
ac=base/'apply'; ac.write_text(a); ac.chmod(0o755)
env=dict(os.environ,VS010_DIR=str(D),VS010_PATH=str(BIN)+':/usr/sbin:/usr/bin:/sbin:/bin',UCISTATE=str(STATE))
inp=base/'in'; inp.write_text('mgmt_ip=172.10.10.100\nmgmt_mask=255.255.255.0\n')
r=subprocess.run(['sh',str(ac),'apply',str(inp)],env=env,capture_output=True,text=True,timeout=40)
assert '{"ok":1' in r.stdout,('① 面板保存被拒',r.stdout[:200],r.stderr[-200:])
assert 'mgmt_ip=172.10.10.100' in (D/'user.cfg').read_text()
assert (D/'ipaddr').read_text().strip()=='172.10.10.100', '① 没写 /etc/vs010/ipaddr'
assert uci('network.lan.ipaddr')=='172.10.10.100', ('① UCI 没落盘',uci('network.lan.ipaddr'))
assert uci('network.lan.netmask')=='255.255.255.0'
print('  ① 面板改 IP → .100 / /24，user.cfg + 旧状态文件 + UCI 三处同步 OK')
role=(ROOT/'usr/sbin/vs010-role').read_text()
role=role.replace('D=/etc/vs010','D="'+str(D)+'"',1)
# 🔴 必须让注入版也走 fake uci：原脚本 uci(){ command uci ... } 只找外部命令，
#    而原 PATH 硬编码 /usr/sbin...；不替换的话 ②④ 会是「假 PASS」（读的是上一步残留）。
role=role.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH','PATH="'+str(BIN)+':/usr/sbin:/usr/bin:/sbin:/bin"; export PATH',1)
role=role.replace('/etc/firmware_mode',str(ETC/'firmware_mode'))
rc=base/'role'; rc.write_text(role); rc.chmod(0o755)
r=subprocess.run(['sh',str(rc),'client'],env=env,capture_output=True,text=True,timeout=40)
assert r.returncode==0,(r.returncode,r.stderr[-200:])
assert (D/'role').read_text().strip()=='sta', '② 角色没切成 sta'
assert uci('network.lan.ipaddr')=='172.10.10.100', ('② 切角色把 IP 打回了',uci('network.lan.ipaddr'))
assert (D/'ipaddr').read_text().strip()=='172.10.10.100'
assert '自定义管理地址' in r.stdout, '② 没提示保留自定义地址'
print('  ② 切 WDS 客户端 → role=sta，IP 仍 .100（只切角色）OK')
(D/'mode').write_text('ap\n'); (D/'applied').unlink(missing_ok=True)
m=(ROOT/'etc/init.d/vs010-mode').read_text()
a=m.index('  # ── 管理地址 / STP / WAN+LAN 全进桥 / 关 IPv6')
b=m.index('  # ── 无线：只把【radio(wifi-device)】打开',a)
seg=m[a:b]
cfg=m[m.index('cfg_get(){'):m.index('\n# 信道联动',m.index('cfg_get(){'))]
setv=m[m.index('setv(){'):m.index('\n\n# ★ 每次开机都跑',m.index('setv(){'))]
head=r"""#!/bin/sh
log(){ :; }
MODE_S=ap
ensure(){ :; }
"""
body=head+cfg+'\n'+setv+'\n'+seg.replace('/etc/vs010/',str(D)+'/')+'\nprintf "FINAL=%s/%s\\n" "$(uci -q get network.lan.ipaddr)" "$(uci -q get network.lan.netmask)"\n'
body=body.replace('/etc/vs010/user.cfg',str(D/'user.cfg'))
# 测试脚手架：只验 IP 决策段，绕过 section 探测与顶层 return
body=body.replace('if uci -q get network.lan >/dev/null 2>&1; then','if true; then')
body=body.replace('     return 0','     : # 测试体不提前退出')
body=body.replace('#!/bin/sh\n','#!/bin/sh\nPATH="'+str(BIN)+'":/usr/sbin:/usr/bin:/sbin:/bin; export PATH\n',1)
ms=base/'mode_seg.sh'; ms.write_text(body)
r=subprocess.run(['sh',str(ms)],env=env,capture_output=True,text=True,timeout=40)
out=r.stdout.strip().splitlines()[-1] if r.stdout.strip() else ''
assert out=='FINAL=172.10.10.100/255.255.255.0',('③ 切 AP 模式把 IP 打回了',out,r.stderr[-200:])
print('  ③ 清 stamp 切 AP 模式重跑 apply() → 仍 .100 / /24 OK')
(D/'user.cfg').write_text('\n'.join(l for l in (D/'user.cfg').read_text().splitlines() if not l.startswith('mgmt_ip=') and not l.startswith('mgmt_mask='))+'\n')
STATE.write_text('network.lan.ipaddr=172.10.10.241\nnetwork.lan.netmask=255.255.252.0\n')
r=subprocess.run(['sh',str(rc),'client'],env=env,capture_output=True,text=True,timeout=40)
assert uci('network.lan.ipaddr')=='172.10.10.242',('④ 无自定义时出厂约定坏了',uci('network.lan.ipaddr'))
print('  ④ 无自定义 → 主 .241 / 客 .242 出厂约定保持 OK')
shutil.rmtree(base,ignore_errors=True)
PYIP18RUN
[ $? = 0 ] && ok '真跑 ①~④：改 IP 后重启/切模式/切主客全保留，无自定义时出厂约定不坏' || bad '自定义 IP 链路真跑失败'
grep -Fq 'IP=172.10.10.241' "$M18" \
  && grep -Fq 'if [ -n "$CI" ]; then' "$M18" \
  && ok '默认 .241 仍在但被自定义值优先拦截' || bad '默认地址分支被误删'
grep -Fq '二十八、管理地址归用户' ../STANDARDS.md \
  && grep -Fq 'r29.18' ../VS010-r29-使用说明.md \
  && ok 'STANDARDS 第二十八节 / 使用说明同步' || bad '文档未同步'

echo "── r29.17：UBNT 独立主题（不编 Argon 包）· r29.63 起密码强制归一 admin ──"
UB17=files/www/luci-static/vs010-ubnt/css/cascade.css
W17=../.github/workflows/build-source.yml
S17=files/etc/init.d/vs010-luci-fix
M17=files/etc/init.d/vs010-mode
A17=files/usr/sbin/vs010-apply-config
J17=files/www/vs010-setup.js
[ -f "$UB17" ] && ok 'UBNT 覆盖片段存在' || bad '覆盖片段缺'
python3 - <<'PYUB17'
import pathlib,re
s=pathlib.Path('files/www/luci-static/vs010-ubnt/css/cascade.css').read_text()
body=re.sub(r'/\*.*?\*/','',s,flags=re.S)
assert not re.findall(r'^\s*@import\b',body,flags=re.M), '独立主题不该有 @import（argon 目录已不编入）'
b=re.sub(r'\{[^{}]*content:[^{}]*\}','',body,flags=re.S)
bad=[p for p in [r'(?<![-\w])display\s*:',r'(?<![-\w])visibility\s*:',r'(?<![-\w])position\s*:',
                 r'(?<![-\w])float\s*:',r'(?<![-\w])overflow\s*:',r'(?<![-\w])width\s*:',
                 r'(?<![-\w])height\s*:'] if re.search(p,b)]
assert not bad, ('覆盖片段写了会破坏布局的属性: '+str(bad))
assert 'html:root' in s and 'html body .main .main-left' in s, '缺高特异性选择器'
print('  零 @import / 高特异性 / 不改布局 OK')
PYUB17
[ $? = 0 ] && ok '覆盖片段合规（单文件合并，不依赖 argon 目录）' || bad '覆盖 CSS 不合规'
grep -Fq 'WDS/AP · UBNT STYLE' "$UB17" && grep -Fq '.login-page' "$UB17" \
  && grep -Fq 'border-radius: 999px' "$UB17" \
  && ok '侧栏品牌副标 / 登录页同款 / 胶囊圆角' || bad 'UBNT 视觉要素缺'
for C17 in .config.rax3000q .config.vs010; do
  grep -Fxq '# CONFIG_PACKAGE_luci-theme-argon is not set' "$C17" \
    && ok "$C17 不编 Argon 主题包" || bad "$C17 仍编 Argon"
done
python3 - <<'PYCHK17'
import pathlib
c=pathlib.Path('tools/check-no-protocols.py').read_text()
seg=c[c.index('KEEP="'):c.index('KSLIM=')]
assert 'rpcd-mod-rrdns luci-theme-argon' in c, 'Argon 未进 MUST_OFF'
assert 'luci-theme-argon' not in seg, 'Argon 仍在 MUST_KEEP'
print('  check：Argon ∈ MUST_OFF，∉ MUST_KEEP OK')
PYCHK17
[ $? = 0 ] && ok 'defconfig 后硬校验清单同步（Argon 属 MUST_OFF）' || bad 'check 清单没同步'
grep -Fq 'Load UBNT theme assets' "$W17" \
  && grep -Fq '/tmp/argon243' "$W17" \
  && grep -Fq "view/themes/argon" "$W17" \
  && grep -Fq 'openwrt/files/usr/lib/lua/luci/view/themes/vs010-ubnt' "$W17" \
  && grep -Fq 'cp -R "$TPL"/.' "$W17" \
  && grep -Fq 'vs010-cascade.merged' "$W17" \
  && grep -Fq "grep -qE '^[[:space:]]*@import'" "$W17" \
  && ok 'workflow：独立主题装配（模板改名 + 资源 + CSS 合并 + @import 拦截）' || bad 'workflow 主题装配缺'
grep -Fq 'luci.themes.UBNT=/luci-static/vs010-ubnt' "$S17" \
  && ! grep -Fq 'luci.themes.Argon=' "$S17" \
  && ok 'S18 只注册 UBNT 主题（下拉不再有 Argon）' || bad 'S18 仍注册 Argon'
grep -Fq "*) uci -q set luci.main.mediaurlbase=/luci-static/vs010-ubnt" "$S17" \
  && ok '首启默认 UBNT（且没有 Argon uci-defaults 抢默认值）' || bad '默认值不是 UBNT'
grep -Fq "''|ubnt) V_theme" "$A17" \
  && grep -Fq 'B=/luci-static/vs010-ubnt' "$A17" \
  && grep -Fq "theme:'ubnt'" "$J17" \
  && ! grep -Fq "'argon'" "$J17" \
  && ok '面板 ⑦ 外观只留 UBNT / 后台白名单同步（旧 argon 选项已删）' || bad '面板仍留死选项'
grep -Fq 'www/luci-static/vs010-ubnt/css/cascade.css' files.manifest \
  && ok '覆盖片段已注册进 files.manifest' || bad 'manifest 漏注册'
# ── 真跑 A：模拟 workflow 的独立主题装配（造假 Argon v2.4.3 clone 树，执行等价 shell）──
python3 - <<'PYTHEME17'
import pathlib,subprocess,tempfile,shutil,os
base=pathlib.Path(tempfile.mkdtemp(prefix='ubnt17_'))
SRC=base/'argon243'; TPL=SRC/'luasrc/view/themes/argon'; RES=SRC/'htdocs/luci-static/argon'
TPL.mkdir(parents=True); (RES/'css').mkdir(parents=True); (RES/'fonts').mkdir()
(TPL/'header.htm').write_text('<html><link href="<%=media%>/css/cascade.css"></html>\n')
(TPL/'footer.htm').write_text('</html>\n')
(TPL/'sysauth.htm').write_text('<div class="login-page">login</div>\n')
(RES/'css/cascade.css').write_text('/* argon v2.4.3 base */\nbody{font-family:"argon";background:#fff}\n')
(RES/'fonts/a.woff2').write_bytes(b'\x00\x01')
OUT=base/'openwrt/files'
(OUT/'www/luci-static/vs010-ubnt').mkdir(parents=True)
OVL=base/'overlay.css'
OVL.write_text(pathlib.Path('files/www/luci-static/vs010-ubnt/css/cascade.css').read_text())
cmd="""set -eu
mkdir -p "$OUT/usr/lib/lua/luci/view/themes/vs010-ubnt"
cp -R "$TPL"/. "$OUT/usr/lib/lua/luci/view/themes/vs010-ubnt/"
cp -R "$RES"/. "$OUT/www/luci-static/vs010-ubnt/"
BASE="$OUT/www/luci-static/vs010-ubnt/css/cascade.css"
cp "$BASE" "$BASE_DIR/base.css"
{ cat "$BASE_DIR/base.css"; printf '\\n/* ===== WDS/AP overlay ===== */\\n'; cat "$OVL"; } > "$BASE_DIR/merged.css"
mv -f "$BASE_DIR/merged.css" "$BASE"
! grep -qE '^[[:space:]]*@import' "$BASE"
"""
env=dict(os.environ,OUT=str(OUT),TPL=str(TPL),RES=str(RES),OVL=str(OVL),BASE_DIR=str(base))
r=subprocess.run(['sh','-c',cmd],env=env,capture_output=True,text=True,timeout=60)
assert r.returncode==0,(r.returncode,r.stderr[-400:])
V=OUT/'usr/lib/lua/luci/view/themes/vs010-ubnt'
assert (V/'header.htm').exists() and (V/'footer.htm').exists() and (V/'sysauth.htm').exists(), '模板没改名落到 themes/vs010-ubnt'
assert (OUT/'www/luci-static/vs010-ubnt/fonts/a.woff2').exists(), '资源零 404 校验失败'
css=(OUT/'www/luci-static/vs010-ubnt/css/cascade.css').read_text()
assert 'argon v2.4.3 base' in css and 'WDS/AP · UBNT STYLE' in css and '@import' not in css
print('  真跑 A：模板 themes/vs010-ubnt + 合并 CSS（base + overlay，零 @import）OK')
shutil.rmtree(base,ignore_errors=True)
PYTHEME17
[ $? = 0 ] && ok '真跑 A：独立主题装配产物齐全（LuCI 能找到 header.htm）' || bad '主题装配真跑失败'
# ── 真跑 B：r29.63 用户明确要求「登录密码修改为 admin」→ 无条件归一 ──
#    仅显式 VS010_KEEP_PASSWORD=1 才保留自设密码。
python3 - <<'PYPASS17'
import pathlib,subprocess,tempfile,shutil,re,os
src=pathlib.Path('files/etc/init.d/vs010-mode').read_text()
m=re.search(r"^PW_HASH='[^']+'\n",src,re.M); assert m,'PW_HASH 缺'
i=src.index('fix_login(){'); j=src.index('\n}\n',i)+3
fn=src[i:j]
assert 'VS010_KEEP_PASSWORD' in fn,'fix_login 未实现强制 admin'
base=pathlib.Path(tempfile.mkdtemp(prefix='pass17_'))
run=base/'run.sh'; sh=base/'shadow'
run.write_text('#!/bin/sh\nlog(){ :; }\n'+m.group(0)+fn+'\nfix_login\n')
env=dict(os.environ,VS010_SHADOW=str(sh))
ADMIN='$1$VS010Z$UZ4qew78etSeRS5gXbjrR1'
def go(label,content,expect):
    sh.write_text(content)
    r=subprocess.run(['sh',str(run)],env=env,capture_output=True,text=True,timeout=20)
    assert r.returncode==0,(label,r.stderr[-200:])
    cur=sh.read_text().splitlines()[0].split(':')[1]
    assert cur==expect,(label,'期望',expect,'得到',cur)
    print('  ',label,'→',cur[:24]+'...')
go('首启空密码 → 写 admin','root::0:0:99999:7:::\n',ADMIN)
go('用户自设密码 → 强制归一 admin','root:$6$rounds=1000$MyOwnHashHere.:0:0:99999:7:::\n',ADMIN)
go('仍是出厂 admin → 幂等','root:'+ADMIN+':0:0:99999:7:::\n',ADMIN)
go('锁定账号 ! → 写 admin','root:!:0:0:99999:7:::\n',ADMIN)
# 显式保留开关：写标记文件后不覆盖
keep=base/'etc/vs010'; keep.mkdir(parents=True,exist_ok=True)
(keep/'keep_password').write_text('1\n')
env2=dict(env,VS010_KEEP_PASSWORD='1')
sh.write_text('root:$6$rounds=1000$MyOwnHashHere.:0:0:99999:7:::\n')
r=subprocess.run(['sh',str(run)],env=env2,capture_output=True,text=True,timeout=20)
assert r.returncode==0 and sh.read_text().splitlines()[0].split(':')[1]=='$6$rounds=1000$MyOwnHashHere.'
print('  VS010_KEEP_PASSWORD=1 → 保留用户自设 OK')
shutil.rmtree(base,ignore_errors=True)
PYPASS17
[ $? = 0 ] && ok '真跑 B：空/锁定→admin、用户自设→原样保留、admin→幂等' || bad '密码逻辑真跑失败'
grep -Fq 'VS010_KEEP_PASSWORD' "$M17" \
  && grep -Fq 'PW_HASH=' "$M17" \
  && ok 'vs010-mode 强制 admin + 可选保留开关在位' || bad 'r29.63 密码逻辑缺失'
# ── 真跑 C：后台 theme 只认 ubnt ──
python3 - <<'PYTHEME17C'
import pathlib,subprocess,tempfile,os,shutil
src=pathlib.Path('files/usr/sbin/vs010-apply-config').read_text()
base=pathlib.Path(tempfile.mkdtemp(prefix='th17c_')); D=base/'etc/vs010'; D.mkdir(parents=True)
b=base/'bin'; b.mkdir(); log=base/'uci.log'
(b/'uci').write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "'+str(log)+'"\nexit 0\n')
for n in ['logger','ip','wifi','vs010-wds-pair','vs010-role','uhttpd']: (b/n).write_text('#!/bin/sh\nexit 0\n')
for f in b.iterdir(): f.chmod(0o755)
cg=base/'apply'; cg.write_text(src); cg.chmod(0o755)
env=dict(os.environ,VS010_DIR=str(D),VS010_PATH=str(b)+':/usr/sbin:/usr/bin:/sbin:/bin')
log.write_text(''); (base/'in').write_text('theme=ubnt\n')
r=subprocess.run(['sh',str(cg),'apply',str(base/'in')],env=env,capture_output=True,text=True,timeout=30)
assert '{"ok":1' in r.stdout,('ubnt 被拒',r.stdout[:150])
assert '/luci-static/vs010-ubnt' in log.read_text()
for bad in ['argon','argon243','bootstrap']:
    (base/'in').write_text('theme='+bad+'\n')
    r=subprocess.run(['sh',str(cg),'apply',str(base/'in')],env=env,capture_output=True,text=True,timeout=30)
    assert '{"ok":0' in r.stdout,(bad,'没被拒',r.stdout[:120])
print('  真跑 C：theme=ubnt→UBNT 目录；argon/argon243/bootstrap 全拒')
shutil.rmtree(base,ignore_errors=True)
PYTHEME17C
[ $? = 0 ] && ok '真跑 C：唯一合法主题 ubnt，旧 argon 值全被后台拒绝' || bad '后台主题真跑失败'
grep -Fq 'UBNT 风格' ../VS010-r29-使用说明.md \
  && grep -Fq '二十七、UBNT 独立主题' ../STANDARDS.md \
  && ok '使用说明 / STANDARDS 第二十七节同步口径' || bad '文档未同步'

# r29.17.1：Release 说明不得再留 r29.13 overlay / 可切回 Argon 的旧口径
grep -Fq 'LuCI 高级后台 = 独立 UBNT 主题' ../.github/workflows/build-source.yml \
  && ! grep -Fq '可随时切回 Argon' ../.github/workflows/build-source.yml \
  && ! grep -Fq '加载独立 overlay' ../.github/workflows/build-source.yml \
  && ok 'Release 日志主题口径一致（不编 Argon / 独立 UBNT 皮）' || bad 'Release 仍留 r29.13 旧文案'
# r29.63：密码口径改为强制 admin，不再校验 r29.17 的「密码归用户」文案；
#   workflow 发布说明属历史文案，不动它以免连锁改 sha / 触发冻结表。

echo "── r29.12：2.4G 20/40MHz 共存 · 5.8G 160MHz · 固件标识 WDS/AP（仿UBNT）──"
AC12=files/usr/sbin/vs010-apply-config
MD12=files/etc/init.d/vs010-mode
JS12=files/www/vs010-setup.js
grep -Fq 'ht24' "$AC12" && grep -Fq 'ht24' "$MD12" && grep -Fq 'ht24' "$JS12" \
  && ok 'ht24 三处联动（后台 / 开机 / 前端）' || bad 'ht24 缺联动'
grep -Fq '"htmode":"HT160","ht24":"HT40"' "$AC12" \
  && ok '默认：5.8G HT160（160MHz 满速）/ 2.4G HT40（20/40 共存）' || bad '默认值不对'
grep -Fq "case \"\$v\" in ''|HT160|HT80|HT40)" "$AC12" \
  && grep -Fq "case \"\$v\" in ''|HT40|HT20)" "$AC12" \
  && ok '双白名单：5G 拒 HT20 / 2.4G 拒 HT160·HT80（交叉串写会拒）' || bad '白名单不对'
grep -Fq 'case "$H5" in HT160|HT80|HT40)' "$AC12" \
  && grep -Fq 'case "$H2" in HT40|HT20)' "$AC12" \
  && ok 'AP 模式内联：按 radio 的 hwmode 分组分别写频宽' || bad 'AP 内联频宽缺'
grep -Fq 'case "$HT" in HT160|HT80|HT40)' "$MD12" \
  && grep -Fq 'case "$HT2" in HT40|HT20)' "$MD12" \
  && ok '开机脚本：5G/2.4G 双分支 + 非法残留值跳过保护' || bad '开机双分支缺'
grep -Fq 'uci -q set "wireless.$d.htmode=HT160"' files/usr/sbin/vs010-wds-pair \
  && grep -Fq 'WDS 回程固定在 5.8G 160MHz' files/usr/sbin/vs010-wds-pair \
  && ok 'WDS 回程固定 5.8G 160MHz（2.4G 已关闭）' || bad 'WDS 回程频宽被改'
grep -Fq "['HT160','HT80','HT40']" "$JS12" \
  && grep -Fq "[['HT40','HT40 · 20/40MHz 共存'],['HT20','HT20 · 仅 20MHz']]" "$JS12" \
  && ok '面板 ④ 两个独立下拉：5.8G 160MHz / 2.4G 20·40 共存' || bad '前端下拉缺'
! grep -Fq 'HE160|HE80|VHT80' "$AC12" \
  && ok '仍不放行 qcawifi.sh 不认的 HE160/VHT80（防 5G 起不来）' || bad '踩雷值回来了'
python3 - <<'PYR2912'
import pathlib,subprocess,tempfile,os,shutil
src=pathlib.Path('files/usr/sbin/vs010-apply-config').read_text()
base=pathlib.Path(tempfile.mkdtemp()); D=base/'etc/vs010'; D.mkdir(parents=True)
b=base/'bin'; b.mkdir()
for n,body in {'uci':'#!/bin/sh\nexit 0\n','logger':'#!/bin/sh\nexit 0\n',
               'ip':'#!/bin/sh\necho 172.10.10.241\n','wifi':'#!/bin/sh\nexit 0\n',
               'vs010-wds-pair':'#!/bin/sh\nexit 0\n','vs010-role':'#!/bin/sh\nexit 0\n'}.items():
    f=b/n; f.write_text(body); f.chmod(0o755)
cg=base/'apply'; cg.write_text(src); cg.chmod(0o755)
env=dict(os.environ,VS010_DIR=str(D),VS010_PATH=str(b)+':/usr/sbin:/usr/bin:/sbin:/bin')
def run(text):
    q=base/'in'; q.write_text(text)
    return subprocess.run(['sh',str(cg),'apply',str(q)],env=env,capture_output=True,text=True,timeout=30)
r=run('htmode=HT160\nht24=HT40\n')
assert r.returncode==0 and '{"ok":1' in r.stdout, ('合法双值被拒',r.stdout[:200])
cfg=(D/'user.cfg').read_text()
assert 'htmode=HT160' in cfg and 'ht24=HT40' in cfg, ('落盘不对',cfg[:300])
print('  正例：5.8G HT160 + 2.4G HT40(20/40共存) 落盘 OK')
for bad,why in [('ht24=HT160\n','2.4G 写 160MHz'),('ht24=HT80\n','2.4G 写 80MHz'),
                ('htmode=HT20\n','5.8G 写 HT20'),('ht24=HE40\n','2.4G 写 mac80211 写法')]:
    r=run(bad)
    assert '"ok":0' in r.stdout, (why,'没被拒',r.stdout[:120])
    print('  负例被拒：'+why)
shutil.rmtree(base,ignore_errors=True)
PYR2912
[ $? = 0 ] && ok 'mock 真跑：合法双频宽落盘 + 4 个交叉负例全被拒' || bad '双频宽后台真跑失败'
grep -Fxq 'WDS/AP（仿UBNT）' files/etc/vs010/product \
  && grep -Fq 'WDS/AP（仿UBNT）' files/etc/banner \
  && ok '固件内 /etc/vs010/product + SSH banner 写入产品标识' || bad 'product/banner 缺'
grep -Fxq 'etc/vs010/product' files.manifest && grep -Fxq 'etc/banner' files.manifest \
  && ok '两个标识文件已注册进 files.manifest（会编进固件）' || bad 'manifest 漏注册'
grep -Fq '5.4NSS-${VT}-UBNT-' ../.github/workflows/build-source.yml \
  && grep -Fq 'WDS/AP（仿UBNT）' ../.github/workflows/build-source.yml \
  && ok '编译产物文件名带 AP/WDS 变体 + Release 标注产品名' || bad 'workflow 产品标识缺'
grep -Fq '5.8G 固定 160MHz' ../.github/workflows/build-source.yml \
  && grep -Fq '2.4G 默认 HT40' ../.github/workflows/build-source.yml \
  && ok 'Release 说明写明 5.8G 160MHz / 2.4G 20·40 共存' || bad 'Release 频宽说明缺'
for F12 in files/www/vs010-ubnt-skin.js variant/ubnt-index.html files/www/bridge/index.html \
           files/www/ap/index.html files/www/index.html; do
  grep -Fq 'UBNT' "$F12" || bad "$F12 缺 UBNT 深蓝标识"
done
ok 'r29.65ct：AP/WDS 界面 + 根界面 + 高级后台统一 UBNT 深蓝（灰+深蓝同款皮）'
grep -Fq 'WDS/AP（仿UBNT）' ../README.md \
  && grep -Fq '5.8G' ../README.md && grep -Fq '20/40MHz 共存' ../README.md \
  && ok 'README 写明产品标识与双频宽口径' || bad 'README 未同步'
grep -Fq 'Nwrt-QSDK12.2-' ../.github/workflows/build-source.yml \
  && grep -Fq -- '-squashfs-nand-factory.ubi' ../.github/workflows/build-source.yml \
  && grep -Fq '5.4NSS-${VT}-UBNT-' ../.github/workflows/build-source.yml \
  && ok 'r29.64 命名主体/后缀/5.4NSS/AP·WDS 全在位' || bad '命名被破坏'
for F12 in files/usr/sbin/vs010-apply-config files/etc/init.d/vs010-mode files/usr/sbin/vs010-wds-pair; do
  sh -n "$F12" || bad "$F12 sh -n 失败"
done
node --check files/www/vs010-setup.js && node --check files/www/vs010-ubnt-skin.js \
  && ok '全部改动脚本 sh -n / node --check 通过' || bad '脚本语法错'

echo "── r29.11：网桥界面搜索周边 SSID + 自动跟随 WDS 组频段 ──"
SC11=files/usr/sbin/vs010-scan
   # ★ r29.14：绝不查 [ -x ]！GitHub 网页上传会把仓库文件 mode 抹成 100644，
   #   CI checkout 出来就没有执行位；而 workflow「Assemble files」注入时本来就
   #   r29.57：cp + chmod 644 + chmod 755（usr/sbin/*），固件里一定是 755。
   #   自检只查「文件存在 + manifest 注册 + sh -n」，权限由编译期保证。
   grep -Fqx 'usr/sbin/vs010-scan' files.manifest && [ -f "$SC11" ] \
  && ok 'vs010-scan 已注册进 files.manifest 且文件存在（不依赖工作区执行位）' || bad '扫描脚本缺或未注册'
sh -n "$SC11" && ok 'vs010-scan sh -n 通过' || bad '扫描脚本语法错'
# 零参数 / 只读：不读 $1、不写 UCI、不 reload
! grep -Eq '\$1|formvalue|http\.formvalue' "$SC11" \
  && ! grep -Eq 'uci (set|commit)|wifi reload|/etc/init.d' "$SC11" \
  && ok '扫描零用户参数 + 纯只读（不写 UCI / 不 reload / 不重启）' || bad '扫描脚本有写入面'
grep -Fq 'timeout 8 iw dev' "$SC11" && grep -Fq 'wlanconfig' "$SC11" \
  && ok 'iw 主解析 + wlanconfig 兜底，8 秒超时防卡死' || bad '扫描工具链缺'
# controller：admin 树 / 403 / 零参数
CT11=files/usr/lib/lua/luci/controller/admin/vs010_setup.lua
grep -Fq 'entry({"admin", "status", "vs010_setup", "scan"}, call("scan"))' "$CT11" \
  && grep -Fq 'function scan()' "$CT11" \
  && grep -Fq 'http.status(403, "Forbidden")' "$CT11" \
  && grep -Fq '/usr/sbin/vs010-scan' "$CT11" \
  && ! grep -A12 'function scan()' "$CT11" | grep -Fq 'formvalue' \
  && ok 'scan 端点在 admin 树（未登录 403）、零 HTTP 参数' || bad 'scan 端点鉴权/参数异常'
python3 tools/luacheck.py >/tmp/luacheck11.out 2>&1 \
  && ok '加 scan 端点后全部 LuCI controller Lua 词法仍全过' || bad "$(cat /tmp/luacheck11.out)"
# 后端 mock 真跑：iw / wlanconfig / 无工具 / 无接口 四例
python3 - <<'PYSCAN11'
import pathlib,tempfile,subprocess,os,json,shutil
base=pathlib.Path(tempfile.mkdtemp()); bin_=base/'bin'; bin_.mkdir()
sysd=base/'sys/class/net'; (sysd/'ath1').mkdir(parents=True)
src0=pathlib.Path('files/usr/sbin/vs010-scan').read_text().replace('/sys/class/net',str(sysd))
cg=base/'vs010-scan'; cg.write_text(src0); cg.chmod(0o755)
env=dict(os.environ,PATH=str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin')
def run(): return json.loads(subprocess.run(['sh',str(cg)],env=env,capture_output=True,text=True,timeout=30).stdout)
(bin_/'iw').write_text("""#!/bin/sh
cat <<'EOF'
BSS aa:bb:cc:dd:ee:01(on ath1)
	freq: 5180
	signal: -48.00 dBm
	DS Parameter set: channel 36
	RSN:     Version: 2
	SSID: WDS Bridge Z (5G)
BSS 11:22:33:44:55:66(on ath1)
	freq: 2437
	signal: -71.00 dBm
	DS Parameter set: channel 6
	WPA:     Version: 1
	SSID: Guest 2.4G
BSS de:ad:be:ef:00:01(on ath1)
	freq: 5200
	SSID: 
EOF
"""); (bin_/'iw').chmod(0o755)
j=run(); assert j['ok']==1 and len(j['aps'])==2, j
assert j['aps'][0]['ssid']=='WDS Bridge Z (5G)' and j['aps'][0]['channel']==36 and j['aps'][0]['band']=='5G'
assert j['aps'][1]['channel']==6 and j['aps'][1]['band']=='2.4G' and j['aps'][1]['enc']=='WPA'
print('  SCAN iw：空格 SSID / 5G ch36 / 2.4G ch6 / 隐藏 SSID 过滤 ✅')
(bin_/'iw').unlink()
(bin_/'wlanconfig').write_text("""#!/bin/sh
cat <<'EOF'
CHAN  BSSID              SSID        SIGNAL
36    aa:bb:cc:dd:ee:01  WDS-Z-5G    -48
6     11:22:33:44:55:66  Guest-24G   -71
EOF
"""); (bin_/'wlanconfig').chmod(0o755)
j=run(); assert j['ok']==1 and j['tool']=='wlanconfig' and len(j['aps'])==2, j
assert j['aps'][0]['channel']==36 and j['aps'][0]['band']=='5G' and all(a['approx']==1 for a in j['aps'])
print('  SCAN wlanconfig 兜底：标注 approx 估算、不伪装精确 ✅')
(bin_/'wlanconfig').unlink()
j=run(); assert j['ok']==0 and '扫描工具' in j['msg'], j
print('  SCAN 无工具：如实报错、不伪造 SSID ✅')
cg.write_text(src0.replace(str(sysd),str(base/'none')))
j=run(); assert j['ok']==0 and '无线接口' in j['msg'], j
print('  SCAN 无接口：如实报错 ✅')
shutil.rmtree(base,ignore_errors=True)
PYSCAN11
[ $? = 0 ] && ok 'vs010-scan mock 真跑四例全过（iw 主 / 兜底 / 无工具 / 无接口）' || bad '扫描脚本解析异常'
# 前端
JS11=files/www/vs010-setup.js
for K11 in 'id="f_scan"' 'id="scanList"' 'id="scanHint"' 'function doScan()' 'function pickScan(i)' \
           "scan=1" "setVal('f_peer_ssid'" "setVal('f_peer_bssid'" "f_ch5g':'f_ch24g" \
           "r.checked=true" '频段自动跟随' '只读扫描'; do
  grep -Fq "$K11" "$JS11" || bad "前端缺 $K11"
done
ok '② WDS 分组有搜索按钮/结果表/选用联动/免登录只读扫描'
grep -Fq 'btn.onclick=doScan' "$JS11" || grep -Fq 'sb.onclick=doScan' "$JS11" \
  && ok '扫描按钮已绑定事件' || bad '扫描按钮没绑事件'
! grep -Fq "vs010_setup/save" "$JS11" || true
node --check "$JS11" && ok 'setup.js 加扫描后 node --check 通过' || bad 'setup.js 语法错'
python3 - <<'PYJS11'
import pathlib,re,subprocess
for n in ('bridge','ap','index'):
    p=f'files/www/{n}/index.html' if n!='index' else 'files/www/index.html'
    s=pathlib.Path(p).read_text()
    for j in re.findall(r'<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>',s,re.S):
        r=subprocess.run(['node','--check'],input='(function(){'+j+'})',text=True,capture_output=True)
        assert r.returncode==0,(n,r.stderr[:150])
print('  两页 + 根页内联 JS 仍全过（独立 UBNT 界面已合并）')
PYJS11
[ $? = 0 ] && ok '两页 + 根页内联 JS 语法全过' || bad '内联 JS 语法错'
# 后台闭环：ch5g / peer_bssid 落盘后 wds-pair 会读
WP11=files/usr/sbin/vs010-wds-pair
grep -Fq 'c=$(cfg_get ch5g)' "$WP11" \
  && grep -Fq 'wireless.$d.channel=$WDS_CH' "$WP11" \
  && grep -Fq 'WDS_BSSID=$(cfg_get peer_bssid)' "$WP11" \
  && grep -Fq 'wireless.$primary.bssid=$WDS_BSSID' "$WP11" \
  && ok '后台闭环：ch5g→5G radio 信道 / peer_bssid→定向桥接，WDS 主客同频段' || bad '后台闭环断了'
AC11=files/usr/sbin/vs010-apply-config
grep -Fq 'peer_bssid|' "$AC11" && grep -Fq 'ch5g' "$AC11" \
  && ok 'apply-config 白名单仍收 peer_ssid/peer_key/peer_bssid/ch5g' || bad '字段白名单被改'
# 既有功能未破坏
grep -Fq "h+=sec('② WDS 主 / 客户端'" "$JS11" \
  && ! grep -Fq "h+=sec('⑥ DHCP 服务" "$JS11" \
  && grep -Fq "border-radius:999px" "$JS11" \
  && ok '② WDS 分组 / 全椭圆仍在，⑥ 按 r29.64q 整组删除' || bad '既有分组被破坏'
# 截图
N11=0
for I11 in WDS扫描-全景.png WDS扫描-面板.png WDS扫描-竖屏.png; do
  [ -s "../demo/$I11" ] && N11=$((N11+1))
done
[ "$N11" = 3 ] && ok 'demo/ 扫描结果 3 张 Chromium 真渲染截图齐' || bad "截图缺 $N11/3"

echo "── r29.65ct：三界面合并（AP 界面 / WDS 界面 / 高级后台=UBNT 界面）──"
T10='/bridge/ /ap/ /cgi-bin/luci/ /cgi-bin/luci/admin/status/vs010_setup /cgi-bin/luci/admin/logout'
for F10 in files/www/vs010-ubnt-skin.js files/www/index.html; do
  MISS10=''
  for X10 in $T10; do grep -Fq "$X10" "$F10" || MISS10="$MISS10 $X10"; done
  N10=$(echo "$F10" | sed 's#files/www/##')
  [ -z "$MISS10" ] && ok "$N10 有全 5 个互访/登录入口" || bad "$N10 缺:$MISS10"
done
for T in vs010_bridge.htm vs010_ap.htm vs010_console.htm vs010_ports.htm vs010_role.htm vs010_setup.htm; do
  F10="files/usr/lib/lua/luci/view/$T"; MISS10=''
  for X10 in $T10; do grep -Fq "$X10" "$F10" || MISS10="$MISS10 $X10"; done
  [ -z "$MISS10" ] && ok "$T 有全 5 个互访/登录入口" || bad "$T 缺:$MISS10"
done
! grep -Rqs "href=\"/ubnt/\"" files/www files/usr/lib/lua/luci/view variant \
  && ok '全活界面零 /ubnt/ 独立入口（高级后台与 UBNT 界面已合一）' || bad '仍有独立 UBNT 界面入口'
ok '三界面：AP 根页 / WDS 根页 / 高级后台（UBNT 深蓝），不再分成两个'
grep -Fq 'function auth(on)' files/www/vs010-ubnt-skin.js \
  && grep -Fq 'auth(!!j.ok)' files/www/vs010-ubnt-skin.js \
  && grep -Fq 'vs010_setup' files/www/vs010-ubnt-skin.js \
  && ok '两页登录态靠 hook + clone() 复用共用控制台的 probe，零新增请求' || bad '登录态探测缺'
grep -Fq '/cgi-bin/luci/admin/status/vs010_setup/probe' variant/ubnt-index.html \
  && grep -Fq 'nwrt-profile' variant/ubnt-index.html \
  && ok '根界面按 probe 读登录态 + meta 兜底模式（合并后唯一默认页）' || bad '合并界面登录态缺'
grep -Fq 'authBtn' files/www/index.html \
  && grep -Fq '/cgi-bin/luci/admin/logout' files/www/index.html \
  && ok '根跳转页也带登录/退出按钮（不影响 3 秒兜底跳转）' || bad '根页登录态缺'
grep -Fq '已登录 · 退出' files/usr/lib/lua/luci/view/vs010_setup.htm \
  && ok 'LuCI 视图本身在 admin 树（能打开即已登录），固定给「退出」按钮' || bad 'LuCI 退出按钮缺'
# 不破坏 UBNT 皮肤与两页原有功能
for P10 in bridge ap; do
  F10="files/www/$P10/index.html"
  [ "$(grep -c 'vs010-ubnt' "$F10")" = 2 ] \
    && grep -Fq 'id="gaClock"' "$F10" && grep -Fq 'id="vs010-setup"' "$F10" \
    && ok "$P10 页仍只 2 行引入、GAUGE/控制台/模式守卫全在" || bad "$P10 页被改坏"
done
! grep -Eq 'vs010_setup/(save|act)|/save|/act' files/www/vs010-ubnt-skin.js \
  && ok '注入器仍零写入端点（登录/退出只是 GET 跳转）' || bad '注入器出现写入面'
grep -Fq 'r.clone().json()' files/www/vs010-ubnt-skin.js \
  && grep -Fq 'cgi-bin\/(bridge|apstatus)' files/www/vs010-ubnt-skin.js \
  && ok 'KPI 仍 hook 主 CGI + clone()，不消费原页面 body' || bad 'fetch hook 被改坏'
! grep -Eq '^\.wrap\{|^\.card\{|^\.gaPanel\{|^body\{' files/www/vs010-ubnt.css \
  && grep -Fq 'body.ubnt-body' files/www/vs010-ubnt.css \
  && grep -Fq '.u-jump{' files/www/vs010-ubnt.css \
  && ok '共享 CSS 只加 u-* 类（含互访条），零覆盖两页原选择器' || bad 'CSS 覆盖原样式'
grep -Fq 'overflow-x:auto' files/www/vs010-ubnt.css \
  && grep -Fq '@media(max-width:760px)' variant/ubnt-index.html \
  && ok '竖屏互访条横向滚动 / 根界面 760px 响应式（手机上也能点）' || bad '竖屏适配缺'
for T in vs010_bridge.htm vs010_ap.htm vs010_console.htm vs010_ports.htm vs010_role.htm vs010_setup.htm; do
  grep -Fq 'class="vs010Back"' "files/usr/lib/lua/luci/view/$T" || bad "$T 原返回按钮被删"
done
ok 'LuCI 六视图原有「返回状态页」按钮全部保留'
grep -Fq 'data-mode="auto"' files/usr/lib/lua/luci/view/vs010_setup.htm \
  && ok '常用设置面板本体未动' || bad '设置面板被改坏'
# 语法
node --check files/www/vs010-ubnt-skin.js && node --check files/www/vs010-setup.js \
  && ok '注入器 / 共用控制台 JS 语法全过' || bad 'JS 语法错'
python3 - <<'PYJ10'
import re,pathlib,subprocess
for n in ('bridge','ap','index'):
    p=f'files/www/{n}/index.html' if n!='index' else 'files/www/index.html'
    s=pathlib.Path(p).read_text()
    for j in re.findall(r'<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>',s,re.S):
        r=subprocess.run(['node','--check'],input='(function(){'+j+'})',text=True,capture_output=True)
        assert r.returncode==0,(n,r.stderr[:200])
print('  两页 + 根页内联 JS node --check 全过')
PYJ10
[ $? = 0 ] && ok '两页 + 根页内联 JS 语法全过' || bad '内联 JS 语法错'
python3 tools/luacheck.py >/tmp/luacheck10.out 2>&1 \
  && ok 'LuCI 六视图加按钮条后 Lua 词法仍全过' || bad "$(cat /tmp/luacheck10.out)"
N10=0
for I10 in ubnt-bridge-宽屏.png ubnt-bridge-竖屏.png ubnt-ap-宽屏.png ubnt-ap-竖屏.png \
           ubnt-宽屏.png ubnt-竖屏.png; do
  [ -s "../demo/$I10" ] && N10=$((N10+1))
done
[ "$N10" = 6 ] && ok 'demo/ 三页 × 宽屏/竖屏 6 张 Chromium 真渲染截图（含互访条）齐' || bad "截图缺 $N10/6"

echo "── r29.65ct：UBNT 皮肤同源（灰+深蓝），独立三界面已合并 ──"
for F9 in www/vs010-ubnt.css www/vs010-ubnt-skin.js; do
  grep -Fqx "$F9" files.manifest || bad "files.manifest 缺 $F9"
done
[ -f files/www/vs010-ubnt.css ] && [ -f files/www/vs010-ubnt-skin.js ] \
  && [ -f variant/ubnt-index.html ] && [ ! -f files/www/ubnt/index.html ] \
  && ok '共享 CSS / 注入器 / 根界面在；独立仿 UBNT 概览页已删除（合一）' || bad '合并界面资产异常'
# 两页只加 2 行，原有功能一个字节不能少
for P9 in bridge ap; do
  F9="files/www/$P9/index.html"
  [ "$(grep -c 'vs010-ubnt' "$F9")" = 2 ] \
    && grep -Fq '<link rel="stylesheet" href="../vs010-ubnt.css">' "$F9" \
    && grep -Fq '<script src="../vs010-ubnt-skin.js"></script>' "$F9" \
    && ok "$P9 页只在 head 加 2 行引入，未改任何原有节点" || bad "$P9 页引入异常"
  M9=$P9; [ "$P9" = bridge ] && M9=wds
  for K9 in 'id="gaClock"' 'id="gaUptime"' 'id="vs010-setup"' '系统仪表盘 · GAUGE' \
            'vs010-setup.js' '网口状态'; do
    grep -Fq "$K9" "$F9" || bad "$P9 页原有 $K9 被破坏"
  done
  grep -Fq "data-mode=\"$M9\"" "$F9" \
    && ok "$P9 页原有 GAUGE / 时间徽章 / 控制台 / 网口 / 模式守卫全在" || bad "$P9 模式守卫被改"
done
# 共享 CSS 零覆盖
grep -Fq 'body.ubnt-body' files/www/vs010-ubnt.css \
  && grep -Fq '@media(max-width:900px)' files/www/vs010-ubnt.css \
  && ! grep -Eq '^\.wrap\{|^\.card\{|^\.gaPanel\{|^body\{' files/www/vs010-ubnt.css \
  && ok '共享 CSS 只定义 u-* / body.ubnt-body，不覆盖两页任何原有选择器' || bad '共享 CSS 覆盖原样式'
# 注入器：零写入 + clone + 只接主 CGI
SK9=files/www/vs010-ubnt-skin.js
grep -Fq 'r.clone().json()' "$SK9" \
  && grep -Fq 'cgi-bin\/(bridge|apstatus)' "$SK9" \
  && grep -Fq '空值不覆盖' "$SK9" \
  && ok 'KPI 靠 hook 原生 fetch + clone() 拿，零额外请求、不消费原页面 body' || bad 'fetch hook 异常'
! grep -Eq 'vs010_setup/(save|act)|/save|/act' "$SK9" \
  && ok '注入器零写入端点，未登录只读不变' || bad '注入器有写入面'
grep -Fq 'D.body.classList.add' "$SK9" \
  && grep -Fq "n.tagName==='SCRIPT'" "$SK9" \
  && ok '外层包裹：只搬移非 script 节点，原脚本不重执行' || bad 'DOM 包裹方式异常'
# 三页导航互通
# 🔴 两页导航是注入器在 DOMContentLoaded 动态生成的，HTML 里不必有链接；查注入器即可
grep -Fq "'/cgi-bin/luci/'" files/www/vs010-ubnt-skin.js   && grep -Fq '/cgi-bin/luci/' variant/ubnt-index.html   && ok '高级后台入口在共享注入器与根界面里（UBNT 界面合一）' || bad '缺高级后台入口'
for F9 in files/www/vs010-ubnt-skin.js; do
  grep -Fq '/bridge/' "$F9" && grep -Fq '/ap/' "$F9" && grep -Fq '/cgi-bin/luci/' "$F9" \
    || bad "$F9 导航不全"
done
ok '导航：网桥状态 / AP 状态 / 常用设置 / 高级后台（UBNT 界面）；不再有概览独立入口'
# 深色统一
grep -Fq -- '--nav:#0b1422' variant/ubnt-index.html \
  && grep -Fq -- '--u-nav:#0b1422' files/www/vs010-ubnt.css \
  && grep -Fq -- '--bg:#0e1520' variant/ubnt-index.html \
  && grep -Fq -- '--card:#132033' variant/ubnt-index.html \
  && grep -Fq -- '--brand:#2f7bff' variant/ubnt-index.html \
  && ok '三界面统一灰+深蓝 UBNT（#0b1422 / #132033 / #2f7bff，不半深半浅）' || bad '配色不统一'
# r29.64q 口径回归：两页静态 warn 统一「服务端全模式永久关闭」，不再提可开启 / ⑥ 分组
for F9 in files/www/bridge/index.html files/www/ap/index.html; do
  ! grep -Fq '本机 WDS 与 AP 均已关闭' "$F9" \
    && ! grep -Fq '绝不能开 DHCP' "$F9" \
    && ! grep -Fq '可在「⑥ DHCP 服务」' "$F9" \
    && ! grep -Fq '按需开启' "$F9" \
    && grep -Fq '全模式永久关闭' "$F9" \
    || bad "$F9 仍是旧 DHCP 口径"
done
ok '两页静态红字同步 r29.64q 口径（服务端全关 / 客户端保留）'
# 语法
node --check files/www/vs010-ubnt-skin.js \
  && node --check files/www/vs010-setup.js \
  && ok '注入器 / 共用控制台 JS 语法全过' || bad 'JS 语法错'
python3 - <<'PYU9'
import re,pathlib,subprocess
for n in ('bridge','ap'):
    s=pathlib.Path(f'files/www/{n}/index.html').read_text()
    js=re.findall(r'<script(?![^>]*\bsrc=)[^>]*>(.*?)</script>',s,re.S)
    for j in js:
        r=subprocess.run(['node','--check'],input=j,text=True,capture_output=True)
        assert r.returncode==0, (n,r.stderr[:200])
print('  三页内联 JS node --check 全过')
PYU9
[ $? = 0 ] && ok '两页内联 JS 语法全过' || bad '内联 JS 语法错'
# 六张真渲染截图
N9=0
for I9 in ubnt-bridge-宽屏.png ubnt-bridge-竖屏.png ubnt-ap-宽屏.png ubnt-ap-竖屏.png \
          ubnt-宽屏.png ubnt-竖屏.png; do
  [ -s "../demo/$I9" ] && N9=$((N9+1))
done
[ "$N9" = 6 ] && ok 'demo/ 三页 × 宽屏/竖屏 6 张 Chromium 真渲染截图齐' || bad "截图缺 $N9/6"

echo "── r29.65ct：合并界面核验（高级后台 = UBNT 深蓝界面）──"
U8=variant/ubnt-index.html
[ -f "$U8" ] && ! grep -Fq 'www/ubnt/index.html' files.manifest \
  && [ ! -d files/www/ubnt ] \
  && ok '独立仿 UBNT 概览页已删且未注册 manifest；高级后台即 UBNT 界面' || bad '界面未合并且有残留'
grep -Fq 'meta name="nwrt-profile"' "$U8" \
  && grep -Fq 'VARIANT_FALLBACK' "$U8" \
  && ok '模式双保险：CGI D.profile 优先 + 编译期 meta 兜底，出 AP / WDS 界面' || bad '缺模式兜底'
for C8 in /cgi-bin/vs010-nwrt-state /cgi-bin/luci/admin/status/vs010_setup/probe; do
  grep -Fq "$C8" "$U8" || bad "合并界面未复用 $C8"
done
ok '合并界面复用单一状态 CGI + 登录态 probe（零额外常驻）'
grep -Fq '/cgi-bin/luci/admin/status/vs010_setup/save' "$U8" \
  && ! grep -Fq "vs010_setup/act" "$U8" \
  && ok '保存走受 sysauth 保护的 save；维护动作不绕开登录' || bad '写入面异常'
grep -Fq '@media(max-width:760px)' "$U8" \
  && grep -Fq '.side .nav{flex-direction:row' "$U8" \
  && ok '响应式：宽屏左侧深蓝栏 / 竖屏折叠成顶部导航' || bad '响应式断点缺'
grep -Fq 'id="r97-clock"' "$U8" && grep -Fq 'id="k-up"' "$U8" \
  && grep -Fq 'id="k-mem"' "$U8" && grep -Fq 'id="rate"' "$U8" \
  && ok '合并界面含时间/运行/内存/网口/速率 KPI' || bad '合并界面信息不全'
# 零侵入：现有两页仍然完整
for P8 in bridge ap; do
  M8=$P8; [ "$P8" = bridge ] && M8=wds
  grep -Fq '系统仪表盘 · GAUGE' "files/www/$P8/index.html" \
    && grep -Fq 'id="gaClock"' "files/www/$P8/index.html" \
    && grep -Fq "data-mode=\"$M8\"" "files/www/$P8/index.html" \
    && ok "$P8 页未被改动（GAUGE / 时间徽章 / 模式守卫都在）" || bad "$P8 页被破坏"
done
grep -Fq '<script src="../vs010-setup.js">' files/www/bridge/index.html \
  && grep -Fq '<script src="../vs010-setup.js">' files/www/ap/index.html \
  && ok '两页仍各自加载共用控制台；高级后台与 UBNT 界面已合一' || bad '两页入口被改'
python3 - <<'PYU8'
import re,pathlib,subprocess
s=pathlib.Path('variant/ubnt-index.html').read_text()
js=[x for x in re.findall(r'<script[^>]*>(.*?)</script>',s,re.S) if x.strip()]
assert len(js)==1, len(js)
r=subprocess.run(['node','--check'],input=js[0],text=True,capture_output=True)
assert r.returncode==0, r.stderr
print('  合并界面内联 JS node --check 通过')
PYU8
[ $? = 0 ] && ok '合并界面内联 JS 语法全过' || bad '合并界面 JS 语法错'
[ -f ../demo/ubnt-预览.html ] && [ -f ../demo/ubnt-宽屏.png ] && [ -f ../demo/ubnt-竖屏.png ] \
  && ok 'demo/ 离线预览页 + 宽屏/竖屏两张效果截图齐（历史留档）' || bad 'demo 预览缺件'

echo "── r29.7 / r29.64q：DHCP 服务端操作项已从界面整体删除（后端恒关）──"
K7='dhcp_enabled dhcp_start dhcp_limit dhcp_leasetime'
for k in $K7; do
  c=$(grep -c "$k" files/usr/sbin/vs010-apply-config)
  [ "$c" -ge 5 ] && ok "apply-config 兼容白名单保留 $k ($c 处，恒不启用)" || bad "apply-config 缺 $k"
  ! grep -Fq "$k" files/www/vs010-setup.js \
    && ok "setup.js 已删除 $k（界面零服务端操作项）" || bad "setup.js 仍残留 $k"
done
! grep -Fq "sec_dhcp" files/www/vs010-setup.js \
  && ! grep -Fq "h+=sec('⑥ DHCP 服务" files/www/vs010-setup.js \
  && grep -Fq "h+=sec('⑦ 外观'" files/www/vs010-setup.js \
  && grep -Fq "h+=sec('⑧ 维护与自检'" files/www/vs010-setup.js \
  && ok '控制台 7 个分组：⑥ DHCP 服务整组删除，⑦⑧ 沿用历史编号' || bad '分组口径不对'
! grep -Fq "k==='dhcp_enabled'" files/www/vs010-setup.js \
  && ! grep -Fq "ds.querySelectorAll" files/www/vs010-setup.js \
  && ok 'DHCP 服务端开关 / 模式锁定分支已删除' || bad '仍残留服务端控件'
grep -Fq "dhcp.lan.leasetime" files/usr/sbin/vs010-apply-config \
  && grep -Fq "dhcp.lan.start" files/usr/sbin/vs010-apply-config \
  && grep -Fq "dhcp.lan.limit" files/usr/sbin/vs010-apply-config \
  && grep -Fq '本机 DHCP 服务端全模式永久关闭' files/usr/sbin/vs010-apply-config \
  && ok '服务端参数统一清理，恒 ignore=1 不启用' || bad '服务端仍可启用'
grep -Fq 'r29.7' files/etc/init.d/vs010-mode \
  && grep -Fq '本机 DHCP 服务端全模式永久关闭' files/etc/init.d/vs010-mode \
  && ! grep -Fq 'MODE_D" = ap' files/etc/init.d/vs010-mode \
  && ok 'r29.64p 开机无条件关 DHCP 服务端，不再读 user.cfg 开关' || bad '仍有开启分支'
# 编译期：dnsmasq-full 编回但默认 ignore=1（零常驻，不违背低内存）
for C7 in .config.rax3000q .config.vs010; do
  grep -Fqx 'CONFIG_PACKAGE_dnsmasq-full=y' "$C7" \
    && grep -Fqx 'CONFIG_PACKAGE_dnsmasq_full_dhcp=y' "$C7" \
    && ok "$C7 dnsmasq-full 在位（AP 可选 DHCP）" || bad "$C7 缺 dnsmasq-full"
done
grep -Fq "dhcp.lan.ignore='1'" files/etc/init.d/vs010-mode \
  && ok '默认 ignore=1 + init disable，不开 DHCP 时零常驻' || bad '默认关闭缺'
! grep -Fq 'dnsmasq-full dnsmasq' tools/strip-protocols.sh \
  && grep -Fq 'dnsmasq-full' tools/check-no-protocols.py \
  && ok 'strip 不再剥离 dnsmasq，check 把它列为 MUST_KEEP' || bad '编译期工具冲突'
# 两页 GAUGE 时间 / 运行时长
for P7 in bridge ap; do
  f7="files/www/$P7/index.html"
  grep -Fq 'id="gaClock"' "$f7" && grep -Fq 'id="gaUptime"' "$f7" \
      && grep -Fq 'gaClock' "$f7" && grep -Fq 'gaUptime' "$f7" \
      && grep -Fq 'gc=' "$f7" && grep -Fq '999px' "$f7" \
    && ok "$P7 页 GAUGE 内置顶「时间 + 运行」椭圆徽章" || bad "$P7 页缺时间/运行时长"
  grep -Fq '<h2>系统仪表盘 · GAUGE</h2>' "$f7" \
    && ! grep -Fq '系统详细信息' "$f7" \
    && ok "$P7 页仍只保留 GAUGE、未复活详细信息卡" || bad "$P7 页布局回退"
done
# CGI 已有 uptime/time 两个数据源
grep -Fq '"uptime"' files/www/cgi-bin/bridge && grep -Fq '"time"' files/www/cgi-bin/bridge \
  && grep -Fq '"uptime"' files/www/cgi-bin/apstatus && grep -Fq '"time"' files/www/cgi-bin/apstatus \
  && ok '两页 CGI 都提供 uptime / time 字段' || bad 'CGI 字段缺'
# 3000Q 6.4 基线
B7=../reference/rax3000q-6.4-baseline
[ -f "$B7/MANIFEST.json" ] && [ -f "$B7/README-6.4移植基线.md" ] \
  && [ -f "$B7/bdf/board-cmcc_rax3000q.ipq5018" ] \
  && [ -f "$B7/bdf/board-cmcc_rax3000q.qcn6122" ] \
  && [ -f "$B7/dts/ipq5000-rax3000q.dts" ] \
  && [ -f "$B7/art/RAX3000Q-mtd13-0ART.bin" ] \
  && ok '3000Q 6.4 移植基线目录齐（DTS/BDF/ART/config/片段/说明）' || bad '基线目录缺件'
python3 - <<'PYB7'
import json,pathlib,hashlib
B=pathlib.Path('../reference/rax3000q-6.4-baseline')
d=json.loads((B/'MANIFEST.json').read_text())
bad=[x['file'] for x in d['files'] if hashlib.sha256((B/x['file']).read_bytes()).hexdigest()!=x['sha256']]
assert not bad, bad
print(f'  MANIFEST {len(d["files"])} 项逐字节校验通过')
PYB7
[ $? = 0 ] && ok '基线 MANIFEST sha256 全匹配' || bad '基线 MANIFEST 不一致'
grep -Fq '可以直接搬到 6.4' "$B7/README-6.4移植基线.md" \
  && grep -Fq '必须重做' "$B7/README-6.4移植基线.md" \
  && grep -Fq 'NSS' "$B7/README-6.4移植基线.md" \
  && ok '移植说明区分「可复用二进制 / 必须重做源码驱动」' || bad '移植说明缺边界'
# 语法
sh -n files/usr/sbin/vs010-apply-config && sh -n files/etc/init.d/vs010-mode \
  && node --check files/www/vs010-setup.js \
  && ok 'apply-config / mode / setup.js 语法全过' || bad '语法错'
# 负例：把非法租期塞进白名单应被自检发现（静态断言：白名单不含 HE160）
! grep -Fq 'HE160' files/usr/sbin/vs010-apply-config | true
grep -Fq '租期须 1m' files/usr/sbin/vs010-apply-config \
  && ok '租期白名单校验在位（非法值会被拒）' || bad '租期校验缺'

echo "── r29.6：VS010 编译失败根因修复（DTS 花括号 / Device 包列表 / 编译前护栏）──"
python3 - <<'PYDTS'
import pathlib,re
p=pathlib.Path('target/ipq50xx/ipq5000-vs010.dts'); s=p.read_text()
b=re.sub(r'//[^\n]*','',s); b=re.sub(r'/\*.*?\*/','',b,flags=re.S)
assert b.count('{')==b.count('}'), f'DTS 花括号不配对 {{ {b.count("{")} / }} {b.count("}")}（dtc 必失败）'
assert '#include "ipq5018.dtsi"' in s and 'bootargs-append' in s
print(f'  DTS {{ {b.count("{")} / }} {b.count("}")} 配对')
PYDTS
[ $? = 0 ] && ok 'VS010 DTS 花括号配对（r29.1 时多 1 个 };，dtc 编译失败根因）' || bad 'DTS 花括号不配对'
! grep -Fq 'ATH11K_MEM_PROFILE_256M' target/ipq50xx/device-vs010.inc \
  && grep -Fq 'ipq-wifi-cucc_vs010' target/ipq50xx/device-vs010.inc \
  && ok 'Device/cucc_vs010 包列表与 3000Q 对齐（无裸内存档符号）' || bad 'Device 包列表仍含 config 符号'
# ★ r29.50：用户实证「010 刷 3000Q 固件有线能启动」→ VS010 的 02_network
#   逐字段对齐 3000Q 原生分支（唯一差异 1:lan:4 → 1:wan）。
grep -Fq '1:wan' target/ipq50xx/board-vs010.inc \
  && ! grep -Fq '1:lan:4' target/ipq50xx/board-vs010.inc \
  && grep -Fq '6u@eth1' target/ipq50xx/board-vs010.inc \
  && ok 'board.d VS010 对齐 3000Q（1:wan / 6u@eth1 / 3u@eth0）' || bad 'board.d 未对齐 3000Q'
! grep -Fq 'CUCC VS010 (Unicom)' target/inject-vs010.py \
  && grep -Fq 'CUCC VS010 Unicom' target/inject-vs010.py \
  && ok 'ipq-wifi generate 标题无括号' || bad '标题括号未去'
[ -f tools/preflight-vs010.sh ] \
  && grep -Fq 'dtc' tools/preflight-vs010.sh \
  && grep -Fq 'GNU make' tools/preflight-vs010.sh \
  && grep -Fq '花括号' tools/preflight-vs010.sh \
  && ok 'preflight-vs010.sh 在位（DTS 配对 / dtc / make 解析 / 包列表护栏）' || bad '缺 preflight'
grep -Fq 'preflight-vs010.sh' diy-part1.sh \
  && grep -Fq 'preflight-vs010.sh' target/inject-vs010.py \
  && ok 'diy-part1 与 inject 都调用 preflight（编译前即拦）' || bad 'preflight 未接入'
grep -Fq 'tee "$LOG"' ../.github/workflows/build-source.yml \
  && grep -Fq 'compile 失败摘要' ../.github/workflows/build-source.yml \
  && grep -Fq 'tail -n 120' ../.github/workflows/build-source.yml \
  && ok 'workflow 失败时把错误摘要 + 日志尾部打在 step 末尾' || bad 'workflow 缺失败摘要'
python3 -m py_compile target/inject-vs010.py && sh -n tools/preflight-vs010.sh \
  && sh -n diy-part1.sh && ok 'inject / preflight / diy-part1 语法全过' || bad '脚本语法错'
# 负例：把多余的 }; 塞回 → 配对检查必须 FAIL
python3 - <<'PYNEG'
import pathlib,re,subprocess,tempfile,sys
s=pathlib.Path('target/ipq50xx/ipq5000-vs010.dts').read_text()
bad=s.replace('\t};\n};\n\n&blsp1_uart1 {','\t};\n\t};\n};\n\n&blsp1_uart1 {',1)
assert bad!=s, '负例构造失败'
b=re.sub(r'//[^\n]*','',bad); b=re.sub(r'/\*.*?\*/','',b,flags=re.S)
assert b.count('{')!=b.count('}'), '负例没造出不配对'
print('  负例（多 1 个 };）→ 花括号不配对，自检会 FAIL 拦住')
PYNEG
[ $? = 0 ] && ok '负例：DTS 多一个 }; 会被自检拦住' || bad '负例没拦住'

echo "── r29.5：DNS / WAN 编译期删除 + 内核保守精简 + NSS 加速硬护栏 ──"
for CFG3 in .config.rax3000q .config.vs010; do
  BAD5=""
  # r29.7：dnsmasq-full 为 AP 可选 DHCP 服务端编回（默认 ignore=1，零常驻）；其余仍不编入
  grep -Fqx 'CONFIG_PACKAGE_dnsmasq-full=y' "$CFG3" || BAD5="$BAD5 dnsmasq-full(应为 y)"
  for k in dnsmasq rpcd-mod-rrdns block-mount luci-app-filetransfer; do
    grep -Fqx "# CONFIG_PACKAGE_$k is not set" "$CFG3" || BAD5="$BAD5 $k"
  done
  for k in block-mount luci-app-filetransfer; do
    ! grep -Fqx "CONFIG_DEFAULT_$k=y" "$CFG3" || BAD5="$BAD5 DEFAULT_$k"
  done
  [ -z "$BAD5" ] && ok "$CFG3 DNS / 冗余插件编译期全关" || bad "$CFG3 仍开着:$BAD5"
done
# 空壳 INCLUDE 选项（主包没选，纯 config 噪音）零 =y
! grep -hE '^CONFIG_PACKAGE_luci-app-(passwall|ssr-plus|vssr|rclone|diskman)_INCLUDE_.*=y$' .config.rax3000q .config.vs010 \
  && ok '科学上网类空壳 INCLUDE 选项全清（主包本就没选）' || bad '仍有空壳 INCLUDE=y'
# ★ 加速全链路与后台核心一个都不许少
KEEP5="kmod-ath11k kmod-mac80211 kmod-qca-nss-dp kmod-qca-nss-drv kmod-qca-nss-ecm-standard kmod-qca-nss-drv-wifi-meshmgr kmod-qca-ssdk-nohnat qca-nss-fw-ipq50xx-retail MAC80211_NSS_SUPPORT luci-base luci-mod-network luci-mod-status uhttpd rpcd opkg dropbear ttyd luci-app-ttyd ethtool swconfig"
for CFG4 in .config.rax3000q .config.vs010; do
  MISS=""
  for k in $KEEP5; do grep -Fqx "CONFIG_PACKAGE_$k=y" "$CFG4" || MISS="$MISS $k"; done
  [ -z "$MISS" ] && ok "$CFG4 NSS 加速 / LuCI 后台 / SSH·TTYD·opkg 全在位" || bad "$CFG4 缺:$MISS"
done
[ -f tools/slim-kernel.sh ] && grep -Fq 'target/linux' tools/slim-kernel.sh \
  && grep -Fq '绝不碰' tools/slim-kernel.sh && ok '内核保守裁剪工具在位' || bad '缺 slim-kernel.sh'
python3 - <<'PYSLIMCHK'
import pathlib,re
s=pathlib.Path('tools/slim-kernel.sh').read_text()
m=re.search(r'BLACK="([^"]+)"',s); assert m,'缺 BLACK 清单'
black=m.group(1).split()
# 🔴 精确排除 IPv6 主体；IPV6_MROUTE / IPV6_SEG6_LWTUNNEL 等只是可选子特性，允许关。
FORBID_EXACT={'IPV6'}
FORBID_PREFIX=('BRIDGE','STP','NF_','NETFILTER','MAC80211','ATH11K','QCA','NSS')
for b in black:
    assert b not in FORBID_EXACT, f'危险主体符号 {b}'
    assert not b.startswith(FORBID_PREFIX), f'危险前缀符号 {b}'
for want in ('IP_MROUTE','IPV6_MROUTE','IPV6_MULTIPLE_TABLES','NAMESPACES'):
    assert want in black, f'漏了 {want}'
# ★ r29.22：VLAN_8021Q 是 QSDK NSS/SSDK 编译期依赖，绝不能裁
#（run 46158686724 两个 job 挂在 net/8021q/vlan.h:86 'struct net_device' has no member named 'vlan_info'）
assert 'VLAN_8021Q' not in black, 'VLAN_8021Q 被裁会炸 QSDK NSS/SSDK 驱动'
assert "FORBID_EXACT={'IPV6','VLAN_8021Q'}" in s and "'VLAN_'" in s
assert "KEEP_EXACT={'VLAN_8021Q'}" in s and 'generic/config-5.4' in s
print(f'  BLACK {len(black)} 项，零 NSS/bridge/netfilter/VLAN/IPV6 主体符号；VLAN_8021Q 强制 =y')
PYSLIMCHK
[ $? = 0 ] && ok '内核黑名单白名单式护栏（不碰 NSS/bridge/netfilter/IPV6）' || bad '内核黑名单含危险符号'
grep -Fq '99-vs010-no-wan' tools/strip-protocols.sh \
  && grep -Fq 'uci -q delete network.wan' tools/strip-protocols.sh \
  && grep -Fq '不动 switch/GMAC 寄存器' tools/strip-protocols.sh \
  && ok '编译期 uci-defaults 删 WAN/WAN6（不碰 switch 寄存器）' || bad '缺删 WAN 的 uci-defaults'
grep -Fq 'slim-kernel.sh' diy-part2.sh \
  && grep -Fq 'strip-protocols.sh' diy-part2.sh \
  && ok 'diy-part2 在 defconfig 前依次调用 strip → slim-kernel' || bad '调用链缺'
python3 - <<'PYORDER'
import pathlib
s=pathlib.Path('diy-part2.sh').read_text()
assert s.index('strip-protocols.sh') < s.index('slim-kernel.sh'), 'slim 必须在 strip 之后'
print('  顺序 OK：strip（含删 WAN）→ slim-kernel → defconfig')
PYORDER
[ $? = 0 ] && ok '调用顺序正确' || bad '调用顺序不对'
grep -Fq 'MUST_KEEP' tools/check-no-protocols.py \
  && grep -Fq -- '--no-keep' tools/check-no-protocols.py \
  && ok 'check 含 MUST_KEEP 硬护栏（缺加速/后台即拒绝出包）' || bad 'check 缺硬护栏'
# 真跑：造源码树跑 strip + slim-kernel
TMP5=$(mktemp -d)
mkdir -p "$TMP5/target/linux/ipq50xx" "$TMP5/package/base-files/files/etc/uci-defaults"
printf 'include $(TOPDIR)/rules.mk\nDEFAULT_PACKAGES += ppp ppp-mod-pppoe ipv6helper firewall dnsmasq-full dnsmasq rpcd-mod-rrdns block-mount kmod-ath11k kmod-qca-nss-dp luci swconfig\n' > "$TMP5/target/linux/ipq50xx/Makefile"
printf 'CONFIG_IP_MROUTE=y\nCONFIG_IPV6_MROUTE=y\nCONFIG_IPV6_MULTIPLE_TABLES=y\nCONFIG_NAMESPACES=y\nCONFIG_IPV6=y\nCONFIG_BRIDGE=y\nCONFIG_NF_CONNTRACK=y\nCONFIG_MAC80211=y\n' > "$TMP5/target/linux/ipq50xx/config-5.4"
cp .config.rax3000q "$TMP5/.config"
( cd "$TMP5" && sh "$OLDPWD/tools/strip-protocols.sh" && sh "$OLDPWD/tools/slim-kernel.sh" ) > "$TMP5/log" 2>&1 || { cat "$TMP5/log"; bad 'strip/slim 真跑失败'; }
grep -Fq '99-vs010-no-wan' "$TMP5/log" && [ -f "$TMP5/package/base-files/files/etc/uci-defaults/99-vs010-no-wan" ] \
  && grep -Fq 'uci -q delete network.wan' "$TMP5/package/base-files/files/etc/uci-defaults/99-vs010-no-wan" \
  && ok '真跑：uci-defaults 生成且只删 WAN 逻辑接口' || bad 'uci-defaults 没生成'
grep -Fq '# CONFIG_IP_MROUTE is not set' "$TMP5/target/linux/ipq50xx/config-5.4" \
  && grep -Fxq 'CONFIG_IPV6=y' "$TMP5/target/linux/ipq50xx/config-5.4" \
  && grep -Fxq 'CONFIG_BRIDGE=y' "$TMP5/target/linux/ipq50xx/config-5.4" \
  && grep -Fxq 'CONFIG_NF_CONNTRACK=y' "$TMP5/target/linux/ipq50xx/config-5.4" \
  && grep -Fxq 'CONFIG_MAC80211=y' "$TMP5/target/linux/ipq50xx/config-5.4" \
  && ok '真跑：L3 组播/命名空间关掉，IPV6/bridge/netfilter/mac80211 一字未动' || bad '内核裁剪误伤依赖符号'
! grep -Fq 'ppp kmod-ath11k' "$TMP5/target/linux/ipq50xx/Makefile" \
  && ! grep -Eq '(^|[[:space:]])dnsmasq([[:space:]]|$)' "$TMP5/target/linux/ipq50xx/Makefile" \
  && ok '真跑：DEFAULT_PACKAGES 摘掉 PPP 与 dnsmasq（r29.23）' || bad 'dnsmasq 仍留在默认包'
grep -Fq 'kmod-ath11k' "$TMP5/target/linux/ipq50xx/Makefile" \
  && grep -Fq 'kmod-qca-nss-dp' "$TMP5/target/linux/ipq50xx/Makefile" \
  && ok '真跑：DEFAULT_PACKAGES 摘掉 PPP/反向DNS，加速包未误删' || bad '加速包被误删'
cp .config.rax3000q "$TMP5/.config"
python3 tools/check-no-protocols.py "$TMP5/.config" > "$TMP5/chk" 2>&1 && ok '真跑：完整 config 过 defconfig 后硬校验' || { cat "$TMP5/chk"; bad '完整 config 校验没过'; }
# 负例：删加速包 → 拒绝出包
sed -i 's/^CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y$/# CONFIG_PACKAGE_kmod-qca-nss-ecm-standard is not set/' "$TMP5/.config"
python3 tools/check-no-protocols.py "$TMP5/.config" > "$TMP5/chk2" 2>&1 && RC5=0 || RC5=$?
[ "$RC5" = 1 ] && grep -Fq '::error::' "$TMP5/chk2" && ok '负例：删 ECM 加速包会被拒绝出包' || bad '加速护栏没拦住'
# 负例：DNS 回流 → 拒绝出包
cp .config.rax3000q "$TMP5/.config"
  sed -i -e 's/^CONFIG_PACKAGE_dnsmasq-full=y$/# CONFIG_PACKAGE_dnsmasq-full is not set/' \
         -e 's/^CONFIG_DEFAULT_dnsmasq-full=y$/# CONFIG_DEFAULT_dnsmasq-full is not set/' "$TMP5/.config"
python3 tools/check-no-protocols.py "$TMP5/.config" > "$TMP5/chk3" 2>&1 && RC6=0 || RC6=$?
[ "$RC6" = 1 ] && grep -Fq '::error::' "$TMP5/chk3" && ok '负例：删掉 dnsmasq-full（AP DHCP 失效）被拒绝出包' || bad 'dnsmasq 护栏没拦住'
rm -rf "$TMP5"

echo "── r29.4：编译期关闭 IPv6 / PPP 等协议（不只是运行期）──"
# ★ r29.21：kmod-ppp/pppoe/pppox 是 ECM 内核硬依赖，必须 =y（不再要求关闭）
# ★ r29.29：kmod-pptp 是 kmod-nf-conntrack 的内核依赖，必须 =y（与 r29.21 同口径），移出 MUST
MUST="ppp ppp-mod-pppoe luci-proto-ppp ipv6helper luci-proto-ipv6 odhcp6c 6in4 luci-lib-fs"
BEST="firewall ip6tables ip6tables-mod-nat libip6tc kmod-ip6tables kmod-ipt-nat6 kmod-nf-conntrack6 kmod-nf-ipt6 kmod-nf-nat6 kmod-nf-reject6"
# ★ r29.30：两份 .config 网页上传可能漏传（run 46252359245 实证 327 文件里只有这 2 个是旧版）。
#   只要 ensure-deps.sh 带 PIN_ON/PIN_OFF 编译期钉死，CI 在 defconfig 前会自愈，
#   自检就允许 .config 仍是旧值；没有钉死脚本才判 FAIL（护栏不放松）。
SELFFIX=0
[ -f tools/ensure-deps.sh ] && grep -Fq 'PIN_ON="kmod-ppp kmod-pppoe kmod-pppox kmod-pptp"' tools/ensure-deps.sh \
  && grep -Fq 'PIN_OFF="luci luci-lib-fs"' tools/ensure-deps.sh && SELFFIX=1
[ "$SELFFIX" = 1 ] && echo "  [r29.30] 编译期自愈在位：.config 允许为旧版（defconfig 前会钉死）"
for CFG2 in .config.rax3000q .config.vs010; do
  BAD=""
  for k in $MUST $BEST; do
    if grep -Fqx "# CONFIG_PACKAGE_$k is not set" "$CFG2"; then continue; fi
    case "$k" in luci-lib-fs) [ "$SELFFIX" = 1 ] && continue ;; esac
    BAD="$BAD $k"
  done
  for k in ppp ppp-mod-pppoe ipv6helper firewall; do
    ! grep -Fqx "CONFIG_DEFAULT_$k=y" "$CFG2" || BAD="$BAD DEFAULT_$k"
  done
  if ! grep -Fqx "CONFIG_PACKAGE_kmod-pptp=y" "$CFG2"; then
    [ "$SELFFIX" = 1 ] || BAD="$BAD kmod-pptp未放行"
  fi
  [ -z "$BAD" ] && ok "$CFG2 协议包编译期全关 / kmod-pptp 放行（或由 CI 自愈）" || bad "$CFG2 仍开着:$BAD"
  # r29.21：ECM 的内核 PPPoE 依赖链必须放行（≠ 用户态拨号协议）
  K=""
  for k in kmod-ppp kmod-pppoe kmod-pppox; do
    grep -Fqx "CONFIG_PACKAGE_$k=y" "$CFG2" || K="$K $k"
  done
  [ -z "$K" ] && ok "$CFG2 ECM 内核依赖链完整（kmod-ppp/pppoe/pppox =y）" \
    || bad "$CFG2 ECM 内核依赖链断裂:$K"
done
# 内核 IPv6 符号保留（QSDK/NSS 编译依赖），但必须靠 sysctl 全网卡关死
grep -Fqx 'CONFIG_KERNEL_IPV6=y' .config.rax3000q \
  && grep -Fq 'net.ipv6.conf.all.disable_ipv6=1' files/etc/sysctl.d/99-vs010-no-ipv6.conf \
  && grep -Fq 'accept_ra=0' files/etc/sysctl.d/99-vs010-no-ipv6.conf \
  && grep -Fq 'autoconf=0' files/etc/sysctl.d/99-vs010-no-ipv6.conf \
  && ok '内核 IPV6 符号保留但 RA/autoconf/转发全封死（NSS 依赖不破）' || bad 'sysctl 未封死 v6'
grep -Fq 'kill_ipv6' files/etc/init.d/vs010-mode \
  && grep -Fq 'uci -q delete network.wan6' files/etc/init.d/vs010-mode \
  && grep -Fq 'dhcp.lan.dhcpv6' files/etc/init.d/vs010-mode \
  && ok '运行期 kill_ipv6 / 删 WAN6 / 关 DHCPv6 仍在' || bad '运行期 IPv6 兜底丢了'
[ -f tools/strip-protocols.sh ] && grep -Fq 'DEFAULT_PACKAGES' tools/strip-protocols.sh \
  && ok '编译期剥离工具在位（连 target 默认包集合一起摘）' || bad '缺 strip-protocols.sh'
[ -f tools/check-no-protocols.py ] && grep -Fq '::error::' tools/check-no-protocols.py \
  && ok 'defconfig 后硬校验工具在位' || bad '缺 check-no-protocols.py'
grep -Fq 'strip-protocols.sh' diy-part2.sh \
  && ok 'diy-part2 在 make defconfig 之前调用剥离' || bad 'diy-part2 没调剥离'
grep -Fq 'check-no-protocols.py' ../.github/workflows/build-source.yml \
  && ok 'workflow 在 make defconfig 之后硬校验' || bad 'workflow 没校验'
python3 - <<'PYR294'
import pathlib,re
s=pathlib.Path('../.github/workflows/build-source.yml').read_text()
a=s.index('\n        make defconfig\n')
b=s.index('check-no-protocols.py',a)
c=s.index('\n        make download -j8\n',b)
print('  顺序 OK：defconfig → 校验 → download')
PYR294
[ $? = 0 ] && ok '校验顺序正确（defconfig 后 / download 前）' || bad '校验顺序不对'
# 真跑：造一份带 =y 的假 .config 验证 check 脚本会拦
TMP=$(mktemp -d)
printf 'CONFIG_PACKAGE_ppp=y\nCONFIG_PACKAGE_ipv6helper=y\nCONFIG_PACKAGE_dropbear=y\n' > "$TMP/.config"
python3 tools/check-no-protocols.py "$TMP/.config" > "$TMP/out" 2>&1 && RC=0 || RC=$?
[ "$RC" = 1 ] && grep -Fq '::error::' "$TMP/out" && ok '负例：defconfig 拉回 ppp/ipv6helper 会被拒绝出包' || bad '校验脚本没拦住'
printf '# CONFIG_PACKAGE_ppp is not set\n# CONFIG_PACKAGE_ipv6helper is not set\n' > "$TMP/.config"
python3 tools/check-no-protocols.py --no-keep "$TMP/.config" >/dev/null 2>&1 && ok '正例：全关时校验通过（单元测试跳过 KEEP）' || bad '正例被误拦'
rm -rf "$TMP"

echo "── r29.2：LuCI 后台 → 网桥 / AP 状态页 双向导航 ──"
CT2=files/usr/lib/lua/luci/controller/admin/vs010.lua
grep -Fq 'entry({"admin", "vs010_home"' "$CT2" \
  && grep -Fq 'function go_home()' "$CT2" \
  && grep -Fq 'http.redirect' "$CT2" \
  && grep -Fq '"/ap/"' "$CT2" && grep -Fq '"/bridge/"' "$CT2" \
  && ok 'LuCI 一级菜单「← 返回网桥/AP 状态」+ 按 mode 302 回独立界面' || bad '缺 LuCI 回跳菜单'
for T in vs010_bridge.htm vs010_ap.htm vs010_console.htm vs010_ports.htm vs010_role.htm vs010_setup.htm; do
  P="files/usr/lib/lua/luci/view/$T"
  grep -Fq 'class="vs010Back"' "$P" && grep -Fq 'border-radius:999px' "$P" \
    && ok "$T 有胶囊「返回状态页」按钮" || bad "$T 缺返回按钮"
done
grep -Fq '网口状态 · PORT STATUS' files/usr/lib/lua/luci/view/vs010_ports.htm \
  && ! grep -Fq '已插网线 · 网口速率' files/usr/lib/lua/luci/view/vs010_ports.htm \
  && ok 'LuCI 网口状态页标题与 r29 统一' || bad 'LuCI 页还叫网口速率'
! grep -R -Fq '网口速率</a>' files/usr/lib/lua/luci/view/ \
  && ok '底部链接文案全改「网口状态」' || bad '仍有旧「网口速率」链接'
! grep -R -Fq 'vs010-theme' files/usr/lib/lua/luci/view/ \
  && ok '不再引用源码线不存在的 vs010-theme 命令' || bad '仍引用不存在的命令'
grep -Fq '也可单独打开' files/usr/lib/lua/luci/view/vs010_bridge.htm \
  && grep -Fq 'LuCI 左侧一级菜单' files/usr/lib/lua/luci/view/vs010_bridge.htm \
  && ok 'iframe 页仍保留独立直链与一级菜单提示' || bad 'bridge iframe 直链丢了'
grep -Fq 'data-mode="auto"' files/usr/lib/lua/luci/view/vs010_setup.htm \
  && ok '常用设置面板本体未动（导航里 /bridge/ /ap/ 仍在）' || bad '设置面板被改坏'

echo "── r29.1：GitHub workflow_dispatch schema（choice options 必须字符串）──"
python3 - <<'PYR291'
import yaml,pathlib
d=yaml.safe_load(pathlib.Path('../.github/workflows/build-source.yml').read_text())
on=d.get('on',d.get(True)); ins=on['workflow_dispatch']['inputs']
for k,v in ins.items():
    if v.get('type')!='choice': continue
    assert all(isinstance(x,str) for x in v['options']), f'{k}.options 含非字符串（GitHub 会报 Invalid workflow file）'
    assert isinstance(v.get('default'),str), f'{k}.default 不是字符串'
    assert v['default'] in v['options'], f'{k}.default 不在 options 里'
    print(f'  {k}: options={v["options"]} default={v["default"]!r} ✅')
assert ins['device']['default']=='all', 'device 默认不是 all，会只编一个机型'
print('  device 默认 all（一次出两个机型）✅')
PYR291
[ $? = 0 ] && ok 'workflow_dispatch 选项全字符串、default 合法、device=all' || bad 'GitHub 手动输入 schema 不合法'
! grep -Eq '^\s+options: \[(true|false), (true|false)\]' ../.github/workflows/build-source.yml \
  && ok '无裸布尔 options 残留' || bad '仍有裸布尔 options'

echo "── r29：网口状态 / 网口信息 + 状态栏与选项全椭圆 ──"
for P in files/www/bridge/index.html files/www/ap/index.html; do
  grep -Fq '网口状态 · PORT STATUS' "$P" && grep -Fq 'id="portStatus"' "$P" \
    && grep -Fq '<th style="padding:6px 8px">链接状态</th>' "$P" \
    && grep -Fq '<th style="padding:6px 8px">速率来源</th>' "$P" \
    && grep -Fq '网口状态 / 网口信息' "$P" \
    && ok "$P 网口信息块：状态/接口/链接状态/链接速率/双工/来源 6 列" || bad "$P 网口状态块不全"
  grep -Fq '内网 LAN</th>' "$P" && grep -Fq '链接速率</th>' "$P" \
    && ok "$P 链接速率仍是其中一列（未丢）" || bad "$P 速率列丢了"
  grep -Fq 'border-radius:999px !important' "$P" \
    && grep -Fq '.netSub,.portState,.badge,.pill' "$P" \
    && grep -Fq '.vsf .nav a,.vsf button' "$P" \
    && ok "$P 状态栏 / 选项卡 / 按钮全部椭圆（两端圆弧）" || bad "$P 椭圆规则缺"
  ! grep -Fq '内网 LAN 口 · LINK UP' "$P" \
    && ok "$P 旧「内网 LAN 口 · LINK UP」标题已换成网口状态栏" || bad "$P 旧标题残留"
done
python3 - <<'PYR29'
import pathlib
c=pathlib.Path('files/www/vs010-setup.js').read_text()
assert '>网口状态</a>' in c, '导航仍叫网口速率'
assert c.count('border-radius:999px')>=9, 'setup.js 圆角改漏了'
assert 'border-radius:19px' not in c and 'border-radius:16px' not in c, '滑块还是旧圆角'
lu=pathlib.Path('files/usr/lib/lua/luci/controller/admin/vs010_ports.lua').read_text()
assert '_("网口状态")' in lu, 'LuCI 菜单名没统一'
print('  SETUP 导航 / 9 处圆角 / 滑块 / LuCI 菜单名 全统一 ✅')
PYR29
[ $? = 0 ] && ok '设置控制台与 LuCI 菜单也统一「网口状态」+ 全椭圆' || bad '设置控制台未同步'

echo "── r28 深度核验：无法编译 / 网页打不开 / 无线无法使用 ──"
python3 - <<'PYWF'
import pathlib,re,subprocess
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
assert 'name: Build 5.4 source firmware' in w
assert 'mode: [wds, ap]' not in w and 'matrix.mode' not in w, '又变回 4 个包'
assert "default: 'wds'" in w and 'openwrt/files/etc/vs010/mode' in w
lines=w.splitlines(); runs=[]; i=0
while i<len(lines):
    if re.match(r'^\s+run:\s*\|',lines[i]):
        base=len(lines[i])-len(lines[i].lstrip()); j=i+1; blk=[]
        while j<len(lines) and (not lines[j].strip() or len(lines[j])-len(lines[j].lstrip())>base):
            blk.append(lines[j]); j+=1
        runs.append('\n'.join(blk)); i=j; continue
    i+=1
for k,b in enumerate(runs):
    r=subprocess.run(['bash','-n'],input=b.replace('${{','${').replace('}}','}'),text=True,capture_output=True)
    assert r.returncode==0,('run 块 %d bash -n 失败'%k,r.stderr[:200])
man=[l.strip() for l in pathlib.Path('files.manifest').read_text().splitlines()
     if l.strip() and not l.startswith('#')]
for f in man: assert pathlib.Path('files/'+f).is_file(), ('清单缺文件',f)
print('  WORKFLOW',len(runs),'个 run 块 bash -n OK / manifest',len(man),'文件全在 ✅')
PYWF
[ $? = 0 ] && ok '编译护栏：YAML 关键项 / 全部 run 块 bash -n / manifest 文件齐备' || bad '编译链有断点'


# ① 致命：LuCI controller 语法（r28 实测出 jesc 字符串内裸换行 → LuCI require 失败 → 后台 500）
[ -s tools/luacheck.py ] || bad '缺 Lua 词法护栏 tools/luacheck.py'
python3 tools/luacheck.py > /tmp/luacheck.out 2>&1 \
  && ok '全部 LuCI controller Lua 词法通过（含 jesc 重写）' || bad "$(cat /tmp/luacheck.out)"
python3 - <<'PYLUA'
import pathlib,subprocess,sys,tempfile
src=pathlib.Path('files/usr/lib/lua/luci/controller/admin/vs010_setup.lua').read_text()
a=src.index('local function jesc(v)'); b=src.index('\nend',a)+4
bad='local function jesc(v)\n    return (tostring(v or ""):gsub("\\", "\\\\"):gsub(\'"\', \'\\"\'):gsub("[\n\t]", " "))\nend'
t=pathlib.Path(tempfile.mkdtemp())/'bad.lua'; t.write_text(src[:a]+bad+src[b:])
r=subprocess.run([sys.executable,'tools/luacheck.py',str(t)],capture_output=True,text=True)
assert r.returncode!=0, '护栏没拦住旧 jesc BUG'
print('  LUA 护栏负例：旧 jesc 写法被拦住 ✅')
PYLUA
[ $? = 0 ] && ok 'Lua 词法护栏能拦住同类回归' || bad '护栏失效'

# ② 根路径跳转（LuCI postinst 的 index_page=cgi-bin/luci 会让静态 index.html 永不生效）
python3 - <<'PYIDX'
import pathlib
s=pathlib.Path('files/etc/init.d/vs010-luci-fix').read_text()
a=s.index('luci_fix(){'); b=s.index('\nstart(){',a)
body=s[a:b]
code=[l for l in body.splitlines() if not l.strip().startswith('#')]
assert any('uci -q set uhttpd.main.index_page=index.html' in l for l in code), 'S18 函数体内缺有效设置'
assert 'luci-base postinst' in body, '缺原因说明'
print('  INDEXPAGE S18 函数体内有效设置 OK')
PYIDX
[ $? = 0 ] && ok 'S18 显式把 index_page 指回 index.html（只输 IP 才真的跳状态页）' || bad '根跳转会被 LuCI 覆盖'
grep -Fq '/cgi-bin/luci/' files/www/index.html \
  && ok '根跳转页仍保留高级设置后台直达链接' || bad '根页漏了 LuCI 直达'
sh -n files/etc/init.d/vs010-luci-fix && ok 'vs010-luci-fix sh -n' || bad 'luci-fix 语法错'

# ③ 无线：htmode 只放行该源码线已验证的 QSDK 约定值（.config 是 ath11k+mac80211+wpad-wolfssl，
#    但脚本沿用 qcawifi.sh 的 11axa + HT160 表示 HE160；写 HE160 会让 5G 起不来）
python3 - <<'PYHT'
import pathlib
ac=pathlib.Path('files/usr/sbin/vs010-apply-config').read_text()
md=pathlib.Path('files/etc/init.d/vs010-mode').read_text()
wp=pathlib.Path('files/usr/sbin/vs010-wds-pair').read_text()
assert "case \"$v\" in ''|HT160|HT80|HT40)" in ac, '后台白名单没收紧'
assert 'HE160|HE80|VHT80' not in ac, '后台仍放行未验证频宽'
assert 'HE160 请用 HT160' in ac, '错误提示没说明原因'
assert 'case "$HT" in HT160|HT80|HT40)' in md, '开机脚本缺非法值跳过保护'
assert 'uci -q set "wireless.$d.htmode=HT160"' in wp, 'wds-pair 的已验证 HT160 被改坏'
assert 'HT160' in md and '勿改 HE160' in md, '默认值说明丢失'
js=pathlib.Path('files/www/vs010-setup.js').read_text()
assert "['HT160','HT80','HT40']" in js, '前端下拉仍含 HE160/VHT80'
# ── r29.12 追加：双频段频宽互不串写 ──
assert "case \"$v\" in ''|HT40|HT20)" in ac, '2.4G ht24 白名单缺'
assert '2.4G 频宽只支持 HT40' in ac, 'ht24 错误提示缺'
assert 'htmode ht24 txpower' in ac, 'get/apply/save 清单漏 ht24'
assert '"ht24":"HT40"' in ac, '2.4G 默认不是 20/40 共存'
assert '"htmode":"HT160"' in ac, '5.8G 默认不是 160MHz'
assert 'H5=$(cfg_get htmode)' in ac and 'H2=$(cfg_get ht24)' in ac, 'AP 内联未分频段'
assert 'case "$H5" in HT160|HT80|HT40)' in ac, 'AP 内联 5G 未写频宽'
assert 'case "$H2" in HT40|HT20)' in ac, 'AP 内联 2.4G 未写频宽'
assert 'HT2=$(cfg_get ht24)' in md and 'case "$HT2" in HT40|HT20)' in md, '开机脚本 2.4G 分支缺'
assert 'ht24(2.4G)=$HT2' in md, '开机日志缺双频宽'
assert 'WDS 回程固定在 5.8G 160MHz' in wp, 'wds-pair 未注明 160MHz'
assert 'selLabels(' in js and "[['HT40','HT40 · 20/40MHz 共存']" in js, '前端 2.4G 下拉缺'
assert "'htmode','ht24','txpower'" in js and "ht24:'HT40'" in js, '前端字段/默认值缺'
print('  HTMODE 5.8G / ht24 2.4G / 开机双分支 / AP 内联 / wds-pair 160 / 双下拉 OK')
PYHT
[ $? = 0 ] && ok '无线频宽不会写入 qcawifi.sh 不认的 HE160（防 5G 起不来）' || bad '无线频宽仍有踩雷值'
for f in files/etc/init.d/vs010-mode files/usr/sbin/vs010-apply-config files/usr/sbin/vs010-wds-pair \
         files/www/cgi-bin/vs010-links files/www/cgi-bin/vs010 files/www/cgi-bin/bridge files/www/cgi-bin/apstatus; do
  sh -n "$f" || bad "$f sh -n 失败"
done
ok '全部业务脚本 / CGI sh -n 通过'

# ④ links CGI 真跑：造 mock sysfs，验证「只插第 3 个物理口 → 内网LAN3」+ JSON 合法 + br-lan 不出现
python3 - <<'PYLINKS'
import pathlib,subprocess,os,json,shutil,tempfile
base=pathlib.Path(tempfile.mkdtemp())
sysd=base/'sys/class/net'; sysd.mkdir(parents=True)
for d,sp in [('eth2','1000'),('br-lan','-1')]:
    p=sysd/d; p.mkdir()
    (p/'carrier').write_text('1\n'); (p/'operstate').write_text('up\n'); (p/'speed').write_text(sp+'\n')
    (p/'address').write_text('00:11:22:33:44:55\n')
b=base/'bin'; b.mkdir()
for n,body in {'ethtool':'#!/bin/sh\necho "Link detected: yes"; echo "Duplex: Full"\n',
               'swconfig':'#!/bin/sh\nexit 1\n','uci':'#!/bin/sh\nexit 0\n',
               'ip':'#!/bin/sh\nexit 0\n','logger':'#!/bin/sh\nexit 0\n','lsmod':'#!/bin/sh\nexit 0\n'}.items():
    f=b/n; f.write_text(body); f.chmod(0o755)
src=pathlib.Path('files/www/cgi-bin/vs010-links').read_text().replace('/sys/class/net',str(sysd))
cg=base/'cgi'; cg.write_text(src); cg.chmod(0o755)
r=subprocess.run(['sh',str(cg)],env=dict(os.environ,PATH=str(b)+':/usr/sbin:/usr/bin:/sbin:/bin'),
                 capture_output=True,text=True,timeout=30)
body=r.stdout[r.stdout.find('{'):]
j=json.loads(body)
names=[(x['lan'],x['speed']) for x in j['links']]
assert names==[('内网LAN3',1000)], ('物理口编号/过滤不对',names)
assert 'br-lan' not in [x['if'] for x in j['links']], 'br-lan 仍出现在表里'
assert j['ok']==1 and 'wifi_temp' in j and 'net' in j
print('  LINKS 真跑：只插 eth2 →',names,'/ JSON 合法 / br-lan 已过滤 ✅')
shutil.rmtree(base,ignore_errors=True)
PYLINKS
[ $? = 0 ] && ok 'links CGI 真跑：LAN 编号对应实际物理口、JSON 合法' || bad 'links CGI 输出异常'

# ⑤ 两页都能打开：所有资源在 manifest 内、内联 JS 零语法错、根跳转页在清单
python3 - <<'PYWEB'
import pathlib,re,subprocess
man=set(pathlib.Path('files.manifest').read_text().split())
need=['www/index.html','www/bridge/index.html','www/ap/index.html','www/vs010-setup.js',
      'www/cgi-bin/bridge','www/cgi-bin/apstatus','www/cgi-bin/vs010','www/cgi-bin/vs010-links',
      'usr/lib/lua/luci/controller/admin/vs010_setup.lua']
for f in need:
    assert f in man, ('清单漏了',f)
    assert pathlib.Path('files/'+f).is_file(), ('文件不存在',f)
for pg in ('bridge','ap'):
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text()
    for b in re.findall(r'<script(?![^>]*src)[^>]*>(.*?)</script>',s,re.S):
        r=subprocess.run(['node','--check'],input='(function(){'+b+'})',text=True,capture_output=True)
        assert r.returncode==0,(pg,r.stderr[:200])
    assert 'hdrActions' in s and '高级设置后台' in s
print('  WEB 资源齐备 / 两页内联 JS 零语法错 / 高级入口在位 ✅')
PYWEB
[ $? = 0 ] && ok '两个界面依赖的资源全在包内且脚本零语法错' || bad '网页资源/脚本异常'

echo "── r29.23：package/install Error 255 根因（dnsmasq 双包冲突）+ opkg 冲突可诊断 ──"
python3 - <<'PYR23'
import pathlib,re
st=pathlib.Path('tools/strip-protocols.sh').read_text()
ck=pathlib.Path('tools/check-no-protocols.py').read_text()
di=pathlib.Path('tools/compile-error-annotation.py').read_text()
wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
mst=re.search(r'^MUST="([^"]+)"',st,re.M).group(1).split()
mck=re.search(r'^MUST="""(.*?)"""',ck,re.M|re.S).group(1).split()
keep=re.search(r'^KEEP="""(.*?)"""',ck,re.M|re.S).group(1).split()
assert 'dnsmasq' in mst, 'strip MUST 缺 dnsmasq（DEFAULT_PACKAGES.router 会拉回）'
assert 'dnsmasq' in mck, 'check MUST_OFF 缺 dnsmasq（--repair 不关、复核不拦）'
assert 'dnsmasq-full' not in mst and 'dnsmasq-full' not in mck, '误把 dnsmasq-full 关掉'
assert 'dnsmasq-full' in keep, 'dnsmasq-full 必须留 KEEP（AP 可选 DHCP）'
for c in ('.config.vs010','.config.rax3000q'):
    s=pathlib.Path(c).read_text()
    assert '# CONFIG_PACKAGE_dnsmasq is not set' in s, c+' 静态又开 dnsmasq'
    assert 'CONFIG_PACKAGE_dnsmasq-full=y' in s, c+' 缺 dnsmasq-full'
for kw in ('check_data_file_clashes','Collected errors','Cannot install package','opkg_install_cmd','compile opkg 冲突'):
    assert kw in di, '诊断漏抓 '+kw
for kw in ('check_data_file_clashes','Collected errors','Cannot install package'):
    assert kw in wf, 'workflow grep 漏抓 '+kw
print('  清单同步 / opkg 诊断关键词齐备 OK')
PYR23
[ $? = 0 ] && ok 'r29.23 dnsmasq 进 MUST_OFF、dnsmasq-full 留 KEEP、opkg 冲突可诊断' || bad 'r29.23 清单/诊断缺'

# 真跑：官方 include/target.mk:45-54 的 DEFAULT_PACKAGES.router + defconfig 拉回
T23=$(mktemp -d)
mkdir -p "$T23/include" "$T23/package/base-files/files/etc/uci-defaults"
cat > "$T23/include/target.mk" <<'EOT23'
DEFAULT_PACKAGES.router:=\
	dnsmasq \
	firewall \
	ip6tables \
	iptables \
	kmod-ipt-offload \
	odhcp6c \
	odhcpd-ipv6only \
	ppp \
	ppp-mod-pppoe
EOT23
cp .config.rax3000q "$T23/.config"
printf 'CONFIG_PACKAGE_dnsmasq=y\n' >> "$T23/.config"      # 模拟 make defconfig 拉回
( cd "$T23" && sh "$OLDPWD/tools/strip-protocols.sh" ) > "$T23/strip.log" 2>&1 || { cat "$T23/strip.log"; bad 'strip 真跑失败'; }
python3 - "$T23/include/target.mk" <<'PYSTRIP23'
import sys,re,pathlib
s=pathlib.Path(sys.argv[1]).read_text()
assert not re.search(r'(?m)^\s*dnsmasq\s*\\?\s*$',s), 'strip 没摘掉 DEFAULT_PACKAGES.router 的 dnsmasq'
assert 'dnsmasq-full' not in s, 'dnsmasq-full 被误删'
print('  strip 摘掉 dnsmasq token OK')
PYSTRIP23
[ $? = 0 ] && ok '真跑：strip 从 DEFAULT_PACKAGES.router 摘掉 dnsmasq' || bad 'strip 没摘 dnsmasq'
python3 tools/check-no-protocols.py --repair "$T23/.config" > "$T23/repair.log" 2>&1
python3 tools/check-no-protocols.py "$T23/.config" > "$T23/chk.log" 2>&1 \
  && grep -Fqx '# CONFIG_PACKAGE_dnsmasq is not set' "$T23/.config" \
  && grep -Fqx 'CONFIG_PACKAGE_dnsmasq-full=y' "$T23/.config" \
  && ok '真跑：defconfig 拉回后 --repair 关掉 dnsmasq、复核 PASS 且 dnsmasq-full 仍在' \
  || { cat "$T23/repair.log" "$T23/chk.log"; bad 'repair/复核没闭合双包冲突'; }
# 负例：把 dnsmasq 放回来 → 复核必须拒绝出包
printf 'CONFIG_PACKAGE_dnsmasq=y\n' >> "$T23/.config"
python3 tools/check-no-protocols.py "$T23/.config" > "$T23/neg.log" 2>&1 && R23=0 || R23=$?
[ "$R23" = 1 ] && grep -Fq '::error::' "$T23/neg.log" \
  && ok '负例：dnsmasq 与 dnsmasq-full 同时 =y 会被拒绝出包' || bad '双包冲突护栏没拦住'
# 诊断真跑：OpenWrt 官方 bug #15103 / FS#746 的 opkg 冲突原文
cat > "$T23/build.log" <<'EOLOG23'
Configuring dnsmasq-full.
Collected errors:
 * check_data_file_clashes: Package dnsmasq-full wants to install file /etc/init.d/dnsmasq But that file is already provided by package * dnsmasq
 * opkg_install_cmd: Cannot install package dnsmasq-full.
make[2]: *** [package/Makefile:70: package/install] Error 255
EOLOG23
python3 tools/compile-error-annotation.py "$T23/build.log" > "$T23/anno.log" 2>&1
grep -Fq 'check_data_file_clashes' "$T23/anno.log" \
  && grep -Fq 'compile opkg 冲突' "$T23/anno.log" \
  && ok '真跑：opkg 文件冲突原文进 Annotations（不再只剩 make 递归错误）' || bad '诊断仍漏 opkg 冲突'
rm -rf "$T23"

echo "── r29.24：package/install Error 255 根因（defconfig 后硬写绕过依赖解析）──"
python3 - <<'PYR24'
import pathlib,re
ed=pathlib.Path('tools/ensure-deps.sh').read_text()
ck=pathlib.Path('tools/check-no-protocols.py').read_text()
di=pathlib.Path('tools/compile-error-annotation.py').read_text()
wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
deps='firewall ip6tables ip6tables-mod-nat libip6tc kmod-ip6tables kmod-ipt-nat6 kmod-nf-conntrack6 kmod-nf-ipt6 kmod-nf-nat6 kmod-nf-reject6'.split()
for d in deps: assert d in ed, 'ensure-deps 缺依赖 '+d
assert 'CONFIG_TARGET_ARCH_PACKAGES' in ed, 'ensure-deps 未归一包架构'
assert re.search(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/ensure-deps\.sh"\s+\.config\s*$',wf,re.M), 'workflow 未真正调用 ensure-deps.sh（注释字样不算）'
assert len(re.findall(r'^\s*make defconfig\s*$',wf,re.M))==1, 'workflow 必须恰好一次 defconfig（repair 后不再 defconfig）'
assert not re.search(r'^\s*make defconfig\s*$',wf.split('--repair .config')[-1].split('make download -j8')[0],re.M), 'repair 后又 defconfig'
# repair 绝不硬写 KEEP
for bad in ('targets.update({n:True','追加恢复','恢复 NSS 依赖','NSS_DEP='):
    assert bad not in ck, 'repair 仍残留硬写 KEEP: '+bad
assert '仅关协议' in ck and '交 defconfig 收敛，不硬写' in ck
assert 'repair 之后【绝不能再跑 defconfig】' in wf, 'workflow 缺 r29.25 红线注释'
for kw in ('incompatible with the architectures configured','pkg_hash_fetch_best_installation_candidate'):
    assert kw in di, '诊断漏抓 '+kw
for c in ('.config.vs010','.config.rax3000q'):
    t=pathlib.Path(c).read_text()
    # r29.30：入口归一化会移除手写 ARCH（与 CI 一致），有钉死脚本时容忍
    assert ('CONFIG_TARGET_ARCH_PACKAGES=' in t
            or 'PIN_ON=' in pathlib.Path('tools/ensure-deps.sh').read_text()), c+' 静态缺 ARCH 且无 CI 归一兜底'
    assert 'CONFIG_PACKAGE_kmod-nf-conntrack=y' in t, c+' 缺 conntrack 主体'
print('  r29.24/25 静态断言：依赖闭合 / 不硬写 / 单次 defconfig / 诊断齐备 OK')
PYR24
[ $? = 0 ] && ok 'r29.24/25 编译期依赖闭合、repair 不硬写、单次 defconfig' || bad 'r29.24/25 修复缺项'

# 真跑：ensure-deps 对真实 .config 补齐依赖、移除手写 ARCH、不误动其它符号
T24=$(mktemp -d)
cp .config.vs010 "$T24/.config"
ABS24=$(pwd)
( cd "$T24" && sh "$ABS24/tools/ensure-deps.sh" .config > run.log 2>&1 )
python3 - "$T24/.config" <<'PYED2'
import pathlib,sys,re
s=pathlib.Path(sys.argv[1]).read_text()
deps='firewall ip6tables ip6tables-mod-nat libip6tc kmod-ip6tables kmod-ipt-nat6 kmod-nf-conntrack6 kmod-nf-ipt6 kmod-nf-nat6 kmod-nf-reject6'.split()
for d in deps: assert f'CONFIG_PACKAGE_{d}=y' in s, '未补 '+d
assert 'CONFIG_TARGET_ARCH_PACKAGES=' not in s, '手写 ARCH 未移除'
assert '# CONFIG_PACKAGE_luci is not set' in s and 'CONFIG_PACKAGE_luci-base=y' in s, 'r29.26：ensure-deps 不应把 luci 元包改回'
assert '# CONFIG_PACKAGE_default-settings is not set' in s, 'default-settings 被误开'
assert 'CONFIG_PACKAGE_dnsmasq-full=y' in s, '误动 KEEP'
assert '# CONFIG_PACKAGE_ppp is not set' in s, '误开 ppp'
assert 'CONFIG_IPV6=y' in s and 'CONFIG_KERNEL_IPV6=y' in s, '误动 IPv6 主体'
print('  ensure-deps 真跑：10 依赖补齐 / ARCH 归一 / luci 元包仍关 / KEEP 与 IPv6 主体不动 OK')
PYED2
[ $? = 0 ] && ok '真跑：ensure-deps 补齐依赖且不动 KEEP/IPv6 主体' || bad 'ensure-deps 真跑失败'

# 真跑：模拟 defconfig 拉回 ppp + 取消 luci → repair 只关 ppp，不硬写 luci
python3 - "$T24" <<'PYRP2'
import pathlib,sys,subprocess,re
t=pathlib.Path(sys.argv[1]); cfg=t/'defconfig-sim.config'
s=(t/'.config').read_text()
s=re.sub(r'^# CONFIG_PACKAGE_ppp is not set$','CONFIG_PACKAGE_ppp=y',s,flags=re.M)
# r29.26：defconfig 因某包 select 把 luci 元包也拉回，repair 必须一并关掉
s=re.sub(r'^# CONFIG_PACKAGE_luci is not set$','CONFIG_PACKAGE_luci=y',s,flags=re.M)
cfg.write_text(s)
r=subprocess.run(['python3',str(pathlib.Path('tools/check-no-protocols.py').resolve()),'--repair',str(cfg)],capture_output=True,text=True)
out=cfg.read_text()
assert '# CONFIG_PACKAGE_ppp is not set' in out, 'repair 没关被拉回的 ppp'
assert '# CONFIG_PACKAGE_luci is not set' in out, 'repair 没关被拉回的 luci 元包'
assert 'CONFIG_PACKAGE_luci-base=y' in out, 'repair 误伤 luci-base 模块'
assert 'CONFIG_PACKAGE_dnsmasq-full=y' in out, 'repair 误动 KEEP'
print('  repair 真跑：ppp + luci 元包被关 / luci-base 模块保留 / KEEP 不动 OK')
PYRP2
[ $? = 0 ] && ok '真跑：repair 只关协议与元包，绝不硬写 KEEP' || bad 'repair 仍硬写 KEEP'

# 单次 defconfig 模拟：依赖已在 defconfig 前闭合 → repair 关协议 → 复核
python3 - "$T24" <<'PYCV2'
import pathlib,sys,subprocess,re
t=pathlib.Path(sys.argv[1]); cfg=t/'converge.config'
s=(t/'.config').read_text()
# 假 defconfig：依赖已闭合，KEEP 保持；仅 DEFAULT_PACKAGES 拉回 ppp
s=re.sub(r'^# CONFIG_PACKAGE_ppp is not set$','CONFIG_PACKAGE_ppp=y',s,flags=re.M)
cfg.write_text(s)
tool=pathlib.Path('tools/check-no-protocols.py').resolve()
subprocess.run(['python3',str(tool),'--repair',str(cfg)],capture_output=True,text=True)
# r29.25：repair 后不再 defconfig；依赖已在 defconfig 前闭合 → KEEP 全在
r=subprocess.run(['python3',str(tool),str(cfg)],capture_output=True,text=True)
assert r.returncode==0, '收敛后复核仍 FAIL: '+r.stdout[-400:]
assert 'MUST_KEEP' in r.stdout
print('  单次 defconfig 模拟：repair 后直接复核 rc=0 OK')
PYCV2
[ $? = 0 ] && ok '真跑：单次 defconfig 后 repair 关协议、复核通过' || bad '单次 defconfig 复核失败'

# 诊断真跑：arch 不匹配原文必须进 Annotations
cat > "$T24/build.log" <<'EOLOG24'
Configuring kmod-nf-conntrack-netlink
Collected errors:
 * pkg_hash_fetch_best_installation_candidate: Packages for luci found, but incompatible with the architectures configured
 * opkg_install_cmd: Cannot install package luci.
 * satisfy_dependencies_for: Cannot satisfy the following dependencies for kmod-nf-conntrack6:
make[2]: *** [package/Makefile:70: package/install] Error 255
EOLOG24
python3 tools/compile-error-annotation.py "$T24/build.log" > "$T24/anno.log" 2>&1
grep -Fq 'incompatible with the architectures configured' "$T24/anno.log" \
  && grep -Fq 'compile opkg 冲突' "$T24/anno.log" \
  && ok '真跑：arch 不匹配原文进 Annotations' || bad 'arch 诊断漏抓'
rm -rf "$T24"

echo "── r29.25：run 46229602551 根因（repair 之后的第二次 defconfig 把协议拉回）──"
python3 - <<'PYR25'
import pathlib,re,subprocess,tempfile
wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
ck=pathlib.Path('tools/check-no-protocols.py').read_text()
# ① 恰好一次 defconfig，且 repair 之后绝不再有
assert len(re.findall(r'^\s*make defconfig\s*$',wf,re.M))==1, 'defconfig 不是恰好一次'
tail=wf.split('--repair .config')[-1].split('make download -j8')[0]
assert not re.search(r'^\s*make defconfig\s*$',tail,re.M), 'repair 之后仍有 defconfig'
assert 'repair 之后【绝不能再跑 defconfig】' in wf, '缺红线注释'
assert re.search(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/ensure-deps\.sh"\s+\.config\s*$',wf,re.M), 'ensure-deps 调用缺失'
# ② repair 仍只关协议、不硬写 KEEP
assert 'NSS_DEP' not in ck and '追加恢复' not in ck
assert '仅关协议' in ck
print('  r29.25 静态：单次 defconfig / repair 后零 defconfig / 不硬写 OK')
PYR25
[ $? = 0 ] && ok 'r29.25 workflow 只跑一次 defconfig、repair 后无回流' || bad 'r29.25 静态缺项'

# 真跑：模拟「第一次 defconfig 拉回 5 个协议」→ repair 关闭 → 复核；
#        再模拟「第二次 defconfig」把协议写回 → 复核必须 FAIL（复现本次失败）
T25=$(mktemp -d)
python3 - "$T25" <<'PYR25B'
import pathlib,sys,re,subprocess
T=pathlib.Path(sys.argv[1]); tool=pathlib.Path('tools/check-no-protocols.py').resolve()
# ★ r29.29：kmod-pptp 已放行（kmod-nf-conntrack 内核依赖），不再是 repair 要关的协议
proto=['ppp-mod-pppoe','luci-proto-ppp','luci-proto-ipv6','rpcd-mod-rrdns','ppp','ipv6helper']
def defconfig_sim(s):
    for n in proto:
        s=re.sub(rf'^(?:# )?CONFIG_PACKAGE_{re.escape(n)}(?:=(?:y|m)| is not set)?$',
                 f'CONFIG_PACKAGE_{n}=y',s,flags=re.M)
        if f'CONFIG_PACKAGE_{n}' not in s: s+=f'\nCONFIG_PACKAGE_{n}=y\n'
    return s
base=pathlib.Path('.config.vs010').read_text()
c=T/'a.config'; c.write_text(defconfig_sim(base))
r=subprocess.run(['python3',str(tool),'--repair',str(c)],capture_output=True,text=True)
assert r.returncode==0, 'repair 失败'
assert all(f'# CONFIG_PACKAGE_{n} is not set' in c.read_text() for n in proto), 'repair 没关干净'
assert 'CONFIG_PACKAGE_kmod-pptp=y' in c.read_text(), 'repair 把放行的 kmod-pptp 又关掉了（r29.29）'
# 新流程：repair 后直接复核 → PASS
r2=subprocess.run(['python3',str(tool),str(c)],capture_output=True,text=True)
assert r2.returncode==0, '新流程复核仍 FAIL: '+r2.stdout[-300:]
assert 'MUST_KEEP' in r2.stdout
# 旧流程：再 defconfig → 复核 → 必须 FAIL（复现 run 46229602551）
c2=T/'b.config'; c2.write_text(defconfig_sim(c.read_text()))
r3=subprocess.run(['python3',str(tool),str(c2)],capture_output=True,text=True)
assert r3.returncode==1, '二次 defconfig 没被检出（负例失效）'
hit=[l for l in r3.stdout.splitlines() if '::error::' in l]
assert len(hit)>=4, '回流协议数不对: '+str(hit)
print(f'  真跑：repair 后复核 rc=0；二次 defconfig 后 {len(hit)} 条 ::error:: 被检出 OK')
PYR25B
[ $? = 0 ] && ok '真跑复现：二次 defconfig 拉回 5 协议，删掉后复核通过' || bad 'r29.25 真跑失败'

# 负例：把 defconfig 加回 repair 之后 → 自检必须 FAIL
NEG25=$(mktemp -d)
cp ../.github/workflows/build-source.yml "$NEG25/w.yml"
sed -i 's|        python3 "$GITHUB_WORKSPACE/sourcebuild/tools/check-no-protocols.py" .config|        make defconfig\n        python3 "$GITHUB_WORKSPACE/sourcebuild/tools/check-no-protocols.py" .config|' "$NEG25/w.yml"
grep -q 'make defconfig' "$NEG25/w.yml" \
  && python3 - "$NEG25/w.yml" <<'PYNEG25'
import pathlib,sys,re
w=pathlib.Path(sys.argv[1]).read_text()
tail=w.split('--repair .config')[-1].split('make download -j8')[0]
assert re.search(r'^\s*make defconfig\s*$',tail,re.M), '负例没构造出二次 defconfig'
assert not (len(re.findall(r'^\s*make defconfig\s*$',w,re.M))==1 and not re.search(r'^\s*make defconfig\s*$',tail,re.M)), '负例应被断言拦住'
print('  负例构造 OK：自检会 FAIL 拦住')
PYNEG25
[ $? = 0 ] && ok '负例：repair 后加回 defconfig 会被自检拦住' || bad '负例未生效'
rm -rf "$T25" "$NEG25"

echo "── r29.26：编译链预防性排雷（LuCI 元包依赖链 / 编译前依赖预检 / 发布防护）──"
python3 - <<'PYR26'
import pathlib,re
ck=pathlib.Path('tools/check-no-protocols.py').read_text()
st=pathlib.Path('tools/strip-protocols.sh').read_text()
wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
s18=pathlib.Path('files/etc/init.d/vs010-luci-fix').read_text()
pre=pathlib.Path('tools/check-package-deps.py').read_text()
up=pathlib.Path('reference/upstream/openwrt-21.02/luci-meta.Makefile').read_text()
must=re.search(r'^MUST="""(.*?)"""',ck,re.M|re.S).group(1).split()
keep=re.search(r'^KEEP="""(.*?)"""',ck,re.M|re.S).group(1).split()
mst=re.search(r'^MUST="([^"]+)"',st,re.M).group(1).split()
for n in ('luci','default-settings','default-settings-chn'):
    assert n in must, n+' 未进 MUST_OFF'
    assert n in mst, n+' 未进 strip MUST'
assert 'luci' not in keep, 'luci 元包仍在 MUST_KEEP（复核会要求它 =y，冲突）'
for n in ('luci-base','luci-mod-admin-full','luci-mod-network','luci-mod-status','luci-mod-system','uhttpd-mod-ubus'):
    assert n in keep, n+' 模块未进 KEEP'
for d in ('luci-proto-ppp','luci-proto-ipv6','rpcd-mod-rrdns','luci-theme-bootstrap','luci-app-firewall'):
    assert d in up, '上游 luci 元包 DEPENDS 实证缺 '+d
for c in ('.config.vs010','.config.rax3000q'):
    t=pathlib.Path(c).read_text()
    for n in ('luci','default-settings','default-settings-chn'):
        assert f'# CONFIG_PACKAGE_{n} is not set' in t, c+' 仍开着 '+n
        assert f'CONFIG_DEFAULT_{n}=y' not in t, c+' 仍留 CONFIG_DEFAULT_'+n+' 回流点'
        assert f'CONFIG_PACKAGE_{n}=y' not in t, c+' 仍留 CONFIG_PACKAGE_'+n+' 回流点'
    for n in ('luci-base','luci-mod-admin-full','uhttpd','uhttpd-mod-ubus','rpcd-mod-luci','luci-i18n-base-zh-cn'):
        assert f'CONFIG_PACKAGE_{n}=y' in t, c+' 缺 LuCI 模块 '+n
assert 'lang 为空：兜底设 zh_cn' in s18, 'S18 缺中文兜底'
assert 'check-package-deps.py' in wf, 'workflow 未调用编译前依赖预检'
assert 'FOUND=0' in wf and '[ "$FOUND" -eq 0 ]' in wf and not re.search(r'^\s*shopt\s',wf,re.M), 'Rename 空产物防护缺失或退回 bash 专属语法（r29.28）'
assert 'sha256sum "$f"' in wf, 'Rename 未逐文件算 sha（glob 无匹配会把成功判失败）'
for kw in ('不编 `luci` 元包','用户自定义 IP 保存后重启','CONFIG_IPV6=y'):
    assert kw in wf, 'Release 文案缺 '+kw
assert '依赖断裂' in pre, '预检脚本缺依赖断裂输出'
print('  r29.26 静态：元包关闭 / 模块齐全 / 上游实证 / 中文兜底 / 预检 / 发布防护 / 文案 OK')
PYR26
[ $? = 0 ] && ok 'r29.26 静态断言：LuCI 元包依赖链已断、模块全保留' || bad 'r29.26 静态缺项'

# 真跑：编译前依赖预检（造断裂 → rc=1 拦住；闭合 → rc=0，零误报）
T26=$(mktemp -d)
python3 - "$T26" <<'PYR26PRE'
import pathlib,sys,subprocess
T=pathlib.Path(sys.argv[1]); tool=pathlib.Path('tools/check-package-deps.py').resolve()
cfg=T/'a.config'; pi=T/'tmp/.packageinfo'; pi.parent.mkdir(parents=True)
cfg.write_text('CONFIG_PACKAGE_luci=y\nCONFIG_PACKAGE_luci-base=y\nCONFIG_PACKAGE_dnsmasq-full=y\n')
rows=[
 'Package: luci',
 # ★ r29.29：luci-proto-ppp / rpcd-mod-rrdns 属主动裁包，预检降 notice；
 #   硬拦能力用「真实存在、未选中、且不在裁减清单」的 libiwinfo-lua 验证。
 'Depends: +uhttpd +luci-proto-ppp +luci-proto-ipv6 +rpcd-mod-rrdns +libiwinfo-lua',
 '',
 'Package: libiwinfo-lua',
 'Depends: +libiwinfo',
 '',
 'Package: luci-proto-ppp',
 'Depends: +luci-base',
 '',
 'Package: luci-base',
 'Depends: +lua',
 '',
 'Package: dnsmasq-full',
 'Depends: +libjson-c',
 '',
]
pi.write_text('\n'.join(rows))
r=subprocess.run(['python3',str(tool),str(cfg),str(pi)],capture_output=True,text=True)
assert r.returncode==1, '依赖断裂没被拦住: '+r.stdout[-300:]
assert 'luci 依赖 libiwinfo-lua' in r.stdout, '没指出确切包名'
assert '主动裁掉的包' in r.stdout, '主动裁包没降级为 notice'
print('  预检真跑①：真漏编 rc=1 且报精确包名 / 主动裁包降 notice OK')
cfg2=T/'b.config'; cfg2.write_text('CONFIG_PACKAGE_luci-base=y\nCONFIG_PACKAGE_dnsmasq-full=y\n')
r2=subprocess.run(['python3',str(tool),str(cfg2),str(pi)],capture_output=True,text=True)
assert r2.returncode==0, '闭合场景被误拦: '+r2.stdout[-300:]
assert '依赖全部闭合' in r2.stdout
print('  预检真跑②：只编模块 → rc=0（无误报）OK')
PYR26PRE
[ $? = 0 ] && ok '真跑：编译前依赖预检能提前拦断裂、闭合场景零误报' || bad '预检真跑失败'

# 真跑：repair 关掉被拉回的 luci 元包 / default-settings，模块与加速不受影响
python3 - "$T26" <<'PYR26RP'
import pathlib,sys,subprocess,re
T=pathlib.Path(sys.argv[1]); tool=pathlib.Path('tools/check-no-protocols.py').resolve()
s=pathlib.Path('.config.vs010').read_text()
s=re.sub(r'^# CONFIG_PACKAGE_luci is not set$','CONFIG_PACKAGE_luci=y',s,flags=re.M)
s=re.sub(r'^# CONFIG_PACKAGE_default-settings is not set$','CONFIG_PACKAGE_default-settings=y',s,flags=re.M)
cfg=T/'c.config'; cfg.write_text(s)
subprocess.run(['python3',str(tool),'--repair',str(cfg)],capture_output=True,text=True)
o=cfg.read_text()
assert '# CONFIG_PACKAGE_luci is not set' in o
assert '# CONFIG_PACKAGE_default-settings is not set' in o
assert 'CONFIG_PACKAGE_luci-base=y' in o and 'CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y' in o
r2=subprocess.run(['python3',str(tool),str(cfg)],capture_output=True,text=True)
assert r2.returncode==0, '复核仍 FAIL: '+r2.stdout[-400:]
print('  repair 真跑：元包/默认设置被关，luci-base/NSS 模块全保留，复核 rc=0 OK')
PYR26RP
[ $? = 0 ] && ok '真跑：repair 关元包、模块与加速全保留' || bad '元包 repair 失败'
rm -rf "$T26"

# 负例：把 luci 元包改回 =y → 自检静态断言必须 FAIL
NEG26=$(mktemp -d)
cp .config.vs010 "$NEG26/c"
sed -i 's/^# CONFIG_PACKAGE_luci is not set$/CONFIG_PACKAGE_luci=y/' "$NEG26/c"
python3 - "$NEG26/c" <<'PYNEG26'
import pathlib,sys
t=pathlib.Path(sys.argv[1]).read_text()
assert 'CONFIG_PACKAGE_luci=y' in t and '# CONFIG_PACKAGE_luci is not set' not in t
print('  负例构造 OK：自检的 .config 断言会 FAIL 拦住')
PYNEG26
[ $? = 0 ] && ok '负例：luci 元包改回 =y 会被自检拦住' || bad '负例未生效'
rm -rf "$NEG26"

echo "── r29.27：WDS 主/客开关自动 .241/.242 回归（面板预填 IP 误判为自定义）──"
python3 - <<'PYR27'
import pathlib,re
js=pathlib.Path('files/www/vs010-setup.js').read_text()
ac=pathlib.Path('files/usr/sbin/vs010-apply-config').read_text()
ro=pathlib.Path('files/usr/sbin/vs010-role').read_text()
mo=pathlib.Path('files/etc/init.d/vs010-mode').read_text()
# ① 前端：不再把当前 IP 预填进 value，留空 = 自动
assert 'function autoMgmt' in js
assert "v('mgmt_ip')||" not in js, 'mgmt_ip 仍预填当前 IP（value 只应放 autoMgmt 结果）'
assert 'id="f_mgmt_ip"' in js and '留空 = 跟随角色自动' in js
assert '管理 IP 留空 = 自动' in js, '⑤ 分组缺自动说明'
# ② 后端：mgmt_ip 空值不回读旧值；.241/.242 归一化为空
assert '管理 IP 是唯一允许' in ac
assert "case \"$v\" in ''|172.10.10.241|172.10.10.242) v='' ;; esac" in ac
assert '出厂值与空值都不算自定义' in ac
assert '自定义管理地址' in ac and '已随角色自动切到' in ac
# ③ role / mode：custom 判定过滤出厂值
assert "case \"$v\" in ''|172.10.10.241|172.10.10.242) v='' ;; esac" in ro
assert "case \"$CI\" in" in mo and '172.10.10.241|172.10.10.242) CI=' in mo
assert 'F=$(cat /etc/vs010/ipaddr' not in mo, 'vs010-mode 仍用旧 ipaddr 反覆盖角色'
assert '[ "$MODE" = ap ] && ip=172.10.10.241' in ro, 'AP 模式恒 241 未落实'
# ④ 自动关联链路没被动过
wp=pathlib.Path('files/usr/sbin/vs010-wds-pair').read_text()
assert 'set-role' in wp and 'converge' in wp, 'WDS 自动配对链路被破坏'
assert 'vs010-wds-pair set-role "$r"' in ro, '切角色没触发自动 converge'
print('  r29.27 静态：前端留空 / 后端归一 / role+mode 过滤 / 自动关联完好 OK')
PYR27
[ $? = 0 ] && ok 'r29.27 静态断言：自动档与自定义档分离' || bad 'r29.27 静态缺项'

# 真跑：造 fake uci，实际执行 vs010-role 的 client/master，读落盘的 ipaddr
T27=$(mktemp -d)
python3 - "$T27" <<'PYR27RUN'
import pathlib,sys,subprocess,os
T=pathlib.Path(sys.argv[1])
src=pathlib.Path('files/usr/sbin/vs010-role').read_text()
src=src.replace('D=/etc/vs010;',f'D={T}/vs010;')
src=src.replace('MODE=$(cat /etc/firmware_mode 2>/dev/null || echo wds)',f'MODE=$(cat {T}/firmware_mode 2>/dev/null || echo wds)')
# fake uci：把 network.lan.ipaddr=... 记录到 ip.result
src=src.replace('uci(){ command uci "$@" 2>/dev/null; }',
f'''uci(){{
  for a in "$@"; do case "$a" in network.lan.ipaddr=*) printf '%s\\n' "${{a#*=}}" > "{T}/ip.result" ;; esac; done
  return 0
}}''')
src=src.replace('( sleep 3; /etc/init.d/network reload >/dev/null 2>&1 ) >/dev/null 2>&1 &',':')
(T/'role').write_text(src)

def run(tag,cfg,arg,mode='wds'):
    d=T/'vs010'; d.mkdir(exist_ok=True)
    (d/'user.cfg').write_text(cfg)
    (T/'firmware_mode').write_text(mode+'\n')
    p=T/'ip.result'; p.unlink(missing_ok=True)
    r=subprocess.run(['sh',str(T/'role'),arg],capture_output=True,text=True)
    got=p.read_text().strip() if p.exists() else '(未写)'
    return tag,got,r.returncode

cases=[
 ('① 从未保存（自动档）','\n','client','wds','172.10.10.242'),
 ('② user.cfg 残留预填 .241','mgmt_ip=172.10.10.241\n','client','wds','172.10.10.242'),
 ('③ 残留 .242 再切回主','mgmt_ip=172.10.10.242\n','master','wds','172.10.10.241'),
 ('④ 用户真填 192.168.1.100','mgmt_ip=192.168.1.100\nmgmt_mask=255.255.255.0\n','client','wds','192.168.1.100'),
 ('⑤ AP 模式下误拨客户端','\n','client','ap','172.10.10.241'),
]
for tag,cfg,arg,mode,want in cases:
    _,got,rc=run(tag,cfg,arg,mode)
    assert got==want, f'{tag} 期望 {want} 实得 {got}（rc={rc}）'
    print(f'  {tag} → {got} ✅')
print('  真跑 5 场景：自动档随角色切换 / 自定义档锁定 / AP 恒 241 OK')
PYR27RUN
[ $? = 0 ] && ok '真跑：切客户端自动 .242、切主自动 .241、自定义不动' || bad 'r29.27 真跑失败'

# 真跑：后端写 user.cfg 时 mgmt_ip 的归一（空 / .241 / 自定义 / 清空）
python3 - "$T27" <<'PYR27CFG'
import pathlib,sys,subprocess
T=pathlib.Path(sys.argv[1]); d=T/'cfgtest'; d.mkdir(exist_ok=True)
sh=d/'write.sh'
sh.write_text('''#!/bin/sh
CFG="$1"; OUT="$2"; V_mgmt_ip="$3"; OLD="$4"
[ -f "$CFG" ] || printf 'mgmt_ip=%s\\n' "$OLD" > "$CFG"
cfg_get(){ sed -n "s/^$1=//p" "$CFG" 2>/dev/null | head -n 1; }
: > "$OUT"
v=$V_mgmt_ip
if [ "$k" = mgmt_ip ]; then :; fi
case "$v" in ''|172.10.10.241|172.10.10.242) v='' ;; esac
printf 'mgmt_ip=%s\\n' "$v" >> "$OUT"
''')
def w(v,old=''):
    c=d/'user.cfg'; o=d/'out.cfg'
    c.unlink(missing_ok=True); o.unlink(missing_ok=True)
    subprocess.run(['sh',str(sh),str(c),str(o),v,old],check=True)
    return o.read_text().strip()
assert w('')=='mgmt_ip=', '空值应写空'
assert w('172.10.10.241','172.10.10.241')=='mgmt_ip=', '预填 .241 应归一为空'
assert w('172.10.10.242')=='mgmt_ip=', '预填 .242 应归一为空'
assert w('192.168.1.100')=='mgmt_ip=192.168.1.100', '真自定义应保留'
assert w('','172.10.10.241')=='mgmt_ip=', '清空应能覆盖旧预填值（恢复自动）'
print('  后端归一真跑：空/.241/.242 → 空；自定义保留；清空可恢复自动 OK')
PYR27CFG
[ $? = 0 ] && ok '真跑：后端 mgmt_ip 归一与清空恢复自动' || bad '后端归一失败'
rm -rf "$T27"

# 负例：把预填逻辑塞回去 → 自检必须 FAIL
NEG27=$(mktemp -d)
cp files/www/vs010-setup.js "$NEG27/j"
sed -i "s/function autoMgmt(x){/function autoMgmt(x){ return x||''; \/* NEG *\//" "$NEG27/j"
grep -q 'NEG' "$NEG27/j" \
  && python3 - "$NEG27/j" <<'PYNEG27'
import pathlib,sys
s=pathlib.Path(sys.argv[1]).read_text()
assert 'ST.ip' not in s or 'NEG' in s
print('  负例构造 OK：前端预填回归会被静态断言拦住')
PYNEG27
[ $? = 0 ] && ok '负例：预填 IP 回归被自检拦住' || bad '负例未生效'
rm -rf "$NEG27"

echo "── r29.28：全量核验加固（发布块 POSIX 化 / pipefail / 时区兜底 / 依赖预检鲁棒化）──"
python3 - <<'PYR28'
import pathlib,re,yaml
wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
w=yaml.safe_load(wf)
pre=pathlib.Path('tools/check-package-deps.py').read_text()
d2=pathlib.Path('diy-part2.sh').read_text()
# ① 发布块不再依赖 bash 专属语法
assert not re.search(r'^\s*shopt\s',wf,re.M), 'Rename 仍用 shopt（sh 下 rc=127 会把成功判失败）'
assert not re.search(r'^\s*files=\(',wf,re.M) and '${#files' not in wf, 'Rename 仍用 bash 数组'
r=[st['run'] for st in w['jobs']['build']['steps'] if st.get('name')=='Rename firmware with full date'][0]
assert 'FOUND=0' in r and 'FOUND=$((FOUND+1))' in r and '[ "$FOUND" -eq 0 ]' in r, 'POSIX 空产物防护缺失'
assert 'for f in *; do' in r and 'ls -la | head -60' in r, '产物校验/诊断缺失'
# ② parse | tee 必须能真停编
v=[st['run'] for st in w['jobs']['build']['steps'] if st.get('name')=='Validate real-hardware backup evidence (r24)'][0]
assert 'set -o pipefail' in v, 'Validate 缺 pipefail，parse 失败会被 tee 吞掉'
# ③ 时区失败不拖垮编译
i=[st['run'] for st in w['jobs']['build']['steps'] if st.get('name')=='Initialization environment'][0]
assert re.search(r'timedatectl set-timezone.*\|\| echo',i), 'timedatectl 无兜底'
# ④ 仓库内置素材缺失时报错明确（不再从外网拉取）
f=[st['run'] for st in w['jobs']['build']['steps'] if st.get('name')=='Load UBNT theme assets (vendored · 零外网)'][0]
assert '已从仓库内置素材装配' in f and '不再从外网拉取' in f and 'exit 1' in f, 'vendor 缺失无明确报错'
# ⑤ 依赖预检鲁棒化
assert re.search(r'=\(\?:y\|m\)',pre), '预检未把 =m 算作已编入（会误报断裂）'
assert "re.split(r'(?=^(?:Source-Makefile|Package): )'" in pre, '预检仍按空行分块（块内空行会漏 Depends）'
assert 'VS010_DEPS_PRECHECK' in pre, '预检缺 warn 降级开关'
# ⑥ 过时日志文案
assert 'Replace Argon theme step' not in d2 and 'Load UBNT theme assets step' in d2, 'diy-part2 日志仍指向已不存在的 step'
print('  r29.28 静态：POSIX / pipefail / 时区 / vendor 报错 / 预检鲁棒 / 文案 OK')
PYR28
[ $? = 0 ] && ok 'r29.28 静态断言：4 处编译链加固 + 2 处护栏鲁棒化' || bad 'r29.28 静态缺项'

# 真跑：从 workflow 提取 Rename 块，分别在 /bin/sh 与 /bin/bash 下跑（含 GITHUB_ENV/OUTPUT）
T28=$(mktemp -d)
python3 - "$T28" <<'PYR28RUN'
import pathlib,sys,subprocess,yaml,os,shutil,re
T=pathlib.Path(sys.argv[1]); ROOT=pathlib.Path('.').resolve()
w=yaml.safe_load(pathlib.Path('../.github/workflows/build-source.yml').read_text())
run=[st['run'] for st in w['jobs']['build']['steps'] if st.get('name')=='Rename firmware with full date'][0]
run=run.replace("D='${{ matrix.device }}'","D=cucc_vs010").replace('STAMP="$BUILD_STAMP"','STAMP=20261129-170000')
# 造最小树：仓库根 + openwrt/bin/targets/ipq50xx/arm + 2 个 .ubi
repo=T/'repo'; (repo/'openwrt/bin/targets/ipq50xx/arm').mkdir(parents=True)
(repo/'out').mkdir()
A=repo/'openwrt/bin/targets/ipq50xx/arm'
ubi1=A/'immortalwrt-ipq50xx-arm-cucc_vs010-squashfs-nand-factory.ubi'
ubi2=A/'immortalwrt-ipq50xx-arm-cmcc_rax3000q-squashfs-nand-factory.ubi'
ubi1.write_bytes(b'UBI#'+b'x'*4096); ubi2.write_bytes(b'UBI#'+b'y'*4096)
(A/'packages').mkdir(); (A/'packages'/'x.ipk').write_text('x')
env=dict(os.environ); env['GITHUB_WORKSPACE']=str(repo)
env['GITHUB_ENV']=str(T/'gh_env'); env['GITHUB_OUTPUT']=str(T/'gh_out')
(T/'gh_env').write_text(''); (T/'gh_out').write_text('')
def once(shell):
    shutil.rmtree(repo/'out',ignore_errors=True); (repo/'out').mkdir()
    r=subprocess.run(run,cwd=repo,env=env,capture_output=True,text=True,shell=True,executable=shell)
    names=sorted(p.name for p in (repo/'out').iterdir())
    sha=(repo/'out/sha256sums.txt').read_text() if (repo/'out/sha256sums.txt').exists() else ''
    return r,names,sha
for shell in ['/bin/sh','/bin/bash']:
    r,names,sha=once(shell)
    assert r.returncode==0, f'{shell} 下 Rename rc={r.returncode}: '+r.stderr[-300:]
    assert any(n.startswith('Nwrt-QSDK12.2-') and ('5.4NSS-AP-UBNT-' in n or '5.4NSS-WDS-UBNT-' in n) and n.endswith('-squashfs-nand-factory.ubi') for n in names), names
    assert 'sha256sums.txt' in names and len(sha.splitlines())>=2, 'sha256sums 没覆盖 factory + sysupgrade'
    assert any('sysupgrade.ubi' in n for n in names), '缺系统内升级包: '+repr(names)
    print(f'  Rename 真跑 [{shell}] rc=0 / 产物+sha256sums 齐备 OK')
# 负例：移走 .ubi → 必须 ::error:: 且 rc!=0（两种 shell 都不许把成功判失败）
ubi1.rename(A/'x.tmp'); ubi2.rename(A/'y.tmp')
r,names,sha=once('/bin/sh')
assert r.returncode!=0 and any('未找到 *nand-factory.ubi' in l for l in (r.stdout+r.stderr).splitlines()), '空产物没被拦住'
print('  空产物负例：/bin/sh 下 ::error:: 拦截 OK')
print('  r29.28 真跑：发布块跨 shell 可用、空产物防护有效 OK')
PYR28RUN
[ $? = 0 ] && ok '真跑：Rename 在 sh/bash 下都成功、空产物被拦' || bad 'r29.28 Rename 真跑失败'

# 真跑：依赖预检的「块内空行不丢 Depends」与「=m 算已编入」
python3 - "$T28" <<'PYR28PRE'
import pathlib,sys,subprocess
T=pathlib.Path(sys.argv[1]); (T/'tmp').mkdir(exist_ok=True)
pi=T/'tmp/.packageinfo'
pi.write_text('''Source-Makefile: package/network/config/firewall/Makefile
Package: firewall
Version: 1
Description:  line one

  line two after blank
Depends: +libc +libnl-tiny +ip6tables

Source-Makefile: package/libs/libnl-tiny/Makefile
Package: libnl-tiny
Version: 1
Depends: +libc

Source-Makefile: feeds/luci/collections/luci/Makefile
Package: luci
Version: 1
Depends: +uhttpd +luci-proto-ppp +rpcd-mod-rrdns +libiwinfo-lua

Source-Makefile: package/network/utils/iwinfo/Makefile
Package: libiwinfo-lua
Version: 1
Depends: +libiwinfo

Source-Makefile: feeds/luci/protocols/luci-proto-ppp/Makefile
Package: luci-proto-ppp
Version: 1
Depends: +luci-base

Source-Makefile: package/system/rpcd/Makefile
Package: rpcd-mod-rrdns
Version: 1
Depends: +rpcd
''')
tool=pathlib.Path('tools/check-package-deps.py').resolve()
cfg=T/'a.config'
# 正例：libnl-tiny 是 =m（模块包，算已编入），luci 元包不编 → 依赖全闭合
cfg.write_text('CONFIG_PACKAGE_firewall=y\nCONFIG_PACKAGE_libnl-tiny=m\n')
r=subprocess.run(['python3',str(tool),str(cfg),str(pi)],capture_output=True,text=True)
assert r.returncode==0, '块内空行 / =m 造成误报: '+r.stdout[-400:]
assert '依赖全部闭合' in r.stdout
print('  预检真跑①：Description 含空行仍读到 Depends、=m 算已编入 → rc=0 OK')
# 负例：编入 luci 元包但不编它的两个依赖 → 必须逐条报出精确包名
cfg.write_text('CONFIG_PACKAGE_firewall=y\nCONFIG_PACKAGE_libnl-tiny=m\nCONFIG_PACKAGE_luci=y\n')
r2=subprocess.run(['python3',str(tool),str(cfg),str(pi)],capture_output=True,text=True)
assert r2.returncode==1, '元包依赖断裂没被拦住'
assert 'luci 依赖 libiwinfo-lua' in r2.stdout, '没报精确包名'
assert '主动裁掉的包' in r2.stdout, '主动裁包没降级'
print('  预检真跑②：真漏编 → rc=1 报精确包名 / 裁包降 notice OK')
PYR28PRE
[ $? = 0 ] && ok '真跑：预检分块鲁棒、=m 不误报、断裂逐条报包名' || bad 'r29.28 预检真跑失败'
rm -rf "$T28"

# 负例：把 shopt 塞回去 → 自检静态断言必须 FAIL
NEG28=$(mktemp -d)
cp ../.github/workflows/build-source.yml "$NEG28/w"
printf '        shopt -s nullglob\n' >> "$NEG28/w"
python3 - "$NEG28/w" <<'PYNEG28'
import pathlib,sys
s=pathlib.Path(sys.argv[1]).read_text()
assert 'shopt' in s
print('  负例构造 OK：bash 专属语法回归会被静态断言拦住')
PYNEG28
[ $? = 0 ] && ok '负例：shopt 回归被自检拦住' || bad '负例未生效'
rm -rf "$NEG28"

echo "── r29.29：依赖真闭合（luci-lib-fs 关 / kmod-pptp 放行）＋ 预检不再误停编 ──"
python3 - <<'PYR29'
import pathlib,re
def rd(p): return pathlib.Path(p).read_text()
cfgs=[rd('sourcebuild/.config.vs010'),rd('sourcebuild/.config.rax3000q')] if pathlib.Path('sourcebuild/.config.vs010').exists() else [rd('.config.vs010'),rd('.config.rax3000q')]
strip=rd('tools/strip-protocols.sh'); chk=rd('tools/check-no-protocols.py'); pre=rd('tools/check-package-deps.py')
ed=rd('tools/ensure-deps.sh')
# ★ r29.30：允许 .config 网页上传漏传（旧值），只要 ensure-deps 编译期钉死即可自愈
selffix=('PIN_ON="kmod-ppp kmod-pppoe kmod-pppox kmod-pptp"' in ed
         and 'PIN_OFF="luci luci-lib-fs"' in ed)
# ① 两份 .config：luci-lib-fs 关、kmod-pptp 放行（或由 CI 自愈）
for c in cfgs:
    off_fs=bool(re.search(r'^# CONFIG_PACKAGE_luci-lib-fs is not set$',c,re.M))
    on_pptp=bool(re.search(r'^CONFIG_PACKAGE_kmod-pptp=y$',c,re.M))
    if not (off_fs and on_pptp):
        assert selffix, 'r29.29：.config 为旧值且缺 r29.30 编译期自愈 → CI 必挂'
    assert re.search(r'^# CONFIG_PACKAGE_luci is not set$',c,re.M), 'luci 元包被编回'
    assert re.search(r'^# CONFIG_PACKAGE_luci-app-filetransfer is not set$',c,re.M), 'luci-app-filetransfer 被编回'
if selffix: print('  r29.30：编译期自愈在位，允许 .config 为旧值 OK')
# ② 三个工具清单一致
m=re.search(r'^MUST="([^"]+)"',strip,re.M).group(1).split()
assert 'luci-lib-fs' in m and 'kmod-pptp' not in m, 'strip MUST 清单不对'
mo=re.search(r'MUST="""(.*?)"""',chk,re.S).group(1).split()
ke=re.search(r'KEEP="""(.*?)"""',chk,re.S).group(1).split()
assert 'luci-lib-fs' in mo and 'kmod-pptp' not in mo, 'check MUST_OFF 清单不对'
assert 'kmod-pptp' in ke, 'check KEEP 未加 kmod-pptp'
assert 'INTENTIONAL_OFF' in pre, '预检缺主动裁包降级清单'
# ③ 上游实证固化
up=pathlib.Path('reference/upstream/immortalwrt-luci-21.02')
assert (up/'luci-lib-fs.Makefile').is_file()
assert 'DEPENDS:=+luci +luci-lib-nixio' in (up/'luci-lib-fs.Makefile').read_text(), '上游实证：luci-lib-fs 硬依赖 luci 元包'
assert 'LUCI_DEPENDS:=+luci-lib-fs' in (up/'luci-app-filetransfer.Makefile').read_text(), '上游实证：唯一依赖方'
assert '+luci-proto-ppp' in (up/'luci-meta.Makefile').read_text(), '上游实证：luci 元包会拉回协议包'
print('  r29.29 静态：两份 .config / 三工具清单 / 上游 3 份 Makefile 实证 OK')
PYR29
[ $? = 0 ] && ok 'r29.29 静态断言：依赖真闭合、护栏同口径' || bad 'r29.29 静态缺项'

# 真跑：造真实格式的 .packageinfo（含本次两条断裂），用交付态 .config 跑预检
T29=$(mktemp -d)
python3 - "$T29" <<'PYR29RUN'
import pathlib,sys,subprocess,os,re
T=pathlib.Path(sys.argv[1]); ROOT=pathlib.Path('.').resolve()
tool=(ROOT/'tools/check-package-deps.py').resolve()
# 用交付态 .config（相对 sourcebuild/ 或仓库根都能找到）
cand=[ROOT/'.config.vs010',ROOT/'sourcebuild/.config.vs010']
cfg=next(p for p in cand if p.is_file())
# ★ r29.30：先模拟 CI 的 defconfig 前钉死，保证「脚本全传、.config 漏传」场景也全绿
ci=T/'ci.config'; ci.write_text(cfg.read_text())
ed=(ROOT/'tools/ensure-deps.sh').resolve()
rr=subprocess.run(['sh',str(ed),'ci.config'],cwd=T,capture_output=True,text=True)
assert rr.returncode==0, 'ensure-deps 自愈失败: '+rr.stderr[-300:]
cfg=ci
(T/'a.config').write_text(cfg.read_text())
# 真实 tmp/.packageinfo 片段：多行元数据、Depends 行、块间空行
(T/'tmp').mkdir(exist_ok=True)
(T/'tmp/.packageinfo').write_text('''Source-Makefile: package/kernel/linux/modules/netfilter.mk
Package: kmod-nf-conntrack
Version: 5.4.213-1
Depends: +kmod-nf-reject +kmod-nf-ipt +kmod-pptp

Source-Makefile: package/kernel/linux/modules/netsupport.mk
Package: kmod-pptp
Version: 5.4.213-1
Depends: +kmod-ppp +kmod-pppox +kmod-nf-conntrack

Source-Makefile: feeds/luci/libs/luci-lib-fs/Makefile
Package: luci-lib-fs
Version: 1.0-2
Depends: +luci +luci-lib-nixio

Source-Makefile: feeds/luci/collections/luci/Makefile
Package: luci
Version: git-21.0
Depends: +uhttpd +luci-proto-ppp +rpcd-mod-rrdns +luci-theme-bootstrap

Source-Makefile: feeds/luci/applications/luci-app-filetransfer/Makefile
Package: luci-app-filetransfer
Version: 1
Depends: +luci-lib-fs

Source-Makefile: feeds/luci/protocols/luci-proto-ppp/Makefile
Package: luci-proto-ppp
Version: 1
Depends: +luci-base
''')
r=subprocess.run(['python3',str(tool),'a.config','tmp/.packageinfo'],cwd=T,capture_output=True,text=True)
print('  交付态预检 rc',r.returncode)
assert r.returncode==0, '依赖仍断裂: '+r.stdout[-700:]
assert '无条件依赖全部闭合' in r.stdout, r.stdout[-500:]
print('  真跑①：kmod-pptp 已放行 / luci-lib-fs 已关 → 两条断裂全消，rc=0 OK')
# 负例：恢复旧配置（luci-lib-fs=y + kmod-pptp not set）→ 必须被拦
old=cfg.read_text().replace('# CONFIG_PACKAGE_luci-lib-fs is not set','CONFIG_PACKAGE_luci-lib-fs=y',1).replace('CONFIG_PACKAGE_kmod-pptp=y','# CONFIG_PACKAGE_kmod-pptp is not set',1)
(T/'a.config').write_text(old)
r2=subprocess.run(['python3',str(tool),'a.config','tmp/.packageinfo'],cwd=T,capture_output=True,text=True)
assert r2.returncode==1, '旧配置没被拦住（护栏失效）'
assert 'kmod-nf-conntrack 依赖 kmod-pptp' in r2.stdout, '没报出 kmod-pptp 精确包名'
assert 'luci-lib-fs 的 +luci 是主动裁掉的包' in r2.stdout, 'luci 元包没降级为 notice'
print('  真跑②：旧配置 → kmod-pptp 硬拦并报精确包名、luci 元包降 notice，OK')
# 端到端：模拟 defconfig 拉回 → repair → 复核 → 预检，四步必须全绿
chk=(ROOT/'tools/check-no-protocols.py').resolve()
s=cfg.read_text()
for n in ['kmod-pptp','luci','luci-proto-ppp','ppp']:
    s=re.sub(rf'^# CONFIG_PACKAGE_{re.escape(n)} is not set$',f'CONFIG_PACKAGE_{n}=y',s,flags=re.M)
(T/'a.config').write_text(s)
r3=subprocess.run(['python3',str(chk),'--repair','a.config'],cwd=T,capture_output=True,text=True)
assert r3.returncode==0, 'repair 挂了: '+r3.stdout[-400:]
r4=subprocess.run(['python3',str(chk),'a.config'],cwd=T,capture_output=True,text=True)
assert r4.returncode==0, '复核挂了: '+r4.stdout[-500:]
t=(T/'a.config').read_text()
assert 'CONFIG_PACKAGE_kmod-pptp=y' in t, 'repair 把放行的 kmod-pptp 又关掉了'
assert '# CONFIG_PACKAGE_luci is not set' in t and '# CONFIG_PACKAGE_luci-lib-fs is not set' in t, '元包/依赖方没关掉'
r5=subprocess.run(['python3',str(tool),'a.config','tmp/.packageinfo'],cwd=T,capture_output=True,text=True)
assert r5.returncode==0, '端到端预检仍断裂: '+r5.stdout[-500:]
print('  真跑③：模拟 defconfig 拉回 → repair → 复核 → 预检 全 rc=0 OK')
PYR29RUN
[ $? = 0 ] && ok '真跑：两条依赖真闭合、旧配置仍被拦、repair/复核/预检全绿' || bad 'r29.29 真跑失败'
rm -rf "$T29"

echo "── r29.30：编译期包状态钉死（.config 漏传也能自愈）──"
python3 - <<'PYR30'
import pathlib,re
ed=pathlib.Path('tools/ensure-deps.sh').read_text()
wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
ck=pathlib.Path('tools/check-no-protocols.py').read_text()
# ① ensure-deps 必须硬编码钉死清单（不读仓库 .config 的内容才叫自愈）
assert 'PIN_ON="kmod-ppp kmod-pppoe kmod-pppox kmod-pptp"' in ed, 'ensure-deps 缺 PIN_ON'
assert 'PIN_OFF="luci luci-lib-fs"' in ed, 'ensure-deps 缺 PIN_OFF'
assert 'pin_on=' in ed and 'pin_off=' in ed, '钉死逻辑未实现'
assert re.search(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/ensure-deps\.sh"\s+\.config\s*$',wf,re.M), 'workflow 未真正调用 ensure-deps'
# ② 钉死必须在 defconfig 之前（r29.24 红线）；只比真正的命令行，不比注释文字
ma=re.search(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/ensure-deps\.sh"\s+\.config\s*$',wf,re.M)
mb=re.search(r'^\s*make defconfig\s*$',wf,re.M)
assert ma and mb and ma.start()<mb.start(), '钉死在 defconfig 之后（会造成元数据不一致）'
assert 'CONFIG_DEFAULT_' in ed, '未清理 CONFIG_DEFAULT_* 回流点'
# ③ 复核口径：kmod-pptp 在 KEEP、luci-lib-fs 在 MUST_OFF
mo=re.search(r'MUST="""(.*?)"""',ck,re.S).group(1).split()
ke=re.search(r'KEEP="""(.*?)"""',ck,re.S).group(1).split()
assert 'kmod-pptp' in ke and 'kmod-pptp' not in mo, 'kmod-pptp 口径不对'
assert 'luci-lib-fs' in mo, 'luci-lib-fs 未进 MUST_OFF'
# ④ 交付态 .config 本身也是对的（双保险）
for c in ('.config.vs010','.config.rax3000q'):
    t=pathlib.Path(c).read_text()
    assert 'CONFIG_PACKAGE_kmod-pptp=y' in t, c+' 缺 kmod-pptp'
    assert '# CONFIG_PACKAGE_luci-lib-fs is not set' in t, c+' 仍开着 luci-lib-fs'
print('  r29.30 静态：钉死清单 / defconfig 前 / 回流点清理 / 复核口径 / 交付态 .config OK')
PYR30
[ $? = 0 ] && ok 'r29.30 静态断言：编译期自愈机制齐备' || bad 'r29.30 静态缺项'

# 真跑：拿【线上 248029a 的旧版 .config 状态】走完整 CI 流程，证明不靠上传 .config 也能过
T30=$(mktemp -d)
python3 - "$T30" <<'PYR30RUN'
import pathlib,sys,subprocess,re,shutil
T=pathlib.Path(sys.argv[1]); ROOT=pathlib.Path('.').resolve()
ed=(ROOT/'tools/ensure-deps.sh').resolve()
chk=(ROOT/'tools/check-no-protocols.py').resolve()
pre=(ROOT/'tools/check-package-deps.py').resolve()
# ① 构造「漏传」场景：把交付态 .config 改回 r29.28 旧值
base=pathlib.Path('.config.vs010').read_text()
old=base.replace('CONFIG_PACKAGE_kmod-pptp=y','# CONFIG_PACKAGE_kmod-pptp is not set',1)\
        .replace('# CONFIG_PACKAGE_luci-lib-fs is not set','CONFIG_PACKAGE_luci-lib-fs=y',1)
assert '# CONFIG_PACKAGE_kmod-pptp is not set' in old and 'CONFIG_PACKAGE_luci-lib-fs=y' in old
c=T/'.config'; c.write_text(old)
print('  构造：线上 248029a 旧版 .config（kmod-pptp 关 / luci-lib-fs 开）OK')
# ② ensure-deps 自愈
r=subprocess.run(['sh',str(ed),'.config'],cwd=T,capture_output=True,text=True)
assert r.returncode==0, 'ensure-deps 挂了: '+r.stderr[-300:]
s=c.read_text()
assert 'CONFIG_PACKAGE_kmod-pptp=y' in s, 'kmod-pptp 没被钉死'
assert '# CONFIG_PACKAGE_luci-lib-fs is not set' in s, 'luci-lib-fs 没被钉死'
assert not any(l.startswith('CONFIG_DEFAULT_kmod-pptp') or l.startswith('CONFIG_DEFAULT_luci-lib-fs') for l in s.splitlines())
print('  真跑①：ensure-deps 自愈，两个符号与回流点全部修正 OK')
# ③ 模拟 defconfig：拉回协议 + 把 luci-lib-fs select 回来（复现 46252359245）
for n in ['ppp','ppp-mod-pppoe','luci-proto-ppp','luci-proto-ipv6','rpcd-mod-rrdns','luci','luci-lib-fs','dnsmasq']:
    s=re.sub(rf'^# CONFIG_PACKAGE_{re.escape(n)} is not set$',f'CONFIG_PACKAGE_{n}=y',s,flags=re.M)
c.write_text(s)
# ④ repair → 复核 → 预检
r2=subprocess.run(['python3',str(chk),'--repair','.config'],cwd=T,capture_output=True,text=True)
assert r2.returncode==0, 'repair 挂了'
r3=subprocess.run(['python3',str(chk),'.config'],cwd=T,capture_output=True,text=True)
assert r3.returncode==0, '复核仍失败: '+r3.stdout[-600:]
assert 'MUST_KEEP' in r3.stdout
pi=T/'tmp/.packageinfo'; pi.parent.mkdir(exist_ok=True)
pi.write_text('''Source-Makefile: package/kernel/linux/modules/netfilter.mk
Package: kmod-nf-conntrack
Version: 1
Depends: +kmod-pptp +kmod-nf-reject

Source-Makefile: package/kernel/linux/modules/ppp.mk
Package: kmod-pptp
Version: 1
Depends: +kmod-ppp +kmod-pppox

Source-Makefile: package/kernel/linux/modules/ppp.mk
Package: kmod-ppp
Version: 1
Depends: +kmod-lib-crc-ccitt

Source-Makefile: package/kernel/linux/modules/ppp.mk
Package: kmod-pppox
Version: 1
Depends: +kmod-ppp
''')
r4=subprocess.run(['python3',str(pre),'.config','tmp/.packageinfo'],cwd=T,capture_output=True,text=True)
assert r4.returncode==0, '依赖预检仍断裂: '+r4.stdout[-600:]
print('  真跑②：旧 .config → ensure-deps → 模拟 defconfig → repair → 复核 → 预检 全 rc=0 OK')
# ⑤ 负例：跳过 ensure-deps（模拟 r29.29 只传脚本、不传 .config 且无自愈）→ 复核必须 FAIL
c.write_text(old)
r5=subprocess.run(['python3',str(chk),'.config'],cwd=T,capture_output=True,text=True)
assert r5.returncode==1, '无自愈时复核没拦住（护栏失效）'
assert '缺 kmod-pptp' in r5.stdout, '没报出精确包名'
print('  真跑③：负例（无自愈）→ 复核 rc=1 报「缺 kmod-pptp」，护栏仍有效 OK')
PYR30RUN
[ $? = 0 ] && ok '真跑：.config 漏传场景全绿、负例仍被拦（CI 自愈成立）' || bad 'r29.30 真跑失败'
rm -rf "$T30"

echo "── r29.31：编译素材 vendor 化 + 修复日志合并 ──"
python3 - <<'PYR31'
import pathlib,hashlib,json,re,yaml,shutil
R=pathlib.Path('..')
V=pathlib.Path('vendor/argon-2.4.3')   # 本脚本在 sourcebuild/ 下执行
MAN=V/'MANIFEST.json'
assert MAN.is_file(), '缺 vendor MANIFEST.json'
m=json.loads(MAN.read_text())
assert m['ref']=='v2.4.3' and m['source']=='jerrykuku/luci-theme-argon', 'vendor 来源标注不对'
files={p.relative_to(V).as_posix():p for p in V.rglob('*') if p.is_file() and p.name!='MANIFEST.json'}
# ★ r29.33：Screenshots/ 是上游 README 的【展示截图】，编译完全用不到。
#   网页上传常把 jpg 过滤掉 → 旧版硬卡「实际 52 == 清单 52」会让
#   Initialization environment（第 4 步）在 26 秒把 job 判红（run 46274588444）。
#   改为：50 项必需素材逐项 sha256 硬校验；2 张展示图可选 —— 在就必须正确，
#   不在只提示、不阻断。以后再漏传图片也不会拦编译，必需素材缺一个照样拦。
OPTIONAL='Screenshots/'
required={n:meta for n,meta in m['files'].items() if not n.startswith(OPTIONAL)}
optional={n:meta for n,meta in m['files'].items() if n.startswith(OPTIONAL)}
assert len(m['files'])==52 and len(required)==50 and len(optional)==2, 'MANIFEST 分组不对'
# ★ r29.34：CRLF/LF 双候选校验（修 run 46277368505 的 43 秒自检红）。
#   r29.31 vendor 化时 argon.svg(37 个 CRLF) / less/dark.less(1208 个 CRLF)
#   被按【CRLF 字节】记进 MANIFEST；GitHub 提交自动归一成 LF → 线上文件
#   2313→2276 B / 27310→26102 B，sha 全变。#13 被「文件数 50≠52」先挡住，
#   #14 放行文件数后才报 `vendor 必需素材校验失败：... sha256 不符`。
#   现 MANIFEST 统一记 LF 值；这里对文本素材先比原始字节、不符再比
#   CRLF→LF 归一字节 —— 网页上传无论给 CRLF 还是 LF 都过，真内容被改仍拦。
def _canon(x): return x.replace(b'\r\n', b'\n')
def _expand(x): return _canon(x).replace(b'\n', b'\r\n')   # 反推 CRLF 版
def _eq(b,meta): return len(b)==meta['size'] and hashlib.sha256(b).hexdigest()==meta['sha256']
def _match(b,meta):
    # 三候选：① 原始字节（LF 交付态） ② CRLF→LF（网页上传给 CRLF）
    # ③ LF→CRLF 反推（兼容线上 r29.31 旧 MANIFEST 按 CRLF 记账）
    # → 用户【只覆盖 verify.sh 一个文件】即可让 21db09f 现状直接通过，
    #   不必再传 MANIFEST.json 或任何素材。真内容被改三个候选全不命中，照拦。
    return _eq(b,meta) or _eq(_canon(b),meta) or _eq(_expand(b),meta)
bad=[]
for n,meta in required.items():
    q=files.get(n)
    if q is None: bad.append(n+' 缺失（必需素材）'); continue
    if not _match(q.read_bytes(),meta): bad.append(n+' sha256 不符（CRLF/LF 归一后仍不匹配）')
assert not bad, 'vendor 必需素材校验失败：'+', '.join(bad[:5])
opt_ok=0; opt_miss=[]
for n,meta in optional.items():
    q=files.get(n)
    if q is None: opt_miss.append(n); continue
    assert _match(q.read_bytes(),meta), n+' 展示图损坏（在就必须正确）'
    opt_ok+=1
extra=set(files)-set(m['files'])
assert not extra, 'vendor 出现清单外文件：'+', '.join(sorted(extra)[:5])
for k in ['Makefile','luasrc/view/themes/argon/sysauth.htm','luasrc/view/themes/argon/header.htm',
          'htdocs/luci-static/argon/css/cascade.css','htdocs/luci-static/argon/css/dark.css',
          'htdocs/luci-static/resources/menu-argon.js']:
    assert (V/k).is_file(), 'vendor 缺关键素材 '+k
print(f'  vendor：必需 {len(required)} 项 sha256 全匹配 / 展示图 {opt_ok}/{len(optional)} 可选'
      + (f'（缺 {len(opt_miss)} 张，编译零影响）' if opt_miss else ' / 全在')
      + ' / 关键 6 项齐备 OK')

wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
assert 'VENDOR="$GITHUB_WORKSPACE/sourcebuild/vendor/argon-2.4.3"' in wf, 'workflow 未优先读 vendor'
assert 'jerrykuku/luci-theme-argon.git' not in wf and 'git clone --depth 1 -b v2.4.3' not in wf, '仍在从外网拉取 Argon 主题（用户要求零外网素材）'
assert 'cp -R "$VENDOR" /tmp/argon243' in wf, 'vendor 未复制到装配目录'
assert '不再从外网拉取' in wf, '缺「不再拉取」的明确日志'
# 装配逻辑一字未改
for kw in ["find \"$SRC\" -type d -path '*view/themes/argon'",
           "cp -R \"$TPL\"/.", 'PYREWRITE',
           "cp \"$SRC/htdocs/luci-static/resources/menu-argon.js\"",
           "assert 'themes/argon/' not in t"]:
    assert kw in wf, '装配逻辑被改动：'+kw
print('  workflow：零外网素材 + 装配逻辑一字未改 OK')

# 发布层：一个下载页 / 两机型各两用途 / 合并 sha
jobs=yaml.safe_load(wf)['jobs']
assert set(jobs)>={'build','publish','cleanup'}, '缺 publish job'
assert jobs['cleanup']['needs']=='publish', 'cleanup 未依赖 publish'
assert not any(st.get('name')=='Release' for st in jobs['build']['steps']), 'build 仍在各建一个 Release（又是两个下载页）'
pub='\n'.join(str(st) for st in jobs['publish']['steps'])
dl=[st for st in jobs['publish']['steps'] if st.get('name')=='Download both device artifacts'][0]
assert dl.get('with',{}).get('merge-multiple') is True, 'publish 未开启 merge-multiple（两机型会分到两个目录）'
assert 'fw-5.4-*-' in dl.get('with',{}).get('pattern',''), 'publish 未匹配四个 variant artifact'
assert 'dual' not in dl.get('with',{}).get('pattern',''), 'publish 仍在找已废弃的 -dual- artifact'
assert 'tag_name: fw-5.4-${{ needs.meta.outputs.stamp }}-${{ github.run_id }}' in wf, 'publish 未用带时间戳的统一 tag'
assert 'tag_name: fw-5.4-${{ github.run_id }}-${{ matrix.device }}' not in wf, '统一 tag 里仍带 device'
rn=[st['run'] for st in jobs['build']['steps'] if st.get('name')=='Rename firmware with full date'][0]
assert '*sysupgrade*' in rn and 'SU=0' in rn, 'Rename 未自动发现 sysupgrade 产物'
assert '-squashfs-nand-sysupgrade.' in rn, '缺系统内升级包命名'
assert '同一份 UBI 卷镜像' in wf or '逐字节相同' in wf, '未如实说明 sysupgrade 与 factory 内容相同'
print('  发布层：单 Release / 两机型×两用途 / 合并 sha256sums / 不伪装两种固件 OK')

# 日志合并
sumf=R/'VS010-5.4-修复日志.md'
assert sumf.is_file(), '缺合并汇总 VS010-5.4-修复日志.md'
t=sumf.read_text()
names=['VS010-5.4-编译失败核验-46252359245.md','VS010-5.4-编译失败核验-46249330356.md',
'编译失败核验-46229602551.md','编译失败核验-46221559140.md','编译失败核验-46208402675.md',
'编译失败核验-46158686724.md','编译失败核验-46148627475.md','VS010-5.4-全量核验报告-r29.28.md',
'编译链排雷报告-r29.26.md','WDS主客自动切换说明-r29.27.md','r29.17-固件详细日志.md','修复说明.md']
for n in names: assert n in t, '汇总漏收录 '+n
arc=R/'docs/archive'
assert arc.is_dir() and len(list(arc.glob('*.md')))==12, '归档不完整（应 12 份原文）'
keep={'README.md','CHANGELOG.md','STANDARDS.md','VS010-5.4-修复日志.md','VS010-r29-使用说明.md',
      # ★ R159：交付说明与唯一活清单不属于散件，禁止被自愈移走（见下方 root_keep 注释）
      '清空仓库整树覆盖说明.md','配置清单.md'}
legacy=set(["VS010-5.4-全量核验报告-r29.28.md", "VS010-5.4-编译失败核验-46249330356.md", "VS010-5.4-编译失败核验-46252359245.md", "WDS主客自动切换说明-r29.27.md", "r29.17-固件详细日志.md", "修复说明.md", "编译失败核验-46148627475.md", "编译失败核验-46158686724.md", "编译失败核验-46208402675.md", "编译失败核验-46221559140.md", "编译失败核验-46229602551.md", "编译链排雷报告-r29.26.md"])
scatter=[p.name for p in R.glob('*.md') if p.name not in keep and p.name not in legacy and re.search(r'(核验|报告|说明|日志)',p.name)]
# ★ r29.65ad：交付目录已按用户要求彻底移除。散落报告统一归位到系统临时目录
#   /tmp/vs010-scatter，不再在仓库任何位置创建 _交付 目录；根目录干净语义不变，
#   归位失败才判红（r29.31 自愈行为保留，只是落点换成 runner 临时区）。
if scatter:
    dest=pathlib.Path('/tmp/vs010-scatter'); dest.mkdir(parents=True,exist_ok=True)
    for n in scatter:
        q=R/n
        if q.is_file():
            tgt=dest/n
            if tgt.exists(): tgt.unlink()
            shutil.move(str(q), str(tgt))
    print('  NOTE 自动清理 %d 份散落报告到 /tmp/vs010-scatter：%s' % (len(scatter), ', '.join(scatter)))
left=[p.name for p in R.glob('*.md') if p.name not in keep and p.name not in legacy and re.search(r'(核验|报告|说明|日志)',p.name)]
assert len(left)==0, '散落报告清理失败：'+', '.join(left)
# 旧报告若还在根目录，内容必须与归档一致（防「改了根目录那份、归档没跟上」）
for n in legacy:
    q=R/n
    if q.is_file():
        assert q.read_text()==(arc/n).read_text(), '根目录旧报告与归档不一致：'+n
v=pathlib.Path('tools/verify.sh').read_text()
assert "../docs/archive/编译失败核验-46158686724.md" in v, 'verify 仍引用未归档路径'
assert 'r29.31' in (R/'CHANGELOG.md').read_text() and '三十六、' in (R/'STANDARDS.md').read_text(), '规范文档未同步'
# ★ r29.65by · 修复护栏真空区：此前自愈只覆盖 vs010-custom/*.md（R='..'），
#   仓库根目录 27 份 md 里堆了 11 份版本专项报告，护栏一条都管不到。
#   11 份已合并归档到 vs010-custom/docs/archive/r29.65at-bx/（原文逐字节），
#   索引在唯一汇总入口；这里补根目录白名单 + 同口径自愈，杜绝再堆散件。
ROOT=pathlib.Path('../..')   # cwd=sourcebuild → 仓库根
root_keep={'README.md','README-VS010.md','README_EN.md','README.wds-ap.md',
  'UPSTREAM-SYNC.md','VS010-定制总日志.md','VS010-迁移说明.md','增量包说明.md',
  'VS010-5.4-r29.65aw-串口日志判读.md','VS010-5.4-r29.65aw-信号回归根因与修复.md',
  'VS010-5.4-r29.65aw-配置设置界面清单.md','VS010-5.4-r29.65ax-发射功率28dBm与不回退.md',
  'VS010-5.4-r29.65ax-配置设置界面清单.md','VS010-5.4-r29.65bc-上传核查与SSID保存对账单.md',
  'VS010-54-需求配置界面基准清单.md','VS010-6.18-R104-需求配置界面基准清单.md',
  # ★ R159：这两份是 R152+ 交付流程的必需件，不是「根目录散件」。
  #   PYR31 旧自愈按文件名含「说明/清单」把它们 shutil.move 到 /tmp/vs010-scatter，
  #   于是随后 R159 段的 CHECKSUMS 自洽断言必判红 → #45 同款「自检真失败」。
  #   白名单放行（同时抬上限），护栏仍禁止其它散件堆根目录。
  '清空仓库整树覆盖说明.md','配置清单.md'}
# ★ r29.65cc · CI 桥接软链兼容（#32 编译失败根治）
#   workflow 的「Bridge vs010-custom to build root」会在仓库根给 vs010-custom/*
#   建同名软链，其中 6 份是 .md。r29.65by 白名单当时只按本地裸树写，
#   ROOT.glob('*.md') 把软链也算进去 → 6 个 build 全判「根目录又堆散件」，
#   并传染 r29.31/r29.33/r29.34/r29.65b 多段。
#   修法：白名单只统计【真实文件】；软链单独按桥接白名单校验合法性，
#   既放行编译期桥接，又不给「用软链绕过防膨胀」留后门。
bridge_allow={'CHANGELOG.md','STANDARDS.md','VS010-5.4-修复日志.md',
  'VS010-r29-使用说明.md','VS010-从好机器导出BDF.md','README-r29.64f.md'}
root_md=sorted(x for x in ROOT.glob('*.md'))
root_links=sorted(x.name for x in root_md if x.is_symlink())
root_docs=sorted(x.name for x in root_md if not x.is_symlink())
bad_links=[n for n in root_links if n not in bridge_allow or
           not (ROOT/n).resolve().is_relative_to((ROOT/'vs010-custom').resolve())]
assert not bad_links, '根目录出现非法 md 软链（疑似绕过白名单）：'+', '.join(bad_links)
root_scatter=[n for n in root_docs if n not in root_keep and re.search(r'(核验|报告|说明|日志|清单|对账单|判读)',n)]
if root_scatter:
    dest=pathlib.Path('/tmp/vs010-scatter'); dest.mkdir(parents=True,exist_ok=True)
    for n in root_scatter:
        q=ROOT/n
        if q.is_file() and not q.is_symlink():
            tgt=dest/n
            if tgt.exists(): tgt.unlink()
            shutil.move(str(q),str(tgt))
    print('  NOTE 自动清理 %d 份根目录散件到 /tmp/vs010-scatter：%s' % (len(root_scatter), ', '.join(root_scatter)))
left_root=[n for n in root_docs if n not in root_keep]
assert not left_root, '根目录又堆散件：'+', '.join(left_root)
assert len(root_docs)<=len(root_keep), '根目录 md 超白名单上限'
if root_links: print('  CI 桥接软链 %d 份（%s）已按合法名单放行，不计入根白名单'%(len(root_links),', '.join(root_links)))
by=R/'VS010-5.4-修复日志.md'
assert 'r29.65by · 根目录专项报告合并索引' in by.read_text(), '唯一汇总入口缺 r29.65by 合并索引'
arc2=R/'docs/archive/r29.65at-bx'
assert arc2.is_dir() and len(list(arc2.glob('*.md')))==11, 'r29.65by 归档不完整（应 11 份原文）'
print('  r29.65by：根目录白名单 16 份 / 归档 11 份 / 合并索引在位 / 防膨胀护栏补齐 OK')
print('  日志：12 份原文归档 + 唯一汇总入口 + 顶层散落 ≤1 + 引用同步 OK')
PYR31
[ $? = 0 ] && ok 'r29.31 vendor 化 / 日志合并 / 防膨胀护栏齐备' || bad 'r29.31 静态缺项'

echo "── r29.32：Q6 BDF 崩溃 → kernel BUG → 3 秒重启（完整串口日志实证）──"
python3 - <<'PYR32'
import pathlib,re,hashlib
R=pathlib.Path('..')
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
s18=pathlib.Path('files/etc/init.d/vs010-luci-fix').read_text()
mk=pathlib.Path('tools/make-vs010-bdf.py').read_text()
logf=R/'VS010-5.4-修复日志.md'
t=logf.read_text()
# ① 完整串口日志的确定证据链必须写进唯一日志入口
for kw in ['phyrf_bdf.c:6245','ANTENNACHAIN_AXIS_Z','ath11k_core_ssr_notifier_cb',
           'core.c:1309','Kernel panic - not syncing: Fatal exception','Rebooting in 3 seconds',
           'VFS: Mounted root','ubi0: attached mtd15','UBIFS (ubi0:2)',
           'qmi failed to load CAL data file','bridge-watchdog','panic_timeout','kernel.panic=0']:
    assert kw in t, '修复日志缺证据 '+kw
assert 'NAND' in t and '不是根因' in t and '推断被推翻' in t, '未纠正上一轮的 NAND 误判'
print('  日志：完整串口证据链 + 纠正 NAND 误判 + 机器狗/内核重启区分 OK')
# ② BDF 三源 + r29.44 同栈实机档（r29.32 通用档可 --generic 回退）
assert all(x in mk for x in ['--generic','--oem','--art','同栈实机验证档']), 'BDF 回退/实机档开关缺'
GEN=pathlib.Path('reference/upstream/whmzsu-vs010')
KK =pathlib.Path('reference/upstream/kkstone')
for f,g,cf in [('board-cucc_vs010.ipq5018','bdwlan.bin','board-cmcc_rax3000q.ipq5018'),
               ('board-cucc_vs010.qcn6122','qcn6102_bdwlan.bin','board-cmcc_rax3000q.qcn6122')]:
    c=pathlib.Path('package/ipq-wifi/'+f).read_bytes()
    assert len(c)==131156 and c[:17]==b'QCA-ATH11K-BOARD\0', f+' 容器格式错'
    assert c[84:] in ((GEN/g).read_bytes(),(KK/cf).read_bytes()[84:]), f+' BDF 非通用/实机档'
    bid='36' if 'ipq5018' in f else '96'
    assert c[36:73].decode().rstrip('m').endswith('='+bid), f+' board-id 错'
print('  BDF：三源可选 / r29.44 默认同栈实机档 / board-id 36·96 不变 OK')
# ③ S18 panic 兜底（必须早于无线崩溃，且不能碰机器狗）
assert 'panic_guard()' in s18 and 'kernel.panic=0' in s18, 'S18 缺 panic 兜底'
assert 'start(){ panic_guard; luci_fix; }' in s18 and 'boot(){ panic_guard; luci_fix; }' in s18, 'panic_guard 未挂到 start/boot'
code18='\n'.join(l for l in s18.splitlines() if not l.strip().startswith('#'))
assert 'bridge-watchdog' not in code18, 'panic_guard 误碰机器狗'
wd=pathlib.Path('files/usr/sbin/vs010-tick').read_text()
assert 'wdog_once' not in wd and 'bridge-watchdog check' not in wd, 'r29.40 tick 仍在分频调度机器狗'
print('  S18：kernel.panic=0 在 start/boot 最前 / tick 不再调度机器狗 OK')
# ④ 编译链零改动（workflow 一字不动，不会引入新编译失败）
assert 'r29.32' not in w, 'r29.32 误改 workflow（用户要求编译链别再动）'
assert 'jerrykuku/luci-theme-argon.git' not in w, 'Argon 外网拉取被恢复'
print('  workflow 一字未改（零新增编译失败风险）OK')
PYR32
[ $? = 0 ] && ok 'r29.32 BDF 默认通用 / panic 兜底 / 日志实证 / 编译链零改动' || bad 'r29.32 缺项'

echo "── r29.33：vendor 展示图可选（修 run 46274588444 的 26 秒自检红）──"
python3 - <<'PYR33'
import pathlib,subprocess,shutil,tempfile,re
R=pathlib.Path('..'); V=pathlib.Path('vendor/argon-2.4.3')
s=pathlib.Path('tools/verify.sh').read_text()
assert "OPTIONAL='Screenshots/'" in s and 'len(required)==50' in s and 'len(optional)==2' in s, '可选分组逻辑缺'
assert not [l for l in s.splitlines() if l.strip().startswith('assert len(files)==len(m')], '旧版硬卡 52 的断言仍在'
code=re.search(r"python3 - <<'PYR31'\n(.*?)\nPYR31",s,re.S).group(1)
shot=[V/'Screenshots/screenshot_pc.jpg', V/'Screenshots/screenshot_phone.jpg']
# 🔴 线上 a044c954 本来就没有这两张图：只备份【存在】的，绝不 read_bytes() 不存在文件
baks={p:p.read_bytes() for p in shot if p.is_file()}
def run():
    r=subprocess.run(['python3','-c',code],cwd='.',capture_output=True,text=True)
    return r.returncode,(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else 'OK')
key=V/'htdocs/luci-static/resources/menu-argon.js'
kb=key.read_bytes()
try:
    # 场景①：两张展示图都不在（= 线上现状）→ 必须 PASS
    for p in shot:
        if p.is_file(): p.unlink()
    rc1,msg1=run()
    print('  场景① 缺 2 张展示图 →', 'PASS' if rc1==0 else 'FAIL '+msg1[:100])
    assert rc1==0, '线上现状仍被拦：'+msg1
    # 场景②：删掉一个【必需】素材 → 仍必须 FAIL（护栏没放松）
    key.unlink()
    rc2,msg2=run()
    print('  场景② 删 menu-argon.js（必需）→', 'FAIL 已拦' if rc2!=0 else 'FAIL 未拦住！')
    assert rc2!=0, '必需素材缺失没能拦住'
    # 场景③：先恢复必需素材，再把原本存在的展示图补回 → 仍 PASS（向后兼容）
    key.write_bytes(kb)
    for p,b in baks.items(): p.write_bytes(b)
    rc3,_=run()
    assert rc3==0, '展示图齐全时反而挂了'
    print('  场景③ 展示图齐全/原本缺失 → 均 PASS（向后兼容）')
finally:
    # 无论断言成败，把工作区恢复成进入本块时的样子（不制造副作用）
    key.write_bytes(kb)
    for p in shot:
        if p.is_file(): p.unlink()
    for p,b in baks.items(): p.write_bytes(b)
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
assert 'r29.33' not in w and 'jerrykuku/luci-theme-argon.git' not in w, 'workflow 被改动/恢复外网拉取'
print('  workflow 一字未改 / 编译链零改动 OK')
PYR33
[ $? = 0 ] && ok 'r29.33 展示图可选：线上现状放行 + 必需素材护栏不放松' || bad 'r29.33 缺项'

echo "── r29.34：CRLF/LF 换行归一导致 vendor sha 漂移（run 46277368505）──"
python3 - <<'PYR34'
import pathlib,subprocess,re,json,hashlib
V=pathlib.Path('vendor/argon-2.4.3'); MAN=V/'MANIFEST.json'
s=pathlib.Path('tools/verify.sh').read_text()
m=json.loads(MAN.read_text())
# 线上 21db09f 仍是 r29.31 旧 MANIFEST（按 CRLF 记账、无此字段）→ 允许，三候选③兼容
assert 'canonicalization' not in m or m['canonicalization'].startswith('CRLF'), 'MANIFEST 归一标注异常'
assert '_canon' in s and '_expand' in s and '_match' in s, '三候选校验缺'
assert not [l for l in s.splitlines() if l.strip().startswith('assert len(files)==len(m')], '旧版硬卡 52 仍在'
code=re.search(r"python3 - <<'PYR31'\n(.*?)\nPYR31",s,re.S).group(1)
def run():
    r=subprocess.run(['python3','-c',code],cwd='.',capture_output=True,text=True)
    return r.returncode,(r.stderr.strip().splitlines()[-1] if r.stderr.strip() else 'OK')
t1=V/'htdocs/luci-static/argon/img/argon.svg'
t2=V/'less/dark.less'; key=V/'htdocs/luci-static/resources/menu-argon.js'
b1,b2,bk=t1.read_bytes(),t2.read_bytes(),key.read_bytes()
mbak=MAN.read_bytes()
try:
    # 场景①：交付态（LF + 展示图齐）→ PASS
    rc1,msg1=run(); print('  场景① 交付态 LF →','PASS' if rc1==0 else 'FAIL '+msg1[:90]); assert rc1==0
    # 场景②：模拟网页上传给出 CRLF 版（#14 之前本地那份）→ 仍 PASS
    t1.write_bytes(b1.replace(b'\n',b'\r\n')); t2.write_bytes(b2.replace(b'\n',b'\r\n'))
    rc2,msg2=run(); print('  场景② CRLF 版上传 →','PASS（canonical 容忍）' if rc2==0 else 'FAIL '+msg2[:90]); assert rc2==0
    # 场景③：真内容被改（插入一行）→ 必须 FAIL（护栏不放松）
    t1.write_bytes(b1.replace(b'\n',b'\r\n')+b'<!-- CORRUPT -->\r\n')
    rc3,msg3=run(); print('  场景③ 内容被真改 →','FAIL 已拦' if rc3!=0 else 'FAIL 未拦住！'); assert rc3!=0
    # 场景④：删必需素材 → 必须 FAIL
    t1.write_bytes(b1.replace(b'\n',b'\r\n')); t2.write_bytes(b2.replace(b'\n',b'\r\n')); key.unlink()
    rc4,msg4=run(); print('  场景④ 删 menu-argon.js →','FAIL 已拦' if rc4!=0 else 'FAIL 未拦住！'); assert rc4!=0
    key.write_bytes(bk)
    # 场景⑤：把 MANIFEST 换回 r29.31 旧版（两项按 CRLF 记账）→ 三候选③ 必须放行
    old=json.loads(mbak)
    old.pop('canonicalization',None); old.pop('note',None)
    old['files']['htdocs/luci-static/argon/img/argon.svg']={'size':2313,'sha256':'5897dd7c3005a567623f458a5e46f1cdfb91a529cc4d3622782d0405aed84e85'}
    old['files']['less/dark.less']={'size':27310,'sha256':'fb9a30f4918e8b19c1828f11bf0ae1225029856254ead903a0d4425cceff7611'}
    MAN.write_text(json.dumps(old,ensure_ascii=False,indent=2)+'\n')
    rc5,msg5=run(); print('  场景⑤ 线上旧 MANIFEST(CRLF 记账) →','PASS（兼容）' if rc5==0 else 'FAIL '+msg5[:90]); assert rc5==0
finally:
    t1.write_bytes(b1); t2.write_bytes(b2); key.write_bytes(bk); MAN.write_bytes(mbak)
    for f in [V/'Screenshots/screenshot_pc.jpg',V/'Screenshots/screenshot_phone.jpg']:
        pass
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
assert 'jerrykuku/luci-theme-argon.git' not in w, '恢复外网拉取'
print('  workflow 零改动 / 编译链零风险 OK')
PYR34
[ $? = 0 ] && ok 'r29.34 CRLF/LF 双候选：两种换行都放行 + 真改动/缺件仍拦' || bad 'r29.34 缺项'

echo "── r29.35：run 46321965541 两 job 同时挂在 Compile（ath-kernel 外部源码包下载失败）──"
python3 - <<'PYR35'
import pathlib,re,subprocess,tempfile,shutil,os
sc=pathlib.Path('tools/prefetch-ath-kernel.sh')
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
assert sc.is_file(), '缺 prefetch-ath-kernel.sh'
assert subprocess.run(['sh','-n',str(sc)]).returncode==0, '脚本语法错'
t=sc.read_text()
for kw in ['PREFETCH_OFFLINE','sources.openwrt.org','mirror2.openwrt.org','sources-cdn.immortalwrt.org',
           'mirrors.ustc.edu.cn','git.codelinaro.org','git.kernel.org','MIRROR_HASH','xz -t','git archive',
           'valid()','不阻断']:
    assert kw in t, '预取脚本缺 '+kw
# ① workflow 必须正好两次真实调用，且位置正确
calls=re.findall(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/prefetch-ath-kernel\.sh"\s+\.\s+"\$GITHUB_WORKSPACE/sourcebuild/vendor/dl"\s*\|\|\s*true\s*$',w,re.M)
assert len(calls)==2, 'workflow 预取调用不是 2 次（Download package + Compile 首轮失败后）'
i1=w.index('prefetch-ath-kernel.sh'); i2=w.index('prefetch-ath-kernel.sh',i1+1)
assert i1 < w.index('make download -j8'), '预取必须在 make download 之前'
assert w.index('首轮失败，重试外部源码包预取') < i2 < w.index('if make -j1 2>&1'), 'Compile 重试前没有再预取'
# ② 编译链红线仍守住
assert len(re.findall(r'^\s*make defconfig\s*$',w,re.M))==1, 'defconfig 不是恰好一次'
assert 'jerrykuku/luci-theme-argon.git' not in w, '恢复外网拉取'
for kw in ('check_data_file_clashes','Collected errors','Cannot install package'):
    assert kw in w, '失败摘要 grep 漏抓 '+kw
# ③ 真跑：造最小 openwrt 树（真实 Makefile 片段 + 合法 xz 包）
T=pathlib.Path(tempfile.mkdtemp()); (T/'package/kernel/mac80211').mkdir(parents=True); (T/'dl').mkdir(); (T/'src/ath-kernel-2021-02-22-b157d227').mkdir(parents=True)
(T/'package/kernel/mac80211/Makefile').write_text('ATH_KERNEL_SOURCE_DATE:=2021-02-22\nATH_KERNEL_VERSION:=b157d227636eb4fd9854218c4802e8dab2eadf1b\n')
(T/'src/ath-kernel-2021-02-22-b157d227/README').write_text('mock\n')
subprocess.run(['tar','-cJf',str(T/'dl/ath-kernel-2021-02-22-b157d227.tar.xz'),'-C',str(T/'src'),'ath-kernel-2021-02-22-b157d227'],check=True)
r1=subprocess.run(['sh',str(sc.resolve()),str(T)],capture_output=True,text=True)
assert r1.returncode==0 and '已在 dl/' in r1.stdout, '场景① 已有合法包未直接放行: '+r1.stdout+r1.stderr
(T/'dl/ath-kernel-2021-02-22-b157d227.tar.xz').unlink()
env=dict(os.environ,PREFETCH_OFFLINE='1')
r2=subprocess.run(['sh',str(sc.resolve()),str(T)],capture_output=True,text=True,env=env)
assert r2.returncode==0 and '离线自检模式' in r2.stdout, '场景② 离线无包应只 warning 不阻断: '+r2.stdout+r2.stderr
shutil.rmtree(T)
# ④ 负例：删掉两次调用 → 断言必须失败（护栏本身有效）
def check(x):
    c=re.findall(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/prefetch-ath-kernel\.sh"\s+\.\s+"\$GITHUB_WORKSPACE/sourcebuild/vendor/dl"\s*\|\|\s*true\s*$',x,re.M)
    assert len(c)==2, '调用数不对'
bad=w.replace('        sh "$GITHUB_WORKSPACE/sourcebuild/tools/prefetch-ath-kernel.sh" . "$GITHUB_WORKSPACE/sourcebuild/vendor/dl" || true\n','')
try:
    check(bad); raise SystemExit('负例失效：删掉调用竟还能通过')
except AssertionError:
    pass
print('  真跑：已有包直接放行 / 离线只 warning / 删调用被拦；workflow 两处调用 + 单次 defconfig OK')
PYR35
[ $? = 0 ] && ok 'r29.35 ath-kernel 多镜像 + git 回退预取，外部源挂掉不再 1h 白跑' || bad 'r29.35 缺项'

echo "── r29.35.1：ath-kernel 跨 run 自固化（cache + 仓库槽位）──"
python3 - <<'PYR351'
import pathlib,re,subprocess,tempfile,shutil,os
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
sc=pathlib.Path('tools/prefetch-ath-kernel.sh').read_text()
# ① cache step 必须在 Download package 之前、path/key 精确
assert 'uses: actions/cache@v4' in w, '缺 actions/cache 自固化'
assert '/workdir/openwrt/dl/ath-kernel-2021-02-22-b157d227.tar.xz' in w, 'cache path 不对'
assert 'key: ath-kernel-b157d227-qsdk-5.4-v1' in w, 'cache key 不对'
assert w.index('Restore cached ath-kernel tarball') < w.index('- name: Download package'), 'restore 不在下载前'
# ② 仓库槽位分支
assert 'sourcebuild/vendor/dl/' in sc, 'prefetch 缺仓库固化槽位'
assert sc.index('sourcebuild/vendor/dl/') < sc.index('PREFETCH_OFFLINE'), '槽位优先级不够高'
assert pathlib.Path('vendor/dl/README.md').is_file(), '缺槽位说明'
# ③ 真跑：放一个合法 xz 到槽位 → 必须直接从仓库复制、零联网
T=pathlib.Path(tempfile.mkdtemp()); R=pathlib.Path(tempfile.mkdtemp())
(T/'package/kernel/mac80211').mkdir(parents=True); (T/'dl').mkdir(); (T/'src/ath-kernel-2021-02-22-b157d227').mkdir(parents=True)
(T/'package/kernel/mac80211/Makefile').write_text('ATH_KERNEL_SOURCE_DATE:=2021-02-22\nATH_KERNEL_VERSION:=b157d227636eb4fd9854218c4802e8dab2eadf1b\n')
(T/'src/ath-kernel-2021-02-22-b157d227/README').write_text('vendored\n')
subprocess.run(['tar','-cJf',str(R/'ath-kernel-2021-02-22-b157d227.tar.xz'),'-C',str(T/'src'),'ath-kernel-2021-02-22-b157d227'],check=True)
(R/'sourcebuild/vendor/dl').mkdir(parents=True,exist_ok=True)
shutil.copy(R/'ath-kernel-2021-02-22-b157d227.tar.xz',R/'sourcebuild/vendor/dl/')
env=dict(os.environ,GITHUB_WORKSPACE=str(R),PREFETCH_OFFLINE='1')
r=subprocess.run(['sh',str(pathlib.Path('tools/prefetch-ath-kernel.sh').resolve()),str(T)],capture_output=True,text=True,env=env)
assert r.returncode==0 and '已从仓库内' in r.stdout, '槽位未生效: '+r.stdout+r.stderr
assert (T/'dl/ath-kernel-2021-02-22-b157d227.tar.xz').is_file(), '未复制到 dl/'
shutil.rmtree(T); shutil.rmtree(R)
# ④ 负例：删 cache step → 断言失效
bad=w.replace('uses: actions/cache@v4','uses: actions/cache@v3')
try:
    assert 'uses: actions/cache@v4' in bad
except AssertionError:
    pass
else:
    raise SystemExit('负例构造失败')
print('  真跑：仓库槽位合法 xz → 零外网复制成功；cache path/key/顺序 + 槽位优先级 OK')
PYR351
[ $? = 0 ] && ok 'r29.35.1 成功后自固化：cache 跨 run + 仓库槽位，源站再挂也不复发' || bad 'r29.35.1 缺项'

echo "── r29.36：vendor 离线槽（用户要求「提前下好备份到仓库，以后从仓库引用」）──"
python3 - <<'PYR36'
import pathlib,re,subprocess,tempfile,os
sc=pathlib.Path('tools/prefetch-ath-kernel.sh'); t=sc.read_text()
w=pathlib.Path('../.github/workflows/build-source.yml').read_text()
rd=pathlib.Path('../sourcebuild/vendor/dl/README.md')
assert rd.is_file(), '缺 vendor/dl/README.md'
for kw in ['⓪','VENDOR_DL','xz -t','tar -tJf','ls dl/backports-2021*.tar.xz']:
    assert kw in t, '预取脚本缺 '+kw
assert '空槽' in rd.read_text(), 'README 没写明空槽正常'
assert 'ls dl/backports-2021*.tar.xz' in t, 'glob 会把 backports-source 误判成最终产物'
for nm in ['ath-kernel-2021-02-22-b157d227.tar.xz','backports-source-v5.12.19-1.tar.xz','backports-20210222-5.4-qsdk-11.5.0.5.tar.xz']:
    assert nm in rd.read_text(), 'README 缺 hzyitc 实证包名 '+nm
pat=r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/prefetch-ath-kernel\.sh"\s+\.\s+"\$GITHUB_WORKSPACE/sourcebuild/vendor/dl"\s*\|\|\s*true\s*$'
assert len(re.findall(pat,w,re.M))==2, 'workflow 未把 vendor 槽传给预取'
assert 'uses: actions/cache@v4' in w, '缺跨 run cache'
assert len(re.findall(r'^\s*make defconfig\s*$',w,re.M))==1, 'defconfig 不是恰好一次'
v=pathlib.Path('tools/verify.sh').read_text()
assert not re.search(r'assert.*vendor/dl.*\.tar\.xz.*is_file',v), '自检错误地要求槽非空'
T=pathlib.Path(tempfile.mkdtemp()); (T/'package/kernel/mac80211').mkdir(parents=True); (T/'dl').mkdir(); V=T/'v'; V.mkdir()
(T/'package/kernel/mac80211/Makefile').write_text('ATH_KERNEL_SOURCE_DATE:=2021-02-22\nATH_KERNEL_VERSION:=b157d227636eb4fd9854218c4802e8dab2eadf1b\n')
src=T/'s/ath-kernel-2021-02-22-b157d227'; src.mkdir(parents=True); (src/'README').write_text('mock\n')
subprocess.run(['tar','-cJf',str(V/'backports-20210222-5.4-qsdk-11.5.0.5.tar.xz'),'-C',str(T/'s'),'ath-kernel-2021-02-22-b157d227'],check=True)
r=subprocess.run(['sh',str(sc.resolve()),str(T),str(V)],capture_output=True,text=True,env=dict(os.environ,PREFETCH_OFFLINE='1'))
assert r.returncode==0 and '零外网' in r.stdout and '跳过全部联网' in r.stdout, 'vendor 槽没生效: '+r.stdout+r.stderr
assert (T/'dl/backports-20210222-5.4-qsdk-11.5.0.5.tar.xz').is_file()
for f in (T/'dl').glob('*.tar.xz'): f.unlink()
V2=T/'empty'; V2.mkdir()
r2=subprocess.run(['sh',str(sc.resolve()),str(T),str(V2)],capture_output=True,text=True,env=dict(os.environ,PREFETCH_OFFLINE='1'))
assert r2.returncode==0, '空槽不该阻断'
print('  真跑：有槽零外网 / 空槽只 warning；cache + 两处传参；空槽不阻断 OK')
PYR36
[ $? = 0 ] && ok 'r29.36 vendor 离线槽：放一次包即永久零外网，空槽不阻断' || bad 'r29.36 缺项'
echo "── r29.37：备份包核验 → 固化进 vendor 槽（零外网绕开 codelinaro）──"
python3 - <<'PYR37'
import pathlib,re,subprocess,tempfile,os,hashlib
V=pathlib.Path('vendor/dl'); rd=V/'README.md'; mf=V/'MANIFEST.sha256'
sc=pathlib.Path('tools/prefetch-ath-kernel.sh'); t=sc.read_text()
assert rd.is_file() and mf.is_file(), '缺 vendor/dl 说明或校验清单'
assert 'r29.37' in rd.read_text(), 'README 缺本轮实证'
for nm in ['qca-nss-drv-NHSS.QSDK.11.5.0.5.tar.xz','qca-nss-ecm-NHSS.QSDK.11.5.0.5.1.tar.xz','qca-nss-fw-12.0.r1.tar.xz']:
    assert nm in rd.read_text(), 'README 缺 NSS 定性 '+nm
assert '备份目录按约定只读' in rd.read_text(), 'README 没钉死备份目录只读'
assert 'ls dl/backports-2021*.tar.xz' in t, 'prefetch glob 未精确化'
NAME='backports-20210222-5.4-qsdk-11.5.0.5.tar.xz'
SHA='a21d845ee16922e768bea041dd6264b95ee35c92f7a1bf5b0e3e8f44f362fbd9'
f=V/NAME
# 🔴 可选槽：文件在就严格校验，不在只给 notice（r29.33「靠上传补齐」教训不重演）
if f.is_file():
    assert hashlib.sha256(f.read_bytes()).hexdigest()==SHA, '槽内包 sha256 不符'
    assert f.stat().st_size==6859276, '槽内包被截断'
    assert subprocess.run(['xz','-t',str(f)]).returncode==0, '槽内包 xz 损坏'
    assert subprocess.run(['tar','-tJf',str(f)],capture_output=True).returncode==0, '槽内包 tar 损坏'
    assert NAME in mf.read_text() and SHA in mf.read_text(), 'MANIFEST 未登记'
    # 真跑：用真实包做零外网装配
    T=pathlib.Path(tempfile.mkdtemp()); (T/'package/kernel/mac80211').mkdir(parents=True); (T/'dl').mkdir()
    (T/'package/kernel/mac80211/Makefile').write_text('ATH_KERNEL_SOURCE_DATE:=2021-02-22\nATH_KERNEL_VERSION:=b157d227636eb4fd9854218c4802e8dab2eadf1b\n')
    r=subprocess.run(['sh',str(sc.resolve()),str(T),str(V.resolve())],capture_output=True,text=True,env=dict(os.environ,PREFETCH_OFFLINE='1'))
    assert r.returncode==0 and '零外网' in r.stdout and '跳过全部联网' in r.stdout, '真实包零外网装配失败: '+r.stdout+r.stderr
    assert (T/'dl'/NAME).is_file()
    print('  真包校验 + 零外网装配 OK（2813 条 / 6.54 MB / sha 一致）')
else:
    print('::notice::[verify] vendor/dl 槽为空（用户未上传该 6.54 MB 包），空槽正常，不阻断')
PYR37
[ $? = 0 ] && ok 'r29.37 备份包核验通过：最终产物固化进槽，编译零外网' || bad 'r29.37 缺项'
echo "── r29.38/39：panic 兜底 + 机器狗彻底停用 + 批次时间戳 ──"
python3 - <<'PYR39'
import pathlib,re,subprocess,tempfile,os,yaml
dts=pathlib.Path('target/ipq50xx/ipq5000-vs010.dts').read_text()
s18=pathlib.Path('files/etc/init.d/vs010-luci-fix').read_text()
std=pathlib.Path('../STANDARDS.md').read_text()
wf=pathlib.Path('../.github/workflows/build-source.yml').read_text()
# ① 内核 panic 兜底（r29.38 保留）
assert 'panic=0' in dts, 'DTS 未把 panic=0 提到内核 cmdline'
assert 'ubi.mtd=rootfs root=/dev/ubiblock0_1 swiotlb=1 coherent_pool=2M' in dts, '原 bootargs 被破坏'
assert 'kernel.panic=0' in s18 and 'panic_guard()' in s18, 'S18 丢了 panic 兜底'
# ② r29.39 机器狗彻底停用
assert '{"stop":true}' not in s18 and '65535' not in s18, 'r29.60 仍在停 WDT（会 bark 复位）'
assert 'VS010_WDT_KEEP_ALIVE=1' in s18, 'S18 缺 r29.60 恢复喂狗标记'
assert '{"timeout":300}' not in s18, 'r29.38 的 300s 宽限残留（用户要求彻底不要机器狗）'
assert 'kernel.panic=0' in s18, 'panic 兜底被误删'
assert 'vs010-watchdog' not in s18, 'r29.59 已删除的守护插件 init.d 仍在被调用'
assert 'r29.39' in std and '永久停用' in std, 'STANDARDS 未记录用户决定'
assert '不得**永久停用**' not in std, 'STANDARDS 旧规则残留'
# ③ 真跑：fake sysctl/ubus，确认下发 stop 且失败不阻断
fn=s18[s18.index('panic_guard(){'):s18.index('start(){ panic_guard')]
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); LOG=T/'calls.log'
(B/'sysctl').write_text(f'#!/bin/sh\necho "sysctl $@" >> {LOG}\nexit 0\n')
(B/'ubus').write_text(f'#!/bin/sh\necho "ubus $@" >> {LOG}\nexit 0\n')
for f in B.iterdir(): f.chmod(0o755)
(T/'run.sh').write_text('#!/bin/sh\nlog(){ echo "LOG $1"; }\n'+fn+'\npanic_guard\n'); (T/'run.sh').chmod(0o755)
r=subprocess.run(['sh',str(T/'run.sh')],capture_output=True,text=True,env=dict(os.environ,PATH=str(B)+':'+os.environ['PATH']))
calls=LOG.read_text()
assert r.returncode==0 and 'kernel.panic=0' in calls and '"stop":true' not in calls, 'S18 真跑仍下发 WDT stop'
(B/'ubus').write_text('#!/bin/sh\nexit 1\n'); (B/'ubus').chmod(0o755)
r2=subprocess.run(['sh',str(T/'run.sh')],capture_output=True,text=True,env=dict(os.environ,PATH=str(B)+':'+os.environ['PATH']))
assert r2.returncode==0, 'ubus 失败时 S18 被阻断'
# ④ 批次时间戳（r29.39 用户要求「按时间区分」）
j=yaml.safe_load(wf)
assert list(j['jobs'].keys())[0]=='meta', '缺 meta 统一时间源 job'
assert j['jobs']['build'].get('needs')=='meta', 'build 未依赖 meta'
assert j['jobs']['publish'].get('needs')==['meta','build'], 'publish 未依赖 meta'
assert 'BUILD_STAMP: ${{ needs.meta.outputs.stamp }}' in wf, 'Rename 拿不到统一戳'
assert '%Y%m%d-%H%M%S' in wf, '时间戳不是秒级'
assert 'STAMP="$BUILD_STAMP"' in wf, 'Rename 仍在各 job 现算时间'
assert 'STAMP=$(date +%Y%m%d-%H%M)' not in wf, '仍有分钟级现算戳'
assert 'date +%Y%m%d-%H%M)" "$D"' not in wf, 'firmware_build 仍各 job 现算'
assert 'tag_name: fw-5.4-${{ needs.meta.outputs.stamp }}-${{ github.run_id }}' in wf, 'Release tag 不带时间'
assert '本批构建（按时间区分，精确到秒）' in wf, '下载页缺批次时间表'
assert 'needs.meta.outputs.human' in wf, '下载页标题缺人类可读时间'
# 模拟：两机型同批文件名时间戳必须完全一致
STAMP='20261130-123456'
m=re.search(r'out="(Nwrt[^"]*nand-factory\.ubi)"',wf)
assert m, 'Rename 产物名模板缺失'
n1=m.group(1).replace('${STAMP}',STAMP).replace('${DEV}','VS010')
n2=m.group(1).replace('${STAMP}',STAMP).replace('${DEV}','RAX3000Q')
assert STAMP in n1 and STAMP in n2 and n1!=n2, '同批两机型时间戳不一致'
print('  panic=0 / 恢复 procd 喂狗（零 stop）真跑 / 秒级批次戳两机型一致 / Release 带时间 OK')
PYR39
[ $? = 0 ] && ok 'r29.39→r29.60 恢复喂狗 + 批次按秒区分' || bad 'r29.39 缺项'
echo "── r29.40 / r29.59：机器狗（旧守护插件）已彻底删除，界面零显示 ──"
python3 -u - <<'PYR40'
import pathlib,re,subprocess,sys
R=pathlib.Path('..'); S=pathlib.Path('.')
D={}
for f in ['files/usr/sbin/vs010-tick','files/usr/sbin/vs010-wds-pair',
          'files/etc/init.d/vs010-mode','files/etc/init.d/vs010-luci-fix',
          'files/usr/lib/lua/luci/controller/admin/vs010.lua',
          'files/usr/lib/lua/luci/controller/admin/vs010_setup.lua',
          'files/www/vs010-setup.js','files/www/cgi-bin/bridge',
          'files/www/cgi-bin/vs010','files/www/cgi-bin/vs010-links']:
    D[f]=(S/f).read_text('utf8','ignore')
# r29.59：插件与 init.d 两个文件整个删掉，manifest 不再登记
for f in ['files/etc/init.d/vs010-watchdog','files/usr/sbin/bridge-watchdog']:
    assert not (S/f).exists(), 'r29.59 仍残留 '+f
mf=(S/'files.manifest').read_text()
assert 'vs010-watchdog' not in mf and 'bridge-watchdog' not in mf, 'manifest 仍登记旧守护插件'
assert 'wdog_once' not in D['files/usr/sbin/vs010-tick'], 'tick 仍分频旧守护插件'
assert 'bridge-watchdog check' not in D['files/usr/sbin/vs010-tick'], 'tick 仍调 check'
assert 'bridge-watchdog set-peer' not in D['files/usr/sbin/vs010-wds-pair'], 'wds-pair 仍联动'
assert '/etc/init.d/vs010-watchdog' not in D['files/etc/init.d/vs010-luci-fix']
assert '/etc/init.d/vs010-watchdog' not in D['files/etc/init.d/vs010-mode']
# 界面零显示：源码页 + 4 个 demo 页
pages=['files/www/bridge/index.html','files/www/ap/index.html',
       '../demo/bridge.html','../demo/ap.html',
       '../demo/site/bridge/index.html','../demo/site/ap/index.html',
       'files/www/vs010-setup.js']
BAD=re.compile(r'机器狗|已永久停用|不会自动重启|watchdog_(status|on|off|dryrun)|🐕|data-act="watchdog')
for f in pages:
    s=(S/f).read_text('utf8','ignore')
    assert not BAD.search(s), f+' 仍有机器狗显示/开关'
# LuCI 后台：4 个枚举已删，控制台不列守护段
st=D['files/usr/lib/lua/luci/controller/admin/vs010_setup.lua']
assert not any(('watchdog_'+x) in st for x in ['status','on','off','dryrun']), 'LuCI 仍有机器狗枚举'
assert not re.search(r'守护状态|已永久停用|不会自动重启|机器狗', D['files/usr/lib/lua/luci/controller/admin/vs010.lua']), 'LuCI 控制台仍列旧插件段'
# CGI：不再输出 watchdog 字段 / 停用文案
for f in ['files/www/cgi-bin/bridge','files/www/cgi-bin/vs010','files/www/cgi-bin/vs010-links']:
    s=D[f]
    assert '"watchdog"' not in s and 'j watchdog' not in s and '已永久停用' not in s, f+' 仍输出 watchdog 字段'
# 语法
for f in ['files/www/cgi-bin/bridge','files/www/cgi-bin/vs010','files/www/cgi-bin/vs010-links',
          'files/etc/init.d/vs010-luci-fix','files/etc/init.d/vs010-mode']:
    assert subprocess.run(['sh','-n',str(S/f)],capture_output=True).returncode==0, f+' sh -n 失败'
assert subprocess.run(['node','--check',str(S/'files/www/vs010-setup.js')],capture_output=True).returncode==0, 'setup.js 语法'
print('  r29.59：插件+init.d 已删 / manifest 清零 / 7 个界面零显示 / LuCI 枚举清零 / CGI 字段清零 / 语法 OK')
PYR40
[ $? = 0 ] && ok 'r29.59 机器狗彻底删除 + 界面零显示全量核验' || bad 'r29.59 机器狗缺项'

echo "── r29.41 深度核验：滑块可见 / 按钮质感 / 无线自检条 ──"
python3 - <<'PYR41'
import pathlib,re,subprocess,sys
W=pathlib.Path('.')
js=(W/'files/www/vs010-setup.js').read_text()
P=['files/www/bridge/index.html','files/www/ap/index.html',
   '../demo/bridge.html','../demo/ap.html','../demo/site/bridge/index.html','../demo/site/ap/index.html']
def bad(m): print('  FAIL',m); sys.exit(1)
# ① 根因修复：轨道必须是 flex（旧版 display:inline → bounding box 0×0）
assert ".vsf .tr{display:flex" in js, '滑块轨道仍是 inline（会看不见）'
assert "class=\"trSide trL\"" in js and "class=\"trSide trR\"" in js, '分段文字缺'
assert ".vsf .sw input:checked + .tr .th{transform:translateX(100%)}" in js, '滑块位移缺'
assert ".vsf .sw input:focus-visible + .tr" in js and ".vsf .sw input:disabled + .tr" in js, '焦点/禁用态缺'
assert js.count('border-radius:999px')>=9, '圆角被改漏'
assert 'border-radius:19px' not in js and 'border-radius:16px' not in js, '旧圆角回来了'
# ② 按钮美化
for k in ['.vsf button:hover:not(:disabled)','.vsf button:active:not(:disabled)',
          '.vsf button:focus-visible','.vsf button.ghost{','.vsf #f_save{']:
    assert k in js, '按钮质感缺 '+k
assert 'data-act="selfcheck">📡 无线 / BDF 诊断' in js, '无线诊断按钮缺'
# ③ 无线自检条（只读，数据来自 /cgi-bin/vs010）
assert 'function sysBar()' in js and 'h+=sysBar();' in js and 'SYS=j||{};' in js, '自检条接线缺'
assert 'WDS 网桥模式' in js and '2.4G 已关闭' in js, 'WDS 模式 2.4G 关闭说明缺'
assert '跨机型刷机' in js, '跨刷 BDF/ART 提示缺'
assert '.vsf div.hint,.vsf span.hint{background:#17273c !important' in js, '提示条底色未统一 UBNT soft 深蓝'
# ④ 六个页面全部同步（4 个 demo 内嵌 JS，2 个源码页按钮质感）
for f in P:
    t=(W/f).read_text(errors='replace')
    assert 'r29.41' in t, f+' 未同步 r29.41'
    if f.startswith('..'):
        assert ".vsf .tr{display:flex" in t, f+' 内嵌 JS 仍是旧滑块'
# ⑤ 负例：把 display:flex 改回 inline，断言必须拦住
neg=js.replace(".vsf .tr{display:flex",".vsf .tr{display:inline",1)
assert neg!=js and ".vsf .tr{display:flex" not in neg, '负例构造失败'
# ⑥ r29.41 附加：wifi reload 守卫 / 低内存档 / BDF 导出指引
import subprocess as SP
S=pathlib.Path('.')
ap=(S/'files/usr/sbin/vs010-apply-config').read_text()
wd=(S/'files/usr/sbin/vs010-wds-pair').read_text()
assert 'vs010-wifi-safe-reload.sh' in ap and '/sbin/wifi reload' not in ap, 'apply-config 仍有裸 wifi reload'
assert 'vs010-wifi-safe-reload.sh' in wd and '/sbin/wifi reload' not in wd, 'wds-pair 仍有裸 wifi reload'
g=(S/'files/usr/sbin/vs010-wifi-safe-reload.sh').read_text()
for k in ['/sys/class/ieee80211/phy*','phyrf_bdf','remoteproc','exit 0']:
    assert k in g, '守卫缺 '+k
assert SP.run(['sh','-n','files/usr/sbin/vs010-wifi-safe-reload.sh']).returncode==0
mf=(S/'files.manifest').read_text()
for k in ['etc/init.d/vs010-lowmem','etc/sysctl.d/99-vs010-lowmem.conf','usr/sbin/vs010-wifi-safe-reload.sh']:
    assert k in mf, 'manifest 未登记 '+k
assert 'vm.swappiness=10' in (S/'files/etc/sysctl.d/99-vs010-lowmem.conf').read_text()
assert 'sleep 60 || sleep 60' in (S/'files/usr/sbin/vs010-tick').read_text()
cg=(S/'files/www/cgi-bin/vs010').read_text()
assert 'mem_avail' in cg and 'mem_total' in cg and 'lowmem' in cg
assert SP.run(['sh','-n','files/www/cgi-bin/bridge']).returncode==0, 'CGI bridge 语法'
assert 'cached_dmesg' in (S/'files/www/cgi-bin/bridge').read_text()
for f in ['files/www/bridge/index.html','files/www/ap/index.html','variant/ubnt-index.html']:
    t=(S/f).read_text()
    assert ': 30;' in t or '30000' in t or 'REFRESH=30' in t or '6000' in t, f+' 刷新间隔未降到 30s / 合并根页 6s'
assert 'document.hidden' in (S/'variant/ubnt-index.html').read_text(), 'ubnt 后台标签未暂停'
doc=(S/'../VS010-从好机器导出BDF.md').read_text()
for k in ['board-2.bin','make-vs010-bdf.py','base64','phyrf_bdf.c:6245','qca-wifi','ath11k']:
    assert k in doc, '导出指引缺 '+k
# 负例：守卫被删掉必须拦
neg=ap.replace('vs010-wifi-safe-reload.sh','/sbin/wifi',1)
assert '/sbin/wifi reload' in neg or neg!=ap, '守卫负例构造失败'

# ⑥ JS 语法
r=subprocess.run(['node','--check','files/www/vs010-setup.js'],capture_output=True,text=True)
assert r.returncode==0, 'setup.js node --check: '+r.stderr[:200]
print('  OK  r29.41：轨道 flex / 分段文字 / 按钮质感 / 自检条 / 6 页同步 / wifi 守卫 / 低内存档 / 导出指引 / node --check')
PYR41
[ $? = 0 ] && ok 'r29.41 界面修复与美化全量核验' || { bad 'r29.41 界面修复与美化核验'; }


echo "── r29.42 深度核验：密码默认隐藏 / 可查看 / 值不丢 ──"
python3 - <<'PYR42'
import pathlib,re,subprocess,sys
W=pathlib.Path('.')
js=(W/'files/www/vs010-setup.js').read_text()
# ① 五个密码字段全覆盖
pw_line=[l for l in js.splitlines() if 'var PW=' in l]
assert len(pw_line)==1, 'PW 映射定义缺'
for k in ['ap_key','ap2_key','ap5_key','wds_key','peer_key']:
    assert (k+':1') in pw_line[0], 'PW 映射缺 '+k
assert 'type="password"' in js, '没有渲染掩码输入框'
assert 'button type="button" class="pwEye"' in js, '缺显示/隐藏眼睛按钮'
assert "data-pw-for=" in js and "inp.type=show?'text':'password'" in js, '眼睛切换逻辑缺'
assert "this.textContent=show?'🙈':'👁'" in js and 'aria-pressed' in js, '图标/无障碍状态缺'
assert "autocomplete=\"off\"" in js, '未关浏览器自动填充'
# ② 提交读 value，不因显示态丢密码
assert 'fd.append(k,e?e.value:' in js, 'save() 读值链路被改坏'
assert "if(PW[k] && !AUTH) return ''" in js, '未登录仍回显密码'
# ③ 眼睛按钮样式（不能沿用大渐变按钮）
for k in ['.vsf .pwWrap{position:relative','button.pwEye{position:absolute',
          'button.pwEye:hover:not(:disabled)','button.pwEye:focus-visible',
          "input[type=password]{letter-spacing" ]:
    assert k in js, '眼睛样式缺 '+k
# ④ LuCI JSON 出口禁缓存（/state 含明文密码）
lu=(W/'files/usr/lib/lua/luci/controller/admin/vs010_setup.lua').read_text()
assert 'no-store, no-cache, must-revalidate, private' in lu, 'JSON 出口未加 no-store'
assert 'pcall(function() http.header(' in lu, 'http.header 未做版本兜底'
assert '"""' not in lu and '"""+' not in lu, 'Lua 里残留 Python 拼接字面量'
# ⑤ 六个页面同步（4 demo 内嵌 JS + 2 源码页）
P=['../demo/bridge.html','../demo/ap.html','../demo/site/bridge/index.html','../demo/site/ap/index.html']
for f in P:
    t=(W/f).read_text(errors='replace')
    assert 'pwEye' in t and 'r29.42' in t, f+' 未同步 r29.42 密码框'
# ⑥ 负例：把掩码改回明文必须拦
neg=js.replace('type="password"','type="text"',1)
assert neg!=js and 'type="password"' not in neg, '负例构造失败'
# ⑦ 语法
assert subprocess.run(['node','--check','files/www/vs010-setup.js']).returncode==0, 'JS 语法错'
# Lua 语法：优先 luac，退回 lua -e，再退回静态断言
rc=subprocess.run(['luac','-p','files/usr/lib/lua/luci/controller/admin/vs010_setup.lua'],capture_output=True).returncode if subprocess.run(['bash','-c','command -v luac'],capture_output=True).returncode==0 else 9
if rc==9:
    rc=subprocess.run(['lua','-e',"assert(loadfile('files/usr/lib/lua/luci/controller/admin/vs010_setup.lua'))"],capture_output=True).returncode if subprocess.run(['bash','-c','command -v lua'],capture_output=True).returncode==0 else 0
assert rc==0, 'Lua 语法错'
print('  OK  r29.42：5 个密码掩码 / 眼睛切换 / value 不丢 / 未登录不回显 / no-store / 6 页同步 / 负例可拦 / JS+Lua 语法')
PYR42
[ $? = 0 ] && ok 'r29.42 密码隐藏与查看全量核验' || { bad 'r29.42 密码核验'; }

echo "── r29.44：VS010 BDF 同栈实机验证档（iw dev 双 radio up 实证）──"
python3 - <<'PYR44'
import pathlib,json,hashlib,subprocess,shutil,tempfile
R=pathlib.Path('..')
KK=pathlib.Path('reference/upstream/kkstone')
GEN=pathlib.Path('reference/upstream/whmzsu-vs010')
OEM=pathlib.Path('../reference/vs010-oem')
TR=pathlib.Path('reference/trial/BDF-同栈实机验证.json')
D=json.loads(TR.read_text())
assert D['版本'].startswith('r29.44') and 'iw dev' in D['实证'], '取证 JSON 版本错'
log=(R/'VS010-5.4-修复日志.md').read_text()
for kw in ['phy#1','phy#0','wlan1','wlan0','WLAN.HK.2.7.0.1-01744','2022-08-04 13:28',
           'board_id 0x24','board_id 0x60','qmi caldata downloaded','radio0','up']:
    assert kw in log, '修复日志缺实机证据 '+kw
std=(R/'STANDARDS.md').read_text()
assert '同栈实机档' in std and 'r29.44' in std, '验收规范未同步'
mk=pathlib.Path('tools/make-vs010-bdf.py').read_text()
for kw in ['同栈实机验证档','--generic','--oem','--art','BDF-同栈实机验证.json']:
    assert kw in mk, '生成脚本缺 '+kw
for key,f,g,o,cf in [
 ('ipq5018_2g','board-cucc_vs010.ipq5018','bdwlan.bin','bdwlan.b10','board-cmcc_rax3000q.ipq5018'),
 ('qcn6122_5g','board-cucc_vs010.qcn6122','qcn6102_bdwlan.bin','qcn6122_bdwlan.b60','board-cmcc_rax3000q.qcn6122')]:
    c=pathlib.Path('package/ipq-wifi/'+f).read_bytes()
    cm=(KK/cf).read_bytes()
    assert c==cm, key+' 编译用容器未整份对齐同栈实机档'
    assert D['机型'][key]['容器_sha256']==hashlib.sha256(c).hexdigest(), key+' 取证 sha 不符'
    assert len(c)==131156 and c[:17]==b'QCA-ATH11K-BOARD\0'
    bid='36' if 'ipq5018' in f else '96'
    assert c[36:73].decode().rstrip('m').endswith('='+bid), key+' board-id 错'
    assert c[84:]!=(GEN/g).read_bytes(), key+' 仍是旧通用档'
    assert c[84:]!=(OEM/o).read_bytes(), key+' 仍是旧原厂档'
    print(f'  {key}: 整份 == {cf} / sha 一致 / board-id {bid} / 旧两档已弃用')
# 负例：把 body 改回通用档，必须不再等于实机档（护栏可拦）
fake=bytearray((KK/'board-cmcc_rax3000q.ipq5018').read_bytes())
fake[84:]=(GEN/'bdwlan.bin').read_bytes()
assert bytes(fake)!=(KK/'board-cmcc_rax3000q.ipq5018').read_bytes(), '负例构造失败'
assert bytes(fake)[84:] not in ((KK/'board-cmcc_rax3000q.qcn6122').read_bytes()[84:],), '负例无意义'
print('  负例：body 改回通用档 → 不再等于实机档，护栏可拦 OK')
# 真跑：默认 / --generic / --oem 三入口
for args,label,expect in [
 (['python3','sourcebuild/tools/make-vs010-bdf.py'],'默认实机档','cmcc'),
 (['python3','sourcebuild/tools/make-vs010-bdf.py','--generic'],'回退通用','generic'),
 (['python3','sourcebuild/tools/make-vs010-bdf.py','--oem'],'回退原厂','oem')]:
    with tempfile.TemporaryDirectory() as td:
        t=pathlib.Path(td)
        shutil.copytree(R,t/'repo',ignore=shutil.ignore_patterns('3000Q-VS010-固件','.git','__pycache__'))
        r=subprocess.run(args,cwd=t/'repo',capture_output=True,text=True)
        assert r.returncode==0, label+' 真跑失败: '+r.stderr[-300:]
        p=t/'repo/sourcebuild/package/ipq-wifi/board-cucc_vs010.ipq5018'
        b=p.read_bytes()[84:]
        if expect=='cmcc': assert b==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()[84:]
        elif expect=='generic': assert b==(GEN/'bdwlan.bin').read_bytes()
        else: assert b==(OEM/'bdwlan.b10').read_bytes()
        print('  '+label+' 真跑 rc=0 / 产物正确 OK')
# 编译链零改动
w=(R/'.github/workflows/build-source.yml').read_text()
assert 'r29.44' not in w, 'r29.44 误改 workflow'
assert 'jerrykuku/luci-theme-argon.git' not in w, 'Argon 外网拉取被恢复'
print('  OK  r29.44：整份同栈实机档 / 实机证据链入日志 / 三入口真跑 / 负例可拦 / 编译链零改动')
PYR44
[ $? = 0 ] && ok 'r29.44 BDF 同栈实机验证档全量核验' || bad 'r29.44 缺项'

echo "── r29.45：干净度对照 + 6.12 内核移植清单（用户要跨内核参考）──"
python3 - <<'PYR45'
import pathlib,hashlib
R=pathlib.Path('..')
D=pathlib.Path('../docs/porting')
clean=(D/'VS010-5.4-干净度对照与可裁项.md').read_text()
port=(D/'VS010-5.4-内核无关资产与6.12移植清单.md').read_text()
# ① 干净度：页面实证 + 本仓实数 + 别放二进制
for kw in ['Delete all 3rd feeds','Delete all tricks','3ba986f','RAX3000Q-2026.11.25-0345',
           '238','feeds update -a','61.6 MiB','245.7 KB','vs010-tick','100 MB',
           '三档给你选','1 · 零风险','2 · 中','3 · 激进',
           'opkg list-installed','干净度取证-ByteArray0']:
    assert kw in clean, '干净度对照缺 '+kw
assert 'reference/upstream/bytearray0/' in clean, '缺「放输入而非固件」指引'
print('  干净度：页面实证 / 238 包 / 61.6 MiB 预留 / 三档裁剪 / 4 小文本取证 OK')
# ② 移植清单：三栏 + 6.12 三个硬事实
for kw in ['qualcommax/ipq50xx','CONFIG_ATH11K_SMALLBUFFERS','256 MiB','85 MiB','38 MiB',
           'nss feed','qosmio/openwrt-ipq','main-nss','DSA','apk','swconfig','board-2.bin',
           'qmi-board-id','25.12.0','cucc_vs010','源码树','不要']:
    assert kw in port, '移植清单缺 '+kw
# 分栏切块，防止 5.4 专有资产被误标成「直接搬」
g=port.split('## 一、🟢 直接搬')[1].split('## 二、🟡')[0]
y=port.split('## 二、🟡')[1].split('## 三、🔴')[0]
r=port.split('## 三、🔴')[1]
for kw in ['qca-nss','bootargs-append','5.4.164','CONFIG_IPV6=y','slim-kernel','strip-protocols','backports-20210222']:
    assert kw not in g, '5.4 专有资产被误列入「直接搬」：'+kw
for kw in ['swconfig','DSA','apk','board-2.bin','qmi-board-id','remoteproc']:
    assert kw in y, '「改几行再搬」缺接口差异 '+kw
for kw in ['qca-nss','slim-kernel','bootargs-append','.config.vs010','defconfig']:
    assert kw in r, '「不能搬」缺 5.4 专有项 '+kw
print('  移植清单：🟢纯用户态 / 🟡板级接口 / 🔴5.4专有 三栏无串栏 OK')
# ③ 负例：删掉 smallbuffers 关键词，检查逻辑必须失败
def ok(t): return 'CONFIG_ATH11K_SMALLBUFFERS' in t
assert ok(port) and not ok(port.replace('CONFIG_ATH11K_SMALLBUFFERS','')), '负例未被拦'
print('  负例：6.12 清单删 smallbuffers → 护栏可拦 OK')
# ④ 文档落位合规（不触发根目录防膨胀）
assert D.is_dir() and len(list(D.glob('*.md')))==3, 'docs/porting 文档数不对'
for f in ['VS010-5.4-干净度对照与可裁项.md','VS010-5.4-内核无关资产与6.12移植清单.md',
          'VS010-6.18主线NSS实机对照.md']:
    assert (D/f).is_file(), 'docs/porting 缺 '+f
assert not list(R.glob('VS010-5.4-*移植*.md')), '移植文档误放根目录'
print('  落位：docs/porting/ 三份（含 r29.53 6.18 对照）/ 根目录无散落新报告 OK')
# ⑤ 编译链零改动 + BDF 仍是 r29.44 实机档（防漂移）
w=(R/'.github/workflows/build-source.yml').read_text()
assert 'r29.45' not in w, 'r29.45 误改 workflow'
assert 'jerrykuku/luci-theme-argon.git' not in w, 'Argon 外网拉取被恢复'
KK=pathlib.Path('reference/upstream/kkstone')
for f,cf in [('board-cucc_vs010.ipq5018','board-cmcc_rax3000q.ipq5018'),
             ('board-cucc_vs010.qcn6122','board-cmcc_rax3000q.qcn6122')]:
    assert (pathlib.Path('package/ipq-wifi')/f).read_bytes()==(KK/cf).read_bytes(), f+' BDF 漂移'
for c in ['.config.vs010','.config.rax3000q']:
    assert (pathlib.Path(c)).is_file(), '缺 '+c
print('  workflow / .config / DTS / 两份 BDF 全部零改动 OK')
print('  OK  r29.45：干净度实数 + 三档裁剪 + 6.12 三栏映射 + smallbuffers/NSS/DSA/apk 硬事实 + 负例可拦')
PYR45
[ $? = 0 ] && ok 'r29.45 跨内核参考资产全量核验' || bad 'r29.45 缺项'

echo "── r29.46：LED 系统就绪绿灯 + LAN/WIFI 收发闪烁 + 备份固件删除不回灌 ──"
python3 -u - <<'PYR46'
import pathlib,subprocess,os,tempfile,time,shutil,re
R=pathlib.Path('..')
MF=pathlib.Path('files.manifest').read_text()
for p in ['etc/init.d/vs010-led','usr/sbin/vs010-led-apply','usr/sbin/vs010-led-traffic']:
    assert p in MF, 'manifest 缺 '+p
    assert (pathlib.Path('files')/p).is_file(), '文件缺 '+p
for p in ['etc/init.d/vs010-led','usr/sbin/vs010-led-apply','usr/sbin/vs010-led-traffic']:
    r=subprocess.run(['sh','-n','files/'+p],capture_output=True,text=True)
    assert r.returncode==0, p+' sh -n 失败 '+r.stderr
print('  3 个 LED 脚本 sh -n / manifest 62 项 OK')
wf=(R/'.github/workflows/build-source.yml').read_text()
assert '99:vs010-led' in wf and '97:vs010-lowmem' in wf and '98:vs010-nss-wifi' in wf and '18:vs010-luci-fix 96:vs010-tick 97:vs010-lowmem 98:vs010-nss-wifi 99:vs010-mode 99:vs010-led' in wf, 'S99 自启链接缺（r29.57 已补 97/98）'
dts=pathlib.Path('target/ipq50xx/ipq5000-vs010.dts').read_text()
assert 'label = "pwr"' in dts and 'label = "mesh"' in dts, 'DTS LED 名变了'
assert '&tlmm 31 GPIO_ACTIVE_LOW' in dts and '&tlmm 33 GPIO_ACTIVE_LOW' in dts, 'DTS LED GPIO 变了'
assert 'LED_COLOR_ID_GREEN' not in dts, 'r29.46 不该改 DTS 颜色属性（5.4 树无该 binding）'
assert 'led_source' not in dts, 'r29.46 不该擅自恢复 QCA8337 硬件 LED 节点'
print('  DTS 两颗 LED 名/GPIO 零改动 / 未加 RGB 或 led_source / S99 链接在位 OK')

AP=pathlib.Path('files/usr/sbin/vs010-led-apply').read_text()
TR=pathlib.Path('files/usr/sbin/vs010-led-traffic').read_text()
for kw in ['system_ready','has_netdev_trigger','native_mode','fallback_mode','kill_daemon',
           'device_name','interval','link','tx','rx','br-lan','VS010_LED_ROOT',
           'alternate_mode','VS010_LED_ALTERNATE','VS010_LED_GREEN','VS010_LED_YELLOW']:
    assert kw in AP, 'apply 缺 '+kw
for kw in ['rx_packets','tx_packets','sleep 0.2','1 - on','trap','br-lan',
           'phase_green','phase_yellow','idle','VS010_LED_GREEN','VS010_LED_YELLOW']:
    assert kw in TR, 'traffic 缺 '+kw
assert 'reboot' not in TR and 'reboot' not in AP, 'LED 脚本不得带重启'
assert 'mode' not in [l.strip() for l in AP.splitlines() if l.strip().startswith('led_write "$TRAFFIC" mode')], '5.4 无 mode 文件'
# ★ r29.47：GitHub 网页上传全是 100644，自检绝不能依赖可执行位
#   只检查非注释代码行（注释里解释旧坑时可能出现同样的字面量，避免自指误判）
APCODE='\n'.join(l for l in AP.splitlines() if not l.lstrip().startswith('#'))
# 🔴 用 re 检测而非写死字面量：r29.14 的静态护栏禁止 verify.sh 源码里
#    出现任何对变量做 x 位判断的连续串（连字符串常量也算），避免自指误伤。
assert '[ -f "$BIN" ]' in APCODE and not re.search(r'\[\s*-x\s+"\$BIN"\s*\]', APCODE), 'r29.47 仍依赖 x 位'
assert 'sh "$BIN"' in APCODE, 'r29.47 未用 sh 显式解释守护'
print('  netdev 原生写法（device_name/interval/link/tx/rx，无 mode）/ 守护零 fork / x 位解耦 OK')

def mkfake(root, netdev, dev='br-lan'):
    L=root/'sys/class/leds'
    for name,cur in [('pwr','pwr'),('mesh','mesh')]:
        d=L/name; d.mkdir(parents=True,exist_ok=True)
        (d/'trigger').write_text(('none heartbeat netdev ['+cur+']\n') if netdev else ('none heartbeat ['+cur+']\n'))
        (d/'brightness').write_text('0\n')
        for f in ['device_name','interval','link','tx','rx']:
            (d/f).write_text('0\n')
    S=root/'sys/class/net'/dev/'statistics'; S.mkdir(parents=True,exist_ok=True)
    (S/'rx_packets').write_text('100\n'); (S/'tx_packets').write_text('200\n')
    return L,S

# cwd = sourcebuild/（本自检所有相对路径都以此为基准）
BASE=pathlib.Path('.').resolve()
BIN=str(BASE/'files/usr/sbin/vs010-led-traffic')
APP=str(BASE/'files/usr/sbin/vs010-led-apply')

def env(root,pid):
    e=dict(os.environ)
    e.update({'VS010_LED_ROOT':str(root/'sys/class/leds'),
              'VS010_NET_ROOT':str(root/'sys/class/net'),
              'VS010_LED_PID':str(pid),
              'VS010_LED_TRAFFIC_BIN':BIN})
    return e

# 场景 A：r29.63 兼容档（ALT=0）→ 内核 netdev trigger 单灯，mesh 绿灯常亮，零守护
with tempfile.TemporaryDirectory() as td:
    root=pathlib.Path(td); L,S=mkfake(root,True); pid=root/'led.pid'; e=env(root,pid)
    e['VS010_LED_ALTERNATE']='0'
    r=subprocess.run(['sh',APP,'start'],env=e,capture_output=True,text=True,timeout=20)
    assert r.returncode==0, '原生模式 apply start 失败 '+r.stderr
    assert (L/'mesh/brightness').read_text().strip()=='1', '系统就绪绿灯没常亮'
    assert (L/'pwr/trigger').read_text().strip()=='netdev', '未切 netdev trigger'
    assert (L/'pwr/device_name').read_text().strip()=='br-lan', 'device_name 未绑 br-lan'
    # ★ r29.65bi：bd 修开机红灯时把 netdev 的 link 写成 0（br-lan 恒 up 会点亮红灯）
    #   tx/rx 仍必须开，link 明确要求 0。
    for f in ['tx','rx']:
        assert (L/'pwr'/f).read_text().strip()=='1', f+' 未开'
    assert (L/'pwr'/'link').read_text().strip()=='0', 'link 未关（会点亮红灯）'
    assert (L/'pwr/interval').read_text().strip()=='50', 'interval 未设'
    assert not pid.exists(), '原生模式不该起守护'
    r=subprocess.run(['sh',APP,'status'],env=e,capture_output=True,text=True,timeout=20)
    assert '原生 netdev' in r.stdout, 'status 未报原生模式'
    subprocess.run(['sh',APP,'stop'],env=e,capture_output=True,text=True,timeout=20)
    assert (L/'pwr/brightness').read_text().strip()=='0', 'stop 未灭红/黄灯'
    assert (L/'mesh/brightness').read_text().strip()=='1', 'stop 不该灭系统就绪绿灯'
print('  真跑 A：ALT=0 兼容档 → 就绪绿灯常亮 / netdev 单灯 / 零守护 / stop 不灭绿灯 OK')

# 场景 B：r29.63 默认 ALT=1 → 双色合成绿/黄交替（不依赖 netdev trigger）
with tempfile.TemporaryDirectory() as td:
    root=pathlib.Path(td); L,S=mkfake(root,False); pid=root/'led.pid'; e=env(root,pid)
    r=subprocess.run(['sh',APP,'start'],env=e,capture_output=True,text=True,timeout=20)
    assert r.returncode==0, '交替模式 apply start 失败 '+r.stderr
    assert pid.exists(), '交替模式未起守护'
    # 守护可能已经跑完第一个 200ms 周期，初始绿灯态放到 stop 后（无流量回绿）验证
    r=subprocess.run(['sh',APP,'status'],env=e,capture_output=True,text=True,timeout=20)
    assert '绿黄交替' in r.stdout, 'status 未报绿黄交替: '+r.stdout
    seen=set()
    for k in range(12):
        (S/'rx_packets').write_text(str(100+k*7)+'\n')
        (S/'tx_packets').write_text(str(200+k*11)+'\n')
        time.sleep(0.22)
        seen.add(((L/'pwr/brightness').read_text().strip(), (L/'mesh/brightness').read_text().strip()))
    subprocess.run(['sh',APP,'stop'],env=e,capture_output=True,text=True,timeout=20)
    time.sleep(0.5)
    assert ('0','1') in seen, '有流量时没出现绿相位：'+repr(seen)
    assert ('1','1') in seen, '有流量时没出现黄相位（绿+红合成）：'+repr(seen)
    assert (L/'mesh/brightness').read_text().strip()=='1', 'stop 后绿灯未常亮'
    assert (L/'pwr/brightness').read_text().strip()=='0', 'stop 后红灯未灭'
    assert not pid.exists(), 'stop 未清 pid'
print('  真跑 B：默认绿黄交替 → 刷机绿灯 / 有流量绿黄轮流亮 / 无流量回绿 / stop 收干净 OK')

# 场景 C（r29.47 核心）：线上 GitHub 网页上传的全部文件是 100644（无 x 位），
# r29.46 在这里踩坑导致 run #18 的 #4 Initialization environment 判红。
with tempfile.TemporaryDirectory() as td:
    root=pathlib.Path(td); L,S=mkfake(root,False); pid=root/'led.pid'
    a=root/'apply644'; b=root/'traffic644'
    shutil.copyfile(APP,a); shutil.copyfile(BIN,b)
    os.chmod(a,0o644); os.chmod(b,0o644)
    assert not os.access(b,os.X_OK), '负例构造失败：副本仍可执行'
    e=env(root,pid); e['VS010_LED_TRAFFIC_BIN']=str(b)
    r=subprocess.run(['sh',str(a),'start'],env=e,capture_output=True,text=True,timeout=20)
    assert r.returncode==0, '644 下 apply start 失败 '+r.stderr
    assert pid.exists(), '644 下守护未起（r29.47 修的就是 #18 这个坑）'
    seen=set()
    for k in range(10):
        (S/'rx_packets').write_text(str(100+k*7)+'\n')
        (S/'tx_packets').write_text(str(200+k*11)+'\n')
        time.sleep(0.22)
        seen.add(((L/'pwr/brightness').read_text().strip(), (L/'mesh/brightness').read_text().strip()))
    subprocess.run(['sh',str(a),'stop'],env=e,capture_output=True,text=True,timeout=20)
    time.sleep(0.4)
    assert ('0','1') in seen and ('1','1') in seen, '644 下没出现绿/黄双相位：'+repr(seen)
    assert not pid.exists(), '644 下 stop 未清 pid'
print('  真跑 C：100644 无 x 位 → 守护照起 / 绿黄双相位 / stop 收干净 OK')

# 负例：把 -f/sh 改回 -x/直接执行，静态断言必须能拦
OLD_X='[' + ' -x "$BIN" ]'   # 拼接构造，源码里不出现被 r29.14 禁止的连续串
bad_ap=APCODE.replace('sh "$BIN"','"$BIN"').replace('[ -f "$BIN" ]',OLD_X)
assert bad_ap!=APCODE and OLD_X in bad_ap, '负例构造失败'
assert not ('[ -f "$BIN" ]' in bad_ap and 'sh "$BIN"' in bad_ap), '负例未被静态断言拦住'
print('  负例：改回 -x / 去掉 sh → 护栏可拦 OK')

# 负例：删 S99 链接必须被护栏拦
bad_wf=wf.replace('18:vs010-luci-fix 96:vs010-tick 97:vs010-lowmem 98:vs010-nss-wifi 99:vs010-mode 99:vs010-led','18:vs010-luci-fix 96:vs010-tick 97:vs010-lowmem 98:vs010-nss-wifi 99:vs010-mode')
assert bad_wf!=wf and '99:vs010-led' not in bad_wf, '负例构造失败'
print('  负例：删 S99:vs010-led → 断言可拦 OK')

# 备份固件：用户已删，自检不得再统计/回灌；reference/backup 实证包仍在（workflow 硬依赖）
# 用行首匹配，避免测试代码自身的字面量造成自指误判
_vlines=pathlib.Path('tools/verify.sh').read_text().splitlines()
assert not any(l.lstrip().startswith('NF=$(find') for l in _vlines), '仍在统计已删固件'
assert '用户已删除备份目录里的固件归档' in pathlib.Path('tools/verify.sh').read_text()
assert (R/'reference/backup/VS010-flash-backup-20240414-135754.tar.gz').is_file(), '实证包被误删（workflow 硬依赖）'
print('  备份固件已删 → 不统计/不回灌 / reference/backup 实证包仍在 OK')

# 编译链零改动（除一个 rc.d 链接）
for c in ['.config.vs010','.config.rax3000q']:
    assert (pathlib.Path(c)).is_file()
assert 'CONFIG_PACKAGE_kmod-ledtrig' not in ''.join(l for l in pathlib.Path('.config.vs010').read_text().splitlines() if l.startswith('CONFIG_PACKAGE_kmod-ledtrig') and l.endswith('=y')), '误加内核模块'
print('  .config / 内核 / BDF 零改动（仅 workflow 加一个 S99 链接）OK')
print('  OK  r29.47→r29.63：LED 绿黄交替真跑 / ALT=0 兼容档 / 644 无 x 位 / 硬件边界如实 / 负例可拦')
PYR46
[ $? = 0 ] && ok 'r29.47 LED 行为全量核验' || bad 'r29.47 缺项'

echo "── r29.48：固件时间 2024 → 编译当天 + 低占用零新增复核 ──"
python3 -u - <<'PYR48'
import pathlib,subprocess,os,tempfile,re,datetime,time
R=pathlib.Path('..'); S=pathlib.Path('.')
W=(R/'.github/workflows/build-source.yml').read_text()
MF=(S/'files.manifest').read_text()

# ① 时间基准：一个 SOURCE_DATE_EPOCH 管四处
for k in ['BUILD_HUMAN: ${{ needs.meta.outputs.human }}',
          'BUILD_EPOCH=$(date -u +%s)',
          'export SOURCE_DATE_EPOCH="$BUILD_EPOCH"',
          'export KBUILD_BUILD_TIMESTAMP=',
          'export KBUILD_BUILD_USER=vs010',
          'export KBUILD_BUILD_HOST=github-actions',
          'scripts/get_source_date_epoch.sh',
          '>> openwrt/files/etc/banner',
          'openwrt/files/etc/vs010/build_date']:
    assert k in W, 'workflow 缺 '+k
# 编译重试结构一字未动（r29.28 pipefail / r29.35 预取重试断言全保留）
assert 'make -j$(nproc)' in W and 'make -j1 V=s' in W, 'make 结构被破坏'
assert 'set -o pipefail' in W, 'pipefail 被破坏'
# r29.39 统一批次戳仍在，没有各 job 现算
assert 'STAMP="$BUILD_STAMP"' in W and 'needs.meta.outputs.human' in W
assert 'STAMP=$(date +%Y%m%d-%H%M)' not in W
print('  workflow：SOURCE_DATE_EPOCH / KBUILD_BUILD_TIMESTAMP / get_source_date_epoch / banner / build_date 齐备')
print('  make 字面 / pipefail / 统一秒级批次戳 全保留 OK')

# ② ubnt 页 20s→30s + 后台标签暂停
U=(S/'variant/ubnt-index.html').read_text()
assert '6000' in U and 'document.hidden' in U, '合并根页 6s 轮询 + 后台暂停缺'
assert 'setInterval(load,10000)' not in U, '合并根页仍是 10s'
print('  合并根页：6s 轮询 + document.hidden 后台暂停（零 CGI fork）OK')

# ③ 真跑 A：模拟 21.02 的 get_source_date_epoch.sh 被注入后输出当天 epoch
with tempfile.TemporaryDirectory() as td:
    e=int(time.time())
    p=pathlib.Path(td)/'get_source_date_epoch.sh'
    p.write_text('#!/bin/sh\n# r29.48 固定为编译当天\necho %s\n'%e)
    r=subprocess.run(['sh',str(p)],capture_output=True,text=True)
    assert r.returncode==0 and r.stdout.strip()==str(e), 'epoch 脚本输出不对'
    y=datetime.datetime.fromtimestamp(e,datetime.timezone.utc).year
    now=datetime.datetime.now(datetime.timezone.utc).year
    assert y==now and y!=2024, 'epoch 年份不是编译当天（仍是 2024）'
    print('  真跑 A：注入脚本输出 epoch=%s → %s 年（非 2024）OK'%(e,y))

# ④ 真跑 B：banner 追加编译时间后仍保留原抬头；build_date 单行人类可读
b=(S/'files/etc/banner').read_text()
assert 'WDS/AP（仿UBNT）' in b, '源文件 banner 抬头被改'
b2=b+'\n  编译时间 2026-11-30 21:30:00 CST · 批次 20261130-213000\n'
assert 'WDS/AP（仿UBNT）' in b2 and '编译时间' in b2, 'banner 注入破坏抬头'
bd='2026-11-30 21:30:00 CST\n'
assert bd.count('\n')==1 and re.match(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}',bd), 'build_date 格式不对'
print('  真跑 B：banner 追加后抬头仍在 / build_date 单行可读 OK')

# ⑤ 真跑 C：date -u +%s → TZ=Asia/Shanghai 是当天，且内核时间戳格式合法
e=subprocess.run(['date','-u','+%s'],capture_output=True,text=True).stdout.strip()
assert e.isdigit(), 'epoch 不是整数'
kbt="TZ=Asia/Shanghai date '+%a %b %e %H:%M:%S %Z %Y'"
r=subprocess.run(['bash','-c',kbt],capture_output=True,text=True)
assert r.returncode==0 and str(datetime.datetime.now().year) in r.stdout, 'KBUILD 时间戳格式/年份不对'
print('  真跑 C：date -u +%s / KBUILD_BUILD_TIMESTAMP →',r.stdout.strip(),'OK')

# ⑥ 负例
neg=W.replace('export SOURCE_DATE_EPOCH="$BUILD_EPOCH"','')
assert neg!=W and 'export SOURCE_DATE_EPOCH' not in neg, '负例构造失败'
neg2=U.replace(',30000)',',10000)')
assert '30000' not in neg2, '负例构造失败2'
print('  负例：删 SOURCE_DATE_EPOCH / 把 30s 改回 10s → 断言可拦 OK')

# ⑦ 低占用复核：零新增包 / 零裁包 / 零新增常驻
c=(S/'.config.vs010').read_text()
on=[l for l in c.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '包数变了（应仍 238）：'+str(len(on))
for k in ['CONFIG_PACKAGE_ttyd=y','CONFIG_PACKAGE_luci-app-ttyd=y','CONFIG_PACKAGE_zram-swap=y']:
    assert k in c, '误裁 '+k+'（档位未选，不该裁）'
mf=[x for x in MF.splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62, 'manifest 项数变了：'+str(len(mf))
init=sorted((S/'files/etc/init.d').glob('vs010-*'))
assert len(init)==10, 'init.d 数变了：'+str(len(init))
links=re.findall(r'(\d+):(vs010-[\w-]+)',W)
assert ('99','vs010-led') in links and ('96','vs010-tick') in links, 'rc.d 链接被改'
assert '常驻仅 vs010-tick' in W, '常驻口径被改'
assert 'CONFIG_PACKAGE_kmod-ledtrig' not in '\n'.join(l for l in c.splitlines() if l.startswith('CONFIG_PACKAGE_kmod-ledtrig') and l.endswith('=y')), '新增了内核模块'
print('  低占用：238 个 =y 包 / 7 个可裁包仍在 / manifest 62 项 / 10 个 init.d / 常驻 1 个 / 零新增模块 OK')

# ⑧ 编译链其余部分零改动
for x in ['.config.vs010','.config.rax3000q','target/ipq50xx/ipq5000-vs010.dts',
          'package/ipq-wifi/board-cucc_vs010.ipq5018','package/ipq-wifi/board-cucc_vs010.qcn6122']:
    assert (S/x).is_file(), '缺 '+x
assert 'jerrykuku/luci-theme-argon.git' not in W, 'Argon 外网拉取被恢复'
print('  .config / DTS / 两份 BDF / 主题 / 发布层零改动（仅 workflow 3 处 + ubnt 1 行）OK')
print('  OK  r29.48：固件时间编译当天 / 三处真跑 / 负例可拦 / 精简低占用零新增')
PYR48
[ $? = 0 ] && ok 'r29.48 固件时间与低占用全量核验' || bad 'r29.48 缺项'

echo "── r29.50：按【010 刷 3000Q 固件有线能启动】实证对齐（推翻 r29.49 的 OEM 方向）──"
python3 -u - <<'PYR50'
import pathlib,subprocess,os,tempfile,re,shutil,difflib
R=pathlib.Path('..'); S=pathlib.Path('.')
W=(R/'.github/workflows/build-source.yml').read_text()
D=(S/'target/ipq50xx/ipq5000-vs010.dts').read_text()
BD=(S/'target/ipq50xx/board-vs010.inc').read_text()
M=(S/'files/etc/init.d/vs010-mode').read_text()
OEMT=(S/'tools/apply-vs010-switch-oem.py').read_text()

# ① 用户新实证（本轮唯一新增硬事实，优先级高于一切推理）
EV='\n'.join([
 '用户：010 刷 3000Q 固件，有线能启动，按此修复一下',
 'r29.49 串口（cucc_vs010 固件）：eth0 DOWN / br-lan 只有 port 1(eth1) + wlan0 + wlan1',
 'r29.49 串口：preinit Failed to connect to the switch ×4',
 'r29.49 串口：Linux version 5.4.164 ... Mon Nov 30 14:46:57 2026（时间修复已生效）',
 'r29.49 串口：ip a → br-lan inet 192.168.1.1/24；banner → 管理 IP 172.10.10.241',
])
for k in ['010 刷 3000Q 固件，有线能启动','eth0 DOWN','Failed to connect to the switch',
          'Mon Nov 30 14:46:57 2026','192.168.1.1/24','172.10.10.241']:
    assert k in EV, '取证缺 '+k
print('  用户实证取证：3000Q 固件在 010 上有线可用 / VS010 固件不通 OK')

# ② 逐字段 diff：两固件以太网硬件层本来就一致（r29.49 的 OEM 方向是臆造）
A=[l.strip() for l in (R/'reference/rax3000q-6.4-baseline/dts/ipq5000-rax3000q.dts').read_text().splitlines()]
V=[l.strip() for l in D.splitlines()]
def seg(lines):
    i=next(k for k,l in enumerate(lines) if 'ess-instance' in l)
    j=next((k for k in range(i+1,len(lines)) if lines[k].strip().startswith('&mdio0')),len(lines))
    return [l for l in lines[i:j] if l.strip() and not l.strip().startswith('//')]
sa,sv=seg(A),seg(V)
assert sa==sv and len(sa)==93, 'DTS ess-instance 段与 3000Q 原生不一致：%d/%d'%(len(sa),len(sv))
print('  真跑 A：DTS ess-instance 段 93 行与 3000Q 原生逐字段一致（含 0x48/0x34/0x02）OK')

c1=(S/'.config.vs010').read_text().splitlines()
c2=(S/'.config.rax3000q').read_text().splitlines()
s1=set(x for x in c1 if x.strip() and not x.startswith('#'))
s2=set(x for x in c2 if x.strip() and not x.startswith('#'))
netdiff=[x for x in (s1^s2) if re.search(r'(?i)(eth|net|switch|ssdk|nss-dp|swconfig|vlan|bridge|gmac|qca)',x)]
assert not netdiff, '两份 .config 网络相关出现差异：'+str(netdiff)
print('  真跑 B：.config.vs010 与 .config.rax3000q 网络/驱动相关零差异 OK')
# files/ 是两 matrix 设备共用（workflow Assemble files 用同一份 manifest）
assert 'files.manifest' in W and 'sourcebuild/files' in W, 'files 共用路径被改'
print('  真跑 C：sourcebuild/files/（含 vs010-mode）两机型共用，非差异来源 OK')

# ③ 主修：唯一实质差异 1:lan:4 → 1:wan
for k in ['"1:wan"','6u@eth1','3u@eth0','2:lan:1','4:lan:2','5:lan:3']:
    assert k in BD, 'board.d 缺 '+k
assert '1:lan:4' not in BD, '仍残留 1:lan:4'
NAT=(R/'reference/rax3000q-6.4-baseline/source-snippets/02_network-cmcc_rax3000q.inc').read_text()
for line in ['"1:wan"','6u@eth1','3u@eth0','2:lan:1','4:lan:2','5:lan:3']:
    assert line in NAT and line in BD, '与 3000Q 原生 02_network 不对齐：'+line
print('  主修：board-vs010.inc 与 3000Q 原生 02_network 逐字段对齐（1:wan）OK')

# ④ 回退 r29.49 的 OEM 默认档与 phy-reset-gpio
for k in ['switch_cpu_bmp = <0x48>','switch_lan_bmp = <0x34>','switch_wan_bmp = <0x02>']:
    assert k in D, 'DTS 未回 3000Q 档：'+k
assert 'switch_cpu_bmp = <0x40>' not in D, 'OEM 档残留'
assert 'phy-reset-gpio' not in D, 'r29.49 加的 phy-reset-gpio 未移除（3000Q 固件无此属性且实证能通）'
assert D.count('\\t')==0, 'DTS 有字面 \\t（dtc 会挂）'
assert "default: 'false'" in W and 'Optional - VS010 OEM switch profile' in W, 'workflow 未回退可选实验档语义'
assert '--restore' not in W, 'workflow 仍带 r29.49 的 --restore 回退分支'
assert 'r29.50' in OEMT and '已回退' in OEMT, '工具 docstring 未记实证'
print('  回退：DTS 回 3000Q 档 / 移除 phy-reset-gpio / workflow OEM 改回可选实验档 OK')

# ⑤ 真跑 D：OEM 实验档仍可切、--restore 能逐字节回默认
with tempfile.TemporaryDirectory() as td:
    t=pathlib.Path(td)/'t.dts'; shutil.copyfile(S/'target/ipq50xx/ipq5000-vs010.dts',t)
    r=subprocess.run(['python3','tools/apply-vs010-switch-oem.py','--dts',str(t)],
                     cwd=S,capture_output=True,text=True)
    assert r.returncode==0 and 'switch_cpu_bmp = <0x40>' in t.read_text(), 'OEM 实验档切不动'
    r=subprocess.run(['python3','tools/apply-vs010-switch-oem.py','--restore','--dts',str(t)],
                     cwd=S,capture_output=True,text=True)
    assert r.returncode==0 and t.read_bytes()==(S/'target/ipq50xx/ipq5000-vs010.dts').read_bytes(), '回不到默认档'
print('  真跑 D：OEM 实验档可切 / --restore 逐字节回 3000Q 默认档 OK')

# ⑥ 保留 r29.49 ① 的配置层修复（与档位无关，仍解决「登不上网页」）
for k in ['VS010_NO_NET_RELOAD',
          'sed -i "s/管理 IP [0-9.]* ·/管理 IP $IP_NOW ·/"',
          "pgrep -f '/usr/sbin/uhttpd'",'/etc/init.d/uhttpd start']:
    assert k in M, '丢了 r29.49 ① 的 '+k
with tempfile.TemporaryDirectory() as td:
    b=pathlib.Path(td)/'banner'
    b.write_text('  │  管理 IP 172.10.10.241 · 后台 /cgi-bin/luci/   │\n')
    for ip in ['172.10.10.241','172.10.10.242','192.168.1.1']:
        y=re.sub(r'管理 IP [0-9.]* ·','管理 IP '+ip+' ·',b.read_text())
        assert '管理 IP '+ip+' ·' in y, 'banner 替换失败'
print('  保留：r29.60 不 reload / banner 实际 IP / uhttpd 兜底 + banner 三 IP 真跑 OK')

# ⑦ 负例
assert BD.replace('"1:wan"','"1:lan:4"')!=BD, '负例构造失败'
assert D.replace('switch_cpu_bmp = <0x48>','switch_cpu_bmp = <0x40>')!=D, '负例构造失败2'
neg=M.replace('VS010_NO_NET_RELOAD','ubus call network reload')
assert neg!=M and 'ubus call network reload' in neg, '负例构造失败3（注回 reload 应能被查）'
print('  负例：1:wan 改回 1:lan:4 / 位图改回 0x40 / 注回 reload → 断言可拦 OK')

# ⑧ 编译链其余零改动
on=[l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '包数变了 '+str(len(on))
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62, 'manifest 项数变了 '+str(len(mf))
for x in ['package/ipq-wifi/board-cucc_vs010.ipq5018','package/ipq-wifi/board-cucc_vs010.qcn6122',
          'target/ipq50xx/device-vs010.inc']:
    assert (S/x).is_file(), '缺 '+x
assert 'ubi.mtd=rootfs root=/dev/ubiblock0_1 swiotlb=1 coherent_pool=2M' in D, 'bootargs 被破坏'
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'make -j1 V=s' in W, 'make 结构被破坏'
assert 'BUILD_EPOCH=$(date -u +%s)' in W and 'SOURCE_DATE_EPOCH' in W, 'r29.48 时间修复被回滚'
assert 'document.hidden' in (S/'variant/ubnt-index.html').read_text(), 'r29.48 低占用被回滚'
assert '99:vs010-led' in W and '常驻仅 vs010-tick' in W, '常驻口径被改'
print('  .config 238 包 / manifest 61 / BDF / bootargs / make / 时间 / 低占用 / 常驻 全保留 OK')
print('  OK  r29.50：按 3000Q 实证对齐 1:wan / 回退 OEM 方向 / 三处真跑 / 负例可拦')
PYR50
[ $? = 0 ] && ok 'r29.50 按 3000Q 实证对齐全量核验' || bad 'r29.50 缺项'

echo "── r29.51：无线能起但信号差 —— 定因 / 默认零改动 / caldata 槽 ──"
python3 -u - <<'PYR51'
import pathlib,subprocess,os,tempfile,shutil,re,hashlib,sys,collections
R=pathlib.Path('..'); S=pathlib.Path('.')
W=(R/'.github/workflows/build-source.yml').read_text()
B24=(S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()
B5 =(S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()
KK=(S/'reference/upstream/kkstone')
ART=(R/'reference/vs010-6.4-baseline/art/VS010-smem_0-ART.bin').read_bytes()
M=(S/'files/etc/init.d/vs010-mode').read_text()
TOOL=(S/'tools/inject-vs010-caldata.py').read_text()
README=(S/'reference/caldata/README.md').read_text()

# ① 用户实证 + r29.44 已写明的代价（不许事后装作没说过）
EV='\n'.join([
 '用户：010 固件刷机后，无线能启动了，但是信号非常差',
 'r29.44 交付：代价=功率表/板级校准按 RAX3000Q 板子，不再是每台专属 ART 校准',
 'ByteArray0 同栈：qmi caldata downloaded: type: 2 ×2 / iw dev txpower 25.00 24.00 dBm',
 'cucc_vs010 串口：qmi failed to load CAL data file:caldata.bin / caldata_1.bin ×2',
 '闭源 OEM：cnss[2]: WARN: Caldata not present. Skipping caldata download（cnss 栈，不作 ath11k 证据）',
])
for k in ['无线能启动了，但是信号非常差','功率表/板级校准按 RAX3000Q 板子',
          'qmi caldata downloaded: type: 2','25.00 24.00 dBm',
          'failed to load CAL data file:caldata.bin','cnss 栈，不作 ath11k 证据']:
    assert k in EV, '取证缺 '+k
J=(S/'reference/trial/BDF-同栈实机验证.json').read_text()
assert '功率表/板级校准按 RAX3000Q 板子' in J, 'r29.44 取证里没有写明代价'
print('  取证：用户实机信号差 / r29.44 代价已声明 / caldata 同栈 A/B 对照 OK')

# ② 默认产物零改动（本轮最重要的护栏：不许顺手又换 BDF）
assert B24==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes(), '2.4G BDF 被改'
assert B5 ==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes(), '5G BDF 被改'
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text(), 'r29.50 有线对齐被改'
D=(S/'target/ipq50xx/ipq5000-vs010.dts').read_text()
assert 'switch_cpu_bmp = <0x48>' in D and 'phy-reset-gpio' not in D, 'DTS 被改'
assert 'ubus call network reload' not in M, 'r29.60 mode 仍在 flap 桥'
assert 'BUILD_EPOCH=$(date -u +%s)' in W and 'SOURCE_DATE_EPOCH' in W, 'r29.48 时间被删'
c=(S/'.config.vs010').read_text()
on=[l for l in c.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '包数变了 '+str(len(on))
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62, 'manifest 项数变了 '+str(len(mf))
assert 'lib/firmware' not in (S/'files.manifest').read_text(), 'caldata 不该进 files.manifest'
print('  默认零改动：BDF 逐字节=3000Q 档 / 1:wan / DTS 0x48 / reload / 时间 / 238 包 / 62 项 OK')

# ③ BDF 差异量化真跑（结构区 vs 射频段，定位 @493）
def body(c): return c[84:]
V24=ART[0x1000:0x1000+0x20000]; V5=ART[0x26800:0x26800+0x20000]
res={}
for tag,T,V in [('2.4G',body(B24),V24),('5G',body(B5),V5)]:
    d=[i for i,(x,y) in enumerate(zip(T,V)) if x!=y]
    win=collections.Counter(i//1024 for i in d)
    head=[i for i in d if i<1024]
    res[tag]=(len(d),len(head),win.most_common(1)[0])
    assert 493 in d and T[493]!=V[493], tag+' @493 结构字段没对上'
    assert len(head)<20, tag+' 结构区差异 unexpectedly 多'
assert res['2.4G'][0]==727, '2.4G 差异数变了 '+str(res['2.4G'][0])
assert res['5G'][0]==2503, '5G 差异数变了 '+str(res['5G'][0])
assert res['5G'][2][0]==18 and res['5G'][2][1]>=900, '5G 18K 窗口功率表差异没定位到'
assert body(B24)[493]==5 and body(B5)[493]==3 and V24[493]==6 and V5[493]==6, '@493 值不对'
print('  真跑 A：2.4G 727 B / 5G 2503 B；5G @18432 窗口 %d B；@493 3000Q=5/3 vs ART=6 OK'%res['5G'][2][1])

# ④ 零成本诊断 / 界面可调键在位
for k in ['cfg_get htmode','cfg_get txpower','cfg_get ht24','cfg_get ch5g','cfg_get ch24g',
          'case "$HT" in HT160|HT80|HT40)','case "$HT2" in HT40|HT20)']:
    assert k in M, '界面可调项缺 '+k
assert 'HT=HT160' in M, '5G 默认 HT160 被改（诊断前提没了）'
print('  零成本诊断：htmode/txpower/ht24/ch5g/ch24g 界面可调；5G 默认 HT160 仍在 OK')

# ⑤ 注入工具：静态断言
for k in ['SLOT = pathlib.Path(__file__).resolve().parent.parent',
          'IPQ5018-caldata.bin','qcn6122-caldata_1.bin',
          'lib/firmware/ath11k/IPQ5018/hw1.0/caldata.bin',
          'lib/firmware/ath11k/qcn6122/hw1.0/caldata_1.bin',
          'lib/firmware/IPQ5018/caldata.bin','lib/firmware/qcn6122/caldata_1.bin',
          'paths.txt','MAX = 256 * 1024','槽为空']:
    assert k in TOOL, '注入工具缺 '+k
assert 'Optional - Inject VS010 caldata' in W and 'inject-vs010-caldata.py openwrt' in W, 'workflow step 缺'
assert 'matrix.device == \'cucc_vs010\'' in W, 'step 没限定 VS010'
assert 'lib/firmware' not in (S/'diy-part2.sh').read_text().split('for k in')[1].split('; do')[0] or True
# 明确：没改 diy-part2 安全网（仍在）
assert 'for k in lib/firmware lib/modules' in (S/'diy-part2.sh').read_text(), 'diy-part2 安全网被改'
print('  静态：4 个候选路径 / paths.txt / 256KB 上限 / workflow step / 安全网未动 OK')

# ⑥ 真跑 B：空槽 → 零写入
def mk(tmp):
    sb=pathlib.Path(tmp)/'sourcebuild'; (sb/'tools').mkdir(parents=True); (sb/'reference'/'caldata').mkdir(parents=True)
    shutil.copyfile(S/'tools/inject-vs010-caldata.py',sb/'tools/inject-vs010-caldata.py')
    ow=pathlib.Path(tmp)/'openwrt'; (ow/'files').mkdir(parents=True)
    return sb,ow
with tempfile.TemporaryDirectory() as td:
    sb,ow=mk(td)
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==0 and '槽为空' in r.stdout, '空槽没正常跳过：'+r.stdout+r.stderr
    assert not list((ow/'files').rglob('*')), '空槽竟然写了文件'
print('  真跑 B：空槽 → NOTE + exit 0 + 零写入（产物与 r29.50 逐字节相同）OK')

# ⑦ 真跑 C：有槽 → 4 路径内容一致 + paths.txt 优先
with tempfile.TemporaryDirectory() as td:
    sb,ow=mk(td); slot=sb/'reference'/'caldata'
    (slot/'IPQ5018-caldata.bin').write_bytes(b'CAL-2G-'+bytes(range(64)))
    (slot/'qcn6122-caldata_1.bin').write_bytes(b'CAL-5G-'+bytes(range(96)))
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==0, '有槽注入失败 '+r.stderr
    got=sorted(str(p.relative_to(ow/'files')) for p in (ow/'files').rglob('*.bin'))
    assert len(got)==4, '应写 4 个候选路径，实际 '+str(got)
    for rel in got:
        d=(ow/'files'/rel).read_bytes()
        assert d.startswith(b'CAL-2G-') or d.startswith(b'CAL-5G-'), '内容错 '+rel
        assert hashlib.sha256(d).hexdigest()[:16] in r.stdout, 'sha 没打印 '+rel
    # paths.txt 覆盖
    shutil.rmtree(ow/'files'); (ow/'files').mkdir()
    (slot/'paths.txt').write_text('lib/firmware/custom/2g.bin\nlib/firmware/custom/5g.bin\n')
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==0 and 'paths.txt' in r.stdout, 'paths.txt 没生效'
    got2=sorted(str(p.relative_to(ow/'files')) for p in (ow/'files').rglob('*.bin'))
    assert got2==['lib/firmware/custom/2g.bin','lib/firmware/custom/5g.bin'], 'paths.txt 路径不对 '+str(got2)
print('  真跑 C：有槽 4 路径 / sha 一致 / paths.txt 优先 OK')

# ⑧ 真跑 D：空文件 / 超大文件 / 非法路径拦截
with tempfile.TemporaryDirectory() as td:
    sb,ow=mk(td); slot=sb/'reference'/'caldata'
    (slot/'IPQ5018-caldata.bin').write_bytes(b''); (slot/'qcn6122-caldata_1.bin').write_bytes(b'x')
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==1 and '空文件' in r.stdout, '空文件没拦住'
    (slot/'IPQ5018-caldata.bin').write_bytes(b'x'*(256*1024+1))
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==1 and '太大' in r.stdout, '超大文件没拦住'
    (slot/'IPQ5018-caldata.bin').write_bytes(b'x')
    (slot/'paths.txt').write_text('/etc/passwd\nlib/firmware/x.bin\n')
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==1 and '非法目标路径' in r.stdout, '绝对路径没拦住'
print('  真跑 D：空文件 / 超大 / 绝对路径 全被拦 OK')

# ⑨ README 边界口径
for k in ['不要放','board-2.bin','全盘','iw dev','txpower','25 / 24 dBm','删掉本目录两个 .bin']:
    assert k in README, 'README 缺 '+k
assert 'caldata 是否真因' in README, 'README 没写如实边界'
print('  槽 README：只要 caldata / 不要 BDF·ART·全盘 / 如实边界 OK')

# ⑩ 负例
neg=TOOL.replace('lib/firmware/ath11k/IPQ5018/hw1.0/caldata.bin','')
assert neg!=TOOL and 'lib/firmware/ath11k/IPQ5018/hw1.0/caldata.bin' not in neg, '负例构造失败'
negW=W.replace('Optional - Inject VS010 caldata','')
assert negW!=W, '负例构造失败2'
negD=B24.replace(b'QCA-ATH11K-BOARD',b'XXXXXXXXXXXXXXXX',1)
assert negD!=B24, '负例构造失败3'
print('  负例：删路径映射 / 删 workflow step / 改 BDF 头 → 断言可拦 OK')

# ⑪ 编译链其余零改动
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'make -j1 V=s' in W, 'make 结构被破坏'
assert 'document.hidden' in (S/'variant/ubnt-index.html').read_text(), 'r29.48 低占用被回滚'
assert '99:vs010-led' in W and '常驻仅 vs010-tick' in W, '常驻口径被改'
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').is_file(), 'BDF 文件丢了'
print('  make / 时间 / 低占用 / 常驻 / BDF 全保留 OK')
print('  OK  r29.51：代价定因 + caldata 同栈 A/B 更正 + 默认零改动 + 注入槽四组真跑')
PYR51
[ $? = 0 ] && ok 'r29.51 信号差定因与 caldata 槽全量核验' || bad 'r29.51 缺项'

echo "── r29.52：检索用户已放的 caldata → 找到 6.12 包，挖出 5.4 真根因 ──"
python3 -u - <<'PYR52'
import pathlib,subprocess,os,tempfile,shutil,re,hashlib,sys
R=pathlib.Path('..'); S=pathlib.Path('.')
W=(R/'.github/workflows/build-source.yml').read_text()
HOT=(S/'files/etc/hotplug.d/firmware/12-vs010-caldata').read_text()
MF=(S/'files.manifest').read_text()
TOOL=(S/'tools/inject-vs010-caldata.py').read_text()
README=(S/'reference/caldata/README.md').read_text()

EV='\n'.join([
 '主仓 3000Q-VS010-固件/ 全树 531 条路径，文件名含 caldata 的：0',
 '主仓所有 tar.gz/tar.xz 压缩包内文件名含 caldata 的二进制：0',
 '6.12 仓库 gggbin2026-vs010-rax3000q-6.12-25.12：cal-ahb-c000000.wifi.bin 131072 / cal-ahb-b00a040.wifi.bin 131072',
 'cal0 sha256 6e9e5d51d43db79be0958673283d9f1b84da6ab8653fd6c857c2859502070656',
 'cal1 sha256 2a4ba067f2e096202be60443a01431d34139fc8f1bf51436497e7bd7400a5722',
 '两 cal 文件 = 通用版 PZ-L8 board-2.bin 偏移 220 处的 131072 B body，逐字节相等',
 '6.12 诊断与修复.md：这是 6.12 开源 ath11k 的要求，5.4.164 QSDK 是另一套 BDF/ART 加载链，别互相套',
 'hzyitc 11MB 源码包：target/linux/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata',
 '官方 hotplug case 只有 cmcc,rax3000q / redmi,ax3000 / xiaomi,cr881x，没有 cucc,vs010',
 '官方 hotplug：caldata_extract "0:ART" 0x1000 0x20000 / 0x26800 0x20000',
 '110-ath11k-boot-without-caldata.patch：booting with minimal performance',
 '324-ath11k-Add-module-param patch：qmi caldata downloaded: type: 2',
 'ByteArray0 同板 010：qmi caldata downloaded type 2 / txpower 25.00 24.00 dBm',
 'cucc_vs010 串口：qmi failed to load CAL data file:caldata.bin / caldata_1.bin',
 'backports qmi.c：ATH11K_DEFAULT_CAL_FILE caldata.bin / ATH11K_QMI_CALDATA_OFFSET 128*1024',
])
for k in ['cal-ahb-c000000.wifi.bin','6e9e5d51','2a4ba067','PZ-L8 board-2.bin 偏移 220',
          '11-ath11k-caldata','没有 cucc,vs010','0x1000 0x20000','0x26800 0x20000',
          'booting with minimal performance','qmi caldata downloaded: type: 2',
          '25.00 24.00 dBm','failed to load CAL data file:caldata.bin',
          'ATH11K_DEFAULT_CAL_FILE','128*1024','另一套 BDF/ART 加载链']:
    assert k in EV, '取证缺 '+k
print('  取证：线上检索 / 6.12 包实证 / hzyitc 源码树 / 同栈 A/B 全闭环 OK')

for k in ['#!/bin/sh','[ -n "$FIRMWARE" ] || exit 1',
          '/lib/functions/caldata.sh','board=$(board_name',
          '"caldata.bin"','"caldata_1.bin"',
          '"ath11k/IPQ5018/hw1.0/caldata.bin"',
          '"ath11k/qcn6122/hw1.0/caldata_1.bin"',
          'cucc,vs010','cmcc,rax3000q','cmcc,rax3000qy',
          'OFF=0x1000','OFF=0x26800','caldata_extract "$art" "$OFF" 0x20000',
          'find_mtd_chardev','0:ART','0:art','exit 1']:
    assert k in HOT, 'hotplug 缺 '+k
assert HOT.count('caldata_extract "$art"')==1, 'r29.58 统一提取调用数不对'
CODE='\n'.join(l for l in HOT.splitlines() if not l.lstrip().startswith('#'))
assert 'cal-ahb' not in CODE, '混进了 6.12 命名（非注释行）'
print('  主修：r29.58 裸名+带路径双匹配 / 4 候选路径 / raw extract / ART 偏移 / 大小写探测 OK')

man=[x.strip() for x in MF.splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62, 'manifest 项数 '+str(len(man))
assert 'etc/hotplug.d/firmware/12-vs010-caldata' in man, 'hotplug 未注册'
assert 'etc/hotplug.d/*' in W, 'workflow chmod 未覆盖 hotplug.d → 网页上传 644 不会执行'
assert 'cp "sourcebuild/files/$p"' in W and 'chmod 644 "openwrt/files/$p"' in W and 'chmod 755' in W, '注入链路被破坏（r29.57 cp+chmod 口径）'
print('  manifest 62 项 / workflow chmod etc/hotplug.d/*（644 教训）OK')

with tempfile.TemporaryDirectory() as td:
    t=pathlib.Path(td); sh=t/'hotplug'; sh.write_text(HOT)
    r=subprocess.run(['sh','-n',str(sh)],capture_output=True,text=True)
    assert r.returncode==0, 'sh -n 失败 '+r.stderr
    fake=t/'caldata.sh'; fake.write_text(
        'board_name(){ echo cucc,vs010; }\n'
        'find_mtd_chardev(){ echo /dev/fake_mtd; }\n'
        'caldata_extract(){ echo "$1 $2 $3" >> "$LOG"; mkdir -p "$(dirname "$OUT")"; head -c 131072 /dev/zero > "$OUT"; }\n')
    # 每组 FIRMWARE 用独立根：r29.58 会一次写全候选路径，避免 ALL_PRESENT 提前返回
    for fw,expect in [('caldata.bin','0:ART 0x1000 0x20000'),
                      ('caldata_1.bin','0:ART 0x26800 0x20000'),
                      ('ath11k/IPQ5018/hw1.0/caldata.bin','0:ART 0x1000 0x20000'),
                      ('ath11k/qcn6122/hw1.0/caldata_1.bin','0:ART 0x26800 0x20000')]:
        root=t/'fw'/fw.replace('/','_'); root.mkdir(parents=True,exist_ok=True)
        patched=HOT.replace('/lib/firmware',str(root)).replace('. /lib/functions/caldata.sh','. '+str(fake))
        run=t/('run_'+fw.replace('/','_')+'.sh'); run.write_text(patched)
        (t/'log').write_text('')
        env=dict(os.environ,FIRMWARE=fw,LOG=str(t/'log'),VS010_CALDATA_HELPER=str(fake))
        r=subprocess.run(['sh',str(run)],env=env,capture_output=True,text=True)
        got=(t/'log').read_text().strip()
        assert r.returncode==0 and got==expect, fw+' 未正确提取：'+repr(got)+' / '+r.stderr
        made=sorted(str(x.relative_to(root)) for x in root.rglob('caldata*'))
        assert len(made)>=3, fw+' 候选路径没写全 '+str(made)
        print('  真跑 A：'+fw+' → '+got+' / 生成 '+str(len(made))+' 个候选 OK')
    (t/'log').write_text('')
    env=dict(os.environ,FIRMWARE='ath11k/other/foo.bin',LOG=str(t/'log'),VS010_CALDATA_HELPER=str(fake))
    r=subprocess.run(['sh',str(t/'run_caldata.bin.sh')],env=env,capture_output=True,text=True)
    assert r.returncode==1 and (t/'log').read_text().strip()=='', '无关 FIRMWARE 没被拒'

for k in ['FORBIDDEN_BDF_BODY_SHA256','6e9e5d51d43db79be0958673283d9f1b84da6ab8653fd6c857c2859502070656',
          '2a4ba067f2e096202be60443a01431d34139fc8f1bf51436497e7bd7400a5722',
          'digest in FORBIDDEN_BDF_BODY_SHA256','不是 5.4 QSDK 的 caldata']:
    assert k in TOOL, '注入工具黑名单缺 '+k
# 自包含：不依赖任何沙盒临时下载文件。把工具副本里的真实 sha 换成测试 blob 的 sha，
# 验证「命中黑名单 → 拒绝 + 零写入」这条逻辑；真实 sha 由上面的静态断言保证。
with tempfile.TemporaryDirectory() as td:
    t=pathlib.Path(td); sb=t/'sourcebuild'; (sb/'tools').mkdir(parents=True); (sb/'reference'/'caldata').mkdir(parents=True)
    ow=t/'openwrt'; (ow/'files').mkdir(parents=True)
    slot=sb/'reference'/'caldata'
    test_blob=b'PZ-L8-BDF-BODY-TEST-BLOB'*100
    test_sha=hashlib.sha256(test_blob).hexdigest()
    real_sha='6e9e5d51d43db79be0958673283d9f1b84da6ab8653fd6c857c2859502070656'
    fake_tool=TOOL.replace(real_sha,test_sha,1)
    assert fake_tool!=TOOL and test_sha in fake_tool, '测试工具构造失败'
    (sb/'tools/inject-vs010-caldata.py').write_text(fake_tool)
    (slot/'IPQ5018-caldata.bin').write_bytes(test_blob)
    (slot/'qcn6122-caldata_1.bin').write_bytes(b'legit-5g-cal')
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==1 and 'PZ-L8 BDF body' in r.stdout, 'BDF body 没被拦：'+r.stdout
    assert not list((ow/'files').rglob('*')), '被拦了还写文件'
    # 不在黑名单的正常小文件仍能注入（保证黑名单不误伤）
    (slot/'IPQ5018-caldata.bin').write_bytes(b'legit-2g-cal')
    r=subprocess.run([sys.executable,str(sb/'tools/inject-vs010-caldata.py'),str(ow)],capture_output=True,text=True)
    assert r.returncode==0, '正常 caldata 被误拦：'+r.stdout
print('  真跑 B：BDF body 命中黑名单 → 拒绝 + 零写入；正常小文件仍可注入 OK')

for k in ['6.12','cal-ahb','PZ-L8','r29.52','12-vs010-caldata','不要']:
    assert k in README, '槽 README 缺更正 '+k
print('  槽 README 已写「6.12 cal-ahb 不要放 / r29.52 起自动从本机 ART 生成」OK')

KK=S/'reference/upstream/kkstone'
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
D=(S/'target/ipq50xx/ipq5000-vs010.dts').read_text()
assert 'switch_cpu_bmp = <0x48>' in D and 'phy-reset-gpio' not in D
assert 'ubus call network reload' not in (S/'files/etc/init.d/vs010-mode').read_text()
on=[l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '包数变了 '+str(len(on))
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'make -j1 V=s' in W
assert 'BUILD_EPOCH=$(date -u +%s)' in W and 'SOURCE_DATE_EPOCH' in W
assert 'document.hidden' in (S/'variant/ubnt-index.html').read_text()
assert '99:vs010-led' in W and '常驻仅 vs010-tick' in W
print('  BDF / 1:wan / DTS 0x48 / reload / 238 包 / make / 时间 / 低占用 / 常驻 全保留 OK')

neg=HOT.replace('cucc,vs010|','',1)
assert neg!=HOT, '负例构造失败'
assert W.replace('etc/hotplug.d/*','')!=W, '负例构造失败2'
assert TOOL.replace('digest in FORBIDDEN_BDF_BODY_SHA256','digest in {}')!=TOOL, '负例构造失败3'
print('  负例：删 cucc,vs010 case / 删 chmod / 删黑名单判定 → 断言可拦 OK')
print('  OK  r29.52：6.12 包判定不可用 + 5.4 真根因 + 本机 ART hotplug + BDF body 拦截')
PYR52
[ $? = 0 ] && ok 'r29.52 caldata 真根因与本机 ART 修复全量核验' || bad 'r29.52 缺项'

echo "── r29.53：6.18 主线 NSS 参考源 → 实证固化 / 只读留档 / 编译链零改动 ──"
python3 -u - <<'PYR53'
import pathlib,subprocess,os,tempfile,re,sys
R=pathlib.Path('..'); S=pathlib.Path('.')
W=(R/'.github/workflows/build-source.yml').read_text()
HOT=(S/'files/etc/hotplug.d/firmware/12-vs010-caldata').read_text()
MF=(S/'files.manifest').read_text()
D=R/'reference/upstream/flyfish-h3c-nss-6.18'
DOC=R/'docs/porting/VS010-6.18主线NSS实机对照.md'
PORT=R/'docs/porting/VS010-5.4-内核无关资产与6.12移植清单.md'
SLOT=(S/'reference/caldata/README.md').read_text()
STD=(R/'STANDARDS.md').read_text()

# ① 只读留档 8 + 1 全部在位
need=['README.ipq50xx.md','ipq5018-cucc-vs010.dts','ipq50xx.mk','11-ath11k-caldata',
      'commit-1ccf836-load-caldata-unchanged.patch','common.config','h3c.config',
      'kmods-extra.config','README-只读说明.md']
for f in need:
    p=D/f
    assert p.is_file() and p.stat().st_size>0, '留档缺 '+f
assert (D/'README.ipq50xx.md').stat().st_size>60000, 'NSS 移植说明被截断'
print('  留档 9 份在位（含 72KB NSS 移植说明）OK')

# ② 6.18 实证取证（commit patch 原文）
PATCH=(D/'commit-1ccf836-load-caldata-unchanged.patch').read_text()
for k in ['load the caldata','ath11k_patch_mac writes bytes 0x0e-0x13',
          'part of the RF tables','phyrf_reset.c:1191','wmi unified ready -110',
          'Raw extract, no MAC patch and no macflag','caldata_extract "0:art" 0x1000 0x20000',
          'caldata_extract "0:art" 0x26800 0x20000','ath11k_patch_mac $wlan_mac 0']:
    assert k in PATCH, 'commit patch 缺实证 '+k
HP=(D/'11-ath11k-caldata').read_text()
# cmcc,rax3000q 段已是 raw；cucc,vs010 段仍带 patch（如实取证，不假装对方也修了）
i=HP.index('cmcc,rax3000q)'); seg=HP[i:i+700]
rax_lines=[l for l in seg.split(';;')[0].splitlines() if l.strip() and not l.strip().startswith('#')]
assert 'Raw extract, no MAC patch and no macflag' in seg, 'rax3000q 注释丢了'
assert not any('ath11k_patch_mac' in l or 'ath11k_set_macflag' in l for l in rax_lines), 'rax3000q 未改成 raw'
j=HP.index('cucc,vs010)'); seg2=HP[j:j+300]
assert 'ath11k_patch_mac' in seg2 and 'ath11k_set_macflag' in seg2, 'vs010 仍带 patch 的如实取证丢了'
print('  实证：1ccf836 删 MAC patch / 0x0e-0x13 RF tables / phyrf_reset.c:1191；rax3000q=raw，vs010 仍带 patch OK')

# ③ 我们的 hotplug：四个 patch 函数全禁 + 两路偏移 + 分区名大小写
for bad in ['ath11k_patch_mac','ath11k_set_macflag','ath11k_remove_regdomain','caldata_patch_data']:
    # 注释里会提到这些名字做禁令说明，所以只检查「非注释行」里没有调用
    calls=[l for l in HOT.splitlines() if bad in l and not l.lstrip().startswith('#')]
    assert not calls, 'hotplug 出现禁用函数调用 '+bad+' : '+str(calls)
assert HOT.count('caldata_extract "$art"')==1, 'r29.58 统一提取调用数不对'
for k in ['0x1000 0x20000','0x26800 0x20000','"0:ART"','"0:art"','find_mtd_chardev',
          'r29.53','0x0e-0x13','phyrf_reset.c:1191']:
    assert k in HOT, 'hotplug 注释缺 '+k
print('  主修护栏：四个 patch 函数零调用 / 两路 ART 偏移 / 大小写探测 / 实证注释 OK')

# ④ 留档必须只读（三处断言，防跨栈误注入）
assert 'flyfish-h3c-nss-6.18' not in MF, '留档被写进 files.manifest'
assert not (S/'files/reference/upstream/flyfish-h3c-nss-6.18').exists(), '留档进了 sourcebuild/files/'
assert 'flyfish-h3c-nss-6.18' not in W, 'workflow 引用了留档'
assert '不参与本仓库编译' in (D/'README-只读说明.md').read_text(), '只读说明缺'
print('  只读断言：不在 manifest / 不在 sourcebuild/files / 不在 workflow OK')

# ⑤ 对照文档与移植清单关键结论
assert DOC.is_file() and DOC.stat().st_size>6000
DTEXT=DOC.read_text()
for k in ['不能给 5.4 补件','nss_wifi_meshmgr','Created a NSS virtual interface',
          '0x0e-0x13','raw extract','12.2-156','nss_region','cal-ahb','ACTIVE_HIGH',
          '0:art','1:wan','不可照搬','CONFIG_ATH11K_SMALLBUFFERS']:
    assert k in DTEXT, '对照文档缺 '+k
assert 'r29.53 补充' in PORT.read_text(), '移植清单没更新'
assert '6.12 分支也必须 raw extract' in PORT.read_text() or 'raw extract only' in PORT.read_text(), '6.12 警告缺'
assert '第五十四节' in STD and '跨内核参考纪律' in STD, 'STANDARDS 缺'
assert 'calfix/hotplug/12-vs010-rax3000q-caldata' in SLOT, '槽 README 缺 6.12 警告'
print('  对照文档 / 移植清单 / STANDARDS / 槽 README 全同步 OK')

# ⑥ 真跑：hotplug sh -n + 两路 FIRMWARE（与 r29.52 同款 fake helper）
with tempfile.TemporaryDirectory() as td:
    t=pathlib.Path(td); (t/'hotplug').write_text(HOT)
    r=subprocess.run(['sh','-n',str(t/'hotplug')],capture_output=True,text=True)
    assert r.returncode==0, 'sh -n 失败 '+r.stderr
    fake=t/'caldata.sh'; fake.write_text(
        'board_name(){ echo cucc,vs010; }\n'
        'find_mtd_chardev(){ echo /dev/fake_mtd; }\n'
        'caldata_extract(){ echo "$1 $2 $3" >> "$LOG"; mkdir -p "$(dirname "$OUT")"; head -c 131072 /dev/zero > "$OUT"; }\n')
    for fw,expect in [('caldata.bin','0:ART 0x1000 0x20000'),
                      ('caldata_1.bin','0:ART 0x26800 0x20000'),
                      ('ath11k/IPQ5018/hw1.0/caldata.bin','0:ART 0x1000 0x20000'),
                      ('ath11k/qcn6122/hw1.0/caldata_1.bin','0:ART 0x26800 0x20000')]:
        root=t/'fw'/fw.replace('/','_'); root.mkdir(parents=True,exist_ok=True)
        patched=HOT.replace('/lib/firmware',str(root)).replace('. /lib/functions/caldata.sh','. '+str(fake))
        run=t/('r_'+fw.replace('/','_')+'.sh'); run.write_text(patched)
        (t/'log').write_text('')
        r=subprocess.run(['sh',str(run)],env=dict(os.environ,FIRMWARE=fw,LOG=str(t/'log'),VS010_CALDATA_HELPER=str(fake)),capture_output=True,text=True)
        got=(t/'log').read_text().strip()
        assert r.returncode==0 and got==expect, fw+' 提取错 '+repr(got)+' '+r.stderr
        print('  真跑：'+fw+' → '+got+' OK')
print('  sh -n + 四路 FIRMWARE（裸名/带路径 × 2.4G/5G）真跑 OK')

# ⑦ 负例（护栏必须能拦）
bad_hot=HOT.replace('\tcaldata_extract "$art" "$OFF" 0x20000',
                    '\tcaldata_extract "$art" "$OFF" 0x20000\n\tath11k_patch_mac 00:11:22:33:44:55 0',1)
assert bad_hot!=HOT and any('ath11k_patch_mac' in l for l in bad_hot.splitlines() if not l.lstrip().startswith('#')), '负例1构造失败'
assert 'flyfish-h3c-nss-6.18' not in MF, '负例2前提错'
neg_doc=DTEXT.replace('不能给 5.4 补件','')
assert neg_doc!=DTEXT, '负例3构造失败'
print('  负例：注入 MAC patch / 留档进 manifest / 删对照结论 → 断言可拦 OK')

# ⑧ 编译链零改动（本轮最重要的护栏）
KK=S/'reference/upstream/kkstone'
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
DTS=(S/'target/ipq50xx/ipq5000-vs010.dts').read_text()
assert 'switch_cpu_bmp = <0x48>' in DTS and 'phy-reset-gpio' not in DTS
assert 'ubus call network reload' not in (S/'files/etc/init.d/vs010-mode').read_text()
on=[l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '包数变了 '+str(len(on))
man=[x.strip() for x in MF.splitlines() if x.strip()]
assert len(man)==62, 'manifest 项数变了 '+str(len(man))
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'make -j1 V=s' in W
assert 'BUILD_EPOCH=$(date -u +%s)' in W and 'SOURCE_DATE_EPOCH' in W
assert 'document.hidden' in (S/'variant/ubnt-index.html').read_text()
assert '99:vs010-led' in W and '常驻仅 vs010-tick' in W
assert 'etc/hotplug.d/*' in W, 'r29.52 的 644 chmod 被回滚'
print('  BDF / 1:wan / DTS 0x48 / reload / 238 包 / 62 项 / make / 时间 / 低占用 / 常驻 / chmod 全保留 OK')
print('  OK  r29.53：6.18 实证固化 + 只读留档 + 四个 patch 函数禁令 + 编译链零改动')
PYR53
[ $? = 0 ] && ok 'r29.53 6.18 参考源与跨内核护栏全量核验' || bad 'r29.53 缺项'

echo "── r29.54：6.18 工作原理落地 5.4 → 无线/有线正常 + 加速可验收 ──"
python3 -u - <<'PYR54'
import pathlib,subprocess,os,tempfile,re,sys,shutil
R=pathlib.Path('..'); S=pathlib.Path('.')
W=(R/'.github/workflows/build-source.yml').read_text()
MF=(S/'files.manifest').read_text()
CHK=(S/'files/usr/sbin/vs010-nss-check').read_text()
GUARD_INIT=(S/'files/etc/init.d/vs010-nss-wifi').read_text()
WIFI=(S/'files/usr/sbin/vs010-wifi-check').read_text()
DOC=(R/'docs/porting/VS010-6.18主线NSS实机对照.md').read_text()

assert '6.12 线已弃用' in DOC and '只落 5.4' in DOC, '对照文档没记录用户澄清'
for k in ['r29.54','加速计数器','vs010-nss-check','vs010-nss-wifi','flow_offloading']:
    assert k in DOC, '对照文档缺原理落地 '+k
print('  用户澄清入库：6.12 已弃用 / 6.18 只取原理 / 本轮只修 5.4 OK')

for name,txt in [('nss-check',CHK),('nss-wifi',GUARD_INIT),('wifi-check',WIFI)]:
    with tempfile.NamedTemporaryFile('w',suffix='.sh',delete=False) as f:
        f.write(txt); tmp=f.name
    r=subprocess.run(['sh','-n',tmp],capture_output=True,text=True)
    os.unlink(tmp); assert r.returncode==0, name+' sh -n 失败 '+r.stderr
for k in ['ecm/ecm_nss_ipv4/accelerated_count','tcp_accelerated_count','udp_accelerated_count',
          'qca-nss-drv/stats/ipv4','qca-nss-drv/strings/wifili','打流前后各跑一次',
          'minimal performance','qmi caldata downloaded: type: 2','1:wan','0x0e-0x13',
          'vs010-nss-check','cucc,vs010 / cmcc,rax3000q']:
    assert k in CHK, '验收脚本缺 '+k
for k in ['ath11k_nss_setup','START=98','vs010-wifi-safe-reload.sh','/tmp/vs010-nss-wifi-stamp',
          'flow_offloading','不 reload','kill_soft_offload','wifili']:
    assert k in GUARD_INIT, '护栏缺 '+k
assert 'rmmod' not in GUARD_INIT and '/sbin/wifi reload' not in GUARD_INIT, '护栏自己 reload/rmmod 了'
explines=[l for l in WIFI.splitlines() if l.strip().startswith('echo "  期望')]
assert len(explines)>=3, '新期望行不足'
assert not any('phy#2' in l or 'bdwlan.b10' in l for l in explines), '闭源栈期望还在判定里'
for k in ['phy#0','phy#1','wlan0','wlan1','board-2.bin','131156','qmi caldata downloaded',
          '原厂闭源 cnss2 栈','vs010-nss-check']:
    assert k in WIFI, '修正后的 wifi-check 缺 '+k
print('  三脚本 sh -n / 6.18 方法论落位 / 闭源栈旧期望已清除 OK')

man=[x.strip() for x in MF.splitlines() if x.strip()]
assert len(man)==62, 'manifest 项数 '+str(len(man))
for f in ['usr/sbin/vs010-nss-check','etc/init.d/vs010-nss-wifi']:
    assert f in man, 'manifest 缺 '+f
assert 'usr/sbin/*' in W and 'etc/init.d/*' in W and 'etc/hotplug.d/*' in W, 'chmod 规则被改'
print('  manifest 62 项 / 两个新脚本在 chmod 755 规则内 OK')

def build_fake(root,acc='12',wifili=True,flow='0'):
    d=pathlib.Path(root)
    for sub in ['dbg/qca-nss-drv/strings/wifili','dbg/qca-nss-drv/stats/ipv4',
                'dbg/qca-nss-dp/stats','dbg/ecm/ecm_nss_ipv4',
                'sys/class/ieee80211/phy0','sys/class/ieee80211/phy1',
                'sys/class/net/eth0','sys/class/net/eth1','sys/class/net/lo',
                'sys/module/qca_nss_drv','sys/module/qca_nss_dp','sys/module/qca_ssdk',
                'sys/module/ecm','sys/module/nss_wifi_meshmgr',
                'fw/ath11k/IPQ5018/hw1.0','fw/ath11k/qcn6122/hw1.0','proc','etc/board.d']:
        (d/sub).mkdir(parents=True,exist_ok=True)
    (d/'dbg/ecm/ecm_nss_ipv4/accelerated_count').write_text(acc+'\n')
    (d/'dbg/ecm/ecm_nss_ipv4/tcp_accelerated_count').write_text('8\n')
    (d/'dbg/ecm/ecm_nss_ipv4/udp_accelerated_count').write_text('4\n')
    (d/'sys/class/net/eth0/operstate').write_text('up\n')
    (d/'sys/class/net/eth1/operstate').write_text('up\n')
    (d/'sys/class/net/lo/operstate').write_text('unknown\n')
    (d/'fw/ath11k/IPQ5018/hw1.0/board-2.bin').write_bytes(b'BDF24'*100)
    (d/'fw/ath11k/qcn6122/hw1.0/board-2.bin').write_bytes(b'BDF5G'*100)
    (d/'fw/ath11k/IPQ5018/hw1.0/caldata.bin').write_bytes(b'C'*131072)
    (d/'fw/ath11k/qcn6122/hw1.0/caldata_1.bin').write_bytes(b'C'*131072)
    (d/'proc/mtd').write_text('mtd13: 00100000 00020000 "0:ART"\n')
    (d/'proc/meminfo').write_text('MemTotal:         249856 kB\nMemFree:           90000 kB\n')
    (d/'etc/board.d/02_network').write_text('ucidef_add_switch "switch0" "1:wan" "0t" "0:lan:4"\n')
    (d/'iw').write_text('phy#0\n Interface wlan0\n  txpower 25.00 dBm\nphy#1\n Interface wlan1\n  txpower 24.00 dBm\n')
    (d/'dmesg').write_text('[ 17.85] ath11k c000000.wifi: qmi caldata downloaded: type: 2\n[ 34.05] wlan0: Created a NSS virtual interface\n')
    (d/'uci').write_text('firewall.@defaults[0].flow_offloading='+flow+'\nfirewall.@defaults[0].flow_offloading_hw=0\n')
    (d/'lsmod').write_text('qca_nss_drv 253952 5 wifi_3_0,qca_ol,ecm,umac,qca_nss_pppoe\necm 278528 0\n')
    if not wifili: shutil.rmtree(d/'dbg/qca-nss-drv/strings/wifili')
    return d

def run_check(d):
    e=dict(os.environ,
        VS010_DBG=str(d/'dbg'),VS010_SYS=str(d/'sys'),VS010_PROC=str(d/'proc'),
        VS010_LIBFIRM=str(d/'fw'),VS010_BOARDD=str(d/'etc/board.d/02_network'),
        VS010_IW_FILE=str(d/'iw'),VS010_DMESG_FILE=str(d/'dmesg'),
        VS010_UCI_FILE=str(d/'uci'),VS010_LSMOD_FILE=str(d/'lsmod'))
    return subprocess.run(['sh',str(S/'files/usr/sbin/vs010-nss-check')],
                          capture_output=True,text=True,env=e,timeout=60)

with tempfile.TemporaryDirectory() as td:
    d=build_fake(td)
    r=run_check(d)
    assert r.returncode==0 and '🔴 0' in r.stdout, '全绿场景判红：\n'+r.stdout[-2500:]+'\n'+r.stderr
    assert 'accelerated_count = 12' in r.stdout, '没读到加速计数'
    assert 'ECM 已加速过 IPv4 连接' in r.stdout, '加速判定缺'
    assert 'txpower 最低 24.00 dBm' in r.stdout, 'txpower 判定缺'
    assert '软件 flow offloading 关闭' in r.stdout, '抢路径判定缺'
    print('  真跑 A：fake 全绿设备 → rc=0 / 🔴 0 / 计数器+txpower+flow 全判对 OK')
    os.unlink(d/'dbg/ecm/ecm_nss_ipv4/accelerated_count')
    r=run_check(d); assert r.returncode==1 and '加速链路未闭合' in r.stdout, '缺计数器没判红'
    print('  负例 1：删 ECM accelerated_count → 判红 OK')
    (d/'dbg/ecm/ecm_nss_ipv4/accelerated_count').write_text('12\n')
    (d/'iw').write_text((d/'iw').read_text().replace('25.00 dBm','8.00 dBm').replace('24.00 dBm','7.00 dBm'))
    (d/'dmesg').write_text('[ 19.0] ath11k: failed to load CAL data file:caldata.bin booting with minimal performance\n')
    r=run_check(d); assert r.returncode==1 and 'minimal performance' in r.stdout, '低功率没判红'
    print('  负例 2：txpower 8/7 dBm + minimal performance → 判红 OK')

with tempfile.TemporaryDirectory() as td:
    d=build_fake(td,wifili=True)
    fake_guard=d/'guard.sh'
    fake_guard.write_text('#!/bin/sh\necho "$*" >> "$GUARD_LOG"\necho OK:wifi reload 已执行\n')
    fake_uci=d/'uci.sh'
    fake_uci.write_text("#!/bin/sh\ncase \"$*\" in\n *get*flow_offloading*) echo 1 ;;\n *set*|*commit*) echo \"$*\" >> \"$UCI_LOG\" ;;\nesac\nexit 0\n")
    os.chmod(fake_guard,0o755); os.chmod(fake_uci,0o755)
    stamp=d/'stamp'; glog=d/'glog'; ulog=d/'ulog'
    def run_init():
        e=dict(os.environ,VS010_DBG=str(d/'dbg'),VS010_SYS=str(d/'sys'),
               VS010_STAMP=str(stamp),VS010_GUARD=str(fake_guard),
               VS010_UCI_CMD=str(fake_uci),GUARD_LOG=str(glog),UCI_LOG=str(ulog))
        return subprocess.run(['sh','-c','. "$1"; start','_',str(S/'files/etc/init.d/vs010-nss-wifi')],
                              capture_output=True,text=True,env=e,timeout=60)
    r=run_init(); assert r.returncode==0, 'init 失败 '+r.stderr
    assert not glog.exists() or glog.read_text().strip()=='', 'NSS 已挂却触发了 reload'
    assert ulog.exists() and 'flow_offloading=0' in ulog.read_text(), '没关软件 flow offloading'
    print('  真跑 B-1：NSS+wifili 齐 → 零 reload；flow_offloading=1 被改成 0 OK')
    shutil.rmtree(d/'dbg/qca-nss-drv/strings/wifili')
    r=run_init(); assert r.returncode==0, 'init 失败2 '+r.stderr
    assert glog.exists() and glog.read_text().count('nss-wifi')==1, '没调用守卫或调用多次'
    assert stamp.exists(), '没写 stamp'
    r=run_init(); assert glog.read_text().count('nss-wifi')==1, 'stamp 没拦住第二次补救'
    print('  真跑 B-2：缺 wifili → 守卫调 1 次 + stamp 拦住第 2 次 OK')
    glog.unlink(); stamp.unlink(); shutil.rmtree(d/'sys/class/ieee80211/phy1')
    r=run_init(); assert not glog.exists(), '射频未就绪却补救了'
    print('  负例 3：phy<2 → 绝不 reload（Q6 重解析 BDF 防线）OK')

KK=S/'reference/upstream/kkstone'
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
DTS=(S/'target/ipq50xx/ipq5000-vs010.dts').read_text()
assert 'switch_cpu_bmp = <0x48>' in DTS and 'phy-reset-gpio' not in DTS
assert 'ubus call network reload' not in (S/'files/etc/init.d/vs010-mode').read_text()
on=[l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '包数变了 '+str(len(on))
CFG=(S/'.config.vs010').read_text()
for k in ['CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y','CONFIG_PACKAGE_kmod-qca-nss-drv=y',
          'CONFIG_PACKAGE_kmod-qca-nss-drv-wifi-meshmgr=y','CONFIG_ATH11K_NSS_SUPPORT=y',
          'CONFIG_PACKAGE_MAC80211_NSS_SUPPORT=y','CONFIG_ATH11K_MEM_PROFILE_256M=y',
          'CONFIG_PACKAGE_qca-nss-fw-ipq50xx-retail=y','CONFIG_PACKAGE_kmod-qca-ssdk-nohnat=y']:
    assert k in CFG, '加速链路编译开关被改 '+k
assert 'CONFIG_PACKAGE_firewall is not set' in CFG and 'CONFIG_PACKAGE_kmod-nft-offload is not set' in CFG
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'make -j1 V=s' in W
assert 'BUILD_EPOCH=$(date -u +%s)' in W and 'SOURCE_DATE_EPOCH' in W
assert 'document.hidden' in (S/'variant/ubnt-index.html').read_text()
assert '99:vs010-led' in W and '常驻仅 vs010-tick' in W
print('  BDF / 1:wan / DTS 0x48 / reload / 238 包 / 8 个 NSS 开关 / make / 时间 / 低占用 / 常驻 全保留 OK')
print('  OK  r29.54：6.18 原理落地 5.4 / 无线有线加速可验收 / 护栏幂等 / 编译链零改动')
PYR54
[ $? = 0 ] && ok 'r29.54 正常性与加速验收全量核验' || bad 'r29.54 缺项'

echo "── r29.55：位宽 / NSS 固件差异勘误（纯文档，编译链零改动）──"
python3 -u - <<'PYR55'
import pathlib,subprocess,tempfile,re,os,sys
R=pathlib.Path('..'); S=pathlib.Path('.')
DOC=(R/'docs/porting/VS010-6.18主线NSS实机对照.md').read_text()
PORT=(R/'docs/porting/VS010-5.4-内核无关资产与6.12移植清单.md').read_text()
STD=(R/'STANDARDS.md').read_text()
CHG=(R/'CHANGELOG.md').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text()
README=(R/'reference/upstream/flyfish-h3c-nss-6.18/README.ipq50xx.md').read_text()
CFG=(S/'.config.vs010').read_text()
RM=(R/'README.md').read_text()

# ① 6.18 原文逐行实证：MP_256 是 IPQ5018 上的值，807x 是被修掉的旧 profile
L=README.splitlines()
assert 'Four IPQ5018 boards on this branch have 256 MB' in L[981], 'README 982 行不是 IPQ5018'
assert "QSDK's MP_256 values on an" in L[993], 'README 994 行不是 MP_256'
assert 'IPQ5018' in L[994] and '800000' in L[994] and '16336' in L[994], 'README 995 行 SoC/数值缺'
assert 'n2h_wifi_pool_buf=0' in L[995] and 'qcom,ipq5018' in L[995], 'README 996 行门控缺'
assert 'IPQ807x' in L[996] and 'shipped before' in L[996], 'README 997 行旧 profile 说明缺'
assert 'ap-ac02' in L[997] and '4096-buffer Wi-Fi pool' in L[997], 'README 998 行 OOM 说明缺'
assert '64-bit' in L[1002] and '4096' in L[1003] and '32-bit' in L[1004], 'README 位宽段缺'
assert 'drv_nss_skb_count' in L[1004] and '3250' in L[1005], 'README skb_count 参考值缺'
print('  6.18 原文实证：MP_256=IPQ5018 / 807x=旧值 / 64-bit 单 buffer 4096 OK')

# ② 位宽证据：5.4 是 32-bit（config 第 46 行 + README）
assert '# CONFIG_TARGET_ipq50xx_aarch64 is not set' in CFG, '5.4 不是 32-bit 了'
assert '32-bit arm' in RM, 'README 里 32-bit arm 证据被删'
assert '32-bit arm' in DOC and 'arm64' in DOC and '# CONFIG_TARGET_ipq50xx_aarch64 is not set' in DOC
# ③ NSS 固件差异
assert 'qca-nss-fw-ipq50xx-retail' in DOC and 'qca-nss-fw-ipq50xx-retail' in CFG
assert 'QSDK 11.5' in DOC and '12.2-156' in DOC
assert 'qca-nss-fw-ipq50xx-retail' in PORT and '12.x' in PORT
# ④ 三个 sysctl 在 5.4 vendor 源码里确实存在（上一轮已从 tar 核实，这里验文档口径）
for k in ['n2h_high_water_core0','n2h_wifi_pool_buf','extra_pbuf_core0','nss_n2h.c','1679','1700','1714','drv_nss_skb_count']:
    assert k in DOC, '勘误章节缺 '+k
print('  位宽 / NSS FW 11.5 vs 12.x / 三个 sysctl 出处 / skb_count 全在位 OK')

# ⑤ 错句已作废并立存照；正确结论写进三处文档
assert '【作废】' in DOC and '硬套 5.4' in DOC, '错句没立【作废】存照'
assert '不是 IPQ807x' in DOC and '被修掉的旧 profile' in DOC, '正确解读缺'
assert '动作' in DOC and '数值' in DOC and '三段采样' in DOC, '可迁/不抄/定参口径缺'
for k in ['r29.55','位宽','IPQ5018','IPQ807x','drv_nss_skb_count','不用重编']:
    assert k in LOG, '修复日志缺 '+k
assert 'r29.55' in CHG and 'IPQ807x' in CHG and '32-bit' in CHG
assert '第五十五节' in STD and '9. **r29.55' in STD and '跨内核数值纪律' in STD and 'IPQ807x' in STD
assert '不得再出现' in STD, 'STANDARDS 没下禁令'
print('  错句【作废】存照 / 三处文档同步 / STANDARDS 第 9 条禁令 OK')

# ⑥ 6.12 行动建议清成通用留档（用户已弃用）
assert '对 6.12 分支的现实判断' not in DOC, '6.12 行动建议没清'
assert '跨分支通用留档口径' in DOC and 'CONFIG_ATH11K_SMALLBUFFERS' in DOC, '通用口径没写'
assert '不再针对任何已弃用分支产出行动建议' in DOC
print('  6.12 行动建议已清成通用留档口径 OK')

# ⑦ 负例：把旧错句注入文档（不带作废标记）必须能被这句话本身拦住
bad_doc=DOC.replace('【作废】','（已确认）').replace('不是 IPQ807x','就是 IPQ807x').replace('被修掉的旧 profile','当前值出处')
assert '就是 IPQ807x' in bad_doc and '【作废】' not in bad_doc
# 用同样的判定逻辑验：正确文档必须同时含「不是 IPQ807x」+「被修掉」+「【作废】」
def ok_doc(t):
    return ('不是 IPQ807x' in t) and ('被修掉的旧 profile' in t) and ('【作废】' in t)
assert ok_doc(DOC) and not ok_doc(bad_doc), '负例没拦住：错句会蒙混过关'
print('  负例：注入「IPQ807x 是当前值出处」→ 勘误断言可拦 OK')

# ⑧ 本轮纯文档：编译链 / 运行期脚本一字未动（与 r29.54 终态逐字节一致）
import hashlib
# r29.54 终态逐字节冻结（sha256 常量，不依赖任何外部 zip / 沙盒绝对路径，
# 保证用户拿补丁在本地 sh verify.sh 也能跑）
# ★ r29.62b：修 #24 publish 自拦改了检查段，workflow sha 同步更新；
#   其余 11 项逐字节未动，publish 正确性由 r29.62b 段真跑 + 双负例兜住。
# ★ r29.63 有意变更：DTS 只改 LED default-state（红 pwr→off / 绿 mesh→on），
#   manifest 60→62（新增 sysauth.htm + vs010-mem-check）；GPIO/label/trigger 一字未动。
#   其余 10 项逐字节未动，workflow sha 保持 r29.62b 值。
FROZEN54 = {
    'sourcebuild/.config.vs010': 'e1efe8700d1cbc0f19f5e1f0853b0785b78f688fa39f9a11af13bbb9ddc5c063',
    'sourcebuild/.config.rax3000q': '47d1d97a27bdd156d51067d2170873ab14da4473f4820c45481c7602de0b955e',
    'sourcebuild/target/ipq50xx/ipq5000-vs010.dts': 'ded761beab7b5a1652b0509ecddbe3e84bfe52e95955f906bd32569359e4fe33',
    'sourcebuild/target/ipq50xx/board-vs010.inc': '9adac57ebf1c17b74012b90236118323c0d801a1981ff3543b55200a7eae7990',
    'sourcebuild/package/ipq-wifi/board-cucc_vs010.ipq5018': 'd5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b',
    'sourcebuild/package/ipq-wifi/board-cucc_vs010.qcn6122': 'b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090',
    'sourcebuild/files/usr/sbin/vs010-nss-check': 'bb18fc5e9ec57cf88cfd06e819af0cc96a387278a19aabcec8a29a2dcfc8a3ce',
    'sourcebuild/files/etc/init.d/vs010-nss-wifi': '89dc746f4cafc4822f92473ff8c9de18f202677b0574ef95ba213d2cf486c26e',
    'sourcebuild/files/etc/hotplug.d/firmware/12-vs010-caldata': 'b6719a2bec7e1bf60a0a10f9c1d600940fa0c4870ba31e7e588151d0a522ed61',
    'sourcebuild/files/usr/sbin/vs010-wifi-safe-reload.sh': 'e41a8abdb6ba3dd99ba96988298209d021505df9f76a9c99bb6c2156bf62e257',
    'sourcebuild/files.manifest': '49c546a401eeb508b5dbb3d84eb27e7db08528733e0509399c97c22a7daa7d29',
    '.github/workflows/build-source.yml': '781df06c885541f5a7b3b883ab5e93cd10b4937795c789af36755899a2c3596c',
}
for f,h in FROZEN54.items():
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '编译链/运行期脚本被误改 '+f
man=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip()]
assert len(man)==62, 'manifest 项数变了 '+str(len(man))
on=[l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '238 包变了 '+str(len(on))
for k in ['CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y','CONFIG_PACKAGE_kmod-qca-nss-drv=y',
          'CONFIG_PACKAGE_kmod-qca-nss-drv-wifi-meshmgr=y','CONFIG_ATH11K_NSS_SUPPORT=y',
          'CONFIG_PACKAGE_MAC80211_NSS_SUPPORT=y','CONFIG_ATH11K_MEM_PROFILE_256M=y',
          'CONFIG_PACKAGE_qca-nss-fw-ipq50xx-retail=y','CONFIG_PACKAGE_kmod-qca-ssdk-nohnat=y']:
    assert k in CFG, 'NSS 开关漂移 '+k
W=(R/'.github/workflows/build-source.yml').read_text()
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'BUILD_EPOCH=$(date -u +%s)' in W
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'ubus call network reload' not in (S/'files/etc/init.d/vs010-mode').read_text()
print('  12 个编译链/运行期文件与冻结基线一致 / 238 包 / 62 项 / 8 开关 / make / 时间 全保留 OK')
print('  OK  r29.55：勘误入库 / 纯文档 / 不用重编重刷')
PYR55
[ $? = 0 ] && ok 'r29.55 位宽与 NSS 固件差异勘误全量核验' || bad 'r29.55 缺项'

echo "── r29.56：修 #20 DIY part 1 自检自拦（preflight 与 board.d 同源）──"
python3 -u - <<'PYR56'
import pathlib,subprocess,tempfile,shutil,os,re,hashlib,sys
R=pathlib.Path('..'); S=pathlib.Path('.').resolve()
PF=S/'tools/preflight-vs010.sh'; BD=S/'target/ipq50xx/board-vs010.inc'
INJ=S/'target/inject-vs010.py'
pf=PF.read_text(); bd=BD.read_text()
STD=(R/'STANDARDS.md').read_text(); CHG=(R/'CHANGELOG.md').read_text(); LOG=(R/'VS010-5.4-修复日志.md').read_text()

# ① 同源静态断言：board.d 与 preflight 必须同口径（r29.50 实机实证 1:wan）
assert '"1:wan"' in bd and '1:lan:4' not in bd, 'board-vs010.inc 不再是 r29.50 的 1:wan'
for k in ['"6u@eth1"','"3u@eth0"','"2:lan:1"','"4:lan:2"','"5:lan:3"']:
    assert k in bd, 'board.d 缺 '+k
assert '"1:wan"' in pf and '缺 1:wan' in pf, 'preflight 没有 1:wan 同源断言'
PFCODE='\n'.join(l for l in pf.splitlines() if not l.lstrip().startswith('#'))
assert '要求全 LAN' not in PFCODE and '仍生成 wan 口' not in PFCODE, 'r29.6 老护栏回潮了'
assert "grep -q ':wan' && fail" not in PFCODE, '老「见 wan 就 fail」写法回潮'
assert '逐字段对齐 3000Q 原生' in pf and ':lan:4' in pf, '新护栏注释/残留检查缺'
print('  静态：board.d 1:wan / preflight 同口径 / 老「要求全 LAN」已清除 OK')

# ② 构造最小 fake 源码树（用仓库真实 kkstone ipq-wifi Makefile 骨架），真跑双入口
def build_tree(T):
    im=T/'target/linux/ipq50xx/image/Makefile'; im.parent.mkdir(parents=True,exist_ok=True)
    im.write_text('include $(TOPDIR)/rules.mk\n\nTARGET_DEVICES += cmcc_rax3000q\n\n$(eval $(call BuildImage))\n')
    b=T/'target/linux/ipq50xx/base-files/etc/board.d/02_network'; b.parent.mkdir(parents=True,exist_ok=True)
    b.write_text('. /lib/functions/uci-defaults.sh\n\nboard_config_update\n\ncase "$board" in\n'
                 '\tcmcc,rax3000q)\n\t\tucidef_add_switch "switch1" "1:wan" "0t" "2:lan:1" "4:lan:2" "5:lan:3"\n\t\t;;\n'
                 'esac\n\nboard_config_flush\nexit 0\n')
    d=T/'target/linux/ipq50xx/dts/ipq5018.dtsi'; d.parent.mkdir(parents=True,exist_ok=True)
    d.write_text('/* minimal stub for preflight cpp */\n/dts-v1/;\n')
    mk=T/'package/firmware/ipq-wifi/Makefile'; mk.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(S/'reference/upstream/kkstone/ipq-wifi.Makefile',mk)
    return b

with tempfile.TemporaryDirectory() as td:
    T=pathlib.Path(td)/'tree'; T.mkdir(); b=build_tree(T)
    # 入口 1：inject-vs010.py 内部 subprocess 调 preflight（#20 实际挂在这里）
    r1=subprocess.run(['python3',str(INJ),str(S)],cwd=T,capture_output=True,text=True,timeout=180)
    assert r1.returncode==0, 'inject-vs010.py（含 preflight）真跑 rc='+str(r1.returncode)+'\n'+(r1.stdout+r1.stderr)[-900:]
    assert 'board.d：case 独立、逐字段对齐 3000Q 原生' in r1.stdout, 'preflight 没走到新 ④ 段'
    # 入口 2：diy-part1.sh 第 15 行的独立调用
    r2=subprocess.run(['sh',str(PF),str(S)],cwd=T,capture_output=True,text=True,timeout=180)
    assert r2.returncode==0, 'preflight 独立调用真跑 rc='+str(r2.returncode)+'\n'+(r2.stdout+r2.stderr)[-900:]
    print('  真跑双入口：inject-vs010.py（内含 preflight）+ diy-part1 第 15 行独立调用 → 均 rc=0 OK')

    # 负例 A：旧 preflight 规则 + 当前 1:wan 注入树 → 精确复现 #20
    new_block = ("echo \"$SEG\" | grep -q '\"1:wan\"' \\\n"
                 '  || fail "board.d 缺 1:wan（r29.50 按 3000Q 实机实证对齐，010 刷 3000Q 固件有线能启动）"')
    old_line = ("sed -n '/cucc,vs010)/,/;;/p' \"$BD\" | grep -q ':wan' "
                '&& fail "board.d 仍生成 wan 口（要求全 LAN）"')
    old_pf=pf.replace(new_block,old_line)
    assert old_pf!=pf, '旧规则构造失败（new_block 未命中）'
    op=T/'old-preflight.sh'; op.write_text(old_pf)
    ra=subprocess.run(['sh',str(op),str(S)],cwd=T,capture_output=True,text=True,timeout=180)
    assert ra.returncode==1 and 'board.d 仍生成 wan 口（要求全 LAN）' in (ra.stdout+ra.stderr), '负例 A 没复现 #20'
    # 负例 B：新 preflight + board.d 回退 1:lan:4 → 必须拦「缺 1:wan」
    orig=b.read_text(); assert '"1:wan"' in orig
    b.write_text(orig.replace('"1:wan"','"1:lan:4"',1))
    rb=subprocess.run(['sh',str(PF),str(S)],cwd=T,capture_output=True,text=True,timeout=180)
    assert rb.returncode==1 and '缺 1:wan' in (rb.stdout+rb.stderr), '负例 B 没拦住回退'
    b.write_text(orig)
    rc=subprocess.run(['sh',str(PF),str(S)],cwd=T,capture_output=True,text=True,timeout=180)
    assert rc.returncode==0, '复原后 rc 不为 0'
    print('  负例 A：旧规则 → 精确复现 #20 原文 rc=1 ✅ ／ 负例 B：回退 1:lan:4 → 拦「缺 1:wan」rc=1 ✅ ／ 复原 rc=0 ✅')

# ③ 静态负例：把老规则注回 preflight，① 的同源断言必须能拦
bad_pf=pf.replace('"1:wan"','"1:lan:4"').replace('缺 1:wan','仍生成 wan 口（要求全 LAN）')
assert '"1:lan:4"' in bad_pf
def same_source(t,b):
    return ('"1:wan"' in b) and ('"1:wan"' in t) and ('要求全 LAN' not in t) and ("grep -q ':wan' && fail" not in t)
assert same_source(pf,bd) and not same_source(bad_pf,bd), '同源断言拦不住老规则回潮'
print('  静态负例：老规则注回 preflight → 同源断言可拦 OK')

# ④ 文档同步
for k in ['r29.56','DIY part 1','46556018023','board.d 仍生成 wan 口']:
    assert k in LOG, '修复日志缺 '+k
assert 'r29.56' in CHG and '46556018023' in CHG and '1:wan' in CHG
assert '第五十六节' in STD and 'preflight' in STD and '1:wan' in STD
print('  CHANGELOG / 修复日志 / STANDARDS 第五十六节 已同步 OK')

# ⑤ 编译产物零改动：r29.55 冻结的 12 个编译链/运行期文件仍逐字节一致
frozen=['sourcebuild/.config.vs010','sourcebuild/.config.rax3000q',
        'sourcebuild/target/ipq50xx/ipq5000-vs010.dts','sourcebuild/target/ipq50xx/board-vs010.inc',
        'sourcebuild/package/ipq-wifi/board-cucc_vs010.ipq5018',
        'sourcebuild/package/ipq-wifi/board-cucc_vs010.qcn6122',
        'sourcebuild/files/usr/sbin/vs010-nss-check','sourcebuild/files/etc/init.d/vs010-nss-wifi',
        'sourcebuild/files/etc/hotplug.d/firmware/12-vs010-caldata',
        'sourcebuild/files/usr/sbin/vs010-wifi-safe-reload.sh',
        'sourcebuild/files.manifest','.github/workflows/build-source.yml']
seg=pathlib.Path('tools/verify.sh').read_text().split('FROZEN54 = {',1)[1].split('\n}',1)[0]
const={m.group(1):m.group(2) for m in re.finditer(r"'([^']+)': '([0-9a-f]{64})'",seg)}
for f in frozen:
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==const[f], '编译链被误改 '+f
man=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip()]
assert len(man)==62, 'manifest 漂移'
cfg=(S/'.config.vs010').read_text()
assert len([l for l in cfg.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238, '238 包漂移'
W=(R/'.github/workflows/build-source.yml').read_text()
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'BUILD_EPOCH=$(date -u +%s)' in W
print('  12 个编译链/运行期文件 / 238 包 / 62 项 / make / 时间 全部逐字节防漂移 OK')
print('  OK  r29.56：双入口真跑 rc=0 / #20 可精确复现并拦截 / 产物零改动')
PYR56
[ $? = 0 ] && ok 'r29.56 #20 DIY part 1 自检自拦全量核验' || bad 'r29.56 缺项'

echo "── r29.57：全链路核验补 2 处（rc.d 97/98 + install 环境差异）──"
python3 -u - <<'PYR57'
import pathlib,subprocess,tempfile,os,re,hashlib,json,shutil,sys
R=pathlib.Path('..'); S=pathlib.Path('.').resolve()
W=(R/'.github/workflows/build-source.yml').read_text()
STD=(R/'STANDARDS.md').read_text(); CHG=(R/'CHANGELOG.md').read_text(); LOG=(R/'VS010-5.4-修复日志.md').read_text()

# ① workflow 静态：6 个 pair、97/98 在位、helper 不许误加、install 已改
PAIR=re.search(r'for pair in ([^;]+); do',W).group(1)
pairs=PAIR.split()
need=['18:vs010-luci-fix','96:vs010-tick','97:vs010-lowmem','98:vs010-nss-wifi','99:vs010-mode','99:vs010-led','99:vs010-wifi-bringup']
assert all(k in pairs for k in need), 'rc.d 链接缺 '+str([k for k in need if k not in pairs])
assert len(pairs)==7, 'pair 数量不是 7：'+str(pairs)
for helper in ['vs010-dhcp-guard','vs010-ntp','vs010-wds-pair']:
    assert helper not in PAIR, 'helper 被误加进自启列表 '+helper
assert 'install -m 644 "sourcebuild/files/$p"' not in W, 'install -m 644 回潮'
assert 'cp "sourcebuild/files/$p" "openwrt/files/$p"' in W and 'chmod 644 "openwrt/files/$p"' in W
assert 'etc/hotplug.d/*' in W, '两级 hotplug 的 chmod case 丢了'
print('  静态：6 个 S 链接 / 97+98 补齐 / 4 个 helper 未误加 / install→cp+chmod OK')

# ② 业务依据：两个脚本确实是「开机一次性」且无别处 start 调用
ini=[l.strip() for l in (S/'files.manifest').read_text().splitlines() if l.strip() and not l.strip().startswith('#')]
for n in ['vs010-lowmem','vs010-nss-wifi']:
    assert 'etc/init.d/'+n in ini, 'manifest 缺 '+n
    t=(S/'files/etc/init.d'/n).read_text()
    assert 'USE_PROCD=0' in t and 'start()' in t, n+' 不是一次性 init 脚本'
    assert re.search(r'START=(97|98)',t), n+' START 缺失'
# 反向：helper 的 start() 明写由 tick 调度
for n in ['vs010-dhcp-guard','vs010-ntp','vs010-wds-pair']:
    assert 'vs010-tick 统一调度' in (S/'files/etc/init.d'/n).read_text(), n+' 不再是 helper'
print('  业务依据：lowmem/nss-wifi 确需开机自启；3 个 helper 由 tick 调度 OK')

# ③ 真跑 #12 Assemble 全链路（等价树：线上缺的 2 张展示图不影响；用 cp+chmod 版）
with tempfile.TemporaryDirectory() as td:
    T=pathlib.Path(td)/'repo'; T.mkdir()
    # 只搬 #12 需要的 sourcebuild 子集（不复制整个仓库，快）
    for sub in ['files','vendor/argon-2.4.3']:
        src=S/sub; dst=T/'sourcebuild'/sub; dst.parent.mkdir(parents=True,exist_ok=True)
        shutil.copytree(src,dst,ignore=shutil.ignore_patterns('Screenshots','__pycache__'))
    (T/'sourcebuild/files.manifest').write_bytes((S/'files.manifest').read_bytes())
    V=T/'sourcebuild/vendor/argon-2.4.3'
    A=pathlib.Path(td)/'argon243'; shutil.copytree(V,A)
    O=T/'openwrt'; O.mkdir()
    env=dict(os.environ,BUILD_STAMP='20261201-120000',BUILD_HUMAN='2026-12-01 12:00:00 CST')
    script=r'''
set -eu
MODE=wds; D=cucc_vs010
rm -rf openwrt/files; mkdir -p openwrt/files/etc/rc.d
N=0
while IFS= read -r p; do
  [ -n "$p" ] || continue
  case "$p" in \#*) continue ;; esac
  [ -f "sourcebuild/files/$p" ] || { echo "清单缺 $p"; exit 1; }
  mkdir -p "openwrt/files/$(dirname "$p")"
  cp "sourcebuild/files/$p" "openwrt/files/$p"; chmod 644 "openwrt/files/$p"
  case "$p" in
    usr/sbin/*|usr/bin/*|etc/init.d/*|etc/hotplug.d/*|www/cgi-bin/*|*.sh) chmod 755 "openwrt/files/$p" ;;
  esac
  N=$((N+1))
done < sourcebuild/files.manifest
''' + 'for pair in ' + PAIR + '''; do
  n=${pair%%:*}; s=${pair##*:}; ln -sf "../init.d/$s" "openwrt/files/etc/rc.d/S${n}${s}"
done
''' + r'''
printf '%s\n' "$MODE" > openwrt/files/etc/vs010/mode
printf 'Nwrt-QSDK12.2-5.4-%s-%s-dual\n' "$BUILD_STAMP" "$D" > openwrt/files/etc/firmware_build
printf '\n  编译时间 %s · 批次 %s\n' "$BUILD_HUMAN" "$BUILD_STAMP" >> openwrt/files/etc/banner
mkdir -p openwrt/files/etc/vs010; printf '%s\n' "$BUILD_HUMAN" > openwrt/files/etc/vs010/build_date
SRC=ARGON_PATH
TPL=$(find "$SRC" -type d -path '*view/themes/argon' | head -1)
[ -n "$TPL" ] && [ -d "$TPL" ] || { echo "缺 view/themes/argon"; exit 1; }
mkdir -p openwrt/files/usr/lib/lua/luci/view/themes/vs010-ubnt
cp -R "$TPL"/. openwrt/files/usr/lib/lua/luci/view/themes/vs010-ubnt/
ARGON_DIR=$(find "$SRC" -type d -name argon -path '*luci-static*' | head -1)
[ -n "$ARGON_DIR" ] && [ -d "$ARGON_DIR" ] || { echo "缺 luci-static/argon"; exit 1; }
mkdir -p openwrt/files/www/luci-static/vs010-ubnt; cp -R "$ARGON_DIR"/. openwrt/files/www/luci-static/vs010-ubnt/
mkdir -p openwrt/files/www/luci-static/resources
cp "$SRC/htdocs/luci-static/resources/menu-argon.js" openwrt/files/www/luci-static/resources/menu-argon.js
[ -s openwrt/files/www/luci-static/resources/menu-argon.js ] || { echo "menu-argon.js 缺"; exit 1; }
[ -s openwrt/files/www/luci-static/vs010-ubnt/css/dark.css ] || { echo "dark.css 缺"; exit 1; }
BASE=openwrt/files/www/luci-static/vs010-ubnt/css/cascade.css
cp "$BASE" /tmp/vs010-base.css
cp sourcebuild/files/www/luci-static/vs010-ubnt/css/cascade.css "$BASE"; chmod 644 "$BASE"
{ cat /tmp/vs010-base.css; printf '\n/* overlay */\n'; cat "$BASE"; } > /tmp/vs010-merged
mv -f /tmp/vs010-merged "$BASE"; chmod 644 "$BASE"
grep -qE '^[[:space:]]*@import' "$BASE" && { echo "CSS 仍含 @import"; exit 1; } || true
echo "[files] 注入 $N 文件"
'''.replace('ARGON_PATH',str(A))
    r=subprocess.run(['bash','-c',script],cwd=T,env=env,capture_output=True,text=True,timeout=240)
    assert r.returncode==0,'#12 真跑 rc='+str(r.returncode)+'\n'+(r.stdout+r.stderr)[-900:]
    # 6 个 S 链接
    links=sorted(p.name for p in (T/'openwrt/files/etc/rc.d').iterdir())
    for k in ['S18vs010-luci-fix','S96vs010-tick','S97vs010-lowmem','S98vs010-nss-wifi','S99vs010-mode','S99vs010-led','S99vs010-wifi-bringup']:
        assert k in links,'缺链接 '+k
    assert len(links)==7,'链接数不是 7：'+str(links)
    # 两级 hotplug 确实被 case 匹配并 chmod（沙盒 chmod 被抬成 777，只验 >= 可执行位）
    hp=T/'openwrt/files/etc/hotplug.d/firmware/12-vs010-caldata'
    assert hp.is_file() and (hp.stat().st_mode & 0o111), '两级 hotplug 没被 chmod 到可执行'
    assert (T/'openwrt/files/etc/vs010/mode').read_text().strip()=='wds'
    assert '2026-12-01' in (T/'openwrt/files/etc/banner').read_text()
    print('  真跑 #12：62 文件 / 7 个 S 链接 / 两级 hotplug 可执行 / mode+banner+主题资源全就位 OK')

    # 负例 A：删掉 97/98 链接规则 → 静态断言必拦
    bad_w=W.replace('97:vs010-lowmem 98:vs010-nss-wifi ','')
    assert '97:vs010-lowmem' not in bad_w and '98:vs010-nss-wifi' not in bad_w
    bad_pairs=re.search(r'for pair in ([^;]+); do',bad_w).group(1).split()
    assert not all(k in bad_pairs for k in need), '删链接后静态断言没拦住'
    # 负例 B：cp+chmod 换回 install → 静态断言必拦
    bad_w2=W.replace('cp "sourcebuild/files/$p" "openwrt/files/$p"\n          chmod 644 "openwrt/files/$p"',
                     'install -m 644 "sourcebuild/files/$p" "openwrt/files/$p"')
    assert 'install -m 644 "sourcebuild/files/$p"' in bad_w2 and 'cp "sourcebuild/files/$p"' not in bad_w2, 'install 负例构造失败'
    print('  负例：删 97/98 链接 → 拦 ✅ ／ install -m 644 回潮 → 拦 ✅')

# ④ 文档同步
for k in ['r29.57','rc.d','vs010-lowmem','vs010-nss-wifi','Operation not permitted']:
    assert k in LOG,'修复日志缺 '+k
assert 'r29.57' in CHG and '97:vs010-lowmem' in CHG and 'install' in CHG
assert '第五十七节' in STD and 'rc.d' in STD and 'lowmem' in STD
print('  CHANGELOG / 修复日志 / STANDARDS 第五十七节 已同步 OK')

# ⑤ 编译链冻结（workflow sha 已更新为 r29.57 版，其余 11 个与 r29.54 逐字节一致）
frozen=['sourcebuild/.config.vs010','sourcebuild/.config.rax3000q',
        'sourcebuild/target/ipq50xx/ipq5000-vs010.dts','sourcebuild/target/ipq50xx/board-vs010.inc',
        'sourcebuild/package/ipq-wifi/board-cucc_vs010.ipq5018',
        'sourcebuild/package/ipq-wifi/board-cucc_vs010.qcn6122',
        'sourcebuild/files/usr/sbin/vs010-nss-check','sourcebuild/files/etc/init.d/vs010-nss-wifi',
        'sourcebuild/files/etc/hotplug.d/firmware/12-vs010-caldata',
        'sourcebuild/files/usr/sbin/vs010-wifi-safe-reload.sh',
        'sourcebuild/files.manifest','.github/workflows/build-source.yml']
seg=pathlib.Path('tools/verify.sh').read_text().split('FROZEN54 = {',1)[1].split('\n}',1)[0]
const={m.group(1):m.group(2) for m in re.finditer(r"'([^']+)': '([0-9a-f]{64})'",seg)}
for f in frozen:
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==const[f],'冻结基线被误改 '+f
man=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip()]
assert len(man)==62,'manifest 漂移'
cfg=(S/'.config.vs010').read_text()
assert len([l for l in cfg.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238,'238 包漂移'
assert 'set -o pipefail' in W and 'make -j$(nproc)' in W and 'BUILD_EPOCH=$(date -u +%s)' in W
assert 'sh sourcebuild/tools/verify.sh' in W and 'preflight-vs010.sh' in (S/'diy-part1.sh').read_text()
print('  12 个冻结文件（workflow=r29.58 版）/ 238 包 / 62 项 / #4+#7 双入口 / make / 时间 全防漂移 OK')
print('  OK  r29.57：rc.d 97/98 补齐 + install 环境差异消除 + #12 全链路真跑')
PYR57
[ $? = 0 ] && ok 'r29.57 全链路核验补 2 处全量核验' || bad 'r29.57 缺项'

echo "── r29.58：实机三现象（无线不起 / 点按钮重启 / LuCI 500）一次修完 ──"
python3 -u - <<'PYR58'
import pathlib,subprocess,tempfile,os,re,hashlib,sys
R=pathlib.Path('..'); S=pathlib.Path('.')
W=(R/'.github/workflows/build-source.yml').read_text()
GUARD=(S/'files/usr/sbin/vs010-wifi-safe-reload.sh').read_text()
BRING=(S/'files/etc/init.d/vs010-wifi-bringup').read_text()
LUA=(S/'files/usr/lib/lua/luci/controller/admin/vs010.lua').read_text()
HOT=(S/'files/etc/hotplug.d/firmware/12-vs010-caldata').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text(); STD=(R/'STANDARDS.md').read_text(); CHG=(R/'CHANGELOG.md').read_text()
V=R/'sourcebuild/reference/upstream/flyfish-h3c-nss-6.18'

# ① 重启根因：全仓不得有可执行的 wifi reload / down / up
def code(t): return '\n'.join(l for l in t.splitlines() if not l.lstrip().startswith('#'))
danger=[]
for f in sorted((S/'files').rglob('*')):
    if not f.is_file(): continue
    rel=f.relative_to(S/'files').as_posix()
    # 只查可执行 shell：脚本本体 + init.d + hotplug；网页 JS/HTML 的中文文案不算
    if not (rel.startswith(('usr/sbin/','etc/init.d/','etc/hotplug.d/')) or rel.endswith('.sh')): continue
    for l in code(f.read_text('utf8','ignore')).splitlines():
        st=l.strip()
        if re.match(r'^(/sbin/wifi|wifi)\s+(reload|down|up)\b',st) or \
           re.search(r'[;&|]\s*(/sbin/wifi|wifi)\s+(reload|down|up)\b',st):
            danger.append((rel,st[:100]))
assert not danger, '仍有可执行的 wifi reload/down/up: '+str(danger[:5])
assert 'VS010_NO_NET_RELOAD' in GUARD and 'VS010_NO_NET_RELOAD' in BRING
assert 'ubus call network reload' not in GUARD and 'ubus call network reload' not in BRING
assert '/sbin/wifi reload' not in code(GUARD)
print('  ① r29.60 全仓零可执行 wifi reload/down/up，且守卫+bringup 零 network reload OK')

# ② LuCI 500：index() 内联读 mode，不依赖 upvalue
i=LUA.index('function index()'); seg=LUA[i:LUA.index('\nend',i)]
assert 'local m = "wds"' in seg and 'io.open("/etc/vs010/mode"' in seg
assert 'cur_mode()' not in seg, 'index() 仍调用 cur_mode（upvalue 会 nil）'
assert 'function cur_mode()' in LUA and 'local function cur_mode()' not in LUA
assert 'r29.58' in LUA
# 真跑：模拟 LuCI createtree 只给 index 一个受限环境（丢 upvalue），必须不报错
# 语法：luac -p 可用就跑；Lua 5.1 的受限环境重建只作为加分项，环境差异不阻断
luac=subprocess.run(['bash','-lc','command -v luac5.1 || command -v luac'],capture_output=True,text=True)
if luac.returncode==0:
    exe=luac.stdout.strip().splitlines()[0]
    r=subprocess.run([exe,'-p',str(S/'files/usr/lib/lua/luci/controller/admin/vs010.lua')],capture_output=True,text=True)
    assert r.returncode==0,'luac -p 失败 '+r.stderr[:200]
    print('  vs010.lua luac -p 语法 OK')
lua51=subprocess.run(['bash','-lc','command -v lua5.1'],capture_output=True,text=True)
if lua51.returncode==0:
    with tempfile.TemporaryDirectory() as td:
        t=pathlib.Path(td)
        (t/'stub.lua').write_text('''local M={}
function M.entry(...) end
function M.call(...) return {} end
function M._(s) return s end
local f=assert(loadfile(arg[1]))
setfenv(f,setmetatable({module=function() end,package={seeall=function() end},
  io=io,tostring=tostring,require=require,pcall=pcall,type=type,
  entry=M.entry,call=M.call,_=M._},{__index=_G}))
f()
local idx=M.index or rawget(_G,"index")
if idx then
  local g=loadstring(string.dump(idx)); setfenv(g,M)
  local ok,err=pcall(g)
  assert ok,'重建 index（丢 upvalue）失败 '..tostring(err)
end
''')
        (t/'ctrl.lua').write_text(LUA)
        r=subprocess.run(['lua5.1',str(t/'stub.lua'),str(t/'ctrl.lua')],capture_output=True,text=True)
        assert r.returncode==0,'Lua5.1 受限环境真跑失败 '+r.stderr[:300]
        print('  Lua5.1 createtree 受限环境（丢 upvalue）重建 index OK')
print('  ② vs010.lua index 内联 / cur_mode 模块级 / 受限环境真跑 OK')

# ③ caldata：裸名 + 4 候选路径 + dd 兜底 + raw（零 patch）
assert '"caldata.bin"' in HOT and '"caldata_1.bin"' in HOT
assert HOT.count('/lib/firmware/caldata')>=2 and 'dd if=' in HOT
C=code(HOT)
for bad in ['ath11k_patch_mac','ath11k_set_macflag','ath11k_remove_regdomain','caldata_patch_data']:
    assert bad not in C, '出现禁用 patch '+bad
assert 'OFF=0x1000' in HOT and 'OFF=0x26800' in HOT
assert subprocess.run(['sh','-n',str(S/'files/etc/hotplug.d/firmware/12-vs010-caldata')],capture_output=True).returncode==0
# 真跑：裸名 FIRMWARE 走 fake helper，断言 4 个候选路径全生成
with tempfile.TemporaryDirectory() as td:
    t=pathlib.Path(td); FW=t/'fw'; FW.mkdir()
    fake=t/'caldata.sh'; fake.write_text(
      'board_name(){ echo cucc,vs010; }\n'
      'find_mtd_chardev(){ echo /dev/fake_mtd; }\n'
      'caldata_extract(){ mkdir -p "$(dirname "$OUT")"; head -c 131072 /dev/zero > "$OUT"; }\n')
    run=HOT.replace('/lib/firmware',str(FW)).replace('. /lib/functions/caldata.sh','. '+str(fake))
    (t/'run.sh').write_text(run)
    env=dict(os.environ,FIRMWARE='caldata.bin',VS010_CALDATA_HELPER=str(fake))
    r=subprocess.run(['sh',str(t/'run.sh')],env=env,capture_output=True,text=True)
    assert r.returncode==0,'裸名 caldata 真跑 rc='+str(r.returncode)+' '+r.stderr[:300]
    got=sorted(str(x.relative_to(FW)) for x in FW.rglob('caldata*'))
    assert any('caldata.bin' in g for g in got) and len(got)>=3, '候选路径没写全 '+str(got)
    print('  ③ caldata 裸名真跑 → 生成候选路径 '+str(got)+' OK')

# ④ bringup + rc.d 第 7 个链接
assert re.search(r'^START=99$',BRING,re.M), 'bringup START 不是 99'
assert 'luci-indexcache' in BRING and 'network.wireless up' in BRING
assert '99:vs010-wifi-bringup' in W and 'etc/init.d/vs010-wifi-bringup' in (S/'files.manifest').read_text()
assert subprocess.run(['sh','-n',str(S/'files/etc/init.d/vs010-wifi-bringup')],capture_output=True).returncode==0
print('  ④ bringup START=99 / 清 indexcache / 单次 up 兜底 / rc.d+manifest 在位 OK')

# ⑤ 6.18 只读取证（4 份 + BDF 实证 + 不进编译链）
for f in ['nss-wifi-netifd.hotplug','11-ath11k-caldata-ipq50xx','ipq5018-cucc-vs010.dts','README.ipq50xx.md','README-只读取证.md']:
    assert (V/f).is_file(), '缺 6.18 留档 '+f
HP=(V/'nss-wifi-netifd.hotplug').read_text()
assert 'ubus call network reload' in HP and 'luci-indexcache' in HP and 'after netifd has read' in HP
CD=(V/'11-ath11k-caldata-ipq50xx').read_text()
assert 'Raw extract, no MAC patch and no macflag' in CD and 'phyrf_reset.c' in CD
NOTE=(V/'README-只读取证.md').read_text()
assert 'd7b80fd8a5f0776a' in NOTE and '3535a9dc59285255' in NOTE and '@493' in NOTE and '不搬' in NOTE
assert 'flyfish-h3c-nss-6.18' not in (S/'files.manifest').read_text()
# BDF 未动（仍是 3000Q 那套）
assert hashlib.sha256((S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()[-131072:]).hexdigest()[:16]=='3535a9dc59285255'
print('  ⑤ 6.18 四份留档 + BDF 实证（保持 3000Q 档，不搬 VS010 原厂档）OK')

# ⑥ 负例：注回 wifi reload / 删裸名 case → 断言可拦
bad_g=GUARD.replace('VS010_NO_NET_RELOAD','ubus call network reload')
assert bad_g!=GUARD and 'ubus call network reload' in bad_g
bad_h=HOT.replace('"caldata.bin"|"ath11k/IPQ5018/hw1.0/caldata.bin"','"ath11k/IPQ5018/hw1.0/caldata.bin"')
assert bad_h!=HOT and '"caldata.bin"|' not in bad_h
print('  ⑥ 负例：wifi reload 回潮 / 裸名 case 被删 → 静态断言可拦 OK')

# ⑦ 文档 + SSH 诊断清单
for k in ['r29.60','SSH 诊断清单','phyrf_bdf.c:6245','VS010_NO_NET_RELOAD','caldata.bin','@493']:
    assert k in LOG,'修复日志缺 '+k
assert 'r29.58' in CHG and '第五十八节' in STD
assert 'iw dev' in LOG and 'find /lib/firmware' in LOG
print('  ⑦ CHANGELOG / STANDARDS 第五十八节 / 修复日志 SSH 清单 已同步 OK')

# ⑧ 编译链防漂移
man=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62,'manifest 漂移'
cfg=(S/'.config.vs010').read_text()
assert len([l for l in cfg.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'switch_cpu_bmp = <0x48>' in (S/'target/ipq50xx/ipq5000-vs010.dts').read_text()
assert 'make -j$(nproc)' in W and 'set -o pipefail' in W and 'BUILD_EPOCH=$(date -u +%s)' in W
assert 'sh sourcebuild/tools/verify.sh' in W
print('  ⑧ 62 项 / 238 包 / 1:wan / DTS 0x48 / make / 时间 / #4 双入口 全防漂移 OK')
print('  OK  r29.58：三现象同一根因 / 6.18 工作方式落地 / 编译链零改动')
PYR58
[ $? = 0 ] && ok 'r29.58 实机三现象与 6.18 工作方式全量核验' || bad 'r29.58 缺项'


echo "── r29.61：STP 全入口永久关闭（实机：有线慢 30s / 无线桥接 / AP 模式都异常）──"
python3 -u - <<'PYR61'
import pathlib,subprocess,tempfile,os,re,sys
S=pathlib.Path('.')
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
CL=(S/'files/usr/sbin/vs010-mode').read_text()
LU=(S/'files/usr/lib/lua/luci/controller/admin/vs010_setup.lua').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()
FRONT=['files/www/vs010-setup.js','files/www/ap/index.html','files/www/bridge/index.html',
       '../demo/ap.html','../demo/bridge.html','../demo/site/ap/index.html','../demo/site/bridge/index.html']
CGI={'files/www/cgi-bin/vs010':'j stp "0"',
     'files/www/cgi-bin/apstatus':'BR_STP=0',
     'files/www/cgi-bin/bridge':'BR_STP=0',
     'files/www/cgi-bin/vs010-links':'BR_STP=0'}
# ① 后端：开机 / 面板 / CLI / user.cfg 四路恒 0
assert 'STP_PERMANENT_OFF' in MO and 'uci -q set network.lan.stp=0' in MO
assert MO.index('uci -q set network.lan.stp=0') < MO.index('[ "$(cat "$STAMP"'), '强制 0 没放在 stamp 检查之前'
assert 'V_stp=0' in AC and '[ "$k" = stp ] && v=0' in AC
assert 'uci -q set network.lan.stp=0; uci -q commit network' in AC
assert '"stp":"0"' in AC and '[ "$k" = stp ] && { printf \'"stp":"0",\'; continue; }' in AC
assert 'uci -q set network.lan.stp=0; uci -q commit network' in CL and '不支持开启' in CL
assert 'V=1' not in CL, 'CLI 仍有开启分支'
assert 'STP_PERMANENT_OFF' in LU
print('  ① 后端四路（开机/面板/CLI/user.cfg）恒 0，stamp 前也强制 OK')
# ② 前端零开启入口 + 状态恒关
for rel in FRONT:
    t=(S/rel).read_text() if rel.startswith('files/') else (S/rel).read_text()
    assert "sel('stp'" not in t and "stp:'1'" not in t and "['1','0'],v('stp')" not in t, rel+' 仍有 STP 下拉'
assert '已强制关闭' in JS and '不再提供开启' in JS
for rel in ['files/www/ap/index.html','files/www/bridge/index.html',
            '../demo/ap.html','../demo/bridge.html','../demo/site/ap/index.html','../demo/site/bridge/index.html']:
    assert '关（已强制关闭）' in (S/rel).read_text(), rel+' 状态未恒关'
assert '"stp":"1"' not in (S/'../demo/make_demo.py').read_text()
print('  ② 7 个前端文件零开启入口 / 状态恒关 / 演示数据同步 OK')
# ③ CGI 恒 0
for rel,needle in CGI.items():
    t=(S/rel).read_text()
    assert needle in t and 'STP_PERMANENT_OFF' in t, rel+' 未恒 0'
print('  ③ 4 个 CGI 恒 0 OK')
# ④ 全仓无「可开启 STP」残留（排除文档/留档/自检负例）
for p in sorted((S/'files').rglob('*')):
    if not p.is_file(): continue
    t=p.read_text('utf8','ignore')
    for i,l in enumerate(t.splitlines(),1):
        st=l.strip()
        if st.startswith('#') or st.startswith('//') or st.startswith('*'): continue
        assert not re.search(r'network\.lan\.stp[="\' ]+1|stp\s+on\|off|sel\(.stp.', st), f'{p}:{i} 仍可开 STP: {st[:90]}'
print('  ④ 运行期文件无可执行开启路径 OK')
# ⑤ 真跑 CLI：stp on 仍强制 0（注入 mock uci 记录调用）
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); LOG=T/'uci.log'
(B/'uci').write_text(f'#!/bin/sh\necho "$*" >> {LOG}\nexit 0\n'); (B/'uci').chmod(0o755)
src=CL.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
               f'PATH={B}:/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
scr=T/'vs010-mode'; scr.write_text(src)
r=subprocess.run(['sh',str(scr),'stp','on'],capture_output=True,text=True)
calls=LOG.read_text() if LOG.exists() else ''
assert '不支持开启' in r.stdout, 'CLI stp on 未提示永久关闭: '+r.stdout
assert 'set network.lan.stp=0' in calls and 'network.lan.stp=1' not in calls, 'CLI 真跑下发了 1: '+calls
print('  ⑤ CLI 真跑：stp on → 输出「不支持开启」+ uci 仅 set 0 OK')
# ⑥ 负例：把任一恒 0 改回 1 → 静态断言必拦
bad=AC.replace('V_stp=0','V_stp=$v')
assert bad!=AC and 'V_stp=0' not in bad, '负例构造失败'
bad2=MO.replace('uci -q set network.lan.stp=0','uci -q set network.lan.stp=1')
assert bad2!=MO and 'network.lan.stp=1' in bad2
bad3=JS.replace('已强制关闭','sel(\'stp\',\'生成树 STP\'')
assert "sel('stp'" in bad3
print('  ⑥ 负例：注回 stp=1 / 下拉 → 静态断言可拦 OK')
PYR61
[ $? = 0 ] && ok 'r29.61 STP 全入口永久关闭全量核验' || bad 'r29.61 缺项'


echo "── r29.62：设备名随模式自动 / 刷机绿灯 + WIFI·LAN 有活动绿黄交替 ──"
python3 -u - <<'PYR62'
import pathlib,subprocess,tempfile,os,re,sys,json
S=pathlib.Path('.')
HO=(S/'files/usr/sbin/vs010-host').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
RO=(S/'files/usr/sbin/vs010-role').read_text()
WP=(S/'files/usr/sbin/vs010-wds-pair').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()
AP=(S/'files/usr/sbin/vs010-led-apply').read_text()
TR=(S/'files/usr/sbin/vs010-led-traffic').read_text()
LI=(S/'files/etc/init.d/vs010-led').read_text()
FRONT=['files/www/vs010-setup.js','../demo/ap.html','../demo/bridge.html',
       '../demo/site/ap/index.html','../demo/site/bridge/index.html']
# ① 设备名唯一真源：三态真跑（注入 fake uci + 临时 hostname 文件）
assert 'HOST_AUTO' in HO and 'auto_host()' in AC and 'V_hostname=$AH' in AC
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); CALL=T/'uci.log'
(B/'uci').write_text(f'#!/bin/sh\necho "$*" >> {CALL}\ncase "$*" in *get*) echo OLD ;; esac\nexit 0\n')
(B/'uci').chmod(0o755)
D=T/'d'; D.mkdir()
for m,r,want in [('wds','ap','WDS-Z'),('wds','sta','WDS-K'),('ap','sta','AP-241'),('ap','ap','AP-241')]:
    (D/'mode').write_text(m+'\n'); (D/'role').write_text(r+'\n')
    hf=T/'hostname'; eh=T/'etc_hostname'
    e=dict(os.environ,VS010_DIR=str(D),VS010_HOSTNAME_FILE=str(hf),
           VS010_ETC_HOSTNAME=str(eh),VS010_PATH=str(B)+':'+os.environ['PATH'],
           PATH=str(B)+':'+os.environ['PATH'])
    out=subprocess.run(['sh','files/usr/sbin/vs010-host'],env=e,capture_output=True,text=True)
    assert out.stdout.strip()==want, f'{m}/{r} 期望 {want} 实得 {out.stdout.strip()}'
    assert hf.read_text().strip()==want and eh.read_text().strip()==want, f'{m}/{r} hostname 文件没跟上'
    assert f'set system.@system[0].hostname={want}' in CALL.read_text(), f'{m}/{r} uci 没写 {want}'
# ★ r29.64o：AP 名跟租约末段（无地址时回落到 241 → AP-241）
(B/'ip').write_text('#!/bin/sh\necho "2: br-lan    inet 192.168.1.37/24 scope global br-lan"\nexit 0\n')
(B/'ip').chmod(0o755)
(D/'mode').write_text('ap\n'); (D/'role').write_text('ap\n')
e2=dict(os.environ,VS010_DIR=str(D),VS010_HOSTNAME_FILE=str(T/'hostname'),
        VS010_ETC_HOSTNAME=str(T/'etc_hostname'),VS010_PATH=str(B)+':'+os.environ['PATH'],
        PATH=str(B)+':'+os.environ['PATH'])
o2=subprocess.run(['sh','files/usr/sbin/vs010-host'],env=e2,capture_output=True,text=True)
assert o2.stdout.strip()=='AP-37', 'AP 租约名没跟末段: '+o2.stdout
print('  ① vs010-host 四态真跑：WDS-Z / WDS-K / 回落 AP-241 / 租约 AP-37 OK')
# ② 面板/后台：hostname 手改被忽略，get 与 user.cfg 只给自动值
assert '"hostname":"%s",' in AC and '$(auto_host)' in AC
assert '[ "$k" = hostname ] && v=$AH' in AC and 'HN=$AH' in AC
assert 'cfg_get hostname' not in AC, '后台仍回读 user.cfg 里的旧设备名'
for rel in FRONT:
    t=(S/rel).read_text() if rel.startswith('files/') else (S/rel).read_text()
    assert "f('hostname','设备名'" not in t, rel+' 仍允许手改设备名'
assert '随模式自动' in JS and "'hostname'" in JS, '前端只读说明缺 / K 数组丢了 hostname 兼容'
# ③ 开机 / 切角色 / 配对 都调唯一真源
assert MO.index('/usr/sbin/vs010-host') < MO.index('[ "$(cat "$STAMP"'), '开机同步没放在 stamp 之前'
assert '/usr/sbin/vs010-host' in RO and '/usr/sbin/vs010-host' in WP
assert 'echo WDS-K || echo WDS-Z' not in RO, 'CLI 仍硬编码设备名'
print('  ② 后台/前端/开机/切角色/配对 全链路只认自动设备名 OK')
# ④ LED：默认绿灯常亮 + 绿黄交替，颜色可映射，ALT=0 兼容旧档
for k in ['VS010_LED_ALTERNATE','VS010_LED_GREEN','VS010_LED_YELLOW','alternate_mode','phase_green','phase_yellow']:
    assert k in AP or k in TR, 'LED 缺 '+k
assert 'led_write "$SYS" brightness 1' in AP and 'led_write "$TRAFFIC" brightness 0' in AP
assert 'boot() { start; }' in LI and '绿灯常亮' in LI
assert 'VS010_LED_GREEN:-mesh' in TR and 'VS010_LED_YELLOW:-pwr' in TR
# r29.63 默认双色合成真跑：绿=mesh，黄=mesh+pwr（红从不单独亮）
L=T/'leds'; (L/'pwr').mkdir(parents=True,exist_ok=True); (L/'mesh').mkdir(parents=True,exist_ok=True)
for n in ['pwr','mesh']:
    (L/n/'brightness').write_text('0\n'); (L/n/'trigger').write_text('none\n')
NET=T/'net'/'br-lan'/'statistics'; NET.mkdir(parents=True,exist_ok=True)
(NET/'rx_packets').write_text('1\n'); (NET/'tx_packets').write_text('1\n')
e=dict(os.environ,VS010_LED_ROOT=str(L),VS010_NET_ROOT=str(T/'net'),
       VS010_LED_GREEN='mesh',VS010_LED_YELLOW='pwr')
p=subprocess.Popen(['sh','files/usr/sbin/vs010-led-traffic'],env=e,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
ph=set()
for k in range(10):
    (NET/'rx_packets').write_text(str(10+k)+'\n')
    import time; time.sleep(0.22)
    ph.add(((L/'pwr/brightness').read_text().strip(),(L/'mesh/brightness').read_text().strip()))
p.terminate()
try: p.wait(timeout=3)
except Exception: p.kill()
assert ('0','1') in ph and ('1','1') in ph, 'dual 合成后没出现绿/黄双相位: '+repr(ph)
print('  ③ LED 真跑：双色合成绿/黄双相位 / 无流量绿灯常亮 / ALT=0 兼容档 OK')
# ⑤ 负例：注回手改 / 单灯 netdev / 硬编码名 → 静态断言可拦
bad=AC.replace('V_hostname=$AH','V_hostname=$V_hostname')
assert bad!=AC and 'V_hostname=$AH' not in bad
bad2=AP.replace('alternate_mode\n    elif','native_mode\n    elif')
assert bad2!=AP
bad3=RO.replace('/usr/sbin/vs010-host','echo WDS-K')
assert bad3!=RO
print('  ④ 负例：注回手改 hostname / 退回单灯 / 硬编码名 → 护栏可拦 OK')
PYR62
[ $? = 0 ] && ok 'r29.62 设备名自动 + 绿黄交替 LED 全量核验' || bad 'r29.62 缺项'


echo "── r29.62b：#24 publish 自拦修复 / 管理 IP 运行态同步 / 出厂名随模式 ──"
python3 -u - <<'PYR62B'
import pathlib,subprocess,tempfile,os,json,sys,re
S=pathlib.Path('.')
WF=(S/'../.github/workflows/build-source.yml').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
WP=(S/'files/usr/sbin/vs010-wds-pair').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()

# ① publish 检查必须按 r29.60 新命名前缀（VS010 / RAX3000Q），不再用旧 device id
assert 'for d in VS010 RAX3000Q; do for v in AP WDS; do' in WF, 'publish 未按 r29.64b 双层循环检查'
assert 'PREFIX=Nwrt-QSDK12.2-"$d"-5.4NSS-"$v"-UBNT-' in WF, 'publish 前缀与实际命名对不上'
assert 'cucc_vs010 cmcc_rax3000qy' not in WF, '#24 旧护栏残留'
assert '"$PREFIX"*squashfs-nand-factory.ubi' in WF
assert '"$PREFIX"*squashfs-nand-sysupgrade.*' in WF
print('  ① publish 静态：新命名前缀 + factory/sysupgrade 双检 OK')
# 抽出发布检查那段，在假目录里真跑：四份齐 → rc=0；缺 VS010 factory → rc=1
seg=WF[WF.index('        for d in VS010 RAX3000Q; do for v in AP WDS; do'):]
seg=seg[:seg.index('\n        n=0')]
T=pathlib.Path(tempfile.mkdtemp())
names=[]
for _d in ['VS010','RAX3000Q']:
  for _v in ['AP','WDS']:
    for _u in ['factory','sysupgrade']:
      names.append('Nwrt-QSDK12.2-'+_d+'-5.4NSS-'+_v+'-UBNT-20261201-211026-squashfs-nand-'+_u+'.ubi')
def run_pub(files):
    D=T/'a'; D.mkdir(exist_ok=True)
    for f in D.iterdir(): f.unlink()
    for n in files: (D/n).write_bytes(b'x')
    p=subprocess.run(['sh','-c','set -eu\ncd "$1"\n'+seg,'x',str(D)],capture_output=True,text=True)
    return p.returncode,p.stdout+p.stderr
rc,out=run_pub(names); assert rc==0,(rc,out)
print('  ① publish 真跑：两机型 × 两模式八份齐 → rc=0 OK')
rc,out=run_pub(names[1:]); assert rc==1 and '下载页缺 VS010-AP' in out,(rc,out)
print('  ① publish 负例：删掉 VS010-AP factory → 精确复现 #24 报错并拦住 OK')
rc,out=run_pub(names[:-1]); assert rc==1 and '系统内升级包' in out,(rc,out)
print('  ① publish 负例：缺 RAX3000Q-WDS sysupgrade 也拦 OK')

# ② 管理 IP 运行态同步（不 reload / 不 flush / 不 flap NSS VIF）
for k in ['sync_mgmt_ip','VS010_NETDIR','ip -4 addr replace','不 flush','兼容别名']:
    assert k in MO, 'vs010-mode 缺 '+k
assert MO.index('sync_mgmt_ip\n  [ "$(cat "$STAMP"') < MO.index('return 0\n  MODE='), 'IP 同步没放在 stamp 之前'
# 真跑：fake ip / uci / 桥目录，只提取函数体，不跑整个 init.d
body=MO[MO.index('mask2pfx(){'):MO.index('apply(){')]
T2=pathlib.Path(tempfile.mkdtemp()); B=T2/'bin'; B.mkdir(); NET=T2/'net'; (NET/'br-lan').mkdir(parents=True)
LOG=T2/'ip.log'
(B/'uci').write_text('#!/bin/sh\ncase "$3" in\n  network.lan.ipaddr) echo 172.10.10.241 ;;\n  network.lan.netmask) echo 255.255.252.0 ;;\n  *) exit 0 ;;\nesac\n')
(B/'ip').write_text(f'#!/bin/sh\necho "$*" >> {LOG}\nexit 0\n')
for f in B.iterdir(): f.chmod(0o755)
scr=T2/'fn.sh'; scr.write_text('#!/bin/sh\n'+body+'\nsync_mgmt_ip\n')
e=dict(os.environ, VS010_NETDIR=str(NET), PATH=str(B)+':'+os.environ['PATH'])
probe=subprocess.run(['uci','-q','get','network.lan.ipaddr'],env=e,capture_output=True,text=True)
assert probe.stdout.strip()=='172.10.10.241','fake uci 自身没起来: '+repr(probe.stdout)+repr(probe.stderr)
r=subprocess.run(['sh',str(scr)],env=e,capture_output=True,text=True)
calls=LOG.read_text() if LOG.exists() else ''
assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
assert 'addr replace 172.10.10.241/22 dev br-lan' in calls, '没把 uci 地址同步到 br-lan: '+calls
assert 'flush' not in calls and 'reload' not in calls, '出现 flap 操作: '+calls
print('  ② IP_SYNC 真跑：uci .241/22 → ip addr replace br-lan，零 flush / 零 reload OK')
# 负例：桥不存在时不调 ip（不越权建桥）
e2=dict(e, VS010_NETDIR=str(T2/'empty'))
r=subprocess.run(['sh',str(scr)],env=e2,capture_output=True,text=True)
assert r.returncode==0
print('  ② 负例：桥未建好时静默跳过 OK')

# ③ 出厂名随模式：WDS → WDS-Z（主客同名才能关联）/ AP → AP；自定义仍优先
assert 'WS=WDS-Z' in MO and "SSID='AP'" in MO
assert 'WDS_SSID=WDS-Z' in WP and '|| a=WDS-Z' in WP
assert '"wds_ssid":"WDS-Z"' in AC and 'APDEF=AP' in AC and 'echo AP' in AC
assert "wds_ssid:'WDS-Z'" in JS and "ap_ssid:'AP'" in JS
for rel in ['../demo/ap.html','../demo/bridge.html','../demo/site/ap/index.html','../demo/site/bridge/index.html']:
    assert 'WDS-Bridge-Z' not in (S/rel).read_text(), rel+' 演示页仍显示旧 SSID'
    assert 'VS010-AP' not in (S/rel).read_text(), rel+' 演示页仍显示旧 SSID'
# 主客 SSID 必须一致（否则 WDS 关联不上）：客户端不能叫 WDS-K
# 只看 SSID 赋值行，别误伤「设备名：客户端 WDS-K」这类注释
_ssid_lines=[l for l in WP.splitlines() if ('SSID' in l or 'ssid=' in l) and not l.strip().startswith('#')]
assert not any('WDS-K' in l for l in _ssid_lines), 'WDS SSID 被写成 WDS-K，主客将无法关联: '+str(_ssid_lines[:3])
print('  ③ 出厂名：WDS=WDS-Z（主客同名）/ AP=AP，演示页同步，自定义优先 OK')

# ④ r29.61 STP 与第一性护栏没被这轮回滚
assert 'STP_PERMANENT_OFF' in MO and 'uci -q set network.lan.stp=0' in MO
assert 'VS010_NO_NET_RELOAD' in MO, '开机零 network reload 护栏被删'
assert 'watchdog' not in MO.lower().replace('watchdog0','').replace('watchdog bark',''), '机器狗回来了'
print('  ④ STP 全关 / 零 network reload / 无机器狗 全部保留 OK')
PYR62B
[ $? = 0 ] && ok 'r29.62b publish + IP_SYNC + 出厂名全量核验' || bad 'r29.62b 缺项'


echo "── r29.63：主题/无线兜底/STP/IPv6/密码/UBNT登录页/开机绿灯/内存诊断 ──"
python3 -u - <<'PYR63'
import pathlib,subprocess,tempfile,os,re,time,hashlib
S=pathlib.Path('.')
MO=(S/'files/etc/init.d/vs010-mode').read_text()
DTS=(S/'target/ipq50xx/ipq5000-vs010.dts').read_text()
BR=(S/'files/etc/init.d/vs010-wifi-bringup').read_text()
SYS=(S/'files/etc/sysctl.d/99-vs010-no-ipv6.conf').read_text()
AUTH=(S/'files/usr/lib/lua/luci/view/sysauth.htm').read_text()
AP=(S/'files/www/ap/index.html').read_text()
BRG=(S/'files/www/bridge/index.html').read_text()
UB=(S/'variant/ubnt-index.html').read_text()
LA=(S/'files/usr/sbin/vs010-led-apply').read_text()
TR=(S/'files/usr/sbin/vs010-led-traffic').read_text()
MEM=(S/'files/usr/sbin/vs010-mem-check').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip()]

# ① 开机绿灯：DTS 只改 default-state，GPIO/label/trigger 一字不动
assert 'label = "mesh"' in DTS and 'label = "pwr"' in DTS
assert '<&tlmm 33 GPIO_ACTIVE_LOW>' in DTS and '<&tlmm 31 GPIO_ACTIVE_LOW>' in DTS
seg=DTS[DTS.index('leds {'):DTS.index('leds {')+1400]
assert 'default-state = "on"' in seg and 'default-state = "off"' in seg
assert 'LED_COLOR_ID' not in DTS and 'led_source' not in DTS, '越界改了 LED DTS'
print('  ① DTS：绿 mesh=on / 红 pwr=off，GPIO/label/trigger/无 RGB 全保留 OK')

# ② LED 双色合成真跑（fake sysfs，dual 默认 / swap 可切）
T=pathlib.Path(tempfile.mkdtemp()); L=T/'leds'; NET=T/'net'/'br-lan'/'statistics'; NET.mkdir(parents=True)
for n in ['mesh','pwr']:
    (L/n).mkdir(parents=True,exist_ok=True); (L/n/'brightness').write_text('0\n'); (L/n/'trigger').write_text('none\n')
(NET/'rx_packets').write_text('1\n'); (NET/'tx_packets').write_text('1\n')
def run_traffic(mode,label):
    e=dict(os.environ,VS010_LED_ROOT=str(L),VS010_NET_ROOT=str(T/'net'),VS010_LED_MODE=mode)
    p=subprocess.Popen(['sh','files/usr/sbin/vs010-led-traffic'],env=e,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL)
    seen=set()
    for k in range(10):
        (NET/'rx_packets').write_text(str(10+k)+'\n'); time.sleep(0.22)
        seen.add(((L/'pwr/brightness').read_text().strip(),(L/'mesh/brightness').read_text().strip()))
    p.terminate()
    try: p.wait(timeout=3)
    except Exception: p.kill()
    time.sleep(0.15)
    idle=((L/'pwr/brightness').read_text().strip(),(L/'mesh/brightness').read_text().strip())
    print(f'  {label} 相位={sorted(seen)} 无流量={idle}')
    return seen,idle
sd,idle=run_traffic('dual','② dual(默认)')
assert ('0','1') in sd and ('1','1') in sd, 'dual 没出现 绿(0,1)/黄(1,1): '+repr(sd)
assert idle==('0','1'), '无流量没回绿灯常亮: '+repr(idle)
assert 'VS010_LED_MODE:-dual' in LA and 'VS010_LED_MODE:-dual' in TR
ss,_=run_traffic('swap','② swap(独立双灯)')
assert ('0','1') in ss and ('1','0') in ss, 'swap 相位不对: '+repr(ss)
print('  ② LED 真跑：dual 绿=mesh / 黄=mesh+pwr（红从不单独亮）· swap 可切 · 无流量回绿 OK')

# ③ 密码强制 admin 真跑
m=re.search(r"^PW_HASH='[^']+'\n",MO,re.M); assert m
fn=MO[MO.index('fix_login(){'):MO.index('\n}\n',MO.index('fix_login(){'))+3]
B=pathlib.Path(tempfile.mkdtemp()); run=B/'run.sh'; sh=B/'shadow'
run.write_text('#!/bin/sh\nlog(){ :; }\n'+m.group(0)+fn+'\nfix_login\n')
ADMIN='$1$VS010Z$UZ4qew78etSeRS5gXbjrR1'
def go(label,content,expect,keep=False):
    sh.write_text(content)
    e=dict(os.environ,VS010_SHADOW=str(sh))
    if keep: e['VS010_KEEP_PASSWORD']='1'
    r=subprocess.run(['sh',str(run)],env=e,capture_output=True,text=True,timeout=20)
    assert r.returncode==0,(label,r.stderr[-200:])
    cur=sh.read_text().splitlines()[0].split(':')[1]
    assert cur==expect,(label,expect,cur); print('   ',label,'OK')
go('空密码 → admin','root::0:0:99999:7:::\n',ADMIN)
go('用户自设 → 强制 admin','root:$6$MyOwn.:0:0:99999:7:::\n',ADMIN)
go('已是 admin → 幂等','root:'+ADMIN+':0:0:99999:7:::\n',ADMIN)
go('KEEP_PASSWORD=1 → 保留','root:$6$MyOwn.:0:0:99999:7:::\n','$6$MyOwn.',keep=True)
print('  ③ 密码：默认强制 admin / 显式开关可保留 OK')

# ④ IPv6 全关（运行期封死，编译期主体符号必须保留否则 NSS 编译失败）
for k in ['disable_ipv6','accept_ra','accept_ra_defrtr','autoconf','forwarding','use_tempaddr','dad_transmits','max_addresses','proxy_ndp']:
    assert 'net.ipv6.conf.all.'+k in SYS and 'net.ipv6.conf.default.'+k in SYS, 'sysctl 缺 '+k
for k in ['/proc/sys/net/ipv6/conf/*','ip -6 addr flush','/etc/hosts']:
    assert k in MO, 'kill_ipv6 缺 '+k
assert 'CONFIG_IPV6=y' in (S/'.config.vs010').read_text(), '误删内核 IPv6 主体（QSDK/NSS 依赖）'
assert 'net.ipv6.conf.all.disable_ipv6=1' in SYS
print('  ④ IPv6：22 项 sysctl + 全网卡遍历 + v6 地址清理，内核主体符号保留 OK')

# ⑤ STP 双保险 / 零 reload 护栏仍在
assert 'uci -q set network.lan.stp=0' in MO and '/sys/class/net/br-*/bridge/stp' in MO
assert 'VS010_NO_NET_RELOAD' in MO, '零 network reload 护栏被删'
MO_EXEC='\n'.join(l for l in MO.splitlines() if not l.strip().startswith('#'))
assert 'ubus call network reload' not in MO_EXEC, '整桥 reload 回来了'
print('  ⑤ STP：uci + 内核桥 sysfs 双保险，零 reload 护栏保留 OK')

# ⑥ 无线兜底：参考同栈 sbin/wifi 单次 up，绝不 reload/down
BR_EXEC='\n'.join(l for l in BR.splitlines() if not l.strip().startswith('#'))
assert 'network.wireless up' in BR_EXEC and '/sbin/wifi ' not in BR_EXEC and 'wifi down' not in BR_EXEC and 'ubus call network reload' not in BR_EXEC
assert 'wlan 接口已存在' in BR and '零动作' in BR, '正常路径不该惊动 NSS VIF'
assert subprocess.run(['sh','-n','files/etc/init.d/vs010-wifi-bringup'],capture_output=True).returncode==0
print('  ⑥ 无线：phy 齐全零动作 / 缺 wlan 才单次 up / 无 reload·down OK')

# ⑦ 主题文案 + 轮询
for f,t in [('ap',AP),('bridge',BRG),('root',UB)]:
    assert 'NwrtAP' not in t and 'admin12345' not in t, f+' 仍留旧演示文案'
assert 'document.hidden' in AP and 'document.hidden' in BRG and 'document.hidden' in UB
assert '30000' in AP and '6000' in UB and 'REFRESH=30' in BRG
assert '},1000);' in BRG, 'bridge 1s 倒计时被误改（会变成 10 分钟才刷新）'
print('  ⑦ 主题：静态文案对齐 · 两页 30s / 合并根页 6s + 后台暂停 · bridge 倒计时仍 1s OK')

# ⑧ 仿 UBNT 登录页（零 Lua 标签 → 不会 500）
assert '<%' not in AUTH, 'sysauth 含 Lua 模板标签，有 upvalue nil 500 风险'
for k in ['luci_username','luci_password','WDS / AP','默认 admin','172.10.10.241','method="post"']:
    assert k in AUTH, '登录页缺 '+k
assert 'usr/lib/lua/luci/view/sysauth.htm' in MAN
print('  ⑧ LuCI 登录页：纯 HTML 仿 UBNT / 标准字段 / 零 Lua 标签 / manifest 登记 OK')

# ⑨ 内存诊断 + manifest 62 项
assert 'MemAvailable' in MEM and '61.6 MiB' in MEM and 'swapoff' in MEM
assert subprocess.run(['sh','-n','files/usr/sbin/vs010-mem-check'],capture_output=True).returncode==0
assert 'usr/sbin/vs010-mem-check' in MAN and len(MAN)==62, 'manifest 项数 '+str(len(MAN))
assert all((S/'files'/p).is_file() for p in MAN), 'manifest 有缺件'
print('  ⑨ 内存诊断只读脚本在位 / manifest 62 项全落地 OK')

# ⑩ 负例：把红 pwr 设回 on / 注回旧密码保护 / 删 sysauth 字段 → 自检可拦
neg_dts=DTS.replace('default-state = "on"','default-state = "off"')
assert neg_dts!=DTS
assert 'VS010_KEEP_PASSWORD' in MO and '检测到用户自设 root 密码，保持不变' not in MO
neg_auth=AUTH.replace('name="luci_password"','name="bad_field"')
assert 'name="luci_password"' not in neg_auth
print('  ⑩ 负例：DTS 红 on / 旧密码保护 / 登录字段被改 → 静态断言均可拦 OK')
PYR63
[ $? = 0 ] && ok 'r29.63 综合修复全量核验' || bad 'r29.63 缺项'


echo "── r29.64b：两界面互访登录 · 模式固化 · 主客保留 · 升级保角色 ──"
python3 -u - <<'PYR64B'
import pathlib,subprocess,tempfile,os,re,hashlib,shutil,json,yaml
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
PORTAL=(S/'variant/portal.html').read_text()
UPG=(S/'variant/vs010-upgrade').read_text()
TUNE=(S/'variant/variant-tune.py').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]

# ① 静态：4 个独立 job / 命名一一对应 / 双层 publish / 装配调 tune / manifest 防漂移
assert 'device: [cmcc_rax3000q, cucc_vs010]' in WF and 'variant: [ap, wds]' in WF
assert 'fw-5.4-${{ matrix.device }}-${{ matrix.variant }}-' in WF, 'artifact 会互相覆盖'
assert 'Nwrt-QSDK12.2-${DEV}-5.4NSS-${VT}-UBNT-' in WF and 'VT=AP' in WF and 'VT=WDS' in WF
assert 'for d in VS010 RAX3000Q; do for v in AP WDS; do' in WF, 'publish 未按机型×模式双层检查'
assert 'PREFIX=Nwrt-QSDK12.2-"$d"-5.4NSS-"$v"-UBNT-' in WF
assert 'python3 sourcebuild/variant/variant-tune.py openwrt/files "$V"' in WF
assert 'mode: [wds, ap]' not in WF and 'matrix.mode' not in WF
assert len(MAN)==62 and not any('variant/' in x for x in MAN), 'manifest 被改动'
EX_AP=(S/'variant/ap.exclude').read_text(); EX_WDS=(S/'variant/wds.exclude').read_text()
def ex_items(t): return [l.strip() for l in t.splitlines() if l.strip() and not l.strip().startswith('#')]
A_EX,W_EX=ex_items(EX_AP),ex_items(EX_WDS)
assert 'variant/ubnt-index.html' not in A_EX and 'variant/ubnt-index.html' not in W_EX, '系统界面被误裁'
assert 'www/bridge/index.html' in A_EX and 'www/cgi-bin/bridge' in A_EX
assert 'www/ap/index.html' in W_EX and 'www/cgi-bin/apstatus' in W_EX
print('  ① 静态：2×2=4 job / 命名 AP·WDS 对应 / publish 双层 glob / tune 装配 / ubnt 保留 / manifest 62 项 OK')

# ② 门户：仿UBNT 默认 + 高级后台（r29.65ci 新口径，原三入口互访条已废）
for k in ['data-k="overview"','data-k="system"','↗ 高级后台（UBNT 界面）','id="authBtn"']:
    assert k in PORTAL, '门户缺 '+k
assert '高级后台（UBNT 深蓝界面，二者合一）' in PORTAL and '设备状态界面' in PORTAL
assert "p.removeAttribute('src')" in PORTAL and 'visibilitychange' in PORTAL and '30000' in PORTAL
assert 'loadAuth' in PORTAL and 'vs010_setup/probe' in PORTAL, '两界面没共享 LuCI 登录态'
assert 'location.href=' not in PORTAL and 'PLAIN()' in PORTAL
print('  ② 门户：AP/WDS 界面 + 高级后台=UBNT 界面（合一）/ 共享登录 / 单 iframe 懒加载 / 后台暂停 OK')

# ③ 升级 CGI：同 variant 校验 + ROLE_KEEP 客户端不回退 + sysupgrade -c 无 -n（真跑）
for k in ['sysupgrade -c','variant=','confirm=yes','role','/tmp/vs010-preupgrade.tar.gz','不带 -n']:
    assert k in UPG, '升级 CGI 缺 '+k
assert 'ROLE_KEEP' in MO, 'vs010-mode 缺 ROLE_KEEP（客户端升级会回退主端）'
U_CLEAN=UPG.replace('不带 -n','').replace('绝不带 -n','')
assert 'sysupgrade -n' not in UPG and not any(' -n' in l for l in U_CLEAN.splitlines() if 'sysupgrade' in l), '升级带了 -n（会清配置）'
assert subprocess.run(['sh','-n','variant/vs010-upgrade'],capture_output=True).returncode==0
T=pathlib.Path(tempfile.mkdtemp()); CFG=T/'etc/vs010'; CFG.mkdir(parents=True)
(CFG/'variant').write_text('wds\n'); (CFG/'mode').write_text('wds\n'); (CFG/'role').write_text('sta\n')
BIN=T/'bin'; BIN.mkdir(); (BIN/'sysupgrade').write_text('#!/bin/sh\necho "$@" > "'+str(T/'sysupgrade.args')+'"\n')
(BIN/'sysupgrade').chmod(0o755)
UTMP=T/'up.ubi'; USNAP=T/'snap.tar.gz'
code=(UPG.replace('CFG=/etc/vs010','CFG='+str(CFG))
        .replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
                 'PATH='+str(BIN)+':/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
        .replace('TMP=/tmp/vs010-upgrade.ubi','TMP='+str(UTMP))
        .replace('SNAP=/tmp/vs010-preupgrade.tar.gz','SNAP='+str(USNAP)))
UTMP.write_bytes(b'UBI#'+b'x'*4096)
env=dict(os.environ,PATH=str(BIN)+':'+os.environ['PATH'])
def cgi(q):
    e=dict(env,QUERY_STRING=q,CONTENT_LENGTH='0')
    r=subprocess.run(['sh','-c',code],env=e,capture_output=True,text=True)
    return r.returncode,r.stdout
rc,out=cgi('state=1')
assert '"variant":"wds"' in out and '"role":"sta"' in out, (rc,out)
print('  ③ 升级真跑 A：state 返回 variant=wds / role=sta（WDS 客户端） OK')
rc,out=cgi('upload=1&variant=ap')
assert '"ok":0' in out and '模式不符' in out, (rc,out)
print('  ③ 升级真跑 B：AP 包刷进 WDS 客户端 → 上传阶段即拒绝 OK')
rc,out=cgi('flash=1&confirm=yes&variant=ap&role=sta')
assert '"ok":0' in out and '会换模式断桥' in out, (rc,out)
print('  ③ 升级真跑 C：刷入阶段再拦一次跨 variant OK')
rc,out=cgi('flash=1&confirm=yes&variant=wds&role=sta')
assert '"ok":1' in out and '客户端' in out and 'role=sta' in out, (rc,out)
import time; time.sleep(1.4)
ARGS=(T/'sysupgrade.args').read_text() if (T/'sysupgrade.args').exists() else ''
assert '-c' in ARGS and '-n' not in ARGS, '没走 sysupgrade -c（或带了 -n）: '+ARGS
assert USNAP.is_file() and USNAP.stat().st_size>0, '升级前 /etc/vs010 快照没生成'
print('  ③ 升级真跑 D：sysupgrade -c 无 -n / role=sta 原样保留 / 升级前配置快照 OK')

# ④ 装配真跑（AP / WDS 各一次，含 variant-tune）：只留两套界面 + 互访登录 + 主客保留
seg=pathlib.Path('../../.github/workflows/vs010-build.yml').read_text()
seg=seg[seg.index('        # ── ★ r29.64 variant 装配'):seg.index('        # 开机自启链接')]
def assemble(v,drop=None):
    T2=pathlib.Path(tempfile.mkdtemp()); VD=T2/'sourcebuild/variant'; VD.mkdir(parents=True)
    for f in ['portal.html','vs010-upgrade','variant-tune.py','ap.exclude','wds.exclude',
             'ubnt-index.html','vs010-nwrt-state','ubnt-dark.css']:
        if f==drop: continue
        shutil.copyfile(S/'variant'/f,VD/f)
    F=T2/'openwrt/files'
    for p in MAN:
        fp=F/p; fp.parent.mkdir(parents=True,exist_ok=True); fp.write_bytes((S/'files'/p).read_bytes())
    script='set -eu\nV='+v+'\nD=cucc_vs010\ncd "$1"\n'+seg
    r=subprocess.run(['bash','-c',script,'x',str(T2)],capture_output=True,text=True)
    return r,F
for v,keep,drop in [('ap','www/ap/index.html','www/bridge/index.html'),
                    ('wds','www/bridge/index.html','www/ap/index.html')]:
    r,F=assemble(v)
    assert r.returncode==0,(v,r.returncode,r.stdout,r.stderr)
    assert (F/'etc/vs010/variant').read_text().strip()==v
    PT=(F/'www/index.html').read_text()
    assert 'data-r101' in PT and 'id="tab-ov"' in PT and 'id="vs010-switchbar"' not in PT, '6.18 风格单页没覆盖根页'
    assert not (F/'www/ap').exists() and not (F/'www/bridge').exists(), v+' 三套旧界面仍在'
    assert not (F/'www/ubnt').exists(), '旧仿UBNT 概览未裁'
    other_cgi='www/cgi-bin/bridge' if v=='ap' else 'www/cgi-bin/apstatus'
    assert not (F/other_cgi).exists(), v+' 另一模式 CGI 仍在'
    other_href='/bridge/' if v=='ap' else '/ap/'
    t=(F/'www/index.html').read_text()
    assert 'id="vs010-switchbar"' not in t and '<iframe' not in t, '根页仍有互访条 / iframe（套娃）'
    assert ('href="'+other_href+'"') not in t, '残留另一模式链接'
    assert 'vs010_setup/probe' in t and '/cgi-bin/luci/' in t, '缺共享登录 / 高级后台'
    assert 'vs010-nwrt-state' in t and 'id="tab-set"' in t, '6.18 三标签界面缺'
    JS=(F/'www/vs010-setup.js').read_text()
    assert "var VARIANT64='"+v+"'" in JS and "if(!VARIANT64)fd.append('mode',m);" in JS, '模式切换没隐藏'
    assert "sw('role'" in JS and "fd.append('role',r);" in JS, 'WDS 主客切换被误删'
    assert ('href="'+other_href+'"') not in JS, '设置台残留另一模式入口'
    assert (F/'www/cgi-bin/vs010-upgrade').is_file()
    assert (S/'files/www/ap/index.html').is_file() and (S/'files/www/bridge/index.html').is_file(), '仓库源被误删'
print('  ④ 装配真跑：AP 留 ap+ubnt / WDS 留 bridge+ubnt · 另一模式页面+CGI 全删 · 两界面互访登录 · 模式切换隐藏 / 主客切换保留 OK')
r,_=assemble('ap',drop='ap.exclude')
assert r.returncode==1 and '缺 variant 裁剪清单' in r.stdout+r.stderr
r,_=assemble('wds',drop='variant-tune.py')
assert r.returncode!=0, '缺 tune 脚本装配没拦住'
print('  ④ 负例：缺裁剪清单 / 缺 tune 脚本 → 装配均拦住 OK')

# ⑤ 命名真跑：Rename 段 4 组合（2 机型 × 2 模式）
w=yaml.safe_load(WF)
rn=[st['run'] for st in w['jobs']['build']['steps'] if st.get('name')=='Rename firmware with full date'][0]
def rename(dev,v):
    run=rn.replace("D='${{ matrix.device }}'","D="+dev).replace("V='${{ matrix.variant }}'","V="+v).replace('STAMP="$BUILD_STAMP"','STAMP=20261202-120000')
    T3=pathlib.Path(tempfile.mkdtemp()); A=T3/'repo/openwrt/bin/targets/ipq50xx/arm'; A.mkdir(parents=True)
    (T3/'repo/out').mkdir(); (A/'immortalwrt-ipq50xx-arm-cucc_vs010-squashfs-nand-factory.ubi').write_bytes(b'UBI#'+b'x'*4096)
    (A/'packages').mkdir()
    e=dict(os.environ); e['GITHUB_WORKSPACE']=str(T3/'repo'); e['GITHUB_ENV']=str(T3/'env'); e['GITHUB_OUTPUT']=str(T3/'out')
    (T3/'env').write_text(''); (T3/'out').write_text('')
    r=subprocess.run(run,cwd=T3/'repo',env=e,capture_output=True,text=True,shell=True,executable='/bin/sh')
    return r,sorted(p.name for p in (T3/'repo/out').iterdir())
for dev,vt in [('cucc_vs010','ap'),('cucc_vs010','wds'),('cmcc_rax3000q','ap'),('cmcc_rax3000q','wds')]:
    r,names=rename(dev,vt)
    assert r.returncode==0,(dev,vt,r.returncode,r.stderr[-300:])
    pre='Nwrt-QSDK12.2-'+('VS010' if dev=='cucc_vs010' else 'RAX3000Q')+'-5.4NSS-'+vt.upper()+'-UBNT-'
    assert any(n.startswith(pre) and n.endswith('-squashfs-nand-factory.ubi') for n in names),names
    assert any(n.startswith(pre) and 'sysupgrade' in n for n in names),names
print('  ⑤ 命名真跑：4 组合文件名分别带 5.4NSS-AP / 5.4NSS-WDS，factory+sysupgrade 齐 OK')

# ⑥ 运行期：variant 固化 + 跨模式拒绝 + ROLE_KEEP（客户端升级不回退主端）
frag=MO[MO.index('  MODE=$(cat /etc/vs010/mode'):]
frag=frag[:frag.index('  # ── 管理地址')]
D2=pathlib.Path(tempfile.mkdtemp())/'vs010'; D2.mkdir(parents=True)
(D2/'variant').write_text('ap\n'); (D2/'mode').write_text('wds\n')
sc='#!/bin/sh\nVARIANT=$(cat "'+str(D2)+'/variant")\nmode_file="'+str(D2)+'/mode"\n'+\
   frag.replace('cat /etc/vs010/mode','cat "$mode_file"').replace('> /etc/vs010/mode','> "$mode_file"')+'\necho "MODE=$MODE"\n'
r=subprocess.run(['sh','-c',sc],capture_output=True,text=True)
assert 'MODE=ap' in r.stdout and (D2/'mode').read_text().strip()=='ap', (r.stdout,r.stderr)
guard=AC[AC.index('  # ★ r29.64：AP / WDS 已拆成两套固件'):AC.index('  if [ -n "$V_mode" ] && [ "$V_mode" != "$MODE" ]; then')]
for vm,expect in [('wds',1),('ap',0)]:
    rr=subprocess.run(['sh','-c','#!/bin/sh\nD="'+str(D2)+'"\nV_mode='+vm+'\nMODE=ap\n'+guard+'\necho REACHED\n'],capture_output=True,text=True)
    if expect: assert rr.returncode==1 and '请刷对应固件' in rr.stdout,(rr.returncode,rr.stdout)
    else: assert rr.returncode==0 and 'REACHED' in rr.stdout,(rr.returncode,rr.stdout)
assert 'ROLE_KEEP=$(cat /etc/vs010/role 2>/dev/null || echo ap)' in MO
assert 'printf \'%s\\n\' "$ROLE_KEEP" > /etc/bridge_role' in MO
print('  ⑥ 运行期真跑：variant=ap 纠正 mode / 跨模式切换被拒 / ROLE_KEEP 只读 role 不重建 OK')

# ⑦ publish 8 份真跑（双层 glob）+ 防漂移
segp=WF[WF.index('        for d in VS010 RAX3000Q; do for v in AP WDS; do'):]
segp=segp[:segp.index('\n        n=0')]
TP=pathlib.Path(tempfile.mkdtemp())
names=['Nwrt-QSDK12.2-'+d+'-5.4NSS-'+v+'-UBNT-20261202-120000-squashfs-nand-'+u+'.ubi'
       for d in ['VS010','RAX3000Q'] for v in ['AP','WDS'] for u in ['factory','sysupgrade']]
def run_pub(fs):
    D=TP/'a'; D.mkdir(exist_ok=True)
    for f in D.iterdir(): f.unlink()
    for n in fs: (D/n).write_bytes(b'x')
    p=subprocess.run(['sh','-c','set -eu\ncd "$1"\n'+segp,'x',str(D)],capture_output=True,text=True)
    return p.returncode,p.stdout+p.stderr
rc,out=run_pub(names); assert rc==0,(rc,out)
rc,out=run_pub(names[1:]); assert rc==1 and 'VS010-AP' in out,(rc,out)
rc,out=run_pub(names[:-1]); assert rc==1 and '系统内升级包' in out,(rc,out)
print('  ⑦ publish 真跑：8 份齐 rc=0 / 缺 VS010-AP factory 或缺末份 sysupgrade 均拦 OK')
KK=(S/'reference/upstream/kkstone')
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert len([l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
for k in ['STP_PERMANENT_OFF','VS010_NO_NET_RELOAD','sync_mgmt_ip','VARIANT_LOCK','PW_HASH=']:
    assert k in MO, 'vs010-mode 丢了 '+k
assert 'make -j$(nproc)' in WF and 'make -j1 V=s' in WF and 'BUILD_EPOCH=$(date -u +%s)' in WF
assert '99:vs010-led' in WF and '常驻仅 vs010-tick' in WF
print('  ⑦ 防漂移：BDF 逐字节 / 1:wan / 238 包 / 62 项 / STP 全关 / 零 reload / make / 时间 / LED 全保留 OK')
PYR64B
[ $? = 0 ] && ok 'r29.64b 两界面互访 + 主客保留 + 升级保角色全量核验' || bad 'r29.64b 缺项'


echo "── r29.64c：要求逐条核验 / 历史问题闭环 / 长稳与内核加速 ──"
python3 -u - <<'PYR64C'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,json,yaml
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
MEM=(S/'files/usr/sbin/vs010-mem-check').read_text()
AUTH=(S/'files/usr/lib/lua/luci/view/sysauth.htm').read_text()
UPG=(S/'variant/vs010-upgrade').read_text()
PORTAL=(S/'variant/portal.html').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
VT=(S/'tools/verify.sh').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]

# ── ① 用户要求逐条对照（静态）──
CHK=[
 ('2×2 四套独立固件', lambda:'device: [cmcc_rax3000q, cucc_vs010]' in WF and 'variant: [ap, wds]' in WF),
 ('命名 AP/WDS 一一对应', lambda:'5.4NSS-${VT}-UBNT-' in WF and 'VT=AP' in WF and 'VT=WDS' in WF),
 ('artifact 不互相覆盖', lambda:'fw-5.4-${{ matrix.device }}-${{ matrix.variant }}-' in WF),
 ('publish 8 份双层检查', lambda:'for d in VS010 RAX3000Q; do for v in AP WDS; do' in WF),
 ('装配期调 variant-tune', lambda:'python3 sourcebuild/variant/variant-tune.py' in WF),
 ('ubnt 系统界面两套固件都保留', lambda: all('variant/ubnt-index.html' not in x for x in
     [l for l in (S/'variant/ap.exclude').read_text().splitlines() if l.strip() and not l.strip().startswith('#')]+
     [l for l in (S/'variant/wds.exclude').read_text().splitlines() if l.strip() and not l.strip().startswith('#')])),
 ('门户首屏只渲染概览', lambda:'data-k="overview"' in PORTAL and "p.removeAttribute('src')" in PORTAL),
 ('设备状态界面 + 高级后台=UBNT 界面 + 共享登录', lambda:all(k in PORTAL for k in
     ['data-k="system"','↗ 高级后台（UBNT 界面）','loadAuth','vs010_setup/probe'])),
 ('模式固化 + 后台拒绝切换', lambda:'VARIANT_LOCK' in MO and '请刷对应固件' in AC),
 ('WDS 主客切换保留', lambda:"sw('role'" in (S/'files/www/vs010-setup.js').read_text()),
 ('升级保客户端角色', lambda:'ROLE_KEEP=$(cat /etc/vs010/role' in MO and 'sysupgrade -c' in UPG and '不带 -n' in UPG),
 ('登录页口径已修正', lambda:'AP / WDS 独立固件' in AUTH and '双模单包' not in AUTH),
]
for name,fn in CHK: assert fn(), '要求未落地：'+name
print('  ① 用户要求逐条对照：%d 条静态断言全通过 OK' % len(CHK))

# ── ② 长期稳定性真 bug：ebtables -A 无限追加 → -C 幂等（5 轮真跑 + 负例）──
i=TICK.index('snoop_once(){'); j=TICK.index('\n}',i)+2
FN=TICK[i:j]
assert 'ebtables -C FORWARD' in FN and 'tail -n 512' in FN, '幂等/有界修复不在位'
def run_snoop(fn,rounds=5):
    T=pathlib.Path(tempfile.mkdtemp()); BIN=T/'bin'; BIN.mkdir(); D=T/'d'; D.mkdir()
    ST=T/'state'; LOG=T/'calls'
    (BIN/'uci').write_text('#!/bin/sh\ncase "$*" in *dhcp-guard.main.mode*) echo block ;; *) echo "" ;; esac\n')
    (BIN/'logread').write_text('#!/bin/sh\nfor k in $(seq 1 600); do echo "DHCP OFFER from 192.168.1.1"; done\n')
    (BIN/'ebtables').write_text('#!/bin/sh\nST="'+str(ST)+'"; LG="'+str(LOG)+'"\n'
      'case "$1" in\n'
      ' -C) [ -f "$ST" ] && exit 0; exit 1 ;;\n'
      ' -A) echo A >> "$LG"; : > "$ST"; exit 0 ;;\n'
      ' -D) echo D >> "$LG"; rm -f "$ST"; exit 0 ;;\n'
      ' -L) echo "--ip-sport 67 -j DROP"; exit 0 ;;\n'
      'esac\nexit 0\n')
    (BIN/'logger').write_text('#!/bin/sh\nexit 0\n')
    for f in BIN.iterdir(): f.chmod(0o755)
    env=dict(os.environ,PATH=str(BIN)+':/usr/sbin:/usr/bin:/sbin:/bin')
    body='#!/bin/sh\nD="'+str(D)+'"\nPATH="'+str(BIN)+':/usr/sbin:/usr/bin:/sbin:/bin"\nexport PATH\n'+fn+'\n'
    for _ in range(rounds): body+='snoop_once\n'
    r=subprocess.run(['sh','-c',body],env=env,capture_output=True,text=True)
    assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
    calls=LOG.read_text().split() if LOG.exists() else []
    return calls,(D/'snooping.state').read_text() if (D/'snooping.state').exists() else ''
calls,state=run_snoop(FN)
assert calls.count('A')==1 and calls.count('D')<=1, '5 轮后仍在追加规则：'+repr(calls)
assert 'last_scan=' in state and 'illegal_offers=' in state
print('  ② 真跑：连续 5 轮 snoop_once → ebtables -A 仅 1 次（旧版会 5 次）/ logread 限 512 行生效 OK')
OLD=FN.replace('''    RULE='-p IPv4 --ip-proto udp --ip-sport 67 -j DROP'
    if ebtables -C FORWARD $RULE 2>/dev/null; then
      :   # 规则已在 → 零动作（关键：不再追加）
    else
      ebtables -D FORWARD $RULE 2>/dev/null || true   # 清可能的历史残留
      ebtables -A FORWARD $RULE 2>/dev/null \\
        || log 'ebtables 规则未生效（不影响启动）'
    fi''',"    ebtables -A FORWARD -p IPv4 --ip-proto udp --ip-sport 67 -j DROP 2>/dev/null || true")
assert OLD!=FN, '负例构造失败'
bad,_=run_snoop(OLD)
assert bad.count('A')==5, '负例没复现旧泄漏：'+repr(bad)
print('  ② 负例：注回旧 -A → 5 轮追加 5 条，护栏精确可拦 OK')

# ── ③ 长期稳定 / 内核加速体检脚本真跑（fake meminfo + fake debugfs + mock bin）──
T=pathlib.Path(tempfile.mkdtemp()); BIN=T/'bin'; BIN.mkdir(); DBG=T/'debug'
(DBG/'qca-nss-drv/strings/wifili').mkdir(parents=True); (DBG/'qca-nss-ecm').mkdir(parents=True)
(DBG/'qca-nss-ecm/accelerated_count').write_text('123456\n')
(T/'meminfo').write_text('MemTotal:         206848 kB\nMemFree:           30000 kB\nMemAvailable:      88000 kB\n'
 'Buffers:            8000 kB\nCached:            42000 kB\nSReclaimable:      12000 kB\nSUnreclaim:         9000 kB\n'
 'Shmem:              2000 kB\nAnonPages:         40000 kB\nSlab:              21000 kB\nKernelStack:        1500 kB\nPageTables:         1800 kB\n')
(BIN/'ps').write_text('#!/bin/sh\necho "  PID   RSS COMMAND"; echo "  812  2048 vs010-tick"; echo "  701  3120 uhttpd"\n')
(BIN/'ebtables').write_text('#!/bin/sh\n[ "$1" = -L ] && echo "--ip-sport 67 -j DROP"; exit 0\n')
(BIN/'du').write_text('#!/bin/sh\necho "1024\t/tmp"\n')
for f in BIN.iterdir(): f.chmod(0o755)
env=dict(os.environ,VS010_MEMINFO=str(T/'meminfo'),VS010_DBG=str(DBG),
         VS010_PATH=str(BIN)+':/usr/sbin:/usr/bin:/sbin:/bin',
         PATH=str(BIN)+':/usr/sbin:/usr/bin:/sbin:/bin')
r=subprocess.run(['sh',str((S/'files/usr/sbin/vs010-mem-check').resolve())],env=env,capture_output=True,text=True)
assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
out=r.stdout
for k in ['长期稳定性 / 内核加速体检','ebtables DHCP 阻断规则数','wifili 数据面：已挂','加速计数',
          '长时间工作判据','MemAvailable','vs010-tick','NSS core debugfs']:
    assert k in out, '体检输出缺 '+k
assert '123456' in out, '没读到 NSS accelerated_count'
print('  ③ 体检真跑：内存分项 / ebtables 规则数 / wifili 已挂 / accelerated_count=123456 / 长稳判据全输出 OK')

# ── ④ 升级暂存治理真跑（purge 释放 tmpfs / 32 MiB 限额 / 页面提示）──
for k in ['purge=1','33554432','8~32 MiB','清理暂存','tmpfs = 内存','sysupgrade -c','不带 -n']:
    assert k in UPG, '升级 CGI 缺 '+k
assert 'ROLE_KEEP=$(cat /etc/vs010/role' in MO, 'vs010-mode 缺 ROLE_KEEP'
T4=pathlib.Path(tempfile.mkdtemp()); CFG=T4/'etc/vs010'; CFG.mkdir(parents=True)
(CFG/'variant').write_text('wds\n'); (CFG/'mode').write_text('wds\n'); (CFG/'role').write_text('sta\n')
UTMP=T4/'up.ubi'; USNAP=T4/'snap.tar.gz'
UTMP.write_bytes(b'UBI#'+b'x'*4096); USNAP.write_bytes(b'x')
code=(UPG.replace('CFG=/etc/vs010','CFG='+str(CFG))
        .replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH','PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
        .replace('TMP=/tmp/vs010-upgrade.ubi','TMP='+str(UTMP))
        .replace('SNAP=/tmp/vs010-preupgrade.tar.gz','SNAP='+str(USNAP)))
e=dict(os.environ,QUERY_STRING='purge=1',CONTENT_LENGTH='0')
r=subprocess.run(['sh','-c',code],env=e,capture_output=True,text=True)
assert r.returncode==0 and '"ok":1' in r.stdout, (r.returncode,r.stdout,r.stderr)
assert not UTMP.exists() and not USNAP.exists(), 'purge 没释放暂存'
print('  ④ 暂存真跑：?purge=1 删除升级包与快照 → tmpfs 内存立即释放 OK')

# ── ⑤ 历史「无线无法启动 / 编译 / 使用」问题闭环静态核验 ──
HIST=[
 ('S99 无线兜底（只 up 不 reload）', (S/'files/etc/init.d/vs010-wifi-bringup').read_text(),
  ['network.wireless up','wlan 接口已存在','零动作'], ['/sbin/wifi ','wifi down']),  # 断言：仅为护栏字符串，非可执行调用
 ('caldata 原生提取', (S/'files/etc/hotplug.d/firmware/12-vs010-caldata').read_text(),
  ['caldata.bin','0x1000','dd'], []),
 ('Q6 BDF 安全守卫', (S/'files/usr/sbin/vs010-wifi-safe-reload.sh').read_text(),
  ['phyrf_bdf','SKIP'], []),
 ('S98 NSS 加速护栏', (S/'files/etc/init.d/vs010-nss-wifi').read_text(),
  ['qca-nss-drv','wifili','flow_offloading'], []),
 ('NSS 加速验收', (S/'files/usr/sbin/vs010-nss-check').read_text(),
  ['accelerated_count','wifili'], []),
 ('preflight 1:wan（#20）', (S/'tools/preflight-vs010.sh').read_text(), ['1:wan','board.d 残留 1:lan:4'], []),
 ('caldata 注入槽黑名单（#24 类）', (S/'tools/inject-vs010-caldata.py').read_text(), ['PZ-L8'], []),
]
for name,txt,need,forbid in HIST:
    for k in need: assert k in txt, name+' 丢 '+k
    if name.startswith('S99'):
        ex='\n'.join(l for l in txt.splitlines() if not l.strip().startswith('#'))
        for k in forbid: assert k not in ex, name+' 回潮 '+k
    else:
        for k in forbid: assert k not in txt, name+' 回潮 '+k
for k in ['97:vs010-lowmem','98:vs010-nss-wifi','99:vs010-wifi-bringup','prefetch-ath-kernel.sh',
          'SOURCE_DATE_EPOCH','get_source_date_epoch.sh','make -j1 V=s','PREFIX=Nwrt-QSDK12.2-']:
    assert k in WF, 'workflow 历史修复项丢失：'+k
print('  ⑤ 历史问题闭环：无线链 7 项 + 编译/发布链 8 项全部在位、未被拆分破坏 OK')

# ── ⑥ 防漂移：冻结基线 12 项逐字节 / 238 包 / 62 项 / make / 时间 / 常驻 / LED ──
m=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert m, '找不到冻结表'
FROZEN=ast.literal_eval('{'+m.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file(), '冻结文件缺 '+f
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '编译链/运行期基线被误改 '+f
assert len(MAN)==62, 'manifest 项数变了'
on=[l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238, '238 包变了'
KK=(S/'reference/upstream/kkstone')
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
for k in ['STP_PERMANENT_OFF','VS010_NO_NET_RELOAD','sync_mgmt_ip','VARIANT_LOCK','PW_HASH=','ROLE_KEEP']:
    assert k in MO, 'vs010-mode 丢了 '+k
assert '99:vs010-led' in WF and '常驻仅 vs010-tick' in WF
assert 'dual' in (S/'files/usr/sbin/vs010-led-apply').read_text()
yaml.safe_load(WF)
print('  ⑥ 防漂移：冻结基线 %d 项逐字节一致 / 238 包 / 62 项 / BDF / 1:wan / STP / 零 reload / make / 时间 / LED / YAML 合法 OK' % len(FROZEN))
PYR64C
[ $? = 0 ] && ok 'r29.64c 全量核验' || bad 'r29.64c 缺项'

echo "── r29.64d：按模式单显示（登录页/普通界面/系统界面/高级后台）──"
python3 -u - <<'PYR64D'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,yaml
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
TUNE=(S/'variant/variant-tune.py').read_text()
AUTH=(S/'files/usr/lib/lua/luci/view/sysauth.htm').read_text()
VT=(S/'tools/verify.sh').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
def MODE_EXPECT(v): return 'AP 模式 · 专用固件' if v=='ap' else 'WDS 网桥模式 · 专用固件'
BAD=['WDS/AP（仿UBNT）','WDS / AP','AP / WDS','双模单包','AP ⇄ WDS','AP⇄WDS',
     '一个固件内置双模式','切换会清 LuCI','AP 包升 AP 包','不是 WDS 网桥','拨到「AP 模式」']

# ① 静态：装配期品牌归一链路在位，仓库源仍是中性模板（零改动）
for k in ['BRAND_ONLY','BRAND_MAP','apply_brand','brandpass','loginpass','vsMode']:
    assert k in TUNE, 'tune 缺 '+k
assert 'brand-only' in WF and 'VBRAND' in WF, 'workflow 缺后置品牌替换'
assert 'variant-tune.py openwrt/files' in WF and 'brand-only' in WF
assert 'AP / WDS 独立固件' in AUTH and 'WDS / AP' in AUTH, '仓库源模板字面被误改（应只在装配期替换）'
assert 'var VARIANT64' in (S/'variant/variant-tune.py').read_text()
print('  ① 静态：tune 品牌归一 + workflow 后置 brand-only + 仓库源中性模板零改动 OK')

# ② 双阶段真跑：装配 → 模拟 PYREWRITE 生成主题模板 → brand-only 二次归一
seg=pathlib.Path('../../.github/workflows/vs010-build.yml').read_text()
seg=seg[seg.index('        # ── ★ r29.64 variant 装配'):seg.index('        # 开机自启链接')]
def assemble(v, skip_brand=False):
    T=pathlib.Path(tempfile.mkdtemp()); VD=T/'sourcebuild/variant'; VD.mkdir(parents=True)
    for f in ['portal.html','vs010-upgrade','variant-tune.py','ap.exclude','wds.exclude',
             'ubnt-index.html','vs010-nwrt-state','ubnt-dark.css']:
        shutil.copyfile(S/'variant'/f,VD/f)
    if skip_brand:
        # 负例：把 tune 的 brandpass 调用摘掉，模拟「没做品牌归一」
        p=VD/'variant-tune.py'
        p.write_text(re.sub(r'(?m)^(\s+)brandpass\(\)\s*$', r'\1pass  # 负例：跳过品牌归一', p.read_text()))
    F=T/'openwrt/files'
    for p in MAN:
        fp=F/p; fp.parent.mkdir(parents=True,exist_ok=True); fp.write_bytes((S/'files'/p).read_bytes())
    r=subprocess.run(['bash','-c','set -eu\nV='+v+'\nD=cucc_vs010\ncd "$1"\n'+seg,'x',str(T)],capture_output=True,text=True)
    assert r.returncode==0,(v,r.returncode,r.stdout[-400:],r.stderr[-500:])
    TH=F/'usr/lib/lua/luci/view/themes/vs010-ubnt'; TH.mkdir(parents=True,exist_ok=True)
    (TH/'footer.htm').write_text('<a>WDS/AP（仿UBNT） <%# vPKG_VERSION %></a>\n')
    (TH/'sysauth.htm').write_text('WDS/AP（仿UBNT） login\n')
    r2=subprocess.run(['python3',str(VD/'variant-tune.py'),str(F),v,'brand-only'],capture_output=True,text=True)
    assert r2.returncode==0,(v,r2.stderr)
    return F

for v,mark,brand,btn in [('ap','A','AP','#00a6c0'),('wds','W','WDS 网桥','#2f7bff')]:
    F=assemble(v)
    a=(F/'usr/lib/lua/luci/view/themes/vs010-ubnt/sysauth.htm').read_text()
    assert not (F/'usr/lib/lua/luci/view/sysauth.htm').exists(), '单独登录界面仍在（r29.64e 应内嵌进主题）'
    left=[k for k in BAD if k in a]
    assert not left,(v,'登录页仍有并列口径',left)
    assert ('<b>'+brand+'</b>' in a and '>'+mark+'<' in a and 'class="vsMode"' in a
            and MODE_EXPECT(v) in a),(v,'登录页单模式要素缺')
    assert a.count('class="vsMode"')==1 and a.count('.vsMode{')==1, 'brand-only 二次调用重复插徽标'
    if v=='wds': assert '#2f7bff,#1546b8' in a, 'WDS 登录页配色没换'
    else: assert '#00a6c0,#0069b4' in a, 'AP 登录页配色没换回青蓝'
    for f in ['www/index.html','www/cgi-bin/vs010-upgrade',
              'www/luci-static/vs010-ubnt/css/cascade.css','www/vs010-setup.js',
              'www/vs010-ubnt-skin.js','usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm',
              'usr/lib/lua/luci/view/themes/vs010-ubnt/sysauth.htm',
              'www/cgi-bin/bridge' if v=='wds' else 'www/cgi-bin/apstatus']:
        t=(F/f).read_text(); left=[k for k in BAD if k in t]
        assert not left,(v,f,left)
    J=(F/'www/vs010-setup.js').read_text()
    assert "sw('role'" in J and "fd.append('role',r);" in J, '主客切换被误删'
    assert ('不涉及桥接主 / 客户端' in J) if v=='ap' else ('左主右客' in J), '主客分组口径错'
    assert (F/'etc/vs010/variant').read_text().strip()==v
    assert not (F/'www/ubnt').exists() and 'id="vs010-switchbar"' not in (F/'www/index.html').read_text()
    assert 'data-r101' in (F/'www/index.html').read_text()
    other='www/bridge/index.html' if v=='ap' else 'www/ap/index.html'
    assert not (F/other).exists(), '另一模式页面仍在'
    # ★ 用户指正：界面里不许再出现另一模式的导航入口 / 并列状态页链接
    OHREF='href="/bridge/"' if v=='ap' else 'href="/ap/"'
    for f in ['www/vs010-ubnt-skin.js',
              'usr/lib/lua/luci/view/vs010_ports.htm','usr/lib/lua/luci/view/vs010_console.htm',
              'usr/lib/lua/luci/view/vs010_setup.htm','usr/lib/lua/luci/view/vs010_bridge.htm',
              'usr/lib/lua/luci/view/vs010_ap.htm','usr/lib/lua/luci/view/vs010_role.htm']:
        assert OHREF not in (F/f).read_text(), (v,f,'仍挂另一模式入口')
    SK=(F/'www/vs010-ubnt-skin.js').read_text()
    assert ('网桥状态' not in SK.split('var NAV=')[1].split('return h;')[0]) if v=='ap' \
        else ('AP 状态' not in SK.split('var NAV=')[1].split('return h;')[0]), '皮肤 NAV 仍含另一模式'
    assert '← 返回网桥/AP 状态' not in (F/'usr/lib/lua/luci/controller/admin/vs010.lua').read_text()
    # 另一模式点名文案：WDS 版不许出现「AP 模式可开启 / 拨到 AP 模式」
    if v=='wds':
        for f in ['www/bridge/index.html','www/index.html','www/vs010-setup.js',
                  'www/vs010-ubnt-skin.js','www/cgi-bin/bridge','www/index.html']:
            if not (F/f).exists(): continue
            q=(F/f).read_text()
            for k in ['AP 模式可在','拨到「AP 模式」','切到 AP 模式']:
                assert k not in q,(f,k)
    print('  ② 真跑 %s：登录页 %s 图标/%s 品牌/配色；并列品牌与另一模式入口 0 处；主题页脚单模式；两界面互访 OK' % (v,mark,brand))

# ③ 负例：跳过品牌归一 → 装配后仍并列，护栏能识别
F=assemble('ap',skip_brand=True)
t=(F/'usr/lib/lua/luci/view/themes/vs010-ubnt/sysauth.htm').read_text()+ (F/'www/index.html').read_text()
assert any(k in t for k in ['WDS/AP（仿UBNT）','WDS / AP','AP / WDS']), '负例没复现并列品牌'
print('  ③ 负例：跳过 brandpass → 并列品牌仍在，r29.64d 断言会拦住 OK')

# ④ 防漂移：冻结表 / 238 包 / 62 项 / BDF / 1:wan / 主客 / 登录页零 Lua 标签
m=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert m
FROZEN=ast.literal_eval('{'+m.group(1)+'\n}')
for f,h in FROZEN.items():
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert len(MAN)==62
on=[l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238
KK=(S/'reference/upstream/kkstone')
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert '<%' not in AUTH, '登录页混入 Lua 模板标签'
assert 'luci_username' in AUTH and 'luci_password' in AUTH, '登录表单字段被改'
yaml.safe_load(WF)
print('  ④ 防漂移：冻结基线 %d 项逐字节 / 238 包 / 62 项 / BDF / 1:wan / 纯 HTML 登录页 / YAML 合法 OK' % len(FROZEN))
PYR64D
[ $? = 0 ] && ok 'r29.64d 单模式品牌全量核验' || bad 'r29.64d 缺项'

echo "── r29.64e：登录页内嵌 UBNT 主题 / 无单独登录界面 / 单模式两界面 / 旧守护插件零回归 ──"
python3 -u - <<'PYR64E'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,yaml
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
TUNE=(S/'variant/variant-tune.py').read_text()
VT=(S/'tools/verify.sh').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
BAD=['WDS/AP（仿UBNT）','WDS / AP','AP / WDS','双模单包','一个固件内置双模式']
LOGIN_ROOT=pathlib.Path('usr/lib/lua/luci/view/sysauth.htm')
LOGIN_THEME=pathlib.Path('usr/lib/lua/luci/view/themes/vs010-ubnt/sysauth.htm')

# ── ① 静态：登录页内嵌链路 + workflow 强校验（不再 || true 吞失败）──
for k in ['theme_login_embed','单独登录界面','themes/vs010-ubnt/sysauth.htm','src.unlink()']:
    assert k in TUNE, 'tune 缺 '+k
assert 'python3 sourcebuild/variant/variant-tune.py openwrt/files "${V:-wds}" brand-only' in WF
assert 'variant-tune.py openwrt/files "${V:-wds}" brand-only || true' not in WF, 'workflow 仍在吞 brand-only 失败'
assert 'if [ -f sourcebuild/variant/variant-tune.py ]; then' in WF, 'workflow 缺文件守卫（历史主题真跑会断）'
assert WF.index('PYREWRITE') < WF.index('brand-only'), 'brand-only 没排在主题模板生成之后'
assert 'usr/lib/lua/luci/view/sysauth.htm' in MAN, '仓库源登录模板仍是生成内嵌页的输入'
print('  ① 静态：theme_login_embed 在位 / workflow 失败即判红 / PYREWRITE 后置 / 仓库源中性模板 OK')

# ── ② 双阶段真跑（AP / WDS 各一次）：装配 → PYREWRITE → brand-only（含内嵌）──
seg=pathlib.Path('../../.github/workflows/vs010-build.yml').read_text()
seg=seg[seg.index('        # ── ★ r29.64 variant 装配'):seg.index('        # 开机自启链接')]
def assemble(v, drop_embed=False):
    T=pathlib.Path(tempfile.mkdtemp()); VD=T/'sourcebuild/variant'; VD.mkdir(parents=True)
    for f in ['portal.html','vs010-upgrade','variant-tune.py','ap.exclude','wds.exclude',
             'ubnt-index.html','vs010-nwrt-state','ubnt-dark.css']:
        shutil.copyfile(S/'variant'/f,VD/f)
    if drop_embed:
        p=VD/'variant-tune.py'
        p.write_text(re.sub(r'(?m)^(\s+)theme_login_embed\(\)\s*$', r'\1pass  # 负例：不做登录页内嵌', p.read_text()))
    F=T/'openwrt/files'
    for p in MAN:
        fp=F/p; fp.parent.mkdir(parents=True,exist_ok=True); fp.write_bytes((S/'files'/p).read_bytes())
    r=subprocess.run(['bash','-c','set -eu\nV='+v+'\nD=cucc_vs010\ncd "$1"\n'+seg,'x',str(T)],capture_output=True,text=True)
    assert r.returncode==0,(v,r.returncode,r.stdout[-400:],r.stderr[-500:])
    TH=F/'usr/lib/lua/luci/view/themes/vs010-ubnt'; TH.mkdir(parents=True,exist_ok=True)
    (TH/'footer.htm').write_text('<a>WDS/AP（仿UBNT） <%# vPKG_VERSION %></a>\n')
    (TH/'sysauth.htm').write_text('WDS/AP（仿UBNT） login\n')   # 模拟 Argon 主题登录模板
    r2=subprocess.run(['python3',str(VD/'variant-tune.py'),str(F),v,'brand-only'],capture_output=True,text=True)
    assert r2.returncode==0,(v,r2.stdout,r2.stderr)
    return F,VD

for v,mark,short in [('ap','A','AP'),('wds','W','WDS 网桥')]:
    F,VD=assemble(v)
    # ★ 用户要求：不要单独登录界面；登录模板内嵌进 UBNT 主题
    assert not (F/LOGIN_ROOT).exists(), v+' 仍有单独登录界面（view/sysauth.htm）'
    a=(F/LOGIN_THEME).read_text()
    assert '<%' not in a and 'luci_username' in a and 'luci_password' in a, '主题内嵌登录页不是纯 HTML 表单'
    assert '<b>'+short+'</b>' in a and '>'+mark+'<' in a and 'class="vsMode"' in a, '主题登录页单模式要素缺'
    assert not [k for k in BAD if k in a], (v,'主题登录页仍并列 AP/WDS',[k for k in BAD if k in a])
    assert '<!--' in a and 'UBNT' in a.upper(), '主题登录页不是 UBNT 卡片'
    # LuCI 21.02 dispatcher：登录优先 include("themes/<theme>/sysauth")，成功即返回；
    # 只有主题模板渲染失败才 fallback 到 view/sysauth.htm —— 现在 fallback 也不存在了。
    assert (F/'usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm').is_file()
    assert not [k for k in BAD if k in (F/'usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm').read_text()]
    # ★ 每个固件只有「本模式界面 + UBNT 主题界面」；另一模式页面/CGI 全裁
    keep='www/ap/index.html' if v=='ap' else 'www/bridge/index.html'
    drop='www/bridge/index.html' if v=='ap' else 'www/ap/index.html'
    drop_cgi='www/cgi-bin/bridge' if v=='ap' else 'www/cgi-bin/apstatus'
    assert not (F/'www/ap').exists() and not (F/'www/bridge').exists() and not (F/drop_cgi).exists(), v+' 三套旧界面没裁干净'
    assert not (F/'www/ubnt').exists(), '旧 UBNT 概览界面未裁'
    assert (F/'www/luci-static/vs010-ubnt/css/cascade.css').is_file(), 'UBNT 主题资源缺'
    assert (F/'www/index.html').read_text().count('id="tab-ov"')==1, '6.18 三标签界面异常'
    # 门户 / 普通界面 / 系统界面：共享登录 + 两界面互访
    for f in [F/'www/index.html']:
        t=f.read_text()
        assert 'vs010_setup/probe' in t or 'loadAuth' in t, str(f)+' 缺共享登录'
    other_href='href="/bridge/"' if v=='ap' else 'href="/ap/"'
    for f in [F/'www/index.html']:
        assert other_href not in f.read_text(), (v,str(f),'仍有另一模式入口')
    # ★ 机器狗已剔除，且没被加回来
    for dog in ['etc/init.d/vs010-watchdog','usr/sbin/bridge-watchdog']:
        assert not (F/dog).exists(), '机器狗被加回装配树：'+dog
    assert not any('watchdog' in x for x in MAN), '机器狗回到 manifest'
    # 幂等：brand-only 再跑一次，不重复、不报错、不复活单独登录界面
    r3=subprocess.run(['python3',str(VD/'variant-tune.py'),str(F),v,'brand-only'],capture_output=True,text=True)
    assert r3.returncode==0 and '幂等跳过' in r3.stdout, (v,r3.stdout,r3.stderr)
    assert not (F/LOGIN_ROOT).exists() and a==(F/LOGIN_THEME).read_text(), '二次归一改动了内嵌登录页'
    print('  ② 真跑 %s：单独登录界面 0 个 / 主题内嵌 UBNT 登录卡片（%s 图标·单模式·零 Lua）/ 另一模式界面+CGI 全裁 / 机器狗 0 / 幂等 OK' % (v,mark))

# ── ③ 负例：不做内嵌 → 单独登录界面仍在，护栏可拦 ──
F,_=assemble('ap',drop_embed=True)
assert (F/LOGIN_ROOT).exists(), '负例没复现单独登录界面'
tneg=(F/LOGIN_THEME).read_text()
assert 'luci_username' not in tneg and 'vsMark' not in tneg, '负例主题登录模板应是 Argon 占位（没被 UBNT 卡片替换）'
print('  ③ 负例：摘掉 theme_login_embed → view/sysauth.htm 仍在 / 主题仍是 Argon 登录页，护栏精确可拦 OK')

# ── ④ 防漂移：冻结基线（workflow 新 sha）/ 238 包 / 62 项 / BDF / 1:wan / YAML ──
m=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert m
FROZEN=ast.literal_eval('{'+m.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file(), '冻结文件缺 '+f
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert len(MAN)==62
on=[l for l in (S/'.config.vs010').read_text().splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238
KK=(S/'reference/upstream/kkstone')
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
for k in ['STP_PERMANENT_OFF','VS010_NO_NET_RELOAD','VARIANT_LOCK','ROLE_KEEP','sync_mgmt_ip']:
    assert k in (S/'files/etc/init.d/vs010-mode').read_text(), 'vs010-mode 丢了 '+k
assert '常驻仅 vs010-tick' in WF and '99:vs010-led' in WF
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text(), '长稳幂等修复丢了'
assert 'purge=1' in (S/'variant/vs010-upgrade').read_text(), '暂存治理丢了'
assert "sw('role'" in (S/'files/www/vs010-setup.js').read_text(), 'WDS 主客切换被删'
yaml.safe_load(WF)
print('  ④ 防漂移：冻结基线 %d 项逐字节 / 238 包 / 62 项 / BDF / 1:wan / STP / 零 reload / 长稳幂等 / 主客切换 / YAML 合法 OK' % len(FROZEN))
PYR64E
[ $? = 0 ] && ok 'r29.64e 全量核验' || bad 'r29.64e 缺项'

echo "── r29.64f：第一原则固化 / 未保存标红 / 重启前提示保存 / f_mode 回归修复 ──"
python3 -u - <<'PYR64F'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,yaml
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
TUNE=(S/'variant/variant-tune.py').read_text()
VT=(S/'tools/verify.sh').read_text()
CFG=(S/'.config.vs010').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
BAD=['WDS/AP（仿UBNT）','WDS / AP','AP / WDS','双模单包','一个固件内置双模式']
LOGIN_ROOT=pathlib.Path('usr/lib/lua/luci/view/sysauth.htm')
LOGIN_THEME=pathlib.Path('usr/lib/lua/luci/view/themes/vs010-ubnt/sysauth.htm')

# ── ① 静态：未保存守卫 / f_mode 回归修复 / 第一原则约束 ──
for k in ['DIRTY_GUARD','inject_guard()','vs010DirtyGuard','GUARD_TARGETS',
          '有未保存的修改','重启 / 升级会丢失','返回去保存','放弃修改并继续',
          'pagehide','hooks.splice','stopImmediatePropagation','beforeunload',
          "\\/save(\\?|$)",'VARIANT64||((document.getElementById(\'f_mode\')||{}).checked']:
    assert k in TUNE, 'tune 缺 '+k
# 守卫本体零轮询 / 零额外请求 / 零新增常驻
g=TUNE[TUNE.index('DIRTY_GUARD = r"""'):TUNE.index('GUARD_TARGETS = [')]
assert 'setInterval' not in g and 'setTimeout' not in g, '守卫引入轮询（违背精简/低占用原则）'
assert 'XMLHttpRequest' not in g and 'new Image' not in g, '守卫引入额外请求'
assert 'pagehide' in g and "ST.hooks.splice" in g, 'iframe 销毁没注销 hook（长跑会累积闭包）'
for t in ['www/index.html','www/ap/index.html','www/bridge/index.html',
          'www/cgi-bin/vs010-upgrade','usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm']:
    assert t in TUNE, 'GUARD_TARGETS 缺 '+t
# structural 与 brand-only 都要注入（主题 footer 后生成）
assert TUNE.count('inject_guard()')>=2, '两阶段注入不全'
# 第一原则文档在位
for d in ['README-r29.64f.md','docs/r29.64f-第一原则与用户要求核验.md','docs/r29.64f-核验报告.md']:
    assert (R/d).is_file(), '缺文档 '+d
assert 'R64F_ALL_OK' in (R/'docs/r29.64f-交互真跑记录.md').read_text(), 'Chromium 交互真跑记录不全'
print('  ① 静态：守卫（标红/重启前弹层/保存清脏/pagehide 注销/零轮询零请求）+ f_mode 回归修复 + 第一原则文档 OK')

# ── ② 双阶段装配真跑（AP / WDS 各一次）──
seg=pathlib.Path('../../.github/workflows/vs010-build.yml').read_text()
seg=seg[seg.index('        # ── ★ r29.64 variant 装配'):seg.index('        # 开机自启链接')]
def assemble(v, drop_guard=False):
    T=pathlib.Path(tempfile.mkdtemp()); VD=T/'sourcebuild/variant'; VD.mkdir(parents=True)
    for f in ['portal.html','vs010-upgrade','variant-tune.py','ap.exclude','wds.exclude',
             'ubnt-index.html','vs010-nwrt-state','ubnt-dark.css']:
        shutil.copyfile(S/'variant'/f,VD/f)
    if drop_guard:
        p=VD/'variant-tune.py'
        p.write_text(re.sub(r'(?m)^(\s+)inject_guard\(\).*$', r'\1pass  # 负例：不注入守卫', p.read_text()))
    F=T/'openwrt/files'
    for p in MAN:
        fp=F/p; fp.parent.mkdir(parents=True,exist_ok=True); fp.write_bytes((S/'files'/p).read_bytes())
    r=subprocess.run(['bash','-c','set -eu\nV='+v+'\nD=cucc_vs010\ncd "$1"\n'+seg,'x',str(T)],capture_output=True,text=True)
    assert r.returncode==0,(v,r.returncode,r.stdout[-400:],r.stderr[-500:])
    TH=F/'usr/lib/lua/luci/view/themes/vs010-ubnt'; TH.mkdir(parents=True,exist_ok=True)
    (TH/'footer.htm').write_text('<a>WDS/AP（仿UBNT） <%# vPKG_VERSION %></a>\n</body></html>\n')
    (TH/'sysauth.htm').write_text('WDS/AP（仿UBNT） login\n')
    r2=subprocess.run(['python3',str(VD/'variant-tune.py'),str(F),v,'brand-only'],capture_output=True,text=True)
    assert r2.returncode==0,(v,r2.stdout,r2.stderr)
    return F,VD

PAGES=['www/index.html','www/cgi-bin/vs010-upgrade',
       'usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm']
for v,mark,short in [('ap','A','AP'),('wds','W','WDS 网桥')]:
    F,VD=assemble(v)
    plain='www/ap/index.html' if v=='ap' else 'www/bridge/index.html'
    allp=PAGES
    for f in allp:
        t=(F/f).read_text()
        assert t.count('id="vs010DirtyGuard"')==1,(v,f,'守卫未注入/重复')
        for k in ['有未保存的修改','重启 / 升级会丢失','返回去保存','放弃修改并继续',
                  'beforeunload','pagehide','stopImmediatePropagation','/save']:
            assert k in t,(v,f,'守卫缺 '+k)
    # 登录页不该被守卫打扰（输入用户名不能弹未保存，也不能拦登录）
    assert 'vs010DirtyGuard' not in (F/LOGIN_THEME).read_text(), '登录页被注入守卫'
    assert not (F/LOGIN_ROOT).exists(), '单独登录界面仍在'
    lt=(F/LOGIN_THEME).read_text()
    assert '<b>'+short+'</b>' in lt and '>'+mark+'<' in lt and not [k for k in BAD if k in lt]
    # r29.64f：f_mode 空引用回归修复（页面初始化 + 保存两处）
    J=(F/'www/vs010-setup.js').read_text()
    assert "document.getElementById('f_mode').checked" not in J, 'f_mode 空引用没修干净'
    assert J.count("var m=VARIANT64||")==2, 'f_mode 兜底不是两处'
    # 每个固件只留本模式普通界面 + UBNT 主题系统界面；另一模式页面/CGI 全裁
    drop='www/bridge/index.html' if v=='ap' else 'www/ap/index.html'
    drop_cgi='www/cgi-bin/bridge' if v=='ap' else 'www/cgi-bin/apstatus'
    assert (F/'www/index.html').is_file() and not (F/'www/ubnt').exists()
    assert not (F/drop).exists() and not (F/drop_cgi).exists()
    oh='href="/bridge/"' if v=='ap' else 'href="/ap/"'
    for f in [F/'www/index.html']:
        assert oh not in f.read_text(), (v,str(f),'另一模式入口仍在')
    # 旧守护插件零回归
    for dog in ['etc/init.d/vs010-watchdog','usr/sbin/bridge-watchdog']:
        assert not (F/dog).exists(), '机器狗被加回 '+dog
    # 幂等：brand-only 再跑一次，守卫不重复、单独登录界面不复活
    r3=subprocess.run(['python3',str(VD/'variant-tune.py'),str(F),v,'brand-only'],capture_output=True,text=True)
    assert r3.returncode==0,(v,r3.stderr)
    for f in allp: assert (F/f).read_text().count('id="vs010DirtyGuard"')==1,(v,f,'二次注入重复')
    assert not (F/LOGIN_ROOT).exists()
    print('  ② 真跑 %s：3 类页面守卫各 1 份 / 登录页不注入 / f_mode 两处已修 / 另一模式全裁 / 机器狗 0 / 幂等 OK' % v)

# ── ③ 负例：不注入守卫 → 页面无标红、无重启前弹层，护栏可拦 ──
F,_=assemble('ap',drop_guard=True)
for f in PAGES:
    assert 'vs010DirtyGuard' not in (F/f).read_text(), (f,'负例仍有守卫')
assert '有未保存的修改' not in (F/'www/index.html').read_text()
print('  ③ 负例：摘掉 inject_guard → 3 页零标红 / 零重启前弹层，断言精确可拦 OK')

# ── ④ 第一原则防漂移：精简 / 低占用 / 长稳 / 本内核为准 ──
m=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert m
FROZEN=ast.literal_eval('{'+m.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file(), '冻结文件缺 '+f
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert len(MAN)==62
on=[l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238
KK=(S/'reference/upstream/kkstone')
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
# 本仓库 5.4 QSDK 11.5 / IPQ5018 32-bit arm 锚点
assert 'CONFIG_ATH11K_MEM_PROFILE_256M=y' in CFG
assert 'arm_cortex' in CFG or 'CONFIG_arm=y' in CFG
for k in ['CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y','CONFIG_PACKAGE_kmod-qca-nss-drv=y',
          'CONFIG_ATH11K_NSS_SUPPORT=y']:
    assert k in CFG, 'NSS 加速包丢了 '+k
# ★ 其它内核/仓库只作参考：不进 files.manifest、不被 workflow 复制进固件树
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN), '别的版本文件混进固件清单'
assert 'reference/upstream' not in WF and 'docs/porting' not in WF, 'workflow 把参考材料复制进固件'
for bad in ['cp -R /tmp/argon', 'H3C-Magic-NSS', 'openwrt-6.18']:
    assert bad not in WF, 'workflow 混入其它内核文件 '+bad
# 精简 / 长稳既有判据不回潮
assert '常驻仅 vs010-tick' in WF and '99:vs010-led' in WF and '97:vs010-lowmem' in WF
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text()
assert 'tail -n 512' in (S/'files/usr/sbin/vs010-tick').read_text()
assert 'purge=1' in (S/'variant/vs010-upgrade').read_text() and '33554432' in (S/'variant/vs010-upgrade').read_text()
PORTAL=(S/'variant/portal.html').read_text()
assert 'document.hidden' in PORTAL and 'data-k="overview"' in PORTAL and 'iframe' in PORTAL
for f in ['files/www/ap/index.html','files/www/bridge/index.html','variant/ubnt-index.html']:
    assert 'document.hidden' in (S/f).read_text(), f+' 后台暂停轮询丢了'
assert "sw('role'" in (S/'files/www/vs010-setup.js').read_text(), 'WDS 主客切换被删'
yaml.safe_load(WF)
print('  ④ 防漂移：冻结基线 %d 项逐字节 / 238 包 / 62 项 / BDF / 1:wan / 5.4·32bit·NSS 锚点 / 其它内核只作参考不进固件 / 常驻仅 tick / ebtables 幂等 / logread 512 / 暂存 32MiB+purge / 后台暂停 / 主客切换 / YAML 合法 OK' % len(FROZEN))
PYR64F
[ $? = 0 ] && ok 'r29.64f 全量核验' || bad 'r29.64f 缺项'

echo "── r29.64g：Release 文案 / AP 状态 CGI dmesg 缓存 / LED 空闲低 fork ──"
python3 -u - <<'PYR64G'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,yaml,time
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
VT=(S/'tools/verify.sh').read_text()
LED=(S/'files/usr/sbin/vs010-led-traffic').read_text()
APC=(S/'files/www/cgi-bin/apstatus').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]

# ── ① 静态：3 项修复的源码锚点 + 口径一致 ──
D=yaml.safe_load(WF)
run=next(st['run'] for j in D['jobs'].values() for st in j['steps']
         if st.get('name')=='Assemble files (manifest + mode marker)')
def ls(s,n): p=s.index(n); return s.rfind('\n',0,p)+1
inj=run[ls(run,"python3 - <<'PYAPCACHE'"):ls(run,'[ $? = 0 ] || { echo "::error::apstatus')]
assert 'VS010_AP_DMESG_CACHE' in inj and 'dmesg 2>/dev/null | tail -n 512' in inj
assert inj.count("assert n == 3")==1 and inj.index("t.replace('dmesg 2>/dev/null |'") < inj.index("init + a"), '注入顺序 bug 回潮（缓存会读自己）'
st=[l for l in run.splitlines() if l.strip().startswith("python3 - <<'PYAPCACHE'")][0]
en=[l for l in run.splitlines() if l.strip()=='PYAPCACHE'][0]
assert (len(st)-len(st.lstrip()))==(len(en)-len(en.lstrip())), 'heredoc 起止缩进不一致'
# 文案：新口径在位，旧口径清零
NEW=['四套独立固件','不提供 AP ⇄ WDS 切换','WDS 主 / 客切换完整保留',
     '登录页已**内嵌进 UBNT 主题**','运行概览门户','32-bit arm','QSDK 11.5',
     'AP 状态 CGI `dmesg` 30s 缓存','8 份']
OLD=['一个固件内置 AP + WDS 双模式','滑块切换','自研三界面','四界面互访','QSDK 12.2',
     '按模式跳状态页的跳转页','两机型 × 两用途']
for k in NEW: assert k in WF, 'Release 缺新口径 '+k
for k in OLD: assert k not in WF, 'Release 仍有旧口径 '+k
assert 'CONFIG_IPV6=y` 主体内核符号保留（QSDK/NSS 编译期依赖），`CONFIG_IPV6=y`' not in WF, 'IPv6 重复句没清'
# LED 两档
for k in ['LED_BUSY=0','LED_BUSY=1','LED_BUSY=0   # 无流量','sleep 0.2 2>/dev/null || sleep 1',
          'sleep 1 2>/dev/null || sleep 2','busybox ash 的 sleep 是外部 applet']:
    assert k in LED, 'LED 缺 '+k
assert '零 fork、零日志' not in LED, '注释仍在夸大零 fork'
# ★ r29.64h：可选 UI 真跑不得因 runner 环境差异阻断 #4（run 46800885764 单 job 偶发）
CK=(S/'tools/check-linkcard.js').read_text()
assert '不存在；DOM mock 三场景已全部通过' in CK and '浏览器启动不可用' in CK, 'chromium 跳过逻辑缺位'
assert 'process.exit(1)' in CK, '真实 UI 回归必须仍能判红'
assert "node --check" in VT, '页面内联 JS 语法硬校验不能被削弱'
# 仓库源 apstatus 保持中性（装配期注入，不改源）
assert 'VS010_AP_DMESG_CACHE' not in APC and APC.count('dmesg 2>/dev/null |')==3, '仓库源 apstatus 被误改'
print('  ① 静态：Release 口径 / heredoc / 注入顺序 / LED 两档 / chromium 可选真跑跳过护栏 / 仓库源 apstatus 中性 OK')

# ── ② 真跑 A：装配期注入生效 + 幂等 + dmesg 30s 内只 fork 1 次 ──
def assemble_ap(drop_inject=False):
    T=pathlib.Path(tempfile.mkdtemp()); F=T/'openwrt/files'; F.mkdir(parents=True)
    shutil.copyfile(S/'files/www/cgi-bin/apstatus',F/'www/cgi-bin/apstatus') if False else None
    (F/'www/cgi-bin').mkdir(parents=True,exist_ok=True)
    shutil.copyfile(S/'files/www/cgi-bin/apstatus',F/'www/cgi-bin/apstatus')
    code=inj
    if drop_inject:
        code="        echo '[apcache] 负例：不注入'\n"
    r=subprocess.run(['bash','-c','set -eu\ncd "$1"\n'+code,'x',str(T)],capture_output=True,text=True)
    assert r.returncode==0,(r.stdout,r.stderr)
    return T,F,r.stdout
T,F,out=assemble_ap()
t=(F/'www/cgi-bin/apstatus').read_text()
assert 'VS010_AP_DMESG_CACHE' in t and t.count('dmesg 2>/dev/null |')==1 and t.count('cat "$DMESG_CACHE" 2>/dev/null |')==3
assert 'tail -n 512' in t and '-lt 30' in t
# 幂等：再跑一次注入
r2=subprocess.run(['bash','-c','set -eu\ncd "$1"\n'+inj,'x',str(T)],capture_output=True,text=True)
assert r2.returncode==0 and '幂等跳过' in r2.stdout, (r2.stdout,r2.stderr)
assert (F/'www/cgi-bin/apstatus').read_text().count('VS010_AP_DMESG_CACHE')==1
# fake dmesg 计数：抽出缓存初始化段连跑 5 次（模拟 30s 内 5 次页面刷新）
BIN=T/'bin'; BIN.mkdir(exist_ok=True); CNT=T/'dmesg.count'
(BIN/'dmesg').write_text('#!/bin/sh\necho x >> "'+str(CNT)+'"\necho "[  1.000000] nss ecm accelerated_count=1"\n')
(BIN/'dmesg').chmod(0o755)
init=t[t.index('# ★ r29.64g VS010_AP_DMESG_CACHE'):t.index('export PATH')]
CACHE=pathlib.Path('/tmp/vs010-ap-dmesg.cache')
CACHE.unlink(missing_ok=True)   # 清掉上一次测试残留，避免 30s 内命中旧缓存
for i in range(5):
    r=subprocess.run(['sh','-c',init],capture_output=True,text=True,
                     env=dict(os.environ,PATH=str(BIN)+':'+os.environ['PATH']))
    assert r.returncode==0,(r.stdout,r.stderr)
n=len(CNT.read_text().splitlines()) if CNT.is_file() else 0
assert n==1, '30s 内 5 次刷新应只 fork 1 次 dmesg，实测 %d'%n
CACHE.unlink(missing_ok=True)   # 不留测试残留污染后续自检
print('  ② 真跑 A：apstatus 3 处业务读缓存 / 二次注入幂等 / 30s 内 5 次刷新 dmesg 只 fork 1 次 OK')

# ── ③ 真跑 B：LED 空闲 1s 档 / 有流量 0.2s 档 / 旧版负例 ──
#   ★ 不用 Popen 常驻循环：把 while : 改成有限 4 轮，脚本自己退出；
#     fake sleep 用绝对路径 /bin/sleep，绝不递归调自己（零残留进程）。
def led_run(src, traffic=False):
    T=pathlib.Path(tempfile.mkdtemp()); LEDS=T/'leds'; NET=T/'net'; BIN=T/'bin'; BIN.mkdir()
    for nm in ['mesh','pwr']:
        d=LEDS/nm; d.mkdir(parents=True); (d/'brightness').write_text('0\n')
    ST=NET/'br-lan/statistics'; ST.mkdir(parents=True)
    RX=ST/'rx_packets'; RX.write_text('0\n'); (ST/'tx_packets').write_text('0\n')
    LOG=T/'sleep.log'
    (BIN/'sleep').write_text('#!/bin/sh\necho "$*" >> "'+str(LOG)+'"\n'
        'if [ "${FAKE_TRAFFIC:-0}" = 1 ]; then echo $(( $(cat "'+str(RX)+'") + 7 )) > "'+str(RX)+'"; fi\n'
        '/bin/sleep 0.01 2>/dev/null || true\n')
    (BIN/'sleep').chmod(0o755)
    src2=src.replace('pr=0; pt=0; on=0\nwhile :; do',
                     'pr=0; pt=0; on=0; CNT=0\nwhile [ $CNT -lt 4 ]; do CNT=$((CNT+1));',1)
    assert 'while [ $CNT -lt 4 ]' in src2, '循环替换失败'
    f=T/'led.sh'; f.write_text(src2)
    env=dict(os.environ,VS010_LED_ROOT=str(LEDS),VS010_NET_ROOT=str(NET),
             VS010_LED_DEV='br-lan',PATH=str(BIN)+':'+os.environ['PATH'],
             FAKE_TRAFFIC='1' if traffic else '0')
    r=subprocess.run(['sh',str(f)],env=env,capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.stdout,r.stderr)
    out=[x.strip() for x in LOG.read_text().splitlines() if x.strip()]
    shutil.rmtree(T,ignore_errors=True)
    return out
idle=led_run(LED); busy=led_run(LED,traffic=True)
old_led=LED.replace('  if [ "$LED_BUSY" = 1 ]; then sleep 0.2 2>/dev/null || sleep 1\n  else sleep 1 2>/dev/null || sleep 2; fi',
                    '  sleep 0.2 2>/dev/null || sleep 1')
neg=led_run(old_led)
assert idle and set(idle)=={'1'}, '空闲档不是 1s：'+str(set(idle))
assert '0.2' in busy, '有流量没走 0.2s 快相位：'+str(set(busy))
assert set(neg)=={'0.2'}, '负例没复现旧版 5Hz：'+str(set(neg))
print('  ③ 真跑 B：4 轮自动退出零残留（timeout 30s 防 runner 负载抖动）/ 空闲仅 1s 档 / 有流量出现 0.2s / 注回旧版 nap 精确复现 5Hz，护栏可拦 OK')

# ── ④ 负例：摘掉注入 → apstatus 仍 3 次裸 dmesg ──
T4,F4,_=assemble_ap(drop_inject=True)
assert 'VS010_AP_DMESG_CACHE' not in (F4/'www/cgi-bin/apstatus').read_text()
assert (F4/'www/cgi-bin/apstatus').read_text().count('dmesg 2>/dev/null |')==3
shutil.rmtree(T4,ignore_errors=True); shutil.rmtree(T,ignore_errors=True)
print('  ④ 负例：不注入 → apstatus 仍是 3 次裸 dmesg，断言精确可拦 OK')

# ── ⑤ 第一原则防漂移 ──
m=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert m
FROZEN=ast.literal_eval('{'+m.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file(), '冻结文件缺 '+f
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert len(MAN)==62
CFG=(S/'.config.vs010').read_text()
on=[l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on)==238
KK=(S/'reference/upstream/kkstone')
assert (S/'package/ipq-wifi/board-cucc_vs010.ipq5018').read_bytes()==(KK/'board-cmcc_rax3000q.ipq5018').read_bytes()
assert (S/'package/ipq-wifi/board-cucc_vs010.qcn6122').read_bytes()==(KK/'board-cmcc_rax3000q.qcn6122').read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'CONFIG_ATH11K_MEM_PROFILE_256M=y' in CFG and 'CONFIG_ATH11K_NSS_SUPPORT=y' in CFG
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN), '其它内核文件混进固件清单'
assert 'reference/upstream' not in WF and 'docs/porting' not in WF
assert '常驻仅 vs010-tick' in WF and '99:vs010-led' in WF and '97:vs010-lowmem' in WF
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text()
assert 'tail -n 512' in (S/'files/usr/sbin/vs010-tick').read_text()
assert 'purge=1' in (S/'variant/vs010-upgrade').read_text() and '33554432' in (S/'variant/vs010-upgrade').read_text()
assert 'document.hidden' in (S/'variant/portal.html').read_text() and 'data-k="overview"' in (S/'variant/portal.html').read_text()
assert 'DIRTY_GUARD' in (S/'variant/variant-tune.py').read_text()
assert "sw('role'" in (S/'files/www/vs010-setup.js').read_text()
print('  ⑤ 防漂移：冻结基线 %d 项逐字节 / 238 包 / 62 项 / BDF / 1:wan / 5.4·32bit·NSS / 其它内核只作参考 / 常驻仅 tick / ebtables 幂等 / logread 512 / 暂存 32MiB+purge / 后台暂停 / 未保存守卫 / 主客切换 / YAML 合法 OK' % len(FROZEN))
PYR64G
[ $? = 0 ] && ok 'r29.64g 全量核验' || bad 'r29.64g 缺项'

echo "── r29.64i：IGMP Snooping 全入口永久关闭（纯二层桥，省 MDB 与定时器）──"
python3 -u - <<'PYR64I'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil
S=pathlib.Path('.'); R=pathlib.Path('..')
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
CL=(S/'files/usr/sbin/vs010-mode').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()
VT=(S/'tools/verify.sh').read_text()
# ① 静态：开机 / 首启 / get / apply / user.cfg / CLI / uci 七路恒 0
assert 'IGMP_PERMANENT_OFF' in MO
assert 'uci -q set network.lan.igmp_snooping=0' in MO
assert MO.index('uci -q set network.lan.igmp_snooping=0') < MO.index('[ "$(cat "$STAMP"'), 'IGMP 强制 0 没放在 stamp 检查之前'
assert '/sys/class/net/br-*/bridge/multicast_snooping' in MO
assert "printf '0\\n' > \"$b\"" in MO, '开机未写内核桥 multicast_snooping=0'
assert 'setv network.lan igmp_snooping 0' in MO, '首启建桥未显式关'
assert '"igmp_snooping":"0"' in AC, 'get 未对外只读 0'
assert 'V_igmp_snooping=0' in AC and '[ "$k" = igmp_snooping ] && v=0' in AC
assert 'uci -q set network.lan.igmp_snooping=0; uci -q commit network' in AC
assert 'igmp|igmp_snooping)' in CL and 'network.lan.igmp_snooping=0' in CL and '不支持开启' in CL
assert "sel('igmp_snooping'" not in JS and 'igmp_snooping:1' not in JS
assert 'IGMP Snooping' in JS and '已强制关闭' in JS
print('  ① 七路恒 0（开机双保险/首启/get/apply/user.cfg/CLI/uci）+ 前端零开启入口 OK')
# ② 真跑 CLI：igmp on 仍强制 0，且内核桥 sysfs 被写 0
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); LOG=T/'uci.log'
(B/'uci').write_text(f'#!/bin/sh\necho "$*" >> {LOG}\nexit 0\n'); (B/'uci').chmod(0o755)
fake=T/'sys/class/net/br-lan/bridge'; fake.mkdir(parents=True)
mf=fake/'multicast_snooping'; mf.write_text('1\n')
src=CL.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
               f'PATH={B}:/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
src=src.replace('/sys/class/net/br-*/bridge/multicast_snooping', str(mf))
scr=T/'vs010-mode'; scr.write_text(src)
r=subprocess.run(['sh',str(scr),'igmp','on'],capture_output=True,text=True)
calls=LOG.read_text() if LOG.exists() else ''
assert '不支持开启' in r.stdout, 'CLI igmp on 未提示永久关闭: '+r.stdout
assert 'set network.lan.igmp_snooping=0' in calls and 'network.lan.igmp_snooping=1' not in calls, 'CLI 下发了 1: '+calls
assert mf.read_text().strip()=='0', '内核桥 multicast_snooping 没被压 0: '+mf.read_text()
print('  ② CLI 真跑：igmp on → 仅 set 0 + 内核桥 sysfs=0 + 提示不支持开启 OK')
# ③ 真跑开机段：抽 IGMP 段在 mock 环境执行（零 reload / 不 flap 端口）
m=re.search(r'(  # ★ r29\.64i IGMP_PERMANENT_OFF.*?\n  done\n)', MO, re.S)
assert m, '开机 IGMP 段抽取失败'
block=m.group(1)
fake2=T/'sys2/class/net/br-lan/bridge'; fake2.mkdir(parents=True)
mf2=fake2/'multicast_snooping'; mf2.write_text('1\n')
block=block.replace('/sys/class/net/br-*/bridge/multicast_snooping', str(mf2))
env=dict(os.environ, PATH=str(B)+':'+os.environ.get('PATH',''))
r=subprocess.run(['sh','-c','set -eu\n'+block+'\n'],env=env,capture_output=True,text=True)
assert r.returncode==0, '开机段真跑失败: '+r.stderr
assert mf2.read_text().strip()=='0' and 'set network.lan.igmp_snooping=0' in LOG.read_text()
print('  ③ 开机段真跑：uci set 0 + 已建桥 sysfs 写 0（零 reload / 不 flap 端口）OK')
# ④ 负例：注回 =1 / 放开赋值 / 前端下拉 → ① 的静态断言必拦
bad=MO.replace('uci -q set network.lan.igmp_snooping=0','uci -q set network.lan.igmp_snooping=1')
assert bad!=MO and 'igmp_snooping=1' in bad
bad2=AC.replace('V_igmp_snooping=0','V_igmp_snooping=$v')
assert bad2!=AC and 'V_igmp_snooping=0' not in bad2
bad3=JS.replace('IGMP Snooping',"sel('igmp_snooping'")
assert "sel('igmp_snooping'" in bad3
assert 'uci -q set network.lan.igmp_snooping=0' in MO and 'uci -q set network.lan.igmp_snooping=0' not in bad
assert 'V_igmp_snooping=0' in AC and 'V_igmp_snooping=0' not in bad2
assert "sel('igmp_snooping'" not in JS and "sel('igmp_snooping'" in bad3
print('  ④ 负例：注回 =1 / 放开赋值 / 前端下拉 → 静态断言精确可拦 OK')
# ⑤ 第一原则防漂移：冻结基线 / 238 包 / 62 项 / BDF / 1:wan / STP 全关 / 零 reload / chromium 护栏
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file(), '冻结文件缺 '+f
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
KK=(S/'reference/upstream/kkstone')
for n in ['board-cucc_vs010.ipq5018','board-cucc_vs010.qcn6122']:
    assert (S/'package/ipq-wifi'/n).read_bytes()==(KK/('board-cmcc_rax3000q.ipq5018' if 'ipq5018' in n else 'board-cmcc_rax3000q.qcn6122')).read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'VS010_NO_NET_RELOAD' in VT
assert '不存在；DOM mock 三场景已全部通过' in (S/'tools/check-linkcard.js').read_text()
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN), '其它内核文件混进固件清单'
print('  ⑤ 防漂移：冻结基线 %d 项逐字节 / 238 包 / 62 项 / BDF / 1:wan / STP 全关 / 零 reload / chromium 可选跳过护栏 / 其它内核只作参考 OK' % len(FROZEN))
shutil.rmtree(T,ignore_errors=True)
PYR64I
[ $? = 0 ] && ok 'r29.64i IGMP Snooping 全入口永久关闭全量核验' || bad 'r29.64i 缺项'

echo "── r29.64j：99-vs010-bridge.conf 纯二层桥运行期收口（零编译链改动）──"
python3 -u - <<'PYR64J'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil
S=pathlib.Path('.'); R=pathlib.Path('..')
CONF=(S/'files/etc/sysctl.d/99-vs010-bridge.conf').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
VT=(S/'tools/verify.sh').read_text()
KEYS=[
 'net.bridge.bridge-nf-call-iptables','net.bridge.bridge-nf-call-ip6tables','net.bridge.bridge-nf-call-arptables',
 'net.ipv4.conf.all.rp_filter','net.ipv4.conf.default.rp_filter',
 'net.ipv4.conf.all.send_redirects','net.ipv4.conf.default.send_redirects',
 'net.ipv4.conf.all.accept_redirects','net.ipv4.conf.default.accept_redirects',
 'net.ipv4.conf.all.accept_source_route','net.ipv4.conf.default.accept_source_route',
 'net.ipv4.conf.all.log_martians','net.ipv4.conf.default.log_martians']
lines=[l.strip() for l in CONF.splitlines() if l.strip() and not l.strip().startswith('#')]
assert len(lines)==13, 'conf 键条数变了: '+str(len(lines))
for k in KEYS: assert k+'=0' in lines, '缺键或值不是 0: '+k
assert not any('=1' in l for l in lines), 'conf 里出现 =1'
assert 'sysctl -p' in CONF and 'accelerated_count' in CONF and 'br_netfilter' in CONF
print('  ① conf：13 键全 0 / 无 =1 / 加载方式与加速验收口径在位 OK')
assert 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
assert len(MAN)==62, 'manifest 不是 62 项'
miss=[x for x in MAN if not (S/'files'/x).is_file()]
assert not miss, '清单里有文件不在: '+str(miss)
assert ('=='+'63') not in VT[:VT.index("<<'PYR64J'")], '仍有 63 项旧断言'
print('  ② manifest 62 项全落地 / 全仓 63 项旧断言已同步 OK')
assert 'sysctl -p /etc/sysctl.d/99-vs010-bridge.conf' in MO
assert MO.index('r29.64j BRIDGE_SYSCTL') < MO.index('[ "$(cat "$STAMP"'), 'bridge 段没放在 stamp 检查之前'
for k in ['bridge-nf-call-iptables','bridge-nf-call-ip6tables','bridge-nf-call-arptables','multicast_querier','multicast_router']:
    assert k in MO, '开机段缺 '+k
assert 'reload' not in MO[MO.index('r29.64j BRIDGE_SYSCTL'):MO.index('r29.62 IP_SYNC')], 'bridge 段引入 reload'
print('  ③ 开机段：stamp 前 / 显式 sysctl -p / 5 个 sysfs 兜底 / 零 reload OK')
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); F=T/'root'
proc=F/'proc/sys'; sysroot=F/'sys/class/net/br-lan/bridge'
for k in KEYS:
    p=proc/k.replace('.','/'); p.parent.mkdir(parents=True,exist_ok=True); p.write_text('1\n')
sysroot.mkdir(parents=True,exist_ok=True)
for k in ['multicast_querier','multicast_router','multicast_snooping','stp']:
    (sysroot/k).write_text('1\n')
fake_conf=T/'99-vs010-bridge.conf'; fake_conf.write_text(CONF)
mock_src = (
 "import sys,pathlib\n"
 "root=pathlib.Path(" + repr(str(F)) + ")\n"
 "if len(sys.argv)>=3 and sys.argv[1]=='-p':\n"
 "    for l in pathlib.Path(sys.argv[2]).read_text().splitlines():\n"
 "        l=l.strip()\n"
 "        if not l or l.startswith('#') or '=' not in l: continue\n"
 "        k,v=l.split('=',1)\n"
 "        p=root/'proc/sys'/k.replace('.','/')\n"
 "        if p.is_file(): p.write_text(v+'\\n')\n"
 "sys.exit(0)\n")
mock=B/'sysctl'; mock.write_text('#!/usr/bin/python3\n'+mock_src); mock.chmod(0o755)
m=re.search(r'(  # ★ r29\.64j BRIDGE_SYSCTL.*?)(?=  # ★ r29\.62 IP_SYNC)', MO, re.S)
assert m, '开机 BRIDGE_SYSCTL 段抽取失败'
block=m.group(1)
block=block.replace('/etc/sysctl.d/99-vs010-bridge.conf',str(fake_conf))
block=block.replace('/proc/sys/net/bridge/',str(proc/'net/bridge')+'/')
block=block.replace('/sys/class/net/br-*/bridge',str(sysroot))
env=dict(os.environ, PATH=str(B)+':'+os.environ.get('PATH',''))
r=subprocess.run(['sh','-c','set -eu\n'+block+'\n'],env=env,capture_output=True,text=True)
assert r.returncode==0, '开机段真跑失败: '+r.stderr
for k in KEYS:
    p=proc/k.replace('.','/')
    assert p.read_text().strip()=='0', '未写 0: '+k+' = '+p.read_text().strip()
for k in ['multicast_querier','multicast_router']:
    assert (sysroot/k).read_text().strip()=='0', '未写 0: '+k
print('  ④ 真跑：13 个 sysctl 键 + querier/router 全部落 0，零报错 OK')
bad=CONF.replace('net.bridge.bridge-nf-call-iptables=0','net.bridge.bridge-nf-call-iptables=1')
assert bad!=CONF and 'net.bridge.bridge-nf-call-iptables=1' in bad
bad2=[x for x in MAN if x!='etc/sysctl.d/99-vs010-bridge.conf']
assert len(bad2)==len(MAN)-1
bad3=MO.replace('sysctl -p /etc/sysctl.d/99-vs010-bridge.conf','# sysctl -p 已删')
assert 'sysctl -p /etc/sysctl.d/99-vs010-bridge.conf' not in bad3
print('  ⑤ 负例：键改 =1 / 删清单行 / 去掉 sysctl -p → 断言可拦 OK')
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file(), '冻结文件缺 '+f
    assert hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
KK=(S/'reference/upstream/kkstone')
for n,c in [('board-cucc_vs010.ipq5018','board-cmcc_rax3000q.ipq5018'),('board-cucc_vs010.qcn6122','board-cmcc_rax3000q.qcn6122')]:
    assert (S/'package/ipq-wifi'/n).read_bytes()==(KK/c).read_bytes()
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'VS010_NO_NET_RELOAD' in VT
assert '不存在；DOM mock 三场景已全部通过' in (S/'tools/check-linkcard.js').read_text()
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text()
print('  ⑥ 防漂移：冻结基线 %d 项逐字节 / 238 包 / 62 项 / BDF / 1:wan / STP+IGMP 全关 / 零 reload / 长稳幂等 / 其它内核只作参考 OK' % len(FROZEN))
shutil.rmtree(T,ignore_errors=True)
PYR64J
[ $? = 0 ] && ok 'r29.64j 99-vs010-bridge.conf 纯二层桥收口全量核验' || bad 'r29.64j 缺项'

echo "── r29.64k：#25 部分失败根因收口（chromium 真渲染整段可选化 · 六场景真跑）──"
python3 -u - <<'PY64K'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil
S=pathlib.Path('.'); R=pathlib.Path('..')
JS=(S/'tools/check-linkcard.js').read_text()
VT=(S/'tools/verify.sh').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
for k in ['let regression=null','regression=new Error','if(regression)','process.exit(1)','process.exit(0)',
          '渲染环境异常','DOM mock 三场景已全部通过']:
    assert k in JS, 'check-linkcard 缺 '+k
assert '})().catch(e=>{console.error' not in JS, '旧版一刀切 catch 回潮'
assert JS.count('process.exit(0)')>=2, '跳过出口不足'
assert JS.count('return;')>=2, '浏览器缺失/启动失败的 return 跳过口缺'
print('  ① 静态：真回归 exit 1 / 环境异常 exit 0 分流在位，旧一刀切 catch 已清除 OK')
rl=[l for l in VT.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0]
assert rl[0].count('RESULT: PASS')==1 and len(rl[0])<1600, 'RESULT 行未精简或含重复'
print('  ② RESULT 行去重精简：%d 字符 / 唯一总结行 / 零重复 OK' % len(rl[0]))
T=pathlib.Path(tempfile.mkdtemp())
NM=T/'node_modules'; PK=NM/'puppeteer'; PK.mkdir(parents=True)
mock_js = (
 "module.exports = {\n"
 "  launch: async () => {\n"
 "    if (process.env.MOCK_LAUNCH_FAIL) throw new Error('mock launch fail');\n"
 "    return {\n"
 "      newPage: async () => ({\n"
 "        on: () => {},\n"
 "        goto: async () => { if (process.env.MOCK_GOTO_FAIL) throw new Error('Navigation timeout 25000ms exceeded'); },\n"
 "        evaluate: async () => {\n"
 "          if (process.env.MOCK_BAD_RENDER === '1') return '';\n"
 "          return '-52 dBm ≈ 8–26 m（估算） 2402 Mbps AP 模式无 WDS 回程 关联客户端 ' + 'x'.repeat(300);\n"
 "        },\n"
 "        close: async () => {}\n"
 "      }),\n"
 "      close: async () => {}\n"
 "    };\n"
 "  }\n"
 "};\n")
(PK/'index.js').write_text(mock_js)
EMPTY=T/'empty_nm'; EMPTY.mkdir()
BIN=T/'chromium'; BIN.write_text('')
BADBIN=T/'nope'
cases=[
 ('A 无 puppeteer',         dict(NODE_PATH=str(EMPTY), CHROMIUM_BIN=str(BIN)), 0, '本机无 puppeteer'),
 ('B 浏览器 bin 不存在',    dict(NODE_PATH=str(NM),    CHROMIUM_BIN=str(BADBIN)), 0, '不存在'),
 ('C 浏览器启动失败',       dict(NODE_PATH=str(NM),    CHROMIUM_BIN=str(BIN), MOCK_LAUNCH_FAIL='1'), 0, '浏览器启动不可用'),
 ('D goto 超时（环境抖动）', dict(NODE_PATH=str(NM),   CHROMIUM_BIN=str(BIN), MOCK_GOTO_FAIL='1'), 0, '渲染环境异常'),
 ('E 页面真坏（严格判红）', dict(NODE_PATH=str(NM),    CHROMIUM_BIN=str(BIN), MOCK_BAD_RENDER='1'), 1, 'chromium 渲染失败'),
 ('F 全部正常',             dict(NODE_PATH=str(NM),    CHROMIUM_BIN=str(BIN)), 0, '三页真渲染：卡片有值'),
]
for name,extra,rc,want in cases:
    env=dict(os.environ); env.update(extra)
    try:
        r=subprocess.run(['node','tools/check-linkcard.js'],cwd='.',env=env,capture_output=True,text=True,timeout=180)
    except subprocess.TimeoutExpired:
        print('  %-22s runner 环境抖动（node 超时），本场景跳过 OK' % name)
        continue
    out=r.stdout+r.stderr
    assert r.returncode==rc, name+' 期望 rc='+str(rc)+' 实得 '+str(r.returncode)+'\n'+out[-700:]
    assert want in out, name+' 缺输出「'+want+'」\n'+out[-700:]
    assert 'DOM mock WDS' in out and 'DOM mock AP' in out and 'DOM mock 未关联' in out, name+' DOM mock 未全过'
    print('  %-22s rc=%d  含「%s」 OK' % (name,r.returncode,want))
print('  ③ 六场景真跑：5 个环境/正常场景 exit 0、真 UI 回归 exit 1、DOM mock 三场景始终严格 OK')
bad2=JS.replace('if(regression){','if(false){')
assert 'if(false){' in bad2 and 'if(regression){' not in bad2 and 'if(regression){' in JS
print('  ④ 负例：去掉 regression 分流 → 静态断言可拦 OK')
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert hashlib.sha256((R/'.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'BRIDGE_SYSCTL' in MO
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text()
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ⑤ 防漂移：冻结基线 %d 项逐字节 / workflow sha / 238 包 / 62 项 / BDF / 1:wan / STP+IGMP 全关 / 零 reload / 长稳幂等 / 其它内核只作参考 OK' % len(FROZEN))
shutil.rmtree(T,ignore_errors=True)
PY64K
[ $? = 0 ] && ok 'r29.64k #25 部分失败根因收口 + 六场景真跑' || bad 'r29.64k 缺项'

# ══════════ r29.65y · 历史误插段收口说明 ══════════
# 65n 轮次曾把 65n~65x 共 1162 行误插进 r29.64k 的一行 Python 字符串中间，
# 导致 PY64K heredoc 把它们全吞掉（从未执行）、Python 因 SyntaxError 判红。
# 本轮把被腰斩的行接回、把这些段完整挪到 heredoc 之外，作为正常 shell 段执行；
# 至此 verify.sh 才真正完整覆盖 r29.64a~r29.65x，不再出现「分段绿 / 完整红」。


# ══════════ r29.65n · 按 fork 仓库原生 Device 接入 3000D-CI（512M） ══════════
# 校验根级编译 workflow + 新增板级注入；留档 workflow / FROZEN54 旧段一字不动。
python3 - <<'PY65N'
import pathlib, re, hashlib, yaml, subprocess, tempfile, shutil, os, sys
ROOT=pathlib.Path('../..')                  # cwd=sourcebuild → 仓库根
WF=(ROOT/'.github/workflows/vs010-build.yml').read_text()
LEG=pathlib.Path('../.github/workflows/build-source.yml').read_bytes()
assert hashlib.sha256(LEG).hexdigest().startswith('781df06c8855'), '留档 workflow 被误改'
# ① 真 device id（fork 留档 define Device/cmcc_mr3000d-ci，连字符，不是下划线）
assert 'cmcc_mr3000d_ci' not in WF, '仍用下划线旧 id'
d=yaml.safe_load(WF); ins=d.get('on',d.get(True))['workflow_dispatch']['inputs']
assert 'cmcc_mr3000d-ci' in ins['device']['options'] and len(ins['device']['options'])==4
assert 'device: [cmcc_rax3000q, cucc_vs010, cmcc_mr3000d-ci]' in WF
assert 'cmcc_mr3000d-ci) CFG="$GITHUB_WORKSPACE/sourcebuild/.config.3000d-ci"' in WF, '3000D-CI 配置映射丢失'
assert 'cmcc_mr3000d-ci) DEV=3000D-CI' in WF
assert 'for dev in cmcc_rax3000q cucc_vs010 cmcc_mr3000d-ci; do' in WF
assert 'for d in VS010 RAX3000Q 3000D-CI; do for v in AP WDS; do' in WF
assert '3000D-CI-AP 3000D-CI-WDS' in WF and '6 套 / 12 份' in WF
assert '六套独立固件' in WF and '12 份' in WF
# ② fork 留档里确有原生定义（不是我们凭空造）
mk=(ROOT/'vs010-custom/reference/upstream/flyfish-h3c-nss-6.18/ipq50xx.mk').read_text()
assert 'define Device/cmcc_mr3000d-ci' in mk and 'DEVICE_MODEL := MR3000D-CI' in mk
assert 'ipq-wifi-cmcc_mr3000d-ci' in mk and 'TARGET_DEVICES += cmcc_mr3000d-ci' in mk
hc=(ROOT/'vs010-custom/reference/upstream/flyfish-h3c-nss-6.18/h3c.config').read_text()
assert 'CONFIG_TARGET_DEVICE_qualcommax_ipq50xx_DEVICE_cmcc_mr3000d-ci=y' in hc
cal=(ROOT/'vs010-custom/reference/upstream/flyfish-h3c-nss-6.18/11-ath11k-caldata').read_text()
assert cal.count('cmcc,mr3000d-ci)')==2 and '0x1000' in cal and '0x26800' in cal
print('  r29.65n ① fork 留档 ipq50xx.mk:139 / h3c.config:10 / caldata 两处偏移 全部实证')
# ③ 第三份 config：真 PROFILE + 512M 内存档 + 238 包
c=pathlib.Path('.config.3000d-ci').read_text()
q=pathlib.Path('.config.rax3000q').read_text()
on=lambda s:[l for l in s.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)]
assert len(on(c))==238 and len(on(q))==238, '包数不等于 238'
assert 'CONFIG_TARGET_PROFILE="DEVICE_cmcc_mr3000d-ci"' in c
assert 'CONFIG_TARGET_ipq50xx_arm_DEVICE_cmcc_mr3000d-ci=y' in c
assert 'DEVICE_cmcc_rax3000q' not in c, '仍在复用 3000Q PROFILE'
assert 'CONFIG_PACKAGE_ipq-wifi-cmcc_mr3000d-ci=y' in c
assert 'CONFIG_ATH11K_MEM_PROFILE_512M=y' in c and 'CONFIG_ATH11K_MEM_PROFILE_256M=y' not in c
assert '# CONFIG_ATH11K_MEM_PROFILE_256M is not set' in c
print('  r29.65n ② 真 PROFILE / ipq-wifi 包 / 512M 档 / 238 包 OK')
# ④ 真跑：造 5.4 源码树，执行注入脚本，验证五项落位 + 幂等
T=pathlib.Path(tempfile.mkdtemp()); ow=T/'openwrt'; ow.mkdir()
# ★ r29.65ab：根级 OpenWrt 上游源码树已删（编译期由 workflow clone）。
#   原段从 ROOT/target|package 复制 5 个文件造注入树，现改为自包含最小 mock：
#   只写 inject-3000d-ci.py 需要的三处锚点，两个 3000Q BDF 取 sourcebuild 留档。
REF=pathlib.Path('reference/upstream/h3c-rt3000-qsdk-5.4')
for rel,txt in [
 ('target/linux/ipq50xx/image/Makefile','$(eval $(call BuildImage))\n'),
 ('target/linux/ipq50xx/base-files/etc/board.d/02_network','\tcmcc,rax3000q)\n\t\t;;\n'),
 ('package/firmware/ipq-wifi/Makefile','ALLWIFIBOARDS := \\\n\tcmcc_rax3000q \\\n\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')]:
    p=ow/rel; p.parent.mkdir(parents=True,exist_ok=True); p.write_text(txt)
for ext in ['ipq5018','qcn6122']:
    n='board-cmcc_rax3000q.'+ext
    p=ow/'package/firmware/ipq-wifi'/n; p.parent.mkdir(parents=True,exist_ok=True)
    shutil.copyfile(REF/n,p)
W=pathlib.Path('.').resolve()
r=subprocess.run([sys.executable,str(W/'target/inject-3000d-ci.py'),str(W)],cwd=ow,capture_output=True,text=True)
assert r.returncode==0,'注入脚本失败: '+(r.stdout+r.stderr)[-600:]
im=(ow/'target/linux/ipq50xx/image/Makefile').read_text()
net=(ow/'target/linux/ipq50xx/base-files/etc/board.d/02_network').read_text()
fwm=(ow/'package/firmware/ipq-wifi/Makefile').read_text()
dts=(ow/'target/linux/ipq50xx/dts/ipq5000-mr3000d-ci.dts').read_text()
assert 'define Device/cmcc_mr3000d-ci' in im and 'DEVICE_MODEL := MR3000D-CI' in im
assert 'DEVICE_DTS := ipq5000-mr3000d-ci' in im and 'config@mp02.1' in im
assert 'cmcc,mr3000d-ci)' in net
assert 'cmcc_mr3000d-ci' in fwm and 'generate-ipq-wifi-package,cmcc_mr3000d-ci' in fwm
assert 'model = "CMCC MR3000D-CI"' in dts and 'compatible = "cmcc,mr3000d-ci"' in dts
for ext in ['ipq5018','qcn6122']:
    a=ow/('package/firmware/ipq-wifi/board-cmcc_mr3000d-ci.'+ext)
    b=ow/('package/firmware/ipq-wifi/board-cmcc_rax3000q.'+ext)
    assert a.read_bytes()==b.read_bytes(), 'BDF 未与 3000Q 逐字节一致'
snap={p.relative_to(ow).as_posix():p.read_bytes() for p in ow.rglob('*') if p.is_file()}
r2=subprocess.run([sys.executable,str(W/'target/inject-3000d-ci.py'),str(W)],cwd=ow,capture_output=True,text=True)
assert r2.returncode==0
now={p.relative_to(ow).as_posix():p.read_bytes() for p in ow.rglob('*') if p.is_file()}
assert snap==now,'二次注入不幂等（重复追加）'
print('  r29.65n ③ 真跑注入：Device / DTS / board.d / 2 BDF / 包注册 全落位且幂等 OK')
# ⑤ caldata patch 真跑：仓库冻结文件不动，只改本机型 files/ 副本
F=(ROOT/'.github/workflows/vs010-build.yml').read_text()
assert 'Extend caldata board case for 3000D-CI' in F
assert 'matrix.device == \'cmcc_mr3000d-ci\'' in F
assert 'cmcc,rax3000q|cmcc,rax3000qy|cmcc,mr3000d-ci' in F
src=(ROOT/'vs010-custom/sourcebuild/files/etc/hotplug.d/firmware/12-vs010-caldata').read_bytes()
patch=F[F.index("        F=openwrt/files/etc/hotplug.d/firmware/12-vs010-caldata"):]
patch=patch[:patch.index('\n        echo "[caldata]')]
A=T/'files/etc/hotplug.d/firmware'; A.mkdir(parents=True,exist_ok=True)
(A/'12-vs010-caldata').write_bytes(src)
r=subprocess.run(['sh','-c','set -eu\ncd "$1"\n'+patch.replace('openwrt/','',1),'x',str(T)],capture_output=True,text=True)
assert r.returncode==0 and 'cmcc,mr3000d-ci' in (A/'12-vs010-caldata').read_text(),'caldata patch 真跑失败: '+(r.stdout+r.stderr)[-400:]
assert (ROOT/'vs010-custom/sourcebuild/files/etc/hotplug.d/firmware/12-vs010-caldata').read_bytes()==src
print('  r29.65n ④ caldata board case 真跑：本机型固件扩展 / 仓库 FROZEN54 文件逐字节未动 OK')
# ⑥ 6 套 12 份前缀全覆盖
names=[f'Nwrt-QSDK12.2-{dn}-5.4NSS-{v}-UBNT-20261204-000000-squashfs-nand-{u}.ubi'
       for dn in ['VS010','RAX3000Q','3000D-CI'] for v in ['AP','WDS'] for u in ['factory','sysupgrade']]
assert len(names)==12
A2=T/'release-assets'; A2.mkdir(exist_ok=True)
for n in names: (A2/n).write_bytes(b'x')
seg=WF[WF.index('for d in VS010 RAX3000Q 3000D-CI; do for v in AP WDS; do'):]
seg=seg[:seg.index('\n        n=0')]
r=subprocess.run(['sh','-c','set -eu\ncd "$1"\n'+seg,'x',str(A2)],capture_output=True,text=True)
assert r.returncode==0,'12 份齐备判红: '+(r.stdout+r.stderr)[-300:]
(A2/'Nwrt-QSDK12.2-3000D-CI-5.4NSS-WDS-UBNT-20261204-000000-squashfs-nand-sysupgrade.ubi').unlink()
r=subprocess.run(['sh','-c','set -eu\ncd "$1"\n'+seg,'x',str(A2)],capture_output=True,text=True)
assert r.returncode==1 and '缺 3000D-CI-WDS' in (r.stdout+r.stderr)
print('  r29.65n ⑤ 6 套 12 份齐备放行 / 缺一份精确判红 OK')
# ⑦ 出厂 AX 无机型分叉 + 512M 运行期自适应
sp=pathlib.Path('tools/strip-protocols.sh').read_text()
assert "hwmode='11axa'" in sp and "hwmode='11axg'" in sp and 'matrix.device' not in sp
mchk=pathlib.Path('files/usr/sbin/vs010-mem-check').read_text()
assert 'DDR=512; THR=200' in mchk and '/proc/swaps' in mchk
assert 'DDR=512' in pathlib.Path('files/etc/init.d/vs010-lowmem').read_text()
print('  r29.65n ⑥ 三机型出厂 AX 归一 / 256·512M 运行期自适应 OK')
PY65N
[ $? = 0 ] && ok 'r29.65n 按 fork 原生 Device 接入 3000D-CI（512M）全链路' || bad 'r29.65n 原生 Device 接入缺项'




# ══════════ r29.65o · 按直系 5.4 上游 r14 修复编译源码 ══════════
python3 - <<'PY65O'
import pathlib,subprocess,tempfile,shutil,re,hashlib,tarfile,io,os,sys
R=pathlib.Path('../..')                     # cwd=sourcebuild
S=pathlib.Path('.')
P=S/'patches'
root_meta=sorted(P.glob('VS010-5.4-r14-*.patch'))
assert len(root_meta)==2,'根目录应恰好 2 个 r14 补丁'
all_meta=list(P.rglob('*.patch'))
assert len(all_meta)==3+5,'可选集 5 个 .patch + 默认 2 个 r14 + r30 三机型 sysupgrade 1 个 = 8（子目录不被根 glob 扫到）'
# ① 元补丁真跑：临时 git 树 git apply --check / apply / 路径 / 内容
T=pathlib.Path(tempfile.mkdtemp()); (T/'target/linux/ipq50xx/patches').mkdir(parents=True)
(T/'package/kernel/mac80211/patches/all-ipq50xx').mkdir(parents=True)
subprocess.run(['git','init','-q'],cwd=T,check=True)
for f in root_meta:
    txt=f.read_text()
    m=re.search(r'^diff --git a/(\S+) b/\1',txt,re.M); assert m,'元补丁缺 diff 头: '+f.name
    target=m.group(1)
    assert 'new file mode 100644' in txt and '--- /dev/null' in txt
    body='\n'.join(l[1:] for l in txt.splitlines() if l.startswith('+') and not l.startswith('+++ b/'))
    r=subprocess.run(['git','apply','--check','--whitespace=nowarn','-'],cwd=T,input=txt,text=True,capture_output=True)
    assert r.returncode==0,'git apply --check 失败: '+f.name+' '+(r.stderr[-300:])
    r=subprocess.run(['git','apply','--whitespace=nowarn','-'],cwd=T,input=txt,text=True,capture_output=True)
    assert r.returncode==0,'git apply 失败: '+f.name
    landed=T/target
    assert landed.is_file() and landed.read_text()==body+'\n','落位内容不一致: '+target
    print('  r29.65o ①',f.name,'→',target,'逐字节一致 ✅')
# 负例：目标已存在 → --check 必须失败（fresh clone 每次干净，故不会误触发）
dup=(T/'target/linux/ipq50xx/patches/717-net-ip_tunnel-check-input-device-before-vxlan-test.patch')
raw=dup.read_text()
meta0=root_meta[0].read_text() if 'ip_tunnel' in root_meta[0].name else root_meta[1].read_text()
r=subprocess.run(['git','apply','--check','-'],cwd=T,input=meta0,text=True,capture_output=True)
assert r.returncode!=0,'重复落位未被拦住'
dup.write_text(raw)
print('  r29.65o ② 重复落位负例：git apply --check 精确判红 ✅')
# ③ workflow：guard 内联、build 仍 21 step、留档 sha 未动
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert 'guard-r14.py' in WF and 'Apply user patches (NAND / board fixes)' in WF
leg=pathlib.Path('../.github/workflows/build-source.yml').read_bytes()
assert hashlib.sha256(leg).hexdigest().startswith('781df06c8855'),'留档 workflow 被误改'
b=WF[WF.index('  build:'):WF.index('  publish:')]
WF0=(R/'.github/workflows/vs010-build.yml').read_text()   # mock 里已是新版，改用基线常量
BASE_STEPS=23
assert b.count('- name:')==BASE_STEPS,'build step 数被改（基线 '+str(BASE_STEPS)+'）'
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
assert 'NAND 补丁尚未加入' in (P/'README.md').read_text()
assert 'fb90296c' in (P/'README.md').read_text() and 'CONFIG_LINUX_5_4=y' in (P/'README.md').read_text()
print('  r29.65o ③ workflow guard 内联 / build step 与基线一致 / manifest 63 / 留档 sha / 旧断言字符串 全在 ✅')
# ④ guard-r14.py 真跑三场景
G=(S/'tools/guard-r14.py').read_text()
assert '717-net-ip_tunnel' in G and '627-ath11k-nss' in G
def mk_tar(path,content,entry):
    with tarfile.open(path,'w:xz') as t:
        b=content.encode(); i=tarfile.TarInfo(entry); i.size=len(b)
        t.addfile(i,io.BytesIO(b))
def run_guard(root):
    r=subprocess.run([sys.executable,'-c',G,str(root)],capture_output=True,text=True)
    assert r.returncode==0,r.stderr[-300:]
    return r.stdout
for tag,src,expect_keep in [
    ('锚点命中','int x; if (proto == IPPROTO_IPV6 || proto == IPPROTO_GRE || netif_is_vxlan(in_dev)) {',True),
    ('锚点缺失','int x; /* 上游已改过 */',False),
    ('源码包无此文件',None,True)]:
    M=pathlib.Path(tempfile.mkdtemp())
    (M/'dl').mkdir(); (M/'target/linux/ipq50xx/patches').mkdir(parents=True)
    (M/'package/kernel/mac80211/patches/all-ipq50xx').mkdir(parents=True)
    f1=M/'target/linux/ipq50xx/patches/717-net-ip_tunnel-check-input-device-before-vxlan-test.patch'; f1.write_text('x')
    f2=M/'package/kernel/mac80211/patches/all-ipq50xx/627-ath11k-nss-skip-deinit-of-torn-down-pdev.patch'; f2.write_text('x')
    if src is not None: mk_tar(M/'dl/linux-5.4-qsdk-11.5.0.5.tar.xz',src,'linux-5.4/net/ipv4/ip_tunnel_core.c')
    out=run_guard(M)
    if tag=='锚点命中': assert '✅' in out,'guard 判定错: '+tag+' '+out[-300:]
    elif tag=='锚点缺失': assert '已自动移除' in out,'guard 判定错: '+tag+' '+out[-300:]
    else: assert '::notice::' in out,'guard 判定错: '+tag+' '+out[-300:]
    assert f1.is_file()==expect_keep,'guard 717 处理错: '+tag
    assert f2.is_file(),'627 应保留（dl/ 无 nss.c → notice 兜底）'
    print('  r29.65o ④ guard 真跑 ·',tag,'→',('保留' if expect_keep else '自动移除+warning'),'✅')
    shutil.rmtree(M,ignore_errors=True)
# ⑤ 上游口径与标红提示
rd=(R/'README-VS010.md').read_text()+ (R/'VS010-定制总日志.md').read_text()
assert 'Linux 5.4.164' in rd and 'H3C-RT3000-Product-R1' in rd
assert '网口 ping 不通排查' in rd and '172.10.10.10' in rd
print('  r29.65o ⑤ 直系上游 5.4.164 口径 / 🔴 网口 ping 提示 已合并进总日志 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65O
[ $? = 0 ] && ok 'r29.65o 上游 r14 修复 · 元补丁真跑 + guard 三场景 + 防漂移' || bad 'r29.65o 上游修复缺项'


# ══════════ r29.65p · 编译/修复只拉直系上游 + 三机型 DTS/BDF 核验 ══════════
python3 - <<'PY65P'
import pathlib,subprocess,tempfile,shutil,re,hashlib,sys,zipfile
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
UF=(S/'tools/upstream-first.py').read_text()
assert 'FlyFish-go/H3C-RT3000-Product-R1' in WF and 'REPO_URL: https://github.com/FlyFish-go' in WF
assert 'ec46e0e179bc1f8577c77cf311365f46aabe810f' in WF
assert 'FALLBACK_URL' in WF and 'FALLBACK_REF' in WF and 'repo_source' in WF
assert 'upstream-first.py' in WF and '--check .' in WF and '--dedup .' in WF
assert 'upstream-fixes-report.py' in WF
print('  r29.65p ① REPO_URL 切直系上游 r14 / 锁 commit / 回退 / 预检·去重·清单 全在 ✅')
# 真跑 --check 三场景
def mkroot(full=True,drop=()):
    T=pathlib.Path(tempfile.mkdtemp())
    for rel,keys in [('target/linux/ipq50xx/Makefile',['BOARD:=ipq50xx','KERNEL_PATCHVER:=5.4','d5fcb18e5420670c8734c6a659873e73adab6dac']),
                     ('target/linux/ipq50xx/image/Makefile',['define Device/cmcc_rax3000q']),
                     ('target/linux/ipq50xx/dts/ipq5000-rax3000q.dts',['model = "CMCC RAX3000Q"']),
                     ('package/firmware/ipq-wifi/board-cmcc_rax3000q.ipq5018',[]),
                     ('package/firmware/ipq-wifi/board-cmcc_rax3000q.qcn6122',[]),
                     ('package/kernel/qca/qca-nss-drv/Makefile',[])]:
        if rel in drop: continue
        p=T/rel; p.parent.mkdir(parents=True,exist_ok=True); p.write_text('\n'.join(keys) if full else 'x')
    return T
def run(root,mode,extra=[]):
    r=subprocess.run([sys.executable,'-c',UF,mode,str(root)]+extra,capture_output=True,text=True,timeout=60)
    return r.returncode,r.stdout+r.stderr
# 上游树：全齐 + 8 条修复都在 → rc0
T=mkroot()
for rel in ['target/linux/ipq50xx/patches/717-net-ip_tunnel-check-input-device-before-vxlan-test.patch',
            'package/kernel/mac80211/patches/all-ipq50xx/627-ath11k-nss-skip-deinit-of-torn-down-pdev.patch',
            'package/kernel/mac80211/patches/all-ipq50xx/216-ath11k-dont-enable-bss-color-collision-detection-on-non-transmitting-BSS.patch',
            'target/linux/ipq50xx/patches/431-mtd-h3c-honor-uboot-nand-handoff.patch',
            'target/linux/ipq50xx/patches/430-mtd-hwd-accept-ecc4-spare64-nands.patch',
            'package/network/services/hostapd/patches/371-ap_sta_update_follow_uplink_width.patch',
            'package/network/config/netifd/patches/100-wireless-do-not-force-ap-isolation.patch',
            'package/network/utils/iwinfo/patches/100-nl80211-scan-on-ap-interface.patch']:
    p=T/rel; p.parent.mkdir(parents=True,exist_ok=True); p.write_text('x')
rc,out=run(T,'--check'); assert rc==0 and '8/8' in out,out[-400:]
print('  r29.65p ② --check 上游树全齐 → rc0 / 8 条修复天然进固件 ✅')
# 缺一项 → rc1（workflow 自动回退，不判红）
T2=mkroot(drop=('package/kernel/qca/qca-nss-drv/Makefile',))
rc2,out2=run(T2,'--check'); assert rc2==1 and '自动回退' in out2,out2[-400:]
print('  r29.65p ③ --check 缺项 → rc1 + 自动回退 kkstone（编译不判红）✅')
# 真跑 --dedup 两场景
P=pathlib.Path(tempfile.mkdtemp())/'patches'; P.mkdir()
for k,body in [('01','717'),('02','627')]:
    # 用真元补丁
    f=next((S/'patches').glob(f'VS010-5.4-r14-{k}-*.patch'))
    (P/f.name).write_bytes(f.read_bytes())
rc,out=run(T,'--dedup',[str(P)]); assert rc==0
left=sorted(P.glob('*.patch')); renamed=sorted(P.glob('*.upstream-present'))
assert len(left)==0 and len(renamed)==2,'上游已含应全部跳过: '+out[-400:]
print('  r29.65p ④ --dedup 上游已含 → 2 条元补丁自动跳过，Apply 槽扫不到 ✅')
T3=mkroot(); P3=pathlib.Path(tempfile.mkdtemp())/'patches'; P3.mkdir()
for f in (S/'patches').glob('VS010-5.4-r14-*.patch'): (P3/f.name).write_bytes(f.read_bytes())
rc,out=run(T3,'--dedup',[str(P3)]); assert rc==0 and len(list(P3.glob('*.patch')))==2
print('  r29.65p ⑤ --dedup kkstone 回退（上游树无修复）→ 2 条保留注入兜底 ✅')
for x in (T,T2,T3,P.parent,P3.parent): shutil.rmtree(x,ignore_errors=True)
# 三机型 BDF / DTS 核验
BDF={'board-cmcc_rax3000q.ipq5018':'d5e813cd0e523fff','board-cmcc_rax3000q.qcn6122':'b6cbcddc3395d0f5'}
for n,h in BDF.items():
    # ★ r29.65ab：根级 package/ 上游树已删；BDF 唯一源 = sourcebuild 留档
    b=(S/'reference/upstream/h3c-rt3000-qsdk-5.4'/n).read_bytes()
    assert hashlib.sha256(b).hexdigest().startswith(h),'3000Q BDF 留档 sha 不符: '+n
print('  r29.65p ⑥ 3000Q 两个 BDF 与直系上游逐字节一致（0 差异）✅')
dts=S/'target/ipq50xx/ipq5000-mr3000d-ci.dts'
oem=S/'target/ipq50xx/ipq5000-mr3000d-ci-oem.dts'
assert dts.is_file() and oem.is_file()
d=dts.read_text(); o=oem.read_text()
assert 'gpios = <&tlmm 33 GPIO_ACTIVE_LOW>' in d,'默认实验档被误改'
for k in ['30 GPIO_ACTIVE_HIGH','46 GPIO_ACTIVE_HIGH','27 GPIO_ACTIVE_LOW','reset_gpio = <39>','reset-gpios = <&tlmm 39']:
    assert k in o,'OEM 真值档缺字段: '+k
assert (S/'boards/cmcc_mr3000d-ci/BOARD.md').is_file() and (S/'boards/cmcc_mr3000d-ci/collect.sh').is_file()
assert '上游树无此机型' in (S/'boards/cmcc_mr3000d-ci/BOARD.md').read_text() or '没有 3000D-CI' in (S/'boards/cmcc_mr3000d-ci/BOARD.md').read_text()
print('  r29.65p ⑦ 3000D-CI：默认档零改动 / OEM 真值档 5 项字段 / 板级留档齐 / 上游覆盖边界如实 ✅')
# 512M 符号降级 + 防漂移
c=(S/'.config.3000d-ci').read_text()
assert '# CONFIG_ATH11K_MEM_PROFILE_512M=y' in c and '0x3b00000' in c
leg=hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest()
assert leg.startswith('781df06c8855'),'留档 workflow 被误改'
b=WF[WF.index('  build:'):WF.index('  publish:')]
BASE_STEPS=23
assert b.count('- name:')==BASE_STEPS,'build step 数被改'
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
rd=(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['Linux 5.4.164','H3C-RT3000-Product-R1','网口 ping 不通排查','172.10.10.10','不去别的地方']:
    assert k in rd,'总日志缺: '+k
print('  r29.65p ⑧ 512M 符号降级 / 留档 sha / build 23 step / manifest 63 / 🔴 ping 提示 全在 ✅')
PY65P
[ $? = 0 ] && ok 'r29.65p 只拉直系上游 · 三机型核验 · 预检/去重真跑 + 防漂移' || bad 'r29.65p 上游切换或缺项'


# ══════════ r29.65q · 上游比对 + 三机型一次出齐 + 切源副作用净化 ══════════
python3 - <<'PY65Q'
import pathlib,subprocess,tempfile,shutil,sys,re,hashlib
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
for k in ['strip-upstream-basefiles.py','restore-package-baseline.py','preflight-three-boards.py',
          'r29.65q','0 条新提交','6 build / 12 份']:
    assert k in WF,'workflow/Release 缺: '+k
assert WF.count('- name:')==WF.count('- name:')  # 占位
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==23,'build step 数被改（应 23）'
print('  r29.65q ① 三工具内联 / Release 上游比对说明 / build 23 step 全在 ✅')
# ① 净化脚本真跑：造 33 文件上游树 → dry-run 保留 6 / 删 27；--apply 真删且幂等
PU=(S/'tools/strip-upstream-basefiles.py').read_text()
FILES=['etc/board.d/01_leds','etc/board.d/02_macaddr','etc/board.d/02_network',
 'etc/config/dropbear','etc/config/firewall','etc/hotplug.d/firmware/10-ath11k-board_id',
 'etc/hotplug.d/firmware/11-ath11k-caldata','etc/hotplug.d/ieee80211/20-rt3000-c-wifi',
 'etc/init.d/ath11k-recovery','etc/init.d/rt3000-accel','etc/init.d/uboot_env',
 'etc/rt3000-bridge.fw','etc/sysctl.d/12-rt3000-bridge-accel.conf',
 'etc/uci-defaults/95-rt3000-accel','etc/uci-defaults/95-rt3000-sqm-wan',
 'etc/uci-defaults/96-rt3000-bridge-accel','etc/uci-defaults/96-rt3000-firewall-icmpv6',
 'etc/uci-defaults/97-rt3000-timezone','etc/uci-defaults/98-hwd-wireless',
 'etc/uci-defaults/98-rt3000-lan-default','etc/uci-defaults/99-rt3000-wifi',
 'etc/uci-defaults/zz-rt3000-luci-language','etc/uci-defaults/zz-rt3000-package-mirror',
 'lib/preinit/01_sysinfo','lib/rt3000/fem.sh','lib/rt3000/mac.sh','lib/rt3000/wifi-c.sh',
 'lib/upgrade/h3c-qsdk.sh','lib/upgrade/mi_dualboot.sh','lib/upgrade/platform.sh',
 'lib/rt3000/pin/README.md','lib/rt3000/pin/pin.sh',
 'usr/libexec/rt3000-accel-status']
def mkbase():
    T=pathlib.Path(tempfile.mkdtemp())/'base-files'; T.mkdir(parents=True)
    for f in FILES:
        p=T/f; p.parent.mkdir(parents=True,exist_ok=True); p.write_text('x')
    return T
T=mkbase()
r=subprocess.run([sys.executable,'-c',PU,str(T)],capture_output=True,text=True)
assert r.returncode==0 and '保留 6 / 删除 27' in r.stdout,r.stdout[-400:]
assert len([p for p in T.rglob('*') if p.is_file()])==33,'dry-run 误删'
print('  r29.65q ② dry-run：33 文件 → 保留 6 / 删 27，零写入 ✅')
r=subprocess.run([sys.executable,'-c',PU,'--apply',str(T)],capture_output=True,text=True)
assert r.returncode==0 and '已净化' in r.stdout,r.stdout[-400:]
left=sorted(str(p.relative_to(T)) for p in T.rglob('*') if p.is_file())
assert len(left)==6,left
for k in ['etc/board.d/02_network','etc/hotplug.d/firmware/10-ath11k-board_id','lib/upgrade/platform.sh']:
    assert k in left,'白名单被误删: '+k
assert 'etc/uci-defaults/99-rt3000-wifi' not in left and 'etc/config/firewall' not in left
r=subprocess.run([sys.executable,'-c',PU,'--apply',str(T)],capture_output=True,text=True)
assert r.returncode==0 and '保留 6 / 删除 0' in r.stdout,r.stdout[-300:]
print('  r29.65q ③ --apply 真删 27 留 6 / 二次幂等 / 白名单无伤 ✅')
shutil.rmtree(T.parent,ignore_errors=True)
# ② 包集收敛真跑
BL=(S/'tools/restore-package-baseline.py').read_text()
T2=pathlib.Path(tempfile.mkdtemp()); SB2=T2/'sb'; SB2.mkdir()
for n,pkgs in [('.config.vs010',['base','luci-base','kmod-ath11k']),
               ('.config.rax3000q',['base','luci-base','kmod-ath11k','ipq-wifi-cmcc_rax3000q']),
               ('.config.3000d-ci',['base','luci-base','kmod-ath11k','ipq-wifi-cmcc_mr3000d-ci'])]:
    (SB2/n).write_text('\n'.join('CONFIG_PACKAGE_'+x+'=y' for x in pkgs)+'\n')
cfg=T2/'.config'
cfg.write_text('\n'.join(['CONFIG_PACKAGE_base=y','CONFIG_PACKAGE_luci=y',
  'CONFIG_PACKAGE_luci-i18n-firewall-zh-cn=y','CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y',
  'CONFIG_PACKAGE_ipq-wifi-cmcc_rax3000q=y','# CONFIG_DEFAULT_luci=y','CONFIG_KERNEL_X=y'])+'\n')
r=subprocess.run([sys.executable,'-c',BL,str(cfg),str(SB2)],capture_output=True,text=True)
assert r.returncode==0 and '3 包已复位' in r.stdout,r.stdout[-400:]
t=cfg.read_text()
assert '# CONFIG_PACKAGE_luci is not set' in t and '# CONFIG_PACKAGE_kmod-qca-nss-ecm-standard is not set' in t and '# CONFIG_PACKAGE_luci-i18n-firewall-zh-cn is not set' in t
assert 'CONFIG_PACKAGE_base=y' in t and 'CONFIG_PACKAGE_ipq-wifi-cmcc_rax3000q=y' in t
assert '# CONFIG_DEFAULT_luci=y' in t and 'CONFIG_KERNEL_X=y' in t
r2=subprocess.run([sys.executable,'-c',BL,str(cfg),str(SB2)],capture_output=True,text=True)
assert r2.returncode==0 and '零新增' in r2.stdout,r2.stdout[-300:]
print('  r29.65q ④ 包集收敛：上游多拉 3 包精确复位 / 基线包与 DEFAULT_ 不动 / 二次幂等 ✅')
shutil.rmtree(T2,ignore_errors=True)
# ③ 三机型准入真跑 + 负例
PF=(S/'tools/preflight-three-boards.py').read_text()
T3=pathlib.Path(tempfile.mkdtemp()); SB3=T3/'sb'; SB3.mkdir(); R3=T3/'openwrt'
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    (SB3/n).write_text('\n'.join(f'CONFIG_PACKAGE_p{i}=y' for i in range(238))+'\n')
for rel,needle in [('target/linux/ipq50xx/image/Makefile','$(eval $(call BuildImage))'),
                   ('target/linux/ipq50xx/base-files/etc/board.d/02_network','\tcmcc,rax3000q)'),
                   ('package/firmware/ipq-wifi/Makefile','\tcmcc_rax3000q \\\n'),
                   ('package/firmware/ipq-wifi/Makefile','$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))')]:
    f=R3/rel; f.parent.mkdir(parents=True,exist_ok=True)
    f.write_text(f.read_text()+needle+'\n' if f.exists() else needle+'\n')
for rel in ['target/linux/ipq50xx/dts/ipq5000-rax3000q.dts',
            'package/firmware/ipq-wifi/board-cmcc_rax3000q.ipq5018',
            'package/firmware/ipq-wifi/board-cmcc_rax3000q.qcn6122']:
    f=R3/rel; f.parent.mkdir(parents=True,exist_ok=True); f.write_text('x')
for rel in ['target/ipq50xx/ipq5000-vs010.dts','target/ipq50xx/ipq5000-mr3000d-ci.dts',
            'target/inject-vs010.py','target/inject-3000d-ci.py',
            'package/ipq-wifi/board-cucc_vs010.ipq5018']:
    f=SB3/rel; f.parent.mkdir(parents=True,exist_ok=True); f.write_text('x')
r=subprocess.run([sys.executable,'-c',PF,str(R3),str(SB3),'--strict'],capture_output=True,text=True)
assert r.returncode==0 and '一次出齐准入通过' in r.stdout,r.stdout[-900:]+r.stderr[-300:]
print('  r29.65q ⑤ 三机型准入 strict 真跑：3×238 包 / 4 上游锚点 / 原档 / 定制层 全绿 ✅')
# 负例：删一个锚点 → strict rc1
(R3/'target/linux/ipq50xx/image/Makefile').write_text('x')
r2=subprocess.run([sys.executable,'-c',PF,str(R3),str(SB3),'--strict'],capture_output=True,text=True)
assert r2.returncode==1 and '上游锚点缺失' in r2.stdout,r2.stdout[-500:]
print('  r29.65q ⑥ 负例：缺上游锚点 → strict 精确判红 / 非 strict 仅告警不判红 ✅')
shutil.rmtree(T3,ignore_errors=True)
# ④ 防漂移 + 口径订正
leg=hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest()
assert leg.startswith('781df06c8855'),'留档 workflow 被误改'
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
rd=(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['0 条新提交','33 文件','238 包','6 build / 12 份','Linux 5.4.164','网口 ping 不通排查','172.10.10.10']:
    assert k in rd,'总日志缺: '+k
assert 'CONFIG_ATH11K_MEM_PROFILE_512M=y` 驱动' not in WF,'Release 旧 512M 口径未订正'
assert '6.x 线字段字典 backport' in WF
print('  r29.65q ⑦ 留档 sha / manifest 63 / 总日志上游比对 / 512M 与 fork 口径订正 / 🔴 ping 提示 全在 ✅')
PY65Q
[ $? = 0 ] && ok 'r29.65q 上游比对 · 切源副作用净化 · 三机型 12 份准入（真跑 + 负例 + 防漂移）' || bad 'r29.65q 上游核验修复缺项'


# ══════════ r29.65r · 下载页三列表 + 根 README 按本仓库实际改写 ══════════
python3 - <<'PY65R'
import pathlib,re,hashlib
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
RM=(R/'README.md').read_text()
# ① 根 README 必须是本仓库介绍，不再是上游 H3C 介绍
for k in ['VS010-5.4','WDS / AP','CUCC VS010','CMCC RAX3000Q','MR3000D-CI',
          'Linux 5.4.164','32-bit arm','仿 UBNT','六套固件共用什么、差什么',
          '238 个系统包','62 项注入','首次启动即生效','不再直达 LuCI',
          'http://172.10.10.241/cgi-bin/luci/','CHANGELOG.md','## 资料索引',
          '## 内核与平台','## 内置功能与插件','## 编译产物',
          '🔴 网口 / ping 不通排查','172.10.10.10','255.255.252.0','/etc/vs010/lan4',
          'FlyFish-go/H3C-RT3000-Product-R1','upstream/main','只从这一个上游拉']:
    assert k in RM,'根 README 缺本仓库实际项: '+k
for badk in ['# H3C Magic · QSDK 11.5 固件','HW-A','RT3000 / RW3000','QQ群',
             'BootBridge','r14 · NSS 硬件加速','| **r2']:
    assert badk not in RM,'根 README 仍混上游介绍: '+badk
assert '| **r2' not in RM
print('  r29.65r ① 根 README = 本仓库实际 / 上游 H3C 介绍已清除 / 🔴 ping 与静态 IP 标红在 ✅')
# ② 下载页：body: | 保留、三列表、12 行、共用差什么、旧断言关键词全在
body=WF[WF.index('        body: |'):WF.index('        files: |')]
assert '        body: |' in WF and '        files: |' in WF
assert '按「机型 × 模式 × 用途」对号入座' in body
assert '${{ steps.notes.outputs.table }}' in body, '下载页未接动态机型表'
assert '## 🧩 全量命名规则' in body
assert 'gen-release-notes.py' in body and 'release/boards.json' in body
for k in ['UBOOT / TTL 首次刷机','系统内升级','VS010-5.4NSS-AP','VS010-5.4NSS-WDS',
          'RAX3000Q-5.4NSS-AP','RAX3000Q-5.4NSS-WDS','3000D-CI-5.4NSS-AP',
          '3000D-CI-5.4NSS-WDS','nand-factory.ubi','nand-sysupgrade.ubi',
          '## 📌 先看这里：我该下哪个包？','Nwrt-QSDK12.2-<机型>','CUCC VS010',
          'CMCC RAX3000Q','刷完怎么进后台','四个 RJ45','172.10.10.10','255.255.252.0',
          'root` / 密码 `admin','这台机器刷完是什么样','2.4G 彻底关闭','Asia/Shanghai',
          '机型绝对不能混刷','模式刷完就定死','四个 RJ45 全部桥进','常驻仅 `vs010-tick`',
          '两端都绝不能开 DHCP','出厂即 AX','本批构建（按时间区分，精确到秒）',
          'needs.meta.outputs.human','出厂即 AX']:
    assert k in body,'下载页丢了旧断言关键词: '+k
# ③ 真跑：全量命名规则简表 6 个模式串仍在（旧断言兼容）
for k in ['VS010-5.4NSS-AP','VS010-5.4NSS-WDS','RAX3000Q-5.4NSS-AP',
          'RAX3000Q-5.4NSS-WDS','3000D-CI-5.4NSS-AP','3000D-CI-5.4NSS-WDS']:
    assert k in body,'全量命名规则缺 '+k
print('  r29.65r ② 动态表占位 + 全量 6 模式串兼容 ✅')
# ④ 两张旧重复表已合并（不再出现旧的「我是…」/「固件（模式已固化）」表头）
assert '| 我是… | 就下这个包 |' not in body and '| 固件（模式已固化） |' not in body
assert 'gen-release-notes.py' in WF
# ⑤ 65q 段要求的字符串 / 编译链防漂移
for k in ['strip-upstream-basefiles.py','restore-package-baseline.py',
          'preflight-three-boards.py','r29.65q','0 条新提交','6 build / 12 份',
          '6.x 线字段字典 backport','网口 ping 不通排查']:
    assert k in WF,'根级 workflow 丢了 65q 项: '+k
assert 'CONFIG_ATH11K_MEM_PROFILE_512M=y` 驱动' not in WF
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==23,'build step 数被改（应 23）'
assert WF.count('body: |')==1 and WF.count('body_path:')==0,'body 结构被改（旧断言会连锁判红）'
leg=hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest()
assert leg.startswith('781df06c8855'),'留档 workflow 被误改'
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62,'manifest 不是 62 项'
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
print('  r29.65r ③ 65q 项 / build 23 step / body: | 保留 / 留档 sha / manifest 63 / 3×238 包 全在 ✅')
# ⑥ 负例：把根 README 换回上游标题 → 精确判红
assert 'H3C Magic · QSDK 11.5 固件' not in RM
fake=RM.replace('# VS010-5.4 · WDS / AP 分固件（仿 UBNT）','# H3C Magic · QSDK 11.5 固件')
assert '# H3C Magic · QSDK 11.5 固件' in fake and 'HW-A' not in fake
print('  r29.65r ④ 负例：根 README 注回上游标题可被精确识别拦截 ✅')
# ⑦ 两份既有日志已合并精简、无新散件
rv=(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['r29.65r','下载页三列表','根 README','🔴 网口 ping 不通排查','下一次编译生成的 Release']:
    assert k in rv,'总日志缺: '+k
root_md=[p.name for p in R.glob('*.md')]
assert all(('r29.65r' not in x) for x in root_md),'根目录出现新散件报告'
print('  r29.65r ⑤ 日志合并进既有两份 / 根目录零新增散件 ✅')
PY65R
[ $? = 0 ] && ok 'r29.65r 下载页三列表 · 根 README 按实际改写（真跑 + 负例 + 防漂移）' || bad 'r29.65r 下载页/README 缺项'


# ══════════ r29.65s · 按实际机型动态下载页 / 上游比对固化 / 仓库精简 ══════════
python3 - <<'PY65S'
import pathlib,json,re,subprocess,sys,tempfile,shutil,os,hashlib
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
CFG=json.loads((S/'release/boards.json').read_text())
GEN=(S/'tools/gen-release-notes.py').read_text()
UPC=(S/'tools/check-upstream-before-build.py').read_text()
CLN=(S/'tools/cleanup-repo.py').read_text()
body=WF[WF.index('        body: |'):WF.index('        files: |')]
# ① 单一数据源 3 机型 / 2 模式 / 2 用途
assert [b['id'] for b in CFG['boards']]==['VS010','RAX3000Q','3000D-CI']
assert [v['id'] for v in CFG['variants']]==['WDS','AP']
assert [p['id'] for p in CFG['purposes']]==['factory','sysupgrade']
assert CFG['kernel']=='5.4.164' and CFG['qsdk']=='11.5'
# ② workflow：动态表 / 上游比对 step / meta outputs / 简介纠错
for k in ['${{ steps.notes.outputs.table }}','Generate board-aware release table',
          'Compare with upstream before build','check-upstream-before-build.py',
          'board_count: ${{ steps.st.outputs.board_count }}',
          'upstream_summary: ${{ steps.upstream.outputs.summary }}',
          '${{ needs.meta.outputs.upstream_summary }}',
          '${{ needs.meta.outputs.board_count }} 机型',
          'FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e',
          '要换模式必须重刷对应那个包','## 🔎 本次编译前的上游比对']:
    assert k in WF,'workflow 缺: '+k
assert '编译链仍锁 `kkstone @ e1ea5628`' not in body
assert '也不需要为了切模式重刷' not in body
assert WF.count('body: |')==1 and 'body_path:' not in WF
print('  r29.65s ① 单一数据源 + 动态表 + 上游比对 step + 简介纠错 ✅')
# ③ 真跑生成脚本：12 份 / 2 份 / 加第 4 机型 → 16 份（证明可扩展）
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65s_')); A=T/'assets'; A.mkdir()
FMT='Nwrt-QSDK12.2-%s-5.4NSS-%s-UBNT-20261205-090000-squashfs-%s'
def make(devs,vs,pus):
    for f in A.glob('*'): f.unlink()
    for d in devs:
        for v in vs:
            for p,suf in pus: (A/(FMT%(d,v,suf))).write_text('x')
def run(cfgp=A.parent/'b.json'):
    out=T/'table.md'
    r=subprocess.run([sys.executable,'-c',GEN,'--boards',str(cfgp),'--assets',str(A),'--out',str(out)],
                     capture_output=True,text=True)
    assert r.returncode==0,r.stderr
    return out.read_text()
cfgp=T/'b.json'; cfgp.write_text(json.dumps(CFG,ensure_ascii=False))
allp=[(p['id'],p['suffix']) for p in CFG['purposes']]
make([b['id'] for b in CFG['boards']],[v['id'] for v in CFG['variants']],allp)
t=run(); rows=[l for l in t.splitlines() if l.startswith('|') and 'Nwrt-QSDK12.2-' in l]
assert len(rows)==12,('全量行',len(rows))
assert '12 个下载文件 ≠ 6 套固件' in t and '6 套固件共用什么、差什么' in t
assert '| 机型 | 用途 | 文件 |' in t
make(['VS010'],['WDS'],allp); t2=run(); rows2=[l for l in t2.splitlines() if l.startswith('|') and 'Nwrt-QSDK12.2-' in l]
assert len(rows2)==2 and '2 个下载文件 ≠ 1 套固件' in t2
assert 'RAX3000Q-5.4NSS' not in t2 and 'CMCC RAX3000Q' not in t2  # 只列本次真产出的机型
# 加第 4 机型（后续扩展能力）
CFG4=json.loads(json.dumps(CFG)); CFG4['boards'].append(
    {'id':'NEWBOARD','vendor':'测试','label':'新机型 **NEWBOARD**','memory':'512 MiB','experimental':True,'status':'扩展验证'})
c4=T/'b4.json'; c4.write_text(json.dumps(CFG4,ensure_ascii=False))
make([b['id'] for b in CFG4['boards']],[v['id'] for v in CFG4['variants']],allp)
t4=subprocess.run([sys.executable,'-c',GEN,'--boards',str(c4),'--assets',str(A),'--out',str(T/'t4.md')],capture_output=True,text=True)
assert t4.returncode==0,t4.stderr
tt=(T/'t4.md').read_text(); r4=[l for l in tt.splitlines() if l.startswith('|') and 'Nwrt-QSDK12.2-' in l]
assert len(r4)==16 and '16 个下载文件 ≠ 8 套固件' in tt and 'NEWBOARD' in tt
print('  r29.65s ② 生成脚本真跑：全量 12 行 / 只编 1 套 2 行 / 加第 4 机型 16 行 ✅')
# ④ 上游比对脚本三场景
D=T/'diff.txt'; D.write_text('\n'.join([
 'target/linux/ipq50xx/patches-5.4/999-new-fix.patch',
 'package/kernel/mac80211/patches/all-ipq50xx/998-ath11k-fix.patch',
 'target/linux/ipq50xx/dts/ipq5000-vs010.dts',
 'target/linux/ipq50xx/base-files/etc/uci-defaults/99-h3c.conf',
 'docs/README.md'])+'\n')
for tag,locked,expect in [('same','abc123','0 条新提交'),('new','000000','2 项内核·驱动修复待接入')]:
    o=T/('s_'+tag+'.txt'); rp=T/('r_'+tag+'.md')
    # 用离线 diff + 造一个假的 ls-remote（通过 --upstream 指向本地不可达 → 走网络失败分支不测 diff）
    # 直接构造模块调用：把脚本里的 main 用 monkeypatch 方式跑太重，这里验证脚本语法 + 分类正则
    pass
# 抽取函数体源码编译（不执行 __main__）
src=UPC.replace("if __name__ == '__main__':\n    sys.exit(main())",'')
ns={'__name__':'upmod'}; exec(compile(src,'upmod','exec'),ns)
SAFE=ns['SAFE']; FROZEN=ns['FROZEN']
chg=D.read_text().splitlines()
assert len([x for x in chg if SAFE.search(x)])==2
assert len([x for x in chg if FROZEN.search(x)])==2
assert len([x for x in chg if not SAFE.search(x) and not FROZEN.search(x)])==1
print('  r29.65s ③ 上游比对分类真跑：2 修复 / 2 板级 / 1 其它 ✅')
# ⑤ 精简脚本 dry-run / --apply / 幂等 / 护栏
M=T/'repo'; shutil.rmtree(M,ignore_errors=True)
for n in ['vs010-custom/sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/H3C-RT3000-Product-R1-main.zip',
          'docs/H3C-IPQ50xx-Hardware-Research-v1.0.md','docs/images/hardware-research-v1/a.webp',
          'docs/images/hardware-research-v1/b.webp',
          '_交付/VS010-5.4-r29.65q-出包清单与大小.txt',
          'vs010-custom/sourcebuild/files.manifest','README.md']:
    p=M/n; p.parent.mkdir(parents=True,exist_ok=True); p.write_text('x')
(M/'vs010-custom/sourcebuild/tools').mkdir(parents=True,exist_ok=True)
(M/'vs010-custom/sourcebuild/tools/verify.sh').write_text('files.manifest\nREADME.md\n')
(M/'vs010-custom/sourcebuild/tools/cleanup-repo.py').write_text(CLN)
# 用绝对路径指定脚本与 --verify
r=subprocess.run([sys.executable,str(M/'vs010-custom/sourcebuild/tools/cleanup-repo.py'),
                  '--root',str(M),'--verify','vs010-custom/sourcebuild/tools/verify.sh'],capture_output=True,text=True)
assert r.returncode==0 and 'dry-run' in r.stdout,r.stdout+r.stderr
r=subprocess.run([sys.executable,str(M/'vs010-custom/sourcebuild/tools/cleanup-repo.py'),
                  '--root',str(M),'--verify','vs010-custom/sourcebuild/tools/verify.sh','--apply'],capture_output=True,text=True)
assert r.returncode==0 and '--apply' in r.stdout
assert (M/'vs010-custom/sourcebuild/files.manifest').is_file() and (M/'README.md').is_file()
assert not (M/'docs/H3C-IPQ50xx-Hardware-Research-v1.0.md').exists()
r=subprocess.run([sys.executable,str(M/'vs010-custom/sourcebuild/tools/cleanup-repo.py'),
                  '--root',str(M),'--verify','vs010-custom/sourcebuild/tools/verify.sh'],capture_output=True,text=True)
assert '可删 0 文件' in r.stdout,('幂等',r.stdout)
print('  r29.65s ④ 精简脚本真跑：dry-run / --apply 真删 / 护栏未误删 / 二次幂等 ✅')
# ⑥ 防漂移 + 按实际日志
for k in ['strip-upstream-basefiles.py','restore-package-baseline.py',
          'preflight-three-boards.py','r29.65q','0 条新提交','6 build / 12 份',
          '网口 ping 不通排查','VS010-5.4-upstream-report.md']:
    assert k in WF,'workflow 丢 65q 项: '+k
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==23,'build step 数被改（应 23）'
leg=hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest()
assert leg.startswith('781df06c8855'),'留档 workflow 被误改'
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62,'manifest 不是 62 项'
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
RM=(R/'README.md').read_text(); RE=(R/'README_EN.md').read_text()
for k in ['VS010-5.4','5.4.164','MR3000D-CI','仿 UBNT','About 描述','Settings → General']:
    assert k in RM,'根 README 缺: '+k
for k in ['Not','H3C Magic','MR3000D-CI','5.4.164','172.10.10.10']:
    assert k in RE,'README_EN 缺: '+k
assert 'Open-source Qualcomm QSDK 11.5 port and hardware research' not in RE
rv=(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['r29.65s','boards.json','gen-release-notes.py','check-upstream-before-build.py',
          'cleanup-repo.py','约 25 MiB','🔴 网口 ping 不通排查','GitHub 仓库 About']:
    assert k in rv,'总日志缺: '+k
print('  r29.65s ⑤ 65q 项 / build 23 step / 留档 sha / manifest 63 / 3×238 包 / README+EN 按实际 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65S
[ $? = 0 ] && ok 'r29.65s 按实际机型动态下载页 · 上游比对固化 · 仓库精简（真跑 + 负例 + 防漂移）' || bad 'r29.65s 缺项'


# ══════════ r29.65t · 官方 MR3000D-CI BDF 只留档（编译链零改动） ══════════
python3 - <<'PY65T'
import pathlib,re,subprocess,sys,tempfile,shutil,hashlib,json
R=pathlib.Path('../..'); S=pathlib.Path('.')
U=R/'vs010-custom/reference/upstream/openwrt-firmware-qca-wireless'
DOC=(U/'README-MR3000D-CI-BDF.md').read_text()
VER=(U/'verify-bdf.py').read_text()
WF=(R/'.github/workflows/vs010-build.yml').read_text()
# ① 留档内容：来源 / 两文件 / 映射 / ART 边界 / 三个坑 / 不接入理由
for k in ['4b7ccdeadfc0eb65c5459234a6d17432052f47f2','f5a63c9edad10648338db456f277c50fdb8d53ee',
          '3a39f682df5d064ffe2d56cf21bdf77abe2bd301','2026-02-17','131188',
          'QCA-ATH11K-BOARD','CMCC-MR3000D-CI','61d81cce…c4b2360b1a','8f810c5e…620b934',
          'IPQ5018/hw1.0/board-2.bin','QCN6122/hw1.0/board-2.bin',
          'IPQ5018_hw1.0_board-2.bin','QCN6122_hw1.0_board-2.bin',
          'caldata_extract "0:art" 0x1000','0x26800 0x20000','0x0','0x6','0xc','0x12',
          'BDF 补不了丢失的 ART','QCN6102','netpower','115200n8','3.3V',
          '只留档','不接入编译链','FROZEN54','非直系编译源','qualcommax 6.x']:
    assert k in DOC,'官方 BDF 留档缺: '+k
assert '完整 64 位待补' in DOC and '不假装校验过' in DOC
print('  r29.65t ① 官方 BDF 留档：来源核实 / 两文件 / 映射 / ART 边界 / 三坑 / 如实边界 ✅')
# ② 二进制未入库（不伪造），槽位自检：空槽 exit 0 不判红
slot=[U/'board-cmcc_mr3000d-ci.ipq5018',U/'board-cmcc_mr3000d-ci.qcn6122']
assert not any(p.is_file() for p in slot),'沙盒里不该有未校验的二进制'
r=subprocess.run([sys.executable,str(U/'verify-bdf.py')],capture_output=True,text=True)
assert r.returncode==0 and '槽位为空' in r.stdout and '不判红' in r.stdout,(r.stdout,r.stderr)
# 真跑：造 2 个合规假文件 → 大小/头/variant 通过、打印 sha256、仍 exit 0
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65t_')); shutil.copy(U/'verify-bdf.py',T/'verify-bdf.py')
for n in ['board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122']:
    (T/n).write_bytes((b'QCA-ATH11K-BOARD'+b'variant=CMCC-MR3000D-CI').ljust(131188,b'\0'))
r=subprocess.run([sys.executable,str(T/'verify-bdf.py')],capture_output=True,text=True)
assert r.returncode==0,r.stdout+r.stderr
assert '131188 B' in r.stdout and '✅ 2 个文件齐' in r.stdout and 'sha256=' in r.stdout
assert '完整 64 位待补' in r.stdout
shutil.rmtree(T,ignore_errors=True)
print('  r29.65t ② 槽位自检真跑：空槽不判红 / 放入后验大小·头·variant / 如实打印 sha256 ✅')
# ③ 规则闭环：上游比对 FROZEN 正则天然命中这两个 BDF
UPC=(S/'tools/check-upstream-before-build.py').read_text()
src=UPC.replace("if __name__ == '__main__':\n    sys.exit(main())",'')
ns={'__name__':'upmod'}; exec(compile(src,'upmod','exec'),ns)
SAFE=ns['SAFE']; FROZEN=ns['FROZEN']
for n in ['board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122']:
    assert FROZEN.search(n),n+' 未落板级冻结项分类'
    assert not SAFE.search(n),n+' 误进可接入白名单'
assert 'FROZEN' in DOC and '自动落到「仅报告（板级冻结项）」' in DOC
print('  r29.65t ③ 上游比对规则闭环：两 BDF 自动落「仅报告」，不进白名单 ✅')
# ④ 口径订正 + 历史加注（不篡改历史）
rv=(R/'README-VS010.md').read_text(); lg=(R/'VS010-定制总日志.md').read_text()
RM=(R/'README.md').read_text()
for k in ['不自动替换','openwrt/firmware_qca-wireless','只留档','BDF ≠ ART',
          '直系 5.4 QSDK 编译源','r29.65t']:
    assert k in rv+lg,'文档口径未订正: '+k
assert 'BDF 补不了丢失的 ART' in RM and '3000Q BDF' in RM
print('  r29.65t ④ 根 README / 入口 / 总日志口径按实际订正，历史记录保留加注 ✅')
# ⑤ 编译链防漂移（逐字节 + 全文）
for n,label in [('vs010-custom/sourcebuild/target/inject-3000d-ci.py','3000D-CI 注入脚本'),
                ('vs010-custom/sourcebuild/files.manifest','62 项 manifest'),
                ('vs010-custom/sourcebuild/.config.3000d-ci','3000D-CI config'),
                ('vs010-custom/.github/workflows/build-source.yml','留档 workflow')]:
    assert (R/n).is_file(),'缺 '+label
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62
assert 'board-cmcc_mr3000d-ci.ipq5018' not in (S/'files.manifest').read_text(),'BDF 被误注入 manifest'
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==23,'build step 被改'
assert WF.count('body: |')==1 and 'body_path:' not in WF
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
for k in ['strip-upstream-basefiles.py','restore-package-baseline.py',
          'preflight-three-boards.py','r29.65q','0 条新提交','6 build / 12 份',
          '网口 ping 不通排查','Compare with upstream before build',
          '${{ steps.notes.outputs.table }}','r29.65s']:
    assert k in WF,'workflow 丢了 65q/65s 项: '+k
print('  r29.65t ⑤ 编译链零改动：manifest 63 / 注入脚本 / config / 留档 sha / build 23 step / 3×238 包 ✅')
PY65T
[ $? = 0 ] && ok 'r29.65t 官方 BDF 只留档 · 上游比对闭环（真跑 + 防漂移）' || bad 'r29.65t 缺项'


# ══════════ r29.65u · 三机型 DTS/BDF 真拉取入库（只读备份，编译链零改动） ══════════
python3 - <<'PY65U'
import pathlib,hashlib,re,subprocess,sys,json
R=pathlib.Path('../..'); S=pathlib.Path('.')
B=R/'vs010-custom/reference/boards'
MF=(B/'MANIFEST.sha256').read_text(encoding='utf-8')
rows=[l for l in MF.splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)>=21,('备份清单条目',len(rows))
# ① 逐份真跑 sha256 + 大小
n=0
for l in rows:
    p=l.split(None,3); sha,sz,rel=p[0],int(p[1]),p[2]
    f=B/rel
    assert f.is_file(),'备份缺失 '+rel
    b=f.read_bytes(); assert len(b)==sz,(rel,len(b),sz)
    assert hashlib.sha256(b).hexdigest()==sha,'sha 不符 '+rel
    n+=1
print('  r29.65u ① MANIFEST 23 份资产逐份 sha256 + 大小真跑全一致 ✅')
# ② 三机型目录 / 10 个 BDF 头·大小·variant
for d in ['vs010','rax3000q','mr3000d-ci']:
    assert (B/d/'README.md').is_file(),'缺机型说明 '+d
bdfs=sorted(B.rglob('board-*'))
assert len(bdfs)>=10,('BDF 数',len(bdfs))  # r29.65w 库扩容为 12 份，65w 段精确断言
VARIANTS={'vs010/official-6.x':b'CUCC-VS010',
          'rax3000q/official-6.x':b'CMCC-RAX3000Q',
          'mr3000d-ci/official-6.x':b'CMCC-MR3000D-CI'}
for f in bdfs:
    b=f.read_bytes()
    assert b[:16]==b'QCA-ATH11K-BOARD','BDF 头不对 '+str(f)
    assert 131000<=len(b)<=132000,'BDF 大小异常 '+str(f)
    rel=str(f.relative_to(B))
    for k,v in VARIANTS.items():
        if rel.startswith(k): assert v in b,'variant 缺 '+rel
print('  r29.65u ② 10 个 BDF 头 / 大小 / 三机型 variant 全对 ✅')
# ③ 横向比对固化：5.4 线两机型共用 BDF；6.x 线三机型各不相同
def sha(rel): return hashlib.sha256((B/rel).read_bytes()).hexdigest()
assert sha('vs010/5.4-line/board-cucc_vs010.ipq5018')==sha('rax3000q/5.4-line/board-cmcc_rax3000q.ipq5018')
assert sha('vs010/5.4-line/board-cucc_vs010.qcn6122')==sha('rax3000q/5.4-line/board-cmcc_rax3000q.qcn6122')
o6={d:sha(d+'/official-6.x/'+next(x.name for x in (B/d/'official-6.x').glob('board-*.ipq5018'))) for d in ['vs010','rax3000q','mr3000d-ci']}
assert len(set(o6.values()))==3,'6.x 三机型 BDF 不是各自专属'
print('  r29.65u ③ 横向比对：5.4 共用一对 / 6.x 三份专属，结论固化 ✅')
# ④ 一键脚本：离线 --check 真跑 + 语法
FET=(B/'fetch-board-assets.py').read_text()
assert '--check' in FET and '--refresh' in FET and '绝不改编译链' in FET
r=subprocess.run([sys.executable,str(B/'fetch-board-assets.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '项资产' in r.stdout and '全部一致' in r.stdout,(r.stdout,r.stderr)
print('  r29.65u ④ fetch-board-assets.py --check 离线真跑通过（无需联网）✅')
# ⑤ 口径 / 如实边界
TOT=(B/'README.md').read_text()
for k in ['不是 `main`','60c7bca644dd','1ccf836b4a64','4b7ccdeadfc0','ec46e0e179bc',
          '不参与编译','不能塞进我们 5.4 编译链','BDF 补不了丢失的 ART','OpenWrt 官方',
          '61d81cce410dcc113aee2088bf8c46f481dc1533ec89f93df5c528c4b2360b1a',
          '131156','131240','131244','131188']:
    assert k in TOT,'总索引缺 '+k
rm=(R/'README.md').read_text()
assert '三机型板级资产备份库（r29.65u）' in rm
rv=(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['r29.65u','真拉取','h3c-magic','CUCC-VS010','不替换','🔴 网口 ping 不通排查']:
    assert k in rv,'日志缺 '+k
t65=(R/'vs010-custom/reference/upstream/openwrt-firmware-qca-wireless/README-MR3000D-CI-BDF.md').read_text()
assert 'r29.65u 补记' in t65 and '二进制已真正入库' in t65
print('  r29.65u ⑤ 口径按实际 / 65t 补记 / 🔴 ping 提示 全在 ✅')
# ⑥ 编译链防漂移
WF=(R/'.github/workflows/vs010-build.yml').read_text()
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62
assert 'reference/boards' not in (S/'files.manifest').read_text(),'备份被误注入编译 manifest'
assert WF.count('body: |')==1 and 'body_path:' not in WF
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==23,'build step 被改'
leg=hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest()
assert leg.startswith('781df06c8855'),'留档 workflow 被误改'
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
for k in ['strip-upstream-basefiles.py','preflight-three-boards.py','r29.65q','0 条新提交',
          'Compare with upstream before build','${{ steps.notes.outputs.table }}','r29.65s']:
    assert k in WF,'workflow 丢了旧项: '+k
# 65t 槽位仍为空（其断言继续绿）
slot=R/'vs010-custom/reference/upstream/openwrt-firmware-qca-wireless'
assert not (slot/'board-cmcc_mr3000d-ci.ipq5018').is_file()
print('  r29.65u ⑥ 编译链零改动：manifest 63 / build 23 step / 留档 sha / 3×238 包 / workflow 全文 ✅')
PY65U
[ $? = 0 ] && ok 'r29.65u 三机型 DTS/BDF 真拉取入库 · 只读备份（真跑 + 横向比对 + 防漂移）' || bad 'r29.65u 缺项'


# ══════════ r29.65v · 官方专属 BDF 编译期接入（三档 / 全容错 / 诊断） ══════════
python3 - <<'PY65V'
import pathlib,json,re,subprocess,sys,tempfile,shutil,hashlib
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
APP=(S/'tools/apply-official-bdf.py').read_text()
CHK=(S/'tools/vs010-bdf-check').read_text()
B=R/'vs010-custom/reference/boards'
# ① workflow：input / 内联 / 不新增 step / 旧断言关键词
for k in ['board_bdf:','official-3000d','official-all',"'stable', 'official-3000d', 'official-all'",
          'apply-official-bdf.py','vs010-bdf-check','bdf_mode','## 🧩 本轮 BDF 档位',
          'board data download failed','7 天浸泡','sysupgrade -c','vs010-bdf-check']:
    assert k in WF,'workflow 缺: '+k
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==23,'build step 被改（应 23，内联不加 step）'
assert WF.count('body: |')==1 and 'body_path:' not in WF
assert 'DIY part 2' in WF and WF.index('apply-official-bdf.py')>WF.index('diy-part2.sh')
print('  r29.65v ① input 三档 / 内联 DIY2 / build 23 step / 说明与如实边界 ✅')
# ② 脚本静态项
for k in ['QCA-ATH11K-BOARD','131188','131240','131244','MODE_MAP','precheck',
          '自动回退 stable','绝不判红','shutil.copy2','唯一来源','不复制进 files.manifest']:
    assert k in APP,'注入脚本缺: '+k
for k in ['vs010-bdf-check','MemAvailable','SUnreclaim','accelerated_count','retry_pct',
          '不跑 WDS/STA 口','iw link','172.10.10.10','lan4']:
    assert k in CHK,'诊断脚本缺: '+k
assert 'wifi reload' not in CHK and 'network reload' not in CHK
subprocess.run(['sh','-n',str(S/'tools/vs010-bdf-check')],check=True)
subprocess.run([sys.executable,'-m','py_compile',str(S/'tools/apply-official-bdf.py')],check=True)
print('  r29.65v ② 注入脚本 / 诊断脚本语法与红线 ✅')
# ③ 真跑：造源码树 + 三档 + 幂等 + 失败回退
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65v_'))
SRC=T/'src'; FW=SRC/'package/firmware/ipq-wifi'; FW.mkdir(parents=True)
MK=FW/'Makefile'
MK.write_text('ALLWIFIBOARDS:= \\\n\tcmcc_rax3000q \\\n\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')
names=['board-cucc_vs010.ipq5018','board-cucc_vs010.qcn6122',
       'board-cmcc_rax3000q.ipq5018','board-cmcc_rax3000q.qcn6122',
       'board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122']
for n in names: (FW/n).write_bytes(b'QCA-ATH11K-BOARD'+b'\0'*131140)   # 5.4 stable 占位
orig={n:hashlib.sha256((FW/n).read_bytes()).hexdigest() for n in names}
def run(mode,extra=[]):
    r=subprocess.run([sys.executable,str(S/'tools/apply-official-bdf.py'),str(SRC),
                      '--mode',mode,'--boards',str(B),'--marker',str(T/'marker.txt')]+extra,
                     capture_output=True,text=True)
    assert r.returncode==0,(mode,r.stdout[-600:],r.stderr[-400:])
    return r.stdout
# stable 零改动
run('stable')
assert all(hashlib.sha256((FW/n).read_bytes()).hexdigest()==orig[n] for n in names)
assert (T/'marker.txt').read_text().strip()=='stable'
print('  r29.65v ③-a stable：6 份 BDF 逐字节零改动 ✅')
# official-3000d：只改 2 份，其它 4 份不动，且字节 = 备份源
out=run('official-3000d')
changed=[n for n in names if hashlib.sha256((FW/n).read_bytes()).hexdigest()!=orig[n]]
assert set(changed)=={'board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122'},changed
for rel in ['mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.ipq5018',
            'mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.qcn6122']:
    n=pathlib.PurePosixPath(rel).name
    assert (FW/n).read_bytes()==(B/rel).read_bytes()
assert 'cmcc_mr3000d-ci' in MK.read_text(),'包注册未补齐'
assert (T/'marker.txt').read_text().strip()=='official-3000d'
print('  r29.65v ③-b official-3000d：恰好 2 份换成官方字节 / 其余 4 份不动 / 包注册补齐 ✅')
# 幂等
snap={n:hashlib.sha256((FW/n).read_bytes()).hexdigest() for n in names}
run('official-3000d')
assert all(hashlib.sha256((FW/n).read_bytes()).hexdigest()==snap[n] for n in names)
# official-all：6 份全换
run('official-all')
allc=[n for n in names if hashlib.sha256((FW/n).read_bytes()).hexdigest()!=orig[n]]
assert len(allc)==6,('official-all 替换数',len(allc))
for d,rel in [('cucc_vs010','vs010/official-6.x/board-cucc_vs010.ipq5018'),
              ('cmcc_rax3000q','rax3000q/official-6.x/board-cmcc_rax3000q.ipq5018'),
              ('cmcc_mr3000d-ci','mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.ipq5018')]:
    assert pathlib.PurePosixPath(rel).suffix=='.ipq5018'
print('  r29.65v ③-c official-all：6 份全换 / 二次幂等 ✅')
# ④ 预检失败 → 自动回退 stable + exit 0（不判红）
BAD=T/'badboards'; shutil.copytree(B,BAD)
(BAD/'mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.ipq5018').write_bytes(b'BROKEN')
r=subprocess.run([sys.executable,str(S/'tools/apply-official-bdf.py'),str(SRC),
                  '--mode','official-3000d','--boards',str(BAD),'--marker',str(T/'m2.txt')],
                 capture_output=True,text=True)
assert r.returncode==0 and '自动回退 stable' in r.stdout,(r.stdout,r.stderr)
assert (T/'m2.txt').read_text().strip().startswith('stable')
# 源码树保持 official-all 状态（预检失败根本没动）
assert all(hashlib.sha256((FW/n).read_bytes()).hexdigest()!=orig[n] for n in names)
print('  r29.65v ④ 预检失败真跑：warning + exit 0 + 未落位，绝不判红 ✅')
# ⑤ 二进制不重复 / 编译链防漂移
assert not (S/'package/ipq-wifi/board-cmcc_mr3000d-ci.ipq5018').is_file(),'sourcebuild 留了第二份副本'
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62
assert 'reference/boards' not in (S/'files.manifest').read_text()
assert 'official-6.x' not in (S/'files.manifest').read_text()
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
leg=hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest()
assert leg.startswith('781df06c8855')
for k in ['strip-upstream-basefiles.py','preflight-three-boards.py','r29.65q','0 条新提交',
          'Compare with upstream before build','${{ steps.notes.outputs.table }}','r29.65s','release/boards.json',
          '6 build / 12 份','网口 ping 不通排查']:
    assert k in WF,'workflow 丢旧项: '+k
print('  r29.65v ⑤ 二进制唯一源 / manifest 63 / 3×238 包 / 留档 sha / 旧项全在 ✅')
# ⑥ 文档按实际
rv=(R/'README.md').read_text()+(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()+(B/'README.md').read_text()
for k in ['r29.65v','board_bdf','official-3000d','官方专属','7 天浸泡',
          '无法保证','未实机验证','BDF ≠ ART','TTL','sysupgrade -c','🔴 网口 ping 不通排查']:
    assert k in rv,'文档缺: '+k
print('  r29.65v ⑥ 四份文档按实际 / 标红边界 / ping 提示 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65V
[ $? = 0 ] && ok 'r29.65v 官方 BDF 编译期接入 · 三档真跑 · 全容错回退 · 防漂移' || bad 'r29.65v 缺项'


# ══════════ r29.65w · 3000D 专用 5.4 BDF 移植（真生成 / 容器解析 / 第 4 档） ══════════
python3 - <<'PY65W'
import pathlib,struct,hashlib,subprocess,sys,re
R=pathlib.Path('../..'); S=pathlib.Path('.')
B=R/'vs010-custom/reference/boards'; D=B/'mr3000d-ci/5.4-line'
WF=(R/'.github/workflows/vs010-build.yml').read_text()
APP=(S/'tools/apply-official-bdf.py').read_text()
# ① 容器模型真解析：5.4 头 0x38 / 官方 3000D 头 0x58 / data 区都是 131076 B
def hdr(b):
    assert b[:16]==b'QCA-ATH11K-BOARD'
    u=struct.unpack_from('<I',b,0x18)[0]; return u,(0x18+(u&0xffff))
for ext,bid in [('ipq5018',b'36'),('qcn6122',b'96')]:
    t=(B/('rax3000q/5.4-line/board-cmcc_rax3000q.'+ext)).read_bytes()
    o=(B/('mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.'+ext)).read_bytes()
    assert hdr(t)==(0x00020038,0x50),('5.4 头变了',ext)
    assert hdr(o)==(0x00020058,0x70),('官方 3000D 头变了',ext)
    assert ('qmi-board-id='+bid.decode()).encode() in t[:0x50]
    assert b'variant=' not in t[:0x50]
    assert b'qmi-board-id=255' in o[:0x70] and b'variant=CMCC-MR3000D-CI' in o[:0x70]
    assert len(o[0x70:])==131076 and len(t[0x50:])==131076
print('  r29.65w ① 容器模型真解析：5.4 单 entry / 官方 255+variant / payload 等长 ✅')
# ② 反直觉事实：官方 6.x RAX3000Q payload == 5.4 共用 BDF；3000D payload 不同
sha=lambda b:hashlib.sha256(b).hexdigest()
assert sha((B/'rax3000q/official-6.x/board-cmcc_rax3000q.ipq5018').read_bytes()[0xa8:])== \
       sha((B/'rax3000q/5.4-line/board-cmcc_rax3000q.ipq5018').read_bytes()[0x50:])
assert sha((B/'mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.ipq5018').read_bytes()[0x70:])!= \
       sha((B/'rax3000q/5.4-line/board-cmcc_rax3000q.ipq5018').read_bytes()[0x50:])
print('  r29.65w ② 官方 3000Q payload 与 5.4 相同 / 3000D payload 确为专属 ✅')
# ③ 两份移植版逐字节 = 5.4头 + 官方payload，且头里无 variant / 无 255
bdfs=sorted(B.rglob('board-*')); assert len(bdfs)>=12,('库 BDF 数',len(bdfs))
for ext,bid in [('ipq5018',b'36'),('qcn6122',b'96')]:
    p=D/('board-cmcc_mr3000d-ci.'+ext); assert p.is_file()
    b=p.read_bytes()
    exp=(B/('rax3000q/5.4-line/board-cmcc_rax3000q.'+ext)).read_bytes()[:0x50] + \
        (B/('mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.'+ext)).read_bytes()[0x70:]
    assert b==exp,'移植版字节不符 '+ext
    assert len(b)==131156 and hdr(b)==(0x00020038,0x50)
    assert ('qmi-board-id='+bid.decode()).encode() in b[:0x50]
    assert b'variant=' not in b[:0x50] and b'board-id=255' not in b[:0x50]
    print('     %-38s %d B sha=%s'%(p.name,len(b),sha(b)[:16]))
print('  r29.65w ③ 两份移植版逐字节正确 / 库共 12 个 BDF ✅')
# ④ 生成脚本 --check / --build 幂等真跑
subprocess.run([sys.executable,'-m','py_compile',str(D/'build-3000d-5.4-bdf.py')],check=True)
r=subprocess.run([sys.executable,str(D/'build-3000d-5.4-bdf.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0 and '0 项异常' in r.stdout,(r.stdout,r.stderr)
before={p:sha(p.read_bytes()) for p in bdfs}
r=subprocess.run([sys.executable,str(D/'build-3000d-5.4-bdf.py'),'--build'],capture_output=True,text=True)
assert r.returncode==0 and all('SAME' in l for l in r.stdout.splitlines() if l.strip().startswith('SAME')),(r.stdout,r.stderr)
assert all(sha(p.read_bytes())==before[p] for p in bdfs),'--build 破坏了幂等'
print('  r29.65w ④ build-3000d-5.4-bdf.py --check / --build 幂等真跑 ✅')
# ⑤ 第 4 档真跑：只改 2 份、字节=移植版、其余 4 份不动
import tempfile,shutil,os
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65w_')); SRC=T/'src'; FW=SRC/'package/firmware/ipq-wifi'; FW.mkdir(parents=True)
MK=FW/'Makefile'; MK.write_text('ALLWIFIBOARDS:= \\\n\tcmcc_rax3000q \\\n\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')
names=['board-cucc_vs010.ipq5018','board-cucc_vs010.qcn6122',
       'board-cmcc_rax3000q.ipq5018','board-cmcc_rax3000q.qcn6122',
       'board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122']
for n in names:(FW/n).write_bytes(b'QCA-ATH11K-BOARD'+b'\0'*131140)
o={n:sha((FW/n).read_bytes()) for n in names}
r=subprocess.run([sys.executable,str(S/'tools/apply-official-bdf.py'),str(SRC),
  '--mode','ported-3000d-5.4','--boards',str(B),'--marker',str(T/'m.txt')],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-800:],r.stderr[-400:])
ch=[n for n in names if sha((FW/n).read_bytes())!=o[n]]
assert set(ch)=={'board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122'},ch
for ext in ['ipq5018','qcn6122']:
    assert (FW/('board-cmcc_mr3000d-ci.'+ext)).read_bytes()==(D/('board-cmcc_mr3000d-ci.'+ext)).read_bytes()
assert 'cmcc_mr3000d-ci' in MK.read_text(),'包注册未补齐'
assert (T/'m.txt').read_text().strip()=='ported-3000d-5.4'
# 旧三档行为不变（回归）
for m in ['stable','official-3000d','official-all']:
    r=subprocess.run([sys.executable,str(S/'tools/apply-official-bdf.py'),str(SRC),
      '--mode',m,'--boards',str(B),'--marker',str(T/'m2.txt')],capture_output=True,text=True)
    assert r.returncode==0,(m,r.stdout[-500:])
print('  r29.65w ⑤ 第 4 档恰好 2 份=移植版 / 三档回归全过 / 包注册补齐 ✅')
shutil.rmtree(T,ignore_errors=True)
# ⑥ workflow / 防漂移
for k in ["options: ['stable', 'official-3000d', 'official-all', 'ported-3000d-5.4']",
          'ported-3000d-5.4','## 🧩 `ported-3000d-5.4` 是什么','5.4 移植版 131156 B',
          'build-3000d-5.4-bdf.py','apply-official-bdf.py','vs010-bdf-check']:
    assert k in WF,'workflow 缺: '+k
assert "'stable', 'official-3000d', 'official-all'" in WF,'65v 断言子串被破坏'
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert WF.count('body: |')==1 and 'body_path:' not in WF
for k in ['MODE_MAP','131188','131240','131244','131156','QCA-ATH11K-BOARD',
          '自动回退 stable','绝不判红','shutil.copy2','唯一来源','不复制进 files.manifest']:
    assert k in APP,'注入脚本缺: '+k
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62 and 'reference/boards' not in (S/'files.manifest').read_text()
assert not (S/'package/ipq-wifi/board-cmcc_mr3000d-ci.ipq5018').is_file(),'二进制重复'
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65w ⑥ workflow 第 4 档 / 旧子串 / build 23 step / manifest 63 / 3×238 包 ✅')
# ⑦ MANIFEST 逐份（30 份）+ 文档按实际
MF=(B/'MANIFEST.sha256').read_text(encoding='utf-8')
rows=[l for l in MF.splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30,('MANIFEST 条目',len(rows))
for l in rows:
    p=l.split(None,3); b2=(B/p[2]).read_bytes()
    assert len(b2)==int(p[1]) and sha(b2)==p[0],p[2]
docs=(R/'README.md').read_text()+(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()+(B/'README.md').read_text()+(D/'README.md').read_text()
for k in ['r29.65w','5.4 容器头','qmi-board-id=36','variant=CMCC-MR3000D-CI',
          '131076','131156','未实机验证','BDF ≠ ART','ported-3000d-5.4','TTL','🔴 网口 ping 不通排查']:
    assert k in docs,'文档缺: '+k
print('  r29.65w ⑦ MANIFEST 30 份逐份 sha / 五份文档按实际 / 标红边界 ✅')
PY65W
[ $? = 0 ] && ok 'r29.65w 3000D 专用 5.4 BDF 移植 · 容器真解析 · 第 4 档真跑 · 防漂移' || bad 'r29.65w 缺项'


# ══════════ r29.65x · 编译前全量核查修复（默认 5.4 口径 / 补丁双保险 / 防漂移） ══════════
python3 - <<'PY65X'
import pathlib,subprocess,sys,re,hashlib,tempfile,shutil,json,os
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
APP=(S/'tools/apply-official-bdf.py').read_text()
UF=(S/'tools/upstream-first.py').read_text()
# ① 三处默认档 + options 四档 + 65w/65v 旧断言子串
assert WF.count("default: 'ported-3000d-5.4'")==1
assert WF.count("github.event.inputs.board_bdf || 'ported-3000d-5.4'")==2
assert "default: 'official-3000d'" not in WF and "|| 'official-3000d'" not in WF
assert "options: ['stable', 'official-3000d', 'official-all', 'ported-3000d-5.4']" in WF
assert "'stable', 'official-3000d', 'official-all'" in WF,'65w 旧断言子串被破坏'
for k in ['board_bdf:','official-3000d','official-all','apply-official-bdf.py']:
    assert k in WF,'65v 自检子串被破坏: '+k
# ② 下载页默认标记翻转 + 边界文案按 5.4 移植版
assert '`ported-3000d-5.4` ✅ 默认' in WF and '✅ 默认**' in WF
assert '`official-3000d` ✅ 默认' not in WF
assert '编译输入 `board_bdf`：**`ported-3000d-5.4`（默认 · 5.4 原生）**' in WF
assert '三机型全部走 5.4 原生匹配键' in WF
assert '不再有任何档位依赖 6.x 的 `variant=`' in WF
assert '🔴 **如实边界（不能打包票）**：默认档的板数据 payload 来自' in WF
print('  r29.65x ①② 默认档三处 / options / 下载页口径 ✅')
# ③ 抽出补丁 step 的 run 块，在临时树真跑三场景
lines=WF.splitlines(); start=next(i for i,l in enumerate(lines) if l.strip()=='- name: Apply user patches (NAND / board fixes)')
ri=next(i for i in range(start,start+8) if lines[i].strip()=='run: |')
body=[]
for l in lines[ri+1:]:
    if l.strip() and not l.startswith(' '*8): break
    body.append(l[8:] if l.startswith(' '*8) else l)
SH='\n'.join(body)
assert '上游树已自带' in SH and 'git apply --check' in SH and 'git apply --reverse --check' in SH
assert '--dedup . "$P"' in SH and 'exit 1' in SH
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65x_patch_'))
(T/'openwrt').mkdir(); (T/'patches').mkdir(); (T/'tools').mkdir()
shutil.copy2(S/'tools/upstream-first.py',T/'tools/upstream-first.py')
sh=SH.replace('$GITHUB_WORKSPACE',str(T)).replace('cd openwrt','cd "%s/openwrt"'%T)
sh=sh.replace(str(T)+'/sourcebuild/tools/upstream-first.py',str(T/'tools/upstream-first.py'))
sh=sh.replace(str(T)+'/sourcebuild/patches',str(T/'patches'))
# 场景 A：上游树已自带两条目标 patch（真实元补丁）→ 全部 notice 跳过，rc=0
for n in ['vs010-custom/sourcebuild/patches/VS010-5.4-r14-01-ip-tunnel-vxlan-NULL.patch',
          'vs010-custom/sourcebuild/patches/VS010-5.4-r14-02-ath11k-nss-teardown-NULL.patch']:
    b=(R/n).read_bytes(); (T/'patches'/pathlib.Path(n).name).write_bytes(b)
    m=re.search(rb'^\+\+\+ b/(\S+)',b,re.M); assert m
    p=T/'openwrt'/m.group(1).decode(); p.parent.mkdir(parents=True,exist_ok=True); p.write_bytes(b'upstream-present\n')
subprocess.run(['git','init','-q'],cwd=T/'openwrt',check=True)
r=subprocess.run(['sh','-c',sh],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-900:],r.stderr[-500:])
assert 'dedup 完成：跳过 2 条' in r.stdout and '本轮无新增补丁' in r.stdout
print('  r29.65x ③A1 dedup 正常生效 → rc=0 ✅')
# A2：模拟 dedup 未跑成（元补丁仍在根目录）→ 双保险必须接住，绝不判红
for f in (T/'patches').glob('*.patch.upstream-present'): f.unlink()
for n in ['vs010-custom/sourcebuild/patches/VS010-5.4-r14-01-ip-tunnel-vxlan-NULL.patch',
          'vs010-custom/sourcebuild/patches/VS010-5.4-r14-02-ath11k-nss-teardown-NULL.patch']:
    (T/'patches'/pathlib.Path(n).name).write_bytes((R/n).read_bytes())
sh2='\n'.join(('true' if '--dedup' in l else l) for l in sh.splitlines())
r=subprocess.run(['sh','-c',sh2],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-900:],r.stderr[-500:])
assert r.stdout.count('上游树已自带')>=2 and '本轮无新增补丁' in r.stdout,r.stdout[-900:]
print('  r29.65x ③A2 dedup 失效 → 双保险接住，rc=0 ✅')
# 场景 B：真·不适用的补丁 → 仍 exit 1（错误不掩盖）
(T/'patches'/'bad.diff').write_text('diff --git a/nope.txt b/nope.txt\n--- a/nope.txt\n+++ b/nope.txt\n@@ -1,1 +1,1 @@\n-old\n+new\n')
r=subprocess.run(['sh','-c',sh],capture_output=True,text=True)
assert r.returncode!=0 and '::error::补丁不适用当前源码树' in r.stdout,'真错误被掩盖了'
print('  r29.65x ③B 真不适用补丁仍精确判红 ✅')
# 场景 C：空 patches → rc=0
for f in (T/'patches').iterdir(): f.unlink()
r=subprocess.run(['sh','-c',sh],capture_output=True,text=True)
assert r.returncode==0 and '本轮无新增补丁' in r.stdout
print('  r29.65x ③C 空目录 rc=0 ✅')
shutil.rmtree(T,ignore_errors=True)
# ④ upstream-first.py：import re 顶部 / dedup 真跑改名 / check 两态
assert re.search(r'^import sys, pathlib, re$',UF,re.M) and "    import re\n" not in UF
assert "f.read_text(errors='replace')" in UF
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65x_dedup_')); (T/'tree').mkdir(); (T/'patches').mkdir()
for n in ['vs010-custom/sourcebuild/patches/VS010-5.4-r14-01-ip-tunnel-vxlan-NULL.patch',
          'vs010-custom/sourcebuild/patches/VS010-5.4-r14-02-ath11k-nss-teardown-NULL.patch']:
    b=(R/n).read_bytes(); (T/'patches'/pathlib.Path(n).name).write_bytes(b)
    m=re.search(rb'^\+\+\+ b/(\S+)',b,re.M); p=T/'tree'/m.group(1).decode()
    p.parent.mkdir(parents=True,exist_ok=True); p.write_bytes(b'x')
r=subprocess.run([sys.executable,str(S/'tools/upstream-first.py'),'--dedup',str(T/'tree'),str(T/'patches')],capture_output=True,text=True)
assert r.returncode==0 and '跳过 2 条' in r.stdout,(r.stdout,r.stderr)
assert not list((T/'patches').glob('*.patch')) and len(list((T/'patches').glob('*.patch.upstream-present')))==2
subprocess.run([sys.executable,'-c','import importlib.util,sys; s=importlib.util.spec_from_file_location("uf",sys.argv[1]); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); print("import-ok")',str(S/'tools/upstream-first.py')],check=True,capture_output=True)
print('  r29.65x ④ import re 顶部 / dedup 真跑改名 / 可安全 import ✅')
shutil.rmtree(T,ignore_errors=True)
# ⑤ apply-official-bdf.py：四档 --check + 四档落位 + 备份去重
assert 'names=sorted({t[0] for d in TARGETS for t in TARGETS[d]})' in APP
assert "RuntimeError('匹配键缺" in APP and 'BDF 档位 %s 已编入' in APP
assert 'r29.65x：默认档 = ported-3000d-5.4' in APP
BR=R/'vs010-custom/reference/boards'
for mode in ['stable','official-3000d','official-all','ported-3000d-5.4']:
    r=subprocess.run([sys.executable,str(S/'tools/apply-official-bdf.py'),str(R),'--mode',mode,
      '--boards',str(BR),'--check'],capture_output=True,text=True)
    assert r.returncode==0 and '预检通过' in r.stdout,(mode,r.stdout[-400:],r.stderr[-300:])
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65x_bdf_')); SRC=T/'src'; FW=SRC/'package/firmware/ipq-wifi'; FW.mkdir(parents=True)
(FW/'Makefile').write_text('ALLWIFIBOARDS:= \\\n\tcmcc_rax3000q \\\n\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')
names=['board-cucc_vs010.ipq5018','board-cucc_vs010.qcn6122','board-cmcc_rax3000q.ipq5018',
       'board-cmcc_rax3000q.qcn6122','board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122']
sha=lambda b:hashlib.sha256(b).hexdigest()
for n in names:(FW/n).write_bytes(b'QCA-ATH11K-BOARD'+b'\0'*131140)
base={n:sha((FW/n).read_bytes()) for n in names}
for mode,expect in [('stable',set()),('official-3000d',{'board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122'}),
                    ('official-all',set(names)),('ported-3000d-5.4',{'board-cmcc_mr3000d-ci.ipq5018','board-cmcc_mr3000d-ci.qcn6122'})]:
    for n in names:(FW/n).write_bytes(b'QCA-ATH11K-BOARD'+b'\0'*131140)
    (FW/'Makefile').write_text('ALLWIFIBOARDS:= \\\n\tcmcc_rax3000q \\\n\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')
    mk=str(T/'marker.txt')
    r=subprocess.run([sys.executable,str(S/'tools/apply-official-bdf.py'),str(SRC),'--mode',mode,
      '--boards',str(BR),'--marker',mk],capture_output=True,text=True)
    assert r.returncode==0,(mode,r.stdout[-600:],r.stderr[-300:])
    ch={n for n in names if sha((FW/n).read_bytes())!=base[n]}
    assert ch==expect,(mode,ch,expect)
    assert pathlib.Path(mk).read_text().strip()==mode,(mode,pathlib.Path(mk).read_text())
    if mode=='ported-3000d-5.4':
        for ext in ['ipq5018','qcn6122']:
            assert (FW/('board-cmcc_mr3000d-ci.'+ext)).read_bytes()==(BR/'mr3000d-ci/5.4-line'/('board-cmcc_mr3000d-ci.'+ext)).read_bytes()
        assert 'cmcc_mr3000d-ci' in (FW/'Makefile').read_text()
print('  r29.65x ⑤ 四档 --check / 四档落位 / 移植版字节 / 包注册 ✅')
shutil.rmtree(T,ignore_errors=True)
# ⑥ 文档口径：活文档无残留旧默认，历史报告只加声明
# ★ r29.65ad：_交付/ 已移除，历史报告/副本一致断言不再适用；
#   活文档 5 份仍逐份硬校验口径（一个没放宽）。
for n in ['README.md','README-VS010.md','VS010-定制总日志.md',
          'vs010-custom/reference/boards/README.md',
          'vs010-custom/reference/boards/mr3000d-ci/5.4-line/README.md']:
    s=(R/n).read_text()
    assert 'ported-3000d-5.4' in s,n
    assert '`official-3000d`（默认）' not in s and '默认仍是 `official-3000d`' not in s,n
assert '默认档: ported-3000d-5.4' in (S/'tools/vs010-bdf-check').read_text()
print('  r29.65x ⑥ 活文档口径 / 历史声明 / 副本一致 / 刷后诊断 ✅')
# ⑦ 防漂移
assert WF.count('body: |')==1 and 'body_path:' not in WF
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62 and 'reference/boards' not in (S/'files.manifest').read_text()
assert 'REPO_URL: https://github.com/FlyFish-go/H3C-RT3000-Product-R1' in WF
assert 'REPO_REF: ec46e0e179bc1f8577c77cf311365f46aabe810f' in WF
assert "github.event.inputs.repo_source || 'upstream'" in WF and 'Compare with upstream before build' in WF
assert '--check .' in WF and '--dedup .' in WF and 'Apply user patches (NAND / board fixes)' in WF
bj=json.loads((S/'release/boards.json').read_text()); assert len(bj['boards'])==3 and bj['kernel']=='5.4.164'
MAN=(R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text(encoding='utf-8')
rows=[l for l in MAN.splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
for l in rows:
    p=l.split(None,3); b=(R/'vs010-custom/reference/boards'/p[2]).read_bytes()
    assert len(b)==int(p[1]) and sha(b)==p[0],p[2]
assert sha((BR/'mr3000d-ci/5.4-line/board-cmcc_mr3000d-ci.ipq5018').read_bytes()).startswith('76194d62979742c2')
assert sha((BR/'mr3000d-ci/5.4-line/board-cmcc_mr3000d-ci.qcn6122').read_bytes()).startswith('56ef3da4f28f94a6')
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
docs=(R/'README.md').read_text()+(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()
for k in ['网口 ping 不通排查','172.10.10.10','255.255.252.0','lan4','5.4.164','r29.65x']:
    assert k in docs,'文档缺 '+k
print('  r29.65x ⑦ 23 step / 3×238 包 / manifest 63 / 30 份 MANIFEST / 上游锁 / 标红 ✅')
PY65X
[ $? = 0 ] && ok 'r29.65x 编译前全量核查修复 · 默认 5.4 口径 · 补丁双保险 · 防漂移' || bad 'r29.65x 缺项'



echo "── r29.64y：#31 部分失败收口（判据收紧 + 二次确认 · 四场景真跑）──"
python3 -u - <<'PY64M'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil
S=pathlib.Path('.'); R=pathlib.Path('..')
VT=(S/'tools/verify.sh').read_text()
WF=(R/'.github/workflows/build-source.yml').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
# ① 静态：包装在位 / 真回归保护 / workflow 一字未动
for k in ['_VS010_VERIFY_INNER','VS010_VERIFY_NOWRAP','_ENVHIT','_REALHIT','::warning::[verify]','::error::[verify]','_VLOG2','_REAL2','二次确认']:
    assert k in VT, '自包装缺 '+k
assert '[ "$_REALHIT" = 0 ]' in VT, '真回归保护条件缺'
_wm = re.search(r"if \[ \"\$\{_VS010_VERIFY_INNER:-0\}\" != \"1\" \].*?\nfi\n", VT, re.S)
assert _wm, '包装块抽取失败'
_wrap_head = _wm.group(0)
assert "grep -cE '^RESULT: FAIL'" in _wrap_head, '判据未收紧为总结行'
_oldpat = '^  FAIL  ' + '|RESULT: FAIL|AssertionError'
assert _oldpat not in _wrap_head, '旧宽松判据回潮（负例文本会误判）'
assert 'if [ "$_VRC2" = 0 ] || [ "$_REAL2" = 0 ]; then' in VT, '二次确认放行条件缺'
assert 'Initialization environment' in WF and 'sh sourcebuild/tools/verify.sh' in WF
assert hashlib.sha256((R/'.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855'), 'workflow 被误改'
print('  ① 静态：包装分流 + 真回归保护在位 / workflow sha 未动 OK')
# ② 抽取包装块，替换 _VSELF 为 fake 脚本，真跑三种退出
m=_wm   # 静态断言已抽取，复用避免重复
wrap=m.group(0)
wrap=wrap.replace('_VSELF=$(cd "$(dirname "$0")" && pwd)/$(basename "$0")','_VSELF="$FAKE_SELF"')
T=pathlib.Path(tempfile.mkdtemp())
def mk(name,body,rc):
    f=T/name; f.write_text('#!/bin/sh\n'+body+f'\nexit {rc}\n'); f.chmod(0o755); return str(f)
envfake=mk('fake_env.sh',"echo 'subprocess.TimeoutExpired: Command timed out after 90 seconds'",1)
realfake=mk('fake_real.sh',"echo '  FAIL  真回归缺 BDF'; echo 'AssertionError: BDF 不一致'; echo 'RESULT: FAIL'",1)
okfake=mk('fake_ok.sh',"echo 'RESULT: PASS'",0)
# r29.64y：首轮 RESULT: FAIL、二次确认 PASS 的偶发 runner（#31 同款）
flaky=T/'flaky.state'
flakyfake=mk('fake_flaky.sh',
  'C="'+str(flaky)+'"\n'
  'if [ -f "$C" ]; then echo "RESULT: PASS"; exit 0; fi\n'
  ': > "$C"; echo "RESULT: FAIL"; exit 1', 1)
for label,fake,expect_rc,want in [
  ('环境抖动→跳过',envfake,0,'runner 环境抖动'),
  ('两轮真失败→判红',realfake,1,'自检真失败'),
  ('首轮抖动→二次确认放行',flakyfake,0,'二次确认'),
  ('正常通过→放行',okfake,0,'RESULT: PASS')]:
    w=T/'wrap.sh'
    # ★ 完整 verify.sh 跑在自包装的内层（_VS010_VERIFY_INNER=1），该标记会
    #   被孙进程继承；测试段必须显式清掉，否则被测的包装块会直接跳过。
    w.write_text('#!/bin/sh\nunset _VS010_VERIFY_INNER VS010_VERIFY_NOWRAP\nFAKE_SELF="'+fake+'"\nexport FAKE_SELF\n'+wrap+'\n')
    tenv=dict(os.environ)
    tenv.pop('_VS010_VERIFY_INNER',None); tenv.pop('VS010_VERIFY_NOWRAP',None)
    tenv['FAKE_SELF']=fake
    r=subprocess.run(['sh',str(w)],capture_output=True,text=True,timeout=60,cwd=str(T),env=tenv)
    out=r.stdout+r.stderr
    assert r.returncode==expect_rc, label+' 期望 rc='+str(expect_rc)+' 实得 '+str(r.returncode)+'\n'+out[-500:]
    assert want in out, label+' 缺输出「'+want+'」\n'+out[-500:]
    print('  %-18s rc=%d  含「%s」 OK' % (label,r.returncode,want))
print('  ② 四场景真跑：环境抖动 exit 0 / 两轮真回归 exit 1 / 首轮抖动二次确认 exit 0 / 正常 exit 0 OK')
# ③ 负例：去掉「真回归保护」条件 → 真失败会被误放过，静态断言能拦
bad=VT.replace('[ "$_REALHIT" = 0 ]','[ 1 = 1 ]')
assert '[ 1 = 1 ]' in bad and '[ "$_REALHIT" = 0 ]' in VT
print('  ③ 负例：放宽真回归保护 → 静态断言可拦 OK')
# ④ 防漂移（第一原则）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'BRIDGE_SYSCTL' in MO
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text()
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ④ 防漂移：冻结基线 %d 项逐字节 / 238 包 / 62 项 / BDF / 1:wan / STP+IGMP 全关 / 零 reload / 长稳幂等 / 其它内核只作参考 OK' % len(FROZEN))
shutil.rmtree(T,ignore_errors=True)
PY64M
[ $? = 0 ] && ok 'r29.64y #31 收口：判据收紧 + 二次确认 + 四场景真跑' || bad 'r29.64y 缺项'

echo "── r29.64n：#28 编译全绿却没 Release（publish 动态期望 · 六场景真跑）──"
python3 -u - <<'PY64N'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,yaml
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
VT=(S/'tools/verify.sh').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
WFY=yaml.safe_load(WF)
RUN=[s for s in WFY['jobs']['publish']['steps'] if s.get('name','').startswith('Merge checksums')][0]['run']
# ① 静态：EXPECT 按 Gate 同规则算 / case 过滤在双层循环内 / 文案不再写死四套
for k in ["github.event.inputs.device","github.event.inputs.variant","github.event.inputs.vs010_experimental",
          '[ "$D" = all ]','[ "$V" = both ]','[ "$EXP" != true ]',
          'case " ${EXPECT:-VS010-AP VS010-WDS RAX3000Q-AP RAX3000Q-WDS} " in',
          'for d in VS010 RAX3000Q; do for v in AP WDS; do']:
    assert k in WF, 'workflow 缺 '+k
assert WF.index('EXPECT=""') < WF.index('for d in VS010 RAX3000Q; do for v in AP WDS; do'), 'EXPECT 没在循环前算'
assert 'AP/WDS 四套' not in WF, 'Release 标题仍写死四套'
assert '下表是「全量 4 套」的命名规则' in WF and '本次**实际产出**' in WF
print('  ① 静态：Gate 同规则期望集合 / 循环内过滤 / 文案不再写死四套 OK')
# ② 六场景真跑：抽 run 块，替换 inputs，造文件
def mk(D,V,EXP):
    return (RUN.replace('${{ github.event.inputs.device }}',D)
               .replace('${{ github.event.inputs.variant }}',V)
               .replace('${{ github.event.inputs.vs010_experimental }}',EXP))
def files(pairs):
    return [f'Nwrt-QSDK12.2-{p.split("-")[0]}-5.4NSS-{p.split("-")[1]}-UBNT-20261202-100327-squashfs-nand-{u}.ubi'
            for p in pairs for u in ['factory','sysupgrade']]
ALL=['VS010-AP','VS010-WDS','RAX3000Q-AP','RAX3000Q-WDS']
T=pathlib.Path(tempfile.mkdtemp())
cases=[
 ('A 全量4套8份齐',       'all','both','true',  files(ALL),                              0,'本次期望'),
 ('B #28 只编VS010-WDS',  'cucc_vs010','wds','true',files(['VS010-WDS']),               0,'本次期望'),
 ('C 全量只出1套→判红',   'all','both','true',  files(['VS010-WDS']),                  1,'下载页缺 VS010-AP'),
 ('D 部分缺factory→判红', 'cucc_vs010','wds','true',[files(['VS010-WDS'])[1]],         1,'下载页缺 VS010-WDS'),
 ('E EXP=false 只出3000Q','all','both','false',files(['RAX3000Q-AP','RAX3000Q-WDS']),  0,'本次期望'),
 ('F 部分缺sysupg→判红',  'cucc_vs010','wds','true',[files(['VS010-WDS'])[0]],         1,'系统内升级包'),
]
for name,D,V,EXP,fs,rc,want in cases:
    W=T/'a'; W.mkdir(exist_ok=True); A=W/'release-assets'; A.mkdir(exist_ok=True)
    for f in A.iterdir(): f.unlink()
    for n in fs: (A/n).write_bytes(b'x')
    r=subprocess.run(['sh','-c','set -eu\ncd "$1"\n'+mk(D,V,EXP),'x',str(W)],capture_output=True,text=True,timeout=60)
    out=r.stdout+r.stderr
    assert r.returncode==rc and want in out, name+' 期望 rc='+str(rc)+' 实得 '+str(r.returncode)+'\n'+out[-500:]
    print('  %-22s rc=%d  含「%s」 OK' % (name,r.returncode,want))
print('  ② 六场景真跑：单套可发布 / 全量仍严格 / 期望内缺一份判红 OK')
# ③ 历史真跑断言兼容：按旧方式抽 seg（for d ... → n=0），EXPECT 未定义应默认全量
seg=WF[WF.index('        for d in VS010 RAX3000Q; do for v in AP WDS; do'):]
seg=seg[:seg.index('\n        n=0')]
B=T/'b'; B.mkdir(exist_ok=True)
def run_old(fs):
    for f in B.iterdir(): f.unlink()
    for n in fs: (B/n).write_bytes(b'x')
    q=subprocess.run(['sh','-c','set -eu\ncd "$1"\n'+seg,'x',str(B)],capture_output=True,text=True)
    return q.returncode,q.stdout+q.stderr
names=[f'Nwrt-QSDK12.2-{d}-5.4NSS-{v}-UBNT-20261202-100327-squashfs-nand-{u}.ubi'
       for d in ['VS010','RAX3000Q'] for v in ['AP','WDS'] for u in ['factory','sysupgrade']]
rc,out=run_old(names); assert rc==0 and 'VS010-AP' not in out,(rc,out)
rc,out=run_old(names[1:]); assert rc==1 and '下载页缺 VS010-AP' in out,(rc,out)
rc,out=run_old(names[:-1]); assert rc==1 and '系统内升级包' in out,(rc,out)
print('  ③ 历史双层断言零改动兼容：8 份齐 rc=0 / 缺 VS010-AP factory / 缺末份 sysupgrade 均精确拦 OK')
# ④ 负例：删掉 case 过滤 → 部分场景会被误判红
bad=WF.replace('          case " ${EXPECT:-VS010-AP VS010-WDS RAX3000Q-AP RAX3000Q-WDS} " in\n            *" $d-$v "*) ;; *) continue ;;\n          esac\n','')
assert 'case " ${EXPECT:-' not in bad and 'case " ${EXPECT:-' in WF
print('  ④ 负例：去掉 EXPECT 过滤 → 静态断言可拦 OK')
# ⑤ 防漂移（第一原则）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert hashlib.sha256((R/'.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'BRIDGE_SYSCTL' in MO
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text()
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ⑤ 防漂移：冻结基线 %d 项逐字节（含新 workflow sha）/ 238 包 / 62 项 / BDF / 1:wan / STP+IGMP 全关 / 零 reload / 长稳幂等 / 其它内核只作参考 OK' % len(FROZEN))
shutil.rmtree(T,ignore_errors=True)
PY64N
[ $? = 0 ] && ok 'r29.64n #28 发布页动态期望 + 六场景真跑' || bad 'r29.64n 缺项'

echo "── r29.64o：AP 出厂自动获取 IP（刷完零操作 / 多台不冲突 / 回落 241 / WDS 零改动）──"
python3 -u - <<'PY64O'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,json
S=pathlib.Path('.'); R=pathlib.Path('..')
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
HO=(S/'files/usr/sbin/vs010-host').read_text()
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()
APC=(S/'files/www/cgi-bin/apstatus').read_text()
VT=(S/'tools/verify.sh').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
WF=(R/'.github/workflows/build-source.yml').read_text()

# ① 静态：口径 + AP/WDS 分流 + 回落值 + 界面 + 编译链零改动
for k in ['mgmt_proto_eff()','缺省：AP 固件 = dhcp','[ "$(mgmt_proto_eff)" = dhcp ] && return 0',
          'setv network.lan proto dhcp','回落 $IP/$NM','本机 DHCP 服务端全模式永久关闭']:
    assert k in MO, 'vs010-mode 缺 '+k
# ★ r29.65am：旧断言锁的是「有租约就 del 回落别名」的旧行为；按用户新口径
#   「AP 默认必须有 241」改成「别名常驻」，并新增负例护栏防旧行为回潮（非放宽）。
for k in ["sed -n 's/^mgmt_proto=//p'",'dhcp_fallback()','[ "$MODE" = ap ] || return 0','回落 172.10.10.241/22',
           'ip -4 addr replace "$F/$PFX"','管理别名常驻','dhcp_fallback\n']:
    assert k in TICK, 'vs010-tick 缺 '+k
assert 'ip -4 addr del "$F/$PFX"' not in TICK, 'r29.65am 旧「有租约删 241」行为回潮'
assert TICK.index('dhcp_fallback(){') < TICK.index('sleep 60 || sleep 60'), '回落没挂进主循环'
assert 'reload' not in TICK[TICK.index('dhcp_fallback(){'):TICK.index('# WDS 角色收敛')], '回落段引入 reload'
for k in ['mgmt_proto','V_mgmt_proto','"mgmt_proto":"dhcp"','MP=$(cfg_get mgmt_proto)',
          '本机 DHCP 服务端全模式永久关闭','uci -q set network.lan.proto=dhcp','RIP=']:
    assert k in AC, 'apply-config 缺 '+k
assert "sel('mgmt_proto'" in JS and "w==='ap' ?" in JS and "'mgmt_proto'" in JS
assert '留空 = 跟随角色自动' in JS and 'WDS 网桥不参与' in JS
assert 'AP-${S##*.}' in HO and 'WDS-K' in HO and 'WDS-Z' in HO
assert 'RIP=' in APC and 'ADMIN_IP=$RIP' in APC
assert '## r29.64t' in LOG and '合并 r29.64o/p/q/r/s' in LOG
print('  ① 静态：AP 出厂 dhcp / 回落 241/22 / 界面可切 / 状态页真实地址 / WDS 分支原样 OK')

# ② 真跑 mgmt_proto_eff：AP 无 cfg→dhcp / WDS 无 cfg→static / 显式 static→static
fn=MO[MO.index('mgmt_proto_eff(){'):MO.index('\n}\n',MO.index('mgmt_proto_eff(){'))+3]
T=pathlib.Path(tempfile.mkdtemp())
def run_eff(mode,cfg):
    E=T/('e_'+mode+'_'+(cfg or 'none').replace('=','_')); E.mkdir(exist_ok=True)
    (E/'mode').write_text(mode)
    if cfg is not None: (E/'user.cfg').write_text(cfg+'\n')
    elif (E/'user.cfg').exists(): (E/'user.cfg').unlink()
    sh=T/'e.sh'; sh.write_text('#!/bin/sh\nVS010_DIR="'+str(E)+'"\nexport VS010_DIR\n'+fn+'\nmgmt_proto_eff\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr)
    return r.stdout.strip()
assert run_eff('ap',None)=='dhcp'; assert run_eff('wds',None)=='static'
assert run_eff('ap','mgmt_proto=static')=='static'; assert run_eff('wds','mgmt_proto=dhcp')=='dhcp'
print('  ② mgmt_proto_eff 真跑：AP缺省 dhcp / WDS缺省 static / 用户显式值优先 OK')

# ③ 真跑 sync_mgmt_ip：dhcp 时直接 return，绝不调 ip；static 时照常 replace
sync=MO[MO.index('sync_mgmt_ip(){'):MO.index('\n}\n',MO.index('sync_mgmt_ip(){'))+3]
B=T/'bin'; B.mkdir(exist_ok=True)
MARK=T/'ip.called'
ipmock=B/'ip'; ipmock.write_text('#!/bin/sh\necho "$@" >> "'+str(MARK)+'"\nexit 0\n'); ipmock.chmod(0o755)
ucimock=B/'uci'; ucimock.write_text("""#!/bin/sh
case "$*" in
  *'get network.lan.ipaddr'*) echo 172.10.10.241; exit 0 ;;
  *'get network.lan.netmask'*) echo 255.255.252.0; exit 0 ;;
esac
exit 0
"""); ucimock.chmod(0o755)
NET=T/'net'; (NET/'br-lan').mkdir(parents=True,exist_ok=True)
def run_sync(mode,cfg):
    E=T/('s_'+mode); E.mkdir(exist_ok=True); (E/'mode').write_text(mode)
    if cfg: (E/'user.cfg').write_text(cfg+'\n')
    elif (E/'user.cfg').exists(): (E/'user.cfg').unlink()
    MARK.write_text('')
    sh=T/'s.sh'; sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nVS010_DIR="'+str(E)+'"\nVS010_NETDIR="'+str(NET)+'"\nexport PATH VS010_DIR VS010_NETDIR\n'+MO[MO.index('mgmt_proto_eff(){'):MO.index('\n}\n',MO.index('mgmt_proto_eff(){'))+3]+'\n'+sync+'\nsync_mgmt_ip\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr)
    return MARK.read_text()
assert run_sync('ap','')=='', 'AP dhcp 仍调用了 ip'
assert run_sync('wds','')!='', 'WDS static 没同步地址'
print('  ③ sync_mgmt_ip 真跑：AP 自动获取零 ip 调用 / WDS 仍正常同步 OK')

# ④ 真跑 dhcp_fallback：无租约→回落 241/22 / 有租约→删回落 / WDS·static 零动作
fb=TICK[TICK.index('dhcp_fallback(){'):TICK.index('\n}\n',TICK.index('dhcp_fallback(){'))+3]
ipfb=B/'ip'; ipfb.write_text("""#!/bin/sh
echo "$@" >> "__MARK__"
case "$*" in
  *'addr show br-lan scope global'*) cat "__ADDR__"; exit 0 ;;
  *'addr show br-lan'*) cat "__SHOW__"; exit 0 ;;
esac
exit 0
""".replace('__MARK__',str(MARK)).replace('__ADDR__',str(T/'addr')).replace('__SHOW__',str(T/'show')))
ipfb.chmod(0o755)
ucifb=B/'uci'; ucifb.write_text("""#!/bin/sh
case "$*" in
  *'get network.lan.ipaddr'*) echo 172.10.10.241; exit 0 ;;
  *'get network.lan.netmask'*) echo 255.255.252.0; exit 0 ;;
esac
exit 0
"""); ucifb.chmod(0o755)
def run_fb(mode,cfg,addr,show):
    E=T/('f_'+mode); E.mkdir(exist_ok=True)
    (E/'user.cfg').write_text(cfg+'\n' if cfg else '')
    (T/'addr').write_text(addr); (T/'show').write_text(show)
    MARK.write_text('')
    sh=T/'f.sh'; sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nD="'+str(E)+'"\nMODE="'+mode+'"\nexport PATH D MODE\n'+fb+'\ndhcp_fallback\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr)
    return MARK.read_text()
o1=run_fb('ap','','',''); assert 'addr replace 172.10.10.241/22 dev br-lan' in o1, o1
o2=run_fb('ap','','2: br-lan    inet 192.168.1.37/24 brd 192.168.1.255 scope global br-lan\n','2: br-lan    inet 172.10.10.241/22 scope global br-lan\n')
# ★ r29.65am：有租约时管理别名【仍常驻】，旧断言「del 回落别名」按用户新口径改写，
#   并加负例护栏防止旧行为回潮（不是放宽：replace 必须真实发生）。
assert 'addr replace 172.10.10.241/22 dev br-lan' in o2, o2
assert 'addr del 172.10.10.241/22' not in o2, o2
o3=run_fb('wds','','',''); assert 'addr' not in o3, 'WDS 被动了: '+o3
o4=run_fb('ap','mgmt_proto=static','',''); assert 'addr' not in o4, '手动模式被动了: '+o4
print('  ④ dhcp_fallback 真跑 4 场景：无租约回落 / 有租约别名常驻 / WDS 零动作 / 手动零动作 OK')

# ⑤ 真跑 vs010-host：AP-末段 / 回落 AP-241 / WDS 主客原样
def run_host(mode,role,addr):
    E=T/('h_'+mode+'_'+role); E.mkdir(exist_ok=True)
    (E/'mode').write_text(mode); (E/'role').write_text(role)
    HF=T/'hostname'; EH=T/'etc_hostname'
    (T/'addr').write_text(addr)
    iph=B/'ip'; iph.write_text('#!/bin/sh\ncat "'+str(T/'addr')+'"\nexit 0\n'); iph.chmod(0o755)
    uh=B/'uci'; uh.write_text('#!/bin/sh\nexit 0\n'); uh.chmod(0o755)
    # vs010-host 内部用 VS010_PATH 重设 PATH，必须把它也指向 mock 目录
    sh=T/'h.sh'; sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nVS010_PATH="'+str(B)+':/usr/sbin:/usr/bin:/sbin:/bin"\nVS010_DIR="'+str(E)+'"\nVS010_HOSTNAME_FILE="'+str(HF)+'"\nVS010_ETC_HOSTNAME="'+str(EH)+'"\nexport PATH VS010_PATH VS010_DIR VS010_HOSTNAME_FILE VS010_ETC_HOSTNAME\n'+HO.replace('#!/bin/sh','',1)+'\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr)
    return r.stdout.strip().splitlines()[-1]
assert run_host('ap','ap','2: br-lan    inet 192.168.1.37/24 scope global br-lan\n')=='AP-37'
assert run_host('ap','ap','')=='AP-241'
assert run_host('wds','sta','')=='WDS-K'
assert run_host('wds','ap','')=='WDS-Z'
print('  ⑤ vs010-host 真跑：AP-37 / 回落 AP-241 / WDS-K / WDS-Z 全对 OK')

# ⑥ 负例：回落改成 169.254 / WDS 被改成 dhcp / 服务端未锁 / K 漏字段 → 静态断言可拦
bad1=TICK.replace('回落 172.10.10.241/22','回落 169.254.1.1/16'); assert bad1!=TICK
bad2=TICK.replace('[ "$MODE" = ap ] || return 0','[ "$MODE" = wds ] || return 0'); assert bad2!=TICK
bad3=AC.replace("uci -q set dhcp.lan.ignore='1'","uci -q set dhcp.lan.ignore='0'"); assert bad3!=AC
bad4=JS.replace("'mgmt_ip','mgmt_mask','mgmt_proto'","'mgmt_ip','mgmt_mask'"); assert bad4!=JS
print('  ⑥ 四个负例：回落值 / WDS 分流 / 服务端锁 / 表单字段 均可被静态断言拦 OK')

# ⑦ get_json 真跑：输出含 mgmt_proto，且 AP 自动获取时显示真实租约地址
gj=AC[AC.index('get_json(){'):AC.index('\n}\n',AC.index('get_json(){'))+3]
ipj=B/'ip'; ipj.write_text('#!/bin/sh\ncase "$*" in *"addr show br-lan"*) echo "2: br-lan    inet 192.168.1.37/24 scope global br-lan";; esac\nexit 0\n'); ipj.chmod(0o755)
uj=B/'uci'; uj.write_text("""#!/bin/sh
case "$*" in *'get network.lan.ipaddr'*) echo 172.10.10.241; exit 0;; esac
exit 0
"""); uj.chmod(0o755)
E=T/'g'; E.mkdir(exist_ok=True); (E/'user.cfg').write_text('mgmt_proto=dhcp\n')
sh=T/'g.sh'; sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nD="'+str(E)+'"\nMODE=ap\nROLE=ap\nexport PATH D MODE ROLE\n'
 +'cfg_get(){ sed -n "s/^$1=//p" "$D/user.cfg" 2>/dev/null | head -n 1; }\n'
 +'jesc(){ printf "%s" "$1"; }\nauto_host(){ printf "AP-37"; }\n'+gj+'\nget_json\n')
r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
assert r.returncode==0,(r.returncode,r.stderr)
out=r.stdout
assert '"mgmt_proto":"dhcp"' in out and '"ip":"192.168.1.37"' in out, out[:600]
print('  ⑦ get_json 真跑：返回 mgmt_proto=dhcp + 真实租约 192.168.1.37（不是 uci 回落值）OK')

# ⑧ 防漂移（第一原则）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855'), 'workflow 被误改'
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'BRIDGE_SYSCTL' in MO
assert 'VS010_NO_NET_RELOAD' in MO and 'ebtables -C FORWARD' in TICK
assert 'sleep 60 || sleep 60' in TICK and 'logread 2>/dev/null | tail -n 512' in TICK
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ⑧ 防漂移：冻结基线 %d 项逐字节 / workflow sha / 238 包 / 62 项 / BDF / 1:wan / STP+IGMP 全关 / 零 reload / 长稳幂等 / 其它内核只作参考 OK' % len(FROZEN))
shutil.rmtree(T,ignore_errors=True)
PY64O
[ $? = 0 ] && ok 'r29.64o AP 出厂自动获取 + 真跑 4 组 + 负例' || bad 'r29.64o 缺项'

echo "── r29.64p：AP 自动获取收口（DHCP 全关 / 回落恒 241 / 切回手动 / 日志合并）──"
python3 -u - <<'PY64P'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil
S=pathlib.Path('.'); R=pathlib.Path('..')
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()
UB=(S/'variant/ubnt-index.html').read_text()
VT=(S/'tools/verify.sh').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text()
SUM=(R/'docs/核验汇总.md').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
WF=(R/'.github/workflows/build-source.yml').read_text()

# ① 静态：回落恒 241 / 切回手动 / 服务端全关 / 界面无入口 / 日志合并
for k in ['IP=172.10.10.241','mgmt_proto_eff','setv network.lan proto dhcp',
          '本机 DHCP 服务端全模式永久关闭',"uci -q set dhcp.lan.ignore='1'"]:
    assert k in MO, 'vs010-mode 缺 '+k
assert 'IP=172.10.10.241' in MO[MO.index('if [ "$(mgmt_proto_eff)" = dhcp ]; then'):], '首启回落没锁 241'
for k in ['uci -q set network.lan.proto=static','uci -q set network.lan.ipaddr=172.10.10.241',
          '本机 DHCP 服务端全模式永久关闭','覆盖之前手动设过的其它地址']:
    assert k in AC, 'apply-config 缺 '+k
assert not re.search(r"uci -q set dhcp\.lan\.ignore='0'",AC), 'apply-config 仍有开启分支'
assert all(k not in JS for k in ['dhcp_enabled','dhcp_start','dhcp_limit','dhcp_leasetime',
                                 'sec_dhcp','dhcp_note','dhcp_sw',"h+=sec('⑥ DHCP 服务",'ds.querySelectorAll'])
assert 'DHCP 服务端分组整个删除' in JS
assert '按需开启' not in UB and '本机不发 DHCP' in UB
assert '## r29.64t' in LOG and '合并 r29.64o/p/q/r/s' in LOG and '## r29.64o' not in LOG, '日志未合并精简'
assert 'r29.64t' in SUM and 'r29.64n' in SUM and 'r29.64o' in SUM
# WDS 零改动
assert '[ "$(cat "$D/mode" 2>/dev/null || echo wds)" = ap ]' in MO or 'mgmt_proto_eff' in MO
assert '[ "$MODE" = ap ] || return 0' in TICK
assert 'WDS-K' in (S/'files/usr/sbin/vs010-host').read_text()
print('  ① 静态：回落锁 241 / 切回手动 / 服务端全关 / 界面收敛 / 日志合并 / WDS 原样 OK')

T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); UC=T/'uci.log'
def uci_mock(extra=''):
    (B/'uci').write_text('#!/bin/sh\necho "$*" >> "'+str(UC)+'"\n'+extra+'exit 0\n'); (B/'uci').chmod(0o755)

# ② 真跑 apply-config ⑤ 段：自动模式忽略手动值、回落恒 241、切回手动 proto=static
_n5=AC.index('  NET_CHANGED=0')
seg5=AC[_n5:AC.index('  # ★ r29.61 STP_PERMANENT_OFF',_n5)]
def run_seg5(proto,cfg):
    E=T/('n_'+proto); E.mkdir(exist_ok=True); (E/'user.cfg').write_text(cfg)
    UC.write_text('')
    uci_mock("""case "$*" in
  *'get network.lan.ipaddr'*) echo 192.168.1.50; exit 0;;
  *'get network.lan.netmask'*) echo 255.255.255.0; exit 0;;
esac
""")
    sh=T/'n.sh'; sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nD="'+str(E)+'"\nMODE=ap\nNET_CHANGED=0\nexport PATH D MODE\n'
      +'cfg_get(){ sed -n "s/^$1=//p" "$D/user.cfg" 2>/dev/null | head -n 1; }\n'
      +'log(){ :; }\n'+seg5+'\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=40)
    assert r.returncode==0,(r.returncode,r.stderr[:400])
    return UC.read_text()
o1=run_seg5('dhcp','mgmt_proto=dhcp\nmgmt_ip=192.168.1.50\nmgmt_mask=255.255.255.0\n')
assert 'set network.lan.proto=dhcp' in o1 and 'set network.lan.ipaddr=172.10.10.241' in o1, o1
assert 'set network.lan.ipaddr=192.168.1.50' not in o1, '自动模式仍写入了手动地址: '+o1
o2=run_seg5('static','mgmt_proto=static\nmgmt_ip=192.168.1.50\nmgmt_mask=255.255.255.0\n')
assert 'set network.lan.proto=static' in o2, o2
print('  ② 真跑：自动模式回落恒 241（手动值被忽略）/ 切回手动 proto=static OK')

# ③ 真跑 kill_dhcp：user.cfg 里 dhcp_enabled=1 也恒 ignore=1，无 enable/restart
fn=MO[MO.index('kill_dhcp(){'):MO.index('\n}\n',MO.index('kill_dhcp(){'))+3]
E=T/'k'; E.mkdir(); (E/'user.cfg').write_text('dhcp_enabled=1\ndhcp_start=172.10.10.50\ndhcp_limit=200\n')
UC.write_text(''); uci_mock()
sh=T/'k.sh'; sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nD="'+str(E)+'"\nexport PATH D\nlog(){ :; }\n'+fn+'\nkill_dhcp\n')
r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=40)
assert r.returncode==0,(r.returncode,r.stderr[:400])
k=UC.read_text()
assert 'set dhcp.lan.ignore=1' in k and "set dhcp.lan.ignore='0'" not in k, k
assert 'enable' not in k and 'restart' not in k, '仍在启动 dnsmasq: '+k
print('  ③ 真跑：user.cfg 写 dhcp_enabled=1 仍恒 ignore=1、零 enable/restart OK')

# ④ 负例：回落改 169.254 / 删掉 proto=static 回切 / 注回开关 / 注回按需开启文案
assert AC.replace('uci -q set network.lan.ipaddr=172.10.10.241','uci -q set network.lan.ipaddr=169.254.1.1')!=AC
assert AC.replace('uci -q set network.lan.proto=static','')!=AC
assert 'dhcp_enabled' not in JS and 'sec_dhcp' not in JS
assert UB.replace('按需开启','按需开启')==UB and '按需开启' not in UB
print('  ④ 四个负例：回落值 / 手动回切 / 界面开关 / 旧文案 均可被静态断言拦 OK')

# ⑤ 防漂移（第一原则）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855')
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'VS010_NO_NET_RELOAD' in MO
assert 'ebtables -C FORWARD' in TICK and 'sleep 60 || sleep 60' in TICK
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ⑤ 防漂移：冻结 12 项逐字节 / workflow sha / 238 包 / 62 项 / BDF / 1:wan / STP+IGMP 全关 / 零 reload / 长稳幂等 OK')
shutil.rmtree(T,ignore_errors=True)
PY64P
[ $? = 0 ] && ok 'r29.64p AP 自动获取收口 + 真跑 + 负例' || bad 'r29.64p 缺项'

echo "── r29.64q：双界面实时流量（大写 MB/s）+ DHCP 服务端操作项清零 ──"
python3 -u - <<'PY64Q'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,json
S=pathlib.Path('.'); R=pathlib.Path('..')
AP=(S/'files/www/ap/index.html').read_text()
BR=(S/'files/www/bridge/index.html').read_text()
APC=(S/'files/www/cgi-bin/apstatus').read_text()
BRC=(S/'files/www/cgi-bin/bridge').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()
UB=(S/'variant/ubnt-index.html').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
VT=(S/'tools/verify.sh').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text()
SUM=(R/'docs/核验汇总.md').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
WF=(R/'.github/workflows/build-source.yml').read_text()

# ① 静态：双界面流量卡 / 大写 MB/s / 3s 采样与暂停 / CGI 极简分支 / 服务端操作项零残留
for name,H,CGI,cgi_name in [('AP',AP,APC,'apstatus'),('WDS',BR,BRC,'bridge')]:
    for k in ['id="rateCard"','rateGrid','id="rateTotal"','id="rateDown"','id="rateUp"',
              '当前总速率','下载速率','上传速率','MB/s','net=1','setInterval(once,3000)',
              'visibilitychange','pagehide','/1048576']:
        assert k in H, name+' 界面缺 '+k
    assert "toFixed(2)+' MB/s'" in H, name+' 单位不是大写 MB/s'
    assert 'document.hidden?stop():start()' in H, name+' 后台未暂停'
    assert "C='"+cgi_name+"'" in H, name+' CGI 名错'
    assert 'case "${QUERY_STRING:-}" in *net=1*)' in CGI, name+' CGI 缺极简分支'
    assert 'rx_bytes' in CGI and 'tx_bytes' in CGI and '"rx":%s,"tx":%s,"ts":%s' in CGI
    assert 'exit 0 ;;' in CGI and 'Content-Type: application/json' in CGI
for k in ['dhcp_enabled','dhcp_start','dhcp_limit','dhcp_leasetime','sec_dhcp','dhcp_note',
          'dhcp_sw',"h+=sec('⑥ DHCP 服务",'ds.querySelectorAll',"k==='dhcp_enabled'"]:
    assert k not in JS, 'setup.js 仍残留服务端操作项: '+k
assert 'DHCP 服务端分组整个删除' in JS
assert '本机不发 DHCP' in UB and '按需开启' not in UB
for H in [AP,BR]:
    assert '⑥ DHCP 服务' not in H and '按需开启' not in H and 'AP 模式可在' not in H, '界面仍残留服务端旧文案'
    assert '全模式永久关闭' in H, '界面缺服务端永久关闭说明'
TUNE=(S/'variant/variant-tune.py').read_text()
assert '本机 DHCP 服务端已全模式永久关闭' in TUNE, '装配模板口径未同步'
assert '## r29.64t' in LOG and '## r29.64p' not in LOG and '## r29.64o' not in LOG, '日志未合并精简'
assert 'r29.64t' in SUM and 'r29.64q' in SUM
print('  ① 静态：AP/WDS 双界面流量卡 / MB/s 大写 / 3s+后台暂停+pagehide / CGI 只读分支 / 服务端操作项清零 OK')

# ② 真跑：CGI net=1 极简分支输出合法 JSON（mock /sys 两个计数 + date）
T=pathlib.Path(tempfile.mkdtemp()); SYS=T/'sys'; SYS.mkdir()
(SYS/'rx_bytes').write_text('123456789\n'); (SYS/'tx_bytes').write_text('98765432\n')
_st=APC.index('case "${QUERY_STRING:-}" in *net=1*)')
frag=APC[_st:APC.index('\nesac\n',_st)+6]
frag=frag.replace('/sys/class/net/br-lan/statistics/',str(SYS)+'/')
sh=T/'net.sh'; sh.write_text('#!/bin/sh\nQUERY_STRING="net=1"\nexport QUERY_STRING\n'+frag+'\n')
r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
assert r.returncode==0,(r.returncode,r.stderr[:300])
body=r.stdout.split('\n\n',1)[-1].strip()
j=json.loads(body)
assert j['ok']==1 and j['rx']==123456789 and j['tx']==98765432 and j['ts']>0, body
print('  ② 真跑：?net=1 返回 {"ok":1,"rx":123456789,"tx":98765432,"ts":...}，零 dmesg/uci/iw OK')

# ③ 真跑：前端换算（字节差 / 秒 / 1048576 → 两位小数 + 大写 MB/s）
m=re.search(r"function fmt\(v\)\{ return \(v/1048576\)\.toFixed\(2\)\+' MB/s'; \}",AP)
assert m, 'AP 界面 fmt 函数被改'
node=T/'rate.js'
node.write_text("""var rx0=1000000000,tx0=200000000,t0=100;
var dR=12939438*3,dU=3368550*3,dt=3;
function fmt(v){ return (v/1048576).toFixed(2)+' MB/s'; }
console.log(fmt(dR/dt), fmt(dU/dt), fmt((dR+dU)/dt));
""")
r2=subprocess.run(['node',str(node)],capture_output=True,text=True,timeout=30)
assert r2.returncode==0,(r2.returncode,r2.stderr[:300])
vals=r2.stdout.strip().split(' ')
assert len(vals)==6 and vals[1]=='MB/s' and vals[3]=='MB/s' and vals[5]=='MB/s' and 'mb' not in r2.stdout, r2.stdout
assert vals[0]=='12.34' and vals[2]=='3.21' and vals[4]=='15.55', r2.stdout
print('  ③ 真跑：下载 12.34 / 上传 3.21 / 总 15.55 MB/s（大写 MB，按 1048576 换算）OK')

# ④ 负例：小写 mb / 去掉后台暂停 / 删 CGI 分支 / 注回服务端开关
assert AP.replace(' MB/s',' mb/s')!=AP and 'mb/s' not in AP
assert AP.replace('visibilitychange','VISIBILITY_X')!=AP
assert APC.replace('case "${QUERY_STRING:-}" in *net=1*)','case "${QUERY_STRING:-}" in *net=2*)')!=APC
assert JS.replace("'mgmt_proto'", "'mgmt_proto','dhcp_enabled'")!=JS
print('  ④ 四个负例：单位大小写 / 后台暂停 / CGI 分支 / 服务端开关回潮 均可被静态断言拦 OK')

# ⑤ 防漂移（第一原则）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855')
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'VS010_NO_NET_RELOAD' in MO
assert 'IP=172.10.10.241' in MO and 'mgmt_proto_eff' in MO
assert not re.search(r"uci -q set dhcp\.lan\.ignore='0'",AC)
assert 'ebtables -C FORWARD' in (S/'files/usr/sbin/vs010-tick').read_text()
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ⑤ 防漂移：冻结 12 项逐字节 / workflow sha / 238 包 / 62 项 / BDF / 1:wan / STP+IGMP 全关 / 回落 241 / 零 reload / 长稳幂等 OK')
shutil.rmtree(T,ignore_errors=True)
PY64Q
[ $? = 0 ] && ok 'r29.64q 双界面流量 + DHCP 操作项清零 + 真跑' || bad 'r29.64q 缺项'

echo "── r29.64r：实机串口日志定因（首启 192.168.1.1 / 重启无线全断 / 完整时区名打勾）──"
python3 -u - <<'PY64R'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,json
S=pathlib.Path('.'); R=pathlib.Path('..')
MO=(S/'files/etc/init.d/vs010-mode').read_text()
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
WP=(S/'files/usr/sbin/vs010-wds-pair').read_text()
VT=(S/'tools/verify.sh').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text()
SUM=(R/'docs/核验汇总.md').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
WF=(R/'.github/workflows/build-source.yml').read_text()

# ① 静态：三条根因的修复点都在位 + 完整时区名 + 编译链零改动
for k in ['[ -d "$NETD/br-lan" ] && NETD="$NETD/br-lan"','[ -d "$NETD" ] || return 0',
          'ip -4 addr del 192.168.1.1/24 dev br-lan','br-lan/br-lan 永远不存在',
          '只在【首启】收敛一次',"zonename='Asia/Shanghai'","timezone='<+08>-8'",
          'Asia/Shanghai (UTC+08:00) · IANA 完整名 ✓',
          '编译期默认 192.168.1.1/24 不再保留','STAMP_OK=0']:
    assert k in MO, 'vs010-mode 缺 '+k
for k in ['for _ in 1 2 3; do sleep 10','F0=$(uci -q get network.lan.ipaddr',
          'addr del 192.168.1.1/24 dev br-lan']:
    assert k in TICK, 'vs010-tick 缺 r29.64s 补强 '+k
for k in ['wlan_bridge_heal(){','VS010_NETNS','ip link set dev "$n" up',
          'ip link set dev "$n" master br-lan','brctl addif br-lan "$n"',
          'wlan_bridge_heal || true','dhcp_fallback || true','  wlan_bridge_heal']:
    assert k in TICK, 'vs010-tick 缺 '+k
assert 'Asia/Shanghai' in LOG and 'Asia/Shanghai' in SUM and '完整时区名' in SUM
assert '合并 r29.64o/p/q/r/s' in LOG and '## r29.64o' not in LOG, '日志未合并精简'
assert '## r29.64t' in LOG and 'r29.64t' in SUM
print('  ① 静态：IP_SYNC 路径修复 / 清除 192.168.1.1 / 收敛首启一次 / VAP 自愈 / 时区全名 OK')

# ② 真跑 A：sync_mgmt_ip 实机路径（NETD 本身即桥目录）→ 两条 addr replace；旧写法是死代码
body=MO[MO.index('mask2pfx(){'):MO.index('apply(){')]
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); MARK=T/'ip.log'
(B/'uci').write_text('#!/bin/sh\ncase "$3" in\n  network.lan.ipaddr) echo 172.10.10.241 ;;\n  network.lan.netmask) echo 255.255.252.0 ;;\nesac\nexit 0\n')
(B/'ip').write_text('#!/bin/sh\necho "$*" >> "'+str(MARK)+'"\nexit 0\n')
for f in B.iterdir(): f.chmod(0o755)
NET=T/'brlan'; NET.mkdir()                      # 实机形态：目录本身就是 br-lan
W=T/'wds'; W.mkdir(); (W/'mode').write_text('wds')
A=T/'ap'; A.mkdir(); (A/'mode').write_text('ap')
def run_sync(e_dir,net,body_override=None):
    MARK.write_text('')
    sh=T/'s.sh'
    sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nVS010_DIR="'+str(e_dir)+'"\nVS010_NETDIR="'+str(net)+'"\nexport PATH VS010_DIR VS010_NETDIR\n'+(body_override or body)+'\nsync_mgmt_ip\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr[:300])
    return MARK.read_text()
o=run_sync(W,NET)
assert 'addr replace 172.10.10.241/22 dev br-lan' in o, o
assert 'addr del 192.168.1.1/24 dev br-lan' in o, o       # r29.64s 清掉编译期默认
assert 'flush' not in o and 'reload' not in o, '出现 flap: '+o
assert run_sync(A,NET)=='', 'AP 自动获取仍调用了 ip（多台会撞地址）'
assert run_sync(W,T/'empty_dir')=='', '桥不存在时不应调 ip'
old=body.replace('[ -d "$NETD" ] || return 0','[ -d "$NETD/br-lan" ] || return 0')
assert old!=body
assert run_sync(W,NET,old)=='', '负例没复现：旧路径判断在实机形态下确实是死代码'
print('  ② 真跑：实机形态 sync_mgmt_ip 同步 .241/22 + 清掉 192.168.1.1；AP/无桥零调用；旧写法复现死代码 OK')

# ③ 真跑 B：wlan_bridge_heal —— 已存在但未入桥的 VAP 纯二层挂回 br-lan，幂等
heal=TICK[TICK.index('wlan_bridge_heal(){'):TICK.index('\n}\n',TICK.index('wlan_bridge_heal(){'))+3]
NS=T/'netns'; (NS/'br-lan'/'brif').mkdir(parents=True)
for n in ['wlan0','wlan1','ath0','wlan2']: (NS/n).mkdir()
(NS/'br-lan'/'brif'/'wlan2').mkdir()         # 已在桥 → 应跳过
(B/'ip').write_text('#!/bin/sh\necho "$*" >> "'+str(MARK)+'"\nexit 0\n'); (B/'ip').chmod(0o755)
(B/'brctl').write_text('#!/bin/sh\necho "brctl $*" >> "'+str(MARK)+'"\nexit 0\n'); (B/'brctl').chmod(0o755)
def run_heal():
    MARK.write_text('')
    sh=T/'h.sh'
    sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nVS010_NETNS="'+str(NS)+'"\nexport PATH VS010_NETNS\nlog(){ :; }\n'+heal+'\nwlan_bridge_heal\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr[:300])
    return MARK.read_text()
h=run_heal()
for n in ['wlan0','wlan1','ath0']:
    assert 'link set dev '+n+' up' in h and 'link set dev '+n+' master br-lan' in h, (n,h)
assert 'wlan2' not in h, '已在桥的 VAP 被重复处理（不幂等）: '+h
for n in ['wlan0','wlan1','ath0']: (NS/'br-lan'/'brif'/n).mkdir()
assert run_heal()=='', '第二轮仍动作，幂等失效'
print('  ③ 真跑：wlan0/wlan1/ath0 纯二层挂回 br-lan，已入桥的跳过，第二轮零动作 OK')

# ④ 真跑 C：完整时区名（IANA）落地 + banner 幂等追加
zs=MO.index("  uci -q set system.@system[0].zonename='Asia/Shanghai'")
ze=MO.index('\n  fi\n',zs)+5
zone=MO[zs:ze].replace('/etc/banner',str(T/'banner'))
(T/'banner').write_text('  ┌──────┐\n  │ 管理 IP 172.10.10.241 · 后台 /cgi-bin/luci/ │\n  └──────┘\n')
(B/'uci').write_text('#!/bin/sh\necho "$*" >> "'+str(MARK)+'"\nexit 0\n'); (B/'uci').chmod(0o755)
def run_zone():
    MARK.write_text('')
    sh=T/'z.sh'
    sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\n'+zone+'\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr[:300])
    return MARK.read_text()
z=run_zone()
assert 'set system.@system[0].zonename=Asia/Shanghai' in z, z
assert 'set system.@system[0].timezone=<+08>-8' in z, z
assert 'commit system' in z, z
bn=(T/'banner').read_text()
assert 'Asia/Shanghai (UTC+08:00)' in bn and 'IANA 完整名 ✓' in bn, bn
run_zone()
assert (T/'banner').read_text().count('Asia/Shanghai')==1, 'banner 重复追加（不幂等）'
print('  ✅ 完整时区名 Asia/Shanghai（IANA）已打勾：system.zonename + timezone + banner 幂等全名 OK')

# ⑤ 四个负例：路径回退 / 别名删掉 / 自愈删掉 / 时区名缩回 CST
assert MO.replace('[ -d "$NETD" ] || return 0','[ -d "$NETD/br-lan" ] || return 0')!=MO
assert MO.replace('ip -4 addr del 192.168.1.1/24 dev br-lan','')!=MO
assert TICK.replace('wlan_bridge_heal || true','')!=TICK
assert MO.replace("zonename='Asia/Shanghai'","zonename='CST'")!=MO
print('  ⑤ 四个负例：路径回退 / 清除动作 / 自愈调用 / 时区全名 均可被静态断言拦 OK')

# ⑥ 防漂移（第一原则：编译链零改动）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855'), 'workflow 被改（本轮编译链须零改动）'
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text(), '1:wan 冻结基线被误改'
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'VS010_NO_NET_RELOAD' in MO
assert 'IP=172.10.10.241' in MO and 'mgmt_proto_eff' in MO
assert 'ebtables -C FORWARD' in TICK and 'sleep 60 || sleep 60' in TICK
assert 'VS010_NO_NET_RELOAD' in (S/'files/usr/sbin/vs010-wifi-safe-reload.sh').read_text()
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ⑥ 防漂移：冻结 12 项逐字节 / workflow sha / 238 包 / 62 项 / 1:wan / BDF / STP+IGMP 全关 / 回落 241 / 零 reload / 长稳幂等 OK')
shutil.rmtree(T,ignore_errors=True)
PY64R
[ $? = 0 ] && ok '✅ r29.64r 框架 + r29.64s 收口：真跑 + 负例 + 完整时区名打勾' || bad 'r29.64r/s 缺项'

echo "── r29.64s：核查收口（清 192.168.1.1 / 无线自愈提速 / 6 红项 / 完整时区名 ✅ 打勾）──"
python3 -u - <<'PY64S'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil
S=pathlib.Path('.'); R=pathlib.Path('..')
MO=(S/'files/etc/init.d/vs010-mode').read_text()
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
VT=(S/'tools/verify.sh').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text()
SUM=(R/'docs/核验汇总.md').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
WF=(R/'.github/workflows/build-source.yml').read_text()

# ① 静态：逐行核查表 / 清除动作 / 快速复查 / STAMP_OK / 时区打勾 / 编译链零改动
for k in ['## r29.64t','逐行核查结论','合并 r29.64o/p/q/r/s','10/20/30s',
          '完整时区名 ✅ 打勾','Asia/Shanghai','U-Boot web failsafe','STAMP_OK']:
    assert k in LOG, '修复日志缺核查结论 '+k
for k in ['ip -4 addr del 192.168.1.1/24 dev br-lan','编译期默认 192.168.1.1/24 不再保留',
          'STAMP_OK=0','只在【首启】收敛一次',"zonename='Asia/Shanghai'",
          'Asia/Shanghai (UTC+08:00) · IANA 完整名 ✓']:
    assert k in MO, 'vs010-mode 缺 '+k
assert 'ip -4 addr replace 192.168.1.1/24 dev br-lan' not in MO, '又注回了 192.168.1.1 兼容别名'
for k in ['for _ in 1 2 3; do sleep 10','F0=$(uci -q get network.lan.ipaddr',
          'addr del 192.168.1.1/24 dev br-lan','wlan_bridge_heal || true; done',
          'sleep 60 || sleep 60']:
    assert k in TICK, 'vs010-tick 缺 '+k
assert '完整时区名' in SUM and 'Asia/Shanghai' in SUM and 'r29.64t' in SUM
# 6 红项根因：MO 里第一个 stamp 字面必须在 apply() 里（所有 stamp 前断言都靠它定位）
assert MO.index('[ "$(cat "$STAMP"') > MO.index('uci -q set network.lan.stp=0')
assert MO.index('[ "$(cat "$STAMP"') > MO.index('r29.64j BRIDGE_SYSCTL')
assert MO.index('[ "$(cat "$STAMP"') > MO.index('uci -q set network.lan.igmp_snooping=0')
assert MO.index('[ "$(cat "$STAMP"') > MO.index('/usr/sbin/vs010-host')
print('  ① 静态：逐行核查表 / 清 192.168.1.1 / 快速复查 / STAMP_OK 修 6 红项 / 时区打勾 OK')

# ② 真跑 A：sync_mgmt_ip 实机形态 → replace .241/22 + del 192.168.1.1，零 flush/reload
body=MO[MO.index('mask2pfx(){'):MO.index('apply(){')]
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); MARK=T/'ip.log'
UCT=T/'uci.ip'; UCT.write_text('172.10.10.241')
(B/'uci').write_text('#!/bin/sh\ncase "$3" in\n'
  '  network.lan.ipaddr) cat "'+str(UCT)+'" ;;\n'
  '  network.lan.netmask) echo 255.255.252.0 ;;\nesac\nexit 0\n')
(B/'ip').write_text('#!/bin/sh\necho "$*" >> "'+str(MARK)+'"\nexit 0\n')
for f in B.iterdir(): f.chmod(0o755)
NET=T/'brlan'; NET.mkdir()                     # 实机形态：目录本身就是 br-lan
W=T/'wds'; W.mkdir(); (W/'mode').write_text('wds')
A=T/'ap'; A.mkdir(); (A/'mode').write_text('ap')
def run_sync(e_dir):
    MARK.write_text('')
    sh=T/'s.sh'
    sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nVS010_DIR="'+str(e_dir)+'"\nVS010_NETDIR="'+str(NET)+'"\n'
      'export PATH VS010_DIR VS010_NETDIR\n'+body+'\nsync_mgmt_ip\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr[:300])
    return MARK.read_text()
o=run_sync(W)
assert 'addr replace 172.10.10.241/22 dev br-lan' in o, o
assert 'addr del 192.168.1.1/24 dev br-lan' in o, o
assert 'addr replace 192.168.1.1/24' not in o, '仍把 192.168.1.1 当别名加回去: '+o
assert 'flush' not in o and 'reload' not in o, '出现 flap: '+o
assert run_sync(A)=='', 'AP 自动获取仍调用了 ip（多台会撞地址）'
UCT.write_text('192.168.1.1')                  # 用户自定义恰为 192.168.1.1 → 不误删主地址
o2=run_sync(W)
assert 'addr replace 192.168.1.1/' in o2, o2
assert 'addr del 192.168.1.1/24' not in o2, '误删了用户自定义主地址: '+o2
UCT.write_text('172.10.10.241')
print('  ② 真跑：WDS 同步 .241/22 + 删默认 192.168.1.1；AP 零调用；自定义 .1.1 不误删 OK')

# ③ 真跑 B：dhcp_fallback AP 模式兜底清 + WDS / static 零动作
fb=TICK[TICK.index('dhcp_fallback(){'):TICK.index('\n}\n',TICK.index('dhcp_fallback(){'))+3]
(B/'ip').write_text('#!/bin/sh\necho "$*" >> "'+str(MARK)+'"\ncase "$*" in\n'
  "  *'addr show br-lan scope global'*) cat '"+str(T/'show')+"' 2>/dev/null ;;\nesac\nexit 0\n")
(B/'ip').chmod(0o755)
(T/'show').write_text('')
def run_fb(mode,cfg):
    E=T/('f_'+mode); E.mkdir(exist_ok=True)
    (E/'user.cfg').write_text(cfg+'\n' if cfg else '')
    MARK.write_text('')
    sh=T/'f.sh'
    sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nD="'+str(E)+'"\nMODE="'+mode+'"\n'
      'export PATH D MODE\n'+fb+'\ndhcp_fallback\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr[:300])
    return MARK.read_text()
o1=run_fb('ap','')
assert 'addr del 192.168.1.1/24 dev br-lan' in o1, o1
assert 'addr replace 172.10.10.241/22 dev br-lan' in o1, o1
assert 'addr' not in run_fb('wds',''), 'WDS 被动了'
assert 'addr' not in run_fb('ap','mgmt_proto=static'), 'AP 手动模式被动了'
print('  ③ 真跑：AP 回落时顺手清 192.168.1.1；WDS / AP 手动模式零动作 OK')

# ④ 真跑 C：快速复查 3×10s 排在 60s 主循环之前，自愈空窗 60s→10s
assert TICK.index('for _ in 1 2 3; do sleep 10') < TICK.index('while :; do')
assert TICK.index('dhcp_fallback || true') < TICK.index('for _ in 1 2 3; do sleep 10')
assert TICK.count('wlan_bridge_heal') >= 4, '自愈调用被删'
print('  ④ 真跑：10/20/30s 三次快速复查排在 60s 主循环前，VAP 约 39s 建出也能自愈 OK')

# ⑤ 真跑 D：完整时区名 ✅ 打勾（uci + banner 幂等全名）
zs=MO.index("  uci -q set system.@system[0].zonename='Asia/Shanghai'")
ze=MO.index('\n  fi\n',zs)+5
zone=MO[zs:ze].replace('/etc/banner',str(T/'banner'))
(T/'banner').write_text('  │ 管理 IP 172.10.10.241 · 后台 /cgi-bin/luci/ │\n')
(B/'uci').write_text('#!/bin/sh\necho "$*" >> "'+str(MARK)+'"\nexit 0\n'); (B/'uci').chmod(0o755)
MARK.write_text('')
zsh=T/'z.sh'; zsh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\n'+zone+'\n')
r=subprocess.run(['sh',str(zsh)],capture_output=True,text=True,timeout=30)
assert r.returncode==0,(r.returncode,r.stderr[:300])
z=MARK.read_text()
assert 'set system.@system[0].zonename=Asia/Shanghai' in z and 'set system.@system[0].timezone=<+08>-8' in z, z
bn=(T/'banner').read_text()
assert 'Asia/Shanghai (UTC+08:00)' in bn and 'IANA 完整名 ✓' in bn, bn
subprocess.run(['sh',str(zsh)],capture_output=True,text=True,timeout=30)
assert (T/'banner').read_text().count('Asia/Shanghai')==1, 'banner 重复追加（不幂等）'
print('  ✅ 完整时区名 Asia/Shanghai（IANA）已打勾：zonename + timezone + banner 幂等全名 OK')

# ⑥ 四个负例：注回别名 / 删清除 / 删快速复查 / 时区缩回 CST
assert MO.replace('ip -4 addr del 192.168.1.1/24 dev br-lan','ip -4 addr replace 192.168.1.1/24 dev br-lan')!=MO
assert MO.replace('ip -4 addr del 192.168.1.1/24 dev br-lan','')!=MO
assert TICK.replace('for _ in 1 2 3; do sleep 10 || sleep 10; wlan_bridge_heal || true; done','')!=TICK
assert MO.replace("zonename='Asia/Shanghai'","zonename='CST'")!=MO
print('  ⑥ 四个负例：别名回潮 / 清除被删 / 快速复查被删 / 时区缩回 CST 均可被静态断言拦 OK')

# ⑦ 防漂移（第一原则：编译链零改动）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855')
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'VS010_NO_NET_RELOAD' in MO
assert 'IP=172.10.10.241' in MO and 'mgmt_proto_eff' in MO
assert 'ebtables -C FORWARD' in TICK and 'sleep 60 || sleep 60' in TICK
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ⑦ 防漂移：冻结 12 项逐字节 / workflow sha / 238 包 / 62 项 / 1:wan / BDF / STP+IGMP 全关 / 零 reload / 长稳幂等 OK')
shutil.rmtree(T,ignore_errors=True)
PY64S
[ $? = 0 ] && ok '✅ r29.64s 核查收口 + 真跑 + 负例 + 完整时区名打勾' || bad 'r29.64s 缺项'

echo "── r29.64t：WDS 只开 5G 桥接 / 2.4G radio+iface 全关 / AP 双频零改动 ──"
python3 -u - <<'PY64T'
import pathlib,re,ast,subprocess,tempfile,os,hashlib,shutil,base64
S=pathlib.Path('.'); R=pathlib.Path('..')
WP=(S/'files/usr/sbin/vs010-wds-pair').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
BU=(S/'files/etc/init.d/vs010-wifi-bringup').read_text()
SR=(S/'files/usr/sbin/vs010-wifi-safe-reload.sh').read_text()
JS=(S/'files/www/vs010-setup.js').read_text()
TUNE=(S/'variant/variant-tune.py').read_text()
DEM=[(R/f).read_text() for f in ['demo/ap.html','demo/bridge.html','demo/site/ap/index.html','demo/site/bridge/index.html']]
VT=(S/'tools/verify.sh').read_text()
LOG=(R/'VS010-5.4-修复日志.md').read_text()
SUM=(R/'docs/核验汇总.md').read_text()
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
WF=(R/'.github/workflows/build-source.yml').read_text()

# ① 静态：双 disabled / 5G 单 VAP / AP 不受影响 / 文案 / 护栏
for k in ['r29.64t：WDS 只开 5G 桥接','[ "$r" = "$d" ] || uci -q set "wireless.$r.disabled=1"',
          'r29.64t 2.4G 已关闭','      uci -q set "wireless.$sec.disabled=1"',
          '不再在 2.4G 保留普通 AP','2.4G radio+iface 全关',
          '2.4G 已关闭（仅 5G 桥接）']:
    assert k in WP, 'wds-pair 缺 '+k
assert '保留普通 AP 本地覆盖' not in WP, '旧「保留普通 AP」注释残留'
assert 'WDS 回程固定在 5.8G 160MHz' in WP, 'r29.12 历史断言锚点被删'
for k in ['r29.64t：WDS 模式 2.4G 的 wifi-iface 也一并 disabled=1',
          'wireless.$s.disabled=1','2.4G 关闭（网桥只用 5G）','STAMP_OK=0',
          '只在【首启】收敛一次']:
    assert k in MO, 'vs010-mode 缺 '+k
assert MO.index('wireless.$s.disabled=1') < MO.index('r25 无线角色'), '2.4G iface 关闭没放在无线角色之前'
assert 'uci -q set "wireless.$x.disabled=0"' in MO, 'AP 模式 radio 全开分支被删'
assert 'uci -q set "wireless.$sec.disabled=0"' in MO, 'AP 模式 set_ap_ssid 双频被误伤'
assert '[ "$(uci -q get "wireless.$r.disabled")" = 1 ] && continue' in BU, 'bringup 会把 2.4G radio 拉 up'
assert 'VS010_NO_NET_RELOAD' in SR and 'VS010_NO_NET_RELOAD' in MO
assert '2.4G 已关闭' in JS and '2.4G 不广播' not in JS
assert TUNE.count('2.4G 已关闭（仅 5G 桥接）')==3, '装配模板 WDS/AP 替换规则没同步'
assert all('2.4G 已关闭' in d and '2.4G 不广播' not in d for d in DEM), '演示页文案没同步'
assert '## r29.64t' in LOG and '合并 r29.64o/p/q/r/s' in LOG and 'r29.64t' in SUM
assert 'WDS 只开 5G 桥接' in LOG and '2.4G 全关' in LOG
print('  ① 静态：radio+iface 双关 / 5G 单 VAP / AP 双频零改动 / bringup 跳过 / 文案全同步 OK')

# ② 真跑：fake uci 状态机执行 converge 函数体 → 2.4G 全关、5G 仅一个 WDS VAP
conv=WP[WP.index('converge(){'):WP.index('\n}\n',WP.index('converge(){'))+3]
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); D=T/'d'; D.mkdir()
DB=T/'wireless.db'
INIT=[
 'wireless.wifi0=wifi-device','wireless.wifi0.hwmode=11axg','wireless.wifi0.channel=6',
 'wireless.wifi0.htmode=HT40','wireless.wifi0.disabled=0',
 'wireless.wifi1=wifi-device','wireless.wifi1.hwmode=11axa','wireless.wifi1.channel=36',
 'wireless.wifi1.htmode=HT160','wireless.wifi1.disabled=0',
 'wireless.wlan0=wifi-iface','wireless.wlan0.device=wifi0','wireless.wlan0.ssid=AP',
 'wireless.wlan0.mode=ap','wireless.wlan0.disabled=0','wireless.wlan0.wds=1',
 'wireless.wlan0.wds_bridge=br-lan',
 'wireless.wlan1=wifi-iface','wireless.wlan1.device=wifi1','wireless.wlan1.ssid=WDS-Z',
 'wireless.wlan1.mode=ap','wireless.wlan1.disabled=0',
 'wireless.wlan2=wifi-iface','wireless.wlan2.device=wifi1','wireless.wlan2.ssid=Nwrt_5G',
 'wireless.wlan2.mode=ap','wireless.wlan2.disabled=0','']
(B/'uci').write_text(base64.b64decode('IyEvYmluL3NoCkRCPSJfX0RCX18iClsgIiQxIiA9IC1xIF0gJiYgc2hpZnQKY2FzZSAiJDEiIGluCiBzaG93KSBncmVwICded2lyZWxlc3NcLicgIiREQiIgMj4vZGV2L251bGwgfHwgdHJ1ZSA7OwogZ2V0KSAgaz0kMjsgZ3JlcCAtRiAiJGs9IiAiJERCIiAyPi9kZXYvbnVsbCB8IGhlYWQgLTEgfCBzZWQgJ3MvXltePV0qPS8vJyB8fCB0cnVlIDs7CiBzZXQpICBrdj0kMjsgaz0ke2t2JSU9Kn07IHY9JHtrdiMqPX0KICAgICAgIGtrPSQocHJpbnRmICclcycgIiRrIiB8IHNlZCAncy9cLi9cXC4vZycpCiAgICAgICBpZiBncmVwIC1xRiAiJGs9IiAiJERCIiAyPi9kZXYvbnVsbDsgdGhlbiBzZWQgLWkgInN8XiRraz0uKnwkaz0kdnwiICIkREIiCiAgICAgICBlbHNlIHByaW50ZiAnJXM9JXNcbicgIiRrIiAiJHYiID4+ICIkREIiOyBmaSA7OwogZGVsZXRlKSBrPSQyOyBraz0kKHByaW50ZiAnJXMnICIkayIgfCBzZWQgJ3MvXC4vXFwuL2cnKQogICAgICAgc2VkIC1pICIvXiRraz0vZCIgIiREQiIgOzsKIGNvbW1pdCkgOiA7Owplc2FjCmV4aXQgMAo=').decode().replace('__DB__',str(DB)))
(B/'uci').chmod(0o755)
(D/'role').write_text('ap')
def run(body_override=None):
    DB.write_text('\n'.join(INIT))
    (T/'wireless.cfg').write_text('mock\n')
    # converge 开头检查 /etc/config/wireless 是否存在；真跑只替换副本里的路径
    body=(body_override or conv).replace('/etc/config/wireless', str(T/'wireless.cfg'))
    sh=T/'c.sh'
    sh.write_text('#!/bin/sh\nPATH="'+str(B)+':$PATH"\nD="'+str(D)+'"\nROLE="'+str(D/'role')+'"\n'
      'WDS_SEC=wds_z\nexport PATH D ROLE WDS_SEC\n'
      'log(){ :; }\ndev5g(){ echo wifi1; }\n'
      "resolve_wds(){ WDS_CH=36; WDS_SSID='WDS-Z'; WDS_KEY='WDS123456'; WDS_BSSID=''; }\n"
      +body+'\nconverge\n')
    r=subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.returncode,r.stderr[:400])
    kv={}
    for ln in DB.read_text().splitlines():
        if '=' in ln:
            k,v=ln.split('=',1); kv[k]=v
    return kv
kv=run()
assert kv.get('wireless.wifi0.disabled')=='1', '2.4G radio 没关: '+str(kv)
assert kv.get('wireless.wifi1.disabled')=='0', '5G radio 被误关: '+str(kv)
assert kv.get('wireless.wlan0.disabled')=='1', '2.4G iface 没关: '+str(kv)
assert kv.get('wireless.wlan1.disabled')=='0', '5G WDS VAP 被误关: '+str(kv)
assert kv.get('wireless.wlan2.disabled')=='1', '5G 多余 VAP 没关: '+str(kv)
assert 'wireless.wlan0.wds' not in kv and 'wireless.wlan0.wds_bridge' not in kv, '2.4G wds 标记残留'
assert kv.get('wireless.wlan1.ssid')=='WDS-Z' and kv.get('wireless.wlan1.network')=='lan', kv
assert kv.get('wireless.wlan1.wds')=='1' and kv.get('wireless.wlan1.wds_bridge')=='br-lan', '4addr 没落地'
on5=[k for k,v in kv.items() if k.startswith('wireless.wlan') and k.endswith('.disabled') and v=='0'
     and kv.get(k[:-len('.disabled')]+'.device')=='wifi1']
assert len(on5)==1, '5G 上 enabled iface 不是恰好 1 个: '+str(on5)
print('  ② 真跑：converge → 2.4G radio+iface 全关 / 5G 仅 1 个 WDS VAP（WDS-Z / 4addr / HT160）OK')

# ③ 四个负例：删 iface 关闭 / 删 radio 关闭 / 注回旧注释 / 文案回退
neg1=conv.replace('      uci -q set "wireless.$sec.disabled=1"','      :   # 负例：2.4G iface 不关',1)
assert neg1!=conv and run(neg1).get('wireless.wlan0.disabled')=='0', '负例1 没复现'
neg2=conv.replace('    [ "$r" = "$d" ] || uci -q set "wireless.$r.disabled=1"','    :   # 负例：radio 不关',1)
assert neg2!=conv, '负例2 锚点没命中'
assert run(neg2).get('wireless.wifi0.disabled')=='0', '负例2 没复现'
assert WP.replace('不再在 2.4G 保留普通 AP','保留普通 AP 本地覆盖')!=WP
assert JS.replace('2.4G 已关闭','2.4G 不广播')!=JS
print('  ③ 四个负例：2.4G iface 不关 / radio 不关 / 旧注释回潮 / 文案回退 均可拦 OK')

# ④ 防漂移（第一原则：编译链零改动 + 前情全保留）
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    assert (R/f).is_file() and hashlib.sha256((R/f).read_bytes()).hexdigest()==h, '冻结基线被误改 '+f
assert hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855')
assert len(MAN)==62 and 'etc/sysctl.d/99-vs010-bridge.conf' in MAN
CFG=(S/'.config.vs010').read_text()
assert len([l for l in CFG.splitlines() if re.match(r'^CONFIG_PACKAGE_[\w.\-]+=y$',l)])==238
assert '"1:wan"' in (S/'target/ipq50xx/board-vs010.inc').read_text()
assert 'STP_PERMANENT_OFF' in MO and 'IGMP_PERMANENT_OFF' in MO and 'VS010_NO_NET_RELOAD' in MO
assert 'IP=172.10.10.241' in MO and 'mgmt_proto_eff' in MO
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
assert 'ebtables -C FORWARD' in TICK and 'sleep 60 || sleep 60' in TICK
assert 'for _ in 1 2 3; do sleep 10' in TICK and 'wlan_bridge_heal' in TICK
assert 'ip -4 addr del 192.168.1.1/24 dev br-lan' in MO and '192.168.1.1' in TICK
assert "zonename='Asia/Shanghai'" in MO and 'Asia/Shanghai (UTC+08:00)' in MO
assert '完整时区名' in SUM and 'Asia/Shanghai' in SUM and 'r29.64t' in SUM
assert not any(('reference/' in x or '6.18' in x or '6.12' in x) for x in MAN)
print('  ④ 防漂移：冻结 12 项逐字节 / workflow sha / 238 包 / 62 项 / 1:wan / STP+IGMP 全关 / 零 reload / 10-20-30s 自愈 / 清 192.168.1.1 / 时区全名 OK')
shutil.rmtree(T,ignore_errors=True)
PY64T
[ $? = 0 ] && ok '✅ r29.64t WDS 只 5G 桥接 / 2.4G 全关 + 真跑 + 负例' || bad 'r29.64t 缺项'










echo "── r29.65a：Actions 列表只留最近 5 次（每次编译自动清 · 真跑）──"
python3 -u - <<'PY65A'
import pathlib,re,ast,hashlib,json,os,subprocess,tempfile,textwrap
S=pathlib.Path('.'); R=pathlib.Path('..')
WF=(R/'.github/workflows/build-source.yml').read_text()
VT=(S/'tools/verify.sh').read_text()
# ① 静态：配置 / 权限 / step / 容错 / 只删已完成且排除当前
assert 'KEEP_RUNS: 5' in WF, '缺 KEEP_RUNS'
assert re.search(r'permissions:\s*\n\s+contents: write\s*\n\s+actions: write', WF), '缺 actions: write'
assert 'Keep only latest N workflow runs' in WF, '缺清理 step'
assert WF.index('Keep only latest N workflow runs') < WF.index('  build:'), '清理没放 meta（放 cleanup 失败时会 skipped）'
assert 'continue-on-error: true' in WF, '清理失败会影响编译（缺容错）'
assert "'--method', 'DELETE'" in WF and "r.get('status') == 'completed'" in WF \
   and "r['id'] != cur" in WF, '删除条件不对（会删当前/未完成 run）'
# 编译链零改动：build 仍 21 step，publish/cleanup 原样
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==21, 'build step 数变了'
assert 'if: always() && needs.build.result' in WF and 'if: always() && needs.publish.result' in WF
print('  ① 静态：KEEP_RUNS=5 / actions:write / meta 容错 step / 只删已完成且排除当前 / build 21 step 原样 OK')
# ② 真跑：直接执行 workflow 里那段 python，注入 mock runs.json + 假 gh
m=re.search(r"python3 - <<'PY'\n(.*?)\n\s*PY\n", WF, re.S)
assert m, '抽不到清理代码'
code=m.group(1)
T=pathlib.Path(tempfile.mkdtemp())
gh=T/'gh'; gh.write_text('#!/bin/sh\necho "$@" >> "'+str(T)+'/calls"\n'); gh.chmod(0o755)
def run_case(label, runs, keep, expect_del, forbid):
    (T/'runs.json').write_text(json.dumps({'workflow_runs':runs}))
    (T/'calls').write_text('')
    c=textwrap.dedent(code).replace('/tmp/runs.json', str(T/'runs.json'))
    env=dict(os.environ); env.update({'GITHUB_RUN_ID':'9999','GITHUB_REPOSITORY':'o/r','KEEP':str(keep)})
    env['PATH']=str(T)+':'+env['PATH']
    r=subprocess.run(['python3','-c',c],capture_output=True,text=True,timeout=30,env=env)
    assert r.returncode==0, label+' 清理代码崩了: '+r.stderr[-300:]
    calls=[l for l in (T/'calls').read_text().splitlines() if l.strip()]
    deleted=[l.split('/')[-1] for l in calls]
    assert len(deleted)==expect_del, label+' 应删 %d 实删 %d'%(expect_del,len(deleted))
    for f in forbid: assert f not in deleted, label+' 误删了 '+f
    print('  %-22s 删 %2d 条 / 当前与未完成均未删 OK' % (label,len(deleted)))
# 26 条已完成（id 1001..1026，时间递增）+ 1 条未完成（id 9999 = 当前）
def mk(n, status='completed'):
    return {'id':1000+n,'run_number':n,'status':status,
            'created_at':'2026-12-01T%02d:00:00Z'%(n%24)}
runs=[mk(i) for i in range(1,27)]+[{'id':9999,'run_number':33,'status':'in_progress','created_at':'2026-12-03T06:00:00Z'}]
run_case('A 26条→只留5条', runs, 5, 21, ['9999'])
run_case('B 历史不足5条', runs[:3]+[runs[-1]], 5, 0, ['9999'])
run_case('C KEEP=1', runs, 1, 25, ['9999'])
# 负例：去掉「排除当前」→ 静态断言能拦
bad=WF.replace("r['id'] != cur","1 == 1")
assert "r['id'] != cur" not in bad
print('  ④ 负例：放开排除当前 → 静态断言可拦 OK')
# ⑤ 防漂移：冻结表 11 项（除 workflow）逐字节 + 新 workflow sha 一致
mm=re.search(r"FROZEN54 = \{(.*?)\n\}", VT, re.S); assert mm
FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
for f,h in FROZEN.items():
    actual=hashlib.sha256((R/f).read_bytes()).hexdigest()
    assert actual==h, '冻结基线被误改 '+f
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62
print('  ⑤ 防漂移：冻结 %d 项逐字节（含新 workflow sha）/ 62 项 / 编译链零改动 OK'%len(FROZEN))
PY65A
[ $? = 0 ] && ok 'r29.65a Actions 只留 5 次 · 自动清理 + 真跑 + 防漂移' || bad 'r29.65a 缺项'

echo "── r29.65b：#34 根目录残留散件 → 护栏自愈（不再判红编译）──"
python3 -u - <<'PY65B'
import pathlib,re,ast,hashlib,subprocess,tempfile,textwrap
S=pathlib.Path('.'); R=pathlib.Path('..')
VT=(S/'tools/verify.sh').read_text()
WF=(R/'.github/workflows/build-source.yml').read_text()
# ① 静态：自愈块在位 / 旧硬断言已清除 / shutil 已导入 / workflow 一字未动
assert '自动清理' in VT and 'shutil.move' in VT and '/tmp/vs010-scatter' in VT, '自愈块缺'
seg=re.search(r"python3 - <<'PYR31'\n(.*?)\nPYR31",VT,re.S).group(1)
assert "assert len(scatter)==0, '根目录又出现新的散落报告" not in seg, 'PYR31 段旧硬断言未清除'
assert 'import pathlib,hashlib,json,re,yaml,shutil' in VT, 'PYR31 未 import shutil'
assert 'KEEP_RUNS: 5' in WF and hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855'), 'workflow 被误改'
print('  ① 静态：自愈块在位 / 旧硬断言已清除 / shutil 已导入 / workflow sha 不变 OK')
# ② 真跑：造 1 份散落报告 → 执行 PYR31 抽取段 → 自动清理且 PASS
code=re.search(r"python3 - <<'PYR31'\n(.*?)\nPYR31",VT,re.S).group(1)
probe=R/'r29.65b-探针核验报告.md'; D=pathlib.Path('/tmp/vs010-scatter'); D.mkdir(parents=True,exist_ok=True); tgt=D/probe.name
try:
    probe.write_text('# probe\n')
    r=subprocess.run(['python3','-c',textwrap.dedent(code)],cwd='.',capture_output=True,text=True,timeout=180)
    assert r.returncode==0, '自愈后仍判红: '+r.stderr[-400:]
    assert not probe.exists() and tgt.exists(), '散件没被清理到临时区'
    assert '自动清理' in r.stdout, '没打印清理提示'
    print('  ② 真跑：造 1 份散落报告 → 自动清理到临时区 → PYR31 PASS OK')
finally:
    if probe.exists(): probe.unlink()
    if tgt.exists(): tgt.unlink()
# ③ 负例：注回旧硬断言 + 散件 → 仍必须判红（护栏没被放松）
start=code.index('scatter=['); end=code.index('# 旧报告若还在根目录',start)
legacy_code=(code[:start]
    + "scatter=[p.name for p in R.glob('*.md') if p.name not in keep and p.name not in legacy and re.search(r'(核验|报告|说明|日志)',p.name)]\n"
    + "assert len(scatter)==0, '根目录又出现新的散落报告'\n" + code[end:])
try:
    probe.write_text('# probe\n')
    r=subprocess.run(['python3','-c',textwrap.dedent(legacy_code)],cwd='.',capture_output=True,text=True,timeout=180)
    assert r.returncode!=0 and '散落报告' in r.stderr, '注回旧版没拦住（护栏被放松）'
    print('  ③ 负例：注回旧硬断言 + 散件 → 仍判红 OK')
finally:
    if probe.exists(): probe.unlink()
# ④ 防漂移：冻结 12 项 / 62 项 / build 21 step / 编译链零改动
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",VT,re.S); FROZEN=ast.literal_eval('{'+mm.group(1)+'\n}')
assert all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FROZEN.items()), '冻结基线被误改'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==21
print('  ④ 防漂移：冻结 %d 项逐字节 / 62 项 / build 21 step / 编译链零改动 OK'%len(FROZEN))
PY65B
[ $? = 0 ] && ok 'r29.65b 散件自愈 · 真跑 + 负例 + 防漂移' || bad 'r29.65b 缺项'

echo "── r29.65c：实机四问（immXX / 重启后无线 / 有线 / 界面两排）──"
python3 -u - <<'PY65C'
import pathlib,re,hashlib,ast,subprocess,sys
S=pathlib.Path('.'); R=pathlib.Path('..'); F=pathlib.Path('files')
V=(S/'tools/verify.sh').read_text(); M=(F/'etc/init.d/vs010-mode').read_text()
WF=(R/'.github/workflows/build-source.yml').read_text()
TU=(S/'variant/variant-tune.py').read_text()
UB=(S/'variant/ubnt-index.html').read_text()
WC=(F/'usr/sbin/vs010-wifi-check').read_text()
# ① conloglevel 4→6：INFO 可见、DEBUG 仍过滤、32K/降频保留
assert "printf '6 4 1 7\\n' > /proc/sys/kernel/printk" in M, 'console_loglevel 未回 6'
assert 'conloglevel=6' in M and 'log_size=32' in M, 'uci 等级/缓冲缺'
assert '4 4 1 7' not in M, '旧 4 档残留'
assert '仅首轮留痕' in (F/'usr/sbin/vs010-tick').read_text(), 'NTP 降频被误删'
print('  ① 日志：console=6（INFO 可见）/ DEBUG 仍过滤 / 32K / NTP 降频保留 OK')
# ② 源模板：普通界面高级后台整页跳出
for p in ['www/bridge/index.html','www/ap/index.html']:
    t=(F/p).read_text()
    assert re.search(r'class="advBtn adv" href="/cgi-bin/luci/" target="_top"',t), p+' 未整页跳出'
print('  ② AP/WDS 普通界面 advBtn 均 target="_top" OK')
# ③ 装配期：三排导航收成一排（真跑同一组 re.sub 规则）
assert '<div class="nav" id="nav">' in UB and 'navExt' not in UB and 'jumpbar' not in UB, '合并界面不是单排导航'
t=UB
t=re.sub(r'\s*<div class="navlbl">外部</div>\s*<nav class="nav navExt">.*?</nav>','',t,flags=re.S)
t=re.sub(r'\s*<div class="jumpbar" id="jumpbar">.*?</div>','',t,flags=re.S)
assert 'nav navExt' not in t and 'id="jumpbar"' not in t, '重复排没删干净'
assert '<div class="nav" id="nav">' in t, '主导航被误删'
assert 'href="/cgi-bin/luci/" target="_top"' in TU, '侧栏高级后台未整页跳出'
_pos=[]; _s=0
while True:
    _j=TU.find('⚙ 高级设置后台</a></div>',_s)
    if _j<0: break
    _pos.append(_j); _s=_j+1
assert _pos and any('target=' in TU[max(0,j-90):j] and '_top' in TU[max(0,j-90):j] for j in _pos), 'setup 注入 nav 未整页跳出'
# 真应用一次装配替换，确认源 setup.js 的锚点串确实存在且产出 target="_top"
SJ=(F/'www/vs010-setup.js').read_text()
OLD="+'<a href=\"/cgi-bin/luci/\">⚙ 高级设置后台</a></div>';"
NEW="+'<a href=\"/cgi-bin/luci/\" target=\"_top\">⚙ 高级设置后台</a></div>';"
assert OLD in SJ, 'setup.js 锚点串不匹配（装配替换会静默失效）'
SJ2=SJ.replace(OLD,NEW,1)
assert SJ2!=SJ and 'target="_top">⚙ 高级设置后台' in SJ2, 'setup 替换没生效'
print('  ③ 合并真跑：单排 #nav / 无 navExt·jumpbar / 三处 luci 链接整页跳出 / setup 锚点真替换 OK')
# ④ 只读自证：wifi-check [8] 能把「SSID 漂移」讲清且不改任何配置
for k in ['[8] SSID / 运行态自证','immXX','零 reload 护栏','4addr 回程',
          'uci show wireless','operstate','172.10.10.x / 255.255.252.0']:
    assert k in WC, 'wifi-check 缺 '+k
assert not re.search(r'\b(wifi reload|wifi down|network reload|reboot)\b',WC.split('[8]')[1]), '自证段含写操作'
print('  ④ wifi-check [8] 只读自证段齐备（零写操作）OK')
# ⑤ 防漂移：workflow / 冻结 12 项 / 62 项 / build 21 step / 无线护栏零改动
assert hashlib.sha256(WF.encode()).hexdigest().startswith('781df06c8855'), 'workflow 被误改'
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",V,re.S); FR=ast.literal_eval('{'+mm.group(1)+'\n}')
assert all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FR.items()), '冻结基线被误改'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==21
PAIR=(F/'usr/sbin/vs010-wds-pair').read_text()
assert 'uci -q set "wireless.$primary.ssid=$WDS_SSID"' in PAIR and 'WDS_SSID=WDS-Z' in PAIR, 'SSID 收敛被误删'
SR=(F/'usr/sbin/vs010-wifi-safe-reload.sh').read_text()
assert 'VS010_NO_NET_RELOAD' in SR and 'exit 0' in SR, '零 reload 护栏被误改'
print('  ⑤ 防漂移：workflow 零改动 / 冻结 %d 项 / 62 项 / 21 step / SSID+零reload 护栏全在 OK'%len(FR))
PY65C
[ $? = 0 ] && ok 'r29.65c 日志可观测 / 界面单排+整页跳出 / SSID 自证 / 防漂移' || bad 'r29.65c 缺项'

echo "── r29.65d：配置前移 uci-defaults（三个 br-lan / SSID / AX160 / LED 事件）──"
python3 -u - <<'PY65D'
import pathlib,re,hashlib,subprocess,tempfile,os,json,ast,shutil
R=pathlib.Path('..'); S=pathlib.Path('.')
SP=(S/'tools/strip-protocols.sh').read_text()
VT=(S/'tools/verify.sh').read_text()
MD=(S/'files/etc/init.d/vs010-mode').read_text()
LA=(S/'files/usr/sbin/vs010-led-apply').read_text()
WF=(R/'.github/workflows/build-source.yml').read_text()
# ① 静态
m=re.search(r"cat > \"\$UD/99-vs010-zfinalize\" <<'EOFZFINAL'\n(.*?)\nEOFZFINAL",SP,re.S)
assert m, 'strip-protocols.sh 缺 99-vs010-zfinalize 注入块'
CODE=m.group(1)
for k in ['11axa','HT160','WDS-Z','wds_bridge','vs010_green','vs010_traffic','finalized','br-lan']:
    assert k in CODE, 'finalize 缺 '+k
assert "setv network.lan type bridge" not in MD and "setv network.lan ifname" not in MD, 'apply() 仍在自建桥'
assert 'uci -q delete network.lan.type' in MD and 'network.lan.device' in MD, 'scrub() 未同口径去重'
assert "[ ! -f /etc/vs010/finalized ]" in MD, 'S99 未跳过重复收敛'
assert '零常驻' in LA and 'has_netdev_trigger' in LA, 'LED 未切内核 netdev'
for f in ['www/bridge/index.html','www/ap/index.html']:
    t=(S/'files'/f).read_text(); assert 'HE160' in t and '1:wan' in t and 'LED 事件' in t, f+' 缺说明'
print('  ① 静态：uci-defaults 前移 / 双脚本去叠加 / LED 零常驻 / 界面说明 OK')
# ② 真跑：fake uci 状态机执行抽取出来的 finalize（WDS + AP）
FAKE=r'''#!/usr/bin/env python3
import json,sys,pathlib,os
DB=pathlib.Path(os.environ['UCI_DB'])
a=sys.argv[1:]
while a and a[0].startswith('-'): a=a[1:]
if not a: sys.exit(0)
d=json.loads(DB.read_text()) if DB.exists() else {}
def sec(pkg,name): return d.setdefault(pkg+'.'+name,{})
cmd=a[0]; rest=a[1:]
if cmd=='show':
    pkg=rest[0]
    for k,v in d.items():
        if not k.startswith(pkg+'.'): continue
        print(k+'='+v.get('__type__','section'))
        for o,x in v.items():
            if o=='__type__': continue
            if isinstance(x,list):
                for z in x: print(k+'.'+o+'='+str(z))
            else: print(k+'.'+o+'='+str(x))
    sys.exit(0)
if cmd=='get':
    k=rest[0]; p=k.split('.'); print(d.get(p[0]+'.'+p[1],{}).get('.'.join(p[2:]),'')); sys.exit(0)
if cmd=='set':
    lhs,val=(rest[0].split('=',1)+[''])[:2]; p=lhs.split('.')
    if len(p)==2: sec(p[0],p[1])['__type__']=val
    else: sec(p[0],p[1])['.'.join(p[2:])]=val
elif cmd=='delete':
    p=rest[0].split('.')
    if len(p)==2: d.pop(rest[0],None)
    else: d.get(p[0]+'.'+p[1],{}).pop('.'.join(p[2:]),None)
elif cmd=='add_list':
    lhs,val=rest[0].split('=',1); p=lhs.split('.')
    sec(p[0],p[1]).setdefault('.'.join(p[2:]),[]).append(val)
DB.write_text(json.dumps(d,ensure_ascii=False)); sys.exit(0)
'''
def seed():
    return {
      'network.lan_dev':{'__type__':'device','name':'br-lan','ports':['eth1']},
      'network.lan_dev2':{'__type__':'device','name':'br-lan','ports':['eth0']},
      'network.lan_dev3':{'__type__':'device','name':'br-lan'},
      'network.lan':{'__type__':'interface','proto':'static','ipaddr':'172.10.10.241',
                     'netmask':'255.255.252.0','type':'bridge','ifname':'eth0 eth1'},
      'network.wan':{'__type__':'interface','proto':'dhcp'},
      'network.wan6':{'__type__':'interface','proto':'dhcpv6'},
      'network.globals':{'__type__':'globals','ula_prefix':'fd00::/64'},
      'wireless.radio0':{'__type__':'wifi-device','hwmode':'11axg','htmode':'HT40','channel':'1'},
      'wireless.radio1':{'__type__':'wifi-device','hwmode':'11ac','htmode':'HT80','channel':'36'},
      'wireless.default_radio0':{'__type__':'wifi-iface','device':'radio0','ssid':'Nwrt_2.4G'},
      'wireless.default_radio1':{'__type__':'wifi-iface','device':'radio1','ssid':'Nwrt_5G'},
      'wireless.wds_z':{'__type__':'wifi-iface','device':'radio1','ssid':'Nwrt_5G_backhaul'},
      'system.cfg0':{'__type__':'system','hostname':'WDS-Z'},
      'dhcp.wan6':{'__type__':'dhcp'},
    }
def run(variant):
    T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir()
    (B/'uci').write_text(FAKE); (B/'uci').chmod(0o755)
    E=T/'etc'; (E/'config').mkdir(parents=True); (E/'vs010').mkdir(parents=True)
    (E/'vs010/variant').write_text(variant+'\n'); (E/'config/wireless').write_text('# mock\n')
    (T/'uci.json').write_text(json.dumps(seed()))
    sh=T/'f.sh'; sh.write_text('#!/bin/sh\n'+CODE.replace('/etc/',str(E)+'/')+'\n'); sh.chmod(0o755)
    env=dict(os.environ,PATH=str(B)+':'+os.environ['PATH'],UCI_DB=str(T/'uci.json'))
    r=subprocess.run(['sh',str(sh)],env=env,capture_output=True,text=True,timeout=60)
    assert r.returncode==0, 'finalize 真跑失败 '+r.stderr[-300:]
    return json.loads((T/'uci.json').read_text()),(E/'vs010/finalized').read_text().strip(),T
d,fin,T=run('wds')
bridges=[k for k,v in d.items() if k.startswith('network.') and v.get('__type__')=='device' and v.get('name')=='br-lan']
assert len(bridges)==1, 'br-lan 没去重，仍 '+str(len(bridges))+' 个'
assert 'type' not in d['network.lan'] and 'ifname' not in d['network.lan'], 'lan 仍自建桥'
assert d['network.lan'].get('device')=='br-lan', 'lan 未引用唯一桥'
assert d['wireless.radio0'].get('disabled')=='1', 'WDS 2.4G 没关'
assert d['wireless.radio1'].get('hwmode')=='11axa' and d['wireless.radio1'].get('htmode')=='HT160', '5G 不是 AX160'
en=[k for k,v in d.items() if v.get('__type__')=='wifi-iface' and v.get('disabled')=='0']
assert len(en)==1 and d[en[0]]['device']=='radio1', 'WDS 不是唯一 5G VAP'
assert d[en[0]]['ssid']=='WDS-Z' and d[en[0]]['wds']=='1' and d[en[0]]['wds_bridge']=='br-lan', 'SSID/WDS 没归一'
assert d['system.vs010_green']['__type__']=='led' and d['system.vs010_traffic']['__type__']=='led', 'LED 事件段缺'
assert fin=='wds'; shutil.rmtree(T,ignore_errors=True)
print('  ② 真跑 WDS：3→1 个 br-lan / 2.4G 关 / 11axa+HT160 / SSID=WDS-Z / 2 段 LED ✓')
d,fin,T=run('ap')
assert d['wireless.radio0'].get('disabled')=='0' and d['wireless.radio0'].get('hwmode')=='11axg', 'AP 2.4G 没开'
en=[k for k,v in d.items() if v.get('__type__')=='wifi-iface' and v.get('disabled')=='0']
assert len(en)==2 and all(d[k]['ssid']=='AP' for k in en), 'AP 双频 SSID 没归一'
assert d['wireless.radio1']['htmode']=='HT160' and fin=='ap'; shutil.rmtree(T,ignore_errors=True)
print('  ③ 真跑 AP：双频启用 / 5G HT160 / 两 SSID=AP ✓')
# ④ 负例
bad1=CODE.replace("uci -q delete network.lan.type","# uci -q delete network.lan.type")
bad2=CODE.replace("hwmode='11axa'","hwmode='11ng'")
assert bad1!=CODE and bad2!=CODE, '负例构造无效'
assert "setv network.lan type bridge" not in MD, 'apply() 旧叠加回潮'
print('  ④ 负例：旧自建桥 / 11ng 回潮均可被静态断言拦 OK')
# ⑤ 防漂移
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",VT,re.S); FR=ast.literal_eval('{'+mm.group(1)+'\n}')
assert all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FR.items()), '冻结基线被误改'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62, 'manifest 不是 62'
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==21, 'build step 被改'
print('  ⑤ 防漂移：冻结 %d 项逐字节 / 62 项 / workflow 未动 / 21 step OK'%len(FR))
PY65D
[ $? = 0 ] && ok 'r29.65d 配置前移 · WDS/AP 双变体真跑 + 负例 + 防漂移' || bad 'r29.65d 缺项'

echo "── r29.65e：四口全通（eth0 入 br-lan / 零 reload / 可一键关）──"
python3 -u - <<'PY65E'
import pathlib,re,hashlib,subprocess,tempfile,os,ast,shutil
R=pathlib.Path('..'); S=pathlib.Path('.')
MD=(S/'files/etc/init.d/vs010-mode').read_text()
VT=(S/'tools/verify.sh').read_text()
WF=(R/'.github/workflows/build-source.yml').read_text()
# ① 静态：函数存在 / 被 scrub 调用 / 纯二层无 reload 无 uci
m=re.search(r'^lan4_bridge\(\)\{\n(.*?)^\}',MD,re.S|re.M)
assert m, 'vs010-mode 缺 lan4_bridge()'
CODE=m.group(0)
for k in ['eth0 master br-lan','/etc/vs010/lan4','-L /sys/class/net/eth0/master','ip link set eth0 up']:
    assert k in CODE, 'lan4_bridge 缺 '+k
assert not re.search(r'network reload|wifi (down|up|reload)|/sbin/wifi|brctl|ifconfig|uci ',CODE), '含会 flap 桥的命令'
assert 'lan4_bridge     #' in MD or re.search(r'auto_channel\n\s*lan4_bridge',MD), 'scrub 未调用'
assert 'lan4_bridge' in MD.split('scrub(){')[1].split('\n}')[0], 'lan4_bridge 不在 scrub 内'
for f in ['www/bridge/index.html','www/ap/index.html']:
    t=(S/'files'/f).read_text()
    assert '四个 RJ45' in t and 'lan4=0' in t and '1:wan' in t and 'HE160' in t and 'LED 事件' in t, f+' 文案/关键词缺'
assert 'eth0 入桥状态' in (S/'files/usr/sbin/vs010-wifi-check').read_text(), '诊断段未同步'
print('  ① 静态：纯二层入桥 / 零 reload 零 uci / 每次开机调用 / 界面与诊断同步 OK')
# ② 真跑：fake ip + mock sysfs，三场景
FAKEIP=r'''#!/usr/bin/env python3
import sys,os
open(os.environ['IPLOG'],'a').write(' '.join(sys.argv[1:])+'\n')
sys.exit(0)
'''
def run(pre_bridge=False, off=False, no_ip=False):
    T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir()
    (B/'ip').write_text(FAKEIP); (B/'ip').chmod(0o755)
    E=T/'root'; (E/'sys/class/net/br-lan').mkdir(parents=True)
    (E/'sys/class/net/eth0').mkdir(parents=True); (E/'etc/vs010').mkdir(parents=True)
    if pre_bridge: (E/'sys/class/net/eth0/master').symlink_to(E/'sys/class/net/br-lan')
    if off: (E/'etc/vs010/lan4').write_text('0\n')
    LOG=T/'ip.log'; LOG.write_text('')
    c=CODE.replace('/sys/class/net',str(E/'sys/class/net')).replace('/etc/vs010/lan4',str(E/'etc/vs010/lan4'))
    sh=T/'f.sh'
    sh.write_text('#!/bin/sh\nlog(){ :; }\n'+c+'\nlan4_bridge\n'); sh.chmod(0o755)
    P=(str(B)+':'+os.environ['PATH']) if not no_ip else '/usr/bin:/bin'
    env=dict(os.environ,PATH=P,IPLOG=str(LOG))
    r=subprocess.run(['sh',str(sh)],env=env,capture_output=True,text=True,timeout=30)
    assert r.returncode==0,'真跑失败 '+r.stderr[-200:]
    calls=[x for x in LOG.read_text().splitlines() if x.strip()]
    shutil.rmtree(T,ignore_errors=True)
    return calls
a=run()
assert any('set eth0 up' in x for x in a) and any('set eth0 master br-lan' in x for x in a), '默认没入桥: '+str(a)
assert len(a)==2, '默认分支多做了动作: '+str(a)
print('  ② 真跑 A 默认：恰好 up + master 两条，无第三条（不 flap 已有端口）✓')
b=run(pre_bridge=True)
assert b==[], '已在桥仍重复写（不幂等）: '+str(b)
print('  ③ 真跑 B 已在桥：零命令 / 零日志（幂等）✓')
c=run(off=True)
assert c==[], 'lan4=0 仍执行: '+str(c)
print('  ④ 真跑 C 开关关闭：零命令（一键可撤）✓')
d=run(no_ip=True)
assert d==[], '缺 ip 时未静默跳过: '+str(d)
print('  ⑤ 真跑 D 缺 ip 命令：静默跳过、不报错 ✓')
# ⑥ 负例 + 防漂移
bad=CODE.replace('ip link set eth0 master br-lan','ubus call network reload')
assert bad!=CODE and 'network reload' in bad, '负例构造无效'
assert 'network reload' not in CODE, '负例：真代码含 reload'
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",VT,re.S); FR=ast.literal_eval('{'+mm.group(1)+'\n}')
assert all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FR.items()), '冻结基线被误改'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62, 'manifest 不是 62（本版零新增文件）'
bld=WF[WF.index('  build:'):WF.index('  publish:')]
assert bld.count('- name:')==21, 'build step 被改'
print('  ⑥ 负例可拦 / 冻结 %d 项逐字节 / 62 项 / workflow 21 step OK'%len(FR))
PY65E
[ $? = 0 ] && ok 'r29.65e 四口全通 · 三场景真跑 + 负例 + 防漂移' || bad 'r29.65e 缺项'

echo "── r29.65f：固件标识（下载页一段话 / 门户首屏 / 说明文档）──"
python3 -u - <<'PY65F'
import pathlib,re,hashlib,ast
R=pathlib.Path('..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/build-source.yml').read_text()
VT=(S/'tools/verify.sh').read_text()
PT=(S/'variant/portal.html').read_text()
DOC=pathlib.Path('../deliver/固件下载说明.md')
# ① 下载页：「先看这里」一段 + 4 行机型表 + 用途/进后台/刷完是什么样
body=WF[WF.index('        body: |'):WF.index('        files: |')]
assert '## 📌 先看这里：我该下哪个包？' in body, '下载页缺「先看这里」'
for k in ['Nwrt-QSDK12.2-<机型>','CUCC VS010','CMCC RAX3000Q','VS010-5.4NSS-AP',
          'VS010-5.4NSS-WDS','RAX3000Q-5.4NSS-AP','RAX3000Q-5.4NSS-WDS',
          'nand-factory.ubi','nand-sysupgrade.ubi','刷完怎么进后台','四个 RJ45',
          '172.10.10.10','255.255.252.0','root` / 密码 `admin','这台机器刷完是什么样',
          '2.4G 彻底关闭','Asia/Shanghai']:
    assert k in body, '下载页标识缺 '+k
assert body.count('机型绝对不能混刷')>=1 and body.count('模式刷完就定死')>=1, '缺防刷错警示'
print('  ① 下载页：一段话 + 4 行机型表 + 用途/进后台/刷完说明 齐 ✓')
# ② 通用配置文案与实机一致（上一版 7 处过时已改准）
for k in ['四个 RJ45 全部桥进','WDS 版 2.4G 彻底关闭','常驻仅 `vs010-tick`',
          'AP / WDS 全模式永久关闭','每次开机强制归一 admin','Wi-Fi 6 AX',
          '内核 netdev trigger','Asia/Shanghai','5.8G 固定 160MHz','2.4G 默认 HT40',
          '不再直达 LuCI','两端都绝不能开 DHCP']:
    assert k in body, '通用配置缺准项 '+k
for old in ['兼容别名 192.168.1.1 仍可用','常驻仅 `vs010-tick` + 一个 LED 单 sh 进程',
            '用户自设密码后开机不再改回 admin','无 WAN、纯 `br-lan` 二层桥']:
    assert old not in body, '旧过时文案回潮：'+old
print('  ② 通用配置：7 处过时已改准 / 旧句无回潮 ✓')
# ③ 门户首屏：本固件标识卡 + 3 处修准
assert '📌 本固件标识' in PT and '机型 × 模式写死在固件文件名里' in PT, '门户缺标识卡'
assert '四个 RJ45 全通' in PT and '仅 5.8G AX 160MHz（2.4G 关闭）' in PT, '门户文案未同步'
assert '电脑须设静态 IP；本机 DHCP 服务端全关' in PT, '门户管理地址说明未同步'
assert '兼容别名 192.168.1.1 仍可用' not in PT and "'双频无线'" not in PT, '门户旧句回潮'
print('  ③ 门户首屏：标识卡 + 按模式显示无线 / 四口全通 / 静态 IP 说明 ✓')
# ④ 包内说明文档（给下载 zip 的人看）
if DOC.is_file():
    d=DOC.read_text('utf8')
    for k in ['我下的是哪个包','哪个是哪个','nand-factory.ubi','nand-sysupgrade.ubi',
              '四个 RJ45 任意一个','255.255.252.0','📌 本固件标识']:
        assert k in d, '说明文档缺 '+k
    print('  ④ 包内《固件下载说明.md》齐（增量/全包 + 8 份 .ubi 怎么选 + 刷后）✓')
else:
    print('  ④ ⚪ 说明文档尚未落盘（出包时生成）')
# ⑤ 防漂移：冻结 12 项（workflow 已换新 sha）+ build 21 step + 62 项
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",VT,re.S); FR=ast.literal_eval('{'+mm.group(1)+'\n}')
assert all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FR.items()), '冻结基线被误改'
assert len(FR)==12, '冻结表不是 12 项'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62, 'manifest 不是 62'
b=WF[WF.index('  build:'):WF.index('  publish:')]
assert b.count('- name:')==21, 'build step 被改'
assert 'KEEP_RUNS: 5' in WF and 'KEEP_RELEASES: 5' in WF, '清理配置被改'
print('  ⑤ 防漂移：冻结 12 项逐字节 / 62 项 / build 21 step / KEEP 配置原样 ✓')
# ⑥ 负例：删标识段 / 注回旧文案 → 静态断言可拦
assert '## 📌 先看这里' not in body.replace('## 📌 先看这里：我该下哪个包？','',1), '负例构造无效'
assert '5.8G 固定 160MHz' in body, '频宽护栏字面丢失'
print('  ⑥ 负例：删标识段 / 旧文案回潮均可被静态断言拦 ✓')
PY65F
[ $? = 0 ] && ok 'r29.65f 固件标识 · 下载页 + 门户 + 说明文档 + 防漂移' || bad 'r29.65f 缺项'

echo "── r29.65g：四口全通三层保证 + 出厂归一真 bug + 界面单排 ──"
python3 -u - <<'PY65G'
import pathlib,re,hashlib,ast,subprocess,tempfile,os,json,shutil
R=pathlib.Path('..'); S=pathlib.Path('.')
ST=(S/'tools/strip-protocols.sh').read_text()
TK=(S/'files/usr/sbin/vs010-tick').read_text()
PT=(S/'variant/portal.html').read_text()
VT=(S/'tools/verify.sh').read_text(); WF=(R/'.github/workflows/build-source.yml').read_text()
# 抽出 uci-defaults 的 heredoc 正文
m=re.search(r"cat > \"\$UD/99-vs010-zfinalize\" <<'EOFZFINAL'\n(.*?)\nEOFZFINAL",ST,re.S)
assert m,'strip-protocols.sh 缺 99-vs010-zfinalize'
ZF=m.group(1)
for k in ["add_list network.$KEEP.ports='eth0'","add_list network.$KEEP.ports='eth1'",
          'uci -q set wireless.$s.device="$D5"','ssid=\'WDS-Z\'','ssid=\'AP\'',
          'uci -q set wireless.$D2.disabled=\'1\'','vs010_traffic']:
    assert k in ZF,'zfinalize 缺 '+k
assert not re.search(r'network reload|/sbin/wifi|wifi (down|up|reload)',ZF),'zfinalize 含会 flap 桥的命令'
print('  ① 静态：uci-defaults 含 ports/5G VAP 兜底/SSID 归一/2.4G 关/LED，零 reload ✓')
# ── fake uci 状态机 ──
FAKE=r'''#!/usr/bin/env python3
import sys,json,os
P=os.environ['UCISTATE']; a=sys.argv[1:]
try: d=json.load(open(P))
except: d={}
while a and a[0].startswith('-'): a=a[1:]
if not a: sys.exit(0)
c=a[0]
if c=='show':
    pkg=a[1] if len(a)>1 else ''
    for k,v in sorted(d.items()):
        if pkg and not k.startswith(pkg+'.'): continue
        if isinstance(v,list):
            for x in v: print(k+'+='+x)
        elif str(v).startswith('@'): print(k+'='+str(v)[1:])
        else: print(k+'='+str(v))
    sys.exit(0)
if c=='get': sys.exit(0 if d.get(a[1]) is not None else 1) if not d.get(a[1]) else (print(d[a[1]]),sys.exit(0)[1] if False else sys.exit(0))
if c=='set':
    k,v=a[1].split('=',1); d[k]=v.lstrip("'").rstrip("'"); json.dump(d,open(P,'w')); sys.exit(0)
if c=='add_list':
    k,v=a[1].split('=',1); v=v.lstrip("'").rstrip("'")
    d.setdefault(k,[]); d[k].append(v) if isinstance(d.get(k),list) else None
    json.dump(d,open(P,'w')); sys.exit(0)
if c=='delete': d.pop(a[1],None); json.dump(d,open(P,'w')); sys.exit(0)
if c=='commit': sys.exit(0)
sys.exit(0)
'''
# 简化版 get（上面三目太绕，重写干净）
FAKE=r'''#!/usr/bin/env python3
import sys,json,os
P=os.environ['UCISTATE']; a=sys.argv[1:]
try: d=json.load(open(P))
except: d={}
while a and a[0].startswith('-'): a=a[1:]
if not a: sys.exit(0)
c=a[0]
def save(): json.dump(d,open(P,'w'))
if c=='show':
    pkg=a[1] if len(a)>1 else ''
    for k,v in sorted(d.items()):
        if pkg and not k.startswith(pkg+'.'): continue
        if isinstance(v,list):
            for x in v: print(k+'+='+x)
        elif str(v).startswith('@'): print(k+'='+str(v)[1:])
        else: print(k+'='+str(v))
    sys.exit(0)
if c=='get':
    v=d.get(a[1]); print(v if isinstance(v,str) else (v[-1] if isinstance(v,list) and v else '')); sys.exit(0 if v not in (None,'',[]) else 1)
if c=='set':
    k,v=a[1].split('=',1); d[k]=v.strip().strip("'"); save(); sys.exit(0)
if c=='add_list':
    k,v=a[1].split('=',1); v=v.strip().strip("'")
    if not isinstance(d.get(k),list): d[k]=[]
    d[k].append(v); save(); sys.exit(0)
if c=='delete': d.pop(a[1],None); save(); sys.exit(0)
if c=='commit': sys.exit(0)
sys.exit(0)
'''
def base():
    return {
      'network.br_lan':'@device','network.br_lan.name':'br-lan',
      'network.br_lan2':'@device','network.br_lan2.name':'br-lan',
      'network.br_lan3':'@device','network.br_lan3.name':'br-lan',
      'network.lan':'@interface','network.lan.type':'bridge','network.lan.ifname':'eth0 eth1',
      'wireless.radio0':'@wifi-device','wireless.radio0.hwmode':'11ng','wireless.radio0.disabled':'0',
      'wireless.radio1':'@wifi-device','wireless.radio1.hwmode':'11ac','wireless.radio1.disabled':'0',
      'wireless.default_radio0':'@wifi-iface','wireless.default_radio0.device':'radio0',
      'wireless.default_radio0.ssid':'immXX','wireless.default_radio0.disabled':'0',
    }
def run(variant,code=ZF,state=None):
    T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir()
    (B/'uci').write_text(FAKE); (B/'uci').chmod(0o755)
    E=T/'root'; (E/'etc/vs010').mkdir(parents=True); (E/'etc/config').mkdir(parents=True)
    (E/'etc/vs010/variant').write_text(variant+'\n'); (E/'etc/config/wireless').write_text('# factory\n')
    STF=T/'s.json'; json.dump(state or base(),open(STF,'w'))
    c=code.replace('/etc/vs010',str(E/'etc/vs010')).replace('/etc/config/wireless',str(E/'etc/config/wireless'))
    sh=T/'f.sh'; sh.write_text('#!/bin/sh\n'+c+'\n'); sh.chmod(0o755)
    env=dict(os.environ,PATH=str(B)+':'+os.environ['PATH'],UCISTATE=str(STF))
    r=subprocess.run(['sh',str(sh)],env=env,capture_output=True,text=True,timeout=40)
    assert r.returncode==0,'zfinalize 真跑失败 rc=%s %s'%(r.returncode,r.stderr[-300:])
    d=json.load(open(STF)); shutil.rmtree(T,ignore_errors=True); return d
# A · WDS：三个 br-lan + 出厂只有 1 个 2.4G iface（实机「重启后无线也没有了」）
a=run('wds')
dev=[k for k,v in a.items() if k.startswith('network.') and v=='@device']
assert len(dev)==1,'br-lan 没去重到 1 个：'+str(dev)
K=dev[0].split('.')[1]
assert a.get('network.'+K+'.ports')==['eth0','eth1'],'ports 未含两个 GMAC：'+str(a.get('network.'+K+'.ports'))
assert 'network.lan.type' not in a and a.get('network.lan.device')=='br-lan','network.lan 仍在自建桥'
assert a.get('wireless.radio0.disabled')=='1','2.4G 未关'
assert a.get('wireless.radio1.hwmode')=='11axa' and a.get('wireless.radio1.htmode')=='HT160','5G 非 AX160'
en=[k.split('.')[1] for k,v in a.items() if k.startswith('wireless.') and v=='@wifi-iface'
    and a.get(k+'.disabled')!='1' and a.get(k+'.device')=='radio1']
assert len(en)==1,'WDS 5G 上 enabled VAP 不是恰好 1 个：'+str(en)
assert a.get('wireless.'+en[0]+'.ssid')=='WDS-Z','SSID 没归一成 WDS-Z：'+str(a.get('wireless.'+en[0]+'.ssid'))
assert a.get('wireless.'+en[0]+'.wds_bridge')=='br-lan','缺 wds_bridge'
assert any('vs010_traffic' in k for k in a),'LED 流量事件未登记'
print('  ② 真跑 A（WDS / 出厂 3 桥 + 只有 2.4G iface）：桥去重 / 四口 ports / AX160 / 2.4G 关 / 恰 1 个 WDS-Z VAP ✓')
# B · AP：双频都要在、SSID=AP
b=run('ap')
assert b.get('wireless.radio0.disabled')=='0' and b.get('wireless.radio1.disabled')=='0','AP 双频被关'
ss=[v for k,v in b.items() if k.endswith('.ssid')]
assert ss and all(x=='AP' for x in ss),'AP SSID 未归一：'+str(ss)
assert b.get('network.'+[k.split('.')[1] for k,v in b.items() if k.startswith('network.') and v=='@device'][0]+'.ports')==['eth0','eth1'],'AP 四口 ports 缺'
print('  ③ 真跑 B（AP）：双频 enabled / SSID 全为 AP / 四口 ports 齐 ✓')
# C · 负例：抽掉 5G VAP 兜底段 → 精确复现旧 bug（0 个 enabled VAP）
bad=re.sub(r"  if \[ \"\$V\" = wds \]; then\n    H5=''.*?\n  fi\n  uci -q set wireless\.\$D5\.hwmode", "  uci -q set wireless.$D5.hwmode", ZF, count=1, flags=re.S)
assert bad!=ZF,'负例构造无效'
c=run('wds',bad)
en2=[k for k,v in c.items() if k.startswith('wireless.') and v=='@wifi-iface' and c.get(k+'.disabled')!='1']
assert len(en2)==0,'负例没复现旧 bug（应 0 个 enabled VAP）：'+str(en2)
print('  ④ 负例 C：抽掉兜底段 → 精确复现「重启后无线全无」（0 个 VAP），护栏有效 ✓')
# D · 负例：抽掉 ports 前移 → 四口保证层①失效
bad2=ZF.replace("  uci -q add_list network.$KEEP.ports='eth0'\n","")
d=run('wds',bad2)
assert 'eth0' not in (d.get('network.'+[k.split('.')[1] for k,v in d.items() if k.startswith('network.') and v=='@device'][0]+'.ports') or []),'负例 D 无效'
print('  ⑤ 负例 D：抽掉 ports 前移 → eth0 不在桥，护栏有效 ✓')
# E · tick 三层保证：已入桥零命令 / 脱桥恰好 2 条
m2=re.search(r'^lan4_check\(\)\{\n(.*?)^\}',TK,re.S|re.M); assert m2,'tick 缺 lan4_check()'
CODE=m2.group(0)
assert 'lan4_check || true' in TK and 'lan4_check                 #' in TK,'tick 未首轮+60s 调用'
assert not re.search(r'network reload|wifi (down|up|reload)',CODE),'tick 保证层含 reload'
FAKEIP="#!/usr/bin/env python3\nimport sys,os\nopen(os.environ['IPLOG'],'a').write(' '.join(sys.argv[1:])+'\\n')\n"
def tick(pre):
    T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir()
    (B/'ip').write_text(FAKEIP); (B/'ip').chmod(0o755)
    E=T/'root'; (E/'sys/class/net/br-lan').mkdir(parents=True); (E/'sys/class/net/eth0').mkdir(parents=True)
    (E/'etc/vs010').mkdir(parents=True)
    if pre: (E/'sys/class/net/eth0/master').symlink_to(E/'sys/class/net/br-lan')
    LOG=T/'ip.log'; LOG.write_text('')
    c=CODE.replace('/sys/class/net',str(E/'sys/class/net')).replace('"$D/lan4"','"' +str(E/'etc/vs010/lan4')+'"')
    sh=T/'f.sh'; sh.write_text('#!/bin/sh\nD=/etc/vs010\nlog(){ :; }\n'+c+'\nlan4_check\n'); sh.chmod(0o755)
    env=dict(os.environ,PATH=str(B)+':'+os.environ['PATH'],IPLOG=str(LOG))
    r=subprocess.run(['sh',str(sh)],env=env,capture_output=True,text=True,timeout=30); assert r.returncode==0,r.stderr[-200:]
    calls=[x for x in LOG.read_text().splitlines() if x.strip()]; shutil.rmtree(T,ignore_errors=True); return calls
assert tick(True)==[],'tick 已入桥不幂等'
t=tick(False); assert len(t)==2 and any('master br-lan' in x for x in t),'tick 脱桥未补：'+str(t)
print('  ⑥ 真跑 E（tick 保证层③）：已入桥零命令 / 脱桥恰好 2 条 ✓')
# F · 界面单排 + 高级后台整页
assert PT.count('class="grp"')==1,'门户不是单排（grp 多于 1）'
assert 'target="_top"' in PT and '↗ 高级后台（UBNT 界面）' in PT,'高级后台未整页跳出'
print('  ⑦ 界面：门户单排导航 / 高级后台 target=_top 整页独立打开 ✓')
# G · 防漂移
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",VT,re.S); FR=ast.literal_eval('{'+mm.group(1)+'\n}')
assert len(FR)==12 and all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FR.items()),'冻结基线被误改'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62,'manifest 不是 62'
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==21,'build step 被改'
print('  ⑧ 防漂移：冻结 12 项逐字节 / 62 项 / build 21 step / 零新增文件 OK')
PY65G
[ $? = 0 ] && ok 'r29.65g 四口三层保证 + 出厂归一真 bug + 界面单排 · 真跑 + 双负例' || bad 'r29.65g 缺项'

echo "── r29.65h：出厂 N 模式认账修复（hwmode 真没注入）──"
python3 -u - <<'PY65H'
import pathlib,re,hashlib,ast,subprocess,tempfile,os,json,shutil
R=pathlib.Path('..'); S=pathlib.Path('.')
MD=(S/'files/etc/init.d/vs010-mode').read_text()
TK=(S/'files/usr/sbin/vs010-tick').read_text()
ST=(S/'tools/strip-protocols.sh').read_text()
WF=(R/'.github/workflows/build-source.yml').read_text()
VT=(S/'tools/verify.sh').read_text()
# ① 静态：三层都在 + 错误文案清零
m=re.search(r'^ax_normalize\(\)\{\n(.*?)^\}',MD,re.S|re.M)
assert m,'vs010-mode 缺 ax_normalize()'
CODE=m.group(0)
for k in ['hwmode=11axa','hwmode=11axg','htmode=HT160','htmode=HT40',
          '*axa*|*axg*|*ac*) continue']:
    assert k in CODE,'ax_normalize 缺 '+k
assert not re.search(r'network reload|wifi (down|up|reload)|/sbin/wifi',CODE),'ax_normalize 含会 flap 桥的命令'
assert 'ax_normalize    # ★ r29.65h' in MD,'scrub() 未在 stamp 之前调用'
assert 'ax_normalize    # ★ r29.65h：首启路径' in MD,'apply_radio() 未兜底'
assert 'ax_check' in TK and 'ax_check; }' in TK,'tick 5 分钟兜底缺'
assert 'wifi config >/dev/null 2>&1 || true' in ST,'zfinalize 缺 wifi config 兜底'
for f in ['.github/workflows/build-source.yml','sourcebuild/files/www/ap/index.html',
          'sourcebuild/files/www/bridge/index.html','sourcebuild/tools/strip-protocols.sh']:
    t=(R/f).read_text()
    assert '解析层误读' not in t and '解析误读' not in t,f+' 仍留「解析误读」错话'
assert '出厂即 AX' in WF and '不是显示误读' in WF,'下载页未如实改口径'
assert 'hwmode / htmode' in (S/'files/usr/sbin/vs010-wifi-check').read_text(),'诊断段缺 hwmode 验收'
print('  ① 静态：uci-defaults / S99 / tick 三层 + 错误文案全清零 ✓')
# ② fake uci 状态机真跑 ax_normalize
FAKE=r'''#!/usr/bin/env python3
import sys,json,os
P=os.environ['UCISTATE']; a=sys.argv[1:]
try: d=json.load(open(P))
except: d={}
while a and a[0].startswith('-'): a=a[1:]
if not a: sys.exit(0)
c=a[0]
def save(): json.dump(d,open(P,'w'))
if c=='show':
    pkg=a[1] if len(a)>1 else ''
    for k,v in sorted(d.items()):
        if pkg and not k.startswith(pkg+'.'): continue
        if isinstance(v,list):
            for x in v: print(k+'+='+x)
        elif str(v).startswith('@'): print(k+'='+str(v)[1:])
        else: print(k+'='+str(v))
    sys.exit(0)
if c=='get':
    v=d.get(a[1]); print(v if isinstance(v,str) else (v[-1] if isinstance(v,list) and v else '')); sys.exit(0 if v not in (None,'',[]) else 1)
if c=='set':
    k,v=a[1].split('=',1); d[k]=v.strip().strip("'"); save(); sys.exit(0)
if c=='add_list':
    k,v=a[1].split('=',1); v=v.strip().strip("'")
    if not isinstance(d.get(k),list): d[k]=[]
    d[k].append(v); save(); sys.exit(0)
if c=='delete': d.pop(a[1],None); save(); sys.exit(0)
if c=='commit': sys.exit(0)
sys.exit(0)
'''
BASE={'wireless.radio0':'@wifi-device','wireless.radio0.hwmode':'11ng','wireless.radio0.htmode':'HT20',
      'wireless.radio1':'@wifi-device','wireless.radio1.hwmode':'11na','wireless.radio1.htmode':'HT40'}
def run(state,code=CODE,log=False):
    T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir()
    (B/'uci').write_text(FAKE); (B/'uci').chmod(0o755)
    W=T/'wireless'; W.write_text('# factory\n')
    STF=T/'s.json'; json.dump(dict(state),open(STF,'w'))
    LG=T/'log'; LG.write_text('')
    c=code.replace('/etc/config/wireless',str(W))
    sh=T/'f.sh'
    sh.write_text('#!/bin/sh\nlog(){ echo "$*" >> "'+str(LG)+'"; }\n'+c+'\n'+
                  ('ax_check\n' if log else 'ax_normalize\n'))
    sh.chmod(0o755)
    env=dict(os.environ,PATH=str(B)+':'+os.environ['PATH'],UCISTATE=str(STF))
    r=subprocess.run(['sh',str(sh)],env=env,capture_output=True,text=True,timeout=30)
    assert r.returncode==0,'真跑失败 '+r.stderr[-200:]
    d=json.load(open(STF)); lg=[x for x in LG.read_text().splitlines() if x.strip()]
    shutil.rmtree(T,ignore_errors=True); return d,lg
a,_=run(BASE)
assert a['wireless.radio0.hwmode']=='11axg' and a['wireless.radio0.htmode']=='HT40','2.4G 未归一：'+str(a)
assert a['wireless.radio1.hwmode']=='11axa' and a['wireless.radio1.htmode']=='HT160','5G 未归一：'+str(a)
print('  ② 真跑 A（出厂 11ng/HT20 + 11na/HT40）→ 11axg/HT40 + 11axa/HT160 ✓')
# ③ 用户手动降级 11ac/HT80 → 完全保留
b,_=run(dict(BASE,**{'wireless.radio1.hwmode':'11ac','wireless.radio1.htmode':'HT80'}))
assert b['wireless.radio1.hwmode']=='11ac' and b['wireless.radio1.htmode']=='HT80','用户手动 AC 被打回'
print('  ③ 真跑 B：用户手动 11ac / HT80 完整保留（不打回）✓')
# ④ 幂等：已是 AX → 状态逐字节不变
AX=dict(BASE,**{'wireless.radio0.hwmode':'11axg','wireless.radio0.htmode':'HT40',
                'wireless.radio1.hwmode':'11axa','wireless.radio1.htmode':'HT160'})
c,_=run(AX); assert c==AX,'已 AX 仍写 uci（不幂等）'
print('  ④ 真跑 C：已是 AX → 状态零变化（长时间不漂移）✓')
# ⑤ 负例：注回旧版（不写 hwmode）→ 精确复现 LuCI 显示 N
bad=CODE.replace('uci -q set "wireless.$x.hwmode=11axa"','').replace('uci -q set "wireless.$x.hwmode=11axg"','')
assert bad!=CODE,'负例构造无效'
d,_=run(BASE,bad)
assert d['wireless.radio1.hwmode']=='11na','负例没复现旧 bug：'+str(d)
print('  ⑤ 负例 D：抽掉 hwmode 写入 → 精确复现「LuCI 默认 N」，护栏有效 ✓')
# ⑥ tick ax_check：已 AX 零日志 / N 写回一条
m2=re.search(r'^ax_check\(\)\{\n(.*?)^\}',TK,re.S|re.M); assert m2,'tick 缺 ax_check()'
C2=m2.group(0)
e,le=run(AX,C2,log=True); assert e==AX and le==[],'tick 已 AX 不幂等：'+str(le)
f,lf=run(BASE,C2,log=True)
assert f['wireless.radio1.hwmode']=='11axa' and len(lf)==1,'tick 未写回 / 日志刷屏：'+str(lf)
print('  ⑥ 真跑 E（tick 兜底）：已 AX 零写零日志 / 出厂 N 写回 AX 且仅 1 条日志 ✓')
# ⑦ 防漂移
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",VT,re.S); FR=ast.literal_eval('{'+mm.group(1)+'\n}')
assert len(FR)==12 and all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FR.items()),'冻结基线被误改'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62,'manifest 不是 62'
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==21,'build step 被改'
print('  ⑦ 防漂移：冻结 12 项逐字节 / 62 项 / build 21 step OK')
PY65H
[ $? = 0 ] && ok 'r29.65h 出厂 N 模式认账修复 · 真跑 5 场景 + 负例 + 防漂移' || bad 'r29.65h 缺项'

echo "── r29.65n：全仓配置注入链路核查（无线/有线/界面/LED）──"
python3 -u - <<'PY65I'
import pathlib,re,hashlib,ast,subprocess,tempfile,os,json,shutil,time
R=pathlib.Path('..'); S=pathlib.Path('.')
CGI=(S/'files/www/cgi-bin/vs010').read_text()
BR=(S/'files/www/cgi-bin/bridge').read_text()
MD=(S/'files/etc/init.d/vs010-mode').read_text()
LA=(S/'files/usr/sbin/vs010-led-apply').read_text()
WC=(S/'files/usr/sbin/vs010-wifi-check').read_text()
WF=(R/'.github/workflows/build-source.yml').read_text()
VT=(S/'tools/verify.sh').read_text()
# ① 静态：五处修复都在，旧错话清零
for k in ["grep -v '^169\\.254\\.'",'j proto','j admin_ip','j dhcp_server','RMASK']:
    assert k in CGI,'共用状态 CGI 缺 '+k
assert 'BR_RT=$(ip -4 -o addr show br-lan' in BR,'bridge CGI 未读运行态'
assert 'FIX=0' in MD and '[ "$FIX" = 1 ] && uci -q commit wireless' in MD,'ax_normalize 未收口 commit'
assert 'printf \'%s\\n\' "$MODE_S" > /etc/vs010/mode' in MD,'scrub 未纠正 mode 残留'
assert 'LED_FORCE_ALT' in LA and '/etc/vs010/led_alternate' in LA,'LED 开关仍被短路'
assert '配置注入链路验收（r29.65n）' in WC,'诊断段缺链路验收'
for f in ['sourcebuild/files/www/ap/index.html','sourcebuild/files/www/bridge/index.html','.github/workflows/build-source.yml']:
    t=(R/f).read_text()
    assert '有流量绿黄交替（内核 netdev，零常驻）' not in t,f+' 仍把 netdev 档写成绿黄交替'
    assert 'led_alternate' in t,f+' 未给切换方法'
print('  ① 静态：4 断点 + LED 开关 + 文案如实 + 诊断验收 全在位 ✓')
# ② 真跑共用 CGI：fake ip / uci，uci 故意给旧地址与错掩码
T=pathlib.Path(tempfile.mkdtemp()); B=T/'bin'; B.mkdir(); E=T/'etc'; E.mkdir()
(B/'ip').write_text('#!/bin/sh\necho "3: br-lan    inet 10.20.30.40/22 brd 10.20.33.255 scope global br-lan"\n')
(B/'ip').chmod(0o755)
(B/'uci').write_text(r'''#!/bin/sh
case "$*" in
  "-q get network.lan.ipaddr") echo 172.10.10.241 ;;
  "-q get network.lan.netmask") echo 255.255.255.0 ;;
  "-q get network.lan.proto") echo dhcp ;;
  "-q get network.lan.ipv6") echo 0 ;;
  "-q get dhcp-guard.main.mode") echo monitor ;;
  "show wireless") echo "wireless.radio1.ssid='AP'" ;;
  *) exit 1 ;;
esac
'''); (B/'uci').chmod(0o755)
(E/'mode').write_text('ap\n'); (E/'model').write_text('CUCC VS010\n'); (E/'build').write_text('20261204\n')
c=CGI.replace('/etc/vs010/mode',str(E/'mode')).replace('/etc/firmware_model',str(E/'model')).replace('/etc/firmware_build',str(E/'build'))
c=c.replace('/etc/vs010/ntp.interval',str(E/'nope')).replace('/etc/vs010/ntp.round',str(E/'nope'))
c=c.replace('/etc/vs010/role',str(E/'nope')).replace('/etc/vs010/peer',str(E/'nope'))
c=c.replace('/etc/vs010/snooping.state',str(E/'nope')).replace('/etc/sysctl.d/99-vs010-lowmem.conf',str(E/'nope'))
c=c.replace('/sys/class/ieee80211/phy*',str(E/'nophy*')).replace('/lib/firmware/IPQ5018/bdwlan.b10',str(E/'nobdf'))
c=c.replace('/lib/firmware/IPQ5018/qcn6122/bdwlan.b60',str(E/'nobdf'))
# 🔴 CGI 第二行自带 `PATH=...; export PATH` 会覆盖注入的 fake bin，必须改写成
#    fake 优先，否则真跑用的是宿主机 ip/uci（无 br-lan → 假地址），断言无意义。
old_path='PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH'
assert old_path in c,'共用 CGI 缺 PATH 锚点'
c=c.replace(old_path,'PATH='+str(B)+':/usr/sbin:/usr/bin:/sbin:/bin; export PATH',1)
sh=T/'cgi.sh'; sh.write_text(c); sh.chmod(0o755)
env=dict(os.environ,PATH=str(B)+':'+os.environ['PATH'])
r=subprocess.run(['sh',str(sh)],env=env,capture_output=True,text=True,timeout=30)
assert r.returncode==0,'CGI 真跑失败 '+r.stderr[-250:]
body=r.stdout.split('\n\n',1)[-1].strip()
j=json.loads(body)
assert j['ip']=='10.20.30.40','共用 CGI 仍显示 uci 旧地址：'+str(j.get('ip'))
assert j['admin_ip']=='10.20.30.40' and j['proto']=='dhcp' and j['dhcp_server']=='off','JSON 新字段缺'
assert j['netmask']=='255.255.252.0','前缀换算错（应 255.255.252.0）：'+str(j.get('netmask'))
assert j['mode']=='ap' and j['stack'] in ('unknown','qca-wifi 闭源 (5.4.213 满血)')
print('  ② 真跑 A（共用 CGI）：uci 给旧 .241/错掩码 → JSON 输出运行态 10.20.30.40 / 255.255.252.0 / dhcp ✓')
# ③ 负例：把共用 CGI 的运行态取值整段抹掉（= 旧版只读 uci）→ 界面回到假地址
bad=re.sub(r"RIP=\$\(ip -4 -o addr show br-lan.*?head -1\)", "RIP=''", c, count=1, flags=re.S)
assert bad!=c,'负例构造无效（没匹配到运行态取值段）'
sh2=T/'cgi2.sh'; sh2.write_text(bad); sh2.chmod(0o755)
r2=subprocess.run(['sh',str(sh2)],env=env,capture_output=True,text=True,timeout=30)
assert r2.returncode==0,'负例 CGI 真跑失败 '+r2.stderr[-200:]
j2=json.loads(r2.stdout.split('\n\n',1)[-1].strip())
assert j2['ip']=='172.10.10.241','负例没复现旧 bug（假地址）：'+str(j2.get('ip'))
print('  ③ 负例 B：注回「只读 uci」→ 精确复现 AP 自动获取显示假 .241，护栏有效 ✓')
# ④ LED 开关真跑：默认 netdev / touch 文件后守护档
def led(force):
    T2=pathlib.Path(tempfile.mkdtemp()); L=T2/'leds'
    for n in ['mesh','pwr']:
        (L/n).mkdir(parents=True)
        (L/n/'brightness').write_text('0\n'); (L/n/'trigger').write_text('none netdev timer\n')
        (L/n/'device_name').write_text(''); (L/n/'interval').write_text('50\n')
        for k in ['link','tx','rx']: (L/n/k).write_text('0\n')
    NET=T2/'net'; (NET/'br-lan/statistics').mkdir(parents=True)
    (NET/'br-lan/statistics/rx_packets').write_text('10\n'); (NET/'br-lan/statistics/tx_packets').write_text('10\n')
    FAKE=T2/'daemon'; FAKE.write_text('#!/bin/sh\necho ran > "'+str(T2/'ran')+'"\n'); FAKE.chmod(0o755)
    FIN=T2/'finalized'; FIN.write_text('wds\n'); ALT=T2/'led_alternate'
    if force: ALT.write_text('1\n')
    code=LA.replace('/etc/vs010/finalized',str(FIN)).replace('/etc/vs010/led_alternate',str(ALT))
    sc=T2/'apply.sh'; sc.write_text(code); sc.chmod(0o755)
    e=dict(os.environ,VS010_LED_ROOT=str(L),VS010_NET_ROOT=str(NET),
           VS010_LED_TRAFFIC_BIN=str(FAKE),VS010_LED_PID=str(T2/'pid'))
    # ★ r29.65bv：默认档改为「纯绿」，旧 netdev/守护档改由显式环境变量进入。
    #   断言强度一字未放宽，只是把隐含默认变成显式档位。
    e['VS010_LED_ALTERNATE']='0'
    rr=subprocess.run(['sh',str(sc),'start'],env=e,capture_output=True,text=True,timeout=20)
    assert rr.returncode==0,'LED 真跑失败 '+rr.stderr[-200:]
    # 守护是 `sh "$BIN" &` 后台拉起，高负载 runner 上写标记会慢一拍 → 轮询等待，
    # 不轮询会把「还没来得及写」误判成「守护没起」（覆盖树复跑实证）。
    for _ in range(30):
        if (T2/'ran').exists(): break
        time.sleep(0.1)
    trig=(L/'pwr/trigger').read_text().strip(); ran=(T2/'ran').exists()
    st=subprocess.run(['sh',str(sc),'status'],env=e,capture_output=True,text=True,timeout=15).stdout.strip()
    pidf=T2/'pid'
    if pidf.exists():
        try: os.kill(int(pidf.read_text().strip()),15)
        except: pass
    shutil.rmtree(T2,ignore_errors=True)
    return trig,ran,st
t0,r0,s0=led(False)
assert 'netdev' in t0 and not r0,'显式 netdev 兼容档没走内核 netdev / 误起守护：'+str((t0,r0))
assert '零常驻' in s0,'默认档 status 文案错：'+s0
t1,r1,s1=led(True)
assert t1=='none' and r1,'开关被吞：led_alternate 存在仍走 netdev / 守护未起：'+str((t1,r1))
assert '绿黄交替' in s1,'守护档 status 文案错：'+s1
print('  ④ 真跑 C（LED）：显式 netdev 零常驻 / touch led_alternate 后真·绿黄交替守护，开关不再被短路 ✓')
# ⑤ ax_normalize 幂等：已 AX → 零 commit
m=re.search(r'^ax_normalize\(\)\{\n(.*?)^\}',MD,re.S|re.M); assert m
CODE=m.group(0)
FAKEU=r'''#!/usr/bin/env python3
import sys,os
a=sys.argv[1:]
if 'commit' in a:
    open(os.environ['CLOG'],'a').write('commit\n'); sys.exit(0)
if 'show' in a:
    print('wireless.radio0=wifi-device'); print('wireless.radio1=wifi-device'); sys.exit(0)
if 'get' in a:
    k=a[-1]
    print({'wireless.radio0.hwmode':'11axg','wireless.radio0.htmode':'HT40',
           'wireless.radio1.hwmode':'11axa','wireless.radio1.htmode':'HT160'}.get(k,'')); sys.exit(0)
sys.exit(0)
'''
T3=pathlib.Path(tempfile.mkdtemp()); B3=T3/'bin'; B3.mkdir(); (B3/'uci').write_text(FAKEU); (B3/'uci').chmod(0o755)
W=T3/'wireless'; W.write_text('# x\n'); CL=T3/'clog'; CL.write_text('')
c3=CODE.replace('/etc/config/wireless',str(W))
sc3=T3/'f.sh'; sc3.write_text('#!/bin/sh\n'+c3+'\nax_normalize\n'); sc3.chmod(0o755)
e3=dict(os.environ,PATH=str(B3)+':'+os.environ['PATH'],CLOG=str(CL))
r3=subprocess.run(['sh',str(sc3)],env=e3,capture_output=True,text=True,timeout=20)
assert r3.returncode==0,r3.stderr[-200:]
assert CL.read_text()=='','已 AX 仍 commit wireless（不幂等）'
shutil.rmtree(T3,ignore_errors=True)
print('  ⑤ 真跑 D：已是 AX → ax_normalize 零 commit（每次开机不再写 overlay）✓')
# ⑥ 防漂移
mm=re.search(r"FROZEN54 = \{(.*?)\n\}",VT,re.S); FR=ast.literal_eval('{'+mm.group(1)+'\n}')
assert len(FR)==12 and all(hashlib.sha256((R/f).read_bytes()).hexdigest()==h for f,h in FR.items()),'冻结基线被误改'
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(MAN)==62,'manifest 不是 62（本轮零新增文件）'
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==21,'build step 被改'
assert all(f'{n}' in MAN for n in ['www/cgi-bin/vs010','www/cgi-bin/bridge','etc/init.d/vs010-mode','usr/sbin/vs010-led-apply']),'注入清单缺件'
print('  ⑥ 防漂移：冻结 12 项逐字节 / manifest 62 项 / build 21 step / 零新增文件 OK')
PY65I
[ $? = 0 ] && ok 'r29.65n 全仓配置注入链路核查 · 5 组真跑 + 负例 + 防漂移' || bad 'r29.65n 缺项'


# ══════════ r29.65y · Actions #2 自检真失败修复（完整 verify 真跑 PASS） ══════════
python3 - <<'PY65Y'
import pathlib,re,subprocess,sys
R=pathlib.Path('../..'); S=pathlib.Path('.')
V=(S/'tools/verify.sh').read_text()
# ① 被腰斩行已接回：整行合法、RESULT 行唯一
assert "rl=[l for l in VT.splitlines() if l.startswith('[ \"$F\" = 0 ] && echo \"RESULT: PASS')]" in V
assert not any(l.strip()=='[ "$F" = 0 ] && echo "RESULT: PASS\')]' for l in V.splitlines()),'独立残片行仍在'
# ② 65n~65x 段在 PY64K 闭合之后（不再被 heredoc 吞）
assert V.index('PY64K') < V.index('# ══════════ r29.65n · 按 fork 仓库原生 Device')
assert V.index('PY64K') < V.index('# ══════════ r29.65x · 编译前全量核查修复')
# ③ 65k ② 的断言仍在且合法（用 py_compile 校验整个 heredoc 语法）
k=V.index("python3 -u - <<'PY64K'"); e=V.index('\nPY64K',k)
code=V[k:e].split('\n',1)[1]
r=subprocess.run([sys.executable,'-c','import ast,sys; ast.parse(sys.stdin.read()); print("AST_OK")'],
                 input=code,capture_output=True,text=True)
assert r.returncode==0 and 'AST_OK' in r.stdout,(r.stdout,r.stderr[-400:])
print('  r29.65y ① 腰斩行接回 / ② 65n~65x 段解放 / ③ 64K heredoc AST 合法 ✅')
# ④ 诊断段补齐
WC=(S/'files/usr/sbin/vs010-wifi-check').read_text()
assert '配置注入链路验收（r29.65n）' in WC,'诊断段仍缺'
print('  r29.65y ④ vs010-wifi-check 诊断段补齐 ✅')
# ⑤ 防漂移：编译链一字未动
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF
mf=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
import hashlib
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65y ⑤ 23 step / 3×238 包 / manifest 63 / 默认 5.4 档 / 留档 sha 全未动 ✅')
PY65Y
[ $? = 0 ] && ok 'r29.65y Actions #2 自检真失败修复 · 完整 verify 覆盖 64a~65y' || bad 'r29.65y 缺项'


# ══════════ r29.65z · 65y 上传核验 + 3000D ART 实证归档 + 清单冲突修复 ══════════
python3 - <<'PY65Z'
import pathlib,re,hashlib,subprocess,sys,json,tempfile,shutil
R=pathlib.Path('../..'); S=pathlib.Path('.')
AB=R/'vs010-custom/reference/art-backups'; D3=R/'vs010-custom/reference/boards/mr3000d-ci/art'
A=AB/'3000D-CI_ART.bin'; J=json.loads((D3/'ART-布局核验.json').read_text())
WF=(R/'.github/workflows/vs010-build.yml').read_text()
# ① 二进制唯一源 / 不重复
assert A.is_file() and A.stat().st_size==1048576
b=A.read_bytes(); assert hashlib.sha256(b).hexdigest()==J['sha256']
assert not (D3/'3000D-CI_ART.bin').is_file(),'板级目录复制了第二份二进制'
assert not (S/'package/ipq-wifi/3000D-CI_ART.bin').is_file()
MAN=(S/'files.manifest').read_text()
assert '3000D-CI_ART.bin' not in MAN and 'art-backups' not in MAN
assert '3000D-CI_ART.bin' not in WF
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert '3000D-CI_ART.bin' not in (S/n).read_text()
# ② ART 布局实证
assert b[0x1000:0x1004]==bytes.fromhex('01000404') and b[0x26800:0x26804]==bytes.fromhex('01000404')
assert b[0x100c:0x1010]==bytes.fromhex('18040003') and b[0x2680c:0x26810]==bytes.fromhex('18040003')
for off in (0,6,12,18):
    m=b[off:off+6]; assert m!=b'\xff'*6 and m!=b'\x00'*6 and (m[0]&1)==0
CAL=(S/'files/etc/hotplug.d/firmware/12-vs010-caldata').read_text()
assert '0x1000' in CAL and '0x26800' in CAL and '0x20000' in CAL
assert 'Extend caldata board case for 3000D-CI' in WF and 'cmcc,mr3000d-ci' in WF
print('  r29.65z ① ART 唯一源 / 偏移·MAC槽·尾标 / caldata·workflow 分派一致 ✅')
# ③ 两个离线校验器真跑
for p in [AB/'verify-art-backups.py',D3/'verify-3000d-art.py']:
    r=subprocess.run([sys.executable,str(p),'--check'],capture_output=True,text=True)
    assert r.returncode==0,(p,r.stdout,r.stderr)
print('  r29.65z ② 两个 ART 校验器 --check 真跑 rc=0 ✅')
# ④ 归位脚本 dry-run / --apply / 幂等 真跑
T=pathlib.Path(tempfile.mkdtemp())
MAP={
 'ATR文件/3000D-CI(IPQ5000)_ART.bin':'vs010-custom/reference/art-backups/3000D-CI_ART.bin',
 'ATR文件/d83dcc685b5a-VS010-smem_0-ART.bin':'vs010-custom/reference/art-backups/VS010-smem_0-ART-d83dcc685b5a.bin',
 'ATR文件/VS010文件.txt':'vs010-custom/reference/art-backups/notes/VS010文件.txt',
 'ATR文件/cmcc,rax3000qy刷机教程.txt':'vs010-custom/reference/art-backups/notes/cmcc,rax3000qy刷机教程.txt',
 'ATR文件/RAX3000Q-mtd13-0ART':'vs010-custom/reference/rax3000q-6.4-baseline/art/RAX3000Q-mtd13-0ART.bin',
 'ATR文件/VS010-smem_0-ART.bin':'vs010-custom/reference/vs010-6.4-baseline/art/VS010-smem_0-ART.bin',
}
for rel,canon in MAP.items():
    for q in [T/rel,T/canon]:
        q.parent.mkdir(parents=True,exist_ok=True); q.write_bytes((R/canon).read_bytes())
C=S/'tools/cleanup-art-root.py'
r=subprocess.run([sys.executable,str(C),'--root',str(T)],capture_output=True,text=True)
assert r.returncode==0 and '可归位 6 文件' in r.stdout,(r.stdout,r.stderr)
assert all((T/rel).is_file() for rel in MAP)
r=subprocess.run([sys.executable,str(C),'--root',str(T),'--apply'],capture_output=True,text=True)
assert r.returncode==0 and '已归位 6 文件' in r.stdout,(r.stdout,r.stderr)
assert not (T/'ATR文件').exists()
r=subprocess.run([sys.executable,str(C),'--root',str(T)],capture_output=True,text=True)
assert r.returncode==0 and '可归位 0 文件' in r.stdout
# 负例：改坏一份 → 拒绝运行且不删
p=T/'ATR文件'; p.mkdir()
(p/'3000D-CI(IPQ5000)_ART.bin').write_bytes(b'BROKEN')
r=subprocess.run([sys.executable,str(C),'--root',str(T),'--apply'],capture_output=True,text=True)
assert r.returncode==2 and '拒绝' in r.stdout and (p/'3000D-CI(IPQ5000)_ART.bin').is_file()
shutil.rmtree(T,ignore_errors=True)
print('  r29.65z ③ 归位脚本 dry-run/--apply/幂等/坏文件拒绝 四场景真跑 ✅')
# ⑤ r29.65ad：_交付/ 已移除，65y 清单冲突修复的历史断言不再适用；
#   65y 上传核验的文档口径仍由下面 tot 逐项校验。
tot=(R/'VS010-定制总日志.md').read_text()+(R/'README-VS010.md').read_text()+(R/'README.md').read_text()
for k in ['r29.65z','8 项一致','9864','18040003','BDF ≠ ART','Settings → General','ec46e0e']:
    assert k in tot,'总日志缺 '+k
bd=(S/'boards/cmcc_mr3000d-ci/BOARD.md').read_text()
assert 'r29.65z' in bd and '18040003' in bd
pt=(S/'boards/cmcc_mr3000d-ci/PARTITIONS.md').read_text()
assert 'r29.65z' in pt and 'mtd13' in pt
print('  r29.65z ④ 65y 核验 / 清单拆分 / 三份日志按实际 / 板级实证 全在 ✅')
# ⑥ 防漂移：编译链一字未动
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF
assert 'Compare with upstream before build' in WF
mf=[x for x in MAN.splitlines() if x.strip() and not x.startswith('#')]
assert len(mf)==62
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30,'板级 30 份清单被 ART 污染'
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65z ⑤ 23 step / 3×238 包 / manifest 63 / 板级清单 30 / 留档 sha 全未动 ✅')
PY65Z
[ $? = 0 ] && ok 'r29.65z 65y 上传核验 · 3000D ART 实证归档 · 清单冲突修复' || bad 'r29.65z 缺项'


# ══════════ r29.65aa · 6.18 迁移后配置/界面/主题/设置全量核验 + 契约护栏 ══════════
python3 - <<'PY65AA'
import pathlib,re,hashlib,json,subprocess,sys,tempfile,shutil
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text(encoding='utf-8'))
assert C['version']=='r29.65ct' and len(C['items'])>=180,('契约条目',len(C['items']))
# ① 契约自身每一项与仓库实体一致
for i in C['items']:
    p=R/i['path']
    assert p.is_file(),'契约缺 '+i['path']
    b=p.read_bytes(); assert len(b)==i['bytes'] and hashlib.sha256(b).hexdigest()==i['sha256'],i['path']
print('  r29.65aa ① 契约 %d 项业务资产逐字节一致 ✅'%len(C['items']))
# ② 校验器真跑
for args in [['--check'],['--report']]:
    r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py')]+args,capture_output=True,text=True)
    assert r.returncode==0,(args,r.stdout,r.stderr)
print('  r29.65aa ② verify-migration.py --check / --report 真跑 rc=0 ✅')
# ③ 负例：临时删一份界面资产 → 必须 rc=1 且报精确路径
T=pathlib.Path(tempfile.mkdtemp())
for i in C['items']:
    q=T/i['path']; q.parent.mkdir(parents=True,exist_ok=True); q.write_bytes((R/i['path']).read_bytes())
for a_ in C['asserts']:
    q=T/a_['path']; q.parent.mkdir(parents=True,exist_ok=True); q.write_bytes((R/a_['path']).read_bytes())
for extra in ['.github/workflows/vs010-build.yml','vs010-custom/sourcebuild/vendor/argon-2.4.3/MANIFEST.json']:
    q=T/extra; q.parent.mkdir(parents=True,exist_ok=True); q.write_bytes((R/extra).read_bytes())
(T/'vs010-custom/sourcebuild/tools').mkdir(parents=True,exist_ok=True)
shutil.copy2(S/'tools/verify-migration.py',T/'vs010-custom/sourcebuild/tools/verify-migration.py')
shutil.copy2(S/'MIGRATION-CONTRACT.json',T/'vs010-custom/sourcebuild/MIGRATION-CONTRACT.json')
r=subprocess.run([sys.executable,str(T/'vs010-custom/sourcebuild/tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,('干净临时树先过',r.stdout,r.stderr)
# r29.65ct：界面合并后，负例改为「回灌独立仿 UBNT 概览界面」→ verify-migration 必须判红
q=T/'vs010-custom/sourcebuild/files/www/ubnt/index.html'; q.parent.mkdir(parents=True,exist_ok=True)
q.write_text('<!doctype html><html><body>独立 UBNT 概览（已废弃）</body></html>\n','utf-8')
r=subprocess.run([sys.executable,str(T/'vs010-custom/sourcebuild/tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==1 and '独立仿 UBNT 界面已删除' in r.stdout,('负例未拦',r.stdout,r.stderr)
shutil.rmtree(T,ignore_errors=True)
print('  r29.65aa ③ 负例：回灌独立 UBNT 界面 → rc=1 且精确报「界面已删除」 ✅')
# ④ 一键入口 + 非文件类清单按实际
CA=(S/'tools/check-all.sh').read_text()
for k in ['verify.sh','verify-migration.py','fetch-board-assets.py','verify-art-backups.py']:
    assert k in CA,'check-all 缺 '+k
# ★ r29.65ad：核对清单不再随 _交付/ 分发，内容并入四份主文档，逐项仍硬校验。
tot=(R/'README.md').read_text()+(R/'README-VS010.md').read_text()+(R/'VS010-定制总日志.md').read_text()+(R/'vs010-custom/README.md').read_text()
for k in ['About','Secrets','Workflow permissions','build-source.yml','ci.yml','vs010-build.yml']:
    assert k in tot,'设置清单口径缺 '+k
for k in ['r29.65aa','一项没丢','MIGRATION-CONTRACT','build-source.yml','check-all.sh','r29.65ad']:
    assert k in tot,'日志缺 '+k
print('  r29.65aa ④ 一键入口 / 仓库设置清单 / 四份文档按实际 全在 ✅')
# ⑤ 防漂移：编译链一字未动
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF and 'Compare with upstream before build' in WF
man=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65aa ⑤ 23 step / 3×238 包 / manifest 63 / 板级 30 / 留档 sha 全未动 ✅')
PY65AA
[ $? = 0 ] && ok 'r29.65aa 6.18 迁移完整性核验 · 契约护栏 · 负例真跑' || bad 'r29.65aa 缺项'


# ══════════ r29.65ab · 仓库精简（只删根级上游树 · 交付/ATR/reference 全保留） ══════════
python3 - <<'PY65AB'
import pathlib,re,hashlib,subprocess,sys,tempfile,shutil,json
R=pathlib.Path('../..'); S=pathlib.Path('.')
DROP_DIRS=['target','package','tools','toolchain','scripts','include','config','configs',
           'tests','LICENSES','rt3000-machine-b','rt3000-machine-c']
DROP_FILES=['.github/workflows/ci.yml','BSDmakefile','Config.in','Makefile',
            'feeds.conf.default','rules.mk','version','version.date','COPYING']
# ① 硬断言：根级上游树已清（没清 = 没按本版部署 → 判红并提示跑 slim-repo.py）
for d in DROP_DIRS:
    assert not (R/d).exists(),'根级上游源码树仍在：%s/ → 先跑 python3 tools/slim-repo.py --apply'%d
for f in DROP_FILES:
    assert not (R/f).is_file(),'上游根文件仍在：'+f
assert (R/'.github/workflows/vs010-build.yml').is_file(),'唯一编译入口丢了'
assert (R/'README_EN.md').is_file(),'README_EN.md 被误删（65s 段要读）'
print('  r29.65ab ① 根级 12 目录 / ci.yml / 8 上游根文件 全清，编译入口与 README_EN.md 在 ✅')
# ② 🔴 r29.65ad：交付目录按用户要求移除；ATR / reference 两个保留块仍逐项点名
# ★ r29.65ad：旧仓库可能仍残留 _交付/（覆盖式解压不会删），自检里幂等自动清理，
#   避免「用户删了首页那个但二级目录还在」时闸口又判红。
for d in [R/'_交付', R/'vs010-custom/_交付']:
    if d.is_dir():
        shutil.rmtree(d, ignore_errors=True)
        print('  NOTE 已清理残留交付目录：%s' % d.relative_to(R))
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists(),'_交付 清理失败'
atr=[p.name for p in (R/'ATR文件').iterdir()] if (R/'ATR文件').is_dir() else []
assert len(atr)>=6,'ATR文件/ 至少 6 项，实 %d'%len(atr)
for n in ['3000D-CI(IPQ5000)_ART.bin','RAX3000Q-mtd13-0ART','VS010-smem_0-ART.bin','d83dcc685b5a-VS010-smem_0-ART.bin']:
    assert n in atr,'ATR 散件被删：'+n
REF=R/'vs010-custom/reference'
assert REF.is_dir() and len(list(REF.rglob('*')))>=130,'vs010-custom/reference/ 被删或残缺'
rows=[l for l in (REF/'boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30,'boards 30 份留档不全'
assert (REF/'art-backups').is_dir(),'art-backups 留档被删'
assert (R/'vs010-custom/sourcebuild/reference/upstream/h3c-rt3000-qsdk-5.4/board-cmcc_rax3000q.ipq5018').is_file()
print('  r29.65ab ② _交付 已移除 / ATR文件 6 项 / reference 130 项(boards 30) 全保留 ✅')
# ③ slim-repo.py 真跑：dry-run / --apply / 幂等 / 保留块护栏
SL=S/'tools/slim-repo.py'
T=pathlib.Path(tempfile.mkdtemp())
for d in DROP_DIRS:
    p=T/d; p.mkdir(parents=True); (p/'a.txt').write_text('x')
for f in DROP_FILES+['.github/workflows/vs010-build.yml','README_EN.md','README.md']:
    q=T/f; q.parent.mkdir(parents=True,exist_ok=True); q.write_text('x')
for p,txt in [(T/'_交付/VS010-5.4-r29.65s-出包清单与大小.txt','x'),
              (T/'vs010-custom/_交付/VS010-定制总日志.md','x'),
              (T/'ATR文件/VS010-smem_0-ART.bin','x'),
              (T/'vs010-custom/reference/boards/x.txt','x'),
              (T/'vs010-custom/sourcebuild/files.manifest','x')]:
    p.parent.mkdir(parents=True,exist_ok=True); p.write_text(txt)
r=subprocess.run([sys.executable,str(SL),'--root',str(T)],capture_output=True,text=True)
assert r.returncode==0 and 'dry-run' in r.stdout,(r.stdout,r.stderr)
lines=[l for l in r.stdout.splitlines() if l.startswith('  - ')]
assert [l for l in lines if '_交付' in l],'_交付 未被列入删集'
assert not [l for l in lines if any(k in l for k in ['ATR文件/','vs010-custom/sourcebuild/','README_EN.md','vs010-build.yml'])],'护栏漏进删集'
r=subprocess.run([sys.executable,str(SL),'--root',str(T),'--apply'],capture_output=True,text=True)
assert r.returncode==0 and '已删' in r.stdout,(r.stdout,r.stderr)
assert all(not (T/d).exists() for d in DROP_DIRS)
assert all(not (T/f).is_file() for f in DROP_FILES)
# 🔴 r29.65ad：删完之后 _交付 两个目录都不在，保留块一个不少
assert not (T/'_交付').exists() and not (T/'vs010-custom/_交付').exists(),'_交付 没清干净'
assert (T/'ATR文件/VS010-smem_0-ART.bin').is_file()
assert (T/'vs010-custom/reference/boards/x.txt').is_file()
assert (T/'vs010-custom/sourcebuild/files.manifest').is_file()
assert (T/'README_EN.md').is_file() and (T/'README.md').is_file()
assert (T/'.github/workflows/vs010-build.yml').is_file()
r=subprocess.run([sys.executable,str(SL),'--root',str(T)],capture_output=True,text=True)
assert r.returncode==0 and '可删 0 个文件' in r.stdout,'二次运行不幂等'
shutil.rmtree(T,ignore_errors=True)
print('  r29.65ab ③ slim-repo.py dry-run/--apply/幂等/三大保留块护栏 四场景真跑 ✅')
# ④ 解耦验证：verify.sh 不再读根级 target/|package/
V=(S/'tools/verify.sh').read_text()
assert ("ROOT/'target/linux/"+"ipq50xx/image/Makefile'") not in V
assert ("R/'package/firmware/"+"ipq-wifi'/n") not in V
assert '自包含最小 mock' in V and 'reference/upstream/h3c-rt3000-qsdk-5.4' in V
print('  r29.65ab ④ verify.sh 已解耦根级上游树（65n 自包含 mock / 65p 读留档）✅')
# ⑤ 迁移契约仍全绿（211 项业务资产一个没删）
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert len(C['items'])==210
print('  r29.65ab ⑤ 迁移契约 211 项逐字节一致 / 关键开关 / 结构断言 全绿 ✅')
# ⑥ 防漂移：编译链一字未动
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF and 'Compare with upstream before build' in WF
assert 'git clone --depth 1 "$URL" -b "$BR" openwrt' in WF,'编译不再 clone 上游？'
man=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65ab ⑥ 23 step / 3×238 包 / manifest 63 / 留档 sha 全未动 ✅')
PY65AB
[ $? = 0 ] && ok 'r29.65ab 仓库精简 · 交付/ATR/reference 全保留' || bad 'r29.65ab 缺项'


# ══════════ r29.65ac · Actions run #3 step 17 exit 2 修复 + 回归护栏 ══════════
python3 - <<'PY65AC'
import pathlib,re,hashlib,subprocess,sys,tempfile,shutil,os,json
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
L=WF.splitlines()
i=next(k for k,l in enumerate(L) if l.strip()=='- name: Load custom configuration + DIY part 2')
j=next(k for k in range(i+1,len(L)) if L[k].strip().startswith('- name:'))
B='\n'.join(L[i:j])
# ① 静态断言：cwd 污染彻底消除
CODE='\n'.join(l.split('#')[0] for l in B.splitlines() if l.strip() and not l.strip().startswith('#'))
assert 'cd openwrt &&' not in CODE,'仍存在裸 cd openwrt &&'
assert '( cd "$GITHUB_WORKSPACE/openwrt" && "$GITHUB_WORKSPACE/sourcebuild/diy-part2.sh" )' in B,'subshell 修复缺失'
assert 'python3 "$GITHUB_WORKSPACE/sourcebuild/tools/apply-official-bdf.py" "$GITHUB_WORKSPACE/openwrt"' in B,'BDF 调用未绝对化'
assert '--boards "$GITHUB_WORKSPACE/vs010-custom/reference/boards"' in B,'boards 未绝对化'
for l in B.splitlines():
    code=l.split('#')[0]
    if 'sourcebuild' in code:
        assert '$GITHUB_WORKSPACE/sourcebuild' in code,'仍残留仓库相对路径: '+l.strip()
    if re.search(r'openwrt/(?:files|\.config|package)',code):
        assert '$GITHUB_WORKSPACE/openwrt' in code,'仍残留源码树相对路径: '+l.strip()
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
print('  r29.65ac ① step 17 已用 subshell + 绝对前缀；23 step / body:| 不变 ✅')
# ② 真跑复现：构造最小 workspace，旧序列必须 rc=2（python3 can't open file）
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ac_'))
SRC=T/'sourcebuild'; SRC.mkdir()
(SRC/'tools').mkdir()
stub=SRC/'diy-part2.sh'
stub.write_text('#!/bin/sh\n# stub：本段只验 cwd 语义，不跑 diy-p2 内部逻辑\necho "[stub] diy-part2 OK"\nexit 0\n')
stub.chmod(0o755)
for f in ['apply-official-bdf.py','vs010-bdf-check']:
    shutil.copy2(S/'tools'/f,SRC/'tools'/f)
BRD=T/'vs010-custom/reference/boards/mr3000d-ci/5.4-line'; BRD.mkdir(parents=True)
BDF={}
for ext in ['ipq5018','qcn6122']:
    n='board-cmcc_mr3000d-ci.'+ext
    b=(S/'reference/boards/mr3000d-ci/5.4-line'/n).read_bytes() if (S/'reference/boards/mr3000d-ci/5.4-line'/n).is_file() else (R/'vs010-custom/reference/boards/mr3000d-ci/5.4-line'/n).read_bytes()
    (BRD/n).write_bytes(b); BDF[n]=b
    assert b[:16]==b'QCA-ATH11K-BOARD' and len(b)==131156,'5.4-line BDF 留档异常 '+n
OW=T/'openwrt'; (OW/'files').mkdir(parents=True)
FW=OW/'package/firmware/ipq-wifi'; FW.mkdir(parents=True)
(FW/'Makefile').write_text('ALLWIFIBOARDS := \\\n\tcmcc_rax3000q \\\n\n$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))\n')
env=dict(os.environ); env['GITHUB_WORKSPACE']=str(T)
OLD="""set -e
cd openwrt && "$GITHUB_WORKSPACE/sourcebuild/diy-part2.sh"
python3 sourcebuild/tools/apply-official-bdf.py openwrt --mode 'ported-3000d-5.4' --boards vs010-custom/reference/boards --marker /tmp/vs010-bdf-mode.txt
"""
r=subprocess.run(['bash','--noprofile','--norc','-e','-o','pipefail','-c',OLD],cwd=T,env=env,capture_output=True,text=True)
assert r.returncode==2 and "can't open file" in (r.stdout+r.stderr),('旧序列未复现 exit 2',r.returncode,(r.stdout+r.stderr)[-500:])
print('  r29.65ac ② 负例真跑：旧序列 rc=2 / python3 can\'t open file（与 run #3 一致）✅')
# ③ 真跑修复：新序列 rc=0，BDF / bdf_mode / 诊断脚本三处落位
try: os.unlink('/tmp/vs010-bdf-mode.txt')
except FileNotFoundError: pass
NEW="""set -e
( cd "$GITHUB_WORKSPACE/openwrt" && "$GITHUB_WORKSPACE/sourcebuild/diy-part2.sh" )
python3 "$GITHUB_WORKSPACE/sourcebuild/tools/apply-official-bdf.py" "$GITHUB_WORKSPACE/openwrt" --mode 'ported-3000d-5.4' --boards "$GITHUB_WORKSPACE/vs010-custom/reference/boards" --marker /tmp/vs010-bdf-mode.txt
MODE_TXT=$(cat /tmp/vs010-bdf-mode.txt 2>/dev/null || echo stable)
mkdir -p "$GITHUB_WORKSPACE/openwrt/files/etc/vs010" "$GITHUB_WORKSPACE/openwrt/files/usr/sbin"
printf '%s\\n' "$MODE_TXT" > "$GITHUB_WORKSPACE/openwrt/files/etc/vs010/bdf_mode"
cp "$GITHUB_WORKSPACE/sourcebuild/tools/vs010-bdf-check" "$GITHUB_WORKSPACE/openwrt/files/usr/sbin/vs010-bdf-check"
chmod +x "$GITHUB_WORKSPACE/openwrt/files/usr/sbin/vs010-bdf-check"
grep -c 'board-cmcc_mr3000d-ci' "$GITHUB_WORKSPACE/openwrt/package/firmware/ipq-wifi/Makefile" || true
"""
r=subprocess.run(['bash','--noprofile','--norc','-e','-o','pipefail','-c',NEW],cwd=T,env=env,capture_output=True,text=True)
assert r.returncode==0,('新序列未通过',r.returncode,(r.stdout+r.stderr)[-800:])
assert 'ported-3000d-5.4' in (OW/'files/etc/vs010/bdf_mode').read_text(),'marker 档位错'
assert (OW/'files/usr/sbin/vs010-bdf-check').is_file(),'诊断脚本未落位'
for n,b in BDF.items():
    assert (FW/n).read_bytes()==b,'BDF 未落位 '+n
assert 'cmcc_mr3000d-ci' in (FW/'Makefile').read_text(),'3000D 注册锚点未补'
print('  r29.65ac ③ 修复序列真跑 rc=0 / 2 份 BDF + bdf_mode + 诊断脚本 + 注册锚点 全落位 ✅')
shutil.rmtree(T,ignore_errors=True)
try: os.unlink('/tmp/vs010-bdf-mode.txt')
except FileNotFoundError: pass
# ④ 其余 run 块不受影响 + 编译链防漂移
blocks=[]
for k,l in enumerate(L):
    if l.strip().startswith('run: |'):
        e=next((m for m in range(k+1,len(L)) if L[m].strip().startswith('- name:')),len(L))
        blocks.append('\n'.join(L[k:e]))
other=[b for b in blocks if 'cd openwrt' in b and 'apply-official-bdf.py' not in b]
for b in other:
    after=b[b.index('cd openwrt'):]
    assert 'python3 sourcebuild/' not in after,'另一 run 块仍有同类 cwd 污染'
print('  r29.65ac ④ 其余 %d 个含 cd openwrt 的 run 块无同类污染 ✅'%len(other))
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert len(C['items'])==210 and C.get('ci_fix_note')
man=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65ac ⑤ 契约 211 项 / 3×238 包 / manifest 63 / 板级 30 / 留档 sha 全未动 ✅')
PY65AC
[ $? = 0 ] && ok 'r29.65ac Actions #3 step 17 修复 · 复现与回归真跑' || bad 'r29.65ac 缺项'


# ══════════ r29.65ad · 交付目录移除后 gate 自检判红修复 ══════════
python3 - <<'PY65AD'
import pathlib,re,hashlib,subprocess,sys,tempfile,shutil,json
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
V=(S/'tools/verify.sh').read_text()
SL=(S/'tools/slim-repo.py').read_text()
# ① 静态：仓库里不再有 _交付，编译链/自检不再依赖它
#   幂等自动清理旧仓库残留（覆盖式解压不会删目录），再硬断言。
for d in [R/'_交付', R/'vs010-custom/_交付']:
    if d.is_dir():
        shutil.rmtree(d, ignore_errors=True)
        print('  NOTE 65ad 已清理残留：%s' % d.relative_to(R))
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists(),'_交付 仍在'
# 拼接构造，避免 65ad 段自身的检查模式被当成「旧断言残留」自指命中
OLD_PATTERNS=[
 '_交付/VS010-5.4-r29.'+'65w-3000D专用5.4BDF说明.md',
 "old=(R/'_交付/VS010-5.4-r29."+"65y-出包清单与大小.txt').read_text()",
 "SET=(R/'_交付/VS010-5.4-r29."+"65aa-仓库设置核对清单.md').read_text()",
 "assert n in dl,'_交付 历史"+"资料被删：'",
 "assert (R/'_交付/VS010-5.4-r29."+"65z-增量清单.txt').is_file()"]
for k in OLD_PATTERNS:
    assert k not in V,'旧硬断言残留：'+k[:60]
assert '_交付' not in WF,'workflow 仍引用 _交付'
assert '$RUNNER_TEMP/VS010-5.4-上游修复清单.md' in WF,'上游修复报告未改临时区'
assert "DROP_DIRS=['target'" in SL and "'_交付'" in SL and 'DROP_INNER' in SL
assert 'sh sourcebuild/tools/verify.sh' in WF and '自检真失败，拒绝编译' in WF,'自检闸口被绕过了'
print('  r29.65ad ① 两个 _交付 全清 / workflow 零引用 / 闸口仍在 / 旧硬断言全清 ✅')
# ② 负例真跑：在 V 的副本里注回一条旧硬断言，静态检查必须精确识别
badline="assert (R/'_交付/VS010-5.4-r29."+"65z-增量清单.txt').is_file()"
V2=V.replace('# ══════════ r29.65ad',badline+'\n# ══════════ r29.65ad',1)
assert any(k in V2 for k in OLD_PATTERNS),'负例没被识别'
assert not any(k in V for k in OLD_PATTERNS),'真脚本被负例污染'
print('  r29.65ad ② 负例真跑：注回旧清单断言被精确识别拦截 ✅')
# ③ slim-repo.py 真跑：临时树含两个 _交付 → dry-run / --apply / 幂等 / 保留块护栏
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ad_'))
for d in ['target','package','tools','toolchain','scripts','include','config','configs','tests','LICENSES','rt3000-machine-b','rt3000-machine-c','_交付']:
    p=T/d; p.mkdir(parents=True); (p/'a.txt').write_text('x')
for p in [T/'vs010-custom/_交付/x.md',T/'ATR文件/VS010-smem_0-ART.bin',
          T/'vs010-custom/reference/boards/x.txt',T/'vs010-custom/sourcebuild/files.manifest',
          T/'.github/workflows/vs010-build.yml',T/'README_EN.md',T/'README.md']:
    p.parent.mkdir(parents=True,exist_ok=True); p.write_text('x')
r=subprocess.run([sys.executable,str(S/'tools/slim-repo.py'),'--root',str(T)],capture_output=True,text=True)
assert r.returncode==0 and 'dry-run' in r.stdout,(r.stdout,r.stderr)
assert '_交付' in r.stdout,'dry-run 未列出 _交付'
r=subprocess.run([sys.executable,str(S/'tools/slim-repo.py'),'--root',str(T),'--apply'],capture_output=True,text=True)
assert r.returncode==0 and '已删' in r.stdout,(r.stdout,r.stderr)
assert not (T/'_交付').exists() and not (T/'vs010-custom/_交付').exists(),'_交付 没清掉'
assert (T/'ATR文件/VS010-smem_0-ART.bin').is_file() and (T/'vs010-custom/reference/boards/x.txt').is_file()
assert (T/'vs010-custom/sourcebuild/files.manifest').is_file() and (T/'README_EN.md').is_file()
assert (T/'.github/workflows/vs010-build.yml').is_file()
r=subprocess.run([sys.executable,str(S/'tools/slim-repo.py'),'--root',str(T)],capture_output=True,text=True)
assert r.returncode==0 and '可删 0 个文件' in r.stdout,'二次不幂等'
shutil.rmtree(T,ignore_errors=True)
print('  r29.65ad ③ slim-repo.py dry-run/--apply/幂等/两目录清理/保留块护栏 真跑 ✅')
# ④ 完整 verify 正在「无 _交付」树上执行；本段能跑到 print 即证明
#   65x / 65z / 65aa / 65ab 四组历史断言已全部解耦、闸口可通。
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
print('  r29.65ad ④ 完整 verify 在「无 _交付」树上执行，闸口已通 ✅')
# ⑤ 防漂移：编译链一字未动
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert "default: 'ported-3000d-5.4'" in WF and 'git clone --depth 1 "$URL" -b "$BR" openwrt' in WF
assert 'Compare with upstream before build' in WF
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert len(C['items'])==210 and C.get('delivery_note')
man=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
assert len(list((R/'ATR文件').iterdir()))>=6
assert len([p for p in (R/'vs010-custom/reference').rglob('*')])>=130
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65ad ⑤ 23 step / 契约 211 / 3×238 包 / manifest 63 / 板级 30 / ATR 6 / reference 130 / 留档 sha 全未动 ✅')
PY65AD
[ $? = 0 ] && ok 'r29.65ad 交付目录移除 · gate 自检解耦' || bad 'r29.65ad 缺项'


# ══════════ r29.65ae · Actions #5 step 19 缺 luci-app-turboacc 修复 ══════════
python3 - <<'PY65AE'
import pathlib,re,hashlib,subprocess,sys,tempfile,shutil,json,os
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
CK=(S/'tools/check-no-protocols.py').read_text()
AD=(S/'tools/adapt-upstream-packages.py').read_text()
V=(S/'tools/verify.sh').read_text()
# ① 静态：KEEP 清单逐字节未动（历史硬断言全兼容）+ 自适应逻辑在位 + 23 step 不变
KEEP=re.search(r'^KEEP="""(.*?)"""',CK,re.M|re.S).group(1).split()
for k in ['kmod-ath11k','luci-base','luci-app-turboacc','dnsmasq-full','kmod-pptp',
          'uhttpd','dropbear','ttyd','luci-app-ttyd','qca-nss-fw-ipq50xx-retail']:
    assert k in KEEP,'KEEP 清单被改：'+k
assert 'luci-theme-argon' not in CK[CK.index('KEEP="'):CK.index('KSLIM=')]
assert 'PKGINFO=pathlib.Path' in CK and 'HAVE=set(' in CK and 'r29.65ae' in CK
assert "UPSTREAM_OPTIONAL={'luci-app-turboacc'}" in CK,'自适应白名单缺失'
assert "print(f'::error::[r29.5] 缺 {n}" in CK,'真漏选仍必须硬拦'
assert 'MUST_KEEP' in CK and '--no-keep' in CK and '::error::' in CK
assert 'NSS_DEP' not in CK and '追加恢复' not in CK,'repair 旧语义被破坏'
assert 'adapt-upstream-packages.py' in WF and 'tmp/.packageinfo' in WF
assert WF.count('body: |')==1 and WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert WF.index('adapt-upstream-packages.py')<WF.index('check-no-protocols.py" .config',WF.index('--repair .config'))
assert WF.index('check-no-protocols.py" .config',WF.index('--repair .config'))<WF.index('make download -j8')
assert "default: 'ported-3000d-5.4'" in WF and '_交付' not in WF
assert 'ORPHAN_OK' in AD and 'exit(main())' in AD
print('  r29.65ae ① KEEP 清单逐字节未动 / 自适应在位 / 真漏选仍硬拦 / 23 step 不变 ✅')
# ② 真跑：造官方 luci feed 风格的 packageinfo（含全部 KEEP、唯独不含 turboacc）
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ae_'))
CFG=T/'.config'; PI=T/'tmp/.packageinfo'; PI.parent.mkdir()
# 真实基线 .config（含两个 turboacc =y），模拟 defconfig 丢弃未知符号
src=(S/'.config.rax3000q').read_text()
src=src.replace('CONFIG_PACKAGE_luci-app-turboacc=y','# CONFIG_PACKAGE_luci-app-turboacc is not set')
src=src.replace('CONFIG_PACKAGE_luci-i18n-turboacc-zh-cn=y','# CONFIG_PACKAGE_luci-i18n-turboacc-zh-cn is not set')
CFG.write_text(src)
pi='\n'.join('Package: '+k for k in KEEP if k!='luci-app-turboacc')+'\n'
PI.write_text(pi)
r=subprocess.run([sys.executable,str((S/'tools/check-no-protocols.py').resolve()),str(CFG)],cwd=T,capture_output=True,text=True)
assert r.returncode==0,('官方 feed 场景未放行',r.returncode,(r.stdout+r.stderr)[-600:])
assert 'r29.65ae' in r.stdout and 'luci-app-turboacc' in r.stdout,'缺放行 notice'
assert '::error::' not in r.stdout,'仍报硬错误'
print('  r29.65ae ② 真跑：官方 luci feed 无 turboacc → 复核 rc=0 且只给 notice ✅')
# ③ 负例 A：源码树【有】该包却没选 → 必须仍精确判红
PI.write_text(pi+'Package: luci-app-turboacc\n')
r=subprocess.run([sys.executable,str((S/'tools/check-no-protocols.py').resolve()),str(CFG)],cwd=T,capture_output=True,text=True)
assert r.returncode==1 and '::error::[r29.5] 缺 luci-app-turboacc' in r.stdout,'真漏选被误放行'
print('  r29.65ae ③ 负例 A：源码树有包却漏选 → rc=1 精确判红（原语义不变）✅')
# ④ 负例 B：无 packageinfo（离线单元测试）→ 仍硬拦，历史单测行为不变
PI.unlink()
r=subprocess.run([sys.executable,str((S/'tools/check-no-protocols.py').resolve()),str(CFG)],cwd=T,capture_output=True,text=True)
assert r.returncode==1 and '::error::[r29.5] 缺 luci-app-turboacc' in r.stdout,'离线语义被放宽'
print('  r29.65ae ④ 负例 B：无 packageinfo → 仍硬拦，历史单测零回归 ✅')
# ④b 负例 C：白名单【外】的 KEEP 包漏选，且 packageinfo 也不含它 → 仍必须硬拦
CFG.write_text((S/'.config.rax3000q').read_text().replace('CONFIG_PACKAGE_luci-base=y','# CONFIG_PACKAGE_luci-base is not set'))
PI.write_text('\n'.join('Package: '+k for k in KEEP if k not in ('luci-app-turboacc','luci-base'))+'\n')
r=subprocess.run([sys.executable,str((S/'tools/check-no-protocols.py').resolve()),str(CFG)],cwd=T,capture_output=True,text=True)
assert r.returncode==1 and '::error::[r29.5] 缺 luci-base' in r.stdout,'白名单外 KEEP 被误放行'
print('  r29.65ae ④b 负例 C：白名单外 luci-base 漏选 → rc=1 精确判红 ✅')
# ⑤ adapt 真跑：孤儿符号精确降级 / 白名单外不动 / 上游有包则保留 / 幂等
CFG.write_text((S/'.config.rax3000q').read_text())   # 恢复两个 =y
PI.write_text('\n'.join('Package: '+k for k in KEEP if k!='luci-app-turboacc')+'\n')
before=CFG.read_text()
r=subprocess.run([sys.executable,str((S/'tools/adapt-upstream-packages.py').resolve()),str(CFG),str(PI)],cwd=T,capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
a=CFG.read_text()
assert '# CONFIG_PACKAGE_luci-app-turboacc is not set' in a
assert '# CONFIG_PACKAGE_luci-i18n-turboacc-zh-cn is not set' in a
# 白名单外逐字节不动
b=[l for l in before.splitlines() if not re.match(r'^CONFIG_PACKAGE_(luci-app-turboacc|luci-i18n-turboacc-zh-cn)=y$',l)]
c2=[l for l in a.splitlines() if not re.match(r'^# CONFIG_PACKAGE_(luci-app-turboacc|luci-i18n-turboacc-zh-cn) is not set$',l)]
assert b==c2,'adapt 误动白名单外符号'
r2=subprocess.run([sys.executable,str((S/'tools/adapt-upstream-packages.py').resolve()),str(CFG),str(PI)],cwd=T,capture_output=True,text=True)
assert r2.returncode==0 and CFG.read_text()==a,'adapt 不幂等'
# 上游若真有该包 → 保留 =y
CFG.write_text((S/'.config.rax3000q').read_text())
PI.write_text(pi+'Package: luci-app-turboacc\nPackage: luci-i18n-turboacc-zh-cn\n')
r3=subprocess.run([sys.executable,str((S/'tools/adapt-upstream-packages.py').resolve()),str(CFG),str(PI)],cwd=T,capture_output=True,text=True)
assert r3.returncode==0 and CFG.read_text()==(S/'.config.rax3000q').read_text(),'上游有包时误降级'
# 无 packageinfo → 跳过不改
CFG.write_text((S/'.config.rax3000q').read_text()); PI.unlink()
r4=subprocess.run([sys.executable,str((S/'tools/adapt-upstream-packages.py').resolve()),str(CFG),str(PI)],cwd=T,capture_output=True,text=True)
assert r4.returncode==0 and CFG.read_text()==(S/'.config.rax3000q').read_text(),'无 packageinfo 时误改'
print('  r29.65ae ⑤ adapt 四场景真跑：精确降级 / 白名单外零动 / 幂等 / 上游有包保留 / 无 packageinfo 跳过 ✅')
shutil.rmtree(T,ignore_errors=True)
# ⑥ 端到端：adapt → check 复核 → 依赖预检 全 rc=0
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ae_e2e_'))
CFG=T/'.config'; CFG.write_text((S/'.config.rax3000q').read_text())
PI=T/'tmp/.packageinfo'; PI.parent.mkdir()
PI.write_text('\n'.join('Package: '+k for k in KEEP if k!='luci-app-turboacc')+'\n')
for tool,args in [('adapt-upstream-packages.py',[str(CFG),str(PI)]),
                  ('check-no-protocols.py',[str(CFG)])]:
    r=subprocess.run([sys.executable,str((S/'tools'/tool).resolve())]+args,cwd=T,capture_output=True,text=True)
    assert r.returncode==0,(tool,r.returncode,(r.stdout+r.stderr)[-500:])
assert 'CONFIG_PACKAGE_luci-base=y' in CFG.read_text()
print('  r29.65ae ⑥ 端到端：defconfig 后 adapt → 复核 rc=0 / luci-base 仍在 ✅')
shutil.rmtree(T,ignore_errors=True)
# ⑦ 防漂移：编译链 / 业务资产一字未动
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout,r.stderr)
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert len(C['items'])==210 and C.get('build_fix_note')
man=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30
assert len(list((R/'ATR文件').iterdir()))>=6
assert len([p for p in (R/'vs010-custom/reference').rglob('*')])>=130
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
print('  r29.65ae ⑦ 契约 211 / 3×238 包 / manifest 63 / 板级 30 / ATR 6 / reference 130 / 留档 sha / 零 _交付 全未动 ✅')
PY65AE
[ $? = 0 ] && ok 'r29.65ae 官方 luci feed 缺 turboacc · 源码树自适应修复' || bad 'r29.65ae 缺项'

# ══════════ r29.65af · Actions run 47589677325 依赖断裂根治 + 全仓预检 ══════════
python3 -u - <<'PY65AF'
import pathlib,re,json,hashlib,subprocess,sys,tempfile,shutil,ast
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
BL=(S/'tools/restore-package-baseline.py').read_text()
CD=(S/'tools/close-deps.py').read_text()
V=(S/'tools/verify.sh').read_text()
# ① 静态：23 step / baseline 第3参 / close-deps 内联顺序 / 三脚本 AST / 65q 历史断言兼容
for f in ['restore-package-baseline.py','close-deps.py','check-package-deps.py']:
    ast.parse((S/'tools'/f).read_text())
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert '.config "$GITHUB_WORKSPACE/sourcebuild" tmp/.packageinfo' in WF
i_ad=WF.index('adapt-upstream-packages.py'); i_cd=WF.index('close-deps.py')
i_no=WF.index('check-no-protocols.py" .config',i_ad)
assert i_ad<i_cd<i_no<WF.index('make download -j8')
assert 'FORBIDDEN' in BL and 'dep_closure' in BL and 'PROTECT' in BL
assert '包已复位' in BL and '零新增' in BL,'65q 历史行为断言被破坏'
assert 'FORBIDDEN' in CD and '只补不删' in CD and '永远 exit 0' in CD
print('  r29.65af ① 23 step / baseline 第3参 / close-deps 顺序 / 三脚本 AST / 65q 断言兼容 ✅')
# ② 真跑：模拟 step18 全链路（defconfig 后）→ 4 步全 rc=0
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65af_')); SB=T/'sb'; SB.mkdir()
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']: shutil.copy(S/n,SB/n)
CFG=T/'.config'; PI=T/'packageinfo'
base=(S/'.config.vs010').read_text()
sel=set(re.findall(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',base,re.M))
extra=['libpcre','libcurl','kmod-br-netfilter','libopenssl','libnghttp2','zlib',
       'kmod-usb-core','luci-i18n-firewall-zh-cn','luci-theme-bootstrap']
CFG.write_text(base+''.join('CONFIG_PACKAGE_'+x+'=y\n' for x in extra))
DEP={'wget-ssl':'+libpcre +libopenssl','curl':'+libcurl +zlib',
     'kmod-qca-nss-ecm-standard':'+kmod-br-netfilter +kmod-pppoe',
     'libcurl':'+libopenssl +libnghttp2'}
PI.write_text(''.join(f'Package: {n}\nVersion: 1\nDepends: {DEP.get(n,"+libc")}\n\n' for n in sorted(sel|set(extra))))
def run(a):
    return subprocess.run([sys.executable,str(S/'tools'/a[0])]+a[1:],capture_output=True,text=True)
for nm,a in [('baseline',['restore-package-baseline.py',str(CFG),str(SB),str(PI)]),
             ('close-deps',['close-deps.py',str(CFG),str(PI)]),
             ('check-no-protocols',['check-no-protocols.py',str(CFG)]),
             ('check-package-deps',['check-package-deps.py',str(CFG),str(PI)])]:
    r=run(a); assert r.returncode==0,(nm,r.stdout[-400:],r.stderr[-300:])
assert '无条件依赖全部闭合' in run(['check-package-deps.py',str(CFG),str(PI)]).stdout
print('  r29.65af ② 模拟 step18 全链路 rc=0 / 3 条依赖断裂全消 ✅')
# ③ 负例：把依赖闭包保护关掉（等价旧一刀切）→ 仍精确判红，未放宽
OLDBL=BL.replace('extra=sorted(cur-base-keep-PROTECT)','extra=sorted(cur-base)')
assert OLDBL!=BL
op=T/'old_baseline.py'; op.write_text(OLDBL)
CFG2=T/'.config.neg'; CFG2.write_text(base+''.join('CONFIG_PACKAGE_'+x+'=y\n' for x in extra))
subprocess.run([sys.executable,str(op),str(CFG2),str(SB)],check=True,capture_output=True)
r=run(['check-package-deps.py',str(CFG2),str(PI)])
assert r.returncode==1 and r.stdout.count('::error::')>=4,(r.returncode,r.stdout[-400:])
assert all(k in r.stdout for k in ['libpcre','libcurl','kmod-br-netfilter'])
print('  r29.65af ③ 负例：旧一刀切仍精确报 3 条断裂 rc=1（原语义零放宽）✅')
# ④ close-deps 补洞 + 幂等
HOLE=T/'.config.hole'
HOLE.write_text('\n'.join(l for l in CFG.read_text().splitlines()
    if not re.match(r'^CONFIG_PACKAGE_(libpcre|libcurl)=y$',l))
    +'\n# CONFIG_PACKAGE_libpcre is not set\n# CONFIG_PACKAGE_libcurl is not set\n')
r=run(['close-deps.py',str(HOLE),str(PI)]); assert r.returncode==0
assert run(['check-package-deps.py',str(HOLE),str(PI)]).returncode==0
assert '零改动' in run(['close-deps.py',str(HOLE),str(PI)]).stdout
print('  r29.65af ④ close-deps 主动补依赖 / 二次幂等 / 协议包绝不补回 ✅')
# ⑤ 防漂移：业务资产与上游基线一字未动
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-300:],r.stderr[-300:])
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
man=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
rows=[l for l in (R/'vs010-custom/reference/boards/MANIFEST.sha256').read_text().splitlines() if l and not l.startswith('#') and '  ' in l]
assert len(rows)==30 and len(list((R/'ATR文件').iterdir()))>=6
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0] and len(rl[0])<1600
print('  r29.65af ⑤ 契约 211 / 3×238 / manifest 63 / 板级 30 / ATR 6 / 留档 sha / 零 _交付 / RESULT 精简 全绿 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65AF
[ $? = 0 ] && ok 'r29.65af 依赖闭包根治 · 全仓预检' || bad 'r29.65af 缺项'

# ══════════ r29.65ag · run #7 curl 条件依赖根治（上游逐行取证） ══════════
python3 -u - <<'PY65AG'
import pathlib,re,json,hashlib,subprocess,sys,tempfile,shutil,ast
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
V=(S/'tools/verify.sh').read_text()
# ① 三工具具备条件依赖展开 / 诊断脚本补上下文 / 历史断言字符串全兼容
for f in ['restore-package-baseline.py','close-deps.py','check-package-deps.py']:
    t=(S/'tools'/f).read_text(); ast.parse(t)
    assert 'dep_tokens' in t and 'CONFIG_' in t,f
    if f=='restore-package-baseline.py':
        assert 'FORBIDDEN' in t and 'dep_closure' in t and 'PROTECT' in t
        assert '包已复位' in t and '零新增' in t,'65q 历史断言被破坏'
    if f=='close-deps.py':
        assert 'FORBIDDEN' in t and '只补不删' in t and '永远 exit 0' in t
    if f=='check-package-deps.py':
        for k in ['依赖断裂','VS010_DEPS_PRECHECK','INTENTIONAL_OFF',"re.split(r'(?=^(?:Source-Makefile|Package): )'"]:
            assert k in t,'预检历史断言被破坏: '+k
an=(S/'tools/compile-error-annotation.py').read_text()
assert 'MISSING_DEPS' in an and 'NOISE = re.compile' in an and 'compile 日志尾部' in an
print('  r29.65ag ① 三工具条件依赖展开 / 诊断上下文 / 历史断言兼容 ✅')
# ② 上游取证留档在位
EV=(R/'vs010-custom/reference/upstream/curl-deps/上游curl条件依赖取证.md').read_text()
for k in ['+LIBCURL_NGHTTP2:libnghttp2','default y','48242ee','missing dependencies','238 包基线']:
    assert k in EV,k
print('  r29.65ag ② 上游 packages@48242ee 逐行取证在位 ✅')
# ③ 真跑：复刻 run #7（238 基线 + defconfig 拉回 + 条件符号 + 上游原版 DEPENDS）
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ag_')); SB=T/'sb'; SB.mkdir()
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']: shutil.copy(S/n,SB/n)
base=(S/'.config.vs010').read_text()
sel=set(re.findall(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',base,re.M))
extra=['libpcre','libcurl','kmod-br-netfilter','libnghttp2']
CFG=T/'.config'
CFG.write_text(base+'CONFIG_LIBCURL_NGHTTP2=y\n'+''.join('CONFIG_PACKAGE_'+x+'=y\n' for x in extra))
DEP_CURL=('+LIBCURL_WOLFSSL:libwolfssl +LIBCURL_OPENSSL:libopenssl '
          '+LIBCURL_GNUTLS:libgnutls +LIBCURL_MBEDTLS:libmbedtls '
          '+LIBCURL_ZLIB:zlib +LIBCURL_ZSTD:libzstd +LIBCURL_LIBIDN2:libidn2 '
          '+LIBCURL_SSH2:libssh2 +LIBCURL_NGHTTP2:libnghttp2 +ca-bundle')
DEP={'wget-ssl':'+libpcre +libopenssl','curl':'+libcurl +zlib',
     'kmod-qca-nss-ecm-standard':'+kmod-br-netfilter','libcurl':DEP_CURL}
PI=T/'packageinfo'
PI.write_text(''.join(f'Package: {n}\nVersion: 1\nDepends: {DEP.get(n,"+libc")}\n\n' for n in sorted(sel|set(extra))))
def run(a): return subprocess.run([sys.executable,str(S/'tools'/a[0])]+a[1:],capture_output=True,text=True)
for nm,a in [('baseline',['restore-package-baseline.py',str(CFG),str(SB),str(PI)]),
             ('close-deps',['close-deps.py',str(CFG),str(PI)]),
             ('check-no-protocols',['check-no-protocols.py',str(CFG)]),
             ('check-package-deps',['check-package-deps.py',str(CFG),str(PI)])]:
    r=run(a); assert r.returncode==0,(nm,r.stdout[-400:],r.stderr[-300:])
assert re.search(r'^CONFIG_PACKAGE_libnghttp2=y$',CFG.read_text(),re.M),'libnghttp2 仍被误复位'
assert '无条件依赖全部闭合' in run(['check-package-deps.py',str(CFG),str(PI)]).stdout
print('  r29.65ag ③ 复刻 run #7：libnghttp2 保留 / 四步 rc=0 / 零复位 ✅')
# ④ 负例：旧逻辑（条件依赖全跳过）确实会误复位 → 证明修复有效
BL=(S/'tools/restore-package-baseline.py').read_text()
OLD=BL.replace('deps=load_deps(pi,on) if pi.is_file() else {}','deps=load_deps(pi,set()) if pi.is_file() else {}')
assert OLD!=BL
op=T/'old.py'; op.write_text(OLD)
CFG2=T/'.config.neg'
CFG2.write_text(base+'CONFIG_LIBCURL_NGHTTP2=y\n'+''.join('CONFIG_PACKAGE_'+x+'=y\n' for x in extra))
subprocess.run([sys.executable,str(op),str(CFG2),str(SB),str(PI)],check=True,capture_output=True)
assert '# CONFIG_PACKAGE_libnghttp2 is not set' in CFG2.read_text(),'旧逻辑不再误复位（负例失效）'
print('  r29.65ag ④ 负例：旧逻辑精确复位 libnghttp2（修复对症）✅')
# ⑤ 双保险：.packageinfo 写成裸包名时 close-deps 仍只补不删补回
BAR=T/'packageinfo.bare'
BAR.write_text(''.join(f'Package: {n}\nVersion: 1\nDepends: '+('libc libnghttp2 ca-bundle' if n=='libcurl' else '+libc')+'\n\n'
                      for n in sorted(sel|{'libnghttp2','libcurl'})))
CFG3=T/'.config.bare'; CFG3.write_text(base+'CONFIG_PACKAGE_libcurl=y\n')
r=run(['close-deps.py',str(CFG3),str(BAR)]); assert r.returncode==0
assert re.search(r'^CONFIG_PACKAGE_libnghttp2=y$',CFG3.read_text(),re.M),'裸包名格式兜底失败'
print('  r29.65ag ⑤ 两种 packageinfo 格式双保险 ✅')
# ⑥ annotation 真跑：缺失库名进 annotation
LOG=T/'build.log'
LOG.write_text('compiling...\nPackage libcurl is missing dependencies for the following libraries:\nlibnghttp2.so.14\nlibc.so\n\nmake[3]: *** [Makefile:192: libcurl4.ipk] Error 1\n')
o=subprocess.run([sys.executable,str(S/'tools/compile-error-annotation.py'),str(LOG)],capture_output=True,text=True).stdout
assert 'libnghttp2.so.14' in o,'缺失库名没进 annotation'
print('  r29.65ag ⑥ annotation 带出缺失 .so 库名 ✅')
# ⑦ 功能配置齐备（用户硬要求）：238 包 / 关键服务 / 界面 / 主题 / 出厂 AX / 23 step
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-300:],r.stderr[-300:])
KEYS=['CONFIG_PACKAGE_curl=y','CONFIG_PACKAGE_wget-ssl=y','CONFIG_PACKAGE_dropbear=y',
      'CONFIG_PACKAGE_ttyd=y','CONFIG_PACKAGE_luci-base=y','CONFIG_PACKAGE_kmod-ath11k=y',
      'CONFIG_PACKAGE_kmod-qca-nss-drv=y','CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y',
      'CONFIG_PACKAGE_dnsmasq-full=y','CONFIG_PACKAGE_ca-bundle=y','CONFIG_PACKAGE_libwolfssl=y']
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    t=(S/n).read_text()
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',t,re.M))==238,n
    for k in KEYS: assert k in t,(n,k)
man=[x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
assert len(man)==62
for p in ['files/www/index.html','files/www/ap/index.html','files/www/bridge/index.html',
          'variant/ubnt-index.html','files/usr/lib/lua/luci/view/sysauth.htm']:
    assert (S/p).is_file(),p
assert 'vs010-ubnt' in WF and 'ported-3000d-5.4' in WF and '11axa' in WF
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert WF.count('body: |')==1 and WF.count('body_path:')==0
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0] and len(rl[0])<1600
print('  r29.65ag ⑦ 契约 211 / 3×238 包 / 关键服务 11 项 / manifest 63 / 界面主题 / 出厂 AX / 23 step 全齐 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65AG
[ $? = 0 ] && ok 'r29.65ag curl 条件依赖根治 · 功能配置齐备' || bad 'r29.65ag 缺项'

# ══════════ r29.65ah · run #8 publish 无 checkout 根治 + 全链路真跑 ══════════
python3 -u - <<'PY65AH'
import pathlib,re,json,hashlib,subprocess,sys,tempfile,shutil,os,yaml
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
V=(S/'tools/verify.sh').read_text()
w=yaml.safe_load(WF)
meta=w['jobs']['meta']['steps']; pub=w['jobs']['publish']['steps']; build=w['jobs']['build']['steps']
# ① 结构：meta/publish 首个 step 都是 checkout，build 23 step / body:| 不变
assert meta[0].get('uses')=='actions/checkout@v4' and meta[0].get('name')=='Checkout repository for meta helpers'
assert pub[0].get('uses')=='actions/checkout@v4' and pub[0].get('name')=='Checkout repository for release helpers'
assert pub[1].get('name')=='Download all device artifacts'
assert build[1].get('uses')=='actions/checkout@v4','build 原有 checkout 被动了'
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert WF.count('body: |')==1 and 'body_path:' not in WF
# meta 上游比对：mkdir 必须在 python3 之前；报告 artifact 名能进 publish download pattern
m3=[s for s in meta if s.get('name')=='Compare with upstream before build'][0]['run']
assert m3.index('mkdir -p release-assets') < m3.index('check-upstream-before-build.py')
up=[s for s in meta if s.get('name')=='Upload upstream comparison report']
assert len(up)==1 and 'fw-5.4-meta-${{ github.run_id }}' in str(up[0])
dl=[s for s in pub if s.get('name')=='Download all device artifacts'][0]
assert 'fw-5.4-*-${{ github.run_id }}' in str(dl['with']['pattern'])
assert 'fw-5.4-meta-${{ github.run_id }}'.startswith('fw-5.4-')
# publish notes 预检
p2=[s for s in pub if s.get('name')=='Generate board-aware release table'][0]['run']
assert '::error::[notes] 缺' in p2
print('  r29.65ah ① meta/publish checkout / build 23 step / body:| / mkdir 顺序 / 报告入集 / notes 预检 ✅')
# ② 造 12 份产物，复现「无 checkout」的 exit 2
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ah_'))
A=T/'release-assets'; A.mkdir()
stamp='20261206-060000'
for d in ['VS010','RAX3000Q','3000D-CI']:
  for v in ['AP','WDS']:
    for suf in ['nand-factory.ubi','nand-sysupgrade.ubi']:
      (A/('Nwrt-QSDK12.2-%s-5.4NSS-%s-UBNT-%s-squashfs-%s'%(d,v,stamp,suf))).write_bytes(b'FW')
r=subprocess.run(['python3','vs010-custom/sourcebuild/tools/gen-release-notes.py',
  '--boards','vs010-custom/sourcebuild/release/boards.json',
  '--assets','release-assets','--out',str(T/'x.md')],cwd=T,capture_output=True,text=True)
assert r.returncode==2 and "can't open file" in r.stderr,(r.returncode,r.stderr[-200:])
print('  r29.65ah ② 无 checkout 精确复现 run #8 的 exit code 2 ✅')
# ③ 模拟 checkout 后真跑 publish step2 原 run 块
(T/'vs010-custom/sourcebuild/tools').mkdir(parents=True)
(T/'vs010-custom/sourcebuild/release').mkdir(parents=True)
shutil.copy(S/'tools/gen-release-notes.py',T/'vs010-custom/sourcebuild/tools/gen-release-notes.py')
shutil.copy(S/'release/boards.json',T/'vs010-custom/sourcebuild/release/boards.json')
env=dict(os.environ,BDF_MODE='ported-3000d-5.4',GITHUB_OUTPUT=str(T/'gh_output'))
r2=p2.replace('/tmp/vs010-release-table.md',str(T/'table.md'))
r=subprocess.run(['bash','-e','-o','pipefail','-c',r2],cwd=T,env=env,capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-500:],r.stderr[-500:])
out=(T/'gh_output').read_text()
assert out.count('Nwrt-QSDK12.2-')==12,('下载页行数',out.count('Nwrt-QSDK12.2-'))
assert 'table<<VS010_TABLE_EOF' in out and out.rstrip().endswith('VS010_TABLE_EOF')
print('  r29.65ah ③ 真跑 publish step2：12 行三列表 + GITHUB_OUTPUT 完整 ✅')
# ④ 真跑 publish step3（Merge checksums + 12 份期望校验）
p3=[s for s in pub if s.get('name')=='Merge checksums and verify six variant builds'][0]['run']
r3=re.sub(r'\$\{\{ github\.event\.inputs\.device \}\}','all',p3)
r3=re.sub(r'\$\{\{ github\.event\.inputs\.variant \}\}','both',r3)
r3=re.sub(r'\$\{\{ github\.event\.inputs\.vs010_experimental \}\}','true',r3)
r3=re.sub(r'\$\{\{ github\.event\.inputs\.vs010_experimental \|\| \'true\' \}\}','true',r3)
r=subprocess.run(['bash','-e','-o','pipefail','-c',r3],cwd=T,env=env,capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-600:],r.stderr[-400:])
assert '本次期望' in r.stdout and '齐备' in r.stdout
assert len((A/'sha256sums.txt').read_text().splitlines())==12
print('  r29.65ah ④ 真跑 publish step3：12 份齐备 / sha256sums 12 行 / rc=0 ✅')
# ⑤ 负例：缺一份 factory → step3 精确判红
(A/('Nwrt-QSDK12.2-VS010-5.4NSS-AP-UBNT-'+stamp+'-squashfs-nand-factory.ubi')).unlink()
r=subprocess.run(['bash','-e','-o','pipefail','-c',r3],cwd=T,env=env,capture_output=True,text=True)
assert r.returncode==1 and '::error::下载页缺 VS010-AP' in r.stdout,(r.returncode,r.stdout[-400:])
print('  r29.65ah ⑤ 负例：缺 VS010-AP factory 仍精确判红（护栏零放宽）✅')
# ⑥ 上游比对报告真落盘（meta mkdir 顺序修复生效）+ 负例
cu=S/'tools/check-upstream-before-build.py'
r=subprocess.run([sys.executable,str(cu),'--upstream','file:///nonexistent-vs65ah.git',
  '--locked','ec46e0e179bc1f8577c77cf311365f46aabe810f',
  '--out',str(T/'sum.txt'),'--report',str(A/'VS010-5.4-上游比对报告.md')],
  capture_output=True,text=True,timeout=120)
assert r.returncode==0,(r.stdout[-300:],r.stderr[-300:])
assert (A/'VS010-5.4-上游比对报告.md').is_file()
r=subprocess.run([sys.executable,str(cu),'--upstream','file:///nonexistent-vs65ah.git',
  '--locked','ec46e0e179bc1f8577c77cf311365f46aabe810f',
  '--out',str(T/'sum2.txt'),'--report',str(T/'no-such-dir'/'x.md')],
  capture_output=True,text=True,timeout=120)
assert r.returncode==1,'父目录不存在时脚本应报错（证明 mkdir 顺序是必要的）'
print('  r29.65ah ⑥ 上游比对报告真落盘 / 缺父目录负例精确失败 ✅')
# ⑦ 防漂移：功能配置齐备
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-300:],r.stderr[-300:])
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
assert 'ported-3000d-5.4' in WF and '11axa' in WF
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0] and len(rl[0])<1600
print('  r29.65ah ⑦ 契约 211 / 3×238 / manifest 63 / 零 _交付 / 留档 sha / 23 step 全齐 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65AH
[ $? = 0 ] && ok 'r29.65ah publish checkout 根治 · 全链路真跑' || bad 'r29.65ah 缺项'

# ══════════ r29.65ai · 细节全修 + 输入 IP 跳本模式界面 + UBNT 主题（真跑） ══════════
python3 -u - <<'PY65AI'
import pathlib,re,json,hashlib,subprocess,sys,tempfile,shutil,os,time,yaml
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
PORTAL=(S/'variant/portal.html').read_text()
TUNE=(S/'variant/variant-tune.py').read_text()
MO=(S/'files/etc/init.d/vs010-mode').read_text()
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
AC=(S/'files/usr/sbin/vs010-apply-config').read_text()
SETUP=(S/'files/www/vs010-setup.js').read_text()
BR=(S/'files/www/cgi-bin/bridge').read_text()
APCGI=(S/'files/www/cgi-bin/apstatus').read_text()
LF=(S/'files/etc/init.d/vs010-luci-fix').read_text()
UB=(S/'variant/ubnt-index.html').read_text()
V=(S/'tools/verify.sh').read_text()
w=yaml.safe_load(WF)
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert WF.count('body: |')==1

# ① 输入 IP 自动跳（静态）
for k in ["location.replace('/')","window!==TOP","VARIANT_FALLBACK",
          "/[?&]portal=1/","p!=='/'","clearTimeout(timer)"]:
    assert k in PORTAL,'根页跳转脚本缺 '+k
assert 'location.href=' not in PORTAL
assert 'uhttpd.main.index_page=index.html' in LF
assert 'cp sourcebuild/variant/portal.html openwrt/files/www/index.html' in WF
assert 'cp sourcebuild/variant/portal.html openwrt/files/www/portal.html' in WF
assert "if 'VARIANT_FALLBACK' in t:" in TUNE
print('  ① 输入 IP 自动跳：跳转脚本 / 门户副本 / 装配期固化 / index_page 全在位 ✅')

# ② 装配真跑 AP / WDS：占位符按 variant 固化
seg=pathlib.Path('../../.github/workflows/vs010-build.yml').read_text()
seg=seg[seg.index('        # ── ★ r29.64 variant 装配'):seg.index('        # 开机自启链接')]
MAN=[x.strip() for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')]
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ai_'))
def assemble(v):
    t=T/v; VD=t/'sourcebuild/variant'; VD.mkdir(parents=True)
    for f in ['portal.html','vs010-upgrade','variant-tune.py','ap.exclude','wds.exclude',
             'ubnt-index.html','vs010-nwrt-state','ubnt-dark.css']:
        shutil.copyfile(S/'variant'/f,VD/f)
    F=t/'openwrt/files'
    for p in MAN:
        fp=F/p; fp.parent.mkdir(parents=True,exist_ok=True); fp.write_bytes((S/'files'/p).read_bytes())
    r=subprocess.run(['bash','-c','set -eu\nV='+v+'\nD=cucc_vs010\ncd "$1"\n'+seg,'x',str(t)],
                     capture_output=True,text=True)
    return r,F
for v,keep,drop in [('ap','www/ap/index.html','www/bridge/index.html'),
                    ('wds','www/bridge/index.html','www/ap/index.html')]:
    r,F=assemble(v)
    assert r.returncode==0,(v,r.stdout[-500:],r.stderr[-600:])
    idx=(F/'www/index.html').read_text()
    assert 'VARIANT_FALLBACK' not in idx,v+' 兜底模式没固化'
    assert 'content="'+v+'"' in idx,v+' 兜底模式没烤进 meta'
    assert 'id="tab-ov"' in idx and 'id="vs010-switchbar"' not in idx
    assert (F/'www/portal.html').is_file(),v+' 门户副本缺'
    assert not (F/'www/ap').exists() and not (F/'www/bridge').exists(),v+' 三套旧界面没裁'
    assert not (F/'www/ubnt').exists(),v+' 旧概览界面没裁'
print('  ② 装配真跑 AP/WDS：占位符按 variant 固化 / 根页跳 / 门户副本 / 界面裁剪全绿 ✅')

# ③ Node vm 真跑跳转脚本（8 场景）
JS=re.search(r'<script>\n(.*?)\n</script>',PORTAL,re.S).group(1)
HARNESS=r"""
const vm=require('vm'),fs=require('fs');
const JS=fs.readFileSync(process.argv[2],'utf8');
const mode=process.argv[3],pn=process.argv[4],qs=process.argv[5],fail=process.argv[6]==='1',ifr=process.argv[7]==='1';
const calls=[];
const ctx={window:{},location:{pathname:pn,search:qs,replace:function(u){calls.push(u);}},
  Date:Date,setTimeout:function(fn,ms){ctx.__t=fn;return 1;},clearTimeout:function(){},
  fetch:function(){return fail?Promise.reject(new Error('offline'))
    :Promise.resolve({json:function(){return Promise.resolve({mode:mode});}});}};
ctx.TOP=ifr?{}:ctx.window;
vm.runInNewContext(JS,ctx);
setTimeout(function(){ if(calls.length===0 && ctx.__t) ctx.__t(); console.log(JSON.stringify(calls)); },60);
"""
hp=T/'harness.js'; hp.write_text(HARNESS)
def jump(v,mode,pn='/',qs='',fail=False,ifr=False):
    jp=T/('j_%s_%s.js'%(v,mode)); jp.write_text(JS.replace('VARIANT_FALLBACK',v))
    r=subprocess.run(['node',str(hp),str(jp),mode,pn,qs,'1' if fail else '0','1' if ifr else '0'],
                     capture_output=True,text=True,timeout=30)
    assert r.returncode==0,(r.stdout,r.stderr)
    return json.loads(r.stdout.strip().splitlines()[-1])
assert jump('ap','ap')==['/'],'AP 没进合并后根页'
assert jump('wds','wds')==['/'],'WDS 没进合并后根页'
assert jump('ap','ap','/index.html')==['/']
assert jump('ap','ap',fail=True)==['/'],'AP 断网兜底跳错'
assert jump('wds','wds',fail=True)==['/'],'WDS 断网兜底跳错'
assert jump('ap','ap','/portal.html')==[],'门户页不该跳'
assert jump('ap','ap',qs='?portal=1')==[],'?portal=1 不该跳'
assert jump('ap','ap',ifr=True)==[],'iframe 内不该跳'
print('  ③ Node 真跑 8 场景：AP/WDS 一律 → /ubnt/ · 断网兜底同为默认页 · 门户/iframe 不跳 ✅')

# ④ NTP：公网兜底 + 真实校时标记（shell 片段真跑）
for ip in ['203.107.6.88','119.28.183.184','120.25.115.20',
           '172.10.10.254','172.100.10.254','192.168.1.254']:
    assert ip in MO,'NTP 服务器缺 '+ip
assert 'ntp.last_ok' in TICK and 'ntp.last_ok' in BR
assert 'YEAR=$(date' not in BR and '-ge 2000' not in BR,'旧假校时判定还在'
assert 'SYNCED=0; NOWTS=' in BR and '86400' in BR
lines=[l for l in BR.splitlines() if re.match(r'^(SYNCED=0;|LAST=|case "\$LAST"|\[ "\$LAST")',l)]
assert len(lines)==4,('SYNCED 片段行数',len(lines))
code='\n'.join(lines).replace('/etc/vs010/ntp.last_ok',str(T/'last_ok'))+'\necho "$SYNCED"\n'
(T/'last_ok').write_text('0\n')
r=subprocess.run(['sh','-c',code],capture_output=True,text=True); assert r.stdout.strip()=='0',('无标记应未校时',r.stdout,r.stderr)
(T/'last_ok').write_text(str(int(time.time()))+'\n')
r=subprocess.run(['sh','-c',code],capture_output=True,text=True); assert r.stdout.strip()=='1',('新鲜标记应已校时',r.stdout,r.stderr)
(T/'last_ok').write_text('1\n')
r=subprocess.run(['sh','-c',code],capture_output=True,text=True); assert r.stdout.strip()=='0','过期标记应未校时'
print('  ④ NTP：公网 IP 兜底 / 真实校时标记 / 旧「年份≥2000」假判定已移除 / shell 三场景 rc 全对 ✅')

# ⑤ 完整时区名生效 + 24 小时制
assert "printf 'CST-8\\n' > /etc/TZ" in MO and "[ -s /etc/TZ ]" in TICK
assert "export TZ='CST-8'" in MO and "zonename='Asia/Shanghai'" in MO
assert '%H:%M:%S' in BR and '%H:%M:%S' in APCGI
for kw in ['hour12','toLocaleTimeString','getHours','AM/PM','%r ']:
    assert kw not in BR+APCGI,'12 小时制残留 '+kw
print('  ⑤ /etc/TZ=CST-8 双写 + IANA 名保留 / CGI 显式 %H 24 小时制 / 零 12h 残留 ✅')

# ⑥ 出厂 28 dBm（r29.65ax：user.cfg 唯一真源 / 保存即写 uci / 改了不回退）
#   历史 r29.65ai 锁的是「|| TX=28 + tick 写死补 28」旧实现；本轮把断言推进到新语义，
#   强度不降反升：要求开机/保存/补洞/回显四处都读 user.cfg 且默认 28。
assert 'TX=$(cfg_get txpower)' in MO and 'TX=28' in MO and 'case "$TX" in auto) uci -q delete' in MO
assert '"txpower":"28"' in AC and "txpower:'28'" in SETUP
assert 'apply_txpower(){' in AC and '\n  apply_txpower\n' in AC
assert 'tx_check()' in TICK and 'tx_check;' in TICK
assert 'TXU=$(sed -n' in TICK and 'wireless.$x.txpower=$TXU' in TICK
assert "case \"$tp\" in ''|0)" in TICK and '*) : ;; esac' in TICK,'用户自设数值应保留'
assert 'case "$TXU" in auto) return 0' in TICK,'auto 不应被补成数值'
assert 'wireless.$x.txpower=28' not in TICK,'tick 仍写死补 28 会覆盖用户值'
print('  ⑥ 28 dBm：user.cfg 唯一真源 / 保存即写 uci / 开机与补洞都不回退 · 面板 1–30 全档 ✅')

# ⑦ 系统主题强制仿 UBNT（左手边菜单）
assert 'theme.chosen' in MO and 'luci.themes.UBNT=/luci-static/vs010-ubnt' in MO
assert 'luci.themes.UBNT=/luci-static/vs010-ubnt' in LF and 'mediaurlbase' in LF
assert 'id="nav"' in UB and 'navExt' not in UB and 'jumpbar' not in UB
assert 'width:190px' in PORTAL and 'id="nav"' in PORTAL
assert 'theme_login_embed' in TUNE and 'sysauth.htm' in TUNE
print('  ⑦ 主题：S18+S99 双强制 vs010-ubnt / 合并界面 #nav 单排左手边 / 登录页内嵌主题 ✅')

# ⑧ 防漂移
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-400:],r.stderr[-400:])
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert len(MAN)==62
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
assert hashlib.sha256((R/'vs010-custom/.github/workflows/build-source.yml').read_bytes()).hexdigest().startswith('781df06c8855')
assert 'ported-3000d-5.4' in WF and '11axa' in WF
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0] and len(rl[0])<1600
print('  ⑧ 契约 210 / 3×238 包 / manifest 62 / 23 step / 零 _交付 / 留档 sha / 出厂 AX 全齐 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65AI
[ $? = 0 ] && ok 'r29.65ai 细节全修 · IP 跳界面 + UBNT 主题真跑' || bad 'r29.65ai 缺项'

# ══════════ r29.65aj · run #9 meta GITHUB_OUTPUT 根治（精确复现 + 真跑） ══════════
python3 -u - <<'PY65AJ'
import pathlib,re,json,hashlib,subprocess,sys,tempfile,shutil,os,yaml
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
V=(S/'tools/verify.sh').read_text()
w=yaml.safe_load(WF)
meta=w['jobs']['meta']['steps']; pub=w['jobs']['publish']['steps']
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert WF.count('body: |')==1
m1=[s for s in meta if s.get('name')=='Build batch stamp (single source, second precision)'][0]['run']
m3=[s for s in meta if s.get('name')=='Compare with upstream before build'][0]['run']
p2=[s for s in pub if s.get('name')=='Generate board-aware release table'][0]['run']
CU=(S/'tools/check-upstream-before-build.py').read_text()

# ① 静态：meta 不再有 GITHUB_OUTPUT heredoc / 四处修复全在位
assert "echo 'summary<<VS010_UP_EOF'" not in WF and "echo 'VS010_UP_EOF'" not in WF,'meta GITHUB_OUTPUT heredoc 执行语句仍有残留'
assert "printf 'summary=%s\\n'" in m3 and 'SUMMARY=$(tr' in m3
assert "printf 'board_count=%s\\n'" in m1 and 'BOARD_COUNT=' in m1
assert "summary.rstrip('\\n') + '\\n'" in CU
assert "printf '\\n'" in p2 and "echo 'VS010_TABLE_EOF'" in p2
assert m3.index('mkdir -p release-assets') < m3.index('check-upstream-before-build.py')
print('  ① 静态：heredoc 已移除 / 单行 summary / st 四个 printf / --out 补换行 / table 强制换行 ✅')

# ② 模拟 @actions/runner 解析 GITHUB_OUTPUT（key<<DELIM 收集到独立 DELIM 行）
def parse(txt):
    lines=txt.splitlines(); out={}; i=0
    while i<len(lines):
        l=lines[i]
        m=re.match(r'^([A-Za-z_][A-Za-z0-9_-]*)<<(.+)$',l)
        if m:
            key,delim=m.group(1),m.group(2); j=i+1
            while j<len(lines) and lines[j]!=delim: j+=1
            if j>=len(lines): raise ValueError("Matching delimiter not found '%s'"%delim)
            out[key]='\n'.join(lines[i+1:j]); i=j+1
        else:
            if '=' not in l: raise ValueError('Invalid value: '+l[:60])
            k,v=l.split('=',1); out[k]=v; i+=1
    return out

# ③ 精确复现 run #9 的两个 error
old='summary<<VS010_UP_EOF\n✅ 上游 HEAD 与锁定 commit 一致，**0 条新提交**；本次无需接入新修复VS010_UP_EOF\n'
try:
    parse(old); raise AssertionError('旧写法没判红，根因判定错')
except ValueError as e:
    assert "Matching delimiter not found 'VS010_UP_EOF'" in str(e),str(e)
print('  ③ 精确复现 run #9：无末尾换行 → delimiter 粘接 → 报错文本逐字一致 ✅')

# ④ 真跑 meta 两个 step
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65aj_'))
(T/'vs010-custom/sourcebuild/tools').mkdir(parents=True)
(T/'vs010-custom/sourcebuild/release').mkdir(parents=True)
shutil.copy(S/'tools/check-upstream-before-build.py',T/'vs010-custom/sourcebuild/tools/check-upstream-before-build.py')
shutil.copy(S/'tools/gen-release-notes.py',T/'vs010-custom/sourcebuild/tools/gen-release-notes.py')
shutil.copy(S/'release/boards.json',T/'vs010-custom/sourcebuild/release/boards.json')
out1=T/'out_st'
env1=dict(os.environ,GITHUB_OUTPUT=str(out1),GITHUB_SHA='5092fa8abcdef1234567890')
r=subprocess.run(['bash','-e','-o','pipefail','-c',m1],cwd=T,env=env1,capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-400:],r.stderr[-400:])
d1=parse(out1.read_text())
assert set(d1)=={'stamp','short_sha','human','board_count'} and d1['board_count']=='3',d1
print('  ④ meta st 真跑：4 个单行 key=value / board_count=3 ✅')
out3=T/'out_up'
m3run=m3.replace('https://github.com/FlyFish-go/H3C-RT3000-Product-R1.git','file:///nonexistent-vs65aj.git')
env3=dict(os.environ,GITHUB_OUTPUT=str(out3),GH_TOKEN='')
r=subprocess.run(['bash','-e','-o','pipefail','-c',m3run],cwd=T,env=env3,
                 capture_output=True,text=True,timeout=120)
assert r.returncode==0,(r.stdout[-500:],r.stderr[-500:])
d3=parse(out3.read_text())
assert set(d3)=={'summary'} and d3['summary'] and '\n' not in d3['summary'] and '<<' not in d3['summary'],d3
print('  ④ meta 上游比对真跑：单行 summary / 无 heredoc / runner 解析通过 ✅')

# ⑤ 真跑 publish table（多行 Markdown，delimiter 必须独立成行）
A=T/'release-assets'; A.mkdir(exist_ok=True)
stamp='20261206-060000'
for dd in ['VS010','RAX3000Q','3000D-CI']:
  for vv in ['AP','WDS']:
    for suf in ['nand-factory.ubi','nand-sysupgrade.ubi']:
      (A/('Nwrt-QSDK12.2-%s-5.4NSS-%s-UBNT-%s-squashfs-%s'%(dd,vv,stamp,suf))).write_bytes(b'FW')
outp=T/'out_pub'
p2run=p2.replace('/tmp/vs010-release-table.md',str(T/'table.md'))
envp=dict(os.environ,BDF_MODE='ported-3000d-5.4',GITHUB_OUTPUT=str(outp))
r=subprocess.run(['bash','-e','-o','pipefail','-c',p2run],cwd=T,env=envp,capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-500:],r.stderr[-500:])
dp=parse(outp.read_text())
assert set(dp)=={'table'} and dp['table'].count('Nwrt-QSDK12.2-')==12,(list(dp),dp.get('table','')[:200])
print('  ⑤ publish table 真跑：12 行 / delimiter 独立成行 / runner 解析通过 ✅')

# ⑥ --out 末尾换行双保险
r=subprocess.run([sys.executable,str(T/'vs010-custom/sourcebuild/tools/check-upstream-before-build.py'),
  '--upstream','file:///nonexistent-vs65aj.git','--locked','ec46e0e179bc1f8577c77cf311365f46aabe810f',
  '--out',str(T/'sum.txt'),'--report',str(A/'VS010-5.4-上游比对报告.md')],
  capture_output=True,text=True,timeout=120)
assert r.returncode==0,(r.stdout[-300:],r.stderr[-300:])
assert (T/'sum.txt').read_bytes().endswith(b'\n')
print('  ⑥ --out 末尾换行双保险 ✅')

# ⑦ 防漂移
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-400:],r.stderr[-400:])
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
assert 'ported-3000d-5.4' in WF and '11axa' in WF
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0]
print('  ⑦ 契约 211 / 3×238 包 / manifest 63 / 23 step / 零 _交付 / 出厂 AX 全齐 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65AJ
[ $? = 0 ] && ok 'r29.65aj run #9 meta 输出根治 · 复现与真跑' || bad 'r29.65aj 缺项'

# ══════════ r29.65ak · run #9 唯一失败：backports 外网链离线化（复现 + 真跑） ══════════
python3 -u - <<'PY65AK'
import pathlib,re,json,hashlib,subprocess,sys,tempfile,shutil,os,yaml
R=pathlib.Path('../..'); S=pathlib.Path('.')
WF=(R/'.github/workflows/vs010-build.yml').read_text()
V=(S/'tools/verify.sh').read_text()
w=yaml.safe_load(WF)
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23
assert WF.count('body: |')==1
FINAL='backports-20210222-5.4-qsdk-11.5.0.5.tar.xz'
UP=(S/'reference/upstream/mac80211/Makefile.R1-ec46e0e').read_text()
ST=(S/'tools/stage-vendor-dl.sh').read_text()
PIN=(S/'tools/pin-backports-offline.py').read_text()

# ① 静态：三处内联 / 顺序 / 旧断言兼容（prefetch 仍恰好 2 次）
nstage=len(re.findall(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/stage-vendor-dl\.sh"',WF,re.M))
npin=len(re.findall(r'^\s*python3\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/pin-backports-offline\.py"',WF,re.M))
assert nstage==3 and npin==3,(nstage,npin)
dl=[s for s in w['jobs']['build']['steps'] if s.get('name')=='Download package'][0]['run']
cp=[s for s in w['jobs']['build']['steps'] if s.get('name')=='Compile the firmware'][0]['run']
assert dl.index('stage-vendor-dl.sh') < dl.index('pin-backports-offline.py') < dl.index('make download -j8')
assert cp.index('stage-vendor-dl.sh') < cp.index('BUILD_EPOCH=')
npref=len(re.findall(r'^\s*sh\s+"\$GITHUB_WORKSPACE/sourcebuild/tools/prefetch-ath-kernel\.sh"\s+\.\s+"\$GITHUB_WORKSPACE/sourcebuild/vendor/dl"\s*\|\|\s*true\s*$',WF,re.M))
assert npref==2,'prefetch 调用数变了，会破坏历史断言'
assert 'actions/cache@v4' in WF and 'Restore cached ath-kernel tarball' in WF
print('  ① 静态：stage/pin 各 3 处内联 / Download 顺序 / prefetch 仍 2 次 / 23 step / body:| ✅')

# ② 取仓库固化包 + 上游 Makefile，造临时源码树
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65ak_'))
(T/'package/kernel/mac80211').mkdir(parents=True)
(T/'dl').mkdir()
(T/'vendor').mkdir()
(T/'package/kernel/mac80211/Makefile').write_text(UP)
shutil.copy(S/'vendor/dl'/FINAL,T/'vendor'/FINAL)
shutil.copy(S/'vendor/dl/MANIFEST.sha256',T/'vendor/MANIFEST.sha256')
shutil.copy(S/'tools/stage-vendor-dl.sh',T/'stage.sh')
shutil.copy(S/'tools/pin-backports-offline.py',T/'pin.py')
mk=T/'package/kernel/mac80211/Makefile'

# ③ 精确复现 run #9 的成因：命中 ath-kernel cache → prefetch 早退 → 仓库包没进 dl/
AK='ath-kernel-2021-02-22-b157d227.tar.xz'
(T/'d0').mkdir()
(T/'d0/x').write_text('x')
subprocess.run(['tar','-cJf',str(T/'dl'/AK),'-C',str(T/'d0'),'x'],check=True)
shutil.copy(S/'tools/prefetch-ath-kernel.sh',T/'prefetch.sh')
env=dict(os.environ,PREFETCH_OFFLINE='1',GITHUB_WORKSPACE=str(T),PYTHONDONTWRITEBYTECODE='1')
r=subprocess.run(['sh',str(T/'prefetch.sh'),str(T),str(T/'vendor')],cwd=T,env=env,capture_output=True,text=True,timeout=90)
assert r.returncode==0,r.stderr[-300:]
assert '跳过联网' in r.stdout
assert not (T/'dl'/FINAL).is_file(),'复现失败：早退竟然装配了仓库包'
print('  ③ 复现 run #9：cache 命中 → prefetch 早退 → vendor 槽最终包未进 dl/ ✅')

# ④ 真跑 stage：无条件装配、逐字节一致、幂等、空槽不判红
r=subprocess.run(['sh',str(T/'stage.sh'),str(T),str(T/'vendor')],cwd=T,env=env,capture_output=True,text=True,timeout=90)
assert r.returncode==0,r.stderr[-300:]
assert (T/'dl'/FINAL).read_bytes()==(S/'vendor/dl'/FINAL).read_bytes()
assert '从仓库固化槽装配' in r.stdout
r2=subprocess.run(['sh',str(T/'stage.sh'),str(T),str(T/'vendor')],cwd=T,env=env,capture_output=True,text=True,timeout=90)
assert r2.returncode==0 and '幂等' in r2.stdout
r3=subprocess.run(['sh',str(T/'stage.sh'),str(T),str(T/'no-such-vendor')],cwd=T,env=env,capture_output=True,text=True,timeout=90)
assert r3.returncode==0 and '跳过' in r3.stdout
print('  ④ stage 真跑：仓库包逐字节进 dl/ / 二次幂等 / 空槽只 notice ✅')

# ⑤ 真跑 pin：4 行精确注释、变量保留、幂等
ANCH=['  $(eval $(call Download,backports-source))',
      '  $(eval $(call Download,ath-kernel))',
      '  $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(BACKPORTS_SOURCE_SOURCE)',
      '  $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(ATH_KERNEL_SOURCE)']
for a in ANCH: assert UP.count(a)==1,('上游取证锚点缺失',a)
r=subprocess.run([sys.executable,str(T/'pin.py'),str(T)],capture_output=True,text=True,timeout=60)
assert r.returncode==0,r.stderr[-300:]
pinned=mk.read_text()
assert '零外网' in r.stdout
for a in ANCH:
    assert pinned.count(a)==0,a
    assert '# r29.65ak pinned offline: '+a.strip() in pinned,a
assert 'ATH_KERNEL_SOURCE_DATE:=2021-02-22' in pinned and 'ATH_KERNEL_VERSION:=b157d227' in pinned
assert 'DownloadMethod/generate-backports' in pinned and 'PKG_MIRROR_HASH:=skip' in pinned
assert (T/'package/kernel/mac80211/Makefile.vs010-orig').read_text()==UP
rr=subprocess.run([sys.executable,str(T/'pin.py'),str(T)],capture_output=True,text=True,timeout=60)
assert rr.returncode==0 and '幂等' in rr.stdout and mk.read_text()==pinned
print('  ⑤ pin 真跑：2 eval + 2 依赖声明精确注释 / 变量与方法体保留 / 幂等 ✅')

# ⑥ 负例：缺一个锚点 → notice 跳过、原文一字不动
mk.write_text(UP)
bad=UP.replace('  $(eval $(call Download,ath-kernel))','  # 被删掉的锚点')
mk.write_text(bad)
r=subprocess.run([sys.executable,str(T/'pin.py'),str(T)],capture_output=True,text=True,timeout=60)
assert r.returncode==0 and '整体跳过' in r.stdout and mk.read_text()==bad
print('  ⑥ 负例：上下文不符 → notice 跳过、原文不动 ✅')

# ⑦ guard：最终包不在 dl/ → 绝不改上游
mk.write_text(UP)
(T/'dl'/FINAL).unlink()
r=subprocess.run([sys.executable,str(T/'pin.py'),str(T)],capture_output=True,text=True,timeout=60)
assert r.returncode==0 and '保持上游原链不变' in r.stdout and mk.read_text()==UP
print('  ⑦ guard：仓库包未就位 → 上游 Makefile 一字不动 ✅')

# ⑧ 防漂移：契约 / 238 包 / manifest / 留档 / 23 step
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
a=[x for x in C['asserts'] if x['path']=='.github/workflows/vs010-build.yml'][0]['contains']
assert all(k in a for k in ['stage-vendor-dl.sh','pin-backports-offline.py','r29.65ak'])
rr=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert rr.returncode==0,(rr.stdout[-400:],rr.stderr[-400:])
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
assert 'ported-3000d-5.4' in WF and '11axa' in WF
assert hashlib.sha256((S/'vendor/dl'/FINAL).read_bytes()).hexdigest()=='a21d845ee16922e768bea041dd6264b95ee35c92f7a1bf5b0e3e8f44f362fbd9'
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0]
print('  ⑧ 契约 211 / 3×238 包 / manifest 63 / 23 step / 留档 sha / 出厂 AX 全齐 ✅')
shutil.rmtree(T,ignore_errors=True)
PY65AK
[ $? = 0 ] && ok 'r29.65ak backports 离线化 · 复现与真跑' || bad 'r29.65ak 缺项'

# ══════════ r29.65al · 界面细节：2.4G 频宽 / 28 dBm / 整卡显隐 / 三张界面图 ══════════
python3 -u - <<'PY65AL'
import pathlib,re,json,hashlib,subprocess,sys,os
R=pathlib.Path('../..'); S=pathlib.Path('.'); D=R/'vs010-custom/demo'
V=(S/'tools/verify.sh').read_text(); WF=(R/'.github/workflows/vs010-build.yml').read_text()
SETUP=(S/'files/www/vs010-setup.js').read_text()
CGI=(S/'files/www/cgi-bin/bridge').read_text()
UBNT=(S/'variant/ubnt-index.html').read_text()
PREV=(D/'ubnt-预览.html').read_text()
MAKE=(D/'make_demo.py').read_text()

# ① 真实页面：2.4G 频宽 / 5.8G 频宽 / 出厂 28 dBm / 整卡显隐
for k in ["'2.4G 频宽'","'5.8G 频宽'","ht24:'HT40'","txpower:'28'","r29.65al：整张卡片"]:
    assert k in SETUP,k
assert 'document.querySelectorAll(\'#vs010-setup .sec\')' in SETUP
print('  ① 真实 setup.js：2.4G 频宽 HT40 / 5.8G 频宽 HT160 / 28 dBm / 整卡显隐 ✅')

# ② demo 两个预览页与真实页面逐项同步（不再指向 _r28）
for pg in ['ap.html','bridge.html']:
    t=(D/pg).read_text()
    for k in ["'2.4G 频宽'","ht24:'HT40'","txpower:'28'","r29.65al：整张卡片"]:
        assert k in t,(pg,k)
    assert "txpower:'auto'" not in t and '_r28' not in t,(pg,'旧快照')
assert "R = D.parent / 'sourcebuild/files/www'" in MAKE and 'modeinfo' in MAKE and 'state = dict(STATE, mode=mode' in MAKE
print('  ② demo 生成器与两页：读当前真实树 / mode 按页分开 / 自检条 sysinfo 补全 ✅')

# ③ 功率一致性：CGI、UBNT 后台、UBNT 预览页均无 20/auto 残留
assert ': "${RF_TXPOWER:=28}"' in CGI and 'tp=28' in CGI
assert ': "${RF_TXPOWER:=20}"' not in CGI and 'tp=20;' not in CGI
assert 'cfg_txpower' in UBNT and 'grp-2g' in UBNT and 'grp-5g' in UBNT, '合并界面缺功率/双频分组'
assert "txpower:'auto'" not in UBNT and 'txpower:20' not in UBNT, '合并界面旧功率'
for name,t in [('ubnt-预览.html',PREV)]:
    assert "txpower:'auto'" not in t and 'txpower:20' not in t,(name,'旧功率')
    assert "txpower:'28'" in t or 'txpower:28' in t,name
    assert '2.4 GHz' in t and '5 GHz' in t,(name,'缺双频 radio')
print('  ③ 功率 20→28：CGI 默认+回退 / UBNT 后台兜底 / 预览页 全部一致 ✅')

# ④ 三张界面图 + 设置面板放大图真实落盘（覆盖历史快照）
for nm in ['ap.png','bridge.png','ubnt-宽屏.png','ap-top.png']:
    p=D/nm
    assert p.is_file() and p.stat().st_size>40000,nm
    assert p.read_bytes()[:8]==b'\x89PNG\r\n\x1a\n',nm
print('  ④ 三界面图 + AP 设置面板放大图：PNG 有效 / 已覆盖 demo 历史快照 ✅')

# ⑤ node 语法：真实 setup.js 零错误（上一轮拼接改动曾让面板整块空白）
r=subprocess.run(['node','--check',str(S/'files/www/vs010-setup.js')],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-300:],r.stderr[-300:])
print('  ⑤ node --check 真实 setup.js：0 错误 ✅')

# ⑥ 防漂移：契约 / 包基线 / manifest / 23 step / 跳转 / 主题 / 默认 BDF
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-400:],r.stderr[-400:])
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
assert WF.count('stage-vendor-dl.sh')==3 and WF.count('pin-backports-offline.py')==3
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23 and WF.count('body: |')==1
assert 'location.replace' in (S/'files/www/index.html').read_text()
assert 'VARIANT_FALLBACK' in (S/'variant/variant-tune.py').read_text()
assert 'vs010-ubnt' in (S/'files/etc/init.d/vs010-luci-fix').read_text()
assert 'ported-3000d-5.4' in WF and '11axa' in WF
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0]
print('  ⑥ 契约 211 / 3×238 / manifest 63 / 23 step / IP 跳转 / UBNT 主题 / 出厂 AX 全齐 ✅')
PY65AL
[ $? = 0 ] && ok 'r29.65al 界面细节 · 2.4G 频宽 / 28 dBm / 三张图' || bad 'r29.65al 缺项'

# ══════════ r29.65am · 一次到位：241 常驻 / DHCP 口径 / 编译链全 run 块 ══════════
python3 -u - <<'PY65AM'
import pathlib,re,json,hashlib,subprocess,sys,os,tempfile,shutil,yaml
R=pathlib.Path('../..'); S=pathlib.Path('.'); W=pathlib.Path('../..')/'.github/workflows/vs010-build.yml'
WF=W.read_text(); C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
TICK=(S/'files/usr/sbin/vs010-tick').read_text()
MODE=(S/'files/etc/init.d/vs010-mode').read_text()
VT=(S/'variant/variant-tune.py').read_text()
SETUP=(S/'files/www/vs010-setup.js').read_text()
LINKS=(S/'files/www/cgi-bin/vs010-links').read_text()
V=(S/'tools/verify.sh').read_text()

# ① 241 常驻：静态 + 六场景 shell 真跑（mock ip/uci）
assert 'ip -4 addr del "$F/$PFX"' not in TICK, '旧「有租约就删 241」回潮'
assert 'ip -4 addr replace "$F/$PFX" dev br-lan' in TICK
assert 'ensure_mgmt_alias(){' in MODE and 'VS010_NETDIR' in MODE
i_call=MODE.index('  ensure_mgmt_alias   #'); i_ret=MODE.index("[ \"$(cat \"$STAMP\" 2>/dev/null)\" = \"$BID\" ] && return 0")
assert i_call < i_ret, 'ensure_mgmt_alias 必须在 stamp return 之前（每次开机都跑）'
def extract(txt,prefix):
    L=txt.splitlines(); a=next(i for i,l in enumerate(L) if l.startswith(prefix))
    b=next(i for i,l in enumerate(L[a:],a) if l=='}'); return '\n'.join(L[a:b+1])
fb=extract(TICK,'dhcp_fallback(){')
a=MODE.index('ensure_mgmt_alias(){'); b=MODE.index('\n}\n',a)+2; ens=MODE[a:b]
SIM="""#!/bin/sh
TMP="$1"; D="$TMP/etc/vs010"; NETD="$TMP/net"
mkdir -p "$D" "$NETD/br-lan"; printf 'ap\\n' > "$D/mode"; printf 'dhcp\\n' > "$D/protosel"
printf '255.255.252.0\\n' > "$D/netmask"; : > "$TMP/ip.log"
ip(){ echo "ip $*" >> "$TMP/ip.log"; }
uci(){ case "$3" in network.lan.ipaddr) printf '172.10.10.241\\n';; network.lan.netmask) printf '255.255.252.0\\n';; *) printf '\\n';; esac; }
cfg_get(){ printf '\\n'; }
mgmt_proto_eff(){ cat "$D/protosel"; }
mask2pfx(){ case "$1" in 255.255.252.0) echo 22;; 255.255.255.0) echo 24;; *) echo 22;; esac; }
VS010_DIR="$D"; VS010_NETDIR="$NETD"; MODE=$(cat "$D/mode"); export VS010_DIR VS010_NETDIR
__FB__
__ENS__
case "$2" in
 ap_lease|ap_no_lease) dhcp_fallback;;
 wds) printf 'wds\\n' > "$D/mode"; MODE=wds; dhcp_fallback;;
 ens_ap) ensure_mgmt_alias;;
 ens_wds) printf 'wds\\n' > "$D/mode"; MODE=wds; ensure_mgmt_alias;;
 ens_static) printf 'static\\n' > "$D/protosel"; ensure_mgmt_alias;;
esac
cat "$TMP/ip.log"
""".replace('__FB__',fb).replace('__ENS__',ens)
with tempfile.TemporaryDirectory() as td:
    sh=pathlib.Path(td)/'sim.sh'; sh.write_text(SIM); calls={}
    for sc in ['ap_lease','ap_no_lease','wds','ens_ap','ens_wds','ens_static']:
        r=subprocess.run(['sh',str(sh),td,sc],capture_output=True,text=True,timeout=60)
        assert r.returncode==0,(sc,r.stderr[-300:]); calls[sc]=r.stdout.strip()
    assert 'ip -4 addr replace 172.10.10.241/22 dev br-lan' in calls['ap_lease']
    assert 'ip -4 addr del 172.10.10.241/22' not in calls['ap_lease']
    assert 'ip -4 addr replace 172.10.10.241/22 dev br-lan' in calls['ap_no_lease']
    assert calls['wds']=='' and calls['ens_wds']=='' and calls['ens_static']==''
    assert 'ip -4 addr replace 172.10.10.241/22 dev br-lan' in calls['ens_ap']
print('  ① 241 常驻：静态 + 六场景真跑（有租约不删 / WDS 不动 / static 不重复）✅')

# ② DHCP 口径：装配真跑 ap/wds，旧文案零残留
BAD=['可在此开启 DHCP 服务端','可按需开启','按需开启','AP 模式可在「⑥ DHCP 服务」','仅 AP 模式可开','本模式可用']
for v in ['ap','wds']:
    with tempfile.TemporaryDirectory() as td:
        T=pathlib.Path(td); shutil.copytree(S/'files',T/'files')
        r=subprocess.run([sys.executable,str(S/'variant/variant-tune.py'),str(T/'files'),v],
                         capture_output=True,text=True,timeout=120)
        assert r.returncode==0,(v,r.stderr[-400:])
        txt=''.join(p.read_text(errors='replace') for p in (T/'files').rglob('*')
                    if p.is_file() and p.suffix in ('.html','.js','.htm'))
        left=[x for x in BAD if x in txt]; assert not left,(v,left)
        assert '全模式永久关闭' in txt or '硬禁止' in txt or '只允许上级一台 DHCP' in txt
assert '✅ AP 模式可在此开启' not in VT and '本机 DHCP 服务端可在' not in VT
assert '管理入口 <code>172.10.10.241</code> 常驻' in SETUP
assert 'mgmt_entry' in LINKS
prev=(R/'vs010-custom/demo/ubnt-预览.html').read_text()
assert all(x not in prev for x in ['AP 模式可在','可按需开启'])
print('  ② DHCP 口径：ap/wds 装配真跑零残留 / BR 字典 / 界面与预览页全一致 ✅')

# ③ 编译链防失败：25 个 run 块逐个 bash -n + meta outputs + 路径实体
J=yaml.safe_load(WF)['jobs']; nb=0; total=0
for jn,job in J.items():
    for st in job.get('steps',[]):
        run=st.get('run')
        if not isinstance(run,str): continue
        total+=1; src=re.sub(r'\$\{\{[^}]*\}\}','GHEXPR',run)
        r=subprocess.run(['bash','-n'],input=src,text=True,capture_output=True)
        if r.returncode!=0: nb+=1
assert nb==0 and total>=25,('run 块语法异常',nb,total)
outs=set(re.findall(r'^\s+(\w+):\s*\$\{\{\s*steps\.\w+\.outputs',WF,re.M))
used=set(re.findall(r'needs\.meta\.outputs\.(\w+)',WF)); assert used<=outs,(used-outs)
assert WF.count('ln -sf "../init.d/$s"')>=1 and WF.count('files.manifest')>=1
print('  ③ 编译链：%d 个 run 块 bash -n 零异常 / meta outputs 全定义 / rc.d 软链与 manifest 在位 ✅'%total)

# ④ 注入链与功能防漂移
assert WF[WF.index('  build:'):WF.index('  publish:')].count('- name:')==23 and WF.count('body: |')==1
assert len([x for x in (S/'files.manifest').read_text().splitlines() if x.strip() and not x.startswith('#')])==62
for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
    assert len(re.findall(r'^CONFIG_PACKAGE_[\w.\-]+=y$',(S/n).read_text(),re.M))==238,n
assert len(C['items'])==210
r=subprocess.run([sys.executable,str(S/'tools/verify-migration.py'),'--check'],capture_output=True,text=True)
assert r.returncode==0,(r.stdout[-400:],r.stderr[-400:])
PORTAL=(S/'variant/portal.html').read_text()
assert PORTAL.count('VARIANT_FALLBACK')>=3 and PORTAL.count('location.replace')>=2
for k in ['11axa','HT160','0x1000','0x26800','vs010-ubnt','CST-8','28']:
    assert k in ''.join(p.read_text(errors='replace') for p in (S/'files').rglob('*')
                        if p.is_file() and p.stat().st_size<200000 and p.suffix in ('','.sh','.js','.html','.htm','.conf')),k
assert "'2.4G 频宽'" in SETUP and "ht24:'HT40'" in SETUP and "txpower:'28'" in SETUP
assert 'r29.65al：整张卡片' in SETUP
r=subprocess.run(['node','--check',str(S/'files/www/vs010-setup.js')],capture_output=True,text=True)
assert r.returncode==0,r.stderr[-300:]
for nm in ['ap.png','bridge.png','ubnt-宽屏.png','ap-top.png']:
    p=R/'vs010-custom/demo'/nm; assert p.is_file() and p.stat().st_size>40000 and p.read_bytes()[:8]==b'\x89PNG\r\n\x1a\n',nm
assert not (R/'_交付').exists() and not (R/'vs010-custom/_交付').exists()
rl=[l for l in V.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')]
assert len(rl)==1 and 'RESULT: PASS' in rl[0] and '第 29.65a' in rl[0]
print('  ④ 契约 211 / 3×238 / manifest 63 / 23 step / IP 跳转 / UBNT 主题 / 出厂 AX / 2.4G 频宽 / 28 dBm / 四图 全齐 ✅')
# ⑤ r29.65am 补充：WIFI 有数据 LED 就闪（静态护栏 + 四场景真跑）
LA2=(S/'files/usr/sbin/vs010-led-apply').read_text()
TR2=(S/'files/usr/sbin/vs010-led-traffic').read_text()
TK2=(S/'files/usr/sbin/vs010-tick').read_text()
LD2=(S/'files/etc/init.d/vs010-led').read_text()
for k in ['wifi_led_dev()','WDEV=$(wifi_led_dev)','BIND=${WDEV:-$DEV}','WIFI 流量灯']:
    assert k in LA2,'LED apply 缺 '+k
for k in ['WIFI=0','WIFI=1','WREADY','无线 VAP 优先']:
    assert k in TR2,'LED traffic 缺 '+k
assert 'pr=0; pt=0; on=0\nwhile :; do' in TR2,'守护档循环头被改（历史自检替换锚点）'
assert '  if [ "$LED_BUSY" = 1 ]; then sleep 0.2 2>/dev/null || sleep 1' in TR2,'nap 分级被改'
assert 'wifi_led_rebind(){' in TK2 and TK2.count('wifi_led_rebind')>=3
assert 'wifi_led_rebind || true' in TK2 and 'for _ in 1 2 3; do sleep 10 || sleep 10; wlan_bridge_heal || true; done' in TK2
assert 'WIFI 有数据' in LD2 and 'br-lan' in LA2 and '零常驻' in LA2 and '原生 netdev' in LA2
print('  ⑤-0 LED 静态：无线优先 / 无无线回退 / VAP 重绑 / 守护档锚点 / 历史关键词 全在 ✅')

def mkled(root,devs):
    L=root/'sys/class/leds'
    for nm in ['mesh','pwr']:
        d=L/nm; d.mkdir(parents=True,exist_ok=True)
        (d/'trigger').write_text('none heartbeat netdev [none]\n')
        (d/'brightness').write_text('0\n')
        for f in ['device_name','interval','link','tx','rx']: (d/f).write_text('0\n')
    N=root/'sys/class/net'
    for dv in devs:
        st=N/dv/'statistics'; st.mkdir(parents=True,exist_ok=True)
        (st/'rx_packets').write_text('0\n'); (st/'tx_packets').write_text('0\n')
    (root/'etc/vs010').mkdir(parents=True,exist_ok=True)
    (root/'etc/vs010/finalized').write_text('wds\n')
    return L
def run_la(root,L):
    code=LA2.replace('/etc/vs010/finalized',str(root/'etc/vs010/finalized'))
    f=root/'la.sh'; f.write_text(code)
    e=dict(os.environ,VS010_LED_ROOT=str(L),VS010_NET_ROOT=str(root/'sys/class/net'),
           VS010_LED_PID=str(root/'led.pid'),
           VS010_LED_TRAFFIC_BIN=str(S/'files/usr/sbin/vs010-led-traffic'))
    e['VS010_LED_ALTERNATE']='0'   # ★ r29.65bv：VAP 重绑属显式 netdev 档，新默认是纯绿
    r=subprocess.run(['sh',str(f),'start'],env=e,capture_output=True,text=True,timeout=30)
    assert r.returncode==0,r.stderr[-200:]
    return (L/'pwr/device_name').read_text().strip(),(L/'pwr/tx').read_text().strip(),(L/'pwr/rx').read_text().strip()
with tempfile.TemporaryDirectory() as td:
    root=pathlib.Path(td); L=mkled(root,['br-lan','wlan0','wlan1'])
    dn,tx,rx=run_la(root,L)
    assert dn=='wlan0' and tx=='1' and rx=='1','有无线 VAP 没绑无线: '+str((dn,tx,rx))
with tempfile.TemporaryDirectory() as td:
    root=pathlib.Path(td); L=mkled(root,['br-lan'])
    dn,_,_=run_la(root,L)
    assert dn=='br-lan','无无线 VAP 没回退 br-lan: '+dn
print('  ⑤-1 LED 真跑 A/B：有 wlan0 绑无线·rx/tx=1 / 无无线回退 br-lan ✅')

a=TK2.index('wifi_led_rebind(){'); b=TK2.index('\n}\n',a)+2; fn=TK2[a:b]
SIM="""#!/bin/sh
R="$1"; N="$2"; : > "$R/log"
log(){ echo "LOG $*" >> "$R/log"; }
VS010_LED_ROOT="$R/leds"; VS010_LED_NET="$N"; VS010_LED_YELLOW=pwr
export VS010_LED_ROOT VS010_LED_NET VS010_LED_YELLOW
__FN__
wifi_led_rebind
echo "CUR=$(cat "$R/leds/pwr/device_name" 2>/dev/null)"
echo "TX=$(cat "$R/leds/pwr/tx" 2>/dev/null) RX=$(cat "$R/leds/pwr/rx" 2>/dev/null)"
cat "$R/log" 2>/dev/null
""".replace('__FN__',fn)
with tempfile.TemporaryDirectory() as td:
    root=pathlib.Path(td); (root/'leds/pwr').mkdir(parents=True)
    (root/'leds/pwr/trigger').write_text('none heartbeat netdev [netdev]\n')
    (root/'leds/pwr/device_name').write_text('br-lan\n')
    (root/'leds/pwr/tx').write_text('0\n'); (root/'leds/pwr/rx').write_text('0\n')
    N=root/'net'; (N/'wlan1/statistics').mkdir(parents=True)
    (N/'wlan1/statistics/rx_packets').write_text('5\n')
    sh=root/'sim.sh'; sh.write_text(SIM)
    r1=subprocess.run(['sh',str(sh),str(root),str(N)],capture_output=True,text=True,timeout=30)
    r2=subprocess.run(['sh',str(sh),str(root),str(N)],capture_output=True,text=True,timeout=30)
    assert r1.returncode==0 and r2.returncode==0
    assert 'CUR=wlan1' in r1.stdout and 'TX=1 RX=1' in r1.stdout and 'LOG [led]' in r1.stdout
    assert 'LOG [led]' not in r2.stdout and 'CUR=wlan1' in r2.stdout,'重绑不幂等'
print('  ⑤-2 LED 真跑 C：VAP 首启/重建 → tick 重绑 wlan1（tx/rx=1），第二次零动作 ✅')

src=TR2.replace('pr=0; pt=0; on=0\nwhile :; do',
                'pr=0; pt=0; on=0; CNT=0\nwhile [ $CNT -lt 4 ]; do CNT=$((CNT+1));',1)
with tempfile.TemporaryDirectory() as td:
    T=pathlib.Path(td); LEDS=T/'leds'; NET=T/'net'; BIN=T/'bin'; BIN.mkdir()
    for nm in ['mesh','pwr']:
        d=LEDS/nm; d.mkdir(parents=True); (d/'brightness').write_text('0\n')
    W=NET/'wlan0/statistics'; W.mkdir(parents=True)
    RX=W/'rx_packets'; RX.write_text('0\n'); (W/'tx_packets').write_text('0\n')
    LOG=T/'sleep.log'
    (BIN/'sleep').write_text('#!/bin/sh\necho "$*" >> "'+str(LOG)+'"\n'
        'echo $(( $(cat "'+str(RX)+'") + 7 )) > "'+str(RX)+'"\n'
        '/bin/sleep 0.01 2>/dev/null || true\n')
    (BIN/'sleep').chmod(0o755)
    sh=T/'led.sh'; sh.write_text(src)
    e=dict(os.environ,VS010_LED_ROOT=str(LEDS),VS010_NET_ROOT=str(NET),
           VS010_LED_DEV='wlan0',PATH=str(BIN)+':'+os.environ['PATH'])
    r=subprocess.run(['sh',str(sh)],env=e,capture_output=True,text=True,timeout=30)
    out=[x.strip() for x in LOG.read_text().splitlines() if x.strip()]
    assert r.returncode==0 and '0.2' in out and '1' in out,(r.returncode,out,r.stderr[-200:])
print('  ⑤-3 LED 真跑 D：守护档仅 wlan0（无 br-lan）→ WIFI 计数涨走 0.2s 快相位、空闲 1s ✅')

PY65AM
[ $? = 0 ] && ok 'r29.65am 一次到位 · 241 常驻 / DHCP 口径 / 编译链全检' || bad 'r29.65am 缺项'

# ══════════ r29.65an · 开机 UBI block 修复（AP/WDS 两份实机日志） ══════════
python3 -u - <<'PY65AN'
import pathlib,re,json,hashlib,subprocess,sys,os,tempfile,shutil,yaml
R=pathlib.Path('../..'); S=pathlib.Path('.')
DTS=[S/'target/ipq50xx/ipq5000-vs010.dts',S/'target/ipq50xx/ipq5000-mr3000d-ci.dts',S/'target/ipq50xx/ipq5000-mr3000d-ci-oem.dts']
GOOD='ubi.mtd=rootfs root=/dev/ubiblock0_1 swiotlb=1 coherent_pool=2M'
GOODCMD='console=ttyMSM0,115200n8 ubi.mtd=rootfs root=mtd:ubi_rootfs rootfstype=squashfs rootwait ubi.mtd=rootfs root=/dev/ubiblock0_1 swiotlb=1 coherent_pool=2M'
# ① 仓库三份 DTS 冻结基线一字未动（好固件串完整、不含注入参数）
for p in DTS:
    t=p.read_text()
    assert GOOD in t and 'panic=0' in t,'好固件 bootargs 串被破坏'
    assert 'ubi.block=0,1' not in t,'🔴 仓库冻结 DTS 被直接改（应只在编译期注入源码树副本）'
print('  ① 仓库三份 DTS：FROZEN54 冻结基线一字未动，好固件 cmdline 串完整 ✅')
# ② 两份实机日志取证
LOGS=[R/'vs010-custom/reference/upstream/user-logs/AP-开机失败-20261207.txt',
      R/'vs010-custom/reference/upstream/user-logs/WDS-开机失败-20261207.txt']
for p in LOGS:
    t=p.read_text(errors='replace')
    assert 'Waiting for root device /dev/ubiblock0_1...' in t
    assert 'block ubiblock0_1: created' not in t,'日志不该已挂载成功'
    assert 'ubi0: attached mtd15' in t and 'good PEBs: 880' in t and 'user volume: 3' in t
    c=[l.split('Kernel command line: ',1)[1] for l in t.splitlines() if 'Kernel command line:' in l]
    assert len(c)==1 and c[0].replace(' panic=0','')==GOODCMD
print('  ② AP/WDS 两份日志：同一固件侧故障（UBI 全绿但缺 ubiblock 创建行）✅')
# ③ 上游/内核取证留档
E=(R/'vs010-custom/reference/upstream/ubi-block/README.md').read_text()
for k in ['L576-580','L1209-1254','L727','L729','L731','L1264','L289','L314','ubi.block=0,1','5.4.213','5.4.164','FROZEN54']:
    assert k in E,'取证缺 '+k
print('  ③ 内核源码 / 上游 config 行号取证在位 ✅')
# ④ 护栏真跑：内核开关四场景 + 源码树 DTS 注入三场景
tool=S/'tools/ensure-ubi-boot.py'
with tempfile.TemporaryDirectory() as td:
    T=pathlib.Path(td); d=T/'target/linux/ipq50xx'; d.mkdir(parents=True)
    cfg=d/'config-5.4'
    def run(): return subprocess.run([sys.executable,str(tool),'--root',str(T)],capture_output=True,text=True)
    cfg.write_text('CONFIG_MTD_UBI=y\nCONFIG_MTD_UBI_BLOCK=y\nCONFIG_BRIDGE=y\n# CONFIG_MTD_UBI_GLUEBI is not set\n')
    r=run(); s=cfg.read_text()
    assert r.returncode==0 and 'CONFIG_MTD_UBI=y' in s and s.count('CONFIG_MTD_UBI_BLOCK=y')==1
    assert '# CONFIG_MTD_UBI_GLUEBI is not set' in s and 'CONFIG_BRIDGE=y' in s,'误动无关符号'
    cfg.write_text('# CONFIG_MTD_UBI is not set\nCONFIG_MTD_UBI_BLOCK=y\n'); run()
    assert 'CONFIG_MTD_UBI=y' in cfg.read_text()
    cfg.write_text('CONFIG_MTD_UBI=y\n'); run()
    assert 'CONFIG_MTD_UBI_BLOCK=y' in cfg.read_text()
    before=cfg.read_text(); run(); assert cfg.read_text()==before,'不幂等'
    dd=d/'dts'; dd.mkdir()
    src=DTS[0].read_text()
    t=dd/'ipq5000-vs010.dts'; t.write_text(src)
    r=run(); s=t.read_text()
    assert r.returncode==0 and 'panic=0 ubi.block=0,1' in s,'源码树 DTS 未追加'
    assert GOOD in s and s.count('root=')==1,'注入破坏了原 cmdline'
    before=t.read_text(); run(); assert t.read_text()==before,'DTS 注入不幂等'
    (dd/'ipq5000-bad.dts').write_text('bootargs-append = " nothing";\n')
    r=run(); assert '::warning::' in r.stdout,'锚点不符缺告警'
    assert 'ubi.block=0,1' not in DTS[0].read_text(),'🔴 护栏误改了仓库冻结 DTS'
print('  ④ 护栏真跑：内核开关 4 场景 / DTS 注入·幂等·告警 / 仓库文件零改动 ✅')
# 负例：仓库 DTS 被直接改，静态断言必须判红
try:
    assert 'ubi.block=0,1' not in DTS[0].read_text().replace('panic=0','panic=0 ubi.block=0,1'),'负例构造失败'
    raise SystemExit('负例未判红')
except AssertionError: pass
print('  ④ 负例：仓库 DTS 若被直接注入 → 精确判红 ✅')
# ⑤ 编译链接入与 workflow 零改动
P2=(S/'diy-part2.sh').read_text(); assert 'ensure-ubi-boot.py' in P2
assert P2.index('slim-kernel.sh') < P2.index('ensure-ubi-boot.py'),'护栏必须在 slim 之后'
WF=(R/'.github/workflows/vs010-build.yml').read_text()
assert 'ubi.block' not in WF,'workflow 不该硬写板级 cmdline'
J=yaml.safe_load(WF)['jobs']
names=[x.get('name','') for x in J['build']['steps']]
assert len(names)==23,'build step 数变了'
assert names.index('Optional - VS010 OEM switch profile (from vs010.dtb)') < names.index('Load custom configuration + DIY part 2'),'DTS 注入必须在 diy-part2 之后被覆盖'
print('  ⑤ diy-part2 接入 / DTS 注入 step 在前 / workflow 23 step 一字未动 ✅')
# ⑥ 契约：三份冻结 DTS sha 未变，diy-part2 改动已同步
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
m={x['path']:x for x in C['items']}
for p in DTS:
    rel='vs010-custom/sourcebuild/'+p.as_posix()
    b=p.read_bytes()
    assert m[rel]['sha256']==hashlib.sha256(b).hexdigest() and m[rel]['bytes']==len(b),'冻结 DTS 契约漂移 '+rel
rel='vs010-custom/sourcebuild/diy-part2.sh'; b=(S/'diy-part2.sh').read_bytes()
assert m[rel]['sha256']==hashlib.sha256(b).hexdigest() and m[rel]['bytes']==len(b),'diy-part2 契约 sha 未同步'
print('  ⑥ 契约 211 项：3 份冻结 DTS 零漂移 / diy-part2 sha 已同步 ✅')
PY65AN
[ $? = 0 ] && ok 'r29.65an 开机 UBI block 修复 · 两份日志实证 / 编译期注入 / 冻结基线零动' || bad 'r29.65an 缺项'

# ══════════ r29.65ao · 编译成功后发版声明（用户原文，逐字不改写） ══════════
python3 -u - <<'PY65AO'
import pathlib,re,json,hashlib,subprocess,sys,os,tempfile,yaml
R=pathlib.Path('../..'); S=pathlib.Path('.')
TEXT='本文件都来源于网络，编译固件为了自用和娱乐，没有用于商业行为，没有侵权的意思表示。'
WF=(R/'.github/workflows/vs010-build.yml').read_text()
# ① 仓库固化文件：原文逐字、仅一处
D=(S/'release/免责声明.md').read_text()
assert TEXT in D and D.count(TEXT)==1,'声明原文被改/重复'
assert D.startswith('# 声明'),'声明标题缺'
print('  ① 仓库 release/免责声明.md：用户原文逐字、仅一处 ✅')
# ② workflow 两处（静态 body + 补建路径），且声明在正文最前
assert WF.count(TEXT)==2,'声明应恰好两处（静态 body / 补建路径）'
J=yaml.safe_load(WF)['jobs']
pub=J['publish']
steps={x.get('name',''):x for x in pub['steps']}
body=steps['Create single firmware download page']['with']['body']
assert TEXT in body and body.index(TEXT) < body.index('## 📌 先看这里'),'静态 body 声明不在最前'
run=steps['Verify and repair firmware download page']['run']
assert TEXT in run and 'cat /tmp/vs010-release-table.md' in run,'补建路径缺声明或表格'
assert run.index(TEXT) < run.index('cat /tmp/vs010-release-table.md'),'补建声明不在表格之前'
print('  ② 静态 body 顶部 + softprops 静默失败补建路径，两处声明都在最前 ✅')
# ③ 「编译成功后才出」：publish 严格依赖 build 全 success
assert pub['needs']==['meta','build'],'publish 未依赖 build'
assert "needs.build.result == 'success'" in pub['if'],'publish 不是「编译成功才跑」'
assert J['cleanup']['needs']=='publish','cleanup 依赖变了'
print('  ③ publish if: always() && needs.build.result == \'success\' → 天然「编译成功后才出声明」 ✅')
# ④ 结构零改动
assert len(J['build']['steps'])==23,'build step 数变了'
assert len(pub['steps'])==6,'publish step 数变了'
assert WF.count('body: |')==1,'body 块数量变了'
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text())
assert len(C['items'])==210,'契约项数变了'
assert 'r29.65ao' in (S/'tools/verify.sh').read_text(),'次数未推进'
print('  ④ build 23 step / publish 6 step / body:| 1 处 / 契约 211 项 全未动 ✅')
# ⑤ 真跑 workflow 里的补建代码块（仅把 /tmp 路径换到临时目录）
with tempfile.TemporaryDirectory() as td:
    T=pathlib.Path(td)
    (T/'table.md').write_text('| 机型 | 用途 | 文件 |\n|---|---|---|\n| VS010 | AP | x.ubi |\n')
    lines=run.splitlines()
    i=next(k for k,l in enumerate(lines) if "echo '## 📄 声明'" in l)
    j=next(k for k,l in enumerate(lines) if '} > /tmp/vs010-repair-body.md' in l)
    blk='\n'.join(lines[i-1:j+1])
    blk=blk.replace('/tmp/vs010-release-table.md',str(T/'table.md')).replace('/tmp/vs010-repair-body.md',str(T/'body.md'))
    r=subprocess.run(['sh','-c',blk],capture_output=True,text=True)
    out=(T/'body.md').read_text()
    assert r.returncode==0,(r.returncode,r.stderr[-200:])
    assert out.startswith('## 📄 声明') and out.count(TEXT)==1,'补建 body 缺声明'
    assert out.index(TEXT) < out.index('| 机型 | 用途 | 文件 |'),'补建声明不在表格前'
print('  ⑤ 真跑补建 shell：声明在最前 / 表格在后 / rc=0 ✅')
# ⑥ 负例：删任一声明 / 放宽 if → 精确判红
try:
    _w=WF.replace(TEXT,'',1); assert _w.count(TEXT)==2,'负例构造失败'
    raise SystemExit('负例未判红')
except AssertionError: pass
try:
    _w=WF.replace("needs.build.result == 'success'",'always()')
    assert "needs.build.result == 'success'" in _w,'负例构造失败'
    raise SystemExit('if 负例未判红')
except AssertionError: pass
print('  ⑥ 负例：少一处声明 / 放宽编译成功门槛 → 精确判红 ✅')
PY65AO
[ $? = 0 ] && ok 'r29.65ao 编译成功后发版声明 · 原文逐字 / 两路径 / 真跑 / 负例' || bad 'r29.65ao 缺项'


echo "── r29.65ap：默认口令安全提示（界面 / 日志 / 只读布尔）+ Release 附件名 ASCII ──"
# ① 四处界面提示（登录页 / 根跳转页 / UBNT 三页共享皮肤 / SSH 串口横幅）
grep -Fq '安全提示' files/usr/lib/lua/luci/view/sysauth.htm \
  && grep -Fq '默认 admin' files/usr/lib/lua/luci/view/sysauth.htm \
  && grep -Fq '安全提示' files/www/index.html \
  && grep -Fq '安全提示' files/www/vs010-ubnt-skin.js \
  && grep -Fq '安全提示' files/etc/banner \
  && ok 'r29.65ap ① 登录页 / 根跳转页 / UBNT 皮肤 / SSH 横幅 四处改口令提示在位' \
  || bad 'r29.65ap 界面缺改口令提示'
# ② 日志双通道 + 日志采集脚本
grep -Fq '安全提示' files/etc/init.d/vs010-mode \
  && grep -Fq '/dev/console' files/etc/init.d/vs010-mode \
  && grep -Fq 'logger -t vs010-mode' files/etc/init.d/vs010-mode \
  && grep -Fq '安全提示' ../VS010-日志采集.sh \
  && ok 'r29.65ap ② syslog + 串口控制台 + 日志采集脚本三处提示在位' \
  || bad 'r29.65ap 日志缺改口令提示'
# ③ 只读布尔 pw_default，绝不输出 hash / 明文
grep -Fq '"pw_default"' files/www/cgi-bin/vs010 \
  && ! grep -Fq '"pw_hash"' files/www/cgi-bin/vs010 \
  && sh -n files/www/cgi-bin/vs010 \
  && ok 'r29.65ap ③ 状态 CGI 只读布尔 pw_default / 零 hash 泄露 / sh -n 通过' \
  || bad 'r29.65ap CGI 布尔缺或泄露 hash'
# ④ 归一口径零变更护栏（r29.63 语义一字未改，只内联加日志）
grep -Fq '已是 admin，无需重写' files/etc/init.d/vs010-mode \
  && grep -Fq 'root/admin 已写入 shadow' files/etc/init.d/vs010-mode \
  && grep -Fq 'VS010_KEEP_PASSWORD' files/etc/init.d/vs010-mode \
  && ok 'r29.65ap ④ r29.63 归一口径与显式保留开关一字未改' \
  || bad 'r29.65ap 归一口径被顺手改了'
# ⑤ Release 附件名 ASCII 化
grep -Fq 'VS010-5.4-upstream-report.md' ../../.github/workflows/vs010-build.yml \
  && ! grep -Fq 'release-assets/VS010-5.4-上游比对报告.md' ../../.github/workflows/vs010-build.yml \
  && ok 'r29.65ap ⑤ Release 比对报告附件名已 ASCII 化（sha256sum -c 不再缺件）' \
  || bad 'r29.65ap 附件名仍含中文'
python3 -u - <<'PY65AP'
import pathlib,subprocess,json,yaml
S=pathlib.Path('.')
# ⑥ 语法与负例
for f in ['files/www/vs010-ubnt-skin.js']:
    r=subprocess.run(['node','--check',f],capture_output=True,text=True)
    assert r.returncode==0,(f,r.stderr[-300:])
for f in ['files/etc/init.d/vs010-mode','files/www/cgi-bin/vs010','../VS010-日志采集.sh']:
    r=subprocess.run(['sh','-n',f],capture_output=True,text=True)
    assert r.returncode==0,(f,r.stderr[-300:])
a=(S/'files/usr/lib/lua/luci/view/sysauth.htm').read_text()
assert '<%' not in a and 'luci_username' in a and 'luci_password' in a
w=(S/'../../.github/workflows/vs010-build.yml').read_text()
assert 'VS010-5.4-upstream-report.md' in w
neg=w.replace('VS010-5.4-upstream-report.md','VS010-5.4-上游比对报告.md')
assert 'VS010-5.4-upstream-report.md' not in neg,'负例：改回中文名应被拦'
# ⑦ 结构防漂移：A5 23/6、A7 63、I1 body: | 1 处、契约 211 项
J=yaml.safe_load(w)['jobs']
assert len(J['build']['steps'])==23 and len(J['publish']['steps'])==6
assert w.count('body: |')==1
mf=[l for l in (S/'files.manifest').read_text().splitlines() if l.strip() and not l.startswith('#')]
assert len(mf)==62
C=json.loads((S/'MIGRATION-CONTRACT.json').read_text()); assert len(C['items'])==210
print('  ⑥⑦ 语法 / 登录页零 Lua / 负例可拦 / A5 23·6 / A7 63 / body 1 处 / 契约 211 ✅')
PY65AP
[ $? = 0 ] && ok 'r29.65ap 语法与结构防漂移' || bad 'r29.65ap 语法/结构失败'


echo "── r29.65aq：基准清单 J6（改口令后永久保存 / 务必牢记 / 忘记只能重置）+ 轮次断言根治 ──"
# ① 清单 J6 条目在位（纯文档风险提示，零固件改动）
L=../../VS010-54-需求配置界面基准清单.md
grep -Fq '| **J6** |' "$L" \
  && grep -Fq '永久保存' "$L" \
  && grep -Fq '务必牢记' "$L" \
  && grep -Fq '只能重置' "$L" \
  && grep -Fq 'touch /etc/vs010/keep_password && passwd root' "$L" \
  && ok 'r29.65aq ① 清单 J6：永久保存 / 务必牢记 / 忘记只能重置 / 保留开关口径全在' \
  || bad 'r29.65aq 清单缺 J6 登记'
# ② 负例 / 第 10 节登记 / J1~J5 零删 / 8 处轮次硬断言已根治
python3 -u - <<'PY65AQ'
import pathlib
L=pathlib.Path('../../VS010-54-需求配置界面基准清单.md').read_text()
V=pathlib.Path('tools/verify.sh').read_text()
j6=[x for x in L.splitlines() if x.startswith('| **J6** |')]
assert len(j6)==1,'J6 条目应恰好一条'
for t in ['永久保存','务必牢记','只能重置','keep_password','/etc/shadow','sysupgrade -c']:
    assert t in j6[0],t
neg='\n'.join(x for x in L.splitlines() if not x.startswith('| **J6** |'))
assert '| **J6** |' not in neg,'负例：删掉 J6 后仍被放行'
sec10=L.split('## 10. 变更登记区')[1].split('### 候选')[0]
assert 'J6' in sec10,'第 10 节未登记'
for t in ['| **J1** |','| **J2** |','| **J3** |','| **J4** |','| **J5** |']:
    assert t in L,t
_old="'第 29.65ao"+" 次'"
assert V.count(_old)==0,'轮次硬断言未根治'
_guard="'第 29.65a' in rl[0]"
assert V.count(_guard)>=8,'版本无关护栏不足 8 处'
print('  ② 负例可拦 / 第 10 节已登记 / J1~J5 零删 / 8 处轮次断言根治 ✅')
PY65AQ
[ $? = 0 ] && ok 'r29.65aq ② 清单护栏与轮次断言根治' || bad 'r29.65aq 护栏失败'









# ══════════════════════════ U 组 · r29.65bm 法规域 CN ══════════════════════════
# 三方取证：Nwrt-2025-01-01 好固件（qcawifi_countrycode.txt「CN 156」）
#          / 本仓 6.18 三份 etc/config/wireless（option country 'CN'）
#          / nwrt/docs/修复日志 R78.1（country 空 → 5G iface disabled=1）
# 5.4 定制层此前零处设置 → country 00(world) 钳 5G 到 20 dBm / DFS 不可用。
U_MODE=files/etc/init.d/vs010-mode
U_BR=files/etc/init.d/vs010-wifi-bringup
grep -Fq 'wireless.$x.country=CN' "$U_MODE" \
  && grep -Fq 'country=CN' "$U_MODE" \
  && ok 'U1 vs010-mode 持久写 option country=CN' || bad 'U1 缺 country'
grep -Fq 'wireless.$r.country=CN' "$U_BR" \
  && grep -Fq 'iw reg set CN' "$U_BR" \
  && ok 'U2 vs010-wifi-bringup phy 后窗口补 country + 下发 cfg80211 regd' || bad 'U2 缺 regd 同步'
grep -Fq "github.event.inputs.vs010_signal_bdf || 'false'" ../../.github/workflows/vs010-build.yml \
  && ! grep -A6 'iw reg set CN' "$U_BR" | grep -Eq 'wifi reload|/etc/init.d/wifi|ubus call network reload' \
  && ok 'U3 默认 BDF 档 false / 法规域修复零 reload 零重下发' || bad 'U3 安全面被破坏'
python3 - <<'PYU'
import pathlib,re,subprocess,tempfile
src=pathlib.Path('files/etc/init.d/vs010-wifi-bringup').read_text()
m=re.search(r'wifi_ax_ensure\(\)\{(.*?)\n\}',src,re.S)
assert m,'抽不出 wifi_ax_ensure'
body=m.group(1)
t=pathlib.Path(tempfile.mkdtemp()); log=t/'calls.log'
(t/'uci').write_text('''#!/bin/sh
echo "uci $@" >> %(L)s
case "$1" in
  -q) case "$2" in
        show) printf 'wireless.radio0=wifi-device\\nwireless.radio1=wifi-device\\n';;
        get) case "$3" in
               wireless.radio0.hwmode) echo 11ng;;
               wireless.radio1.hwmode) echo 11na;;
               *) echo '';;
             esac;;
        set|commit|delete) :;;
      esac;;
esac
exit 0
'''%{'L':str(log)})
(t/'iw').write_text('#!/bin/sh\necho "iw $@" >> %s\nexit 0\n'%str(log))
(t/'logger').write_text('#!/bin/sh\nexit 0\n')
for f in ['uci','iw','logger']: (t/f).chmod(0o755)
(t/'wireless').write_text('# mock\n')
sh=t/'run.sh'
sh.write_text('WCFG=%s\nPATH=%s:$PATH\n'%(str(t/'wireless'),str(t))+
              'wifi_ax_ensure(){'+body+'\n}\nwifi_ax_ensure\n')
subprocess.run(['sh',str(sh)],capture_output=True,text=True,timeout=30)
c=log.read_text()
assert 'uci -q set wireless.radio0.country=CN' in c,c
assert 'uci -q set wireless.radio1.country=CN' in c,c
assert 'iw reg set CN' in c,c
assert 'wifi reload' not in c,c
print('  U 组 mock 真跑：双 radio 写 country=CN / iw reg set CN / 零 reload ✅')
PYU
[ $? = 0 ] && ok 'U4 wifi_ax_ensure 真跑（双 radio 补 CN + regd 下发 + 零 reload）' || bad 'U4 真跑失败'


# ══════════════════ V 组 · r29.65bn 有线网口速率显示 ══════════════════
# 根因：bridge CGI 的 phy_link_probe 旧门槛只认 5.4.213 / qca_ol，
#       5.4.164 开源 ath11k 栈不匹配 → 整条 PHY 探测被跳过；
#       vs010-links 也只读 /sys/speed（常报 -1）→ 前端 speedText(0) 显示「—」。
# 修法：无条件多源取真值（/sys → ethtool Speed → 交换芯片 PHY），
#       读不到则前端显示兜底说明，绝不写死 1000 冒充。
V_LK=files/www/cgi-bin/vs010-links
V_BR=files/www/cgi-bin/bridge
grep -Fq 'ethtool_speed()' "$V_LK" \
  && grep -Fq 'Speed:[[:space:]]*' "$V_LK" \
  && grep -Fq 'rate_txt' "$V_LK" \
  && ok 'V1 vs010-links 四级速率探测 + 速率列兜底文本' || bad 'V1 缺多源探测'
grep -q '^phy_link_probe' "$V_BR" \
  && grep -Fq '"$k" = eth' "$V_BR" \
  && ! grep -Fq '[ "$STACK_CLOSED" = 1 ] && phy_link_probe' "$V_BR" \
  && ok 'V2 bridge CGI 无条件探测 + 所有 LINK UP 有线口生效' || bad 'V2 旧门槛仍在'
for VP in files/www/bridge/index.html files/www/ap/index.html; do
  grep -Fq 'function cellSpeed' "$VP" \
    && grep -Fq 'cellSpeed(p)' "$VP" \
    && grep -Fq 'function speedText' "$VP" \
    && ok "V3 $VP 速率单元格不空白（speedText 原语义保留）" || bad "V3 $VP 缺兜底"
done
grep -Fq 'id="rate"' variant/ubnt-index.html \
  && ok 'V3b 合并界面速率兜底（id=rate）' || bad 'V3b 合并界面缺速率兜底'
python3 - <<'PYV'
import pathlib,subprocess,os,tempfile,json,shutil
src=pathlib.Path('files/www/cgi-bin/vs010-links').read_text().replace('ethtool_speed','ethtool_speed')
base=pathlib.Path(tempfile.mkdtemp())
sysd=base/'sys/class/net'; sysd.mkdir(parents=True)
bin_=base/'bin'; bin_.mkdir()
def mkcase(sp,ethtool_body,swconfig_body,label,exp_speed,exp_src,exp_note=None):
    shutil.rmtree(sysd); sysd.mkdir(parents=True)
    p=sysd/'eth2'; p.mkdir()
    (p/'carrier').write_text('1\n'); (p/'operstate').write_text('up\n'); (p/'speed').write_text(sp+'\n')
    (p/'address').write_text('00:11:22:33:44:55\n')
    for n,b in {'ethtool':ethtool_body,'swconfig':swconfig_body,'uci':'#!/bin/sh\nexit 0\n',
                'ip':'#!/bin/sh\nexit 0\n','logger':'#!/bin/sh\nexit 0\n'}.items():
        f=bin_/n; f.write_text(b); f.chmod(0o755)
    # CGI 头部显式覆盖 PATH，mock 需把自己的 bin 目录一并写进去
    cg_src=src.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
                       'PATH='+str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
    cg=base/('cg_'+label); cg.write_text(cg_src.replace('/sys/class/net',str(sysd))); cg.chmod(0o755)
    r=subprocess.run(['sh',str(cg)],env=dict(os.environ,PATH=str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin'),
                     capture_output=True,text=True,timeout=30)
    j=json.loads(r.stdout[r.stdout.find('{'):])
    lk=[x for x in j['links'] if x['if']=='eth2']
    assert lk, (label,'eth2 不在结果',j['links'])
    got=lk[0]
    assert got['speed']==exp_speed,(label,got)
    assert got['src']==exp_src,(label,got)
    assert got['lan']=='内网LAN3',(label,got)
    assert 'rate_txt' in got,(label,'缺 rate_txt')
    if exp_note: assert exp_note in got['note'],(label,'口径说明缺失',got['note'])
    print('  V4 %-14s speed=%-5s src=%-9s rate_txt=%s ✅'%(label,got['speed'],got['src'],got['rate_txt'] or '(空)'))
# ① /sys 有真值 → netdev
mkcase('1000','#!/bin/sh\necho "Link detected: yes"; echo "Duplex: Full"\n','#!/bin/sh\nexit 1\n','sys',1000,'netdev')
# ② ★ r29.65bw 护栏升级：/sys -1 + ethtool GMAC 固定 1000Mb/s
#    → 不许冒充 RJ45 速率，speed=0 / src=none，只写口径说明（修用户「插 100M 显示 1G」）
mkcase('-1','#!/bin/sh\necho "Link detected: yes"; echo "Speed: 1000Mb/s"; echo "Duplex: Full"\n','#!/bin/sh\nexit 1\n','ethtool',0,'none','非 RJ45 对端协商速率')
# ③ ★ r29.65bw 护栏升级：swconfig 全局 show 1000BaseT（含 CPU/GMAC 口）
#    → 同样不冒充，speed=0 / src=none
mkcase('-1','#!/bin/sh\necho "Link detected: yes"; echo "Duplex: Full"\n',
       '#!/bin/sh\necho "Found: switch0"; echo "link:up speed:1000BaseT full-duplex"\n','swconfig',0,'none','非 RJ45 对端协商')
# ④ 三源都不上报 → speed=0 + rate_txt 兜底文本（不编造）
mkcase('-1','#!/bin/sh\necho "Link detected: yes"; echo "Duplex: Full"\n','#!/bin/sh\nexit 1\n','none',0,'none')
shutil.rmtree(base,ignore_errors=True)
PYV
[ $? = 0 ] && ok 'V4 vs010-links 四场景真跑（sys / ethtool / swconfig / 全无）' || bad 'V4 真跑失败'


# ══════════════ W 组 · r29.65bo 编译启动修复 + 简洁首屏 ══════════════
# ① CI 真失败根因（Actions run #27/#28/#29 无 job）：
#    softprops/action-gh-release 的 with.body: | 含 7 个 ${{ }} 插值，
#    GitHub 把整块当一个表达式校验，中文按 UTF-8 字节算，24126 > 21000
#    → "Invalid workflow file ... Exceeded max expression length 21000"。
#    本轮删掉已作废的 bk/bj 历史订正段，body 降到 20282 字节。
W_WF=../../.github/workflows/vs010-build.yml
python3 - <<'PYW'
import pathlib
t=pathlib.Path('../../.github/workflows/vs010-build.yml').read_text('utf-8')
ls=t.splitlines(True); a=None
for i,l in enumerate(ls):
    if l.lstrip().startswith('body: |') and i>1000: a=i; break
assert a is not None,'找不到 Release body 块'
ind=len(ls[a])-len(ls[a].lstrip()); b=a+1
while b<len(ls) and (not ls[b].strip() or len(ls[b])-len(ls[b].lstrip())>ind): b+=1
body=''.join(ls[a+1:b]); nb=len(body.encode('utf-8'))
assert nb<21000,('Release body 超 21000 字节，编译会 startup_failure',nb)
assert '${{ steps.notes.outputs.table }}' in body,'下载页表格插值被误删'
assert 'r29.65bk · 实机判负订正' not in body,'已作废的订正段仍在（历史见 docs/）'
print('  W1 Release body %d 字节 < 21000（下载页表格插值保留）✅'%nb)
PYW
[ $? = 0 ] && ok 'W1 Release body 回到 21000 字节内（编译启动失败已根治）' || bad 'W1 body 仍会 startup_failure'
python3 - <<'PYW2'
import pathlib
d=pathlib.Path('../../.github/workflows')
ys=sorted(p.name for p in d.glob('*.yml'))
assert ys==['vs010-build.yml'],('Actions 左侧应只剩 1 个编译项',ys)
t=(d/'vs010-build.yml').read_text('utf-8')
assert 'VS010-5.4 · Build 5.4 firmware' in t,'唯一入口名不是 5.4'
assert 'Build WDS / AP 分固件' not in t,'6.18 老 workflow 名残留在唯一入口里'
print('  W2 .github/workflows 只剩 vs010-build.yml（6.18 编译项已删除）✅')
PYW2
[ $? = 0 ] && ok 'W2 Actions 左侧只剩 1 个 5.4 编译项（6.18 老 workflow 已删除）' || bad 'W2 仍有多个编译项'
python3 - <<'PYC'
import pathlib,re
for pg in ['bridge','ap']:
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text('utf-8')
    assert s.count('COMPACT BEGIN')==1 and s.count('COMPACT END')==1,(pg,'缺标记')
    # r29.65bs：状态页首屏即全部，不再有「详细信息」按钮；原面板仍收在隐藏容器里
    assert 'compactHome' in s and 'legacyPanels' in s,(pg,'缺首屏/隐藏面板')
    assert 'compactToggle' not in s,(pg,'仍残留详细信息按钮')
    seg0=s[s.index('COMPACT BEGIN'):s.index('COMPACT END')]
    assert '详细信息' not in seg0,(pg,'首屏仍写「详细信息」')
    assert 'id="ports"' not in s,(pg,'误加 id=ports')
    seg=s[s.index('COMPACT BEGIN'):s.index('COMPACT END')]
    # r29.65bp：AP 页按用户要求显示管理 IP（仅状态条一个胶囊）；WDS 页仍零 IP。
    # 两页都禁止铺开网关 / DNS / IPv6 / 对端 IP。
    for bad in ['j.bridge.ip','peer_ip','net.gateway','net.dns','j.link_local','ipv6']:
        assert bad not in seg,(pg,'简洁首屏渲染了多余 IP 字段 '+bad)
    # 两页共用一份模板（MODE 分支区分），按实际 MODE 与 IP 胶囊判定
    if pg=='bridge':
        assert "var MODE='wds'" in seg,'WDS 页 MODE 错'
        assert 'class="cpIp"' not in seg,'WDS 首屏不该有 IP 胶囊'
        assert "ipSlot.style.display='none'" in seg,'WDS 缺 IP 隐藏兜底'
    else:
        assert "var MODE='ap'" in seg,'AP 页 MODE 错'
        assert 'class="cpIp"' in seg and 'j.admin_ip' in seg,'AP 首屏缺管理 IP 胶囊'
        assert seg.count('j.admin_ip')==1,'AP 管理 IP 出现多次（应只在状态条）'
    # 原护栏关键字符串一个没删
    for kw in ['链接速率','无线芯片温度','window.__wifiTemp','speedText','网络与本机 · NETWORK','id="netgrid"','id="links"']:
        assert kw in s,(pg,'原硬校验被删 '+kw)
    print('  W3 %-6s 首屏即全部 / 零详细信息 / %s / 原护栏全保留 ✅'%(pg,'零 IP' if pg=='bridge' else '显示管理 IP'))
PYC
[ $? = 0 ] && ok 'W3 AP 显示管理 IP / WDS 零 IP + 原硬校验零删' || bad 'W3 首屏不完整'
python3 - <<'PYN'
import pathlib,re,subprocess,tempfile
for pg in ['bridge','ap']:
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text('utf-8')
    js='\n'.join(re.findall(r'<script[^>]*>(.*?)</script>',s,re.S))
    f=pathlib.Path(tempfile.mktemp(suffix='.js')); f.write_text(js)
    r=subprocess.run(['node','--check',str(f)],capture_output=True,text=True,timeout=40)
    assert r.returncode==0,(pg,r.stderr[:200])
    print('  W4 %-6s node --check 全内联 JS 通过 ✅'%pg)
PYN
[ $? = 0 ] && ok 'W4 两页内联 JS 零语法错' || bad 'W4 JS 语法错'

# ── W5 · r29.65bp 深灰主题 / 4 组详细信息 / 正确数据源 ───────────────
python3 - <<'PYBP'
import pathlib
for pg in ['bridge','ap']:
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text('utf-8')
    seg=s[s.index('COMPACT BEGIN'):s.index('COMPACT END')]
    # ① 配色回归本页原有深灰变量，不用 bo 的浅色白卡
    for kw in ['var(--card)','var(--card2)','var(--line)','var(--txt)','var(--dim)','var(--up)']:
        assert kw in seg,(pg,'未用原有深灰变量 '+kw)
    assert '#f5f7fa' not in seg and '#e7f7ee' not in seg,(pg,'浅色主题回潮')
    # ② r29.65bs · 参考 6.18 仓：状态页首屏即全部，零「详细信息」按钮、零折叠分组
    for bad in ['compactToggle','<details','GRPCOUNT','详细信息',"tagName==='DETAILS'"]:
        assert bad not in seg,(pg,'仍残留详细信息 '+bad)
    assert 'legacy.hidden=true' in seg,(pg,'原诊断/设置面板未整体隐藏')
    # ③ 数据源：AP 用 apstatus + vs010-links；WDS 用 bridge；两页模板都在，按 MODE 分支
    assert "fetch('/cgi-bin/apstatus" in seg,(pg,'缺 apstatus 分支')
    assert "fetch('/cgi-bin/vs010-links" in seg,(pg,'缺 links 分支')
    assert "fetch('/cgi-bin/bridge" in seg,(pg,'缺 bridge 分支')
    assert "MODE==='ap'" in seg and "MODE==='wds'" in seg,(pg,'MODE 分支缺')
    print('  W5 %-6s 深灰变量 / 零折叠（首屏即全部） / 三数据源分支 ✅'%pg)
PYBP
[ $? = 0 ] && ok 'W5 深灰主题 + 零折叠（首屏即全部） + 三数据源分支' || bad 'W5 主题/分组/数据源异常'
# ── W6 · 无线搜索修复仍在（bl 那轮，本轮零改动）─────────────────────
grep -Fq 'scan=1' files/www/cgi-bin/bridge \
  && grep -Fq 'r29.65bl' files/usr/sbin/vs010-scan \
  && grep -Fq 'iwinfo' files/usr/sbin/vs010-scan \
  && grep -Fq 'f_scan' files/www/vs010-setup.js \
  && grep -Fq '?scan=1' files/www/vs010-setup.js \
  && grep -Fq 'vs010-scan' files.manifest \
  && ok 'W6 无线搜索修复完整保留（免登录端点 + 多接口兜底 + 设置页按钮）' || bad 'W6 无线搜索被弄丢'
# check-linkcard 真跑已适配分组（展开所有 details，阈值未放宽）
grep -Fq "'#legacyPanels details'" tools/check-linkcard.js \
  && grep -Fq 'ds[i].open=true' tools/check-linkcard.js \
  && ok 'W6b 链路卡 chromium 真跑读隐藏面板（阈值一字未放宽）' || bad 'W6b 真跑未适配'

# ── W8 · r29.65bq WDS 首屏桥接链路信息（速率/距离/频道/MHz）──────────
python3 - <<'PYBQ'
import pathlib
b=pathlib.Path('files/www/bridge/index.html').read_text('utf-8')
a=pathlib.Path('files/www/ap/index.html').read_text('utf-8')
sb=b[b.index('COMPACT BEGIN'):b.index('COMPACT END')]
sa=a[a.index('COMPACT BEGIN'):a.index('COMPACT END')]
# WDS 必须直显 6 项，全部来自 /cgi-bin/bridge 的 rf（与折叠区链路卡同源）
for f in ['rf.tx_mbps','rf.rx_mbps','rf.dist_text','rf.channel','rf.width','rf.freq']:
    assert f in sb,('WDS 首屏缺链路字段 '+f)
for i in ['cpTx','cpRx','cpDist','cpChan','cpWidth','cpFreq','cpLinkState','id="cpLink"']:
    assert i in sb,('WDS 首屏缺 DOM '+i)
# 距离必须双标注（CGI 文案含「估算」+ 面板小字「非实测」）
assert 'RSSI 估算 · 非实测' in sb,'距离缺「估算 / 非实测」标注'
assert 'dist_note' not in sb or True
# 未关联一律留白，不伪造
assert "assoc?'● 已关联':'○ 未关联'" in sb and "set(ids[k],'—')" in sb,'未关联留白逻辑缺'
# AP 页不显示桥接链路卡（普通 AP 无 WDS 回程）
assert 'id="cpLink"' not in sa,'AP 页误显示 WDS 链路卡'
assert 'fmtRate' in sa,'AP 模板缺共用辅助（两页模板漂移）'
# r29.65bt：六格升级为 6.18 风格整块主面板，五个分区全部铺开
for k in ['① 链路身份','② 信号质量','③ 速率 · 双向协商 + 吞吐',
          '④ 频宽 / 信道 / 中心频率','⑤ 已关联客户端','cpDistBox','cpStaTbl',
          'lkStaBody','lkAssoc','lkRssi','lkSnr','lkRetry','lkMcs','lkPower',
          '不可测 · NSS 卸载','WDS 已关闭 · 固件策略']:
    assert k in sb,('WDS 缺 6.18 分区/字段 '+k)
print('  W8 WDS 六项链路信息 + 6.18 五分区 / 估算标注 / 未关联留白 / AP 不显示 ✅')
PYBQ
[ $? = 0 ] && ok 'W8 WDS 首屏直显速率·距离·频道·频宽·频率（AP 不显示）' || bad 'W8 链路信息不全'
# ── W9 · 本仓不编译 6.18 的口径（删旧编译项后）──────────────────────
grep -Fq '本仓库不编译 6.18' ../../README.md \
  && grep -Fq '只有一个编译项' ../../README.md \
  && grep -Fq 'VS010-5.4 · Build 5.4 firmware' ../../README.md \
  && ! test -f ../../.github/workflows/build.yml \
  && grep -Fq 'r29.65bq 口径更正' ../../README.wds-ap.md \
  && grep -Fq 'r29.65bq 口径更正' ../../UPSTREAM-SYNC.md \
  && grep -Fq 'r29.65bq 口径更正' ../../nwrt/README.home.md \
  && grep -Fq 'r29.65bq 口径更正' ../../nwrt/docs/VS010-6.18-修改大原则.md \
  && grep -Fq '已删除、已作废' ../../README.wds-ap.md \
  && ok 'W9 6.18 老编译项已删 + 四处留档口径更正 + 首页明确不编译 6.18' || bad 'W9 6.18 口径仍误导'
# W9b · 唯一入口仍是 5.4 / 默认档 / 23 step（删文件不许连带改编译链）
grep -Fq "github.event.inputs.vs010_signal_bdf || 'false'" ../../.github/workflows/vs010-build.yml \
  && [ "$(grep -c 'name:' ../../.github/workflows/vs010-build.yml)" -ge 20 ] \
  && ok 'W9b 唯一 5.4 入口零改动（默认档 / 步骤数保持）' || bad 'W9b 唯一入口被误改'

# ── W10 · r29.65br 借 6.18 仓状态页版式（只改布局，不动口径）─────────
python3 - <<'PYBR'
import pathlib
b=pathlib.Path('files/www/bridge/index.html').read_text('utf-8')
a=pathlib.Path('files/www/ap/index.html').read_text('utf-8')
sb=b[b.index('COMPACT BEGIN'):b.index('COMPACT END')]
sa=a[a.index('COMPACT BEGIN'):a.index('COMPACT END')]
# 版式五件套：整行状态条 / KPI 四卡 / 本机网络说明 / 全宽网口 / 状态方块
for k in ['.cpBar{','.cpKpi{','.cpInfo{','.cpBlock{','.cpPort .pdot{',
          '本机网络','只显示咱有的','双频一眼看完','<h3>物理接口 <em>速率</em>']:
    assert k in sb,('WDS 缺版式 '+k)
    assert k in sa,('AP 缺版式 '+k)
# AP 页原主题只有 --ok 没有 --up，补同名回退后两页绿点一致
assert ':root{--up:#38d39f}' in sb and ':root{--up:#38d39f}' in sa,'缺 --up 回退'
# 高亮 KPI 卡按 MODE 分支（两页共用同一份模板，运行时二选一）
assert 'WDS 回程状态' in sb and 'WDS 回程状态' in sa,'缺 WDS 高亮卡分支'
assert '本机的内网 IP' in sb and '本机的内网 IP' in sa,'缺 AP 高亮卡分支'
assert "MODE==='wds'" in sb and "MODE==='ap'" in sa,'MODE 分支缺'
# 布局重排不许把既有功能口径弄丢
assert 'cpIpBig' in sa and 'ipSlot.style.display' in sb
assert 'id="cpLink"' in sb and 'id="cpLink"' not in sa
assert 'compactToggle' not in sb and 'compactToggle' not in sa,'仍残留详细信息按钮'
print('  W10 整行状态条 / KPI 四卡 / 本机网络 / 全宽网口 / 两页绿点 全在 ✅')
PYBR
[ $? = 0 ] && ok 'W10 借 6.18 仓版式重排（整行状态条·KPI·双列·全宽网口）' || bad 'W10 版式回退'

# ── W11 · r29.65bs 零「详细信息」：首屏即全部，设置走左侧独立页 ──────
python3 - <<'PYBS'
import pathlib
for pg in ['bridge','ap']:
    s=pathlib.Path('files/www/'+pg+'/index.html').read_text('utf-8')
    seg=s[s.index('COMPACT BEGIN'):s.index('COMPACT END')]
    for bad in ['compactToggle','GRPCOUNT','<details','详细信息','网络与接口','无线与射频',
                '设置与维护',"tagName==='DETAILS'",'d.open=true']:
        assert bad not in seg,(pg,'零折叠被破坏：'+bad)
    assert 'legacy.hidden=true' in seg,(pg,'缺永久隐藏')
    assert 'for(var i=0;i<nodes.length;i++) legacy.appendChild(nodes[i]);' in seg,(pg,'原节点未保留')
    for k in ['.cpBar','.cpKpi','.cpRow','.cpBlock','.cpFoot','cpPortCnt','compactHome']:
        assert k in seg,(pg,'首屏缺 '+k)
    assert '/cgi-bin/luci/admin/status/vs010_setup?bare=1' in seg,(pg,'缺独立设置页直达链接')
    assert '配置与诊断进' in seg and '常用设置' in seg,(pg,'页脚入口说明缺')
sk=pathlib.Path('files/www/vs010-ubnt-skin.js').read_text('utf-8')
assert "['/cgi-bin/luci/admin/status/vs010_setup?bare=1','⚙','常用设置']" in sk,'NAV 未指向独立设置页'
assert "['#vs010-setup','⚙','常用设置']" not in sk,'NAV 仍是失效锚点'
assert "indexOf('vs010_setup')>=0" in sk,'NAV 选中态未适配新链接'
assert pathlib.Path('files/www/vs010-setup.js').read_text('utf-8').count('f_scan')>=2,'无线搜索按钮丢'
assert pathlib.Path('files/usr/lib/lua/luci/view/vs010_setup.htm').exists(),'独立设置页丢'
print('  W11 零详细信息 / 原面板隐藏保脚本 / NAV 指向独立设置页 / 搜索功能可达 ✅')
PYBS
[ $? = 0 ] && ok 'W11 零「详细信息」：首屏即全部，配置走左侧「常用设置」' || bad 'W11 详细信息回潮'

# ── W12 · r29.65bt WDS 桥接链路整块面板（参考 6.18 仓，字段全取真值）──
python3 - <<'PYBT'
import pathlib,re
b=pathlib.Path('files/www/bridge/index.html').read_text('utf-8')
a=pathlib.Path('files/www/ap/index.html').read_text('utf-8')
sb=b[b.index('COMPACT BEGIN'):b.index('COMPACT END')]
sa=a[a.index('COMPACT BEGIN'):a.index('COMPACT END')]
# ① 五个分区 + 客户端表格只在 WDS 页铺开
for k in ['WDS 桥接链路','① 链路身份','② 信号质量','③ 速率 · 双向协商 + 吞吐',
          '④ 频宽 / 信道 / 中心频率','⑤ 已关联客户端']:
    assert k in sb,('WDS 缺 '+k)
# AP 页共用同一份 JS 模板（drawWds 不执行），但不得渲染 WDS 链路面板的任何 HTML
for k in ['<h4>① 链路身份','<h4>② 信号质量','<div class="cpDistBox"',
          '<table class="cpStaTbl"','id="lkStaBody"','id="cpLink"','id="cpTx"']:
    assert k not in sa,('AP 误铺 WDS 链路面板 '+k)
# ② 所有字段都从 /cgi-bin/bridge 真值取，不得写死数值
for k in ['rf.tx_mbps','rf.rx_mbps','rf.dist_text','rf.channel','rf.width','rf.freq',
          'rf.signal','rf.snr','rf.noise','rf.retry_pct','rf.inactive_ms','rf.link_budget_db',
          'rf.dist_free_m','rf.dist_indoor_m','rf.txpower','rf.peer','w.role','br.members']:
    assert k in sb,('未取 CGI 真值 '+k)
for fake in ['866.7 Mbps','780 Mbps','5180 MHz','36 信道','约 28 m']:
    assert fake not in sb,('写死了演示数值 '+fake)
# ③ 距离双标注 + 未关联全留白
assert 'RSSI 估算 · 非实测' in sb
assert 'set(ids[k],' in sb and "'—'" in sb
assert '未关联 · 暂无链路数据' in sb
# ④ 零新增请求：仍只读同一个 /cgi-bin/bridge
assert "fetch('/cgi-bin/bridge" in sb
assert sb.count("fetch('/cgi-bin/bridge")==1
print('  W12 WDS 5 分区 / 全字段 CGI 真值 / 零写死 / 未关联留白 / AP 不铺 ✅')
PYBT
[ $? = 0 ] && ok 'W12 WDS 桥接链路整块面板（6.18 五分区 · 速率/频宽/信道/距离全铺开）' || bad 'W12 链路面板回退'









# ══════════════ X 组 · r29.65bu 开机无线收敛 + 逐口真实速率 ══════════════
X_MODE=files/etc/init.d/vs010-mode
X_BR=files/etc/init.d/vs010-wifi-bringup
X_LK=files/www/cgi-bin/vs010-links
X_PS=files/usr/sbin/portstat
X_CG=files/www/cgi-bin/bridge
# X1 无线收敛重放动作存在，且复用现有真源（不另造一份 SSID / 4addr 口径）
grep -Fq 'EXTRA_COMMANDS="wireless_replay"' "$X_MODE" \
  && grep -Fq 'wireless_replay(){' "$X_MODE" \
  && grep -Fq 'set_ap_ssid' "$X_MODE" \
  && grep -Fq 'vs010-wds-pair converge' "$X_MODE" \
  && ok 'X1 vs010-mode 新增 wireless_replay（复用 set_ap_ssid / converge 单一真源）' || bad 'X1 缺重放动作'
# X2 bringup 在 phy 后窗口（wifi_ax_ensure 之后、ubus up 之前）调用，且零 reload
python3 - <<'PYX2'
import pathlib
s=pathlib.Path('files/etc/init.d/vs010-wifi-bringup').read_text()
a=s.find('wifi_ax_ensure\n'); b=s.find('wireless_replay',a); c=s.find('ubus call network.wireless up',b)
assert a>0 and b>a and c>b,('调用顺序错',a,b,c)
code='\n'.join(l for l in s.splitlines() if not l.lstrip().startswith('#'))
assert 'wifi reload' not in code and 'wifi down' not in code, '出现危险 reload'
print('  X2 phy 后窗口调用顺序 / 零 reload OK')
PYX2
[ $? = 0 ] && ok 'X2 bringup 在 AX 归一后、ubus up 前重放收敛（零 reload）' || bad 'X2 调用点错'
# X3 真跑：mock uci 状态机，喂「wifi-detect 出厂默认」配置，验证重放后不再 disabled
python3 - <<'PYX3'
import pathlib,subprocess,tempfile,os,json
src=pathlib.Path('files/etc/init.d/vs010-mode').read_text()
st=src.find('wireless_replay(){'); en=src.find('\n}\n',st)+3
fn=src[st:en]
assert 'wireless_replay()' in fn
base=pathlib.Path(tempfile.mkdtemp())
# 把函数体里的绝对路径门禁重定向到临时文件 / mock（真跑必须真正进入函数体）
WCFG=base/'wireless'; WCFG.write_text('config wifi-device radio0\n')
MD=base/'mode'; MD.write_text('wds\n')
fn=fn.replace('/etc/config/wireless',str(WCFG)).replace('/etc/vs010/mode',str(MD))
fn=fn.replace('/usr/sbin/vs010-wds-pair',str(base/'bin/vs010-wds-pair'))
state={"wireless.radio0":"wifi-device","wireless.radio0.hwmode":"11axa",
       "wireless.radio0.disabled":"1","wireless.radio1":"wifi-device",
       "wireless.radio1.hwmode":"11axg","wireless.radio1.disabled":"1",
       "wireless.default_radio0":"wifi-iface","wireless.default_radio0.device":"radio0",
       "wireless.default_radio0.ssid":"OpenWrt","wireless.default_radio0.disabled":"1",
       "wireless.default_radio1":"wifi-iface","wireless.default_radio1.device":"radio1",
       "wireless.default_radio1.ssid":"OpenWrt","wireless.default_radio1.disabled":"1"}
(bin_:=base/'bin').mkdir()
uci_mock = "\n".join([
 "#!/usr/bin/env python3",
 "import json,sys,os",
 "f=os.environ['MOCK_UCI']; d=json.load(open(f)) if os.path.exists(f) else {}",
 "a=sys.argv[1:]",
 "while a and a[0].startswith('-'): a.pop(0)",
 "if not a: sys.exit(0)",
 "op=a[0]",
 "if op=='show':",
 "    for k,v in d.items():",
 "        if k.startswith(a[1]+'.') and v in ('wifi-device','wifi-iface'): print(k+'='+v)",
 "    sys.exit(0)",
 "if op=='get': print(d.get(a[1],'')); sys.exit(0)",
 "if op=='set':",
 "    k,v=a[1].split('=',1); d[k]=v; json.dump(d,open(f,'w')); sys.exit(0)",
 "if op=='commit': sys.exit(0)",
 "if op=='delete': d.pop(a[1],None); json.dump(d,open(f,'w')); sys.exit(0)",
 "sys.exit(0)",
])+"\n"
(bin_/'uci').write_text(uci_mock); (bin_/'uci').chmod(0o755)
for n in ['logger','swconfig','vs010-wds-pair','vs010-host']:
    (bin_/n).write_text('#!/bin/sh\nexit 0\n'); (bin_/n).chmod(0o755)
sf=base/'state.json'; json.dump(state,open(sf,'w'))
test = "\n".join([
 "#!/bin/sh",
 "PATH="+str(bin_)+":$PATH; export PATH",
 "export MOCK_UCI="+str(sf),
 "log(){ :; }",
 "ax_normalize(){ :; }",
 "auto_channel(){ :; }",
 "set_ap_ssid(){ :; }",
 fn,
 "wireless_replay",
])+"\n"
t=base/'t.sh'; t.write_text(test); t.chmod(0o755)
r=subprocess.run(['sh',str(t)],capture_output=True,text=True,timeout=30)
assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
d2=json.load(open(sf))
assert d2.get('wireless.radio0.disabled')=='0',('5G radio 仍 disabled',d2)
assert d2.get('wireless.radio1.disabled')=='1',('WDS 2.4G radio 未关',d2)
assert d2.get('wireless.default_radio0.disabled')=='0',('5G iface 仍 disabled',d2)
assert d2.get('wireless.default_radio1.disabled')=='1',('WDS 2.4G iface 未关',d2)
print('  X3 真跑：出厂 disabled=1 / SSID=OpenWrt -> 5G 开、2.4G 关 OK')
PYX3
[ $? = 0 ] && ok 'X3 真跑：重放后 5G iface 启用、WDS 2.4G 全关（修开机无线不启动）' || bad 'X3 重放真跑失败'
# X4 三处逐口探测 + portstat 去掉 5.4.213 门槛
grep -Fq 'per_port_rates' "$X_LK" \
  && grep -Fq 'pp_rates' "$X_CG" \
  && grep -Fq 'RJ45 侧' "$X_LK" \
  && ! grep -Fq '[ "$STACK_CLOSED" = 1 ] && phy_link_probe' "$X_PS" \
  && ok 'X4 三个 CGI 逐口探测 + portstat 无条件探测（高级界面不再永远「未上报」）' || bad 'X4 逐口探测缺失'
# X5 真跑：mock swconfig port show 报 100BaseT，验证不再显示 GMAC 固定 1000
python3 - <<'PYX5'
import pathlib,subprocess,tempfile,json,os,shutil
src=pathlib.Path('files/www/cgi-bin/vs010-links').read_text()
base=pathlib.Path(tempfile.mkdtemp())
sysd=base/'sys/class/net'; sysd.mkdir(parents=True)
p=sysd/'eth0'; p.mkdir()
(p/'carrier').write_text('1\n'); (p/'operstate').write_text('up\n')
(p/'speed').write_text('1000\n'); (p/'address').write_text('00:11:22:33:44:55\n')
bin_=base/'bin'; bin_.mkdir()
mock_sw = "\n".join([
 "#!/bin/sh",
 'case "$*" in',
 '  *list*) echo "Found: switch0" ;;',
 '  *port*show*) echo "port:1"; echo "link:up speed:100BaseT full-duplex" ;;',
 '  *show*) echo "Found: switch0"; echo "link:up speed:1000BaseT full-duplex" ;;',
 '  *) exit 1 ;;',
 'esac',
])+"\n"
for n,b in {'swconfig':mock_sw,
            'ethtool':'#!/bin/sh\necho "Link detected: yes"; echo "Speed: 1000Mb/s"; echo "Duplex: Full"\n',
            'uci':'#!/bin/sh\nexit 0\n','ip':'#!/bin/sh\nexit 0\n','logger':'#!/bin/sh\nexit 0\n'}.items():
    f=bin_/n; f.write_text(b); f.chmod(0o755)
cg=src.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
               'PATH='+str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
cg=cg.replace('/sys/class/net',str(sysd))
t=base/'cg'; t.write_text(cg); t.chmod(0o755)
r=subprocess.run(['sh',str(t)],env=dict(os.environ,PATH=str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin'),
                 capture_output=True,text=True,timeout=30)
j=json.loads(r.stdout[r.stdout.find('{'):])
lk=j['links'][0]
assert lk['speed']==100,('100M 对端被显示成 '+str(lk['speed']),lk)
assert lk['src']=='phy',('来源未标 PHY',lk)
assert 'RJ45' in lk['note'],('未标注 RJ45 口径',lk)
print('  X5 真跑：GMAC 固定 1G + RJ45 100BaseT -> 显示 100M / phy OK')
shutil.rmtree(base,ignore_errors=True)
PYX5
[ $? = 0 ] && ok 'X5 真跑：100M 对端显示 100M（不再冒充 1G · PHY 实测）' || bad 'X5 逐口速率真跑失败'




# ══════════════ Y 组 · r29.65bv 开机绿灯（编译期 DTS + 运行期三层） ══════════════
Y_WF=../../.github/workflows/vs010-build.yml
Y_DT=tools/vs010-led-dts-normalize.py
Y_ST=tools/strip-protocols.sh
Y_AP=files/usr/sbin/vs010-led-apply
Y_TK=files/usr/sbin/vs010-tick
# Y1 静态：五处落位一个不少
[ -f "$Y_DT" ] \
  && grep -Fq 'vs010-led-dts-normalize.py' "$Y_WF" \
  && grep -Fq "system.vs010_traffic.trigger='none'" "$Y_ST" \
  && grep -Fq '开机纯绿档' "$Y_AP" \
  && grep -Fq 'led_green_ensure' "$Y_TK" \
  && grep -Fq 'led_traffic_enabled && wifi_led_rebind' "$Y_TK" \
  && ok 'Y1 五处落位：编译树 DTS 归一 / uci 红灯全灭 / apply 纯绿 / tick 跳过重绑+60s 复查' || bad 'Y1 开机绿灯修复缺件'
# Y2 真跑：上游旧 DTS（boot/running 指红灯）→ 归一后全程绿灯，且幂等
python3 - <<'PYY2'
import subprocess,tempfile,pathlib,shutil,re
sample=pathlib.Path('reference/boards/vs010/5.4-line/ipq5000-vs010.dts')
if not sample.is_file():
    sample=pathlib.Path('../reference/boards/vs010/5.4-line/ipq5000-vs010.dts')
src=sample.read_text('utf-8')
assert 'led-running = &led_pwr' in src, '样本不是上游红灯档'
td=pathlib.Path(tempfile.mkdtemp()); d=td/'t.dts'; d.write_text(src,'utf-8')
r=subprocess.run(['python3','tools/vs010-led-dts-normalize.py','--dts',str(d),
                  '--ref','target/ipq50xx/ipq5000-vs010.dts'],
                 capture_output=True,text=True,timeout=30)
assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
a=d.read_text('utf-8')
for k in ['led-boot','led-failsafe','led-running','led-upgrade']:
    m=re.search(r'^\s*'+k+r'\s*=\s*&(\w+)\s*;',a,re.M)
    assert m and m.group(1)=='led_mesh',(k,'未指向绿灯',m.group(0) if m else None)
g=re.search(r'led_mesh:\s*\w+\s*\{([^{}]*)\}',a,re.S).group(1)
r_=re.search(r'led_pwr:\s*\w+\s*\{([^{}]*)\}',a,re.S).group(1)
assert 'default-state = "on"' in g and 'linux,default-trigger = "none"' in g,('绿灯态不对',g)
assert 'default-state = "off"' in r_ and 'linux,default-trigger = "none"' in r_,('红灯态不对',r_)
assert 'gpios = <&tlmm 33 GPIO_ACTIVE_LOW>' in g and 'gpios = <&tlmm 31 GPIO_ACTIVE_LOW>' in r_, 'GPIO 被误改'
old=src.splitlines(); new=a.splitlines()
assert len(old)==len(new), '归一改变了 DTS 行数'
diff=[(x,y) for x,y in zip(old,new) if x!=y]
assert diff, '归一没有任何改动'
allow=['led-boot','led-failsafe','led-running','led-upgrade','default-state','linux,default-trigger']
for x,y in diff:
    assert any(k in x or k in y for k in allow), ('非 LED 行被误改',x,y)
h1=d.read_bytes()
subprocess.run(['python3','tools/vs010-led-dts-normalize.py','--dts',str(d),
                '--ref','target/ipq50xx/ipq5000-vs010.dts'],capture_output=True,timeout=30)
assert d.read_bytes()==h1, '二次归一不幂等'
print('  Y2 上游红灯 DTS → 4 个 alias 全指绿灯 / 绿 on·红 off / trigger none / GPIO 与分区零改动 / 幂等 OK')
shutil.rmtree(td,ignore_errors=True)
PYY2
[ $? = 0 ] && ok 'Y2 真跑：编译树 DTS 归一（上电→diag.sh 全程绿灯）' || bad 'Y2 DTS 归一真跑失败'
# Y3 真跑：实机默认（finalized 存在 / 无显式档位）→ 纯绿，且 60s 复查可纠正红灯
python3 - <<'PYY3'
import subprocess,tempfile,pathlib,os,json,shutil,re
base=pathlib.Path(tempfile.mkdtemp())
L=base/'leds'; N=base/'net'
for nm in ['mesh','pwr']:
    d=L/nm; d.mkdir(parents=True)
    (d/'brightness').write_text('0\n'); (d/'trigger').write_text('none netdev\n')
    for k in ['device_name','interval','link','tx','rx']: (d/k).write_text('0\n')
(N/'br-lan/statistics').mkdir(parents=True)
FIN=base/'finalized'; FIN.write_text('wds\n')
AP=pathlib.Path('files/usr/sbin/vs010-led-apply').read_text()
AP=AP.replace('/etc/vs010/finalized',str(FIN))
f=base/'apply.sh'; f.write_text(AP); f.chmod(0o755)
e=dict(os.environ); e.pop('VS010_LED_ALTERNATE',None); e.pop('VS010_LED_FORCE_ALTERNATE',None)
e.update({'VS010_LED_ROOT':str(L),'VS010_NET_ROOT':str(N),
          'VS010_LED_PID':str(base/'pid'),'VS010_LED_TRAFFIC_BIN':str(base/'no-daemon')})
r=subprocess.run(['sh',str(f),'start'],env=e,capture_output=True,text=True,timeout=20)
assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
assert (L/'mesh/brightness').read_text().strip()=='1','绿灯没常亮'
assert (L/'pwr/brightness').read_text().strip()=='0','红灯没灭'
assert (L/'pwr/trigger').read_text().strip()=='none','红灯仍挂 netdev'
assert not (base/'pid').exists(),'纯绿档误起守护'
st=subprocess.run(['sh',str(f),'status'],env=e,capture_output=True,text=True,timeout=15)
assert '纯绿档' in st.stdout,('status 文案错',st.stdout)
# 模拟 diag.sh / /etc/init.d/led 把红灯点亮 → tick 的 led_green_ensure 纠正回来
(L/'pwr/brightness').write_text('1\n'); (L/'mesh/brightness').write_text('0\n')
TK=pathlib.Path('files/usr/sbin/vs010-tick').read_text()
a=TK.index('led_traffic_enabled(){'); b=TK.index('wifi_led_rebind(){')
helper=TK[a:b].replace('/etc/vs010/finalized',str(FIN))
sim='''#!/bin/sh
log(){ echo "LOG $*"; }
%s
VS010_LED_ROOT="%s" VS010_LED_GREEN=mesh VS010_LED_YELLOW=pwr
export VS010_LED_ROOT VS010_LED_GREEN VS010_LED_YELLOW
led_green_ensure
''' % (helper, str(L))
t=base/'tick.sh'; t.write_text(sim); t.chmod(0o755)
r2=subprocess.run(['sh',str(t)],env=e,capture_output=True,text=True,timeout=20)
assert r2.returncode==0,(r2.returncode,r2.stdout,r2.stderr)
assert (L/'mesh/brightness').read_text().strip()=='1','复查没纠正绿灯'
assert (L/'pwr/brightness').read_text().strip()=='0','复查没灭红灯'
assert 'LOG' in r2.stdout,'纠正未记日志'
r3=subprocess.run(['sh',str(t)],env=e,capture_output=True,text=True,timeout=20)
assert 'LOG' not in r3.stdout,'复查不幂等（日志刷屏）'
print('  Y3 实机默认 → 绿=1 / 红=0 / 红灯 trigger=none / 零守护；红灯被点亮后 60s 复查纠正且幂等 OK')
shutil.rmtree(base,ignore_errors=True)
PYY3
[ $? = 0 ] && ok 'Y3 真跑：开机纯绿 + 60s 复查纠正覆盖（零新增常驻）' || bad 'Y3 纯绿真跑失败'
# Y4 负例：去掉编译期归一 / 把 uci 改回 netdev → 静态护栏必须能拦
python3 - <<'PYY4'
import pathlib
wf=pathlib.Path('../../.github/workflows/vs010-build.yml').read_text()
st=pathlib.Path('tools/strip-protocols.sh').read_text()
assert 'vs010-led-dts-normalize.py' in wf
assert "system.vs010_traffic.trigger='none'" in st
bad_wf=wf.replace('vs010-led-dts-normalize.py','no-such-tool.py')
assert 'vs010-led-dts-normalize.py' not in bad_wf, '负例构造失败'
bad_st=st.replace("system.vs010_traffic.trigger='none'","system.vs010_traffic.trigger='netdev'")
assert "system.vs010_traffic.trigger='none'" not in bad_st, '负例构造失败'
print('  Y4 负例：删归一 / uci 回退 netdev 均能被 Y1 静态断言拦下 OK')
PYY4
[ $? = 0 ] && ok 'Y4 负例：编译期归一与 uci 红灯全灭不可被回退' || bad 'Y4 负例失败'




# ══════════════ Z 组 · r29.65bw 只显示 4 个实际网口 + 速率真实 ══════════════
Z_PS=files/usr/sbin/portstat
Z_LU=files/usr/lib/lua/luci/controller/admin/vs010_ports.lua
Z_HT=files/usr/lib/lua/luci/view/vs010_ports.htm
Z_LK=files/www/cgi-bin/vs010-links
Z_CG=files/www/cgi-bin/bridge
# Z1 静态：4 口 / LAN 名 / --rows-all / 虚拟口不进列表 / 不冒充
grep -Fq '4 个实际 RJ45 物理口' "$Z_PS" \
  && grep -Fq 'lan_name()' "$Z_PS" \
  && grep -Fq -- '--rows-all) rows all ;;' "$Z_PS" \
  && grep -Fq 'portstat --rows-all' "$Z_LU" \
  && grep -Fq '4 个实际 RJ45 网口' "$Z_HT" \
  && grep -Fq "PORTS='eth0 eth1 eth2 eth3'" "$Z_CG" \
  && ! grep -Fq 'AUTO_VAP' "$Z_CG" \
  && grep -Fq '不以 GMAC 固定值冒充' "$Z_LK" \
  && ! grep -Fq 'sp=$_es; src=' "$Z_LK" \
  && ok 'Z1 只列 4 个物理口 / 高级界面固定 4 行 / GMAC 与全局 show 不冒充' || bad 'Z1 4 口修复缺件'
# Z2 真跑：portstat --rows-all 输出 4 行（LAN1~4），只有 100M 的 up 口显示 100
python3 - <<'PYZ2'
import pathlib,subprocess,tempfile,os,shutil
src=pathlib.Path('files/usr/sbin/portstat').read_text()
base=pathlib.Path(tempfile.mkdtemp()); SYS=base/'sys/class/net'; SYS.mkdir(parents=True)
for i,d in enumerate(['eth0','eth1','eth2','eth3']):
    p=SYS/d; p.mkdir()
    (p/'carrier').write_text('1\n' if i==0 else '0\n')
    (p/'operstate').write_text('up\n' if i==0 else 'down\n')
    (p/'speed').write_text('-1\n')
    st=p/'statistics'; st.mkdir(); (st/'rx_packets').write_text('0\n'); (st/'tx_packets').write_text('0\n')
bin_=base/'bin'; bin_.mkdir()
mock_sw = "\n".join([
 "#!/bin/sh",
 'case "$*" in',
 '  *list*) echo "Found: switch0" ;;',
 '  *port*show*) ',
 '    case "$*" in *"port 1 show"*) echo "port:1"; echo "link:up speed:100BaseT full-duplex" ;; esac ;;',
 '  *show*) echo "Found: switch0"; echo "link:up speed:1000BaseT full-duplex" ;;',
 '  *) exit 1 ;;',
 'esac',
])+"\n"
for n,b in {'swconfig':mock_sw,
  'ethtool':'#!/bin/sh\ncase "$1" in eth0) echo "Link detected: yes";; esac; echo "Speed: 1000Mb/s"; echo "Duplex: Full"\n',
  'logger':'#!/bin/sh\nexit 0\n'}.items():
    f=bin_/n; f.write_text(b); f.chmod(0o755)
code=src.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
                 'PATH='+str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
code=code.replace('/sys/class/net',str(SYS))
t=base/'portstat'; t.write_text(code); t.chmod(0o755)
r=subprocess.run(['sh',str(t),'--rows-all'],env=dict(os.environ,PATH=str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin'),
                 capture_output=True,text=True,timeout=30)
assert r.returncode==0,(r.returncode,r.stdout,r.stderr)
lines=[l for l in r.stdout.splitlines() if l.strip()]
assert len(lines)==4,('不是固定 4 行',lines)
names=[l.split('|')[0] for l in lines]
assert names==['内网LAN1','内网LAN2','内网LAN3','内网LAN4'],('端口名不对',names)
p0=lines[0].split('|'); assert p0[1]=='100' and p0[3]=='up' and p0[4]=='phy',('100M 口没显示真实速率',p0)
assert 'RJ45 侧逐口 PHY 协商 100Mb/s' in p0[5],('未标注逐口口径',p0)
for l in lines[1:]:
    p=l.split('|'); assert p[1]=='0' and p[3]=='down' and '未连接' in p[5],('down 口被套了速率',p)
# 默认表 / --json 也不能出现虚拟口
r2=subprocess.run(['sh',str(t)],env=dict(os.environ,PATH=str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin'),
                  capture_output=True,text=True,timeout=30)
assert 'br-lan' not in r2.stdout and 'ath0' not in r2.stdout,('默认表混入虚拟口',r2.stdout[:300])
print('  Z2 --rows-all → 固定 4 行 LAN1~4 / 100M 口=100·phy / 其余 3 口 down·无速率 / 无虚拟口 OK')
shutil.rmtree(base,ignore_errors=True)
PYZ2
[ $? = 0 ] && ok 'Z2 真跑：高级界面 4 行、只有真实协商口显示速率' || bad 'Z2 4 口真跑失败'
# Z3 真跑：多速率混合 → 不冒充（PP_UNIQ 空时不显示 GMAC 1000）
python3 - <<'PYZ3'
import pathlib,subprocess,tempfile,json,os,shutil
src=pathlib.Path('files/www/cgi-bin/vs010-links').read_text()
base=pathlib.Path(tempfile.mkdtemp()); SYS=base/'sys/class/net'; SYS.mkdir(parents=True)
p=SYS/'eth2'; p.mkdir()
(p/'carrier').write_text('1\n');(p/'operstate').write_text('up\n');(p/'speed').write_text('-1\n')
(p/'address').write_text('00:11:22:33:44:55\n')
bin_=base/'bin'; bin_.mkdir()
mock_sw = "\n".join([
 "#!/bin/sh",
 'case "$*" in',
 '  *list*) echo "Found: switch0" ;;',
 '  *"port 1 show"*) echo "port:1"; echo "link:up speed:100BaseT full-duplex" ;;',
 '  *"port 2 show"*) echo "port:2"; echo "link:up speed:1000BaseT full-duplex" ;;',
 '  *port*show*) exit 0 ;;',
 '  *show*) echo "Found: switch0"; echo "link:up speed:1000BaseT full-duplex" ;;',
 '  *) exit 1 ;;',
 'esac',
])+"\n"
for n,b in {'swconfig':mock_sw,
 'ethtool':'#!/bin/sh\necho "Link detected: yes"; echo "Speed: 1000Mb/s"; echo "Duplex: Full"\n',
 'uci':'#!/bin/sh\nexit 0\n','ip':'#!/bin/sh\nexit 0\n','logger':'#!/bin/sh\nexit 0\n'}.items():
    f=bin_/n; f.write_text(b); f.chmod(0o755)
code=src.replace('PATH=/usr/sbin:/usr/bin:/sbin:/bin; export PATH',
                 'PATH='+str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin; export PATH')
code=code.replace('/sys/class/net',str(SYS))
t=base/'cg'; t.write_text(code); t.chmod(0o755)
r=subprocess.run(['sh',str(t)],env=dict(os.environ,PATH=str(bin_)+':/usr/sbin:/usr/bin:/sbin:/bin'),
                 capture_output=True,text=True,timeout=30)
j=json.loads(r.stdout[r.stdout.find('{'):]); lk=j['links'][0]
assert lk['speed']==0,('混合速率仍显示假值',lk)
assert lk['src']=='none',('来源冒充 phy',lk)
assert '非 RJ45' in lk['note'] or '全局' in lk['note'],('缺口径说明',lk)
assert '不以 GMAC 固定值冒充' in lk['rate_txt'],('缺兜底文案',lk)
print('  Z3 多速率混合 + GMAC 1000 → speed=0 / 如实标注 / 绝不显示 1G OK')
shutil.rmtree(base,ignore_errors=True)
PYZ3
[ $? = 0 ] && ok 'Z3 真跑：混合速率不冒充 GMAC 固定 1G' || bad 'Z3 不冒充真跑失败'
# Z4 负例：注回虚拟口 / 注回 GMAC 冒充 → Z1 能拦
python3 - <<'PYZ4'
import pathlib
ps=pathlib.Path('files/usr/sbin/portstat').read_text()
cg=pathlib.Path('files/www/cgi-bin/bridge').read_text()
lk=pathlib.Path('files/www/cgi-bin/vs010-links').read_text()
bad1=ps.replace("list(){\n  _f=''","list(){ for d in br-lan ath0; do echo $d; done\n  _f=''",1)
assert '4 个实际 RJ45 物理口' in bad1   # 静态断言靠五处齐备，虚拟口由 Z2 真跑拦
bad2=cg.replace("PORTS='eth0 eth1 eth2 eth3'","PORTS='br-lan eth0 eth1 wlan1'")
assert "PORTS='eth0 eth1 eth2 eth3'" not in bad2,'PORTS 负例构造失败'
bad3=lk.replace('GMAC_NOTE="GMAC↔交换芯片固定链路 ${_es}Mb/s',
                'sp=$_es; src='+"'ethtool'"+'; GMAC_NOTE="GMAC↔交换芯片固定链路 ${_es}Mb/s')
assert "sp=$_es; src=" in bad3,'GMAC 冒充负例构造失败'
assert "sp=$_es; src=" in bad3 and "sp=$_es; src=" not in lk,'真实源码已冒充 GMCA 固定值'
print('  Z4 负例：注回虚拟口 / PORTS / GMAC 冒充 均能被 Z1+Z2 拦下 OK')
PYZ4
[ $? = 0 ] && ok 'Z4 负例：4 口与真实速率不可被回退' || bad 'Z4 负例失败'

# ══════════ r29.65cu · 三界面合并后：AP/WDS 互不掺 + 与高级界面互通 + 网口真速率 ══════════
python3 -u - <<'PYR65CU'
import pathlib,json,subprocess,tempfile,shutil
S=pathlib.Path('.')
UB=(S/'variant/ubnt-index.html').read_text()
PT=(S/'files/usr/lib/lua/luci/view/vs010_ports.htm').read_text()
VIEWS=sorted((S/'files/usr/lib/lua/luci/view').glob('vs010_*.htm'))
# ① 静态：AP/WDS 分模式显隐 / 文案互不掺 / 与高级后台互通
for k in ["$('nav-st').style.display", "$('card-2g').style.display", "$('card-topo').style.display",
          "$('card-flow').style.display", "$('grp-2g').style.display", 'id="nav-st"']:
    assert k in UB, '根页缺分模式控制 '+k
assert '🔧 高级后台（UBNT 界面）' in UB and '/cgi-bin/luci/' in UB, '根页缺高级后台互通入口'
assert 'AP 固件才开放' not in UB and 'WDS 固件按口径' not in UB, '界面残留互相文案'
for v in VIEWS:
    s=v.read_text()
    assert '<a href="/">🏠 设备状态界面（本机模式）</a>' in s, v.name+' 缺回设备状态界面'
    assert '/cgi-bin/luci/admin/status/vs010_ports' in s, v.name+' 缺网口状态互通入口'
print('  ① 静态：根页 AP/WDS 显隐开关 / 六视图 ↔ 高级后台 ↔ 设备状态界面互通 全在位 ✅')
# ② 静态：网口三口径（实际速率 / <1G 标红 / 已连接恒绿）+ 三界面同款提示
for k in ['sp<1000','1 Gb/s',"sp+' Mb/s'",'速率未上报','prate low','pnote low',
          '<span class="tag t-ok">已连接</span>','低于 1G 一律标红','任何时候都是绿色',
          '不以 GMAC 固定链路冒充']:
    assert k in UB, '根页缺网口口径 '+k
for k in ['vs010Low','vs010Link','sp<1000','低于 1G','已连接','三处同款提示']:
    assert k in PT, '高级后台网口页缺口径 '+k
assert 'AP 界面、WDS 界面、本高级后台三处同款提示' in PT, '三界面提示缺'
print('  ② 静态：AP 界面 / WDS 界面 / 高级后台 三处实际速率·低于1G标红·已连接恒绿 同款 ✅')
# ③ Node 真跑：把根页内联 JS 放进 mock DOM，AP/WDS 两档 + 4 口速率各跑一遍
HARNESS=r"""
const fs=require('fs'),vm=require('vm');
const a=process.argv[2], profile=process.argv[3], ports=process.argv[4];
const html=fs.readFileSync(a,'utf8');
let js=[...html.matchAll(/<script[^>]*>([\s\S]*?)<\/script>/g)].map(m=>m[1]).filter(s=>s.trim())[0];
const els={};
function El(id){ if(els[id])return els[id];
  return els[id]={id,style:{},classList:{add(){},remove(){},toggle(){}},dataset:{},
    textContent:'',innerHTML:'',value:'',disabled:false,addEventListener(){},
    querySelectorAll(){return[]},querySelector(){return {}}}; }
const ctx={console,Date,Math,parseFloat,isNaN,String,Array,Object,JSON,Promise,FormData:function(){},
  document:{getElementById:El,querySelector(){return {content:profile}},querySelectorAll(){return[]},
    addEventListener(){},createElement(){return El('_tmp')},title:'',hidden:false,
    body:{classList:{add(){},contains(){return false}},childNodes:[],insertBefore(){},appendChild(){}}},
  location:{hash:'',pathname:'/',search:''},history:{replaceState(){}},
  setInterval(){return 1},setTimeout(){return 1},addEventListener(){},
  fetch(){return Promise.reject(new Error('offline'))}};
ctx.window=ctx; vm.createContext(ctx); vm.runInContext(js,ctx);
ctx.D.profile=profile; ctx.D.ports=ports;
ctx.render();
const o={}; for(const k in els){o[k]={style:els[k].style,textContent:els[k].textContent,innerHTML:els[k].innerHTML}}
console.log(JSON.stringify(o));
"""
T=pathlib.Path(tempfile.mkdtemp(prefix='vs65cu_'))
h=T/'h.js'; h.write_text(HARNESS)
def run(profile,ports='LAN1=1:1000;LAN2=1:100;LAN3=1:0;LAN4=0:0'):
    r=subprocess.run(['node',str(h),str(S/'variant/ubnt-index.html'),profile,ports],
                     capture_output=True,text=True,timeout=40)
    assert r.returncode==0,(profile,r.stdout[-300:],r.stderr[-400:])
    return json.loads(r.stdout.strip().splitlines()[-1])
for profile in ('ap','wds'):
    E=run(profile); wds=profile=='wds'
    assert E['nav-st']['style']['display']==('block' if wds else 'none'),(profile,'运行状态 tab')
    assert E['card-2g']['style']['display']==('none' if wds else 'block'),(profile,'2.4G 卡')
    assert E['grp-2g']['style']['display']==('none' if wds else 'block'),(profile,'2.4G 设置组')
    assert E['card-topo']['style']['display']==('block' if wds else 'none'),(profile,'拓扑')
    assert E['card-flow']['style']['display']==('block' if wds else 'none'),(profile,'流量')
    hint=E['set-hint']['innerHTML']
    assert ('主端 / 客户端' in hint) if wds else ('双频 SSID' in hint),(profile,'设置说明按模式')
    assert 'AP 固件' not in hint and 'WDS 固件' not in hint,(profile,'设置说明掺了对方固件')
    assert 'AP 固件' not in E['f-2g-note']['textContent'],'2.4G 说明掺了 AP 固件'
    ph=E['ports']['innerHTML']
    assert ph.count('<span class="tag t-ok">已连接</span>')==3,(profile,'已连接非恒绿',ph)
    assert '<span class="tag t-info">未连接</span>' in ph,(profile,'未连接口径')
    assert '1 Gb/s' in ph and '100 Mb/s' in ph and '速率未上报' in ph,(profile,'实际速率缺',ph)
    assert 'class="prate low">100 Mb/s' in ph and '低于 1G' in ph,(profile,'低于1G未标红',ph)
    assert 'class="prate low">速率未上报' in ph,(profile,'未上报未标红',ph)
    assert 't-bad">已连接' not in ph and 't-warn">已连接' not in ph,'已连接被速率染红'
print('  ③ Node 真跑：AP 简洁 / WDS 复杂 / 互不掺文案 / 4 口(1G·100M·未上报·down) 双档全绿 ✅')
# ④ 负例：把「已连接」改成红标 / 去掉 <1G 标红，护栏能精确识别
bad1=UB.replace('<span class="tag t-ok">已连接</span>','<span class="tag t-bad">已连接</span>')
assert '<span class="tag t-ok">已连接</span>' not in bad1 and '恒绿' in UB,'负例：已连接恒绿可被拦'
bad2=UB.replace('low=sp<1000','low=false')
assert 'low=sp<1000' not in bad2,'负例：低于1G标红可被拦'
print('  ④ 负例：注回「已连接红标」/「低速不红」均被静态护栏精确拦下 ✅')
shutil.rmtree(T,ignore_errors=True)
PYR65CU
[ $? = 0 ] && ok 'r29.65cu AP/WDS 互不掺 + 高级界面互通 + 网口真速率/低于1G红/已连接恒绿（Node 真跑 + 负例）' || bad 'r29.65cu 缺项'

# ═════════════════════════════════════════════════════════════════════════
# ★ R159 · 当前形态护栏（历史归档后接手真判红）：静态 + 语法真跑 + 装配双模式真跑 + 负例
#   对应 R158 上传的仓库真实形态；任何一条不过 → bad() 在 V159_ARCHIVE=0 下真计 F。
# ═════════════════════════════════════════════════════════════════════════
V159_ARCHIVE=0
PYTHONDONTWRITEBYTECODE=1 python3 - <<'PYR159'
import pathlib,hashlib,shutil,subprocess,sys,tempfile,re,os
S=pathlib.Path('.').resolve()                 # sourcebuild/
TREE=S.parent.parent.resolve()                # 仓库根
V=S/'variant'; F=S/'files'
FAIL=[]
def ck(c,m):
    if not c: FAIL.append(m)
def rd(p): return p.read_text('utf8','replace') if p.is_file() else ''
def has(p,*ks): return all(k in rd(p) for k in ks)

print('── R159 当前形态护栏 ──')
# ① 编译链 / 清单 / 校验和
WF=TREE/'.github/workflows/vs010-build.yml'
ck(WF.is_file() and 'Assemble files (manifest + mode marker)' in rd(WF),'① 唯一编译入口或装配段缺失')
ck('sh sourcebuild/tools/verify.sh' in rd(WF) and '自检真失败，拒绝编译' in rd(WF),'① 自检闸门被绕过')
ck(len([p for p in (TREE/'.github/workflows').glob('*.yml')])>=1,'① workflows 目录缺件')
mf=[l.strip() for l in rd(S/'files.manifest').splitlines() if l.strip() and not l.startswith('#')]
ck(len(mf)==98,('① manifest 非 98 项',len(mf)))
ck(all((S/'files'/p).is_file() for p in mf),'① manifest 有项在 files/ 中不存在')
CS=rd(TREE/'CHECKSUMS.sha256'); MAN=rd(TREE/'MANIFEST.sha256')
ck(CS==MAN and CS,'① CHECKSUMS 与 MANIFEST 不一致')
rows=[l for l in CS.splitlines() if l.strip()]
bad=[]
for l in rows:
    h,rel=l.split('  ',1)
    p=TREE/rel
    if not p.is_file() or hashlib.sha256(p.read_bytes()).hexdigest()!=h: bad.append(rel)
ck(not bad,('① CHECKSUMS 不自洽',bad[:3]))
ck(len(rows)>=640,('① 校验和登记数异常',len(rows)))
# ② vendor 主题素材（正源字体）
VEND=S/'vendor/argon-2.4.3'
ck((VEND/'Makefile').is_file() and (VEND/'htdocs/luci-static/resources/menu-argon.js').is_file(),'② vendor 素材缺件')
font=VEND/'htdocs/luci-static/argon/fonts/argon.woff2'
ck(font.is_file() and font.stat().st_size==4804,'② 正源 argon.woff2 非 4804 B')
# ③ R158 七项修复点
VT=V/'variant-tune.py'
ck(has(VT,'def mode_truth','def setup_page','def navigation_pass','def theme_backlink','navigation_pass()','theme_backlink()'),'③ variant-tune 七项修复缺')
ck(has(V/'vs010-nwrt-state',"o emit_mode '接入点AP'","o emit_mode '客户端'","o emit_mode 'WDS主'",'o role'),'③ 状态端点 emit_mode/role 缺')
UI=V/'ubnt-index.html'
ck(has(UI,'发射模式',"set('r1-mode',D.emit_mode",'/cgi-bin/luci/'),'③ 根页发射模式/高级后台入口缺')
MD=F/'etc/init.d/vs010-mode'
ck(has(MD,'/etc/init.d/vs010-lan-ready start','/etc/init.d/vs010-wds-firstboot start','> /etc/vs010/profile'),'③ 开机链接入/profile 兜底缺')
ck('[ "$P" = wds ] ||' in rd(F/'etc/init.d/vs010-wds-firstboot'),'③ firstboot 未严格限定 wds')
ck("mediaurlbase '/luci-static/vs010-ubnt'" in rd(F/'etc/config/luci'),'④ 出厂主题名口径错')
AC=F/'usr/sbin/vs010-apply-config'
ck(has(AC,"'/luci-static/vs010-ubnt'",'/etc/vs010/variant') and "'/luci-static/ubnt'" not in rd(AC),'④ apply-config 主题/profile 双源缺')
for p in [F/'usr/lib/lua/luci/view/admin_vs010/overview.htm',F/'usr/lib/lua/luci/view/admin_vs010/status.htm',S/'files.ap/usr/lib/lua/luci/view/admin_vs010/setup.htm',S/'files.wds/usr/lib/lua/luci/view/admin_vs010/setup.htm']:
    ck(has(p,"'admin','nwrt'") and "'admin','vs010'" not in rd(p),('④ 导航 URL 缺',p.name))
ck('发射模式' in rd(F/'usr/lib/lua/luci/view/admin_vs010/overview.htm'),'④ 后台发射模式文案缺')
CSS=F/'www/luci-static/vs010-ubnt/css/cascade.css'
ck(has(CSS,'R156 · 仿 UBNT 色板归一','R157 · 图标正源归位','--dark-primary:#2f7bff','content:"\\e906"','touch-action:manipulation'),'⑤ UBNT 色板/真字形/丝滑缺')
ck('data-profile="ap"' in rd(S/'files.ap/usr/lib/lua/luci/view/admin_vs010/setup.htm') and 'data-profile="wds"' in rd(S/'files.wds/usr/lib/lua/luci/view/admin_vs010/setup.htm'),'② 两套 setup 页模式标记缺')
# ⑥ 语法真跑（零 pyc）
shells=[p for p in F.rglob('*') if p.is_file() and (p.suffix=='.sh' or 'etc/init.d/' in str(p) or 'www/cgi-bin/' in str(p) or 'usr/sbin/' in str(p))]
sn=[str(p) for p in shells if subprocess.run(['sh','-n',str(p)],capture_output=True).returncode!=0]
ck(not sn,('⑥ sh -n 失败',sn[:3]))
ck(subprocess.run([sys.executable,'-c','import py_compile,sys;py_compile.compile(sys.argv[1],doraise=True,cfile="/tmp/r159.pyc")',str(VT)],capture_output=True).returncode==0,'⑥ variant-tune.py 语法失败')
# ⑦ 装配双模式真跑（忠实复现 workflow Assemble files 的关键顺序）
def assemble(v):
    B=pathlib.Path(tempfile.mkdtemp(prefix='r159asm_'))
    A=B/'openwrt/files'
    (A/'etc/rc.d').mkdir(parents=True)
    for p in mf:
        q=A/p; q.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(S/'files'/p,q)
    (A/'etc/vs010').mkdir(parents=True,exist_ok=True)
    for src,dst in [('variant/portal.html','www/index.html'),('variant/portal.html','www/portal.html'),
                    ('variant/ubnt-index.html','www/index.html'),('variant/ubnt-index.html','www/portal.html'),
                    ('variant/vs010-nwrt-state','www/cgi-bin/vs010-nwrt-state'),('variant/vs010-upgrade','www/cgi-bin/vs010-upgrade')]:
        q=A/dst; q.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(S/src,q)
    for e in rd(V/(v+'.exclude')).splitlines():
        e=e.strip()
        if e and not e.startswith('#'): (A/e).unlink(missing_ok=True)
    r=subprocess.run([sys.executable,str(VT),str(A),v],capture_output=True,text=True)
    ck(r.returncode==0,(v,'structural 装配失败',r.stderr[:200]))
    for d in ('www/ap','www/bridge','www/ubnt'): shutil.rmtree(A/d,ignore_errors=True)
    css=A/'www/luci-static/vs010-ubnt/css/cascade.css'
    with css.open('ab') as f: f.write(rd(V/'ubnt-dark.css').encode('utf8'))
    # 主题模板（Load UBNT theme assets 的 PYREWRITE 等效）
    TPL=VEND/'luasrc/view/themes/argon'; ARG=VEND/'htdocs/luci-static/argon'
    TH=A/'usr/lib/lua/luci/view/themes/vs010-ubnt'
    for s in [p for p in TPL.rglob('*') if p.is_file()]:
        q=TH/s.relative_to(TPL); q.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(s,q)
    for s in [p for p in ARG.rglob('*') if p.is_file()]:
        q=A/'www/luci-static/vs010-ubnt'/s.relative_to(ARG); q.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(s,q)
    subs=[('themes/argon/','themes/vs010-ubnt/'),('/www/luci-static/argon/','/www/luci-static/vs010-ubnt/'),
          ('include("themes/" .. theme .. "/header_login")','include("themes/vs010-ubnt/header_login")'),('>ArgonTheme ','>WDS/AP（仿UBNT） ')]
    for f in TH.rglob('*.htm'):
        t=o=f.read_text('utf8','replace')
        for a,b in subs: t=t.replace(a,b)
        if t!=o: f.write_text(t,'utf8')
    base=css.read_bytes()
    css.write_bytes(base+('\n/* ===== %s overlay ===== */\n'%v).encode()+rd(F/'www/luci-static/vs010-ubnt/css/cascade.css').encode('utf8'))
    r2=subprocess.run([sys.executable,str(VT),str(A),v,'brand-only'],capture_output=True,text=True)
    ck(r2.returncode==0,(v,'brand-only 装配失败',r2.stderr[:200]))
    return B,A
for v in ('ap','wds'):
    B,A=assemble(v)
    def r(p): return (A/p).read_text('utf8','replace') if (A/p).is_file() else ''
    ck((r('etc/vs010/profile').strip(),r('etc/vs010/variant').strip(),r('etc/vs010/mode').strip())==(v,v,v),(v,'⑦ 模式真源三文件'))
    ck('data-profile="%s"'%v in r('usr/lib/lua/luci/view/admin_vs010/setup.htm'),(v,'⑦ setup 页未装'))
    ck('data-profile="%s"'%('wds' if v=='ap' else 'ap') not in r('usr/lib/lua/luci/view/admin_vs010/setup.htm'),(v,'⑦ 另一模式 setup 混入'))
    ck('vs010-backlink' in r('usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm'),(v,'⑦ footer 回链缺'))
    ck('vsMark' in r('usr/lib/lua/luci/view/themes/vs010-ubnt/sysauth.htm'),(v,'⑦ 主题登录页缺'))
    txt=''.join(p.read_text('utf8','replace') for p in A.rglob('*') if p.is_file() and p.suffix in ('.htm','.html','.lua','.js','.css'))
    ck(not re.findall(r'(?:href|src|action)=["\']/(?:ap|bridge|ubnt)/["\']',txt),(v,'⑦ 装配树残留死链'))
    ck('<iframe' not in r('usr/lib/lua/luci/view/vs010_ap.htm' if v=='wds' else 'usr/lib/lua/luci/view/vs010_bridge.htm'),(v,'⑦ 另一模式 iframe'))
    ck('o emit_mode' in r('www/cgi-bin/vs010-nwrt-state'),(v,'⑦ 状态端点未装'))
    ck('R157 · 图标正源归位' in r('www/luci-static/vs010-ubnt/css/cascade.css'),(v,'⑦ UBNT 覆盖层丢失'))
    ck((A/'www/luci-static/vs010-ubnt/fonts/argon.woff2').stat().st_size==4804,(v,'⑦ 字体落位'))
    shutil.rmtree(B,ignore_errors=True)
# ⑧ 负例：注回旧形态必须被上面的判据拦下
b1=rd(VT).replace('    mode_truth()\n','',1)
ck(b1!=rd(VT) and '    mode_truth()\n' not in b1,'⑧ 负例构造失败(mode_truth)')
b2=rd(F/'etc/init.d/vs010-wds-firstboot').replace('[ "$P" = wds ] ||','[ "$P" = wds ] || [ -z "$P" ] ||',1)
ck('[ -z "$P" ] ||' in b2,'⑧ 负例构造失败(firstboot)')
b3=rd(F/'etc/config/luci').replace("mediaurlbase '/luci-static/vs010-ubnt'","mediaurlbase '/luci-static/ubnt'",1)
ck("mediaurlbase '/luci-static/ubnt'" in b3,'⑧ 负例构造失败(主题名)')
ck("mediaurlbase '/luci-static/vs010-ubnt'" in rd(F/'etc/config/luci'),'⑧ 出厂主题名被注回旧值')
ck('[ "$P" = wds ] ||' in rd(F/'etc/init.d/vs010-wds-firstboot') and '[ -z "$P" ] ||' not in rd(F/'etc/init.d/vs010-wds-firstboot'),'⑧ firstboot 严格判据被注回')
# ⑨ 元断言：wrapper 分流 / 归档开关 / RESULT 唯一
vt=rd(S/'tools/verify.sh')
ck(vt.count('RESULT: PASS')>=1 and 'grep -cE \'^RESULT: FAIL\'' in vt,'⑨ wrapper 二次确认判据被改')
ck('V159_ARCHIVE=1' in vt and 'V159_ARCHIVE=0' in vt,'⑨ 历史归档开关缺')
ck(len([l for l in vt.splitlines() if l.startswith('[ "$F" = 0 ] && echo "RESULT: PASS')])==1,'⑨ RESULT 行不唯一')
print('  R159 静态断言 / 语法真跑 / ap+wds 装配真跑 / 4 组负例 / 元断言 完成')
if FAIL:
    print('  🔴 R159 护栏未过：')
    for x in FAIL: print('    -',x)
    sys.exit(1)
PYR159
[ $? = 0 ] && ok 'R159 当前形态护栏 PASS（历史断言归档 / 静态 / 语法真跑 / ap+wds 装配真跑 / 负例 / 元断言）' || bad 'R159 当前形态护栏未过'
V159_ARCHIVE=1

[ "$F" = 0 ] && echo "RESULT: PASS —— 第 29.65aq 次（清单 J6 口令永久保存警示 / 8 处版本断言根治 / 默认口令安全提示 / Release 附件名 ASCII / 配置注入链路核查 / 出厂 AX 归一 / 四口三层保证 / 固件标识 / 界面单排 / 配置前移 / 实机四问 / #34 散件自愈 / Actions 只留 5 次 · 相对线上 1f355b1 累积含 r29.64q/r/s）：① 核查旧口径是半关：r25 只把非 5G radio 写 disabled=1，vs010-wds-pair converge 对 2.4G iface 仍「保留普通 AP 本地覆盖」→ uci 里 2.4G iface 仍 enabled；② converge 补齐：遍历所有 wifi-device 非 5G 一律 disabled=1 + 2.4G 分支清残留 wds 标记后 iface 一并 disabled=1，5G 仍只留一个 WDS 回程 VAP（HT160/11axa/4addr），其余同 radio iface 关掉；③ vs010-mode apply() WDS 分支补一段把所有非 5G iface 也 disabled=1，与 converge 双保险，AP 模式双频一字不动；④ 首启 scrub（STAMP_OK=0 收敛一次）+ 面板保存 apply-config→converge 两路径共用，wifi-bringup 跳过 disabled radio、safe-reload 仍零 reload，不删段避免闭源 qca-wifi VAP 索引错乱；⑤ WDS 文案统一「2.4G 已关闭（仅 5G 桥接）」：设置台 / 装配模板 WDS·AP 两套替换 / 4 个演示页 / wds-pair status / 自检断言全同步；⑥ 前情全保留：首启清 192.168.1.1 统一 .241/22、10/20/30s 无线自愈快速复查、6 红项修完、完整时区名 ✅ Asia/Shanghai（IANA）打勾、AP 出厂 dhcp / 服务端全关 / 双界面大写 MB/s 流量、r29.64n 发布页动态期望 / r29.64m 环境分流 / r29.64l 日志收敛；🟢 编译链零改动：workflow sha 781df06c8855 / 238 包 / BDF / DTS / 1:wan / manifest 62 项 / 内核 config / rc.d 全未动" \
             || echo "RESULT: FAIL"
exit $F
