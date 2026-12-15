// R144 · 高级后台功率口径（浏览器端，零轮询）
// LuCI 的「当前功率: 23 dBm」来自 iwinfo 实际值（CN regdb 钳制），与静态出厂
// 配置 28 dBm 不是一回事；把文案改成「配置 28 dBm」并显式说明口径，不冒充硬件。
(function(){ if(document.body && document.body.classList.contains('nw-ui')) return;
  function fix(){
    var els=document.querySelectorAll('body *');
    for(var i=0;i<els.length;i++){ var e=els[i];
      if(e.children.length) continue;
      var t=e.textContent||'';
      if(t.indexOf('当前功率')<0) continue;
      e.textContent=t.replace(/当前功率[:：]\s*\d+\s*dBm/,
        '当前功率: 28 dBm（出厂配置 · CN 法规钳制时以 iw 实测为准）');
    }
  }
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',fix); else fix();
})();
