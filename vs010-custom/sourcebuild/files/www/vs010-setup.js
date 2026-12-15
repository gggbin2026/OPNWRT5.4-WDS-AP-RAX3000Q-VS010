/* r27 常用设置控制台：网桥页 / AP 页 / LuCI「常用设置」页共用。
   写入与维护端点都在 LuCI admin 树下（sysauth 保护）；未登录只读、操作锁定。
   目标：常用设置全部在这两个界面完成，高深操作才回 LuCI 原生界面。 */
(function(){
  var BASE='/cgi-bin/luci/admin/status/vs010_setup';
  /* file:// 离线演示 / 反代场景 location.host 可能为空，兜底用默认管理地址 */
  var HOST=location.host||'172.10.10.241';
  var K=['mode','role','ap_ssid','ap_key','ap2_ssid','ap2_key','ap5_ssid','ap5_key',
         'wds_ssid','wds_key','peer_ssid','peer_key','peer_bssid',
         'ch5g','ch24g','htmode','ht24','txpower','wmm','mumimo','weak_rssi','weak_timeout',
         'mgmt_ip','mgmt_mask','mgmt_proto','hostname','ntp_server','ntp_interval','theme'];
  var D={ap_ssid:'AP',ap_key:'AP123456',wds_ssid:'WDS-Z',wds_key:'WDS123456',
         ch5g:'auto',ch24g:'auto',htmode:'HT160',ht24:'HT40',txpower:'28',wmm:'1',mumimo:'1',
         weak_rssi:'-70',weak_timeout:'10',mgmt_mask:'255.255.252.0',
         ntp_server:'172.10.10.254',ntp_interval:'300',theme:'ubnt'};
  var box=document.getElementById('vs010-setup'); if(!box) return;
  var PAGE=box.getAttribute('data-mode')||'auto';
  var MODE='wds', ROLE='ap', AUTH=false, ST={}, SCAN=[], SYS={};

  var CSS='<style>'
   +'.vsf *{box-sizing:border-box}.vsf{font-size:13.5px;line-height:1.6;max-width:960px}'
   +'.vsf .nav{display:flex;gap:6px;flex-wrap:wrap;margin:6px 0 14px;padding:8px;border-radius:999px;'
     +'background:linear-gradient(90deg,#2f7bff,#4b8dff);box-shadow:0 2px 10px rgba(0,0,0,.18)}'
   +'.vsf .nav a{color:#fff;text-decoration:none;padding:5px 12px;border-radius:999px;font-size:12.5px;'
     +'background:rgba(255,255,255,.14);white-space:nowrap}'
   +'.vsf .nav a:hover{background:rgba(255,255,255,.3)}'
   +'.vsf .nav .sp{flex:1}'
   +'.vsf h3{margin:0 0 8px;font-size:14.5px;display:flex;align-items:center;gap:8px}'
   +'.vsf h3 em{font-style:normal;font-size:11px;font-weight:500;opacity:.6}'
   +'.vsf .sec{border:1px solid #22334b;border-radius:9px;padding:12px 14px;margin:10px 0;'
     +'background:#132033;box-shadow:0 1px 3px rgba(0,0,0,.05)}'
   +'.vsf .row{display:flex;flex-wrap:wrap;gap:10px 16px;margin:8px 0;align-items:flex-end}'
   +'.vsf label.f{display:flex;flex-direction:column;gap:4px;min-width:185px;flex:1}'
   +'.vsf label.f>span{font-weight:600}'
   +'.vsf label.f i{font-style:normal;opacity:.7;font-size:11.5px}'
   +'.vsf input[type=text],.vsf input[type=password],.vsf select{'
     +'padding:7px 9px;border:1px solid #22334b;border-radius:999px;font-size:13.5px;background:#17273c;color:#e8eef7;width:100%}'
   +'.vsf input:disabled,.vsf select:disabled{background:#17273c;color:#8fa3bd}'
   +'.vsf .sw{display:flex;flex:1 1 420px;width:100%;max-width:560px;'
     +'flex-wrap:wrap;align-items:center;gap:6px 14px;margin:2px 0 4px;'
     +'font-weight:700;color:#e8eef7}'
   +'.vsf .sw>label{display:block;flex:1 1 100%;width:100%;min-width:0;margin:0;cursor:pointer}'
   +'.vsf .sw input{position:absolute;width:1px;height:1px;opacity:0;pointer-events:none}'
   +'.vsf .tr{display:flex;position:relative;width:100%;height:42px;border-radius:999px;'
     +'overflow:hidden;cursor:pointer;vertical-align:middle;'
     +'background:linear-gradient(90deg,#2f7bff 0%,#2f7bff 50%,#4b8dff 50%,#4b8dff 100%);'
     +'box-shadow:inset 0 1px 5px rgba(0,0,0,.28),0 1px 2px rgba(0,0,0,.12)}'
   +'.vsf .trSide{position:relative;z-index:2;flex:1 1 50%;display:flex;align-items:center;'
     +'justify-content:center;padding:0 10px;font-size:12px;font-weight:800;line-height:1.25;'
     +'text-align:center;white-space:nowrap;overflow:hidden;text-overflow:ellipsis;'
     +'transition:color .2s,opacity .2s}'
   +'.vsf .sw input:not(:checked) + .tr .trL,'
   +'.vsf .sw input:checked + .tr .trR{color:#9dc0ff;opacity:1}'
   +'.vsf .sw input:not(:checked) + .tr .trR,'
   +'.vsf .sw input:checked + .tr .trL{color:#fff;opacity:.94;text-shadow:0 1px 2px rgba(0,0,0,.35)}'
   +'.vsf .th{position:absolute;z-index:1;top:3px;left:3px;width:calc(50% - 3px);'
     +'height:36px;border-radius:999px;background:linear-gradient(180deg,#22334b,#132033);'
     +'box-shadow:0 2px 8px rgba(0,0,0,.32);transition:transform .25s cubic-bezier(.4,0,.2,1);'
     +'display:flex;align-items:center;justify-content:center;font-size:11.5px;font-weight:800;color:#e8eef7}'
   +'.vsf .sw input:checked + .tr .th{transform:translateX(100%)}'
   +'.vsf .sw input:focus-visible + .tr{outline:3px solid rgba(47,123,255,.5);outline-offset:3px}'
   +'.vsf .sw input:disabled + .tr{opacity:.5;cursor:not-allowed}'
   +'.vsf .lbl{display:flex;justify-content:space-between;flex:1 1 100%;width:100%;'
     +'font-size:11px;opacity:.6;color:#e8eef7;margin:2px 0 0}'
   +'.vsf button{display:inline-flex;align-items:center;justify-content:center;gap:7px;'
     +'padding:9px 18px;border:1px solid transparent;border-radius:999px;'
     +'background:linear-gradient(135deg,#2f7bff,#1546b8);color:#fff;'
     +'font-size:13px;font-weight:750;letter-spacing:.2px;cursor:pointer;'
     +'box-shadow:0 3px 10px rgba(47,123,255,.26);'
     +'transition:transform .16s ease,box-shadow .16s ease,filter .16s ease}'
   +'.vsf button:hover:not(:disabled){transform:translateY(-1px);filter:brightness(1.09);'
     +'box-shadow:0 6px 16px rgba(47,123,255,.34)}'
   +'.vsf button:active:not(:disabled){transform:translateY(1px) scale(.985);'
     +'box-shadow:0 2px 6px rgba(47,123,255,.3)}'
   +'.vsf button:focus-visible{outline:3px solid rgba(47,123,255,.45);outline-offset:2px}'
   +'.vsf button.ghost{background:linear-gradient(135deg,#17273c,#132033);color:#9dc0ff;'
     +'border-color:#22334b;box-shadow:0 1px 3px rgba(0,0,0,.08)}'
   +'.vsf button.ghost:hover:not(:disabled){filter:brightness(1.015);'
     +'box-shadow:0 4px 12px rgba(0,0,0,.15)}'
   +'.vsf button.warnb{background:linear-gradient(135deg,rgba(255,123,123,.12),rgba(255,123,123,.18));color:#ff7b7b;'
     +'border-color:rgba(255,123,123,.35);box-shadow:none}'
   +'.vsf button.sm{padding:5px 13px;font-size:12px}'
   +'.vsf button:disabled{background:#2b3c58;color:#fff;border-color:transparent;'
     +'box-shadow:none;cursor:not-allowed;transform:none;filter:none}'
   +'.vsf #f_save{padding:11px 24px;font-size:13.5px;'
     +'background:linear-gradient(135deg,#2f7bff,#1546b8);'
     +'box-shadow:0 3px 12px rgba(47,123,255,.28)}'
   +'.vsf #f_save:hover:not(:disabled){box-shadow:0 6px 18px rgba(47,123,255,.36)}'
   +'.vsf .msg{margin-top:10px;padding:10px 12px;border-radius:999px;background:rgba(47,123,255,.12);'
     +'color:#9dc0ff;white-space:pre-wrap;word-break:break-all;display:none}'
   +'.vsf .lock{padding:12px;border-radius:999px;background:#17273c4e5;color:#ffc46b;'
     +'border:1px solid rgba(255,196,107,.35);margin:10px 0;font-weight:600}'
   +'.vsf .warn{color:#ff7b7b;text-decoration:underline;font-weight:700;margin:10px 0}'
   +'.vsf .out{margin-top:8px;padding:10px;border-radius:6px;background:#0b1422;color:#9ff0c9;'
     +'font:12px/1.55 monospace;white-space:pre-wrap;word-break:break-all;max-height:280px;overflow:auto;display:none}'
   +'.vsf .hint{font-size:12px;opacity:.72;margin:6px 0}'
   /* ★ r29.41：白底卡片里的提示条压住状态页深色主题 */
   +'.vsf div.hint,.vsf span.hint{background:#17273c !important;color:#8fa3bd !important;'
     +'border:1px solid #22334b !important;border-radius:10px !important;'
     +'padding:9px 12px !important;font-size:12px !important;line-height:1.65 !important;'
     +'opacity:1 !important;margin:8px 0 !important}'
   +'.vsf div.msg{background:rgba(47,123,255,.12) !important;color:#9dc0ff !important;'
     +'border:1px solid #22334b !important;border-radius:10px !important}'
   +'.vsf div.lock{background:#17273c4e5 !important;color:#ffc46b !important;'
     +'border:1px solid rgba(255,196,107,.35) !important;border-radius:10px !important}'
   +'.vsf div.warn{background:#17273c1f1 !important;color:#ff7b7b !important;'
     +'border:1px solid rgba(255,123,123,.35) !important;border-radius:10px !important;'
     +'padding:9px 12px !important;line-height:1.6 !important}'
   +'.vsf div.out{border-radius:10px !important}'
   /* ★ r29.41：UBNT 风格分区标题 / 导航 / 输入框 */
   +'.vsf .sec{border:1px solid #22334b;border-left:4px solid #2f7bff;border-radius:12px;'
     +'padding:12px 14px;margin:10px 0;background:#132033;'
     +'box-shadow:0 1px 4px rgba(0,0,0,.06)}'
   +'.vsf .sec h3::before{content:"";width:8px;height:8px;border-radius:999px;'
     +'background:#2f7bff;box-shadow:0 0 0 4px rgba(47,123,255,.14)}'
   +'.vsf .nav a{transition:transform .16s ease,background .16s ease}'
   +'.vsf .nav a:hover{background:rgba(255,255,255,.32);transform:translateY(-1px)}'
   +'.vsf input[type=text]:focus,.vsf input[type=password]:focus,.vsf select:focus{'
     +'outline:none;border-color:#2f7bff;box-shadow:0 0 0 3px rgba(47,123,255,.14)}'
   /* ★ r29.41：无线射频自检条（数据来自 /cgi-bin/vs010，只读） */
   +'.vsf .sysBar{display:flex;flex-wrap:wrap;gap:7px;align-items:center;margin:0 0 12px;'
     +'padding:10px 12px;border-radius:12px;background:#132033;'
     +'border:1px solid #22334b;color:#e8eef7}'
   +'.vsf .sysChip{display:inline-flex;align-items:center;gap:5px;padding:4px 11px;'
     +'border-radius:999px;background:#17273c;border:1px solid #22334b;'
     +'font-size:11.5px;font-weight:700;white-space:nowrap}'
   +'.vsf .sysChip.ok{background:rgba(61,220,151,.12);border-color:rgba(61,220,151,.35);color:#3ddc97}'
   +'.vsf .sysChip.bad{background:rgba(255,123,123,.12);border-color:rgba(255,123,123,.35);color:#ff7b7b}'
   +'.vsf .sysChip.warn{background:#17273c4e5;border-color:rgba(255,196,107,.35);color:#ffc46b}'
   +'.vsf .sysNote{flex:1 1 100%;font-size:11.8px;line-height:1.6;color:#8fa3bd;margin-top:4px}'
   /* ★ r28：白底卡片标题/标签强制深色（改 .sw>span，不覆盖 .trSide 选中态配色） */
   +'.vsf .sec h3,.vsf .sec h3 em,.vsf label.f>span,.vsf label.f i,'
   +'.vsf .sw,.vsf .sw>span,.vsf .lbl{color:#e8eef7}'
   +'.vsf .sec h3 em{opacity:.6}'

   /* ★ r29.42：密码框默认掩码，点眼睛才明文；提交值不受显示态影响 */
   +'.vsf .pwWrap{position:relative;display:block;width:100%}'
   +'.vsf .pwWrap input{width:100%;padding-right:42px !important;'
     +'letter-spacing:.06em}'
   +'.vsf .pwWrap input[type=password]{letter-spacing:.18em}'
   +'.vsf button.pwEye{position:absolute;right:5px;top:50%;'
     +'transform:translateY(-50%);width:32px;height:30px;padding:0;'
     +'border:0;border-radius:999px;background:transparent;color:#8fa3bd;'
     +'font-size:15px;line-height:1;box-shadow:none;'
     +'display:flex;align-items:center;justify-content:center}'
   +'.vsf button.pwEye:hover:not(:disabled){transform:translateY(-50%);'
     +'filter:none;box-shadow:none;background:rgba(47,123,255,.11);color:#9dc0ff}'
   +'.vsf button.pwEye:active:not(:disabled){transform:translateY(-50%) scale(.9);'
     +'box-shadow:none;filter:none}'
   +'.vsf button.pwEye:focus-visible{outline:2px solid rgba(47,123,255,.5);'
     +'outline-offset:1px}'
   +'.vsf .pwHint{display:inline-flex;align-items:center;gap:5px;'
     +'margin-left:6px;padding:1px 8px;border-radius:999px;'
     +'background:rgba(47,123,255,.16);color:#9dc0ff;font-size:10.5px;font-weight:700}'

   +'.vsf label.f i{opacity:.7}'

     /* ★ r29.11：WDS 客户端扫描周边主端（白底卡片内强制深色可读） */
     +'.vsf .scanbar{display:flex;gap:10px;align-items:center;flex-wrap:wrap;margin:10px 0 6px}'
     +'.vsf .scanbar .hint{flex:1;min-width:220px;color:#e8eef7;opacity:.72}'
     +'.vsf .scanlist{margin-top:8px;max-height:320px;overflow:auto;border:1px solid #22334b;'
       +'border-radius:9px;background:#17273c;display:none;color:#e8eef7}'
     +'.vsf .scanlist table{width:100%;border-collapse:collapse;font-size:12.5px}'
     +'.vsf .scanlist th{position:sticky;top:0;text-align:left;padding:7px 9px;font-size:11px;'
       +'background:#22334b;color:#e8eef7;border-bottom:1px solid #22334b;white-space:nowrap}'
     +'.vsf .scanlist td{padding:7px 9px;border-bottom:1px solid #22334b;white-space:nowrap}'
     +'.vsf .scanlist tr:hover td{background:#22334b}'
     +'.vsf .scanlist .b5{color:#9dc0ff;font-weight:700}'
     +'.vsf .scanlist .b24{color:#ffc46b;font-weight:700}'
     +'.vsf .scanlist .sig{font-weight:700}'
     +'.vsf .scanlist button{padding:4px 12px;font-size:12px;border-radius:999px}'
     +'.vsf .scanlist .empty{padding:12px;color:#ffc46b}'
   +'</style>';

  function esc(s){return String(s==null?'':s).replace(/[&<>"']/g,function(c){
    return {'&':'&amp;','<':'&lt;','>':'&gt;','"':'&quot;',"'":'&#39;'}[c];});}
  /* ★ r29.42：这 5 个是密码字段，默认 type=password（圆点掩码）。
     点右侧眼睛才临时切明文，再点收回去；input.value 全程不变，
     save() 里 fd.append(k, e.value) 读到的仍是真实密码，不会丢。 */
  var PW={ap_key:1,ap2_key:1,ap5_key:1,wds_key:1,peer_key:1};
  function f(name,label,hint,val,type){
    var pw=!!PW[name] || type==='password';
    if(!pw) return '<label class="f"><span>'+label+'</span><input type="'+(type||'text')+
      '" id="f_'+name+'" value="'+esc(val)+'"><i>'+hint+'</i></label>';
    /* 未登录：连默认值都不回显（页面只读、保存已锁定，不影响任何功能） */
    var pval=(!AUTH)?'':val;
    var ph=(!AUTH)?' placeholder="登录后回显"':'';
    return '<label class="f"><span>'+label
      +'<span class="pwHint">🔒 默认隐藏 · 点 👁 查看</span></span>'
      +'<span class="pwWrap"><input type="password" id="f_'+name+'"'
      +' value="'+esc(pval)+'"'+ph+' autocomplete="off" spellcheck="false">'
      +'<button type="button" class="pwEye" data-pw-for="'+name+'"'
      +' title="显示密码" aria-label="显示密码" aria-pressed="false">👁</button></span>'
      +'<i>'+hint+'</i></label>';
  }
  /* ★ r29.41：轨道 .tr 原本是 display:inline 的 span → 宽高/渐变全部失效，
     Chromium 实测 bounding box 0x0，就是用户说的「没颜色、没切换框」。
     改成 display:flex 的分段控件：两半各占 50%，白色滑块盖住选中侧，
     选中侧文字深蓝、未选中侧白字，颜色与框一次到位。 */
  function sw(name,left,right,checked){
    return '<div class="sw"><label class="swBox">'
      +'<input type="checkbox" id="f_'+name+'"'+(checked?' checked':'')+'>'
      +'<span class="tr"><span class="trSide trL">'+esc(left)+'</span>'
      +'<span class="trSide trR">'+esc(right)+'</span>'
      +'<span class="th"></span></span></label></div>';
  }
  function sel(name,label,hint,opts,val){
    var o='';for(var i=0;i<opts.length;i++){o+='<option value="'+esc(opts[i])+'"'+
      (String(opts[i])===String(val)?' selected':'')+'>'+esc(opts[i])+'</option>';}
    return '<label class="f"><span>'+label+'</span><select id="f_'+name+'">'+o+'</select><i>'+hint+'</i></label>';
  }
  /* r29.11：选项值与显示文案分离，频宽可写中文说明而 UCI 值仍是 HT40/HT20 */
  function selLabels(name,label,hint,opts,val){
    var o='',hit=false;
    for(var i=0;i<opts.length;i++){var on=String(opts[i][0])===String(val);if(on)hit=true;
      o+='<option value="'+esc(opts[i][0])+'"'+(on?' selected':'')+'>'+esc(opts[i][1])+'</option>';}
    /* ★ r29.65ax：历史手填的合法值不在预置档位里 → 自动补一项并选中，绝不显示成空/回退 */
    if(!hit && val!=='' && val!=null)
      o='<option value="'+esc(val)+'" selected>'+esc(val)+'（当前设定）</option>'+o;
    return '<label class="f"><span>'+label+'</span><select id="f_'+name+'">'+o+'</select><i>'+hint+'</i></label>';
  }
  /* ★ r29.65ax · 发射功率全档下拉：1–30 dBm + auto，出厂默认 28 dBm。
     🔴 HT20 / HT80 是「频宽」（MHz），不是功率（dBm），两个下拉别混。
     旧版这里只是个文本框，用户看到的可选值只有 20 / 28；现在全档可选，
     且当前值若不在列表（历史手填）自动补 option，绝不丢用户设定。 */
  var TX_OPTS=(function(){
    var a=[['auto','auto · 驱动默认(20 dBm)']];
    for(var i=1;i<=30;i++) a.push([String(i), i+' dBm'+(i===28?'（出厂默认）':'')]);
    return a;
  })();
  function sec(title,sub,body){return '<div class="sec"><h3>'+title+' <em>'+sub+'</em></h3>'+body+'</div>';}
  /* ★ r29.41：只读无线自检条。数据全来自 /cgi-bin/vs010（radios/bdf/model/kernel/ssid），
     不新增请求、不写任何配置；让「无线不能用」在页面上就能看出是模式设计还是射频没起来。 */
  function sysBar(){
    var q=SYS||{}, rad=q.radios, bdf=q.bdf, rc='warn', rt='📡 射频状态未上报';
    if(typeof rad==='number'){
      rc=rad>0?'ok':'bad';
      rt=rad>0?('📡 射频 '+rad+' 个 phy 已注册'):'📡 未发现无线 phy';
    }
    var bc='bad', bt='BDF —';
    if(typeof bdf==='number'){ bt=bdf+'/2 BDF'; bc=bdf>=2?'ok':(bdf>0?'warn':'bad'); }
    var note=(MODE==='wds')
      ? '⚠ <b>当前是 WDS 网桥模式</b>：5G 只跑 WDS 回程单 VAP、2.4G 已关闭（仅 5G 桥接），手机/电脑搜不到普通 SSID 属设计如此；要普通 WiFi 请把 ① 拨到「AP 模式」并保存。'
      : '✅ 当前是 AP 模式：2.4G / 5G 按 ③ 填的 SSID 广播；搜不到就点下面「📡 无线 / BDF 诊断」。';
    if(typeof rad==='number'&&rad===0){
      note+=' 🛡 已装无线重载守卫：射频未就绪时点保存只写配置、不触发 Q6 重解析 BDF（不会因此重启）。';
      note+=' 🔴 ath11k / cnss2 未注册：点「📡 无线 / BDF 诊断」看 board-2.bin、qmi-board-id 与 Q6 状态；跨机型刷机（如 RAX3000Q 固件刷到 VS010）也会因 BDF / ART 不匹配导致无线起不来。';
    }
    return '<div class="sysBar"><span class="sysChip '+rc+'">'+rt+'</span>'
      +'<span class="sysChip '+bc+'">'+bt+'</span>'
      +'<span class="sysChip">'+esc(MODE==='wds'?'WDS 网桥':'AP 模式')+'</span>'
      +'<span class="sysChip">'+esc(q.model||'机型 —')+'</span>'
      +'<span class="sysChip">'+esc(q.kernel||'内核 —')+'</span>'
      +'<span class="sysChip '+((q.mem_avail>0&&q.mem_avail<70)?'warn':'ok')+'">'
        +'🧠 可用 '+esc(q.mem_avail||'—')+' / '+esc(q.mem_total||'—')+' MiB'
        +(q.lowmem?' · 低内存档':'')+'</span>'
      +'<span class="sysChip">'+esc(String(q.ssid||'').trim()||'SSID —')+'</span>'
      +'<div class="sysNote">'+note+'</div></div>';
  }

  function render(st){
    ST=st||{}; var w=ST.mode?ST.mode:MODE, r=ST.role?ST.role:ROLE;
    /* ★ r29.27：出厂 .241/.242 属于「自动跟随角色」，不算用户自定义。
       旧版把当前 IP 预填进输入框，保存时整个表单原样提交 → 哪怕只改 WiFi
       密码，mgmt_ip=.241 也会写进 user.cfg → r29.18 的自定义守护把它当成
       用户手动设过 → 之后切 WDS 客户端锁死 .241，不再自动变 .242。 */
    function autoMgmt(x){
      x=x||'';
      return (x==='172.10.10.241'||x==='172.10.10.242')?'':x;
    }

    /* ★ r29.42：未登录时密码一律不回显；已登录才把 /state 的值交给掩码框 */
    var v=function(k){
      if(PW[k] && !AUTH) return '';
      var x=ST[k];return (x===undefined||x===null||x==='')?(D[k]||''):x;
    };
    var five=['auto','36','40','44','48','52','56','60','64','100','104','108','112','116','120','124','128','132','136','140','144','149','153','157','161','165'];
    var two=['auto','1','2','3','4','5','6','7','8','9','10','11','12','13'];
      /* r29.11：扫描块插在 ② WDS 分组内（role=客户端时最有用，主端也可看周围） */
      var scanHtml='<div class="scanbar">'
        +'<button type="button" class="ghost" id="f_scan">🔎 搜索周边 WDS 主端 SSID</button>'
        +'<span class="hint" id="scanHint">只读扫描，无需登录；点一下列出周围 SSID，选用后自动填桥接目标并跟随主端频段（5G 信道），密码手填。保存设置仍需登录高级后台。扫描约 2–5 秒。</span>'
        +'</div><div class="scanlist" id="scanList"></div>';
    var h=CSS+'<div class="vsf">';
    h+=sysBar();
    h+='<div class="nav"><a href="/bridge/">网桥状态</a><a href="/ap/">AP 状态</a>'
      +'<a href="/cgi-bin/luci/admin/status/vs010_ports">网口状态</a>'
      +'<a href="/cgi-bin/luci/admin/status/vs010_console">控制台</a><span class="sp"></span>'
      +'<a href="/cgi-bin/luci/">⚙ 高级设置后台</a></div>';

    h+=sec('① 工作模式','一个固件内置双模式，切完菜单与界面自动跟着换',
      '<div class="row">'+sw('mode','AP 模式 · .241','WDS 桥接 · 主 .241 / 客 .242',w==='wds')+'</div>'
      +'<div class="lbl"><span>左：AP</span><span>右：WDS 桥接</span></div>'
      +'<div class="hint">切换会清 LuCI 菜单缓存 + reload uhttpd + 重跑首启配置，<b>不重启机器</b>；'
      +'2 秒后自动打开对应界面，主题「状态」菜单也只显示当前模式那一套。</div>','');

    h+=sec('② WDS 主 / 客户端','左主右客 · 客户端可填桥接目标',
      '<div id="sec_wds"><div class="row">'+sw('role','WDS 主 WDS-Z .241','WDS 客 WDS-K .242',r==='sta')+'</div>'
      +'<div class="lbl"><span>左：WDS 主</span><span>右：WDS 客户端</span></div>'
      +'<div class="row">'+f('wds_ssid','WDS 主端 SSID','主端广播的桥接名称','','text').replace('value=""','value="'+esc(v('wds_ssid'))+'"')
      +f('wds_key','WDS 主端密码','8–63 字节 / psk2+ccmp','','text').replace('value=""','value="'+esc(v('wds_key'))+'"')+'</div>'
      +'<div class="row">'+f('peer_ssid','桥接目标 SSID','客户端连哪个主端；留空跟随主端名','','text').replace('value=""','value="'+esc(v('peer_ssid'))+'"')
      +f('peer_key','桥接目标密码','必须与 WDS 主一致','','text').replace('value=""','value="'+esc(v('peer_key'))+'"')
      +f('peer_bssid','主端 BSSID（可选）','aa:bb:cc:dd:ee:ff，定向桥接','','text').replace('value=""','value="'+esc(v('peer_bssid'))+'"')+'</div>'+scanHtml+'</div>');

    h+=sec('③ AP 无线名称与密码','2.4G / 5G 可各自独立；留空则用统一值',
      '<div id="sec_ap"><div class="row">'
      +f('ap_ssid','统一 SSID','出厂按模式：AP 模式 AP、WDS 模式 WDS-Z（主客同名）','','text').replace('value=""','value="'+esc(v('ap_ssid'))+'"')
      +f('ap_key','统一密码','8–63 字节 / 默认 AP123456','','text').replace('value=""','value="'+esc(v('ap_key'))+'"')+'</div>'
      +'<div class="row">'
      +f('ap2_ssid','2.4G SSID（独立）','留空 = 用统一 SSID','','text').replace('value=""','value="'+esc(v('ap2_ssid'))+'"')
      +f('ap2_key','2.4G 密码（独立）','留空 = 用统一密码','','text').replace('value=""','value="'+esc(v('ap2_key'))+'"')+'</div>'
      +'<div class="row">'
      +f('ap5_ssid','5G SSID（独立）','留空 = 用统一 SSID','','text').replace('value=""','value="'+esc(v('ap5_ssid'))+'"')
      +f('ap5_key','5G 密码（独立）','留空 = 用统一密码','','text').replace('value=""','value="'+esc(v('ap5_key'))+'"')+'</div></div>');

    h+=sec('④ WiFi 射频参数','5.8G 160MHz / 2.4G 20·40 共存 / 功率 / WMM / MU-MIMO / 弱信号',
      '<div class="row">'
      +sel('ch5g','5.8G 信道','auto = ACS 自动选道；WDS 客户端会自动跟随主端信道，手选则锁定该值',five,v('ch5g'))
      +sel('ch24g','2.4G 信道','AP 模式用；网桥模式 2.4G radio 关闭',two,v('ch24g'))
      +'</div><div class="row">'
      +sel('htmode','5.8G 频宽','默认 HT160 = 160MHz 满速（QSDK 写法，勿填 HE160）；可降 HT80/HT40',['HT160','HT80','HT40'],v('htmode'))
      +selLabels('ht24','2.4G 频宽','HT40 = 20/40MHz 共存（20MHz 客户端照样能连）；HT20 = 强制仅 20MHz',
          [['HT40','HT40 · 20/40MHz 共存'],['HT20','HT20 · 仅 20MHz']],v('ht24'))
      +'</div><div class="row">'
      +'</div><div class="row">'
      +selLabels('txpower','发射功率','出厂默认 28 dBm · 1–30 dBm 全档 + auto（驱动默认 20）· 保存立即生效，重启 / 重载不会被自动改回 · 🔴 HT20/HT80 是频宽不是功率',TX_OPTS,v('txpower'))
      +f('weak_rssi','SSID 信号剔除值','低于此值剔除，-100…-30 dBm','','text').replace('value=""','value="'+esc(v('weak_rssi'))+'"')
      +f('weak_timeout','最低连接保持时间','弱信号持续多少秒拒绝连接，1–60','','text').replace('value=""','value="'+esc(v('weak_timeout'))+'"')
      +'</div><div class="row">'
      +sel('wmm','WMM','两种模式都生效',['1','0'],v('wmm'))
      +sel('mumimo','MU-MIMO','he_ulmumimo / he_mubfer',['1','0'],v('mumimo'))
      +'</div>');

    h+=sec('⑤ 网络与本机','管理地址 / 设备名 / 时间同步',
      '<div class="row">'
      +(w==='ap' ? sel('mgmt_proto','IP 获取方式','自动获取 / 手动固定（AP 出厂自动）',['dhcp','static'],v('mgmt_proto')||'dhcp') : '')
      +'<label class="f"><span>管理 IP</span><input type="text" id="f_mgmt_ip"'
         +' value="'+esc(autoMgmt(v('mgmt_ip')))+'"'
         +' placeholder="'+esc('自动：'+(ST.ip||'172.10.10.241'))+'"'
         +'><i>留空 = 跟随角色自动（主 .241 / 客 .242）；填了才固定</i></label>'
      +f('mgmt_mask','子网掩码','默认 255.255.252.0 (/22)','','text').replace('value=""','value="'+esc(v('mgmt_mask'))+'"')
      +'<label class="f"><span>设备名</span><span style="font-weight:800;color:#3ddc97">'+esc(v('hostname')||'WDS-Z')+'</span>'
       +'<i>随模式自动：AP 模式 = AP-&lt;IP末段&gt;（回落 AP-241）；WDS 主 = WDS-Z；WDS 客户端 = WDS-K（不可手改）</i></label>'
      +'</div><div class="row">'
      +'<label class="f"><span>生成树 STP</span><span style="font-weight:800;color:#3ddc97">已强制关闭</span>'
       +'<i>r29.61 起全入口永久关闭：开启会让有线慢 30 秒、无线桥接 / AP 模式异常，不再提供开启</i></label>'
      +'<label class="f"><span>IGMP Snooping</span><span style="font-weight:800;color:#3ddc97">已强制关闭</span>'
       +'<i>r29.64i 起全入口永久关闭：纯二层桥不需要组播监听，关掉少一份常驻 MDB 与定时器，不再提供开启</i></label>'
      +f('ntp_server','NTP 服务器','内网优先 / 公网兜底，只做客户端','','text').replace('value=""','value="'+esc(v('ntp_server'))+'"')
      +f('ntp_interval','同步间隔（秒）','60–3600，默认 300','','text').replace('value=""','value="'+esc(v('ntp_interval'))+'"')
      +'</div><div class="hint">✅ <b>AP 出厂自动获取</b>：刷完零操作，多台 AP 不抢 <code>.241</code>；'
      +'切「手动」可自行改<b>地址和掩码</b>（手动值一直保留）。'
      +'✅ <b>管理入口 <code>172.10.10.241</code> 常驻</b>：刷完插网线直接输这个地址就进设置页，不依赖上级 DHCP、不依赖有没有租约；主地址仍自动获取，多台 AP 不抢地址。本机 DHCP 服务端全模式永久关闭。'
      +'设备名 <code>AP-&lt;IP末段&gt;</code>，回落即 <code>AP-241</code>。'
      +'<br>🔵 WDS 网桥不参与：主 <code>.241</code> / 客 <code>.242</code> 按角色自动，一对一使用。'
      +'<br>✅ <b>管理 IP 留空 = 自动</b>：拨「② WDS 主 / 客户端」时主端自动 <code>.241</code>、客户端自动 <code>.242</code>，并自动收敛 5G 单 VAP 关联对端；只有在这里<b>手动填了别的地址</b>才会固定，切角色/重启/切模式都不再改（r29.18 口径）。想恢复自动就把此框清空再保存。<br>🔒 改 root 登录密码、固件升级、VLAN / 静态路由等复杂操作请进 '
      +'<a href="/cgi-bin/luci/">高级设置后台</a>：开机脚本会把密码归一为出厂值，页面改了反而会打架。</div>');

    /* ★ r29.64q：按用户要求把 DHCP 服务端分组整个删除。
       本机服务端在后端已全模式永久关闭（r29.64p），界面不再保留任何
       开关 / 地址池 / 租期 / 静态说明；DHCP 客户端（自动获取）在 ⑤ 里，不受影响。
       分组编号 ⑦ 外观 / ⑧ 维护与自检 沿用历史编号，不重排。 */

    /* r29.13：LuCI 后台也纳入同款 UBNT 皮；argon/argon243 在这条源码线都指向
       编译期已替换成 v2.4.3 的 /luci-static/argon，不再指向不存在的 argon2。 */
    h+=sec('⑦ 外观','LuCI 后台主题 · 默认与状态页同款 UBNT',
      '<div class="row">'+selLabels('theme','后台主题','切换后清 LuCI 缓存并 reload uhttpd，不重启机器；LuCI「系统 → 语言与界面」也可切',
          [['ubnt','UBNT 风格 · WDS/AP（独立主题）']],v('theme'))+'</div>');

    h+=sec('⑧ 维护与自检','DHCP Snooping / 日志 / 一键自检',
       ''
      +'<div class="row" id="actrow">'
      +'<button class="ghost" data-act="selfcheck">📡 无线 / BDF 诊断</button>'
      +'<button class="ghost" data-act="selfcheck">一键自检</button>'
      +'<button class="ghost" data-act="wds_status">WDS 配对状态</button>'
      +'<button class="ghost" data-act="guard_status">Snooping 状态</button>'
      +'<button class="ghost" data-act="guard_monitor">Snooping 只监测</button>'
      +'<button class="ghost" data-act="guard_on">Snooping 阻断</button>'
      +'<button class="ghost" data-act="log">查看日志</button>'
       +'</div>'
       +'<div class="hint" style="margin:8px 0 2px;padding:7px 9px;border-radius:999px;background:rgba(47,123,255,.12)">'
       +'🔧 <b>高级设置后台（OpenWrt / LuCI）直达路径</b>：<code>/cgi-bin/luci/</code> → '
       +'<b>http://'+HOST+'/cgi-bin/luci/</b>（右上角按钮同效；不带尾斜杠 <code>/cgi-bin/luci</code> 亦可）。'
       +'<br>r28 起根路径 <code>/</code> 是状态页自动跳转，<b>不再直达 LuCI</b>；日志里也会带上这条路径。</div>'
       +'<div class="out" id="f_out"></div>'
      +'<div class="hint">动作走 LuCI 白名单枚举（固定命令、无参数），未登录全部锁定；'
      +'本机 DHCP 服务端已全模式永久关闭，界面不再保留该分组；AP 的「自动获取」是 DHCP 客户端。</div>');

    if(!AUTH){
      h+='<div class="lock">🔒 未登录：可以浏览当前参数，但<b>保存与维护已锁定</b>。'
        +'<a href="/cgi-bin/luci/" style="color:#ffc46b;font-weight:800"> 点此登录高级设置后台 </a>后回到本页即可操作（从主题菜单进入时已自动登录）。</div>';
    }
    h+='<div class="warn">🔴 本机 DHCP 服务端在 AP、WDS 全模式永久关闭，内网始终只允许上级一台 DHCP；AP 自动获取为 DHCP 客户端</div>';
    h+='<div class="row"><button id="f_save"'+(AUTH?'':' disabled')+'>保存并联动应用到后台</button>'
      +'<span style="font-size:12px;opacity:.75">写 user.cfg(600) + wireless/network/system/luci，配置落 UCI 不重载网络（保护 NSS 虚拟接口），开机重读，重启不丢</span></div>';
    h+='<div class="msg" id="f_msg"></div></div>';
    box.innerHTML=h;
    /* ★ r29.42：显示 / 隐藏只改 input.type，绝不改 value、不写后台 */
    var eyes=box.querySelectorAll('button.pwEye');
    for(var ei=0;ei<eyes.length;ei++) eyes[ei].onclick=function(ev){
      if(ev){ev.preventDefault();ev.stopPropagation();}
      var id=this.getAttribute('data-pw-for'), inp=document.getElementById('f_'+id);
      if(!inp) return;
      var show=(inp.type==='password');
      inp.type=show?'text':'password';
      this.textContent=show?'🙈':'👁';
      this.title=show?'隐藏密码':'显示密码';
      this.setAttribute('aria-label',show?'隐藏密码':'显示密码');
      this.setAttribute('aria-pressed',show?'true':'false');
      try{ inp.focus(); }catch(e){}
    };

    function vis(){
      var m=document.getElementById('f_mode').checked?'wds':'ap';
      var wd=document.getElementById('sec_wds'), ap=document.getElementById('sec_ap');
      if(wd) wd.style.display=(m==='wds')?'':'none';
      if(ap) ap.style.display=(m==='ap')?'':'none';
      /* r29.65al：整张卡片跟着模式显隐。旧逻辑只藏 body，另一节会剩一条空标题卡片，
         用户以为「设置项丢了」。用 DOM 遍历按标题定位，不改 sec() 调用，零语法风险。 */
      var cards=document.querySelectorAll('#vs010-setup .sec');
      for(var i=0;i<cards.length;i++){
        var h3=cards[i].querySelector('h3'), txt=h3?(h3.textContent||''):'';
        if(txt.indexOf('② WDS')>=0) cards[i].style.display=(m==='wds')?'':'none';
        if(txt.indexOf('③ AP')>=0) cards[i].style.display=(m==='ap')?'':'none';
      }
      /* r29.64q：DHCP 服务端分组已整体移除，无需再按模式禁用控件 */
    }
    var mEl=document.getElementById('f_mode'); if(mEl) mEl.onchange=vis; vis();
    var btn=document.getElementById('f_save'); if(btn) btn.onclick=save;
      var sb=document.getElementById('f_scan'); if(sb) sb.onclick=doScan;
    var acts=document.querySelectorAll('#actrow button');
    for(var i=0;i<acts.length;i++) acts[i].onclick=doAct;
  }

    /* ── r29.11：搜索周边 WDS 主端 ──────────────────────────────────────
       r29.65bl：只读 GET /cgi-bin/bridge?scan=1（免登录 CGI，零参数、零写入）。
    旧口径挂在 admin 树且未登录锁定，WDS 只读界面根本扫不了。点「选用」→ 自动填
       peer_ssid / peer_bssid，并把 ch5g（或 ch24g）设成主端信道 —— WDS 必须同
       信道才能建 4addr 桥，后台 vs010-wds-pair 的 resolve_wds 会读 ch5g 落盘。 */
    function setVal(id,v){var e=document.getElementById(id);if(e)e.value=(v==null?'':v);}
    function doScan(){
      var list=document.getElementById('scanList'), hint=document.getElementById('scanHint');
      if(!list)return;
      list.style.display='block';
      /* r29.65bl：扫描是纯只读动作，不再要求 LuCI 登录；
         保存 / 修改配置仍走 admin 树，未登录无法落盘（安全面不变）。 */
      list.innerHTML='<div class="empty">🔎 正在扫描…（约 2–5 秒，桥接可能短暂抖动）</div>';
      fetch('/cgi-bin/bridge?scan=1&_='+Date.now(),{credentials:'same-origin',cache:'no-store'})
        .then(function(r){return r.text();})
        .then(function(t){
          var j={};try{j=JSON.parse(t);}catch(e){}
          SCAN=j.aps||[];
          SCAN.sort(function(x,y){return parseFloat(y.signal||-99)-parseFloat(x.signal||-99);});
          if(!j.ok||!SCAN.length){
            list.innerHTML='<div class="empty">'+esc(j.msg||'扫描完成，未发现可广播 SSID 的周边网络')+'</div>';
            return;
          }
          var h='<table><thead><tr><th>SSID</th><th>BSSID</th><th>频段</th><th>信道</th>'
            +'<th>信号</th><th>加密</th><th></th></tr></thead><tbody>';
          for(var i=0;i<SCAN.length;i++){
            var a=SCAN[i], is5=(a.band==='5G'||parseInt(a.freq,10)>=5000);
            h+='<tr><td><b>'+esc(a.ssid)+'</b>'+(a.approx?' <i style="opacity:.6">·估算</i>':'')+'</td>'
              +'<td style="font-family:monospace">'+esc(a.bssid)+'</td>'
              +'<td class="'+(is5?'b5':'b24')+'">'+(is5?'5 GHz':'2.4 GHz')+' · '+esc(a.freq)+' MHz</td>'
              +'<td>ch '+esc(a.channel)+'</td>'
              +'<td class="sig">'+esc(a.signal)+' dBm</td>'
              +'<td>'+esc(a.enc)+'</td>'
              +'<td><button type="button" data-i="'+i+'">选用</button></td></tr>';
          }
          h+='</tbody></table><div class="hint" style="padding:6px 9px;color:#e8eef7">'
            +'点「选用」自动填桥接目标并跟随主端频段；密码需手填，保存后一次安全重载生效（只让 netifd 重读）。</div>';
          list.innerHTML=h;
          var bs=list.querySelectorAll('button[data-i]');
          for(var k=0;k<bs.length;k++) bs[k].onclick=function(){pickScan(parseInt(this.getAttribute('data-i'),10));};
          if(hint) hint.textContent='找到 '+SCAN.length+' 个 SSID（'+esc(j.tool||'')+' / '+esc(j.iface||'')+'），按信号排序。';
        })
        .catch(function(e){list.innerHTML='<div class="empty">扫描失败：'+esc(e)+'</div>';});
    }
    function pickScan(i){
      var a=SCAN[i];if(!a)return;
      setVal('f_peer_ssid',a.ssid);setVal('f_peer_bssid',a.bssid);
      var is5=(a.band==='5G'||parseInt(a.freq,10)>=5000);
      /* ★ r29.65bb：扫码选用【不再锁死具体信道】，ch5g 保持 auto，
         由后台 vs010-wds-pair follow 按主端 BSSID 自动对齐；主端以后换信道
         也会跟着变。想锁死某信道请到「④ WiFi 射频参数」手动选（手选值优先）。 */
      var el=document.getElementById(is5?'f_ch5g':'f_ch24g');
      if(el){ el.value='auto'; }
      var r=document.getElementById('f_role'),autorole=false;
      if(r&&!r.checked){r.checked=true;autorole=true;}
      var hint=document.getElementById('scanHint');
      if(hint)hint.innerHTML='✅ 已选 <b>'+esc(a.ssid)+'</b>：桥接目标 SSID / BSSID 已填，'
        +'主端 <b>'+(is5?'5 GHz':'2.4 GHz')+' · '+esc(a.freq)+' MHz · ch'+esc(a.channel)+'</b>（HE160）'
        +(a.approx?' <i>（兜底解析估算值）</i>':'')
        +(autorole?'；角色已切到 <b>WDS 客户端</b>':'')
        +'。<b>频段自动跟随主端：ch5g 保持 auto，后台每 120s 对齐；主端换信道也会跟着变</b>'
        +'（想锁死请到④手选 5.8G 信道）。现在填「桥接目标密码」并保存即可关联 WDS 组。';
      var pk=document.getElementById('f_peer_key');if(pk)pk.focus();
    }

  function doAct(){
    var out=document.getElementById('f_out'), a=this.getAttribute('data-act');
    if(!AUTH){out.style.display='block';out.textContent='🔒 未登录，维护操作已锁定';return;}
    out.style.display='block';out.textContent='执行中…';
    var fd=new FormData();fd.append('a',a);
    fetch(BASE+'/act',{method:'POST',body:fd,credentials:'same-origin',cache:'no-store'})
      .then(function(r){return r.text();}).then(function(t){
        var j={};try{j=JSON.parse(t);}catch(e){}
        var tip=(a==='log'||a==='selfcheck')
          ? '🔧 高级设置后台（OpenWrt / LuCI）直达：http://'+HOST+'/cgi-bin/luci/'
            +'　（右上角「高级设置后台」同效；根路径 / 现为状态页跳转）\n'
            +'────────────────────────────────────────\n'
          : '';
        out.textContent=tip+(j.out||j.msg||t.slice(0,2000));
      }).catch(function(e){out.textContent='失败：'+e;});
  }

  function save(){
    var btn=document.getElementById('f_save'),msg=document.getElementById('f_msg');
    if(!btn||!AUTH) return;
    btn.disabled=true;msg.style.display='block';msg.textContent='正在保存并联动写入后台…';
    var fd=new FormData();
    var m=document.getElementById('f_mode').checked?'wds':'ap';
    var r=document.getElementById('f_role').checked?'sta':'ap';
    fd.append('mode',m);fd.append('role',r);
    for(var i=0;i<K.length;i++){
      var k=K[i];if(k==='mode'||k==='role')continue;
      var e=document.getElementById('f_'+k);
      fd.append(k,e?e.value:'');
    }
    fetch(BASE+'/save',{method:'POST',body:fd,credentials:'same-origin',cache:'no-store'})
      .then(function(r){return r.text();})
      .then(function(t){
        var j={};try{j=JSON.parse(t);}catch(e){}
        msg.textContent=j.msg||('返回异常：'+t.slice(0,200));
        msg.style.background=j.ok?'rgba(61,220,151,.12)':'rgba(255,123,123,.12)';
        msg.style.color=j.ok?'#3ddc97':'#ff7b7b';
        if(j.ok){
          if(j.mode&&j.mode!==m){
            msg.textContent+='\n🔴 模式已切换，2 秒后自动打开 '+(j.mode==='ap'?'/ap/':'/bridge/')+'（主题菜单也已刷新）';
            setTimeout(function(){location.href=(j.mode==='ap')?'/ap/':'/bridge/';},2000);
          } else if(j.ip&&location.hostname!==j.ip){
            msg.textContent+='\n🔴 若管理地址变为 '+j.ip+'，请用新地址重新打开页面。';
          }
        }
        btn.disabled=false;
      })
      .catch(function(e){msg.textContent='保存失败：'+e+'\n请确认已登录 LuCI 后重试';btn.disabled=false;});
  }

  function boot(){
    fetch('/cgi-bin/vs010?_='+Date.now(),{cache:'no-store'})
      .then(function(r){return r.json();})
      .then(function(j){
        SYS=j||{};
        MODE=(j&&j.mode==='ap')?'ap':'wds';
        if(PAGE!=='auto'&&PAGE!==MODE){
          box.innerHTML='<div class="card" style="padding:16px;font-size:14px">'
            +'当前固件运行在 <b>'+(MODE==='ap'?'AP':'WDS 网桥')+'</b> 模式，本页是 <b>'+(PAGE==='ap'?'AP':'网桥')+'</b> 界面，设置不适用。<br>'
            +'请从主题「状态」菜单进入 <b>'+(MODE==='ap'?'AP 状态':'网桥状态')+'</b>，或打开 '
            +'<a href="/cgi-bin/luci/admin/status/vs010_setup?bare=1">常用设置</a>。'
            +'<br><b>2 秒后自动切换到对应界面…</b></div>';
          // ★ r27：整页也不串——手动输错网址时自动跳到当前模式的界面
          setTimeout(function(){location.href=(MODE==='ap')?'/ap/':'/bridge/';},2000);
          return null;
        }
        return fetch(BASE+'/probe?_='+Date.now(),{credentials:'same-origin',cache:'no-store'})
          .then(function(r){return r.text();})
          .then(function(t){var k={};try{k=JSON.parse(t);}catch(e){}AUTH=!!k.ok;
            if(!AUTH){render(null);return null;}
            return fetch(BASE+'/state?_='+Date.now(),{credentials:'same-origin',cache:'no-store'})
              .then(function(r){return r.json();}).then(render);
          });
      })
      .catch(function(){MODE='wds';AUTH=false;render(null);});
  }
  if(document.readyState==='loading') document.addEventListener('DOMContentLoaded',boot); else boot();
})();
