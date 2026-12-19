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

say "✅ 加固完成(未改任何红线资产/编译链; 失败一律警告不判红)"
exit 0
