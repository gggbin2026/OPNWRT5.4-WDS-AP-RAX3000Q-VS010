/* ============================================================
 *  ZTJM 主题 · 前端取数引擎   (R254)
 * ------------------------------------------------------------
 *  【铁律 · 改代码前先读】
 *   1) 本文件与所有 htm 页面 **禁止出现任何硬编码实测值**：
 *      机型 / IP / MAC / 速率 / dBm / 距离 / 坐标 / 温度 / 时长，
 *      一律以 data-k 占位，由后端取真机值填充。
 *   2) 取不到 → 显示 "--"。**严禁回退到示例值**。
 *      历史上就是因为"取不到就填默认值"，页面上才出现编造的
 *      1000Mbps / -58dBm，这是本仓最严重的事故，不要再犯。
 *   3) 无线卡只显示无线协商速率；网口卡只显示网口速率，不串。
 *   4) 距离只在两端坐标都存在时按 haversine 计算；
 *      缺一端即 "--"。禁止用 RSSI 估算距离。
 *
 *  数据来源：GET /www/cgi-bin/ztjm-data  (ztjm-rpcd 提供)
 *  无后端（本地预览）时：全部保持 "--"，不加载任何演示数据。
 * ============================================================ */
(function () {
  'use strict';

  var API = '/www/cgi-bin/ztjm-data';
  var NA = '--';
  var timerClock = null, timerPoll = null, timerTick = null;
  var bootEpoch = null;      /* 后端给出的设备开机时刻(epoch) */
  var links = [];            /* 连接时长基准 */
  var lastOk = false;

  /* ---------- 工具 ---------- */
  function $(s, r) { return (r || document).querySelector(s); }
  function $$(s, r) { return Array.prototype.slice.call((r || document).querySelectorAll(s)); }

  /* 空值归一：undefined/null/''/'null'/'unknown'/NaN → NA */
  function v(x) {
    if (x === undefined || x === null) return NA;
    if (typeof x === 'string') {
      var t = x.trim().toLowerCase();
      if (t === '' || t === 'null' || t === 'none' || t === 'unknown' || t === 'n/a') return NA;
      return x;
    }
    if (typeof x === 'number' && !isFinite(x)) return NA;
    return x;
  }
  function txt(el, val) { if (el) el.textContent = v(val); }

  /* ---------- 1. 实时时钟（与设备时间同步） ----------
   * 优先用后端返回的设备 epoch（设备是权威），前端只做本地走秒；
   * 后端不可用时退化为浏览器本地时间，并在角标标注"本地"。
   */
  function syncClock(d) {
    var elT = $('#devTime'), elU = $('#devUp'), src = $('#timeSrc');
    if (!elT) return;

    if (d && d.time && isFinite(d.time.epoch)) {
      bootEpoch = Number(d.time.epoch) - (Number(d.time.uptime_s) || 0);
      var base = Number(d.time.epoch);
      var t0 = Date.now();
      var tick = function () {
        var now = base + Math.floor((Date.now() - t0) / 1000);
        elT.textContent = fmtClock(now);
        if (elU) elU.textContent = fmtDur(now - bootEpoch);
      };
      tick();
      if (timerClock) clearInterval(timerClock);
      timerClock = setInterval(tick, 1000);
      if (src) { src.textContent = '设备时间'; src.dataset.src = 'dev'; }
      lastOk = true;
    } else {
      /* 无后端：不编造设备时间，用浏览器本地并如实标注 */
      var lb = function () {
        var n = new Date();
        elT.textContent = fmtClock(Math.floor(n.getTime() / 1000));
      };
      lb();
      if (timerClock) clearInterval(timerClock);
      timerClock = setInterval(lb, 1000);
      if (src) { src.textContent = '本地时间（未连设备）'; src.dataset.src = 'local'; }
      lastOk = false;
    }
  }
  function fmtClock(ep) {
    var d = new Date(ep * 1000), p = function (n) { return n < 10 ? '0' + n : '' + n; };
    return d.getFullYear() + '-' + p(d.getMonth() + 1) + '-' + p(d.getDate()) +
      ' ' + p(d.getHours()) + ':' + p(d.getMinutes()) + ':' + p(d.getSeconds());
  }
  function fmtDur(s) {
    s = Math.max(0, Math.floor(s || 0));
    var d = Math.floor(s / 86400), h = Math.floor(s % 86400 / 3600),
      m = Math.floor(s % 3600 / 60), ss = s % 60;
    if (d > 0) return d + '天' + h + '时' + m + '分';
    if (h > 0) return h + '时' + m + '分';
    if (m > 0) return m + '分' + ss + '秒';
    return ss + '秒';
  }

  /* ---------- 2. 运行模式标识 ----------
   * 只认后端 wireless.mode；取值仅三种展示：
   *   ap            → "AP"
   *   wds-ap / wds-main / main / bridge-ap  → "WDS 主模式"
   *   wds-sta / wds-client / station / client → "WDS 客户端"
   * 后端没给就不猜，显示 "--"。
   */
  var MODE_MAP = [
    { re: /^(wds[-\s_]?(ap|main|master)|main|bridge[-\s_]?ap)$/i, label: 'WDS 主模式', short: 'WDS 主端' },
    { re: /^(wds[-\s_]?(sta|client|slave)|sta|station|client)$/i, label: 'WDS 客户端', short: 'WDS 客户端' },
    { re: /^(ap|master|access[-\s_]?point)$/i, label: 'AP', short: 'AP' }
  ];
  function applyMode(mode) {
    var hit = null, key = String(v(mode) === NA ? '' : mode).trim();
    for (var i = 0; i < MODE_MAP.length; i++) if (MODE_MAP[i].re.test(key)) { hit = MODE_MAP[i]; break; }
    var label = hit ? hit.label : NA;

    $$('[data-mode-label]').forEach(function (el) { el.textContent = label; });
    /* 胶囊互斥高亮 */
    $$('[data-mode-pill]').forEach(function (el) {
      var on = hit && el.dataset.modePill === hit.label;
      el.classList.toggle('is-on', !!on);
      el.setAttribute('aria-pressed', on ? 'true' : 'false');
    });
    /* 页面标题后缀 */
    if (hit) document.title = document.title.split(' · ')[0] + ' · ' + hit.label;
    return label;
  }

  /* ---------- 3. 信号条 ----------
   * 数值在色条右侧同一基线；无值 → 整条置灰 + 游标居中 + "--"
   */
  function paintMeter(box, rssi) {
    if (!box) return;
    var fill = $('.meter-fill', box), cur = $('.meter-cursor', box),
      num = $('.meter-val', box), track = $('.meter-track', box);
    var n = (rssi === undefined || rssi === null || rssi === '' || isNaN(rssi)) ? null : Number(rssi);
    if (num) num.textContent = n === null ? NA : (Math.round(n * 10) / 10 + ' dBm');
    if (!track) return;
    if (n === null) {
      track.classList.add('is-na');
      if (cur) cur.style.left = '50%';
      if (fill) fill.style.width = '0%';
      return;
    }
    track.classList.remove('is-na');
    var pct = Math.max(0, Math.min(100, (n + 95) / ((-35) - (-95)) * 100)); /* -95→0%, -35→100% */
    if (fill) fill.style.width = pct.toFixed(1) + '%';
    if (cur) cur.style.left = pct.toFixed(1) + '%';
    if (box.dataset.tone === 'auto') {
      box.dataset.tone = n >= -65 ? 'good' : (n >= -75 ? 'warn' : 'bad');
    }
  }

  /* ---------- 4. 距离：仅两端坐标齐备才算，禁用 RSSI 估算 ---------- */
  function haversineKm(a, b) {
    if (!a || !b) return null;
    var la1 = Number(a.lat), lo1 = Number(a.lon), la2 = Number(b.lat), lo2 = Number(b.lon);
    if ([la1, lo1, la2, lo2].some(function (x) { return !isFinite(x); })) return null;
    var R = 6371, dLa = (la2 - la1) * Math.PI / 180, dLo = (lo2 - lo1) * Math.PI / 180;
    var h = Math.sin(dLa / 2) * Math.sin(dLa / 2) +
      Math.cos(la1 * Math.PI / 180) * Math.cos(la2 * Math.PI / 180) *
      Math.sin(dLo / 2) * Math.sin(dLo / 2);
    return 2 * R * Math.asin(Math.sqrt(h));
  }

  /* ---------- 5. 填充 data-k 占位 ---------- */
  function fill(d) {
    d = d || {};
    var W = d.wireless || {}, S = d.system || {}, N = d.network || {},
      P = d.peer || {}, L = d.links || [], I = d.interfaces || [];

    applyMode(W.mode);
    syncClock(d);

    /* 通用键值 */
    $$('[data-k]').forEach(function (el) {
      var k = el.dataset.k, val = null;
      var seg = k.split('.');
      if (seg[0] === 'wireless') val = W[seg[1]];
      else if (seg[0] === 'system') val = S[seg[1]];
      else if (seg[0] === 'network') val = N[seg[1]];
      else if (seg[0] === 'peer') val = P[seg[1]];
      else if (seg[0] === 'self') val = (d.self || {})[seg[1]];
      if (val === undefined || val === null) return;   /* 保留 HTML 里的 -- */
      if (typeof val === 'object') {
        if (seg[2]) txt(el, val[seg[2]]);
      } else txt(el, val);
    });

    /* 信号条 */
    $$('[data-meter]').forEach(function (box) {
      var src = box.dataset.meter;
      var r = src.indexOf('peer') === 0 ? P.rssi : W.rssi;
      if (src.indexOf('peerAvg') === 0) r = P.rssi_avg;
      paintMeter(box, r);
    });

    /* 坐标 + 距离（缺坐标 → --，不估算） */
    var sc = (d.self || {}).coord, pc = P.coord;
    txt($('#selfCoord'), fmtCoord(sc));
    txt($('#peerCoord'), fmtCoord(pc));
    var km = (sc && pc) ? haversineKm(sc, pc) : null;
    txt($('#linkDist'), km === null ? NA : (km < 1 ? (Math.round(km * 1000) + ' m') : (km.toFixed(2) + ' km')));

    /* 连接时长：用后端给的 since(epoch) 或 uptime_s */
    $$('[data-uptime]').forEach(function (el) {
      var s = el.dataset.uptime;
      var ep = (s === 'link') ? W.link_since : (s === 'peer' ? P.link_since : bootEpoch);
      if (!ep) { txt(el, W.link_uptime || NA); return; }
      el.textContent = fmtDur(Math.floor(Date.now() / 1000) - Number(ep));
    });

    /* 表格：关联终端 / 接口 / 路由 / 租约 / 日志 */
    fillTable('#tblClients', L, ['mac', 'ip', 'rssi', 'rate', 'dist']);
    fillTable('#tblIfaces', I, ['name', 'proto', 'ip', 'mac', 'rx', 'tx']);
    fillTable('#tblRoutes', d.routes || [], ['dst', 'gw', 'dev', 'metric']);
    fillTable('#tblLeases', d.leases || [], ['mac', 'ip', 'host', 'expire']);
    fillLog(d.log || []);

    /* 进度条 */
    $$('[data-bar]').forEach(function (el) {
      var k = el.dataset.bar, pct = null;
      if (k === 'mem') pct = S.mem_pct; else if (k === 'load') pct = S.load_pct;
      else if (k === 'disk') pct = S.disk_pct; else if (k === 'temp') pct = S.temp_pct;
      pct = (pct === undefined || pct === null || isNaN(pct)) ? null : Math.max(0, Math.min(100, Number(pct)));
      el.style.width = (pct === null ? 0 : pct) + '%';
      var wrap = el.closest ? el.closest('.bar') : null;
      if (wrap) wrap.classList.toggle('is-na', pct === null);
      var lab = $('[data-barval="' + k + '"]');
      if (lab) lab.textContent = pct === null ? NA : (Math.round(pct) + '%');
    });

    /* 连接状态灯：只有真的连上才绿 */
    $$('[data-linkstate]').forEach(function (el) {
      var on = W.associated;
      el.dataset.state = (on === true) ? 'up' : (on === false ? 'down' : 'na');
      txt($('[data-linkstate-txt]'), on === true ? '已连接' : (on === false ? '未连接' : NA));
    });

    document.body.dataset.haveData = lastOk ? '1' : '0';
  }
  function fmtCoord(c) {
    if (!c) return NA;
    var la = Number(c.lat), lo = Number(c.lon);
    if (!isFinite(la) || !isFinite(lo)) return NA;
    var s = la.toFixed(6) + ', ' + lo.toFixed(6);
    return (c.alt !== undefined && c.alt !== null && isFinite(Number(c.alt))) ? s + ' · ' + Math.round(c.alt) + ' m' : s;
  }
  function fillTable(sel, rows, cols) {
    var tb = $(sel); if (!tb) return;
    var body = tb.tagName === 'TBODY' ? tb : $('tbody', tb); if (!body) return;
    body.textContent = '';
    if (!rows || !rows.length) {
      var tr = document.createElement('tr');
      tr.innerHTML = '<td colspan="' + cols.length + '" class="td-na">' + NA + '</td>';
      body.appendChild(tr); return;
    }
    rows.slice(0, 50).forEach(function (r) {
      var tr = document.createElement('tr');
      cols.forEach(function (c) {
        var td = document.createElement('td');
        var val = r[c];
        if (c === 'rssi' && val !== undefined && val !== null) {
          td.textContent = Math.round(val) + ' dBm';
          td.dataset.tone = val >= -65 ? 'good' : (val >= -75 ? 'warn' : 'bad');
        } else td.textContent = v(val);
        tr.appendChild(td);
      });
      body.appendChild(tr);
    });
  }
  function fillLog(rows) {
    var body = $('#tblLog tbody') || $('#logBox'); if (!body) return;
    body.textContent = '';
    if (!rows || !rows.length) {
      var d = document.createElement('div');
      d.className = 'td-na'; d.textContent = NA; body.appendChild(d); return;
    }
    rows.slice(0, 200).forEach(function (r) {
      var el = document.createElement('div');
      el.className = 'logline';
      el.textContent = (typeof r === 'string') ? r : ((r.time || '') + ' ' + (r.msg || ''));
      body.appendChild(el);
    });
  }

  /* ---------- 6. 拉取 ---------- */
  function pull() {
    var done = false;
    var x = new XMLHttpRequest();
    x.open('GET', API + '?_=' + Date.now(), true);
    x.timeout = 4000;
    x.onreadystatechange = function () {
      if (x.readyState !== 4 || done) return;
      done = true;
      if (x.status === 200) {
        try { fill(JSON.parse(x.responseText)); }
        catch (e) { syncClock(null); applyMode(null); lastOk = false; }
      } else { syncClock(null); applyMode(null); lastOk = false; document.body.dataset.haveData = '0'; }
    };
    x.onerror = x.ontimeout = function () { if (!done) { done = true; syncClock(null); applyMode(null); document.body.dataset.haveData = '0'; } };
    try { x.send(); } catch (e) { }
  }

  /* ---------- 7. 启动 ---------- */
  function boot() {
    applyMode(null); syncClock(null);      /* 先全部置 --，不闪假值 */
    $$('[data-meter]').forEach(function (b) { paintMeter(b, null); });
    pull();
    if (timerPoll) clearInterval(timerPoll);
    timerPoll = setInterval(pull, 5000);   /* 5s 轮询，与 UBNT 观感一致 */
    if (timerTick) clearInterval(timerTick);
    timerTick = setInterval(function () {   /* 连接时长本地走秒 */
      $$('[data-uptime]').forEach(function (el) {
        var s = el.dataset.uptime;
        var ep = (s === 'link') ? (window.__ls || 0) : (s === 'peer' ? (window.__ps || 0) : bootEpoch || 0);
        if (ep) el.textContent = fmtDur(Math.floor(Date.now() / 1000) - Number(ep));
      });
    }, 1000);
  }
  if (document.readyState === 'loading') document.addEventListener('DOMContentLoaded', boot);
  else boot();
})();
