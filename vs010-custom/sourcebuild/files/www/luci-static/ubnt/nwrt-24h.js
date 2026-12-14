/*
 * R103-24H / R136 · 唯一 24 小时制与完整时区名真值源（6.18 ucode LuCI 适配）
 * ---------------------------------------------------------------------------
 * 历史：R98 用 sed 往含 </head> 的模板注入内联 24h JS；R109 起
 *   NO_UCODE_TEMPLATE_INJECT 生效，6.18 的 header.ut 一律不注入 →
 *   原生后台仍是 12 小时制（AM/PM），nwrt-entry-check 的 24h 断言也找不到标记。
 * 本文件：独立静态资源，由 S18 luci-fix / S99 nwrt-entry-guard 只向
 *   *.htm 与自研 index.html 挂 <script src>，绝不改任何 *.ut。
 *   · 把页面文本中的 h:mm:ss AM/PM 转成 HH:MM:SS（24h）
 *   · 把 GMT+8 / UTC+8 显示补成 Asia/Shanghai (UTC+08:00) 完整时区名
 *   · MutationObserver 只做轻量文本替换，零定时器、零轮询、零常驻进程
 * 只读 DOM，不写 UCI、不发请求、不改配置。
 */
(function () {
  'use strict';
  var TZFULL = 'Asia/Shanghai (UTC+08:00)';
  function fixText(s) {
    var v = s;
    v = v.replace(/(\d{1,2}):(\d{2})(?::(\d{2}))?\s*([AaPp])\.?[Mm]\.?/g,
      function (m, h, mi, se, ap) {
        h = +h;
        if (/p/i.test(ap) && h < 12) h += 12;
        if (/a/i.test(ap) && h === 12) h = 0;
        return (h < 10 ? '0' : '') + h + ':' + mi + (se ? ':' + se : '');
      });
    v = v.replace(/\bGMT\+8\b|\bUTC\+8\b|\bGMT\+08:00\b/g, TZFULL);
    return v;
  }
  function walk(n) {
    if (n.nodeType === 3) {
      var v = n.nodeValue, r = fixText(v);
      if (r !== v) n.nodeValue = r;
      return;
    }
    if (n.nodeType !== 1) return;
    if (n.tagName === 'SCRIPT' || n.tagName === 'STYLE' || n.isContentEditable) return;
    for (var i = 0, c = n.childNodes; i < c.length; i++) walk(c[i]);
  }
  function go() { if (document.body) walk(document.body); }
  if (document.readyState !== 'loading') go();
  else document.addEventListener('DOMContentLoaded', go);
  if (window.MutationObserver) {
    new MutationObserver(function (recs) {
      for (var i = 0; i < recs.length; i++) {
        var r = recs[i];
        if (r.type === 'characterData') walk(r.target);
        else if (r.addedNodes) for (var j = 0; j < r.addedNodes.length; j++) walk(r.addedNodes[j]);
      }
    }).observe(document.documentElement, {childList:true, subtree:true, characterData:true});
  }
  window.NWRT_24H = true;
})();
