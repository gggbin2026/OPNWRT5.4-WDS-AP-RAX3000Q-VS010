/* r29.20 · 无线链路摘要卡（信号值 / 估算距离 / 无线速率等）
   ★ 两页共用：/bridge/ /ap/，GAUGE 之后同序置顶（r29.65ct 独立 UBNT 界面已合并）。
   ★ 公开只读：数据全部来自现有 CGI 的 JSON（j.rf / j.stations / j.wds），
     不发新请求、不写配置、不接收任何 URL 参数；未登录也能看状态。
   🔴「桥接距离」是 RSSI + 路径损耗模型的估算，不是实测测距，卡片里必须原样标注。 */
(function(){
  var CSS=''
   +'.vlWrap{margin:14px 0 4px}'
   +'.vlCard{padding:14px;border:1px solid rgba(255,255,255,.09);border-radius:14px}'
   +'.vlRow{display:flex;flex-wrap:wrap;gap:9px;margin-bottom:10px}'
   +'.vlM{flex:1 1 170px;min-width:150px;display:flex;flex-direction:column;gap:2px;'
   +'padding:11px 17px;border-radius:999px;background:rgba(255,255,255,.045);'
   +'border:1px solid rgba(255,255,255,.075)}'
   +'.vlM i{font-style:normal;font-size:11.5px;opacity:.72}'
   +'.vlM b{font-size:19px;font-weight:650;letter-spacing:.2px;line-height:1.25}'
   +'.vlM small{font-size:11px;opacity:.62}'
   +'.vlKv{display:flex;flex-wrap:wrap;gap:6px;margin:2px 0 8px}'
   +'.vlKv span{border-radius:999px;padding:5px 12px;font-size:12px;'
   +'background:rgba(255,255,255,.05);border:1px solid rgba(255,255,255,.06)}'
   +'.vlKv span b{font-weight:650;opacity:.95}'
   +'.vlNote{font-size:11.8px;opacity:.7;line-height:1.55;border-radius:999px;'
   +'padding:7px 14px;background:rgba(234,179,8,.08);color:#f2d68a}'
   +'.vlPill{border-radius:999px;padding:3px 12px;font-size:11.5px;'
   +'background:rgba(34,197,94,.14);color:#86efac}'
   +'.vlPill.bad{background:rgba(239,68,68,.14);color:#fca5a5}'
   +'.vlPill.off{background:rgba(255,255,255,.08);color:rgba(255,255,255,.75)}';
  function css(){ if(document.getElementById('vlCss'))return;
    var s=document.createElement('style'); s.id='vlCss'; s.textContent=CSS;
    document.head.appendChild(s); }
  function $(i){return document.getElementById(i)}
  function esc(s){return String(s==null?'':s).replace(/[&<>"']/g,function(c){
    return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c]})}
  function num(v,d){v=parseInt(String(v==null?'':v).replace(/[^0-9.-]/g,''),10);
    return isNaN(v)?(d||0):v}
  function fmtRate(v){return v?(v+' Mbps'):'—'}
  function kv(a){return a.filter(function(x){return x&&x[1]!==''&&x[1]!=null})
    .map(function(x){return '<span>'+esc(x[0])+' <b>'+esc(x[1])+'</b></span>'}).join('')}
  function draw(j){
    css(); var host=$('vs010-linkcard'); if(!host)return;
    var mode=(j&&(j.mode||(j.wds&&j.wds.mode)))||'wds';
    if(mode!=='ap')mode='wds';
    /* AP 页没有 mode 字段，按路径兜底 */
    if(j&&!j.mode&&!j.wds&&/(\/ap\/|apstatus)/.test(location.pathname))mode='ap';
    var r=(j&&j.rf)||{}, w=(j&&j.wds)||{}, st=(j&&(j.stations||j.clients))||[];
    var sig='—',sigSub='—',dist='—',distSub='—',tx='—',rx='—',txSub='—',rxSub='—';
    var pills=[],note='',pill='读取中',pillCls='off';
    if(mode==='wds'){
      var has=!!r.has_signal;
      sig=has?(r.signal+' dBm'):'—';
      sigSub=has?((r.quality||'—')+' · '+num(r.quality_pct,0)+'%'):'未关联 / 驱动未上报';
      dist=has?(r.dist_text||'—'):'—';
      distSub=has?'RSSI 路径损耗估算 · 非实测':'未关联，暂无强度数据';
      tx=fmtRate(r.tx_mbps); rx=fmtRate(r.rx_mbps);
      txSub=r.tx_bitrate||'TX 协商速率未上报'; rxSub=r.rx_bitrate||'RX 协商速率未上报';
      pills=[
        ['SNR',has?(num(r.snr,0)+' dB'):'—'],
        ['底噪',(r.noise||0)+' dBm'],
        ['信号均值',has?(r.signal_avg+' dBm'):'—'],
        ['频宽 / MCS',(r.width||'—')+(r.mcs?' · '+r.mcs:'')],
        ['信道 / 频率',r.channel?(r.channel+' 信道 · '+r.freq+' MHz'):(r.freq?r.freq+' MHz':'—')],
        ['发射功率',num(r.txpower,0)+' dBm'],
        ['重传率',num(r.tx_packets,0)?(num(r.retry_pct,0)+'%'):'—'],
        ['链路预算',has?(num(r.link_budget_db,0)+' dB'):'—'],
        ['对端 MAC',r.peer||w.peer_mac||'—'],
        ['角色',w.role==='sta'?'WDS 客 · .242':(w.role==='ap'?'WDS 主 · .241':(w.role||'—'))],
        ['对端空闲',(num(r.inactive_ms,-1)>=0)?(num(r.inactive_ms,-1)+' ms'):'—']
      ];
      note=r.dist_note||'Wi-Fi 无法直接测距；此值按 RSSI + 路径损耗模型估算，室内遮挡 / 多径下误差可达数倍，仅供相对比较。调试请以 RSSI、SNR、协商速率、重传率为准。';
      pill=(w.associated===0||w.associated==='0')?'未关联':(has?'已关联 · 有信号':'读取中');
      pillCls=(w.associated===0||w.associated==='0')?'bad':(has?'':'off');
    }else{
      /* AP 模式：客户端信号 / 速率聚合（无 WDS 回程，不伪造距离） */
      var best=-999,sum=0,n=0,maxTx=0,maxRx=0;
      st.forEach(function(s){
        var d=num(s.signal,num(s.rssi,-999)); if(d>-999&&d<0){n++;sum+=d;if(d>best)best=d}
        maxTx=Math.max(maxTx,num(s.tx,0)); maxRx=Math.max(maxRx,num(s.rx,0));
      });
      sig=n?(Math.round(sum/n)+' dBm'):'—';
      sigSub=n?('客户端均值 · 最强 '+best+' dBm'):'暂无关联客户端';
      dist='—'; distSub='AP 模式无 WDS 回程，不估算距离';
      tx=maxTx?(maxTx+' Mbps'):'—'; rx=maxRx?(maxRx+' Mbps'):'—';
      txSub='客户端最高 TX 协商速率'; rxSub='客户端最高 RX 协商速率';
      pills=[
        ['关联客户端',st.length+' 台'],
        ['最强信号',n?(best+' dBm'):'—'],
        ['平均信号',n?(Math.round(sum/n)+' dBm'):'—'],
        ['工作模式','AP（普通 AP，无 WDS）'],
        ['5.8G / 2.4G','HT160 / HT40']
      ];
      note='AP 模式展示的是已连接终端的信号与协商速率；WDS 桥接模式下本卡会切换为回程链路的信号值、估算距离与 TX/RX 速率。';
      pill='AP 模式 · 终端链路'; pillCls='';
    }
    host.innerHTML='<div class="vlWrap"><div class="vlCard">'
      +'<div style="display:flex;align-items:center;gap:9px;margin-bottom:10px;flex-wrap:wrap">'
      +'<span style="font-size:13px;font-weight:650;letter-spacing:.4px">'
      +(mode==='wds'?'WDS 回程链路 · 5.8G 160MHz':'无线链路 · AP 终端')+'</span>'
      +'<span class="vlPill '+pillCls+'" id="vlPill">'+esc(pill)+'</span>'
      +'<span style="font-size:11.5px;opacity:.6">数据来自本机 CGI · 跟随页面自动刷新 · 只读</span></div>'
      +'<div class="vlRow">'
      +'<div class="vlM"><i>信号值 · RSSI</i><b id="vlSig">'+esc(sig)+'</b><small>'+esc(sigSub)+'</small></div>'
      +'<div class="vlM"><i>桥接距离（估算）</i><b id="vlDist">'+esc(dist)+'</b><small>'+esc(distSub)+'</small></div>'
      +'<div class="vlM"><i>TX 无线速率</i><b id="vlTx">'+esc(tx)+'</b><small>'+esc(txSub)+'</small></div>'
      +'<div class="vlM"><i>RX 无线速率</i><b id="vlRx">'+esc(rx)+'</b><small>'+esc(rxSub)+'</small></div>'
      +'</div><div class="vlKv" id="vlKv">'+kv(pills)+'</div>'
      +'<div class="vlNote" id="vlNote">'+esc(note)+'</div></div></div>';
  }
  window.vs010LinkCard=draw;
})();
