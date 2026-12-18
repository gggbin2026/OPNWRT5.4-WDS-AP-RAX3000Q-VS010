/* R186 WDS/AP 页交互：时钟、深浅、Ping 手动启停、滚动表 */
(function (w, d) {
	'use strict';
	var LS_THEME = 'nwrt-theme', LS_PING = 'nwrt-ping-target';
	var timer = null, pingTimer = null, pingOn = false;

	function $(s, r) { return (r || d).querySelector(s); }
	function $$(s, r) { return Array.prototype.slice.call((r || d).querySelectorAll(s)); }

	/* 时钟：每秒走 */
	function tickClock() {
		var el = $('#nwClock'); if (!el) return;
		var p = function (n) { return (n < 10 ? '0' : '') + n; };
		var t = new Date();
		el.textContent = t.getFullYear() + '-' + p(t.getMonth() + 1) + '-' + p(t.getDate()) +
			' ' + p(t.getHours()) + ':' + p(t.getMinutes()) + ':' + p(t.getSeconds());
	}

	/* 深浅切换：整页换肤，图标同一份 SVG 通用 */
	function applyTheme(t) {
		d.documentElement.setAttribute('data-nwrt-theme', t);
		var b = $('#btnTheme'); if (b) b.textContent = (t === 'light') ? '☀' : '☾';
		try { localStorage.setItem(LS_THEME, t); } catch (e) {}
	}
	function toggleTheme() {
		var cur = d.documentElement.getAttribute('data-nwrt-theme') || 'dark';
		applyTheme(cur === 'dark' ? 'light' : 'dark');
	}

	/* Ping 控制：目标 IP 可改，手动开始/停止，结果可上下滚动 */
	function pingRow(time, ip, ms, ok) {
		var tb = $('#pingBody'); if (!tb) return;
		var tr = d.createElement('tr');
		var cls = (ms === '超时' || ms === '-') ? 'bad' : 'ok';
		tr.innerHTML = '<td>' + time + '</td><td class="mono">' + ip + '</td>' +
			'<td class="' + cls + '">' + ms + '</td><td class="' + cls + '">' + (ok || '') + '</td>';
		tb.insertBefore(tr, tb.firstChild);
		while (tb.children.length > 200) tb.removeChild(tb.lastChild);
	}
	function pingOnce() {
		var ipEl = $('#pingIp'); if (!ipEl) return;
		var ip = (ipEl.value || '').trim(); if (!ip) return;
		var who = $('#pingWho'); if (who) who.textContent = '对端 ' + ip;
		try { localStorage.setItem(LS_PING, ip); } catch (e) {}
		var t0 = Date.now(), p = new Image();
		var done = false;
		var fin = function (ok, ms) {
			if (done) return; done = true;
			var ts = new Date(), hh = function (n) { return (n < 10 ? '0' : '') + n; };
			pingRow(hh(ts.getHours()) + ':' + hh(ts.getMinutes()) + ':' + hh(ts.getSeconds()),
				ip, ok ? (ms + ' ms') : '超时', ok ? '可达' : '不可达');
		};
		p.onload = function () { fin(true, Date.now() - t0); };
		p.onerror = function () {
			/* 浏览器侧无法真发 ICMP：交给后端 cgi 时这里会拿到真实值 */
			fin(false, '-');
		};
		p.src = '/cgi-bin/nwrt-ping?ip=' + encodeURIComponent(ip) + '&t=' + t0;
		setTimeout(function () { fin(false, '-'); }, 3000);
	}
	function pingStart() {
		if (pingOn) return;
		pingOn = true;
		var st = $('#pingSt'); if (st) { st.textContent = '运行中'; st.className = 'pingst on'; }
		pingOnce();
		pingTimer = setInterval(pingOnce, 2000);
	}
	function pingStop() {
		pingOn = false;
		if (pingTimer) { clearInterval(pingTimer); pingTimer = null; }
		var st = $('#pingSt'); if (st) { st.textContent = '已停止'; st.className = 'pingst'; }
	}

	function initPage(mode) {
		var saved;
		try { saved = localStorage.getItem(LS_THEME); } catch (e) {}
		applyTheme(saved || (w.matchMedia && w.matchMedia('(prefers-color-scheme: light)').matches ? 'light' : 'dark'));
		tickClock();
		if (timer) clearInterval(timer);
		timer = setInterval(tickClock, 1000);

		var tb = $('#btnTheme'); if (tb) tb.addEventListener('click', toggleTheme);

		if (mode === 'wds') {
			var ip = $('#pingIp');
			if (ip) {
				var t; try { t = localStorage.getItem(LS_PING); } catch (e) {}
				if (t) ip.value = t;
			}
			var s = $('#pingStart'), x = $('#pingStop'), c = $('#pingClear');
			if (s) s.addEventListener('click', pingStart);
			if (x) x.addEventListener('click', pingStop);
			if (c) c.addEventListener('click', function () { var b = $('#pingBody'); if (b) b.innerHTML = ''; });
			/* 模式切换：主<->客 */
			$$('#modeSeg span').forEach(function (sp) {
				sp.addEventListener('click', function () {
					var go = sp.getAttribute('data-go');
					if (go) w.location.href = go;
				});
			});
		}
	}
	w.NWRT = w.NWRT || {};
	w.NWRT.initPage = initPage;
	w.NWRT.pingStart = pingStart; w.NWRT.pingStop = pingStop;
})(window, document);

/* WDS 主/客 切换: 点胶囊 -> 确认 -> 调 CGI 写后台 -> 刷新 */
(function(){
  function bind(){
    var btns=document.querySelectorAll('.rolebtn[data-role]');
    if(!btns.length) return;
    btns.forEach(function(b){
      b.addEventListener('click',function(){
        var role=b.getAttribute('data-role');
        var label=role==='main'?'WDS 主 AP（根桥）':'WDS 客户端（上行 STA）';
        var ok=window.confirm('确认把本机切换为 '+label+' ?\n切换会重启无线，当前连接将短暂中断。');
        if(!ok) return;
        b.style.opacity=.5;
        fetch('/cgi-bin/nwrt-mode?act=set&role='+encodeURIComponent(role),{credentials:'same-origin'})
          .then(function(r){return r.json();})
          .then(function(j){
            if(j && j.ok){ alert('已提交，正在重启无线生效…'); location.reload(); }
            else { alert('切换失败：'+((j&&j.err)||'未知')); b.style.opacity=1; }
          })
          .catch(function(e){ alert('请求失败：'+e); b.style.opacity=1; });
      });
    });
  }
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',bind); else bind();
})();
