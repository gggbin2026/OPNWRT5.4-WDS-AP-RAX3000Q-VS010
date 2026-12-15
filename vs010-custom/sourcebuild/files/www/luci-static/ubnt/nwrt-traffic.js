/* R77/R139 · 网络流量 MB/s（十进制 ÷1e6，与 1 MB/s = 8 Mb/s 一致；共用一份，零依赖）
   设备端：只读端点 admin/nwrt/traffic 每 4 秒一次极轻采样（1 次 sh + 3 行）。
   浏览器端：用相邻两次累计字节差 / 时间差算速率；页面切到后台暂停、离开清除。
   ⚠ 设备端零常驻、零写入、零参数；NSS 硬件卸载报文不进 Linux 计数器，读数偏低。 */
(function(){
  var box=document.querySelector('[data-nwrt-traffic]');
  if(!box) return;
  var url=box.getAttribute('data-url')||'';
  if(!url) return;

  function el(tag,cls,text){
    var n=document.createElement(tag);
    if(cls) n.className=cls;
    if(text!==undefined) n.textContent=text;
    return n;
  }
  var hd=el('div','nw-traffic-hd');
  var title=el('b',null,box.getAttribute('data-title')||'网络流量 · 当前速率');
  var state=el('span',null,'采样中…');
  hd.appendChild(title); hd.appendChild(state);

  var grid=el('div','nw-traffic-grid');
  var cells=[
    ['big','总速率','nwTotal'],
    ['',    '↓ 下载速率','nwDown'],
    ['',    '↑ 上传速率','nwUp']
  ];
  var refs={};
  cells.forEach(function(c){
    var cell=el('div','nw-traffic-cell'+(c[0]?' '+c[0]:''));
    cell.appendChild(el('span','nw-traffic-label',c[1]));
    var v=el('strong',null,'— MB/s');
    cell.appendChild(v); refs[c[2]]=v; grid.appendChild(cell);
  });
  var note=el('div','nw-traffic-note',
    'MB/s = 兆字节/秒（十进制 10^6 B，1 MB/s = 8 Mb/s）；累计字节与内存另按 MiB（2^20 B）显示。rx≈下行 / tx≈上行，取网口字节增量；'+
    'NSS 硬件卸载的报文不进 Linux 计数器，读数可能偏低，判速以 eth0/eth1 + NSS debugfs 为准。');
  box.appendChild(hd); box.appendChild(grid); box.appendChild(note);

  function fmt(x){ return x.toFixed(2)+' MB/s'; }
  function parse(t){
    var o={};
    String(t||'').split(/[\r\n]+/).forEach(function(L){
      var i=L.indexOf('\t');
      if(i>0) o[L.slice(0,i)]=L.slice(i+1);
    });
    return o;
  }
  var prev=null, timer=null;
  var t0=parseFloat(box.getAttribute('data-ts')),
      r0=parseFloat(box.getAttribute('data-rx')),
      x0=parseFloat(box.getAttribute('data-tx'));
  if(isFinite(t0)&&t0>0&&isFinite(r0)&&isFinite(x0)) prev={ts:t0,rx:r0,tx:x0};

  /* R156 丝滑：点击/输入后 2.5s 静默窗内不采样，不抢 uhttpd 的 3 个并发槽 */
  var busyUntil=0;
  function markBusy(){ busyUntil=Date.now()+2500 }
  ['pointerdown','keydown'].forEach(function(t){
    document.addEventListener(t,markBusy,{passive:true,capture:true});
  });
  function tick(){
    if(document.hidden || Date.now()<busyUntil) return;
    fetch(url,{credentials:'same-origin',cache:'no-store'})
      .then(function(r){ if(!r.ok) throw 0; return r.text(); })
      .then(function(txt){
        var o=parse(txt), ts=parseFloat(o.ts), rx=parseFloat(o.rx), tx=parseFloat(o.tx);
        if(!isFinite(ts)||!isFinite(rx)||!isFinite(tx)) throw 0;
        if(prev){
          var dt=ts-prev.ts;
          if(dt>0.5){
            var d=Math.max(0,rx-prev.rx)/dt/1000000,
                u=Math.max(0,tx-prev.tx)/dt/1000000;
            refs.nwTotal.textContent=fmt(d+u);
            refs.nwDown.textContent=fmt(d);
            refs.nwUp.textContent=fmt(u);
            state.textContent='实时 · 每 4 秒';
          }
        }
        prev={ts:ts,rx:rx,tx:tx};
      })
      .catch(function(){ state.textContent='读数暂不可用（保持上次值）'; });
  }
  function start(){ if(!timer) timer=setInterval(tick,4000); }
  function stop(){ if(timer){ clearInterval(timer); timer=null; } }
  start(); tick();
  document.addEventListener('visibilitychange',function(){
    if(document.hidden) stop(); else { start(); tick(); }
  });
  window.addEventListener('pagehide',stop,{once:true});
})();
