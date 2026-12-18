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
say "✅ 加固完成(未改任何红线资产/编译链; 失败一律警告不判红)"
exit 0
