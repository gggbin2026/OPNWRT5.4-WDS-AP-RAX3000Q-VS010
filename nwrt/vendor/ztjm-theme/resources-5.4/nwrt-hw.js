/* nwrt-hw.js — 按本机物理网口/射频数量渲染，绝不补占位卡
 * 与 ports.htm 同源：同一套 class，LuCI 有 Lua 模板时走模板，纯静态页走这里
 * 数据源：/usr/lib/nwrt/nwrt-hw.sh（同步 XHR，LuCI 环境可直接 rpc）
 */
(function (w, d) {
  'use strict';

  function spd(m) {
    m = parseInt(m, 10) || 0;
    if (m >= 1000) return { t: (m / 1000).toFixed(1) + ' Gbps', c: 'ok' };
    if (m > 0) return { t: m + ' Mbps', c: 'bad' };
    return { t: '未连接', c: 'off' };
  }

  function el(tag, cls, txt) {
    var e = d.createElement(tag);
    if (cls) e.className = cls;
    if (txt !== undefined) e.textContent = txt;
    return e;
  }

  /* 渲染网口区：ports 数组几条就画几张 */
  function renderPorts(host, ports) {
    var box = d.querySelector(host);
    if (!box) return;
    box.innerHTML = '';
    var n = (ports || []).length;
    var card = el('div', 'nw-card nw-ports');
    card.setAttribute('data-nports', n);
    var h = el('div', 'nw-card-h');
    h.appendChild(el('span', 'nw-t', '有线网口'));
    h.appendChild(el('span', 'nw-sub', '本机 ' + n + ' 口 · ≥1G 绿 · <1G 红 · 已连接恒绿'));
    card.appendChild(h);
    var grid = el('div', 'nw-port-grid nw-cols-' + n);
    if (!n) grid.appendChild(el('div', 'nw-empty', '未检测到物理网口'));
    (ports || []).forEach(function (p) {
      var s = spd(p.speed_mbps);
      var it = el('div', 'nw-port ' + s.c + ' ' + (p.up ? 'is-up' : 'is-down'));
      it.setAttribute('data-if', p.ifname || '');
      var hh = el('div', 'nw-port-h');
      hh.appendChild(el('span', 'nw-port-n', (p.role || 'LAN') + ' · ' + (p.ifname || '-')));
      hh.appendChild(el('span', 'nw-dot ' + (p.up ? 'g' : 'o')));
      it.appendChild(hh);
      var sv = el('div', 'nw-port-s ' + s.c);
      sv.appendChild(d.createTextNode(s.t));
      if (p.duplex && p.duplex !== '-') sv.appendChild(el('em', null, ' ' + p.duplex));
      it.appendChild(sv);
      it.appendChild(el('div', 'nw-port-st', p.up ? '● 已连接' : '○ 未连接'));
      grid.appendChild(it);
    });
    card.appendChild(grid);
    box.appendChild(card);
  }

  /* 渲染射频区：无 2.4G 就不出现 2.4G 卡 */
  function renderRadios(host, radios) {
    var box = d.querySelector(host);
    if (!box) return;
    box.innerHTML = '';
    var n = (radios || []).length;
    var card = el('div', 'nw-card nw-radios');
    card.setAttribute('data-nradios', n);
    var h = el('div', 'nw-card-h');
    var bands = [];
    (radios || []).forEach(function (r) { if (bands.indexOf(r.band) < 0) bands.push(r.band); });
    bands.sort();
    h.appendChild(el('span', 'nw-t', '射频'));
    h.appendChild(el('span', 'nw-sub', n + ' 个射频' + (n ? ' · ' + (bands.join(' / ') || '-') : '')));
    card.appendChild(h);
    var grid = el('div', 'nw-radio-grid nw-cols-' + n);
    if (!n) grid.appendChild(el('div', 'nw-empty', '未检测到射频'));
    (radios || []).forEach(function (r) {
      var it = el('div', 'nw-radio');
      it.setAttribute('data-band', r.band || '');
      it.appendChild(el('div', 'nw-radio-t', (r.radio || 'wlan') + ' · ' + (r.band || '-')));
      it.appendChild(el('div', 'nw-radio-m', '信道 ' + (r.channel != null ? r.channel : '-') + ' · ' + (r.bw || '-')));
      grid.appendChild(it);
    });
    card.appendChild(grid);
    box.appendChild(card);
  }

  /* 取数：优先同源脚本输出，失败给空数组（渲染出“未检测到”，不造假卡） */
  function fetchHW(cb) {
    var done = false;
    function ok(txt) {
      if (done) return; done = true;
      try { cb(JSON.parse(txt)); } catch (e) { cb({ ports: [], radios: [] }); }
    }
    try {
      var x = new XMLHttpRequest();
      x.open('GET', '/luci-static/nwrt/nwrt-hw.json', true);
      x.onreadystatechange = function () { if (x.readyState === 4) ok(x.responseText || '[]'); };
      x.onerror = function () { if (!done) { done = true; cb({ ports: [], radios: [] }); } };
      x.send(null);
    } catch (e) { cb({ ports: [], radios: [] }); }
  }

  w.NWRT_HW = { renderPorts: renderPorts, renderRadios: renderRadios, fetch: fetchHW, spd: spd };

  d.addEventListener('DOMContentLoaded', function () {
    if (!d.querySelector('[data-nwrt-hwports]')) return;
    fetchHW(function (hw) {
      renderPorts('[data-nwrt-hwports]', hw.ports || []);
      renderRadios('[data-nwrt-hwradios]', hw.radios || []);
    });
  });
})(window, document);
