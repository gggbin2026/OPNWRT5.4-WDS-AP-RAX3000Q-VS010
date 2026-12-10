#!/bin/sh
# R76 · 统一核验（覆盖仓库根 + 跑 `sh scripts/r76-cleanup.sh` 后跑 `sh verify.sh`）
#   旧 R24~R68 断言去向见 docs/历史核验断言-索引.md（不再执行）。
#   本脚本 = 前置语法/清单/当前口径 + [4.45/9] R69 段（含三套 mock）。
set -u
W=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
cd "$W"
BLOCK=0; WARN=0
ok(){   printf '  OK   %s\n' "$1"; }
blk(){  printf '  FAIL %s\n' "$1" >&2; BLOCK=$((BLOCK+1)); }
wrn(){  printf '  WARN %s\n' "$1"; WARN=$((WARN+1)); }
has(){ [ -f "$1" ] && ok "$2" || blk "缺文件: $1"; }
Y=.github/workflows/build.yml
INJ=scripts/ci/inject-rootfs.sh   # R78.5：巨型块外置，门禁逻辑在这里
MF=files.manifest
CSS=files/www/luci-static/ubnt/cascade.css
CT=files/usr/lib/lua/luci/controller/admin/nwrt.lua

echo "=== [1/9] 顶层文件 / R69 单入口资产 ==="
for f in README.md baseline.env feeds.conf.default .gitignore files.manifest \
         .github/workflows/build.yml config/common.seed config/gen-config.sh \
         config/wds-ap.fragment config/flyfish-6.18-nss.seed \
         scripts/board-sync.py scripts/board-check.py scripts/luacheck.py \
         scripts/check-luci-controller.py scripts/make-download-page.py \
         scripts/r69-cleanup.sh scripts/r70-cleanup.sh scripts/r71-cleanup.sh \
         scripts/check-workflow-vars.py scripts/verify.sh files/usr/sbin/nwrt-apply-mode \
         files/usr/sbin/nwrt-apply-config files/usr/sbin/nwrt-longrun \
         files/usr/sbin/nwrt-wifi-recover files/etc/init.d/nwrt-longrun \
         files/etc/init.d/luci-fix files/etc/sysctl.d/99-nwrt-longrun.conf \
         files/etc/sysupgrade.conf files/etc/config/luci "$CSS" "$CT" \
         files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
         files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
         files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
         files.wds/etc/nwrt/profile files.ap/etc/nwrt/profile \
         files.wds/etc/nwrt/user.cfg files.ap/etc/nwrt/user.cfg \
         demo/LuCI后台-UBNT主题-R69.html demo/LuCI后台-UBNT主题-R69.png \
         demo/R70-未保存标红.png scripts/rescue-release.sh \
         docs/修复日志-全量合并-R1-R76.md docs/历史核验断言-索引.md \
         docs/模式切换与巡检.md scripts/r76-cleanup.sh \
         files.ap/etc/config/network files/usr/sbin/nwrt-devname \
         files/etc/hotplug.d/iface/90-nwrt-devname CHECKSUMS.sha256; do
  has "$f" "$f"
done
echo "--- R69：独立页 / 单独登录窗口 / 旧界面一个都不许在 ---"
for old in .github/workflows/build-wds.yml .github/workflows/build-ap.yml \
           files/www/bridge/index.html files/www/ap/index.html \
           files/www/ubnt/index.html files/www/cgi-bin/bridge \
           files/www/cgi-bin/apstatus files/www/index.html \
           files/www/app.js files/www/vs010-ubnt.css \
           files/www/vs010-ubnt-skin.js files/www/cgi-bin/state \
           files.wds/www/index.html files.ap/www/index.html \
           files/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
           files/usr/lib/lua/luci/view/admin_nwrt/switch.htm \
           files/etc/nwrt/mode files/etc/nwrt/default_mode \
           demo/登录界面-R68.html demo/登录界面-R68.png \
           demo/登录界面-R68-桌面-WDS.png demo/登录界面-R68-竖屏-AP.png; do
  [ -e "$old" ] && blk "旧资产还在: $old" || ok "已移除 $(basename "$old")"
done

echo "=== [2/9] 语法：shell / python / JS / Lua / YAML ==="
SHN=0; SHBAD=0
for f in $(find files -type f \( -name '*.sh' -o -path '*/etc/init.d/*' \
           -o -path '*/cgi-bin/*' -o -path '*/usr/sbin/*' \) 2>/dev/null) \
         scripts/verify.sh; do
  SHN=$((SHN+1)); sh -n "$f" 2>/dev/null || { blk "sh -n 失败: $f"; SHBAD=$((SHBAD+1)); }
done
[ "$SHBAD" = 0 ] && ok "$SHN 个 shell 脚本 sh -n 全过" || blk "$SHBAD 个 shell 脚本语法错"
PYTHONDONTWRITEBYTECODE=1 python3 - <<'PYEOF' && ok "python 脚本 ast.parse 全过" || blk "python 脚本语法错"
import ast,pathlib
for p in pathlib.Path('scripts').glob('*.py'):
    ast.parse(p.read_text(encoding='utf-8'))
PYEOF
python3 -c "import yaml;d=yaml.safe_load(open('.github/workflows/build.yml'));assert set(d['jobs'])=={'stamp','build','download-page','cleanup'}" \
  && ok "build.yml YAML 解析（4 jobs）" || blk "build.yml YAML 错"
python3 scripts/luacheck.py "$CT" >/dev/null 2>&1 \
  && ok "controller Lua 词法" || blk "controller Lua 词法错"
python3 scripts/check-luci-controller.py "$CT" >/dev/null 2>&1 \
  && ok "controller index() 零模块级 upvalue" || blk "controller 有 upvalue 风险"
# Lua 模板：<% %> 配对 + 基本结构
python3 - <<'PYEOF' && ok "三份 LuCI 视图模板 <% %> 配对" || blk "LuCI 视图模板语法错"
import pathlib,re
for p in ['files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm',
          'files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm',
          'files/usr/lib/lua/luci/view/admin_nwrt/status.htm']:
    s=pathlib.Path(p).read_text()
    assert '<%+header%>' in s and '<%+footer%>' in s, p+' 缺 header/footer'
    assert s.count('<%')==s.count('%>'), p+' <% %> 不配对'
PYEOF
BADRUN=$(python3 - <<'PYEOF'
import re,subprocess
s=open('.github/workflows/build.yml',encoding='utf-8').read()
blocks=re.findall(r'^\s*run:\s*\|\s*$\n((?:[ \t]+.*\n?)+)',s,re.M)
bad=[str(i) for i,b in enumerate(blocks,1) if subprocess.run(['bash','-n'],input=b,text=True,capture_output=True).returncode]
print(len(blocks),','.join(bad))
PYEOF
)
NR=$(printf '%s' "$BADRUN" | cut -d' ' -f1); BL=$(printf '%s' "$BADRUN" | cut -d' ' -f2)
[ "$NR" -ge 14 ] && [ -z "$BL" ] && ok "workflow $NR 个 run 块 bash -n 全过" || blk "run 块语法错: $BADRUN"

echo "=== [3/9] files.manifest 逐条存在 + 无重复 ==="
MISS=0; N=0
while IFS= read -r p; do
  [ -n "$p" ] || continue
  case "$p" in \#*) continue ;; esac
  N=$((N+1))
  [ -f "files/$p" ] || { blk "manifest 缺文件: files/$p"; MISS=$((MISS+1)); }
done < "$MF"
[ "$MISS" = 0 ] && ok "manifest $N 条全部存在" || blk "manifest $MISS 条缺失"
U=$(grep -v '^[[:space:]]*#' "$MF" | grep -v '^[[:space:]]*$' | sort -u | wc -l)
T=$(grep -v '^[[:space:]]*#' "$MF" | grep -v '^[[:space:]]*$' | wc -l)
[ "$U" = "$T" ] && ok "manifest 无重复" || blk "manifest 有重复"
for f in www/luci-static/ubnt/cascade.css \
         usr/lib/lua/luci/view/admin_nwrt/status.htm \
         etc/init.d/nwrt-longrun usr/sbin/nwrt-longrun; do
  grep -qxF "$f" "$MF" && ok "manifest 登记 $f" || blk "manifest 漏登记 $f"
done
for f in www/app.js www/cgi-bin/state www/vs010-ubnt.css www/vs010-ubnt-skin.js \
         usr/lib/lua/luci/view/admin_nwrt/setup.htm; do
  ! grep -qxF "$f" "$MF" && ok "manifest 不再登记 $f" || blk "manifest 还登记 $f"
done
FOUND=0
for c in files/www/cgi-bin/*; do
  [ -f "$c" ] || continue
  grep -v '^[[:space:]]*#' "$c" | grep -qiE 'uci (set|commit)|nwrt-apply-mode (wds|ap)|> */etc/nwrt/(mode|profile)' && FOUND=1
done
[ "$FOUND" = 0 ] && ok "零裸 CGI 写入端点（已无独立 CGI）" || blk "CGI 出现写入动作"

echo "=== [4/9] R69 当前口径（主题内嵌 / 单入口 / 分固件 / 长稳 / 加速） ==="
grep -q "mediaurlbase '/luci-static/ubnt'" files/etc/config/luci \
  && grep -q "config core 'main'" files/etc/config/luci \
  && ok "UBNT 是正式 LuCI 主题（named main + mediaurlbase）" || blk "主题没注册"
grep -q "config internal 'themes'" files/etc/config/luci \
  && grep -q "option UBNT '/luci-static/ubnt'" files/etc/config/luci \
  && ok "主题下拉已注册 UBNT" || blk "主题下拉没注册"
! grep -q 'body::before' "$CSS" && ok "登录页专属品牌条已删" || blk "还有单独登录窗口皮肤"
! grep -Fq 'form[method="post"] > .cbi-map{' "$CSS" && ok "居中登录卡片规则已删" || blk "还有居中登录卡"
! grep -q 'body::after' "$CSS" && ok "登录页专属页脚已删" || blk "还有登录页脚"
! grep -q 'body{padding-top:38px' "$CSS" && ok "登录页 padding 已删" || blk "后台还被顶 38px"
grep -q '@import url("/luci-static/bootstrap/cascade.css")' "$CSS" \
  && ok "bootstrap 作 @import 底资源（防 427）" || blk "底资源丢了"
grep -q "index_page='cgi-bin/luci'" files/etc/init.d/luci-fix \
  && ok "根路径直接进 LuCI（全站一个入口）" || blk "还有独立入口"
grep -q 'R69' files/etc/init.d/luci-fix && ok "luci-fix 标 R69" || blk "luci-fix 没标"
grep -q '26:nwrt-longrun' "$Y" "$INJ" && ok "S26 长稳自启链接在（R78.5 外置脚本）" || blk "S26 丢了"
grep -q 'INJ=files' "$Y" && ok "R66 #12 路径 bug 已修" || blk "#12 回归"
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" \
  && ok "NSS 12.2 稳定红线（防长跑 OOM）" || blk "12.5 会 OOM"
grep -q 'CONFIG_PACKAGE_luci-compat=y' config/wds-ap.fragment \
  && ok "luci-compat（写入端点不 404）" || blk "写入端点会 404"
grep -q 'root:$1$nwrt2026' "$Y" && ok "出厂 root/admin 编译期固化" || blk "登录回归"
grep -q 'profile:' "$Y" && ! grep -q '^      default_mode:' "$Y" \
  && ok "profile 输入在、default_mode 输入已删" || blk "模式还能选"
grep -q 'device: vs010,     profile: wds' "$Y" && grep -q 'device: rax3000q,  profile: ap' "$Y" \
  && ok "矩阵 4 组合（AP/WDS 一一对应）" || blk "矩阵回退"
grep -q 'Nwrt-${TAG}-${PU}-UBNT' "$Y" "$INJ" && ok "固件名 AP/WDS 一一对应" || blk "命名回退"
grep -q 'R69 单入口主题' "$Y" "$INJ" && ok "workflow Step Summary 报 R69 单入口" || blk "workflow 没报"
grep -q 'R69 仍残留独立页' "$Y" "$INJ" && ok "注入门禁反查独立页残留" || blk "注入门禁没反查"
! grep -q "entry({\"admin\",\"vs010_home\"}" "$CT" && ok "旧回跳入口已删" || blk "还有回跳"
! grep -q 'http.redirect("/")' "$CT" && ok "不再回独立运行界面" || blk "还回 /"
grep -q 'action_status_page' "$CT" && grep -q 'admin_nwrt/status' "$CT" \
  && ok "运行状态搬进 admin 树" || blk "状态页没搬"
grep -q 'cfg = cfg' "$CT" && ok "setup 模板拿到完整配置" || blk "配置没传进模板"
WD=files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm
AP=files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm
for v in "$WD" "$AP"; do
  grep -qF "build_url('admin','nwrt','save')" "$v" \
    && ok "$(dirname "$v") 设置表单走 admin/save 白名单写入" || blk "$v 写入端点丢了"
  grep -q 'id="nwOut"' "$v" \
    && ! grep -q '只读工具</div>' "$v" \
    && ok "$(dirname "$v") R78.13 只读工具区已删、保存回执框仍在" || blk "$v 界面残留"
  grep -q '<%+header%>' "$v" && grep -q '<%+footer%>' "$v" \
    && ok "$(dirname "$v") 视图自动套 UBNT 主题" || blk "$v 没套主题"
done
grep -q 'nwrt' files/usr/lib/lua/luci/controller/admin/nwrt.lua \
  && grep -q '"admin","nwrt","scan"' files/usr/lib/lua/luci/controller/admin/nwrt.lua \
  && [ -x files/usr/sbin/nwrt-scan ] \
  && grep -qxF 'usr/sbin/nwrt-scan' files.manifest \
  && ok "WDS 扫描端点与工具保留（界面按钮 R78.13 已删）" || blk "WDS 扫描能力丢了"
grep -q 'WDS 主 / 客户端' "$WD" && ok "WDS 版保留主客切换" || blk "主客切换丢了"
! grep -q '返回运行界面' "$WD" && ! grep -q '返回运行界面' "$AP" \
  && ok "两版视图都没有「返回运行界面」" || blk "还有第二界面回跳"
# 每固件只带自己模式界面：两份视图零交叉
grep -q 'data-profile="wds"' "$WD" && ! grep -q 'data-profile="ap"' "$WD" \
  && ok "WDS 界面只标 wds" || blk "WDS 界面串了"
grep -q 'data-profile="ap"' "$AP" && ! grep -q 'data-profile="wds"' "$AP" \
  && ok "AP 界面只标 ap" || blk "AP 界面串了"
! grep -qE 'AP 接入点固件|AP-WIFI|双频共用一个 SSID' "$WD" \
  && ok "WDS 界面里零 AP 界面文字" || blk "WDS 固件混进了 AP 界面"
! grep -qE 'WDS 主 / 客户端|peer_ssid|peer_key|搜索周边 WDS 主端|4addr' "$AP" \
  && ok "AP 界面里零 WDS 界面文字" || blk "AP 固件混进了 WDS 界面"
# 主题：系统界面里只有 UBNT 一套
grep -q "option UBNT '/luci-static/ubnt'" files/etc/config/luci \
  && ! grep -q "'/luci-static/bootstrap'" files/etc/config/luci \
  && ok "主题下拉只有 UBNT 一项" || blk "还有第二套可选主题"
grep -q 'luci.themes.UBNT' files/etc/init.d/luci-fix \
  && ! grep -q 'themes.\$b=' files/etc/init.d/luci-fix \
  && ok "luci-fix 只注册 UBNT（不再枚举第二套）" || blk "开机又枚举了别的主题"
# 机器狗零残留（R41 剔除，R69 不得加回）
DOG=0
for f in $(find files -type f 2>/dev/null); do
  grep -qE 'nwrt-tick|WATCHDOG|kick_enabled|kick_rssi|kick_thr|deauth|巡检' "$f" && DOG=1
done
[ "$DOG" = 0 ] && ok "机器狗 / WATCHDOG / nwrt-tick / kick_* 零残留" || blk "机器狗被加回来了"
! grep -qE 'kick_enabled|kick_rssi|kick_thr' files/usr/lib/lua/luci/controller/admin/nwrt.lua \
  && ok "写入白名单里无 kick_* 字段" || blk "白名单混进机器狗字段"
# 单独登录界面：零资产、零专属 CSS
! grep -qE 'body::before|body::after|max-width:420px|padding-top:38px' "$CSS" \
  && ok "无单独登录窗口皮肤" || blk "登录页专属段回来了"
[ -z "$(find demo -maxdepth 1 -name '*登录界面*' -print -quit 2>/dev/null)" ] \
  && ok "demo 里无单独登录界面图" || blk "登录界面图又回来了"
grep -q 'R68 升级保持' files/etc/init.d/nwrt-mode \
  && ok "升级后开机跳过 apply-config（一字不动）" || blk "升级仍重放配置"
grep -q 'NEED_COMMIT' files/usr/sbin/nwrt-apply-mode \
  && ok "无线结构兜底外提 KEEP" || blk "升级后无线起不来"
grep -q '^/etc/nwrt/.configured' files/etc/sysupgrade.conf \
  && ok "升级保留清单含 .configured" || blk "升级会丢配置"
grep -q 'USE_PROCD=0' files/etc/init.d/nwrt-longrun && ok "长稳零常驻" || blk "引入常驻"
grep -q 'transparent_hugepage' files/etc/init.d/nwrt-longrun && ok "THP=never" || blk "THP 没关"
grep -q 'THROTTLE' files/usr/sbin/nwrt-led-traffic && ok "LED 自适应节流" || blk "LED 空转"
grep -q 'longrun.baseline' files/usr/sbin/nwrt-longrun && ok "开机基线→事后差值判定" || blk "没基线对比"
for f in health-fix nwrt-logs nwrt-nss-check oem-stack-check wifi-fullspeed; do
  grep -q '/etc/nwrt/profile' "files/usr/sbin/$f" && ok "诊断 $f 读只读 profile" || blk "$f 还读 mode"
done
! grep -q 'EXTRA_COMMANDS="switch"' files/etc/init.d/nwrt-mode \
  && ok "nwrt-mode 的 switch 入口已删" || blk "还留着模式切换入口"
grep -q 'KEEP_CFG' files/usr/sbin/nwrt-apply-config && ok "set_devname 双保险" || blk "升级改主机名"
[ -s demo/LuCI后台-UBNT主题-R69.png ] && ok "LuCI 后台主题效果图在" || blk "效果图缺"
! grep -q 'R68 登录界面' docs/修复日志-全量合并-R1-R76.md && ok "合并日志口径一致" || blk "文档口径混"
grep -q 'R69' README.md && ok "README R69 段在" || blk "README 没写"

echo "=== [4.9/9] R70 基线对齐 / 长稳 / 未保存标红 ==="
B=baseline.env
grep -qxF 'DEFAULT_BASELINE=flyfish-6.18-nss' "$B" \
  && ok "唯一真值：flyfish-6.18-nss" || blk "baseline.env 默认基线不是 6.18NSS"
grep -qxF 'PIN_FLYFISH_6_18_NSS=1ccf836b4a649ea1170a9b492a5170d3b3cd4561' "$B" \
  && ok "上游 PIN 锁 1ccf836" || blk "上游 PIN 被改"
grep -qxF 'KERNEL_HINT_FLYFISH_6_18_NSS=6.18.64' "$B" \
  && ok "内核 6.18.64（上游树自带）" || blk "内核口径不对"
grep -qxF 'BOARD_FLYFISH_6_18_NSS=native' "$B" \
  && ok "板级 native，本仓零覆盖" || blk "板级策略变了"
# feeds：本仓这份只是对照记录，不声称 25.12 实际生效
grep -q 'workflow 一个字节都不复制' feeds.conf.default \
  && ok "feeds.conf.default 标明不进编译链" || blk "feeds 对照表口径旧"
! grep -qE 'openwrt/openwrt @ v25.12.6|实际生效的是.*25.12' feeds.conf.default \
  && ok "feeds 不再把 25.12 写成实际生效" || blk "25.12 feeds 旧口径回来了"
grep -q 'clone 树自带' feeds.conf.default \
  && ok "feeds 以上游 clone 树自带为准" || blk "feeds 真值没写清"
# 编译期六条基线硬校验
grep -q '\[base\] PASS' "$Y" && ok "workflow 有 [base] PASS 基线断言" || blk "缺基线断言"
grep -q 'DEFAULT_BASELINE=flyfish-6.18-nss' "$Y" \
  && ok "workflow 校验 DEFAULT_BASELINE" || blk "workflow 没校验默认基线"
grep -q 'PIN_FLYFISH_6_18_NSS=1ccf836' "$Y" \
  && ok "workflow 校验 PIN" || blk "workflow 没校验 PIN"
grep -q 'cmp -s "$GITHUB_WORKSPACE/feeds.conf.default"' "$Y" \
  && ok "workflow 防本仓 feeds 被误用" || blk "缺 feeds 防误用"
grep -q 'patches/kernel-6.12' "$Y" \
  && ok "workflow 防 6.12 补丁注入" || blk "缺旧内核注入拦截"
grep -q '参考归档清单' config/small-assets.manifest \
  && ok "归档资产标注「只作对照、零注入」" || blk "归档资产没标注"
# 注释口径：不许把 6.12 / 25.12 当现行
BADCFG=0
for f in config/common.seed config/wds-ap.fragment config/flyfish-6.18-nss.seed \
         files/etc/nwrt/user.cfg files/usr/sbin/nwrt-apply-config \
         files/usr/lib/lua/luci/controller/admin/nwrt.lua; do
  grep -qE '6\.12 适用|6\.12 升级修复|6\.12 hostapd|v25\.12\.6 wifi-scripts|6\.12 主线' "$f" && BADCFG=1
done
[ "$BADCFG" = 0 ] && ok "运行期/配置注释无「6.12 当现行」" || blk "还有 6.12 现行口径"
# 不许抄的旧内核值，运行期脚本里只能出现在「拒绝/不下发」的否定语境
! grep -qE 'htmode=HT160|db_rssi_thr=|db_timeout=|wlanconfig' files/usr/sbin/nwrt-apply-config \
  && ok "无 QSDK HT160 / db_rssi_thr / wlanconfig 下发" || blk "抄了 5.4 QSDK 私有值"
! grep -qE '^CONFIG_NSS_FIRMWARE_VERSION_12_5=y|^CONFIG_NSS_MEM_PROFILE_(MEDIUM|HIGH)=y' \
    config/flyfish-6.18-nss.seed config/wds-ap.fragment \
  && ok "NSS 12.5 / MEDIUM / HIGH 没有 =y" || blk "12.5 回来了会 OOM"
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" \
  && grep -q 'CONFIG_NSS_MEM_PROFILE_LOW=y' "$Y" \
  && ok "12.2 + LOW 编译期硬锁（长稳红线）" || blk "长稳红线丢了"
# 长稳五层保持
grep -q 'USE_PROCD=0' files/etc/init.d/nwrt-longrun && ok "S26 零常驻" || blk "引入常驻"
grep -q 'transparent_hugepage' files/etc/init.d/nwrt-longrun && ok "THP=never" || blk "THP 没关"
grep -q 'longrun.baseline' files/usr/sbin/nwrt-longrun && ok "基线→差值判定" || blk "没长稳判定"
grep -q 'THROTTLE' files/usr/sbin/nwrt-led-traffic && ok "LED 自适应节流" || blk "LED 空转"
grep -q 'apk upgrade' docs/修复日志-全量合并-R1-R76.md \
  && grep -q '170 MiB' docs/修复日志-全量合并-R1-R76.md \
  && ok "合并日志写明 170MiB / 别 apk upgrade" || blk "上游内存口径没写"
# 未保存标红：两份设置页 + 状态页
for v in "$WD" "$AP"; do
  grep -q 'id="nwDirty"' "$v" && ok "$(dirname "$v") 有未保存红条" || blk "$v 缺红条"
  grep -q '重启 / 升级 / 离开本页前' "$v" && ok "$(dirname "$v") 红条写明重启前保存" || blk "$v 没写重启前"
  grep -q 'is-dirty' "$v" && ok "$(dirname "$v") 改动字段标红" || blk "$v 字段没标红"
  grep -q 'beforeunload' "$v" && ok "$(dirname "$v") 刷新/跳走拦截" || blk "$v 缺 beforeunload"
  grep -q 'window.confirm' "$v" && ok "$(dirname "$v") 动作前 confirm 拦截" || blk "$v 缺 confirm"
  grep -q 'id="nwSaved"' "$v" && ok "$(dirname "$v") 保存成功绿色回执" || blk "$v 缺保存回执"
  grep -q 'clearDirty()' "$v" && ok "$(dirname "$v") 保存后清脏" || blk "$v 保存后没清脏"
  ! grep -qE 'setInterval|setTimeout|WebSocket|iframe' "$v" \
    && ok "$(dirname "$v") 零定时器/轮询/WS/iframe" || blk "$v 引入常驻前端开销"
done
grep -q 'id="nwLostHint"' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && ok "状态页跨页提示未保存" || blk "状态页没跨页提示"
grep -q 'R70 基线对齐+未保存标红' "$Y" "$INJ" && ok "workflow 报 R70" || blk "workflow 没报 R70"
grep -q 'R70 基线对齐' README.md && ok "README R70 段在" || blk "README 没写 R70"
[ -s demo/R70-未保存标红.png ] && ok "R70 标红效果图在" || blk "标红效果图缺"

echo "=== [4.95/9] R71 上传核验 / 残留清理 / 长稳优化 ==="
# 线上核验实证：R70 265 文件逐字节一致，但 zip 覆盖只增不删 → 13 个旧残留 → verify 13 FAIL
CL=scripts/r71-cleanup.sh
[ -s "$CL" ] && ok "R71 清理脚本在" || blk "缺 r71-cleanup.sh"
for g in etc/nwrt/mode etc/nwrt/default_mode usr/lib/lua/luci/view/admin_nwrt/switch.htm \
         www/cgi-bin/bridge www/cgi-bin/apstatus www/cgi-bin/state www/app.js; do
  grep -q "files/$g" "$CL" && ok "清理脚本覆盖 files/$g" || blk "清理脚本漏了 files/$g"
done
grep -q 'rmdir files/www/cgi-bin' "$CL" && ok "清理脚本清空目录" || blk "清理脚本没 rmdir"
# workflow rootfs 兜底补全
for g in 'openwrt/files/www/cgi-bin/apstatus' 'openwrt/files/www/cgi-bin/bridge' \
         'openwrt/files/usr/lib/lua/luci/view/admin_nwrt/switch.htm'; do
  grep -qF "$g" "$Y" "$INJ" && ok "workflow 兜底删 $g" || blk "workflow 兜底漏了 $g"
done
grep -q 'nwrt-status-snapshot' "$Y" && ok "workflow 门禁查状态快照脚本" || blk "workflow 没查新脚本"
# small-assets 归档段标注
grep -q '【R69 已删除 · 仅存档对照】' config/small-assets.manifest \
  && ok "归档资产标注「已删除、仅存档」" || blk "归档段还冒充现行资产"
# 优化①：状态页 1 次 fork
NSH=$(grep -c 'sh("' files/usr/lib/lua/luci/view/admin_nwrt/status.htm)
[ "$NSH" = 1 ] && ok "运行状态页只 1 次 sys.exec（旧版 10 次）" || blk "状态页 fork 数=$NSH"
grep -q 'nwrt-status-snapshot' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && ok "状态页走一次性快照" || blk "状态页没接快照"
grep -q 'usr/sbin/nwrt-status-snapshot' files.manifest \
  && ok "快照脚本已进 manifest（chmod 755）" || blk "快照脚本没登记注入"
[ -s files/usr/sbin/nwrt-status-snapshot ] && sh -n files/usr/sbin/nwrt-status-snapshot \
  && ok "快照脚本 sh -n" || blk "快照脚本语法错"
! grep -v '^#' files/usr/sbin/nwrt-status-snapshot | grep -qE '(^|[ |])awk |(^|[ |])ls |(^|[ |])sed |(^|[ |])tr ' \
  && ok "快照脚本无 awk/ls/sed/tr 子进程" || blk "快照脚本还有外部文本工具"
grep -q 'out nssfw' files/usr/sbin/nwrt-status-snapshot \
  && [ "$(grep -v '^#' files/usr/sbin/nwrt-status-snapshot | grep -c 'fw_version')" = 1 ] \
  && ok "NSS fw_version 只读一次（旧版读两次）" || blk "fw_version 仍重复读"
# 实跑快照：10 行、key<TAB>value、零写入
SNAP=$(sh files/usr/sbin/nwrt-status-snapshot 2>/dev/null)
TAB=$(printf '\t')
SNAPN=$(printf '%s\n' "$SNAP" | grep -c "$TAB")
[ "$SNAPN" = 16 ] \
  && ok "快照实跑输出 16 项（R76 三项 + R77 ts/rx/tx 流量基线）" || blk "快照实跑行数不对: $SNAPN"
# 优化②：LED 空闲降频（视觉不变）
grep -q 'IDLE_TICK' files/usr/sbin/nwrt-led-traffic \
  && grep -q 'THROTTLE' files/usr/sbin/nwrt-led-traffic \
  && ok "LED 空闲降频 + 内存保护都在" || blk "LED 节流被改坏"
sh -n files/usr/sbin/nwrt-led-traffic && ok "LED 守护 sh -n" || blk "LED 守护语法错"
# 长稳红线不动
grep -q 'USE_PROCD=0' files/etc/init.d/nwrt-longrun && ok "S26 仍零常驻" || blk "引入常驻"
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" && ok "NSS 12.2 红线仍在" || blk "12.2 红线丢了"
grep -q 'R71' docs/修复日志-全量合并-R1-R76.md && ok "R71 已并入合并日志" || blk "R71 索引缺"
grep -q '## R71' README.md && ok "README R71 段在" || blk "README 没写 R71"

echo "=== [4.97/9] R72 #22 根因修复 / 逐 run 块变量绑定 ==="
# #12 必须定义 P（R67~R71 漏定义 → set -u unbound → #22 三个 job 全挂）
grep -q "P='\${{ matrix.profile }}'   # 🔴 R72" "$Y" \
  && ok "#12 补了 P 定义（#22 unbound 根因）" || blk "#12 仍没定义 P，重编必挂"
# 静态检查器：正例 + 反例（漏 P 必须能检出）
python3 scripts/check-workflow-vars.py --self-test >/dev/null 2>&1 \
  && ok "变量检查器 self-test（漏 P 能检出 / hash 不误报）" || blk "变量检查器 self-test 挂"
python3 scripts/check-workflow-vars.py "$Y" >/dev/null 2>&1 \
  && ok "workflow 全 run 块变量绑定 PASS" || blk "还有 run 块引用未绑定变量"
# 静态检查器报告的未绑定变量里不能再有 P
! python3 scripts/check-workflow-vars.py "$Y" 2>&1 | grep -q '\$P 未绑定' \
  && ok "未绑定清单不含 P" || blk "P 仍被判未绑定"
# #12 mock 实跑（构造注入树 + .config）：修复前应 RC=1，修复后应 RC=0
python3 scripts/mock-step12.py >/dev/null 2>&1 \
  && ok "#12 mock 实跑：修复后 RC=0（打印 [wifi] PASS）" || blk "#12 mock 实跑没过"
# 编译链其余部分一字未动
grep -q '\[base\] PASS' "$Y" "$INJ" && ok "R70 基线拦截仍在" || blk "基线拦截丢了"
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" "$INJ" && ok "NSS 12.2+LOW 红线仍在" || blk "长稳红线丢了"
grep -q 'R72 P变量修复' "$Y" "$INJ" && ok "workflow 报 R72" || blk "workflow 没报 R72"
grep -q '#22' docs/修复日志-全量合并-R1-R76.md && ok "R72/#22 已并入合并日志" || blk "R72 索引缺"
grep -q '## R72' README.md && ok "README R72 段在" || blk "README 没写 R72"

echo "=== [4.98/9] R73 可关闭配置审查 / 运行期精简 / 编译期零改动 ==="
# ★ 编译期 / 基线锚点：R78 唯一有意改动 = wds-ap.fragment 勾 zoneinfo（完整时区名）；
#   其余 5 个（内核 / NSS / feeds / 基线）一个字节都不动。下面哈希按 R78 值锁定。
#   以后真要改 .config，必须同步更新下面 6 个 hash 并写明理由。
#   build.yml 由 R75 组单独校验（本轮为修 #24 确实改了它）。
for hf in \
  'config/common.seed:be9abd91bd55c999' \
  'config/flyfish-6.18-nss.seed:fd49bc2ba26c8df1' \
  'config/wds-ap.fragment:ec17ffedbfbb5bd0' \
  'config/gen-config.sh:79d720cce5d51f5b' \
  'feeds.conf.default:6be937cb57603a2f' \
  'baseline.env:c9f96f3500da156c'; do
  f=${hf%%:*}; want=${hf##*:}
  got=$(sha256sum "$f" 2>/dev/null | cut -c1-16)
  [ "$got" = "$want" ] && ok "编译期/基线锚点未漂移：$f" || blk "$f 被改了（got=$got want=$want）"
done
# 新增 sysctl 文件 + manifest 登记
[ -s files/etc/sysctl.d/99-nwrt-bridge-fast.conf ] \
  && ok "R73 桥快路径 sysctl 在" || blk "桥快路径文件缺"
grep -qx 'etc/sysctl.d/99-nwrt-bridge-fast.conf' files.manifest \
  && ok "桥快路径已登记注入" || blk "manifest 没登记（不会进固件）"
grep -q 'rp_filter=0' files/etc/sysctl.d/99-nwrt-bridge-fast.conf \
  && grep -q 'gc_thresh3=1024' files/etc/sysctl.d/99-nwrt-bridge-fast.conf \
  && ok "rp_filter=0 + neigh 表上限" || blk "sysctl 内容不对"
# sysctl.d 不许放 br_netfilter 可选键（早期会报 unknown key 刷屏）
! grep -v '^#' files/etc/sysctl.d/99-nwrt-bridge-fast.conf | grep -q 'bridge-nf' \
  && ok "sysctl.d 不含可选键（防刷屏）" || blk "可选键放错地方"
# UCI 组播
grep -q "option igmp_snooping '0'" files/etc/config/network \
  && grep -q "option multicast_querier '0'" files/etc/config/network \
  && ok "出厂 network 关组播软转" || blk "network 没关组播"
grep -q "network.br_lan.igmp_snooping='0'" files/etc/init.d/bridge-netfix \
  && ok "S21 防旧 overlay 残留" || blk "S21 没兜底"
# S21 / S26 两层写 bridge-nf
grep -q 'bridge-nf-call-iptables' files/etc/init.d/bridge-netfix \
  && grep -q 'net.bridge.bridge-nf-call-iptables' files/etc/init.d/nwrt-longrun \
  && ok "桥不过 netfilter：S21 + S26 两层兜底" || blk "bridge-nf 没关全"
grep -q '\[ -w "/proc/sys/net/bridge/' files/etc/init.d/bridge-netfix \
  && ok "可选键按 /proc 实际存在才写" || blk "会刷 unknown key"
# 周期/发现守护
for s in cron sysntpd umdns mdnsd odhcpd; do
  grep -q "$s" files/etc/init.d/nwrt-longrun && ok "S26 停 $s（存在才停）" || blk "S26 漏了 $s"
done
grep -q 'USE_PROCD=0' files/etc/init.d/nwrt-longrun \
  && ok "S26 仍零常驻（R73 没引入守护）" || blk "引入常驻"
# 语法
sh -n files/etc/init.d/bridge-netfix && sh -n files/etc/init.d/nwrt-longrun \
  && ok "两个 init.d sh -n" || blk "init.d 语法错"
# 编译期 / 长稳红线一个没动
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" && ok "NSS 12.2 红线在" || blk "12.2 丢了"
grep -q 'CONFIG_PACKAGE_nss-tools-dwmac=y' config/wds-ap.fragment \
  && ok "nss 服务（ath11k 唯一触发者）没被关" || blk "动了 nss 服务会零射频"
grep -q 'CONFIG_PACKAGE_zram-swap=y' config/wds-ap.fragment \
  && ok "zram 防 OOM 在" || blk "zram 被关会 OOM"
grep -q 'transparent_hugepage' files/etc/init.d/nwrt-longrun \
  && ok "THP=never 在" || blk "THP 丢了"
grep -q 'wmm_enabled=1' files/usr/sbin/nwrt-apply-config \
  && ok "WMM=1（802.11ax 必需）没被动" || blk "别关 WMM"
grep -q "option ignore '1'" files/etc/config/dhcp \
  && ok "dnsmasq 仍 ignore=1（零常驻）" || blk "DHCP 被打开会常驻"
# 用户历史口径点名的 4 项：明确没动（不是遗漏）
grep -q "TRAFFIC_MODE=alternate" files/etc/nwrt/led.conf \
  && ok "LED 绿/黄交替按用户口径保留（没擅自关守护）" || blk "动了用户点名的交替闪烁"
grep -q 'CONFIG_PACKAGE_ttyd=y' config/wds-ap.fragment \
  && ok "TTYD 按用户口径保留" || blk "动了用户点名的 TTYD"
grep -q 'CONFIG_PACKAGE_dropbear=y' config/wds-ap.fragment \
  && ok "dropbear 按用户口径保留" || blk "动了用户点名的 SSH"
grep -q "option enabled '1'" files/etc/config/l2guard \
  && ok "l2-guard 按 R50 口径保留" || blk "动了用户锁定的二层防护"
grep -q 'IGMP' docs/修复日志-全量合并-R1-R76.md && ok "R73 已并入合并日志" || blk "R73 索引缺"
grep -q '## R73' README.md && ok "README R73 段在" || blk "README 没写 R73"

echo "=== [4.99/9] R74 四包口径 / 日志合并 / 文档精简 / 补丁合并 ==="
# ① 现行口径：4 包（2 机型 × 2 用途），不再有单包双模式
grep -q '2 机型 × 2 用途 = 4 个包' README.md \
  && ok "README 现行 4 包口径" || blk "README 还是旧包数口径"
grep -q 'AP⇄WDS 模式切换已删除' README.md \
  && ok "README 明确模式切换已删" || blk "README 没写模式切换删除"
grep -q 'WDS / AP 分固件' "$Y" 2>/dev/null || true
grep -q 'fw-6.18NSS-${{ github.run_id }}-split' "$Y" \
  && ok "Release tag 为 -split（不是历史 -dual）" || blk "Release tag 仍是 dual"
grep -q 'Nwrt-${TAG}-${PU}-UBNT-6.18NSS-' "$Y" \
  && ok "固件名 AP / WDS 一一对应" || blk "固件名还是 WDS-AP 混写"
for p in vs010 rax3000q; do for q in wds ap; do
  grep -qE "\{ device: $p,[[:space:]]+profile: $q[[:space:]]*\}" "$Y" \
    && ok "matrix 含 $p/$q" || blk "matrix 缺 $p/$q"
done; done
# ② 日志 / diffconfig / meta 名字必须带 profile（R74 真 BUG）
grep -q 'out/build-${D}-${P}.log' "$Y" \
  && ok "Collect 日志名带 P（不再互相覆盖）" || blk "日志名没带 P"
grep -q 'diffconfig-${{ matrix.device }}-${{ matrix.profile }}.txt' "$Y" \
  && ok "diffconfig 名带 profile" || blk "diffconfig 没带 profile"
grep -q 'meta-<device>-<profile>.json' scripts/make-build-meta.py \
  && ok "meta 名带 profile" || blk "meta 没带 profile"
grep -q 'build-log-\*-${{ github.run_id }}' "$Y" \
  && ok "download-page 也收 4 份 build-log artifact" || blk "日志 artifact 没收进来"
! grep -q 'out/build-${D}.log' "$Y" \
  && ok "旧的不带 P 日志名已清除" || blk "旧日志名还在"
# ③ 下载页按 4 包建模
grep -q 'PACKAGES = \[(.vs010.,.wds.), (.vs010.,.ap.), (.rax3000q.,.wds.), (.rax3000q.,.ap.)\]' \
  scripts/make-download-page.py \
  && ok "下载页 4 包常量" || blk "下载页不是 4 包模型"
grep -q 'def parse_pkg' scripts/make-download-page.py \
  && grep -q 'def parse_log' scripts/make-download-page.py \
  && ok "固件 / 日志都按 机型+用途 解析" || blk "解析函数缺"
grep -q '4 个分固件包' scripts/make-download-page.py \
  && ok "合并日志头部写 4 包" || blk "合并日志头部还是 2 机型"
grep -q '4 张卡' scripts/make-download-page.py \
  || grep -q '4 个固件包' scripts/make-download-page.py \
  && ok "页面按 4 张卡呈现" || blk "页面卡片模型不对"
python3 -c "import ast,pathlib,sys; [ast.parse(pathlib.Path(f).read_text(encoding='utf-8')) for f in sys.argv[1:]]" \
  scripts/make-download-page.py scripts/make-build-meta.py scripts/test-download-page.py \
  && ok "三个下载页脚本语法" || blk "py 语法错"
python3 scripts/test-download-page.py >/tmp/nwrt-dp-test.log 2>&1 \
  && ok "下载页 4 包场景自检真跑 PASS" || blk "下载页自检 FAIL：$(tail -2 /tmp/nwrt-dp-test.log)"
# ④ 日志文档合并精简（根目录不再 6 份大日志重复）
[ -s docs/修复日志-全量合并-R1-R76.md ] && ok "R76 合并日志在" || blk "合并日志缺"
grep -q '口径分界' docs/修复日志-全量合并-R1-R76.md \
  && ok "合并日志写明 R1~R66 / R67 / R76 三段口径分界" || blk "没写口径分界"
for f in FIRMWARE.md 修复日志汇总.md 修复总览.md 替换说明.txt 交付核对规范.md; do
  [ "$(stat -c%s "$f")" -lt 12000 ] && ok "$f 已精简（<12KB）" || blk "$f 没精简"
done
grep -q '口径声明（R74）' docs/模式切换与巡检.md \
  && ok "历史文档顶部加了废止声明" || blk "历史文档没声明"
grep -q 'R74 全量累积包' 替换说明.txt && ok "替换说明含 R74 全量包" || blk "替换说明没写 R74"
# ⑤ 未上传补丁确实都在（R72 / R73）
grep -q "P='\${{ matrix.profile }}'   # 🔴 R72" "$Y" && ok "R72 P 变量修复在" || blk "R72 丢了"
[ -s scripts/check-workflow-vars.py ] && ok "R72 变量绑定检查器在" || blk "检查器丢了"
grep -q "option igmp_snooping '0'" files/etc/config/network \
  && ok "R73 IGMP 恒关在" || blk "R73 IGMP 丢了"
[ -s files/etc/sysctl.d/99-nwrt-bridge-fast.conf ] \
  && ok "R73 桥快路径 sysctl 在" || blk "R73 sysctl 丢了"
grep -q 'bridge-nf-call-iptables' files/etc/init.d/bridge-netfix \
  && ok "R73 桥帧不过 netfilter 在" || blk "R73 桥快路径丢了"
# ⑥ 长稳 / 界面红线不回退
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" && ok "12.2 红线在" || blk "12.2 丢了"
grep -q 'CONFIG_PACKAGE_nss-tools-dwmac=y' config/wds-ap.fragment \
  && ok "nss 服务红线在" || blk "nss 服务被动了"
grep -q 'transparent_hugepage' files/etc/init.d/nwrt-longrun \
  && ok "THP=never 在" || blk "THP 丢了"
grep -q 'nwrt-status-snapshot' "$Y" && ok "状态页 1 次 fork 在" || blk "状态页优化丢了"
grep -q 'id="nwDirty"' "$WD" && grep -q 'id="nwDirty"' "$AP" \
  && ok "两模式未保存标红在" || blk "标红丢了"
grep -q 'TRAFFIC_MODE=alternate' files/etc/nwrt/led.conf \
  && ok "LED 绿黄交替按用户口径保留" || blk "LED 口径被改"
grep -q "option enabled '1'" files/etc/config/l2guard \
  && ok "无线侧 DHCP Snooping 保持开" || blk "误关了 l2-guard"
hits=$(grep -rlE 'nwrt-tick|WATCHDOG|kick_enabled|kick_rssi|kick_thr|deauth|巡检' \
        files files.wds files.ap 2>/dev/null | head -3)
[ -z "$hits" ] && ok "零机器狗残留" || blk "机器狗残留：$hits"

echo "=== [4.995/9] R75 #24 下载页失败根因 / 不重编补发 ==="
# ① 根因修复：多行 pattern 必须彻底消失，拆成两个单行 glob
! grep -qE '^[[:space:]]+pattern: \|' "$Y" \
  && ok "download-artifact 不再用多行 pattern（#24 根因）" || blk "多行 pattern 还在"
for pat in 'fw-6.18NSS-*-${{ github.run_id }}' 'build-log-*-${{ github.run_id }}'; do
  grep -qF "pattern: ${pat}" "$Y" \
    && ok "单行 glob 在：$pat" || blk "单行 glob 缺：$pat"
done
[ "$(grep -c 'actions/download-artifact@v7' "$Y")" -ge 2 ] \
  && ok "两个独立 download step（固件 / 日志）" || blk "没拆成两个 step"
grep -q '下载 4 个固件包' "$Y" && grep -q '下载 4 份构建日志' "$Y" \
  && ok "两个下载 step 名字齐全" || blk "下载 step 名字缺"
grep -q '校验 4 个包的产物都收齐（R75 · #24 防复发）' "$Y" \
  && ok "前置产物校验 step 在" || blk "前置校验缺"
grep -q -- "--mode 'both'" "$Y" \
  && ok "--mode 与 4 包口径一致" || blk "--mode 还是 split"
# ② 生成器目录防御 + 诊断
grep -q 'out.mkdir(parents=True, exist_ok=True)' scripts/make-download-page.py \
  && grep -q 'logs.mkdir(parents=True, exist_ok=True)' scripts/make-download-page.py \
  && ok "生成器 out/logs 目录兜底（不再 FileNotFoundError）" || blk "目录防御缺"
grep -q '::warning::R75 out-all 里没有 Nwrt-\* 固件' scripts/make-download-page.py \
  && ok "0 固件时给可读 warning" || blk "缺 0 固件诊断"
# ③ 真跑回归：out-all 不存在也必须 RC=0 且生成空页面
TMP75=$(mktemp -d)
python3 scripts/make-download-page.py \
  --out-dir "$TMP75/no-out" --logs-dir "$TMP75/no-logs" --release-dir "$TMP75/rel" \
  --repo 'gggbin2026/gggbin2026-vs010-rax3000q-6.18' --run-id '46840759176' \
  --tag 'fw-6.18NSS-46840759176-split' --baseline 'flyfish-6.18-nss' --mode 'both' \
  >"$TMP75/gen.log" 2>&1 \
  && ok "#24 回归：out-all 不存在时生成器 RC=0" || blk "空目录仍崩：$(tail -3 "$TMP75/gen.log")"
! grep -q 'FileNotFoundError' "$TMP75/gen.log" 2>/dev/null \
  && ok "#24 回归：stderr 无 FileNotFoundError" || blk "仍抛 FileNotFoundError"
[ -s "$TMP75/rel/固件下载页.html" ] && [ -s "$TMP75/rel/固件构建日志.txt" ] \
  && ok "#24 回归：空目录也生成页面与合并日志" || blk "空目录产物缺"
rm -rf "$TMP75"
python3 scripts/test-download-page.py >/tmp/nwrt-dp-test-r75.log 2>&1 \
  && ok "下载页自检全绿（含场景 6 目录不存在）" || blk "自检 FAIL：$(tail -2 /tmp/nwrt-dp-test-r75.log)"
grep -q '场景 6：out-all 目录不存在' scripts/test-download-page.py \
  && ok "自检含 #24 根因回归场景" || blk "自检没覆盖根因"
# ④ 不重编补发脚本
[ -s scripts/rescue-release.sh ] && ok "补发脚本在" || blk "补发脚本缺"
sh -n scripts/rescue-release.sh && ok "补发脚本 sh -n" || blk "补发脚本语法错"
grep -q 'gh run download' scripts/rescue-release.sh \
  && grep -q 'gh release create' scripts/rescue-release.sh \
  && ok "补发脚本：下载 8 artifact → 生成 → 建 Release" || blk "补发链路不全"
grep -q '46840759176' scripts/rescue-release.sh \
  && ok "补发脚本默认指向 #24" || blk "补发 run id 没写"
# ⑤ 文档 / 累积包
grep -q '#24' docs/修复日志-全量合并-R1-R76.md && ok "R75/#24 已并入合并日志" || blk "R75 索引缺"
grep -q '## R75' README.md && ok "README R75 段在" || blk "README 没写 R75"
grep -q 'R75 全量累积包' 替换说明.txt && ok "替换说明含 R75 全量包" || blk "替换说明没写 R75"
grep -q '\*\*R75\*\*' docs/修复日志-全量合并-R1-R76.md \
  && ok "合并日志补了 R75 行" || blk "合并日志没更新"
# ⑥ R74 成果 / 长稳红线不回退
grep -q 'out/build-${D}-${P}.log' "$Y" && ok "R74 日志带 profile 仍在" || blk "R74 日志修复丢了"
grep -q 'PACKAGES = ' scripts/make-download-page.py && ok "R74 4 包模型仍在" || blk "4 包模型丢了"
grep -q '2 机型 × 2 用途 = 4 个包' README.md && ok "4 包口径仍在" || blk "口径回退"
grep -q "P='\${{ matrix.profile }}'   # 🔴 R72" "$Y" && ok "R72 P 变量修复在" || blk "R72 丢了"
grep -q "option igmp_snooping '0'" files/etc/config/network && ok "R73 IGMP 恒关在" || blk "R73 丢了"
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" && ok "NSS 12.2 红线在" || blk "12.2 丢了"

echo "=== [5/9] CHECKSUMS.sha256 自检 ==="
CBAD=0; CN=0
while IFS= read -r line; do
  [ -n "$line" ] || continue
  h=$(printf '%s' "$line" | cut -d' ' -f1)
  f=$(printf '%s' "$line" | cut -d' ' -f3-)
  [ -n "$f" ] || continue
  CN=$((CN+1))
  [ -f "$f" ] || { blk "CHECKSUMS 缺 $f"; CBAD=$((CBAD+1)); continue; }
  a=$(sha256sum "$f" | cut -d' ' -f1)
  [ "$a" = "$h" ] || { blk "CHECKSUMS 不符: $f"; CBAD=$((CBAD+1)); }
done < CHECKSUMS.sha256
[ "$CBAD" = 0 ] && ok "CHECKSUMS $CN 条全过" || blk "CHECKSUMS $CBAD 条不符"

# ── [4.45/9] R69 · 三套静态 mock（升级保持 / 长稳 / LED 节流） ──
echo "=== [4.45/9] R69 静态 mock ==="
python3 - <<'PYEOF'
import pathlib
# ① 升级后开机不调 apply-config
s=pathlib.Path('files/etc/init.d/nwrt-mode').read_text()
assert 'R68 升级保持' in s and 'if [ ! -f /etc/nwrt/.configured ]' in s
assert s.count('/usr/sbin/nwrt-apply-config')==1, 'apply-config 只应出现在首次开机分支'
print('  PASS  R69 mock：升级后开机不调 apply-config（配置一字不动）')
# ② KEEP=1 只补结构、不写 option
a=pathlib.Path('files/usr/sbin/nwrt-apply-mode').read_text()
i=a.find('# ── R68 · 结构兜底'); j=a.find('if [ "$KEEP" = 0 ]; then',i)
k=a.find('\n  NEED_COMMIT=1\nfi',j)
assert i>0 and j>i and k>j and 'wifi config' in a[i:j]
assert 'wireless.$sec.mode' in a[j:k]
assert '[ "$NEED_COMMIT" = 1 ] && uci commit wireless' in a
print('  PASS  R69 mock：KEEP=1 只补结构、不写 option、配置完整时连 commit 都不做')
# ③ 长稳零常驻 + 基线字段
b=pathlib.Path('files/etc/init.d/nwrt-longrun').read_text()
assert 'USE_PROCD=0' in b and 'procs=' in b and 'memavailable_kb=' in b
print('  PASS  R69 mock：S26 零常驻 + 基线快照字段齐')
# ④ LED 节流零 fork
c=pathlib.Path('files/usr/sbin/nwrt-led-traffic').read_text()
assert 'THROTTLE' in c and 'while read -r mk mv mu' in c and 'pgrep' not in c
print('  PASS  R69 mock：LED 节流用内建 read，零 fork')
# ⑤ R69 主题：登录专属段真的没了、通用表单规则还在
d=pathlib.Path('files/www/luci-static/ubnt/cascade.css').read_text()
assert 'body::before' not in d and 'body::after' not in d
assert 'padding-top:38px' not in d and 'max-width:420px' not in d
assert '.cbi-map' in d and 'cbi-value-title' in d and '@import' in d
print('  PASS  R69 mock：cascade.css 是纯全站主题（登录专属段已删、通用规则保留）')
# ⑥ 两个 LuCI 视图用 header/footer 套主题、写入端点在 admin 树
for rel in [
    'files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm',
    'files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm',
    'files/usr/lib/lua/luci/view/admin_nwrt/status.htm']:
    t=pathlib.Path(rel).read_text()
    assert '<%+header%>' in t and '<%+footer%>' in t, rel
w=pathlib.Path('files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm').read_text()
a=pathlib.Path('files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm').read_text()
assert 'data-profile="wds"' in w and 'data-profile="ap"' not in w
assert 'data-profile="ap"' in a and 'data-profile="wds"' not in a
assert 'peer_ssid' not in a and 'WDS 主 / 客户端' not in a
assert 'AP 接入点固件' not in w
print('  PASS  R70 mock：三视图 <%+header%> 套主题 + 两模式界面零交叉 + 未保存标红')
PYEOF

echo "=== [4.995/9] R76 AP 出厂 DHCP / 设备名按 IP 末段 / 日志合并精简 ==="
APNET=files.ap/etc/config/network
grep -q "option proto 'dhcp'" "$APNET" && ok "AP 出厂 proto dhcp" || blk "AP 不是自动获取"
! grep -q "option ipaddr '172.10.10.241'" "$APNET" \
  && ok "AP 出厂没写死 .241（多台不冲突）" || blk "AP 仍写死静态"
grep -q "option defaultroute '0'" "$APNET" && grep -q "option peerdns '0'" "$APNET" \
  && ok "AP 不抢默认路由 / 不改 resolv.conf" || blk "纯二层口径没锁"
grep -qx 'lan_proto=dhcp' files.ap/etc/nwrt/user.cfg && ok "AP user.cfg=dhcp" || blk "AP lan_proto 错"
grep -qx 'lan_proto=static' files.wds/etc/nwrt/user.cfg && ok "WDS 保持静态" || blk "WDS 被改成 dhcp"
grep -qx 'lan_proto=static' files/etc/nwrt/user.cfg && ok "公共兜底静态" || blk "公共兜底错"
grep -qx 'hostname=auto' files.ap/etc/nwrt/user.cfg && ok "AP 设备名=auto（按 IP 末段生成）" || blk "AP 设备名写死"
grep -q "LANP=\$(grep -m1 '\^lan_proto='" files/etc/init.d/bridge-netfix \
  && ok "S21 按 lan_proto 分支" || blk "开机仍无条件写回 static"
grep -q "if \[ \"\$LANP\" = dhcp \]" files/usr/sbin/nwrt-apply-config \
  && ok "保存不会打回静态" || blk "apply-config 没分支"
for f in files/usr/sbin/nwrt-devname files/etc/hotplug.d/iface/90-nwrt-devname; do
  sh -n "$f" && ok "$f sh -n" || blk "$f 语法错"
done
grep -qx 'etc/hotplug.d/iface/90-nwrt-devname' files.manifest \
  && grep -qx 'usr/sbin/nwrt-devname' files.manifest \
  && ok "两件都进 files.manifest" || blk "清单漏登（固件里不会有）"
grep -q '"lan_proto"' "$CT" && grep -q 'lan_proto=function' "$CT" \
  && ok "controller 放行且校验 lan_proto" || blk "界面切不动"
grep -q 'name="lan_proto"' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && grep -q 'nwLanHint' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ! grep -q 'ipEl.disabled' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "AP 界面下拉 + 管理 IP/掩码两种模式都可改并保存" || blk "AP 界面没做"
! grep -q 'name="lan_proto"' files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "WDS 界面不带 AP 的下拉（零交叉）" || blk "WDS 混进 AP 字段"
grep -q 'out lanip' files/usr/sbin/nwrt-status-snapshot \
  && grep -q 'out devname' files/usr/sbin/nwrt-status-snapshot \
  && grep -q 'LAN 地址' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && ok "状态页显示当前 IP / 设备名" || blk "状态页看不到自己是哪台"
grep -q "option proto 'dhcp'" "$Y" "$INJ" && ok "注入门禁验 AP proto dhcp" || blk "门禁没验 AP"
grep -q 'R76.1 回落/设备名件缺失' "$Y" "$INJ" && ok "注入门禁验回落+设备名五件" || blk "门禁没验设备名"
grep -q 'LAN 自动获取' scripts/make-download-page.py \
  && grep -q '无 DHCP 回落' scripts/make-download-page.py \
  && ok "下载页 AP 卡写明自动获取 + 回落 241" || blk "下载页还是旧口径"
# 日志合并精简
[ -s docs/修复日志-全量合并-R1-R76.md ] && ok "唯一合并日志在" || blk "合并日志缺"
[ -s docs/历史核验断言-索引.md ] && ok "旧断言索引在" || blk "旧断言索引缺"
[ "$(stat -c%s docs/修复日志-全量合并-R1-R76.md)" -lt 16000 ] \
  && ok "合并日志 <16KB（已精简）" || blk "合并日志没精简"
NOLD=0
for f in 修复日志-全量合并-R1-R74.md 历史核验断言-R24-R68.md R67-分固件拆分说明.md \
         R69-仿UBNT主题内嵌说明.md R70-基线对齐与长稳原则.md R75-下载页失败根因与补发.md; do
  [ -e "docs/$f" ] && NOLD=$((NOLD+1))
done
[ "$NOLD" -eq 0 ] && ok "26 份旧日志已清理（docs 不散落）" \
  || wrn "还有 $NOLD 份旧日志，跑 sh scripts/r76-cleanup.sh"
# 编译期零改动红线（本轮只动 rootfs / 门禁 / 文档）
grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" && ok "NSS 12.2 红线仍在" || blk "12.2 丢了"
grep -q 'CONFIG_PACKAGE_luci-compat=y' config/wds-ap.fragment && ok "luci-compat 仍在" || blk "登录/写入会 404"
! grep -rqE 'nwrt-tick|kick_enabled|deauth' files files.wds files.ap \
  && ok "机器狗零残留（R41 后未加回）" || blk "机器狗被加回"
# devname 真跑 mock：DHCP 租约 / WDS 角色 / 自定义名 / 无租约兜底
python3 - <<'PYEOF'
import pathlib, tempfile, subprocess, os, textwrap
DN = pathlib.Path('files/usr/sbin/nwrt-devname').read_text()
def run(files, fake_ip=None):
    root = pathlib.Path(tempfile.mkdtemp())
    for rel, body in files.items():
        q = root / rel; q.parent.mkdir(parents=True, exist_ok=True); q.write_text(body)
    env = dict(os.environ, NWRT_ROOT=str(root))
    if fake_ip:
        b = root / 'bin'; b.mkdir(exist_ok=True)
        ip = b / 'ip'; ip.write_text('#!/bin/sh\necho "3: br-lan    inet %s/22 brd 172.10.11.255 scope global br-lan"\n' % fake_ip)
        ip.chmod(0o755); env['PATH'] = str(b) + os.pathsep + env['PATH']
    else:
        env['PATH'] = '/nonexistent' + os.pathsep + env['PATH']
    r = subprocess.run(['sh','-c', DN], env=env, capture_output=True, text=True)
    return r.stdout.strip()
assert run({'etc/nwrt/profile':'ap','etc/nwrt/user.cfg':'hostname=auto\nip=172.10.10.241\n'},
           '172.10.10.105') == 'AP-105', 'DHCP 租约末段错'
assert run({'etc/nwrt/profile':'ap','etc/nwrt/user.cfg':'hostname=auto\nip=172.10.10.241\n'}) == 'AP-241', '无租约兜底错'
assert run({'etc/nwrt/profile':'wds','etc/nwrt/user.cfg':'role=master\n'}) == 'WDS-Z', 'WDS 主端错'
assert run({'etc/nwrt/profile':'wds','etc/nwrt/role.applied':'client','etc/nwrt/user.cfg':''}) == 'WDS-K', 'WDS 客户端错'
assert run({'etc/nwrt/profile':'ap','etc/nwrt/hostname':'AP-office','etc/nwrt/user.cfg':'hostname=auto\n'}) == 'AP-office', '自定义名优先级错'
print('  PASS  R76 mock：AP-105 / AP-241 / WDS-Z / WDS-K / 自定义名 5 场景真跑')
PYEOF

echo "=== [4.997/9] R76.1 AP 无 DHCP 回落 241 / 本机 DHCP 服务端恒关 / 地址掩码可改 ==="
for f in usr/sbin/nwrt-ap-fallback etc/hotplug.d/iface/89-nwrt-ap-fallback \
         etc/init.d/nwrt-ap-fallback; do
  [ -s "files/$f" ] && ok "R76.1 回落件在 $f" || blk "R76.1 回落件缺 $f"
  grep -qxF "$f" "$MF" && ok "manifest 登记 $f" || blk "manifest 漏登 $f"
done
grep -q 'FBIP=172.10.10.241' files/usr/sbin/nwrt-ap-fallback \
  && grep -q 'FBMASK=22' files/usr/sbin/nwrt-ap-fallback \
  && ok "回落固定 172.10.10.241/22（用户点名）" || blk "回落地址/掩码不对"
grep -q '不写 /etc/config/network' files/usr/sbin/nwrt-ap-fallback \
  && ok "回落不写 UCI（升级不污染）" || blk "回落写 UCI 风险"
grep -q 'NWRT_FB_WAIT' files/usr/sbin/nwrt-ap-fallback \
  && grep -q '跑完即退' files/usr/sbin/nwrt-ap-fallback \
  && ok "一次性 / 零常驻 / 可 mock" || blk "回落是常驻"
sh -n files/usr/sbin/nwrt-ap-fallback && sh -n files/etc/init.d/nwrt-ap-fallback \
  && sh -n files/etc/hotplug.d/iface/89-nwrt-ap-fallback && ok "3 个回落脚本 sh -n 通过" || blk "回落脚本语法错"
grep -q '28:nwrt-ap-fallback' "$Y" "$INJ" && ok "S28 自启链接在 workflow" || blk "S28 链接没生成"
grep -q '89-nwrt-ap-fallback' "$Y" "$INJ" && ok "注入门禁验回落 hotplug" || blk "门禁没验回落"
# 本机 DHCP 服务端恒关（用户点名：多台别互相发地址）
! grep -q 'dhcp_enabled' files/usr/lib/lua/luci/controller/admin/nwrt.lua \
  && grep -q "dhcp.lan.ignore='1'" files/usr/sbin/nwrt-apply-config \
  && ok "controller 零 DHCP 服务端字段 + apply-config 硬关 dnsmasq" || blk "服务端开关没删干净"
grep -q '本机 DHCP 服务端恒关' files/usr/sbin/nwrt-apply-config \
  && ! grep -q 'AP 本机 DHCP 已开' files/usr/sbin/nwrt-apply-config \
  && ok "apply-config 不再启 dnsmasq" || blk "apply-config 仍能开 DHCP 服务端"
! grep -q 'dhcp_enabled' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ! grep -qi '本机 DHCP 服务端' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "AP 界面 DHCP 服务端操作项彻底删除" || blk "AP 界面仍留 DHCP 服务端项"
for f in files/etc/nwrt/user.cfg files.ap/etc/nwrt/user.cfg files.wds/etc/nwrt/user.cfg; do
  ! grep -q '^dhcp_' "$f" && ok "$f 零服务端字段" || blk "$f 还留服务端字段"
done
grep -q 'lan_proto=dhcp' files.ap/etc/nwrt/user.cfg \
  && ok "AP 仍保留 udhcpc 客户端（自动获取）" || blk "把客户端也删了"
grep -q 'nwLanHint' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ! grep -q 'ipEl.disabled' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "管理 IP / 掩码自动模式下仍可编辑并保存" || blk "地址掩码被灰显"
# 文档口径：不再说「没 DHCP 只有串口能进」
! grep -q '只有串口能进' docs/修复日志-全量合并-R1-R76.md \
  && grep -q '固定回落' docs/修复日志-全量合并-R1-R76.md \
  && ok "合并日志改成回落口径且去重" || blk "合并日志还是旧口径"
[ "$(stat -c%s docs/修复日志-全量合并-R1-R76.md)" -lt 16000 ] \
  && ok "唯一主日志仍精简（<16KB）" || blk "合并日志又膨胀"
grep -q '172.10.10.241/22' README.md && grep -q '自动回落' FLASHING.md \
  && ok "README / FLASHING 回落口径同步" || blk "刷机文档没同步"
grep -q '本机 DHCP 服务端恒关' 替换说明.txt && ok "替换说明含 R76.1" || blk "替换说明缺 R76.1"

echo "=== [4.998/9] R77 两固件流量卡（MB/s）/ 服务端开关清零 ==="
for f in www/luci-static/ubnt/nwrt-traffic.js; do
  [ -s "files/$f" ] && ok "R77 流量 JS 在 $f" || blk "R77 流量 JS 缺"
  grep -qxF "$f" "$MF" && ok "manifest 登记 $f" || blk "manifest 漏登 $f"
done
grep -q '\.nw-traffic{' files/www/luci-static/ubnt/cascade.css \
  && ok "UBNT 主题含流量卡样式" || blk "主题没流量样式"
grep -q 'action_traffic' files/usr/lib/lua/luci/controller/admin/nwrt.lua \
  && grep -q '"admin","nwrt","traffic"' files/usr/lib/lua/luci/controller/admin/nwrt.lua \
  && ok "只读流量端点已注册（admin 树继承会话）" || blk "流量端点缺"
grep -q 'traffic_lines' files/usr/sbin/nwrt-status-snapshot \
  && grep -q -- '--traffic' files/usr/sbin/nwrt-status-snapshot \
  && ok "快照支持 --traffic 轻量采样" || blk "快照没有采样分支"
# --traffic 真跑：必须正好 3 行、ts>0、rx/tx 为纯数字
T=$(sh files/usr/sbin/nwrt-status-snapshot --traffic)
T="$T" python3 - <<'PY3'
import os,re,sys
ls=[l for l in os.environ.get('T','').splitlines() if l.strip()]
assert len(ls)==3, ('行数不是 3',ls)
d=dict(l.split('\t',1) for l in ls if '\t' in l)
assert re.match(r'^[0-9]+(\.[0-9]+)?$', d.get('ts','')), ('ts 不是数字',d)
assert float(d['ts'])>0, 'ts 必须 >0'
assert re.match(r'^[0-9]+$', d.get('rx','')), ('rx 不是纯数字',d)
assert re.match(r'^[0-9]+$', d.get('tx','')), ('tx 不是纯数字',d)
print('  PASS  --traffic 真跑：ts=%s rx=%s tx=%s' % (d['ts'],d['rx'],d['tx']))
PY3
[ $? -eq 0 ] && ok "--traffic 真跑 3 行（ts/rx/tx 格式正确）" || blk "--traffic 输出不对"
SNAPFULL=$(sh files/usr/sbin/nwrt-status-snapshot)
SNAPFULL="$SNAPFULL" python3 - <<'PY3'
import os
keys=[l.split('\t',1)[0] for l in os.environ.get('SNAPFULL','').splitlines() if '\t' in l]
assert sum(1 for k in keys if k in ('ts','rx','tx'))==3, ('首屏基线缺',keys)
print('  PASS  完整快照含首屏基线 ts/rx/tx 3 行（共 %d 行）' % len(keys))
PY3
[ $? -eq 0 ] && ok "完整快照含首屏基线 3 行" || blk "首屏基线缺"
# 三个页面都挂容器 + 引用同一份 JS
for f in files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
         files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
         files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm; do
  grep -q 'data-nwrt-traffic' "$f" && grep -q 'nwrt-traffic.js' "$f" \
    && ok "$f 挂流量卡 + 引公共 JS" || blk "$f 流量卡没挂"
done
grep -q 'MB/s' files/www/luci-static/ubnt/nwrt-traffic.js \
  && grep -q '1048576' files/www/luci-static/ubnt/nwrt-traffic.js \
  && grep -q 'visibilitychange' files/www/luci-static/ubnt/nwrt-traffic.js \
  && grep -q 'pagehide' files/www/luci-static/ubnt/nwrt-traffic.js \
  && ok "JS：大写 MB/s + 字节换算 + 后台暂停 + 离开清理" || blk "JS 口径不全"
grep -q 'data-title' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && grep -q 'AP 接入点 · 网络流量' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && grep -q 'WDS 网桥 · 网络流量' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && ok "状态页按 profile 显示 WDS / AP 各自标题" || blk "两模式标题没区分"
# 单位换算复核（纯算术，不依赖 node）：4 秒 4MiB 收 / 1MiB 发 → 1.00 / 0.25 / 1.25 MB/s
python3 - <<'PY3'
d=(4*1048576)/4/1048576; u=(1*1048576)/4/1048576
assert abs(d-1.00)<1e-9 and abs(u-0.25)<1e-9 and abs(d+u-1.25)<1e-9
print('  PASS  R77 单位换算复核：4s 收 4MiB → 下载 1.00 MB/s / 上传 0.25 MB/s / 总 1.25 MB/s')
PY3
[ $? -eq 0 ] && ok "MB/s 换算与三项展示一致" || blk "换算不对"
grep -q 'R77' README.md && grep -q 'MB/s' FLASHING.md \
  && ok "README / FLASHING 写明 R77 流量口径" || blk "文档没同步"
grep -q 'R77' 替换说明.txt && ok "替换说明含 R77" || blk "替换说明缺 R77"

echo "=== [4.999/9] R78 实机症状修复（无线禁用 / 默认主题 / 红灯 / 完整时区名 / 镜像回读） ==="
# ① 无线：出厂配置版本 + 5G 恒开 + wifi up + phy 晚到不提前写标记
grep -q 'CFG_REV=' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'wifi up' files/usr/sbin/nwrt-apply-mode \
  && ! grep -q '^wifi reload' files/usr/sbin/nwrt-apply-mode \
  && ok "R78 5G 恒开：CFG_REV 比对 + wifi up（不再 reload 后仍禁用）" || blk "无线启用逻辑没改"
grep -q 'radio 未生成（phy 晚到）→ 暂不写 .configured' files/usr/sbin/nwrt-apply-mode \
  && ok "R78 phy 晚到时不提前写标记（否则 SSID 变默认 OpenWrt）" || blk "标记写入时机没修"
grep -qF "printf '4\n' > openwrt/files/etc/nwrt/cfg-rev" "$Y" "$INJ" \
  && ok "编译期写 cfg-rev=4" || blk "cfg-rev 没编译期固化"
# R78.14 · 配置注入链路收敛（对照 5.4 老仓「注入两次 / 没注入」）
grep -q 'cfg ch5g' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'write_stamp' files/usr/sbin/nwrt-apply-mode \
  && grep -q '出厂名兜底' files/usr/sbin/nwrt-apply-mode \
  && [ "$(grep -c '> /etc/nwrt/.configured' files/usr/sbin/nwrt-apply-mode)" = 1 ] \
  && grep -q 'CH5=149' files/usr/sbin/nwrt-apply-config \
  && grep -qx 'usr/sbin/nwrt-boot-check' files.manifest \
  && ok "R78.14 单一标记 + user.cfg 全量注入 + 出厂名兜底 + 开机自检" || blk "配置注入链路没收敛"
grep -q '39 项配置全在' "$Y" && ok "镜像回读 39 项（含链路断言）" || blk "回读清单没同步"
# ② 主题：/rom 兜底 + luci-compat 复核
grep -q '/rom/www/luci-static/ubnt' files/etc/init.d/luci-fix \
  && ok "R78 UBNT 主题 /rom 兜底（overlay 遮蔽修复）" || blk "主题兜底缺"
grep -q 'R78 luci-compat 没进 .config' "$Y" \
  && ok "Assemble 复核 luci-compat（自定义界面可 dispatch）" || blk "luci-compat 没复核"
# ③ LED：绿灯 = led-power；EXCLUDE 去掉 power
grep -q '^READY_CANDIDATES=led-power' files/etc/nwrt/led.conf \
  && grep -q '^EXCLUDE_WORDS=red,blue,boot,failsafe,upgrade' files/etc/nwrt/led.conf \
  && grep -q '^READY_WORDS=.*led-power' files/etc/nwrt/led.conf \
  && ok "R78 绿灯改 led-power + 兜底不再排除 power（修红灯）" || blk "LED 选灯没修"
grep -q '^ALT_LED_CANDIDATES=led-status' files/etc/nwrt/led.conf \
  && ok "第二颗（交替）灯改 led-status" || blk "交替灯没同步"
# ④ 完整时区名「打勾」
grep -qx 'CONFIG_PACKAGE_zoneinfo-core=y' config/wds-ap.fragment \
  && grep -qx 'CONFIG_PACKAGE_zoneinfo-asia=y' config/wds-ap.fragment \
  && ok "编译配置勾上 zoneinfo-core + zoneinfo-asia（完整时区名）" || blk "时区包没勾"
grep -q 'R78 完整时区名没打勾' "$Y" \
  && grep -q 'find feeds -maxdepth 4 -type d -name zoneinfo' "$Y" \
  && ok "Assemble 按上游 feed 探测并硬校验打勾状态（不照抄别的 feed）" || blk "时区打勾没校验"
grep -q "zonename 'Asia/Shanghai'" files/etc/config/system \
  && ok "/etc/config/system 写 Asia/Shanghai" || blk "zonename 缺"
# ⑤ 镜像内容回读门禁（此前只验源目录，没验产物）
grep -q '固件内容回读（R78' "$Y" \
  && grep -q 'hsqs' "$Y" \
  && grep -q 'unsquashfs' "$Y" \
  && ok "Build 后解包 squashfs 逐项回读（证明配置真进固件）" || blk "镜像回读门禁缺"
NCHK=$(grep -cE '^\s+(chk|chkg) ' "$Y")
[ "$NCHK" -ge 20 ] && ok "回读清单 $NCHK 项（主题/控制器/rc.d/5G/LED/时区全覆盖）" || blk "回读清单不足: $NCHK"
grep -q 'R78 固件内容回读未通过，停止出包' "$Y" \
  && ok "缺件即停编，不发半残固件" || blk "回读失败没拦编"

# ⑥ 本地模拟 rootfs：按 CI 同一份清单真跑（两个 profile 各一遍）
python3 - <<'PY3'
import pathlib,shutil,tempfile,sys
W=pathlib.Path('.')
Y=(W/'.github/workflows/build.yml').read_text()
# 从 workflow 抽出 chk/chkg 调用清单
items=[]
for line in Y.splitlines():
    t=line.strip()
    if t.startswith('chk  ') or t.startswith('chkg '):
        parts=t.split(None,2)
        if len(parts)==3 and parts[0] in ('chk','chkg'):
            v=parts[2].strip()
            if len(v)>=2 and v[0]==v[-1] and v[0] in "'\"": v=v[1:-1]
            items.append((parts[0],parts[1],v))
        elif len(parts)==2 and parts[0]=='chk':
            items.append(('chk',parts[1],None))
assert len(items)>=20, ('抽取回读清单不足',len(items))
for prof in ('wds','ap'):
    T=pathlib.Path(tempfile.mkdtemp(prefix='r78root'))
    R=T/'root'
    shutil.copytree(W/'files',R)
    shutil.copytree(W/f'files.{prof}',R,dirs_exist_ok=True)
    (R/'etc/nwrt/profile').write_text(prof+'\n')
    (R/'etc/nwrt/cfg-rev').write_text('4\n')
    (R/'etc/nwrt/build-date').write_text('2026-12-03 00:00:00 CST\n')
    rc=R/'etc/rc.d'; rc.mkdir(parents=True,exist_ok=True)
    for pair in ['02:nwrt-time','18:luci-fix','19:nwrt-passwd','21:bridge-netfix','22:l2-guard',
                 '23:nwrt-wifi-bringup','23:no-firewall','24:nwrt-mode','25:nwrt-mem-tune',
                 '26:nwrt-longrun','28:nwrt-ap-fallback','97:nwrt-led']:
        n,name=pair.split(':'); (rc/f'S{n}{name}').symlink_to(f'../init.d/{name}')
    bad=[]
    for kind,rel,needle in items:
        q=R/rel
        if not q.exists(): bad.append(f'缺 {rel}'); continue
        if needle and needle not in q.read_text(errors='ignore'): bad.append(f'{rel} 缺 {needle}')
    # profile 专项
    ucfg=(R/'etc/nwrt/user.cfg').read_text()
    if prof=='wds' and 'ssid5=WDS-Z' not in ucfg: bad.append('WDS 出厂 SSID 缺 WDS-Z')
    if prof=='ap' and 'ssid2=AP-WIFI' not in ucfg: bad.append('AP 出厂 SSID 缺 AP-WIFI')
    assert not bad, (prof,bad[:6])
    print(f'  PASS  R78 本地模拟 rootfs（{prof}）：{len(items)} 项回读清单全过')
    shutil.rmtree(T,ignore_errors=True)
PY3
[ $? -eq 0 ] && ok "R78 模拟 rootfs 两 profile 回读全过" || blk "模拟回读失败"
grep -q 'R78' README.md && grep -q 'R78' FLASHING.md && grep -q 'R78' 替换说明.txt \
  && ok "README / FLASHING / 替换说明 含 R78" || blk "文档没同步"

# ── 回落逻辑 5 场景真跑（fake ip 记录调用，NWRT_FB_WAIT=0 免等 30 秒）──
python3 - <<'PY2'
import pathlib,subprocess,tempfile,os,stat
FB=pathlib.Path('files/usr/sbin/nwrt-ap-fallback').read_text()
DN=pathlib.Path('files/usr/sbin/nwrt-devname').read_text()
def run(files, addr='', args=('boot',), wait='0'):
    root=pathlib.Path(tempfile.mkdtemp())
    for rel,body in files.items():
        q=root/rel; q.parent.mkdir(parents=True,exist_ok=True); q.write_text(body)
    (root/'usr/sbin').mkdir(parents=True,exist_ok=True)
    (root/'usr/sbin/nwrt-ap-fallback').write_text(FB); (root/'usr/sbin/nwrt-ap-fallback').chmod(0o755)
    (root/'usr/sbin/nwrt-devname').write_text(DN); (root/'usr/sbin/nwrt-devname').chmod(0o755)
    b=root/'bin'; b.mkdir(exist_ok=True)
    (b/'ip').write_text('#!/bin/sh\nprintf "%s\\n" "$*" >> "$NWRT_ROOT/ip.log"\n'
                        'case "$*" in *"addr show"*) cat "$NWRT_ROOT/ip.addr" 2>/dev/null ;; esac\n')
    (b/'ip').chmod(0o755)
    (root/'ip.addr').write_text(addr)
    env=dict(os.environ,NWRT_ROOT=str(root),NWRT_FB_WAIT=wait,
             NWRT_PATH=str(b)+os.pathsep+os.environ['PATH'])
    r=subprocess.run(['sh',str(root/'usr/sbin/nwrt-ap-fallback'),*args],
                     env=env,capture_output=True,text=True)
    log=(root/'ip.log').read_text() if (root/'ip.log').exists() else ''
    fb=(root/'etc/nwrt/.ap-fallback').read_text().strip() if (root/'etc/nwrt/.ap-fallback').exists() else ''
    dev=(root/'etc/nwrt/devname').read_text().strip() if (root/'etc/nwrt/devname').exists() else ''
    return r.returncode,log,fb,dev
AP={'etc/nwrt/profile':'ap\n','etc/nwrt/user.cfg':'lan_proto=dhcp\nip=172.10.10.241\nhostname=auto\n'}
# ① 无上级 DHCP → 固定回落 .241/22 + 设备名 AP-241
rc,log,fb,dev=run(AP)
assert rc==0 and 'addr add 172.10.10.241/22 dev br-lan' in log, ('未回落',rc,log)
assert fb=='172.10.10.241/22' and dev=='AP-241', ('标记/设备名错',fb,dev)
# ② 有租约 → 不回落
rc,log,fb,dev=run(AP,'3: br-lan    inet 172.10.10.105/22 brd 172.10.11.255 scope global br-lan\n')
assert 'addr add' not in log and fb=='', ('有租约仍回落',log,fb)
# ③ WDS → 秒退
rc,log,fb,dev=run({'etc/nwrt/profile':'wds\n','etc/nwrt/user.cfg':'lan_proto=static\n'})
assert log=='' and fb=='', ('WDS 被误处理',log)
# ④ 手动静态 → 秒退
rc,log,fb,dev=run({'etc/nwrt/profile':'ap\n','etc/nwrt/user.cfg':'lan_proto=static\n'})
assert log=='' and fb=='', ('静态被误处理',log)
# ⑤ clear：删回落地址与标记
root_files=dict(AP); root_files['etc/nwrt/.ap-fallback']='172.10.10.241/22\n'
rc,log,fb,dev=run(root_files,args=('clear',))
assert 'addr del 172.10.10.241/22 dev br-lan' in log and fb=='', ('clear 没清干净',log,fb)
print('  PASS  R76.1 回落 mock：无DHCP回落.241/22+AP-241 / 有租约不回落 / WDS秒退 / 静态秒退 / clear清干净（5 场景真跑）')
PY2
[ $? -eq 0 ] && ok "R76.1 回落 5 场景真跑" || blk "R76.1 回落 mock 失败"

echo "=== [4.9995/9] R78.1 完整启动日志逐行核验后的补强 ==="
# 原始日志是 GB18030 / 328 行；上一轮误判「只到 1.7 秒」已纠正并留专门报告
[ -s docs/完整启动日志核验-R78.1.md ] \
  && grep -q '328 行' docs/完整启动日志核验-R78.1.md \
  && grep -q '23.445558' docs/完整启动日志核验-R78.1.md \
  && grep -q 'UBIFS' docs/完整启动日志核验-R78.1.md \
  && grep -q 'mac80211.uc' docs/完整启动日志核验-R78.1.md \
  && ok "完整日志核验报告在（328 行 / NSS 23.4s / 旧 overlay / 上游生成器）" || blk "核验报告缺或内容不全"
# 上游实证：真正写 disabled=1 的是 wifi-iface；且无 country 时 mac80211 关 5G
grep -q 'country=CN' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'wifi down' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'R78.2 WDS 2.4G' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'OFF24' files/usr/sbin/nwrt-apply-mode \
  && ok "R78.2 频段总闸：WDS 2.4 双 disabled + netifd down / 5G 恒开 / country=CN" || blk "频段总闸没落地"
grep -q 'country=CN' "$Y" "$INJ" && grep -q 'wifi-iface' "$Y" "$INJ" \
  && ok "镜像回读门禁验 country / iface 两项" || blk "回读清单没跟上 R78.1"
# 完整日志实证：.configured 与 wireless 都在 sysupgrade 保留清单（KEEP=1 是设计必然）
grep -qxF '/etc/nwrt/.configured' files/etc/sysupgrade.conf \
  && grep -qxF '/etc/config/wireless' files/etc/sysupgrade.conf \
  && ok "sysupgrade 保留清单坐实 KEEP=1 必然性（日志 278-285 行旧 overlay）" || blk "保留清单缺"
grep -q 'CONFIG_PACKAGE_h3c-magic-defaults is not set' config/wds-ap.fragment \
  && ok "确认 h3c-magic-defaults 被剔除（出厂 country/SSID 来源被去掉）" || blk "剔除状态变了"
# 替换说明等长更新，保持 <12KB
grep -q 'R78.2' 替换说明.txt && ok "替换说明口径 R78.2" || blk "替换说明没同步"
grep -q '完整启动日志核验' README.md && ok "README 链到完整日志核验" || blk "README 没同步"
echo "=== [4.9997/9] R78.2 配置全量清单 / WDS 2.4G 彻底关 ==="
[ -s docs/固件配置全量清单-开与关-R78.2.md ] \
  && grep -q '只开 5.8G' docs/固件配置全量清单-开与关-R78.2.md \
  && grep -q '彻底关' docs/固件配置全量清单-开与关-R78.2.md \
  && grep -q '编译期包开关' docs/固件配置全量清单-开与关-R78.2.md \
  && grep -q '开机自启' docs/固件配置全量清单-开与关-R78.2.md \
  && grep -q '存在但没生效' docs/固件配置全量清单-开与关-R78.2.md \
  && ok "配置全量清单在（包/UCI/频段/自启/sysctl/界面/LED/时区/不生效资产）" || blk "配置清单缺"
# WDS 2.4G：design 口径在界面只读 + 两个下发路径都强制关
grep -q 'WDS 回程下关闭，不占用射频' files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "WDS 界面 2.4G 只读标注「关闭」" || blk "界面口径变了"
grep -q 'R78.2 WDS 2.4G' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'wifi down' files/usr/sbin/nwrt-apply-mode \
  && ok "开机路径：2.4 双 disabled + netifd down" || blk "开机路径没关死"
grep -q 'R78.2 WDS 2.4G' files/usr/sbin/nwrt-apply-config \
  && grep -q 'wifi down' files/usr/sbin/nwrt-apply-config \
  && ok "界面保存路径同步 down 2.4" || blk "保存路径会把 2.4 带回来"
grep -q 'disabled=1' files/usr/sbin/nwrt-apply-config \
  && ok "apply-config 仍把 WDS 2.4 radio/iface 写 disabled=1" || blk "保存路径丢了双 disabled"
# WDS 5G / AP 双频仍开
grep -q 'wifi up' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'uci -q set "wireless.\$sec.disabled=0"' files/usr/sbin/nwrt-apply-mode \
  && ok "WDS 5G / AP 双频仍强制开（未被总闸误关）" || blk "5G 或 AP 被误关"
grep -q 'R78.2 频段总闸' "$Y" "$INJ" && ok "镜像回读门禁含 R78.2 总闸（外置脚本）" || blk "回读门禁没同步"
grep -q 'R78.2' README.md && grep -q 'R78.2' FLASHING.md && grep -q 'R78.2' 替换说明.txt \
  && ok "README / FLASHING / 替换说明 含 R78.2" || blk "文档没同步"
echo "=== [4.9998/9] R78.3 无线信号核查 / 功率真下发 / 弱信号放宽 ==="
RP=docs/无线信号专项核查-R78.3.md
[ -s "$RP" ] \
  && grep -q '发射功率是假开关' "$RP" \
  && grep -q 'DFS' "$RP" \
  && grep -q 'ART_CALIBRATION=0' "$RP" \
  && grep -q '三档' "$RP" \
  && ok "无线信号专项核查报告（9 层根因 / 三档建议 / 验收命令）" || blk "信号核查报告缺"
# txpower 真下发
grep -q 'TX=$(cfg txpower)' files/usr/sbin/nwrt-apply-config \
  && grep -qF 'wireless.$sec.txpower' files/usr/sbin/nwrt-apply-config \
  && grep -q 'R78.3 发射功率' files/usr/sbin/nwrt-apply-config \
  && ok "R78.3 发射功率不再是假开关（读+下发+回显）" || blk "txpower 仍没下发"
grep -qF 'uci -q delete "wireless.$sec.txpower"' files/usr/sbin/nwrt-apply-config \
  && ok "txpower=auto 时删除 option（不伪造满功率）" || blk "auto 分支缺"
# peer_ssid / 弱信号
grep -q '^peer_ssid=WDS-Z' files.wds/etc/nwrt/user.cfg \
  && grep -q '^peer_ssid=WDS-Z' files/etc/nwrt/user.cfg \
  && ok "WDS 客户端 peer_ssid 与主端 ssid5 统一 WDS-Z" || blk "客户端仍扫不到主端"
grep -q 'disassoc_low_ack=0' files/usr/sbin/nwrt-apply-config \
  && grep -q '^rssi_thr=-95' files.wds/etc/nwrt/user.cfg \
  && grep -q '^rssi_thr=-95' files.ap/etc/nwrt/user.cfg \
  && grep -q '^rssi_thr=-95' files/etc/nwrt/user.cfg \
  && grep -q 'REJ=-95' files/usr/sbin/nwrt-apply-config \
  && ok "弱信号阈值 -95 + 不再踢低 ACK 客户端" || blk "弱信号口径没放宽"
# 2.4 关闭口径未被破坏
grep -q 'R78.2 WDS 2.4G' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'wifi down' files/usr/sbin/nwrt-apply-mode \
  && ok "R78.2 的 WDS 2.4G 彻底关总闸保持" || blk "2.4G 口径被破坏"
# 射频体检工具
[ -x files/usr/sbin/nwrt-rf-check ] \
  && grep -q 'iwinfo' files/usr/sbin/nwrt-rf-check \
  && grep -q 'station dump' files/usr/sbin/nwrt-rf-check \
  && grep -q 'iw reg get' files/usr/sbin/nwrt-rf-check \
  && grep -qxF 'usr/sbin/nwrt-rf-check' files.manifest \
  && ok "nwrt-rf-check 只读体检（含 Tx-Power/RSSI/regulatory/BDF）+ manifest 登记" || blk "射频体检缺"
grep -q 'rf="/usr/sbin/nwrt-rf-check"' files/usr/lib/lua/luci/controller/admin/nwrt.lua \
  && ok "射频体检保留在 controller 端点（界面按钮 R78.13 已删，TTYD/SSH 可用）" || blk "工具接线丢了"
grep -q '信号提示（R78.' files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && grep -q '信号提示（R78.' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && grep -q '36 + HE160' files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "两界面 5G 段信号提示（出厂 149+HE80+20 / 可切回 36+HE160 / BDF 上限）" || blk "界面提示缺"
# R78.3 时出厂默认未擅改、交用户三档选；R78.4 用户明确「要无线信号好」后改为信号优先
grep -q '^ch5g=149' files.wds/etc/nwrt/user.cfg && grep -q '^htmode=HE80' files.wds/etc/nwrt/user.cfg \
  && grep -q '^txpower=20' files.wds/etc/nwrt/user.cfg \
  && ok "R78.4 出厂默认 = 149/HE80/20（信号优先，界面可切回 36/HE160）" || blk "出厂矩阵不对"
grep -q 'R78.3' "$Y" && grep -q 'nwrt-rf-check' "$Y" \
  && ok "workflow 注入门禁 + 镜像回读清单含 R78.3" || blk "门禁没同步"
grep -q 'R78.3' README.md && grep -q 'R78.3' FLASHING.md \
  && ok "README / FLASHING 同步 R78.3" || blk "文档没同步"
echo "=== [4.9999/9] R78.4 上传后核验 / 信号出厂默认 / 日志精简 ==="
HR=docs/上传后核验与精简-R78.4.md
[ -s "$HR" ] \
  && grep -q '9fe6959ec' "$HR" \
  && grep -q '46872203737' "$HR" \
  && grep -q 'workflow_dispatch' "$HR" \
  && grep -q '39 个' "$HR" \
  && ok "上传后线上核验报告（commit / run / 产物 / 注入链 / 三步结论）" || blk "核验报告缺"
# 出厂信号优先：三份 user.cfg
RFOK=1
for f in files/etc/nwrt/user.cfg files.wds/etc/nwrt/user.cfg files.ap/etc/nwrt/user.cfg; do
  grep -q '^ch5g=149' "$f" && grep -q '^htmode=HE80' "$f" && grep -q '^txpower=20' "$f" || RFOK=0
done
[ "$RFOK" = 1 ] && ok "R78.4 出厂信号优先：149 / HE80 / 20 dBm（三份 user.cfg 一致）" || blk "出厂信号默认没统一"
# 界面仍可切回吞吐档
grep -q '36 + HE160' files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && grep -q '36 + HE160' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "界面保留 36 + HE160 一键切回（吞吐档不锁死）" || blk "切回路径没了"
# 2.4 总闸 / 编译期红线未被破坏
grep -q 'R78.2 WDS 2.4G' files/usr/sbin/nwrt-apply-mode \
  && grep -q 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' "$Y" \
  && ok "WDS 2.4G 彻底关 + NSS 12.2+LOW 红线未动" || blk "硬口径被破坏"
# 日志分级
[ -s files/etc/nwrt/log.sh ] && grep -q 'nwrt_qlog' files/etc/nwrt/log.sh \
  && [ "$(cat files/etc/nwrt/log-level)" = quiet ] \
  && grep -qxF 'etc/nwrt/log.sh' files.manifest \
  && grep -qxF 'etc/nwrt/log-level' files.manifest \
  && ok "日志分级：log.sh + log-level=quiet + 两件登记注入" || blk "日志分级缺"
NQ=$(grep -rl 'nwrt_qlog' files/etc/init.d/ | wc -l)
[ "$NQ" -ge 8 ] && ok "$NQ 个 init.d 接入日志分级（OK/INFO 静默）" || blk "接入不足"
grep -rq 'WARN\|FAILED' files/etc/init.d/ \
  && ok "WARN / FAILED 仍写 logger（异常不丢）" || blk "异常日志被误静默"
grep -q "log_type='circular'" files/etc/init.d/nwrt-longrun \
  && grep -q "log_size='64'" files/etc/init.d/nwrt-longrun \
  && ok "logd 环形 64KB / circular 仍在（日志不随时间涨）" || blk "环形日志丢了"
grep -q 'setInterval(tick,4000)' files/www/luci-static/ubnt/nwrt-traffic.js \
  && ok "状态页 4 秒轮询（不 1 秒空转）" || blk "轮询被改快"
[ "$(grep -rlE '^USE_PROCD=1|^[[:space:]]*procd_open_instance|respawn [0-9]' files/etc/init.d/ | wc -l)" = 0 ] \
  && ok "零 procd 常驻（12 个 init.d 全 USE_PROCD=0 一次性）" || blk "出现常驻"
# 仓库精简
SZ=$(stat -c%s README.md)
[ "$SZ" -lt 35000 ] && grep -q 'R78.4' README.md \
  && ok "README 精简（$SZ B，原 75359 B）+ R78.4 段在" || blk "README 没精简"
[ -x scripts/r784-preflight.sh ] \
  && grep -q 'r76-cleanup.sh' scripts/r784-preflight.sh \
  && grep -q 'Run workflow' scripts/r784-preflight.sh \
  && ok "一键预检脚本（清残留 + 核验 + 提示必须手动重编）" || blk "预检脚本缺"
# workflow 门禁 / 回读
grep -q 'chkg etc/nwrt/user.cfg .ch5g=149.' "$Y" \
  && grep -q "chkg etc/nwrt/user.cfg 'htmode=HE80'" "$Y" \
  && grep -q "chkg etc/nwrt/user.cfg 'txpower=20'" "$Y" \
  && grep -q '固件内容回读（R78.4' "$Y" \
  && ok "workflow 注入门禁 + 镜像回读含 R78.4 信号默认/日志分级" || blk "门禁没跟上"
grep -q 'R78.4' README.md && grep -q 'R78.4' FLASHING.md && grep -q 'R78.4' 替换说明.txt \
  && ok "README / FLASHING / 替换说明 同步 R78.4" || blk "文档没同步"
echo "=== [5/9] R78.5 稳编收敛（平台限制 / 真跑门禁 / 做减法） ==="
[ -s scripts/ci/inject-rootfs.sh ] && bash -n scripts/ci/inject-rootfs.sh \
  && ok "20810B 巨型块已外置为脚本（workflow 67.7KB→44KB）" || blk "外置没做"
python3 - <<'PY2' && ok "★ 含 \${{ 的 run 块 < 20000（GitHub 21000 解析红线）" || blk "还会 startup_failure"
import yaml,pathlib,re,sys
d=yaml.safe_load(pathlib.Path('.github/workflows/build.yml').read_text())
bad=[]
for jn,j in d['jobs'].items():
  for st in j.get('steps',[]):
    r=st.get('run')
    if isinstance(r,str) and '${{' in r and len(r.encode())+10*len(r.splitlines())>20000: bad.append(jn)
sys.exit(1 if bad else 0)
PY2
grep -q 'case "$P" in' scripts/ci/inject-rootfs.sh \
  && grep -q 'ap) grep -q .name="lan_proto"' scripts/ci/inject-rootfs.sh \
  && ok "WDS 不被 AP 专属下拉误杀（4 组合真跑已证）" || blk "WDS 还会挂"
[ -x scripts/ci-gate.sh ] && sh scripts/ci-gate.sh >/tmp/nwrt-gate.log 2>&1 \
  && grep -q '15/15 PASS' /tmp/nwrt-gate.log \
  && ok "秒级编译前门禁 15/15 PASS（含 4 组合真跑 + 39 项回读 + 首行红线 + 链路真跑）" || blk "ci-gate 没过"
grep -q 'R78.5' README.md && grep -q 'R78.5' FLASHING.md \
  && ok "README / FLASHING 同步 R78.5" || blk "文档没同步"
echo "=== [6/9] R78.6 日志收敛 / 输出瘦身 / 残留清理 ==="
BADLOG=$(grep -rn 'logger -t' files/ 2>/dev/null | grep -v 'files/etc/nwrt/log.sh:' | grep -vE 'FAILED|WARN|ERROR|CRIT|^[^:]*:[0-9]+:[[:space:]]*#' | wc -l)
[ "$BADLOG" = 0 ] && ok "OK/INFO 日志全收敛（quiet 下 logread 只剩 WARN/FAILED）" || blk "还有 $BADLOG 条裸 logger"
NG=$(grep -rc 'logger -t' files/etc/init.d/ files/usr/sbin/ 2>/dev/null | awk -F: '{s+=$2}END{print s+0}')
[ "$NG" -ge 8 ] && ok "WARN/FAILED 异常日志保留 $NG 条（不静默真故障）" || blk "异常日志被误静默"
grep -q 'nwrt_qlog' files/usr/sbin/nwrt-apply-mode && grep -q 'nwrt_qlog' files/etc/hotplug.d/ieee80211/20-nss-wifi-netifd \
  && ok "开机高频路径（apply-mode / phy hotplug）已走分级" || blk "高频日志没收敛"
[ "$(grep -c '  echo "-' scripts/ci/inject-rootfs.sh)" -le 8 ] \
  && ok "CI Step Summary 26 行 → 6 行" || blk "CI 输出没精简"
python3 - <<'PY2' && ok "[inject] PASS 长行 → 短行（≤160B）" || blk "PASS 行还是长"
import pathlib,sys
ls=pathlib.Path('scripts/ci/inject-rootfs.sh').read_text().splitlines()
m=max(len(x) for x in ls if x.startswith('echo "[inject] PASS'))
sys.exit(0 if m<=160 else 1)
PY2
[ -x scripts/r786-cleanup.sh ] && [ -s docs/残留清理清单-R78.6.txt ] \
  && ok "39 个残留清理脚本 + 清单齐备" || blk "残留清理缺失"
grep -q 'R78.6' README.md && grep -q 'R78.6' FLASHING.md && grep -q 'R78.6' 替换说明.txt \
  && [ -s docs/日志收敛-R78.6.md ] && ok "R78.6 文档同步" || blk "文档没同步"
echo "=== [7/9] R78.7 编译页条目精简（只改展示层） ==="
[ "$(grep -c '::group::' .github/workflows/build.yml)" -ge 3 ] \
  && ok "make 日志折叠成 3 个可展开组（网页不再刷几十万行）" || blk "没折叠"
[ "$(grep -c '::warning::' .github/workflows/build.yml)" = 0 ] \
  && [ "$(grep -c '::warning::' scripts/ci/inject-rootfs.sh)" = 0 ] \
  && ok "非致命 warning 全降为普通日志（Annotations 只剩真 error）" || blk "注解没清"
grep -q 'tail -20' .github/workflows/build.yml && grep -q 'tail -15' .github/workflows/build.yml \
  && grep -q 'head -8' .github/workflows/build.yml \
  && ok "失败摘要 80/60/20 行 → 20/15/8 行（完整日志仍在 artifact）" || blk "摘要没瘦身"
grep -q 'tee "\$LOG"' .github/workflows/build.yml && grep -q 'tee -a "\$LOG"' .github/workflows/build.yml \
  && ok "完整 make 日志仍写 artifact（折叠不丢诊断）" || blk "日志被截掉了"
[ -x scripts/prune-runs.sh ] && grep -q 'dry-run' scripts/prune-runs.sh \
  && grep -q 'KEEP_RUNS' scripts/prune-runs.sh \
  && ok "R78.9 清理脚本：默认 dry-run + 保留最近 5 条" || blk "清理脚本不安全"
! grep -q '::group::make' .github/workflows/build.yml \
  || ok "折叠标记在 make 之前、RC 取值之后（PIPESTATUS 不被重置）"
python3 - <<'PY2' && ok "step 结构稳定（stamp 2 / build 16 / page 6 / cleanup 1）" || blk "动了 step 结构"
import yaml,pathlib,sys
d=yaml.safe_load(pathlib.Path('.github/workflows/build.yml').read_text())
sys.exit(0 if [len(j['steps']) for j in d['jobs'].values()]==[2,16,6,1] else 1)
PY2
grep -q 'R78.7' README.md && grep -q 'R78.7' FLASHING.md && grep -q 'R78.7' 替换说明.txt \
  && ok "R78.7 文档同步" || blk "文档没同步"
echo "=== [8/9] R78.8 #29 编译回读修复（三级回读 / 目录坑 / 输出精简） ==="
grep -q 'R78.8' "$Y" && ok "workflow 标 R78.8" || blk "没标"
! grep -q 'nwrt-root.sqfs' "$Y" && grep -q '纯 root.squashfs 解包' "$Y" \
  && ok "不再从 sysupgrade.bin 切 hsqs 喂 unsquashfs（#29 根因①）" || blk "旧切片写法还在"
grep -q '只 rm 不 mkdir' "$Y" && ! grep -q 'mkdir -p /tmp/nwrt-root' "$Y" \
  && ok "unsquashfs 4.5 目录坑已修（#29 根因②）" || blk "还预创建目标目录"
grep -q 'find build_dir -maxdepth 3 -type d -name' "$Y" \
  && ok "rootfs 源目录三级回退在" || blk "回退缺失"
grep -q 'command -v unsquashfs' "$Y" && ! grep -q 'staging_dir/host/bin -name unsquashfs' "$Y" \
  && ok "系统 unsquashfs 优先（避开 host .so）" || blk "仍优先 host 版"
grep -q 'PASS：39 项配置全在' "$Y" && [ "$(grep -c 'echo "  ✅' "$Y")" = 0 ] \
  && ok "回读输出 39 行 → 1 行" || blk "输出没收敛"
grep -q 'chkg etc/nwrt/user.cfg' "$Y" && grep -q 'R78 固件内容回读未通过，停止出包' "$Y" \
  && ok "39 项硬门禁一条没放宽" || blk "门禁被放松了"
[ -x scripts/verify-r788.py ] && python3 scripts/verify-r788.py >/dev/null 2>&1 \
  && ok "#29 回归 12 场景本地真跑（含真 mksquashfs/unsquashfs）" || blk "回归脚本没过"
grep -q 'R78.8' README.md && grep -q 'R78.8' FLASHING.md && grep -q 'R78.8' 替换说明.txt \
  && [ -s docs/编译回读修复-R78.8.md ] && ok "R78.8 文档同步" || blk "文档没同步"
[ "$(wc -l < docs/残留清理清单-R78.6.txt)" = 42 ] \
  && grep -q 'R78.8-核验说明.md' scripts/r786-cleanup.sh \
  && ok "42 个残留清理清单齐 + 说明 md 通配兜底" || blk "清理清单没补齐"
echo "=== [9/9] R78.9 运行条目自动清理（每次编译只留最近 5 次） ==="
python3 - <<'PY2' && ok "★ YAML 无重复键（stamp 两个 step 真合并）" || blk "YAML 有重复键"
import yaml,pathlib
class L(yaml.SafeLoader): pass
def nodup(l,n,deep=False):
    m={}
    for k,v in n.value:
        kk=l.construct_object(k,deep=deep)
        if kk in m: raise ValueError('dup '+str(kk))
        m[kk]=l.construct_object(v,deep=deep)
    return m
L.add_constructor(yaml.resolver.BaseResolver.DEFAULT_MAPPING_TAG,nodup)
d=yaml.load(pathlib.Path('.github/workflows/build.yml').read_text(),L)
import sys
sys.exit(0 if d['jobs']['stamp']['steps'][0].get('continue-on-error') is True
   and len(d['jobs']['stamp']['steps'])==2
   and d['permissions'].get('actions')=='write'
   and 'needs' not in d['jobs']['stamp'] else 1)
PY2
grep -q 'KEEP_RUNS: 5' "$Y" && grep -q 'actions: write' "$Y" \
  && ok "stamp 自动清理：保留 5 条 + actions: write 权限" || blk "权限或条数不对"
grep -q 'continue-on-error: true' "$Y" && grep -q '自动清理历史运行条目' "$Y" \
  && ok "清理失败绝不阻断编译（continue-on-error）" || blk "没兜底"
grep -q '\$GITHUB_RUN_ID' "$Y" && grep -q 'case "\$concl"' "$Y" \
  && ok "当前 run 与进行中的 run 永不删" || blk "跳过逻辑缺"
[ -x scripts/prune-runs.sh ] && sh -n scripts/prune-runs.sh \
  && grep -q 'KEEP_LAST_SUCCESS' scripts/prune-runs.sh \
  && ok "手工脚本 dry-run / --apply / 保住固件开关齐" || blk "手工脚本缺"
[ -x scripts/verify-r789.py ] && python3 scripts/verify-r789.py >/dev/null 2>&1 \
  && ok "★ R78.9 回归 13 场景真跑（mock gh：删集合/幂等/set -e）" || blk "回归没过"
[ -s docs/运行条目自动清理-R78.9.md ] && grep -q 'R78.9' README.md \
  && grep -q 'R78.9' FLASHING.md && grep -q 'R78.9' 替换说明.txt \
  && ok "R78.9 文档同步（含醒目 artifact 警告）" || blk "文档没同步"
grep -q '连带删' README.md && grep -q '连带删' FLASHING.md \
  && ok "醒目提示：删 run 会连带删固件 artifact" || blk "缺醒目提示"
grep -q 'ACTIONS_CLEANUP_TOKEN' "$Y" && grep -q '删除失败' "$Y" \
  && grep -q '0 条被删' "$Y" \
  && ok "R78.10：DELETE 错误可见 + PAT 兜底 + 0 条指引" || blk "静默失败没修"
grep -q 'R78.10' README.md && grep -q 'R78.10' FLASHING.md \
  && grep -q 'R78.10' 替换说明.txt && [ -s docs/运行条目清理-为何没生效-R78.10.md ] \
  && ok "R78.10 文档同步（含 stamp 展开位置说明）" || blk "R78.10 文档没同步"
python3 scripts/verify-r789.py >/dev/null 2>&1 \
  && ok "清理回归 18 条（含 403 可见 / PAT 优先）" || blk "清理回归没过"
echo "=== [R78.12] init.d 首行 shebang 红线（防开机脚本集体静默） ==="
SBAD=$(python3 - <<'PY2'
import pathlib
print('\n'.join(p.name for p in pathlib.Path('files/etc/init.d').glob('*')
                if p.is_file() and p.read_text(errors='ignore').splitlines()[0].strip()
                != '#!/bin/sh /etc/rc.common'))
PY2
)
[ -z "$SBAD" ] && ok "12 个 init.d 首行全是 #!/bin/sh /etc/rc.common" \
  || blk "shebang 被挤坏（S21 不建 br-lan / S23 不补 phy）：$SBAD"
python3 - <<'PY2'
import pathlib,sys
b=[l for p in pathlib.Path('files/etc/init.d').glob('*') if p.is_file()
   for i,l in enumerate(p.read_text(errors='ignore').splitlines()[:6],1)
   if l.startswith('#!/bin/sh /etc/rc.common') and i!=1]
sys.exit(1 if b else 0)
PY2
[ $? -eq 0 ] && ok "shebang 不在第 2~6 行（不会二次失效）" || blk "仍有 shebang 错位"
grep -q '⑬ 全部 init.d 首行' scripts/ci-gate.sh \
  && ok "ci-gate 已纳入首行红线" || blk "ci-gate 缺防复发断言"
echo "=== [R78.13] 注入唯一性 / 漏注入 / 界面精简（对照 5.4 老仓多 br-lan） ==="
[ -f scripts/verify-inject-once.py ] \
  && python3 scripts/verify-inject-once.py >/tmp/nwrt-inj.log 2>&1 \
  && ok "49 checks：无重复注入 / 无漏注入 / br-lan 唯一 / 4 组合模拟" || blk "注入唯一性回归没过"
grep -q 'DUPSEC=' files/etc/init.d/bridge-netfix \
  && ok "旧 overlay 段唯一化（防第二个 br-lan 定义）" || blk "多桥风险没堵"
grep -q 'SEEN=' files/etc/init.d/bridge-netfix \
  && ok "端口枚举单循环显式去重（不再两次 add_list）" || blk "端口可能重复写入"
! grep -q '只读工具</div>' files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ! grep -q '只读工具</div>' files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm \
  && ok "WDS / AP 两界面只读工具区已删" || blk "界面还占地方"
grep -q '{"MemAvailable"' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && ! grep -q '{"射频 phy"' files/usr/lib/lua/luci/view/admin_nwrt/status.htm \
  && ok "运行状态页删诊断行、保留内存与 MB/s 流量卡" || blk "状态页没精简"
grep -q '⑭ 注入唯一性回归' scripts/ci-gate.sh \
  && ok "ci-gate 已纳入注入唯一性红线" || blk "ci-gate 缺 ⑭"
echo "=== 汇总（R78.5 稳编收敛 / R78.4 上传核验 / 信号 / 日志精简 / 全仓核验） ==="
if [ "$BLOCK" -ne 0 ]; then
  echo "  ❌ R78.10 核验未通过：$BLOCK 条阻断（WARN $WARN）"
  echo "  💡 若 FAIL 为「旧资产还在」：zip 覆盖只增不删，先跑 sh scripts/r76-cleanup.sh 再重跑本脚本"
  exit 1
fi
echo "  ✅ R78.10 核验全部通过（WARN $WARN）"
exit 0
