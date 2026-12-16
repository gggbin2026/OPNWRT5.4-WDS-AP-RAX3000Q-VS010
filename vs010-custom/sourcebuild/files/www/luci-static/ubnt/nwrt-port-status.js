/* R126/R140/R141/R145 · LuCI 状态总览「端口状态」→ 自研网口面板
   · R145 用户点名：上游那几个 ifacebox 网卡卡只写「已连接」，没有 1G/100M 速率，
     「换成别的」。本版把「端口状态 / Port status」整块容器替换为自研网格面板：
     每口必显 端口名 / 已连接(恒绿) / 实际协商速率(1G·100M + 双工，<1G 红) / 上下行字节。
   · 纯前端 DOM 替换、零依赖、零定时器、零常驻、不改 ucode *.ut、不写 UCI；
     真值仍来自 /cgi-bin/nwrt-state?light=1 的 port_detail（name=carrier:speed:duplex:rx:tx，
     内核从 PHY 读的协商真值；-1/非数字留空，绝不推测）。
   · NSS 硬件卸载报文不进 Linux 计数器，▲▼ 字节只是参考，判速以 eth0/eth1 + NSS debugfs 为准。 */
(function(){
  function qa(s,r){ return Array.prototype.slice.call((r||document).querySelectorAll(s)); }
  function parse(t){
    var o={}; String(t||'').split(/[\r\n]+/).forEach(function(L){
      var i=L.indexOf('\t'); if(i>0) o[L.slice(0,i)]=L.slice(i+1);
    }); return o;
  }
  /* R139 · 累计字节按二进制 MiB/KiB（与 human() / LuCI / meminfo 同口径） */
  function human(n){
    n=Number(n)||0;
    if(n>=1048576) return (n/1048576).toFixed(1)+' MiB';
    if(n>=1024) return (n/1024).toFixed(1)+' KiB';
    return n+' B';
  }
  /* R145 · 找到「端口状态 / Port status」区容器，整块替换（不是往旧卡里追加小字） */
  function host(){
    var hs=qa('h1,h2,h3,h4,legend,.cbi-section-title,.panel-title,.section-title');
    for(var i=0;i<hs.length;i++){
      if(!/端口状态|Port\s*status/i.test(hs[i].textContent||'')) continue;
      var b=hs[i].parentElement||hs[i];
      var cands=qa('.ifacebox,.cbi-section,.panel,.card,[id*="port"],[class*="port-status"]',b)
        .filter(function(c){return c!==b;});
      if(!cands.length){ var nx=hs[i].nextElementSibling; if(nx) cands=qa('div',nx).slice(0,1); }
      if(cands.length) return cands[0];
      return b;
    }
    var all=qa('[id*="port"],[class*="port-status"],[class*="portstatus"],.ifacebox');
    if(all.length) return all[0];
    /* 自研页已有 .nw-ports / 「网口状态」段 → 不重复建面板（零重绘、丝滑） */
    if(document.querySelector('.nw-ports,.nw-port-panel')) return null;
    var own=null;
    qa('h1,h2,h3,h4,legend').forEach(function(x){
      if(/网口状态|端口状态/i.test(x.textContent||'')) own=x;
    });
    if(own) return null;
    /* R149 · 5.4 LuCI 原生状态总览没有「端口状态」标题（WDS 界面网口信息丢失）：
       在 #maincontent 内自建一个带标题的深色容器，不依赖上游模板、不改 ucode *.ut。 */
    var mc=document.getElementById('maincontent')||document.querySelector('.main-right')||document.body;
    var box=document.createElement('div');
    box.className='cbi-section nw-port-section';
    box.style.cssText='margin:14px 0;padding:12px 16px;border-radius:12px';
    var h=document.createElement('h3'); h.textContent='端口状态';
    h.style.cssText='margin:0 0 6px;font-size:15px';
    box.appendChild(h);
    /* 插到「已分配的 DHCPv6 租约」之前（图26 首块），否则追加到主区开头 */
    var anchor=null;
    qa('h1,h2,h3,h4,legend').forEach(function(x){
      if(!anchor && /DHCPv6|租约|无线|Wireless/i.test(x.textContent||'')) anchor=x.parentElement||x;
    });
    if(anchor && anchor.parentNode===mc) mc.insertBefore(box,anchor);
    else if(mc.firstChild) mc.insertBefore(box,mc.firstChild);
    else mc.appendChild(box);
    return box;
  }
  /* R139/R140/R141 · 三态 + 实际速率；R141 起整行恒绿，红色只给速率片段 */
  function label(d){
    if(d.c!=='1' && d.c!=='0') return {cls:'nw-port-down',txt:'状态不可测',rate:'',slow:false};
    if(d.c!=='1') return {cls:'nw-port-down',txt:'未连接',rate:'',slow:false};
    var n=Number(d.sp)||0, s='', du=(d.du==='full')?' 全双工':((d.du==='half')?' 半双工':'');
    if(n>0 && d.sp!=='-1') s=(n>=1000?(n/1000)+'G':n+'M');
    return {cls:'nw-port-state',txt:'已连接',
            rate:s?(s+du):'速率不可测',
            slow:(n>0 && n<1000)};
  }
  /* 面板样式自包含：状态总览加载 ubnt 主题 CSS 也能独立成块，不依赖皮段追加 */
  function css(){
    if(document.getElementById('nwPortPanelCss')) return;
    var s=document.createElement('style'); s.id='nwPortPanelCss';
    s.textContent='.nw-port-panel{display:grid;grid-template-columns:repeat(auto-fit,minmax(190px,1fr));'
      +'gap:10px;box-sizing:border-box;width:100%;margin:8px 0 0}'
      +'.nw-port-card{background:#132c4c;border:1px solid #27456e;border-radius:10px;'
      +'padding:11px 13px;box-sizing:border-box;min-width:0}'
      +'.nw-port-card .nw-port-name{font-size:14px;font-weight:700;color:#eaf3ff;line-height:1.6}'
      +'.nw-port-card .nw-port-state{color:#3ddc97;font-size:12.5px;line-height:1.6}'
      +'.nw-port-card .nw-port-down{color:#93a7c4;font-size:12.5px;line-height:1.6}'
      +'.nw-port-card .nw-port-rate{font-size:15px;font-weight:700;color:#cfe3ff;line-height:1.6}'
      +'.nw-port-card .nw-port-slow{color:#ff7b7b;font-weight:700}'
      +'.nw-port-card .nw-port-bytes{font-size:11.5px;color:#93a7c4;line-height:1.6}'
      +'.nw-port-slow-note{font-size:11.5px;color:#ffc46b;line-height:1.6;margin-top:4px}'
      +'.nw-port-slow-alert{margin-top:10px;padding:9px 12px;border-radius:8px;'
      +'background:#132c4c;border:1px solid #27456e;color:#ffc46b;font-size:12.5px;line-height:1.6}';
    document.head.appendChild(s);
  }
  function es(s){return String(s==null?'':s).replace(/[&<>"]/g,function(c){
    return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;'}[c];});}
  function paint(o){
    var H=host(); if(!H) return;
    var det=String(o.port_detail||'').split(';'), byname={}, order=[];
    det.forEach(function(x){
      if(!x) return; var kv=x.split('='), a=(kv[1]||'').split(':');
      byname[kv[0]]={c:a[0]||'0',sp:a[1]||'',du:a[2]||'',rx:a[3]||'0',tx:a[4]||'0'};
      order.push(kv[0]);
    });
    if(!order.length) return;
    css();
    var panel=document.createElement('div'); panel.className='nw-port-panel';
    var slowList=[];
    order.forEach(function(name){
      var d=byname[name]; if(!d) return;
      var st=label(d);
      var card=document.createElement('div'); card.className='nw-port-card';
      var nm=document.createElement('div'); nm.className='nw-port-name'; nm.textContent=name;
      var el=document.createElement('div');
      el.className=st.cls;
      el.innerHTML=es(st.txt)+(st.rate
        ? ' · <span class="nw-port-rate"><span'+(st.slow?' class="nw-port-slow"':'')+'>'+es(st.rate)+'</span></span>' : '');
      var bt=document.createElement('div'); bt.className='nw-port-bytes';
      bt.textContent='▲ '+human(d.rx)+' / ▼ '+human(d.tx);
      card.appendChild(nm); card.appendChild(el); card.appendChild(bt);
      if(st.slow){
        slowList.push(name+' '+st.rate);
        var nt=document.createElement('div');
        nt.className='nw-port-slow-note';
        nt.textContent='⚠ 低于 1G 提示：'+name+' 实际速率 '+st.rate+'（已连接保持绿色）';
        card.appendChild(nt);
      }
      panel.appendChild(card);
    });
    // R145 · 整块替换上游 ifacebox：旧卡不再占位，不会出现「只有已连接、没有速率」
    if(H.classList && H.classList.contains('nw-port-section')){
      /* 自建容器：只清 h3 之后的节点，保留「端口状态」标题 */
      qa('*',H).forEach(function(c){ if(c!==H && c.tagName!=='H3' && c.parentNode===H) H.removeChild(c); });
    } else {
      while(H.firstChild) H.removeChild(H.firstChild);
    }
    H.appendChild(panel);
    // R141 · 三界面之一：状态总览整页提示条（有降速口逐口列出，无则常态口径提示）
    var old=document.getElementById('nwPortSlowAlert');
    if(old && old.parentNode) old.parentNode.removeChild(old);
    var al=document.createElement('div');
    al.id='nwPortSlowAlert'; al.className='nw-port-slow-alert';
    al.textContent=slowList.length
      ? '⚠ 低于 1G 提示：'+slowList.join('、')+' 协商速率低于 1G（已连接状态恒绿）；三界面都会提示'
      : '当前无低于 1G 的已连接口 · 低于 1G 会标红并提示，已连接恒绿';
    (H.parentNode||document.body).appendChild(al);
  }
  function boot(){
    /* R149 · 5.4 QSDK 端点名是 vs010-state（R148 错沿用 6.18 的 nwrt-state →
       面板永远 fetch 失败 = WDS 界面没有网口信息）。带回退，兼容两套命名。 */
    var eps=['/cgi-bin/vs010-state?light=1','/cgi-bin/nwrt-state?light=1'];
    (function next(i){
      if(i>=eps.length) return;            /* 端点全不可用：保持上游原样，不伪造 */
      fetch(eps[i],{credentials:'same-origin',cache:'no-store'})
        .then(function(r){ if(!r.ok) throw 0; return r.text(); })
        .then(function(t){ if(!/port_detail/.test(t)) throw 0; paint(parse(t)); })
        .catch(function(){ next(i+1); });
    })(0);
  }
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',boot,{once:true});
  else boot();
})();
