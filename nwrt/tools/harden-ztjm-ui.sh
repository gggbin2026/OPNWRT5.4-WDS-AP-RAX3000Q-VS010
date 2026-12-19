#!/bin/sh
# ============================================================
# VS010-5.4 · R200 装配期"系统丝滑 / 页面流畅 / 长时间稳定"幂等加固
#   由 install-ztjm-pkgs.sh 在断言之前调用；只动 openwrt/files 这棵装配树,
#   不改仓内 vendor 源、不改主题仓、不改 workflow、不碰 DTS/BDF/ART/.config。
#
# 解决的两个真实负载点(逐行核实 ztjm.js v1.0.1 / ztjm-data 9690B 后确认):
#   ① 界面每 5s 一次 XHR → 9690B shell CGI(大量 uci/iw/iwinfo/logread fork)。
#      原版无请求去重、无页面隐藏暂停、无失败退避 → 后端慢或页面后台开着时
#      持续并发 fork, 是"设备侧 CPU/内存尖峰 + 长时间开页卡顿"的主要动态负载。
#   ② 主题包自带 etc/init.d/ztjm-role(一次性 boot 收敛, 非常驻), 但 Assemble
#      的 rc.d 配对表没有它 → 开机不回灌角色 → 切 WDS 主/客后重启桥接不稳。
#   ③ ★ R202 逐行排查查到的最高危项: ztjm-role 的 apply() 里有**裸 wifi reload
#      || wifi up**, 且 boot 收敛也走 apply() → 每次开机/每次点三按钮都把配置下发到
#      ath11k → Q6 重解析 BDF → phyrf_bdf.c:6245 → 整机 panic 复位(本仓
#      vs010-wifi-safe-reload.sh 实机实证)。同段 /etc/init.d/network reload 会
#      flap br-lan → NSS 虚拟接口 Destroyed(同脚本 r29.60 实机串口实证)。
#   ④ LuCI postinst 会设 uhttpd.main.index_page=cgi-bin/luci(verify.sh 2359 行
#      历史断言), R198 下线 S18 后无人改回 → 静态 /www/index.html 永不生效,
#      输 IP 进不了 ZTJM 界面。
#   ⑤ ★ R203 两仓交叉排查: 主题仓新版 30_luci-theme(R292)明确**不写 mediaurlbase**
#      ("按 R190 约定由固件侧 luci-fix 设置"), 但本仓 R198 已下线 S18 → 首次开机
#      无人设 mediaurlbase → /cgi-bin/luci/ 高级后台回退/白屏, vs010-fix-verify 报
#      "主题未切到 ZTJM"; 且本仓断言只 grep '/luci-static/ztjm', 被主题仓注释里的
#      同款字符串骗过。本仓 R193 已补 themes/ztjm/header.htm, 写 =ztjm 是安全的。
#   ⑥ ★ R203 显示真值口径: load_pct 量纲、disk_pct 假满、peer 三字段恒 --、
#      连接时长退化成开机时长; 全部只用主题仓既有真值源补, 绝不编造。
#   ⑦ ★ R203 主题仓优先护栏: 若最终装配树是仓内旧兜底版, 给明确警告(不判红)。
#
# 🔴 免疫原则(继承 R196): 任何锚点不匹配 / python3 不可用 / 文件不存在
#    → 只警告跳过, 绝不判红、绝不写坏文件。主题仓发新版结构变了也不拖累编译。
# ============================================================
set -u
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="$WS/openwrt/files"
JS="$FILES/www/luci-static/ztjm/js/ztjm.js"
say(){ echo "  [R200] $*"; }
MARK='R200-HARDENED'

# ---- ① 前端负载加固(精确锚点替换, 全部命中才落盘) ----
if [ ! -s "$JS" ]; then
  say "⚠ 缺 $JS, 前端加固跳过(不判红)"
elif grep -q "$MARK" "$JS"; then
  say "✅ 前端加固已存在(幂等跳过)"
elif ! command -v python3 >/dev/null 2>&1; then
  say "⚠ python3 不可用, 前端加固跳过(不判红)"
else
  python3 - "$JS" <<'PY' 2>/dev/null || say "⚠ 前端加固锚点不匹配(主题仓新版?), 原文件未改, 不判红"
import sys, pathlib
p = pathlib.Path(sys.argv[1]); t = p.read_text('utf8'); orig = t
def rep(old, new):
    global t
    assert t.count(old) == 1, '锚点命中数异常: ' + repr(old[:70])
    t = t.replace(old, new, 1)

# (a) 取数端点走标准 CGI 路径, 不再依赖 /www/www 转发层(转发件仍保留兼容)
rep("  var API = '/www/cgi-bin/ztjm-data';",
    "  var API = '/cgi-bin/ztjm-data';                 /* R200-HARDENED: 标准 CGI 路径 */")

# (b) 负载状态量
rep("  var timerClock = null, timerPoll = null, timerTick = null;",
    "  var timerClock = null, timerPoll = null, timerTick = null;\n"
    "  var inflight = false, failStreak = 0, pollMs = 5000, hidden = false;  /* R200-HARDENED */")

# (c) 变速轮询调度器(正常仍 5s, 失败退避到 10/20/30s, 页面隐藏暂停)
rep("  /* ---------- 7. 启动 ---------- */",
    "  /* ---------- R200-HARDENED: 变速轮询(正常 5s, 失败退避, 隐藏暂停) ---------- */\n"
    "  function schedulePoll() {\n"
    "    if (timerPoll) { clearInterval(timerPoll); timerPoll = null; }\n"
    "    if (hidden) return;\n"
    "    timerPoll = setInterval(function () { if (!hidden) pull(); }, pollMs);\n"
    "  }\n"
    "  function finish(ok) {\n"
    "    done = true; inflight = false;\n"
    "    if (ok) { if (failStreak || pollMs !== 5000) { failStreak = 0; pollMs = 5000; schedulePoll(); } }\n"
    "    else { failStreak++; pollMs = Math.min(30000, 5000 * Math.pow(2, Math.min(failStreak, 3))); schedulePoll(); }\n"
    "  }\n\n"
    "  /* ---------- 7. 启动 ---------- */")

# (d) pull 请求去重
rep("  function pull() {\n    var done = false;",
    "  function pull() {\n    if (inflight) return;      /* R200-HARDENED: 防并发 CGI fork */\n    inflight = true;\n    var done = false;")

# (e) 完成回调统一走 finish(退避/复位)
rep("""      if (x.status === 200) {
        try { fill(JSON.parse(x.responseText)); }
        catch (e) { syncClock(null); applyMode(null); lastOk = false; }
      } else { syncClock(null); applyMode(null); lastOk = false; document.body.dataset.haveData = '0'; }
    };
    x.onerror = x.ontimeout = function () { if (!done) { done = true; syncClock(null); applyMode(null); document.body.dataset.haveData = '0'; } };
    try { x.send(); } catch (e) { }""",
    """      if (x.status === 200) {
        try { fill(JSON.parse(x.responseText)); finish(true); }
        catch (e) { syncClock(null); applyMode(null); lastOk = false; finish(false); }
      } else { syncClock(null); applyMode(null); lastOk = false; document.body.dataset.haveData = '0'; finish(false); }
    };
    x.onerror = x.ontimeout = function () { if (!done) { syncClock(null); applyMode(null); document.body.dataset.haveData = '0'; finish(false); } };
    try { x.send(); } catch (e) { finish(false); }""")

# (f) 固定间隔 → 变速调度
rep("    timerPoll = setInterval(pull, 5000);   /* 5s 轮询，与 UBNT 观感一致 */",
    "    schedulePoll();   /* R200-HARDENED: 5s 正常轮询观感不变, 失败自动退避 */")

# (g) 可见性暂停 + 卸载清定时器(锚点: boot 内 timerTick 收尾)
rep("""    }, 1000);
  }
  if (document.readyState === 'loading')""",
    """    }, 1000);
    /* R200-HARDENED: 页面切后台停轮询(回前台立刻拉一次), 卸载清全部定时器 */
    document.addEventListener('visibilitychange', function () {
      hidden = document.hidden;
      if (hidden) { if (timerPoll) { clearInterval(timerPoll); timerPoll = null; } }
      else { pull(); schedulePoll(); }
    });
    window.addEventListener('pagehide', function () {
      [timerClock, timerPoll, timerTick].forEach(function (x) { if (x) clearInterval(x); });
    });
  }
  if (document.readyState === 'loading')""")

assert t != orig
p.write_text(t, 'utf8')
print('  [R200] R200 前端加固: 7 处锚点全命中, 已落盘')
PY
  [ "$(grep -c "$MARK" "$JS")" -gt 0 ] && say "✅ 前端加固生效: API 标准CGI / 请求去重 / 失败退避(5→10→20→30s) / 隐藏暂停 / 卸载清定时器"
fi

# ---- ② 开机角色收敛链(桥接稳定, 一次性 boot 非常驻) ----
if [ -f "$FILES/etc/init.d/ztjm-role" ]; then
  mkdir -p "$FILES/etc/rc.d"
  ln -sfn ../init.d/ztjm-role "$FILES/etc/rc.d/S96ztjm-role"
  say "✅ S96ztjm-role 开机收敛链(按已存角色回灌, 一次性 boot 非常驻; WDS 主/客重启不乱)"
else
  say "⚠ 缺 etc/init.d/ztjm-role, 收敛链跳过(不判红)"
fi

# ---- ③ ★ R202: 消除三按钮/开机的 Q6 panic 与 NSS 虚拟接口损坏 ----
ROLE="$FILES/usr/sbin/ztjm-role"
MARK2='R202-ROLE-HARDENED'
if [ ! -s "$ROLE" ]; then
  say "⚠ 缺 usr/sbin/ztjm-role, 切换引擎加固跳过(不判红)"
elif grep -q "$MARK2" "$ROLE"; then
  say "✅ 切换引擎加固已存在(幂等跳过)"
elif ! command -v python3 >/dev/null 2>&1; then
  say "⚠ python3 不可用, 切换引擎加固跳过(不判红)"
else
  python3 - "$ROLE" <<'PYINNER' 2>/dev/null || say "⚠ 切换引擎锚点不匹配(主题仓新版?), 原文件未改, 不判红"
import sys, pathlib
p = pathlib.Path(sys.argv[1]); t = p.read_text('utf8'); orig = t
def rep(old, new):
    global t
    assert t.count(old) == 1, '锚点命中数异常: ' + repr(old[:70])
    t = t.replace(old, new, 1)

rep('''	if need wifi; then wifi reload >/dev/null 2>&1 || wifi up >/dev/null 2>&1; fi''',
'''	# R202-ROLE-HARDENED: 绝不 /sbin/wifi reload(Q6 重解析 BDF → phyrf_bdf.c:6245 → 整机复位)
	# 只调本仓实机验证的安全守卫(只读探测 + 仅写 UCI, 下次启动自然生效)
	if need wifi; then sh /usr/sbin/vs010-wifi-safe-reload.sh ztjm-role >/dev/null 2>&1 || true; fi''')

rep('''	[ "$(gv reload_network 1)" = "1" ] && /etc/init.d/network reload >/dev/null 2>&1''',
'''	# R202-ROLE-HARDENED: 绝不整桥 reload(netifd flap → NSS virt_if Destroyed 且建不回来)
	# 只给 br-lan 幂等补一条 /22 管理地址, 不 flush 旧地址、不碰 netifd/NSS
	[ "$(gv reload_network 1)" = "1" ] && {
		_nip=$(uci -q get network.lan.ipaddr 2>/dev/null | head -1)
		if [ -n "$_nip" ] && [ -d /sys/class/net/br-lan ] && need ip; then
			ip -4 addr show dev br-lan 2>/dev/null | grep -q "inet $_nip/" \
				|| ip -4 addr add "$_nip/22" dev br-lan 2>/dev/null || true
		fi
	}''')

assert t != orig
p.write_text(t, 'utf8')
print('  [R202] 切换引擎 2 处锚点全命中, 已落盘')
PYINNER
  [ "$(grep -c "$MARK2" "$ROLE")" -gt 0 ] && say "✅ 切换引擎加固生效: 无裸 wifi reload / 无 network reload(Q6 panic 与 NSS virt_if 毁两条实机坑全避开)"
fi

# ---- ④ ★ R202: 根跳转不被 LuCI postinst 的 index_page 抢走 ----
UC="$FILES/etc/uci-defaults/30_luci-theme-ap-wds-ztjm"
if [ ! -s "$UC" ]; then
  say "⚠ 缺 30_luci-theme-ap-wds-ztjm, index_page 归一跳过(不判红)"
elif grep -q 'uhttpd.main.index_page=index.html' "$UC"; then
  say "✅ index_page 归一已存在(幂等跳过)"
else
  # ★ 必须插在 uci-defaults 自带的 `exit 0` **之前** —— 追加到文件末尾会变成死代码
  #   (主题仓 30_ztjm-role 的 R291 注释记载过同款病)。用 awk 精确插第一个独立 exit 0 前,
  #   不新增 uci-defaults 文件 → diy-part2 白名单不受影响; 失败只警告不判红。
  TMP="$UC.r202tmp"
  if awk 'BEGIN{done=0} {
      if (!done && $0 ~ /^exit 0[[:space:]]*$/) {
        print "# R202: LuCI postinst 会把 index_page 设成 cgi-bin/luci, 静态 /www/index.html 永不生效"
        print "uci -q set uhttpd.main.index_page=index.html 2>/dev/null"
        print "uci -q commit uhttpd 2>/dev/null"
        done=1
      }
      print
    } END { if (!done) exit 1 }' "$UC" > "$TMP" 2>/dev/null && [ -s "$TMP" ] && mv "$TMP" "$UC"; then
    say "✅ index_page 归一到 index.html(插在 exit 0 前, 输 IP → ZTJM 跳转页不被 LuCI 抢走)"
  else
    rm -f "$TMP" 2>/dev/null
    say "⚠ index_page 归一写入失败(不判红)"
  fi
fi


# ---- ④b ★ R203: 闭合 mediaurlbase 跨仓契约(主题仓 R292 不写, 固件侧补) ----
UC="$FILES/etc/uci-defaults/30_luci-theme-ap-wds-ztjm"
if [ ! -s "$UC" ]; then
  say "⚠ 缺 30_luci-theme-ap-wds-ztjm, mediaurlbase 归一跳过(不判红)"
elif grep -q 'luci.main.mediaurlbase=/luci-static/ztjm' "$UC"; then
  say "✅ mediaurlbase 归一已存在(主题仓旧版或已补, 幂等跳过)"
else
  # 插在 exit 0 之前(主题仓 R292 与 R202 ④ 同一处), 不新增 uci-defaults 文件
  TMP="$UC.r203tmp"
  if awk 'BEGIN{done=0} {
      if (!done && $0 ~ /^exit 0[[:space:]]*$/) {
        print "# R203: 主题仓 R292 不写 mediaurlbase(称由固件侧 luci-fix 设), 但 R198 已下线 S18;"
        print "#       本仓 R193 已补 themes/ztjm/header.htm, 由固件侧归一 =ztjm 才不白屏"
        print "uci -q set luci.main.mediaurlbase=/luci-static/ztjm 2>/dev/null"
        print "uci -q commit luci 2>/dev/null"
        done=1
      }
      print
    } END { if (!done) exit 1 }' "$UC" > "$TMP" 2>/dev/null && [ -s "$TMP" ] && mv "$TMP" "$UC"; then
    say "✅ mediaurlbase 归一到 /luci-static/ztjm(插在 exit 0 前, 高级后台不回退旧皮)"
  else
    rm -f "$TMP" 2>/dev/null
    say "⚠ mediaurlbase 归一写入失败(不判红)"
  fi
fi

# ---- ⑤ ★ R203: 界面显示真值口径(只改装配树副本, 全锚点命中才落盘) ----
DATA="$FILES/www/cgi-bin/ztjm-data"
MARK3='R203-TRUTH-PATCHED'
if [ ! -s "$DATA" ]; then
  say "⚠ 缺 www/cgi-bin/ztjm-data, 真值口径补丁跳过(不判红)"
elif grep -q "$MARK3" "$DATA"; then
  say "✅ 真值口径补丁已存在(幂等跳过)"
elif ! command -v python3 >/dev/null 2>&1; then
  say "⚠ python3 不可用, 真值口径补丁跳过(不判红)"
else
  python3 - "$DATA" <<'PYTRUTH' 2>/dev/null || say "⚠ 真值口径锚点不匹配(主题仓新版/仓内旧兜底?), 原文件未改, 不判红"
import sys, pathlib
p = pathlib.Path(sys.argv[1]); t = p.read_text('utf8'); orig = t
def rep(old, new):
    global t
    assert t.count(old) == 1, '锚点命中数异常: ' + repr(old[:70])
    t = t.replace(old, new, 1)

# (1) load_pct: loadavg 是运行队列长度, 按 CPU 核数归一, 多核不再长期贴满 100%
rep('''load_pct() {
  awk '{printf "%d",$1*100}' /proc/loadavg 2>/dev/null
}''','''load_pct() {
  # R203-TRUTH-PATCHED: /proc/loadavg 第一个数是运行队列长度, 不是百分比;
  # 按真实 CPU 核数归一并限幅 100, 量纲与界面 "%" 才一致(仍是真值换算, 不编造)
  n=$(grep -c '^processor' /proc/cpuinfo 2>/dev/null); [ "$n" -ge 1 ] 2>/dev/null || n=1
  awk -v n="$n" '{v=$1*100/n; if(v>100)v=100; printf "%d",v}' /proc/loadavg 2>/dev/null
}''')
# (2) disk_pct: /rom 是只读 squashfs 恒近 100%, 旧正则 exit 取首个匹配会报假满
rep('''disk_pct() {
  df 2>/dev/null | awk '/\\/overlay|\\/rom|\\/$/{if($2>0){printf "%d",$3*100/$2; exit}}'
}''','''disk_pct() {
  # R203-TRUTH-PATCHED: 只读 /overlay(真实可写层); 不扫 /rom(squashfs 恒满, 假警报)
  # 取不到 /overlay → 空 → kv_n 输出 null → 页面 "--", 绝不编造磁盘占用
  df 2>/dev/null | awk '/\\/overlay/ {if($2>0){printf "%d",$3*100/$2; exit}}' 2>/dev/null
}''')
# (3) 新增真实连接时长/对端主机名函数(只认内核 connected time 与 DHCP 租约)
rep('''wlan_assoc() { # 已关联终端数（复用同一份 dump）
  dump_stations | grep -c '^Station'
}''','''wlan_assoc() { # 已关联终端数（复用同一份 dump）
  dump_stations | grep -c '^Station'
}
wlan_connected_s() { # R203: 首个关联站内核真实 "connected time: N seconds", 无则空
  dump_stations | awk '/connected time:/{v=$3; gsub(/[^0-9]/,"",v); if(v!=""){print v; exit}}'
}
peer_hostname() { # R203: /tmp/dhcp.leases 第4列真实主机名(按对端 MAC 反查), 无则空
  [ -z "$V_peermac" ] && return
  awk -v m="$V_peermac" 'tolower($2)==tolower(m){print $4; exit}' /tmp/dhcp.leases 2>/dev/null
}''')
# (4) 计算真实链路时长(epoch 与 connected time 都来自真值)
rep('''V_rxrate="$(jsget rx_rate_mbps)"
''','''V_rxrate="$(jsget rx_rate_mbps)"
# R203: 前端 data-uptime="link"/"peer" 需要真实链路起点, 旧版无输出 → 退化成开机时长
V_conns="$(wlan_connected_s)"; V_peerhost="$(peer_hostname)"
V_link_since=""; V_link_uptime=""
case "$V_conns" in ''|*[!0-9]*) ;; *)
  V_link_since=$((V_epoch - V_conns)); V_link_uptime="$V_conns"
esac
''')
# (5) wireless 段补 link_since / link_uptime
rep('''printf '%s'  '"_if":"'"$(jstr "$WL_IF")"'"'
printf '},'
# --- R303：2.4G 无线''','''printf '%s,' "$(kv_n link_since "$V_link_since")"
printf '%s,' "$(kv_n link_uptime "$V_link_uptime")"
printf '%s'  '"_if":"'"$(jstr "$WL_IF")"'"'
printf '},'
# --- R303：2.4G 无线''')
# (6) peer 段补真值: rate_mbps / hostname / link_since; model 无真值源 → 保持不输出("--")
rep('''printf '"peer":{'
printf '%s,' "$(kv_s mac "$V_peermac")"
printf '%s,' "$(kv_s ip "$V_peerip")"
printf '%s,' "$(kv_n rssi "$V_rssi")"
printf '"coord":%s' "$V_peercoord"''','''printf '"peer":{'
printf '%s,' "$(kv_s mac "$V_peermac")"
printf '%s,' "$(kv_s ip "$V_peerip")"
printf '%s,' "$(kv_n rssi "$V_rssi")"
printf '%s,' "$(kv_n rate_mbps "$V_txrate")"
printf '%s,' "$(kv_s hostname "$V_peerhost")"
printf '%s,' "$(kv_n link_since "$V_link_since")"
printf '"coord":%s' "$V_peercoord"''')
assert t != orig
p.write_text(t, 'utf8')
print('  [R203] 真值口径 6 处锚点全命中, 已落盘')
PYTRUTH
  [ "$(grep -c "$MARK3" "$DATA")" -gt 0 ] && say "✅ 真值口径补丁生效: load 按核数归一 / disk 只读 overlay / 对端速率+主机名+链路时长取真值"
fi

# ---- ⑥ ★ R203: bfcache 返回时恢复时钟与连接时长(前端小补丁) ----
JS="$FILES/www/luci-static/ztjm/js/ztjm.js"
MARK4='R203-RESUME-CLOCK'
if [ ! -s "$JS" ]; then
  say "⚠ 缺 ztjm.js, 前端恢复补丁跳过(不判红)"
elif grep -q "$MARK4" "$JS"; then
  say "✅ 前端恢复补丁已存在(幂等跳过)"
elif ! command -v python3 >/dev/null 2>&1; then
  say "⚠ python3 不可用, 前端恢复补丁跳过(不判红)"
else
  python3 - "$JS" <<'PYJS' 2>/dev/null || say "⚠ 前端恢复锚点不匹配(主题仓新版?), 原文件未改, 不判红"
import sys, pathlib
p = pathlib.Path(sys.argv[1]); t = p.read_text('utf8'); orig = t
old = '''  function resume() {
    if (!stopped) return;
    stopped = false;
    schedule();
  }'''
new = '''  function resume() {
    if (!stopped) return;
    stopped = false;
    /* R203-RESUME-CLOCK: pagehide 清掉 timerClock/timerTick 后, bfcache 返回
       (pageshow 无 reload) 要重建, 否则设备时钟与「连接时长」永久停走 */
    ensureClock();
    if (!timerTick) {
      timerTick = setInterval(function () {
        var d = lastData || {}, W = d.wireless || {}, P = d.peer || {};
        nodes().uptime.forEach(function (el) {
          var s = el.dataset.uptime;
          var ep = (s === 'link') ? W.link_since : (s === 'peer' ? P.link_since : bootEpoch);
          if (ep) el.textContent = fmtDur(Math.floor(Date.now() / 1000) - Number(ep));
        });
      }, 1000);
    }
    schedule();
  }'''
assert t.count(old) == 1, 'resume 锚点命中数异常'
t = t.replace(old, new, 1)
assert t != orig
p.write_text(t, 'utf8')
print('  [R203] 前端 resume 恢复补丁已落盘')
PYJS
  [ "$(grep -c "$MARK4" "$JS")" -gt 0 ] && say "✅ 前端恢复补丁生效: bfcache 返回时钟/连接时长继续走"
fi

# ---- ⑦ ★ R203: 主题仓版本优先护栏(只警告, 绝不判红) ----
STAMP="$FILES/etc/ztjm-pkgs-release"
if [ -s "$STAMP" ]; then
  SRC="$(sed -n 's/^ZTJM_SOURCE=//p' "$STAMP" | head -1)"
  case "$SRC" in
    *vendor*|*仓内*) say "⚠ [R203] 本次主题来源=仓内兜底旧版($SRC): 界面/配置非主题仓最新, 请检查联网后重编" ;;
    *) say "✅ [R203] 主题来源=主题仓($SRC): 主题/界面/配置文件优先使用主题仓" ;;
  esac
fi
if [ -s "$JS" ] && [ "$(stat -c%s "$JS" 2>/dev/null || echo 0)" -lt 40000 ]; then
  say "⚠ [R203] ztjm.js 体积偏小(疑仓内旧兜底版), 不含主题仓 R291 链式排程口径"
fi

say "✅ 加固完成(未改任何红线资产/编译链; 失败一律警告不判红)"
exit 0
