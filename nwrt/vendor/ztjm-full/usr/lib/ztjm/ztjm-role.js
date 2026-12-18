/* ztjm-role 按钮接线 —— 防御式：任何异常都不外抛，绝不带崩主题页面
 * 用法：HTML 里加属性即可，不用写 JS
 *   <button data-ztjm-role="master">WDS 主模式</button>
 *   <button data-ztjm-role="client">WDS 客户端</button>
 *   <button data-ztjm-role="ap">AP 接入点</button>
 *   <a data-ztjm-goto="admin">系统后台</a>
 *   <a data-ztjm-goto="wds">WDS 界面</a>
 *   <a data-ztjm-goto="ap">AP 界面</a>
 *   <button data-ztjm-confirm>确认连接正常</button>
 *   <script src="/luci-static/ztjm/js/ztjm-role.js"></script>
 */
(function () {
	'use strict';
	if (window.__ztjmRoleWired) return;      // 防重复加载
	window.__ztjmRoleWired = true;

	var API_ROLE = '/cgi-bin/ztjm-role';
	var UBUS = '/ubus';
	var PAGES = { admin: '/cgi-bin/luci/admin/ztjm/role', wds: '/cgi-bin/luci/admin/ztjm/wds', ap: '/cgi-bin/luci/admin/ztjm/ap' };

	/* 客户端网段提示文案 —— IP 变了不提示就会失联 */
	var TIP_CLIENT = '切换到 WDS 客户端后，本机 IP 将变为 172.10.10.242/22。\n\n'
		+ '你的电脑必须手动设置同网段地址才能继续访问：\n'
		+ '  IP：172.10.10.10 ~ 172.10.10.250\n'
		+ '  掩码：255.255.252.0\n'
		+ '  网关：172.10.10.241\n\n'
		+ '然后用 http://172.10.10.242 访问本页。\n'
		+ '无线会断开重连约 1~2 分钟（WDS 正常现象）。\n\n'
		+ '切换后有 30 秒确认窗口，未确认会自动回滚。确定切换？';
	var TIP_MASTER = '切换到 WDS 主模式后，本机 IP 为 172.10.10.241/22。\n电脑请设 172.10.10.10~250、掩码 255.255.252.0、网关 172.10.10.241。\n无线会重连 1~2 分钟。确定切换？';
	var TIP_AP = '切换到 AP 模式后，本机 IP 为 172.10.10.241/22，双频 SSID 开启。\n若有上层 DHCP，本机会自动取址，也可手动改。确定切换？';

	function safe(fn) { try { return fn(); } catch (e) { return undefined; } }

	function toast(msg, isErr) {
		return safe(function () {
			var d = document.createElement('div');
			d.textContent = msg;
			d.style.cssText = 'position:fixed;left:50%;top:24px;transform:translateX(-50%);z-index:99999;'
				+ 'padding:10px 18px;border-radius:4px;font-size:13px;max-width:86%;line-height:1.6;'
				+ 'background:' + (isErr ? '#a4262c' : '#2d7d46') + ';color:#fff;box-shadow:0 3px 10px rgba(0,0,0,.35)';
			document.body.appendChild(d);
			setTimeout(function () { safe(function () { d.remove(); }); }, isErr ? 6000 : 3200);
		});
	}

	/* ubus 优先，失败走 CGI 兜底（不依赖 ACL） */
	function callRole(mode, cb) {
		var done = false;
		function fin(r) { if (!done) { done = true; cb(r); } }
		safe(function () {
			var x = new XMLHttpRequest();
			x.open('POST', UBUS, true);
			x.setRequestHeader('Content-Type', 'application/json');
			x.timeout = 8000;
			x.onreadystatechange = function () {
				if (x.readyState !== 4) return;
				if (x.status === 200) {
					try { fin(JSON.parse(x.responseText)); } catch (e) { fin(null); }
				} else { fin(null); }
			};
			x.onerror = function () { fin(null); };
			x.send(JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'call',
				params: ['ztjm', 'role', { mode: mode }] }));
		});
		setTimeout(function () {
			if (done) return;
			safe(function () {
				var y = new XMLHttpRequest();
				y.open('GET', API_ROLE + '?mode=' + encodeURIComponent(mode), true);
				y.timeout = 10000;
				y.onreadystatechange = function () {
					if (y.readyState !== 4) return;
					try { fin(JSON.parse(y.responseText)); } catch (e) { fin({ ok: y.status === 200, fallback: true }); }
				};
				y.onerror = function () { fin({ ok: false, err: 'network' }); };
				y.send(null);
			});
		}, 1200);
	}

	function confirmNow() {
		safe(function () {
			var x = new XMLHttpRequest();
			x.open('POST', UBUS, true);
			x.setRequestHeader('Content-Type', 'application/json');
			x.send(JSON.stringify({ jsonrpc: '2.0', id: 1, method: 'call', params: ['ztjm', 'confirm', {}] }));
		});
		safe(function () {
			var y = new XMLHttpRequest();
			y.open('GET', API_ROLE + '?confirm=1', true);
			y.send(null);
		});
		toast('已确认，回滚已解除');
	}

	function wire() {
		safe(function () {
			var i, els = document.querySelectorAll('[data-ztjm-role]');
			for (i = 0; i < els.length; i++) {
				els[i].addEventListener('click', function (ev) {
					ev.preventDefault();
					var m = this.getAttribute('data-ztjm-role');
					var tip = m === 'client' ? TIP_CLIENT : (m === 'master' ? TIP_MASTER : (m === 'ap' ? TIP_AP : '确定切换模式？'));
					if (!safe(function () { return window.confirm(tip); })) return;
					toast('正在切换，请稍候…');
					callRole(m, function (r) {
						if (r && (r.ok === true || r.result)) {
							toast('切换成功，请在 30 秒内点“确认连接正常”');
							setTimeout(function () { safe(function () { location.reload(); }); }, 2500);
						} else {
							toast('切换失败：请检查 rpcd/ACL，或改用命令行 ztjm-role ' + m, true);
						}
					});
				});
			}
		});
		safe(function () {
			var i, els = document.querySelectorAll('[data-ztjm-goto]');
			for (i = 0; i < els.length; i++) {
				els[i].addEventListener('click', function (ev) {
					ev.preventDefault();
					var p = PAGES[this.getAttribute('data-ztjm-goto')];
					if (p) safe(function () { location.href = p; });
				});
			}
		});
		safe(function () {
			var i, els = document.querySelectorAll('[data-ztjm-confirm]');
			for (i = 0; i < els.length; i++) {
				els[i].addEventListener('click', function (ev) { ev.preventDefault(); confirmNow(); });
			}
		});
	}

	if (document.readyState === 'loading') {
		document.addEventListener('DOMContentLoaded', function () { safe(wire); });
	} else { safe(wire); }
})();
