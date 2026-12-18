#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r29.64d · 装配期按 variant 收拾界面（只动 openwrt/files/，仓库源文件零改动）

- 每个固件只留两套界面：本模式「普通界面」+「系统界面（仿UBNT）」，两者都能调试；
- 两套界面之间互相有跳转 + 共享 LuCI 登录态（登录按钮/退出按 probe 切换）；
- 另一模式的页面 / CGI 由 *.exclude 物理删除，这里再把残留的另一模式链接清干净；
- 设置控制台隐藏「模式切换」，WDS 版完整保留「WDS 主 / 客户端」切换；
- ★ r29.64d：装配后【全仓不再出现 AP/WDS 并列品牌】。刷 AP 包就只显示 AP，
  刷 WDS 包就只显示 WDS 网桥；登录页连图标字母与配色都按模式分开。
  仓库源文件保留中性模板字面，由本脚本在装配树里替换 —— 源文件一个字不改。
- brand-only 模式：主题模板由 workflow 的 PYREWRITE 在装配后段才生成，届时再跑
  一次只做品牌替换（幂等），保证 LuCI 高级后台页脚也是单模式。
- ★ r29.64f：装配期内联注入「未保存标红 + 重启/升级前提示保存」守卫，
  纯前端 JS、零新增文件 / 零新增包 / 零常驻 / 零额外轮询；iframe 反复销毁不累积闭包。
  顺手修 r29.64d 引入的 f_mode 空引用回归（点保存直接抛错 → 白改）。
- ★ r29.64e：登录页【内嵌进 UBNT 主题】，不再有「单独登录界面」。
  brand-only 时把 view/sysauth.htm 搬进 themes/vs010-ubnt/sysauth.htm 并删掉源，
  LuCI render("sysauth") 直接取主题模板 → 登录系统后台就是 UBNT 主题界面。
"""
import sys, pathlib, re

root = pathlib.Path(sys.argv[1])
v = sys.argv[2]
assert v in ('ap', 'wds'), v
BRAND_ONLY = len(sys.argv) > 3 and sys.argv[3] == 'brand-only'

HERE = '/' + v + '/' if v == 'ap' else '/bridge/'
OTHER = '/bridge/' if v == 'ap' else '/ap/'
LABEL = 'AP 状态' if v == 'ap' else '网桥状态'

BR = {
 'ap':  dict(full='AP（仿UBNT）', short='AP', mode='AP 模式', fw='AP 固件',
             mark='A', btn='#00a6c0,#0069b4', setup='AP 无线', ssid='出厂 SSID：AP',
              # ★ r29.65am：与 vs010-mode 的 kill_dhcp()（全模式永久关）统一口径
              dhcp='🔴 本机 DHCP 服务端已全模式永久关闭；内网只允许上级一台 DHCP。',
              warn='🔴 本机 DHCP 服务端已全模式永久关闭；内网只允许上级一台 DHCP。'),
 'wds': dict(full='WDS 网桥（仿UBNT）', short='WDS 网桥', mode='WDS 网桥模式', fw='WDS 网桥固件',
             mark='W', btn='#2f7bff,#1546b8', setup='WDS 桥接', ssid='出厂 SSID：WDS-Z（主客同名）',
             dhcp='🔴 本机 DHCP 服务端已全模式永久关闭；内网只允许上级一台 DHCP。',
             warn='🔴 本机 DHCP 服务端已全模式永久关闭；内网只允许上级一台 DHCP。'),
}[v]
FULL, SHORT, MODE, FW = BR['full'], BR['short'], BR['mode'], BR['fw']

BRAND_MAP = [
 ('WDS/AP（仿UBNT） · 三入口共存 · 复用现有 CGI', FULL + ' · 普通界面 ⇄ 系统界面 · 复用现有 CGI'),
 ('WDS/AP（仿UBNT）', FULL),
 ('WDS/AP · 仿 UBNT', SHORT + ' · 仿 UBNT'),
 ('WDS/AP · UBNT STYLE', SHORT + ' · UBNT STYLE'),
 ('WDS/AP 桥仍按二层转发', SHORT + ' 桥仍按二层转发'),
 ('WDS / AP', SHORT),
 ('AP / WDS 独立固件', FW),
 ('AP / WDS 已拆成独立固件，登录页不再显示旧版单包标识', '模式已由固件固化，登录页只显示当前固件模式'),
 ('AP / WDS 请刷对应固件，不再提供模式切换', '模式由固件决定，界面不再提供切换'),
 ('UBNT 风格 · WDS/AP（独立主题）', 'UBNT 风格 · ' + SHORT + '（独立主题）'),
 ('一个固件内置双模式，切完菜单与界面自动跟着换', '模式已由固件固化，无需切换'),
 ('出厂按模式：AP 模式 AP / WDS 模式 WDS-Z（主客同名）', BR['ssid']),
 ('模式 / WDS / AP 无线 / 射频 / 网络 / 维护 全在这', BR['setup'] + ' / 无线 / 射频 / 网络 / 维护 全在这'),
 ('三入口共存', '普通界面 ⇄ 系统界面'),
 ('切换会清 LuCI 菜单缓存 + reload uhttpd + 重跑首启配置，<b>不重启机器</b>；'
  '2 秒后自动打开对应界面，主题「状态」菜单也只显示当前模式那一套。',
  '模式由固件决定，本界面不提供模式切换；需要另一种模式请刷对应固件。'),
 ('AP 包升 AP 包、WDS 包升 WDS 包，模式不会变。', '本固件升级后模式与配置原样不变。'),
 ('AP ⇄ WDS 模式切换', '模式切换'),
 ('AP⇄WDS 切换', '模式切换'),
 ('AP 模式 AP / WDS 模式 WDS-Z', '出厂 SSID 随固件模式'),
]

# ★ r29.64u：SSH / 串口 banner 的第 3 行按固件模式归一。
#   仓库源文件只保留中性模板（不含旧「双模式单包 / 2.4G 20/40」口径），
#   装配期按 variant 换成准确文案：WDS 明写 2.4G 已关闭，AP 明写双频。
#   纯文字替换，不动任何 uci / 服务 / 无线开关；brand-only 二次调用幂等。
BANNER_NEUTRAL = '  │  模式由固件固化 · 5.8G 160MHz · 纯二层桥     │'
BANNER_BY_MODE = {
    'ap':  '  │  AP 模式 · 2.4G/5.8G 双频 · 5.8G 160MHz      │',
    'wds': '  │  WDS 网桥 · 仅 5.8G 160MHz · 2.4G 已关闭     │',
}

def apply_brand(t):
    for a, b in BRAND_MAP:
        t = t.replace(a, b)
    t = t.replace(BANNER_NEUTRAL, BANNER_BY_MODE[v])
    return t

# ─────────────────────────────────────────────────────────────────────────
# r29.64f · 未保存标红 + 重启/升级前提示保存
#   设计约束（= 仓库第一原则）：纯前端、零新增文件、零新增包、零常驻进程、
#   零额外请求、零轮询；只在用户真实输入时置脏；iframe 销毁时注销 hook，
#   长时间反复切页不累积闭包。保存成功（/save 返回 ok）自动清脏。
# ─────────────────────────────────────────────────────────────────────────
DIRTY_GUARD = r"""(function(){
  var D=document;
  var TOP=(function(){try{return window.top||window}catch(e){return window}})();
  var ST=TOP.__vs010Dirty||(TOP.__vs010Dirty={v:false,hooks:[]});
  var BAR=null,OVL=null;
  var RE=/(重启|升级|刷入|reboot|upgrade|sysupgrade|恢复出厂|恢复默认|重置|factory)/i;

  function paint(v){
    var sb=D.getElementById('f_save');
    if(sb) sb.style.outline=v?'2px solid #ff6b6b':'';
    if(window!==TOP) return;                 /* 红条只在最外层文档显示一次 */
    if(v){
      if(!BAR){
        BAR=D.createElement('div'); BAR.id='vs010DirtyBar';
        BAR.setAttribute('style','position:fixed;right:16px;top:14px;z-index:2147483000;'+
          'max-width:min(460px,calc(100vw - 32px));padding:10px 14px;background:#7f1d1d;color:#fff;'+
          'border:1px solid #ff6b6b;border-radius:10px;box-shadow:0 6px 22px rgba(0,0,0,.55);'+
          'display:flex;gap:9px;align-items:center;flex-wrap:wrap;'+
          'font:700 13px/1.5 -apple-system,"WenQuanYi Micro Hei",sans-serif');
        BAR.innerHTML='<span style="font-size:15px;color:#ffb4b4">●</span>'+
          '<span>有未保存的修改，请先点「保存」</span>'+
          '<span style="opacity:.85;font-weight:400">重启 / 升级会丢失未保存的修改</span>';
        (D.body||D.documentElement).appendChild(BAR);
      }
      BAR.style.display='flex';
    } else if(BAR){ BAR.style.display='none'; }
  }
  ST.hooks.push(paint);
  /* iframe 切走即销毁：必须注销 hook，否则长时间反复切页会累积闭包 */
  window.addEventListener('pagehide',function(){
    var i=ST.hooks.indexOf(paint); if(i>=0) ST.hooks.splice(i,1);
  });
  function broadcast(){
    for(var i=0;i<ST.hooks.length;i++){try{ST.hooks[i](ST.v)}catch(e){}}
  }
  function set(v){ if(ST.v===v) return; ST.v=v; broadcast(); }
  function dirty(){ return !!ST.v; }
  function mark(){ set(true); }
  function clear(){ set(false); hideOverlay(); }

  /* 只有用户真实输入才置脏：JS 赋值 / 30s 轮询不会触发 input|change → 零误报 */
  function onEdit(e){
    var t=e.target; if(!t||t.disabled||t.readOnly) return;
    var tag=(t.tagName||'').toLowerCase();
    if(tag!=='input'&&tag!=='select'&&tag!=='textarea') return;
    if(/hidden|button|submit|file/.test(t.type||'')) return;
    mark();
  }
  D.addEventListener('input',onEdit,true);
  D.addEventListener('change',onEdit,true);

  /* 保存成功自动清脏：不消费原响应体，clone 后读一次，零额外请求 */
  var _fetch=window.fetch;
  if(_fetch){
    window.fetch=function(u,o){
      var url=String((u&&u.url)||u||'');
      var pr=_fetch.apply(this,arguments);
      if(/\/save(\?|$)/.test(url) && pr && pr.then){
        return pr.then(function(r){
          try{ r.clone().json().then(function(j){ if(j&&j.ok) clear(); }).catch(function(){}) }catch(e){}
          return r;
        });
      }
      return pr;
    };
  }
  /* LuCI cbi 表单提交 = 用户已执行保存动作 → 清脏；重启类表单则拦截 */
  D.addEventListener('submit',function(e){
    var f=e.target||{}, a=(f.action||'')+' '+(f.getAttribute&&f.getAttribute('onsubmit')||'');
    if(RE.test(a)&&dirty()){ warn(e); return; }
    clear();
  },true);

  function hideOverlay(){ if(OVL&&OVL.parentNode) OVL.parentNode.removeChild(OVL); OVL=null; }
  function warn(e,el){
    if(e){ e.preventDefault();
      if(e.stopImmediatePropagation) e.stopImmediatePropagation(); else e.stopPropagation(); }
    hideOverlay();
    OVL=D.createElement('div');
    OVL.id='vs010DirtyConfirm';
    OVL.setAttribute('style','position:fixed;inset:0;z-index:2147483647;background:rgba(4,8,16,.82);'+
      'display:flex;align-items:center;justify-content:center;padding:18px');
    var box=D.createElement('div');
    box.setAttribute('style','max-width:440px;background:#1b1220;border:2px solid #ff6b6b;'+
      'border-radius:14px;padding:22px;color:#f4f7ff;box-shadow:0 18px 60px rgba(0,0,0,.7);'+
      'font:14px/1.75 -apple-system,"WenQuanYi Micro Hei",sans-serif');
    box.innerHTML='<h3 style="margin:0 0 10px;color:#ff8f8f;font-size:17px">⚠️ 有未保存的修改</h3>'+
      '<p style="margin:0 0 10px">你刚改了参数但还没保存。<b style="color:#ff6b6b">现在重启 / 升级会丢失，白改了。</b></p>'+
      '<p style="margin:0 0 16px;color:#b9c6da">建议点「返回去保存」，等页面提示保存成功后再重启或升级。</p>';
    var row=D.createElement('div'); row.setAttribute('style','display:flex;gap:10px;flex-wrap:wrap');
    function btn(txt,red,fn){
      var b=D.createElement('button'); b.textContent=txt; b.type='button';
      b.setAttribute('style','flex:1;min-width:130px;padding:9px 12px;border-radius:9px;cursor:pointer;'+
        'font-weight:700;font-size:13px;border:1px solid '+(red?'#ff6b6b':'#4a6a95')+';'+
        'background:'+(red?'rgba(248,113,113,.16)':'rgba(138,180,255,.16)')+';'+
        'color:'+(red?'#ffb4b4':'#cfe0ff'));
      b.onclick=fn; row.appendChild(b);
    }
    btn('← 返回去保存',false,function(){ hideOverlay(); });
    btn('放弃修改并继续',true,function(){
      clear();
      if(el){ try{ el.click(); }catch(e2){ if(el.href) TOP.location.href=el.href; } }
    });
    box.appendChild(row); OVL.appendChild(box);
    (D.body||D.documentElement).appendChild(OVL);
  }

  /* 重启 / 升级 / 刷入 / 恢复出厂：捕获阶段拦截，连内联 onclick 一起挡住 */
  D.addEventListener('click',function(e){
    if(!dirty()) return;
    var el=e.target;
    while(el&&el!==D){
      var h=(el.tagName||'').toLowerCase();
      if(h==='a'||h==='button'||h==='form'||(h==='input'&&/submit|button/.test(el.type||''))) break;
      el=el.parentNode;
    }
    if(!el||el===D) return;
    var g=el.getAttribute?el.getAttribute.bind(el):function(){return ''};
    var txt=(el.textContent||'')+' '+(el.value||'')+' '+(g('href')||'')+' '+(g('onclick')||'')+' '+
            (g('action')||'')+' '+(g('data-k')||'');
    if(RE.test(txt)||/(upgrade|reboot|flash)/i.test(txt)) warn(e,el);
  },true);

  /* 刷新 / 关闭 / 离开前也要拦 */
  window.addEventListener('beforeunload',function(e){
    if(!dirty()) return;
    var m='有未保存的修改，重启 / 升级 / 离开会丢失。请先点「保存」。';
    e.preventDefault(); e.returnValue=m; return m;
  });

  window.VS010_GUARD={mark:mark,clear:clear,isDirty:dirty};
  paint(ST.v);
})();"""

GUARD_TARGETS = [
    'www/index.html',                       # 门户（顶层，红条落这里）
    'www/ap/index.html',                    # AP 普通界面
    'www/bridge/index.html',                # WDS 普通界面
    'www/cgi-bin/vs010-upgrade',            # 固件升级页（重启前）
    'usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm',  # LuCI 后台所有页面
]

def inject_guard():
    """幂等：装配树里每个可改配置的页面都带守卫；不新增任何仓库文件。"""
    n = 0
    for rel in GUARD_TARGETS:
        f = root / rel
        if not f.is_file():
            continue
        try:
            t = f.read_text('utf8')
        except (UnicodeDecodeError, OSError):
            continue
        if 'vs010DirtyGuard' in t:
            continue
        snip = '<script id="vs010DirtyGuard">\n' + DIRTY_GUARD + '\n</script>\n'
        i = t.rfind('</body>')
        if i < 0:
            # Lua footer 模板 / 无 body 的片段：直接追加到末尾
            t = t.rstrip() + '\n' + snip
        else:
            t = t[:i] + snip + t[i:]
        f.write_text(t, 'utf8')
        n += 1
    return n


# ★ r29.64d：另一模式的【导航入口】与【点名另一模式的说明文案】也一并清掉。
#   刷 AP 包就看不到「网桥状态 / WDS 网桥模式…」，刷 WDS 包就看不到「AP 状态 / AP 模式…」。
OTHER_LINK = '/ap/' if v == 'wds' else '/bridge/'
OTHER_MAP = {
 'wds': [
  ('← 返回网桥/AP 状态', '← 返回网桥状态页'),
  ("MODE==='wds'?'WDS 网桥':'AP 模式'", "'WDS 网桥'"),
  ("(MODE==='ap'?'AP':'WDS 网桥')", "'WDS 网桥'"),
  ("(MODE==='ap'?'AP 状态':'网桥状态')", "'网桥状态'"),
  ('普通 AP 模式 · 不是 WDS 网桥', 'WDS 网桥 · 专用固件'),
  ('；AP 模式可在「⑥ DHCP 服务」开启，内网始终只允许一台 DHCP', '；如需开启请刷对应模式固件，内网始终只允许一台 DHCP'),
  ('；AP 模式可在「⑥ DHCP 服务」按需开启，内网始终只允许一台 DHCP', '；如需开启请刷对应模式固件，内网始终只允许一台 DHCP'),
  ('⚠ <b>当前是 WDS 网桥模式</b>：5G 只跑 WDS 回程单 VAP、2.4G 已关闭（仅 5G 桥接），手机/电脑搜不到普通 SSID 属设计如此；要普通 WiFi 请把 ① 拨到「AP 模式」并保存。',
   '⚠ <b>当前是 WDS 网桥模式</b>：5G 只跑回程单 VAP、2.4G 已关闭（仅 5G 桥接），手机/电脑搜不到普通 SSID 属设计如此；模式由固件固化，无需切换。'),
  ("(IS_AP?'AP 控制台':'网桥状态')", "'网桥状态'"),
  ('切到 AP 模式后才能开启', '本模式不允许开启'),
  ('AP 模式可在「常用设置 → ⑥ DHCP 服务」按需开启', '如需开启请刷对应模式固件'),
  ('AP 模式可在「⑥ DHCP 服务」开启', '如需开启请刷对应模式固件'),
  ('仅 AP 模式可用', '仅对应模式可用'),
  ('仅 AP 模式可开 · 地址池 / 租期 · 网桥模式硬禁止', '地址池 / 租期 · 本模式硬禁止 DHCP 服务端'),
  ('<b>仅 AP 模式可用</b>；网桥模式后台硬禁止。', '<b>本模式硬禁止</b>；后台不开放 DHCP 服务端。'),
  ('完整状态页：<a href="/bridge/">/bridge/</a> 与 <a href="/ap/">/ap/</a>；',
   '完整状态页：<a href="/bridge/">/bridge/</a>；'),
  ('<a href="/ap/"><b>↗</b>AP 状态</a>', ''),
  ("    ['/ap/','≋','AP 状态'],\n", ''),
  ("      ['/ap/','≋ AP 状态'],\n", ''),
 ],
 'ap': [
  ('← 返回网桥/AP 状态', '← 返回 AP 状态页'),
  ("MODE==='wds'?'WDS 网桥':'AP 模式'", "'AP 模式'"),
  ("(MODE==='ap'?'AP':'WDS 网桥')", "'AP'"),
  ("(MODE==='ap'?'AP 状态':'网桥状态')", "'AP 状态'"),
  ('普通 AP 模式 · 不是 WDS 网桥', 'AP 模式 · 专用固件'),
  ('⚠ <b>当前是 WDS 网桥模式</b>：5G 只跑 WDS 回程单 VAP、2.4G 已关闭（仅 5G 桥接），手机/电脑搜不到普通 SSID 属设计如此；要普通 WiFi 请把 ① 拨到「AP 模式」并保存。',
   '⚠ <b>当前是 AP 模式</b>：2.4G / 5G 均广播普通 SSID，手机/电脑可直接连接；模式由固件固化，无需切换。'),
  ("(IS_AP?'AP 控制台':'网桥状态')", "'AP 控制台'"),
  ('刷 WDS 网桥固件', '刷对应模式固件'),
  ('需要桥接请刷 WDS 网桥固件', '需要桥接请刷对应模式固件'),
  ('仅 AP 模式可开 · 地址池 / 租期 · 网桥模式硬禁止', '🔴 本机 DHCP 服务端全模式永久关闭；内网只允许上级一台 DHCP'),
  ('<b>仅 AP 模式可用</b>；网桥模式后台硬禁止。', '<b>本模式硬禁止 DHCP 服务端</b>；内网只允许上级一台 DHCP。'),
  ('WDS 网桥模式本机服务端被硬禁止，AP 模式可在「常用设置 → ⑥ DHCP 服务」按需开启。',
   '本机 DHCP 服务端在 AP、WDS 全模式永久关闭；内网只允许上级一台 DHCP。'),
  ('；WDS 网桥模式后端硬禁止开启，AP 模式可在「常用设置 → ⑥ DHCP 服务」按需开启。',
   '；本机 DHCP 服务端全模式永久关闭。'),
  ('🔴 WDS 网桥主 / 客户端两端硬禁止 DHCP 服务端；', '🔴 本机 DHCP 服务端全模式永久关闭；'),
  ('完整状态页：<a href="/bridge/">/bridge/</a> 与 <a href="/ap/">/ap/</a>；',
   '完整状态页：<a href="/ap/">/ap/</a>；'),
  ('<a href="/bridge/"><b>↗</b>网桥状态</a>', ''),
  ("    ['/bridge/','⇄','网桥状态'],\n", ''),
  ("      ['/bridge/','⇄ 网桥状态'],\n", ''),
 ],
}[v]

LINK_RE = re.compile(r'<a\b[^>]*href=["\']' + re.escape(OTHER_LINK) + r'["\'][^>]*>.*?</a>',
                     re.S | re.I)

def other_clean(t):
    t = LINK_RE.sub('', t)
    for a, b in OTHER_MAP:
        t = t.replace(a, b)
    return t


BAR = '''
<div id="vs010-switchbar" style="display:flex;flex-wrap:wrap;gap:6px;align-items:center;
 padding:8px 12px;background:rgba(11,20,34,.92);border-bottom:1px solid rgba(138,180,255,.18);
 font:12px/1.5 -apple-system,'WenQuanYi Micro Hei',sans-serif;position:relative;z-index:20">
 <b style="color:#8ab4ff;font-size:11px;letter-spacing:.5px">{FULL}</b>
 <a href="{HERE}" style="color:#cfe0ff;text-decoration:none;padding:4px 10px;border-radius:999px;
   background:rgba(138,180,255,.12);border:1px solid rgba(138,180,255,.3)">▤ 状态</a>
 <a href="/cgi-bin/luci/" target="_top" style="color:#cfe0ff;text-decoration:none;padding:4px 10px;border-radius:999px;
   background:rgba(138,180,255,.12);border:1px solid rgba(138,180,255,.3)">↗ 高级后台（UBNT 界面）</a>
 <a id="vs010-auth" href="/cgi-bin/luci/" target="_top" style="color:#86efac;text-decoration:none;padding:4px 10px;
   border-radius:999px;background:rgba(74,222,128,.12);border:1px solid rgba(74,222,128,.3)">🔑 登录 LuCI</a>
</div>
<script>
(function(){{
 fetch('/cgi-bin/luci/admin/status/vs010_setup/probe?_='+Date.now(),
       {{credentials:'same-origin',cache:'no-store'}})
  .then(function(r){{return r.json()}}).then(function(j){{
    var b=document.getElementById('vs010-auth'),s=document.getElementById('vs010-authstate');
    if(b){{b.href=j.ok?'/cgi-bin/luci/admin/logout':'/cgi-bin/luci/';
           b.textContent=j.ok?'🔑 已登录 · 退出':'🔑 登录 LuCI';}}
    if(s) s.textContent=j.ok?'已登录 · 两界面均可保存设置':'未登录 · 只读';
  }}).catch(function(){{}});
}})();
</script>
'''.format(HERE=HERE, FULL=FULL, MODE=MODE)


# ★ r29.65ci：用户要求「仿UBNT 作为默认 + 外加一个高级后台，其它不要了」。
#   BAR 是历史三入口互访条（保留常量供护栏/取证），装配期一律换成 BAR_MIN：
#   普通界面 / ubnt 页顶部只出现「高级后台」一个胶囊，不再互相套娃。
BAR_MIN = '''
<div id="vs010-switchbar" style="display:flex;gap:6px;align-items:center;
 padding:6px 12px;background:rgba(11,20,34,.92);border-bottom:1px solid rgba(138,180,255,.18);
 font:12px/1.5 -apple-system,'WenQuanYi Micro Hei',sans-serif;position:relative;z-index:20">
 <a id="vs010-auth" href="/cgi-bin/luci/" target="_top" style="color:#cfe0ff;text-decoration:none;padding:4px 10px;border-radius:999px;
   background:rgba(138,180,255,.12);border:1px solid rgba(138,180,255,.3)">↗ 高级后台</a>
</div>
<script>
(function(){
 fetch('/cgi-bin/luci/admin/status/vs010_setup/probe?_='+Date.now(),
       {credentials:'same-origin',cache:'no-store'})
  .then(function(r){return r.json()}).then(function(j){
    var b=document.getElementById('vs010-auth');
    if(b && j.ok) b.textContent='↗ 高级后台（已登录）';
  }).catch(function(){});
})();
</script>
'''

def drop_other_links(text):
    out = []
    for line in text.splitlines(keepends=True):
        if ('href="' + OTHER + '"') in line and '<a ' in line:
            continue
        out.append(line)
    return ''.join(out)

def mode_truth():
    # ★ R158 · 模式真源落盘（此前全仓【从未写过】/etc/vs010/profile）
    #   5 个后台视图/控制器 + vs010-status-snapshot + vs010-wds-firstboot 全读它；
    #   缺文件时一律回落 "wds" → AP 固件的高级后台照样显示「WDS 网桥 / WDS 主」，
    #   WDS 首启下发也会在 AP 固件里误跑。装配期按 variant 写死，仓库源零改动。
    d = root / 'etc/vs010'
    d.mkdir(parents=True, exist_ok=True)
    (d / 'profile').write_text(v + '\n', 'utf8')
    (d / 'variant').write_text(v + '\n', 'utf8')
    (d / 'mode').write_text(v + '\n', 'utf8')
    print('[variant-tune] %s mode-truth：/etc/vs010/profile|variant|mode 三者均为 %s' % (v, v))

def setup_page():
    # ★ R158 · 按模式装「常用设置」页（此前 files.ap / files.wds 两套从未进装配树）
    #   vs010.lua 的 action_setup_page() render("admin_vs010/setup")，模板缺失 → 500。
    #   两份源路径相同，只能由装配期按 variant 二选一，不能进 files.manifest。
    sb = pathlib.Path(__file__).resolve().parent.parent
    src = sb / ('files.' + v) / 'usr/lib/lua/luci/view/admin_vs010/setup.htm'
    assert src.is_file(), '缺本模式 setup.htm：' + str(src)
    dst = root / 'usr/lib/lua/luci/view/admin_vs010/setup.htm'
    dst.parent.mkdir(parents=True, exist_ok=True)
    dst.write_text(src.read_text('utf8'), 'utf8')
    print('[variant-tune] %s setup-page：admin_vs010/setup.htm 已按模式装入（零交叉）' % v)

NAV_OTHER = '/ap/' if v == 'wds' else '/bridge/'

def navigation_pass():
    # ★ R158 · 高级后台 ↔ 运行界面互通 + 杜绝另一模式乱嵌入。
    #   workflow 在装配末段 rm -rf www/ap www/bridge www/ubnt，但 LuCI 视图里
    #   仍有大量 href="/ap/" / href="/bridge/" 与 iframe src 指向这些已删目录：
    #   点「返回状态页」404、iframe 空白，且另一模式的页签/文案还留在后台里。
    #   统一归一到根页 "/"（ubnt-index.html 单页界面，按 variant 自显 AP / WDS）。
    #   🔴 只动装配树，仓库源保留中性模板字面。
    for p in root.rglob('*'):
        if not p.is_file() or p.suffix.lower() not in ('.htm', '.html', '.lua', '.js', '.css', '.sh'):
            continue
        try:
            t = p.read_text('utf8')
        except (UnicodeDecodeError, OSError):
            continue
        o = t
        # ① 另一模式的 iframe 整块删除（套娃根因）
        t = re.sub(r'<iframe\b[^>]*src=["\']' + re.escape(NAV_OTHER) +
                   r'["\'][^>]*>.*?</iframe>', '', t, flags=re.S | re.I)
        # ② 本模式与另一模式的目录链接/src 一律指向根页
        for d in ('/ap/', '/bridge/', '/ubnt/'):
            t = re.sub(r'(href|src|action)=(["\'])' + re.escape(d) + r'\2',
                       r'\1\2/\2', t)
            t = t.replace('"' + d + '"', '"/"').replace("'" + d + "'", "'/'")
        # ③ 文案归一：不再出现另一模式的「状态页」字样
        if v == 'ap':
            t = t.replace('网桥状态页', '运行界面').replace('网桥状态', '运行界面')
            t = t.replace('WDS 网桥 · 专用固件', 'AP 模式 · 专用固件')
            t = t.replace('← 返回网桥/AP 状态', '← 返回运行界面')
        else:
            t = t.replace('AP 状态页', '运行界面').replace('AP 状态', '运行界面')
            t = t.replace('AP 模式 · 专用固件', 'WDS 网桥 · 专用固件')
            t = t.replace('← 返回网桥/AP 状态', '← 返回运行界面')
        if t != o:
            p.write_text(t, 'utf8')

def theme_backlink():
    # ★ R158 · 高级后台任何页面都能一键回运行界面（主题 footer 注入一行）
    #   Argon footer.htm 原本只有 LuCI/Argon 外链，没有回本固件的入口。
    f = root / 'usr/lib/lua/luci/view/themes/vs010-ubnt/footer.htm'
    if not f.is_file() or 'vs010-backlink' in f.read_text('utf8'):
        return
    t = f.read_text('utf8')
    link = ('<a id="vs010-backlink" href="/" style="color:#8ab4ff">↩ 返回运行界面</a>')
    anchor = '<a class="luci-link"'
    assert anchor in t, 'footer.htm 缺注入锚点'
    t = t.replace(anchor, link + '\n\t\t\t\t<span class="footer-separator">|</span>\n\t\t\t\t' + anchor, 1)
    f.write_text(t, 'utf8')
    print('[variant-tune] %s theme-backlink：footer.htm 已注入「↩ 返回运行界面」' % v)

def structural():
    mode_truth()
    setup_page()
    # ★ r29.65ai：根页（www/index.html）与门户副本（www/portal.html）里的
    #   断网兜底占位符按本固件 variant 固化 —— AP 版不会错跳 /bridge/。
    for rel in ('www/index.html', 'www/portal.html'):
        f = root / rel
        if f.is_file():
            t = f.read_text('utf8')
            if 'VARIANT_FALLBACK' in t:
                f.write_text(t.replace('VARIANT_FALLBACK', v), 'utf8')
    # ① r29.65ct：独立「仿 UBNT 界面」已取消 —— 高级后台 /cgi-bin/luci/
    #    就是 UBNT 深蓝界面，两者合一；此处的 ubnt 页装配段随界面合并退役。
    #    高级后台=UBNT 界面（合一）；UBNT 皮由 workflow 追加 ubnt-dark.css 完成。

    # ② 本模式普通界面：注入互访条（含登录态），删另一模式残留链接
    pg = root / ('www/ap/index.html' if v == 'ap' else 'www/bridge/index.html')
    t = pg.read_text('utf8')
    t = drop_other_links(t)
    if 'id="vs010-switchbar"' not in t:
        assert '<body' in t, '普通界面缺 body'
        i = t.index('>', t.index('<body')) + 1
        t = t[:i] + '\n' + BAR_MIN + t[i:]
    pg.write_text(t, 'utf8')

    # ③ 设置控制台：隐藏模式切换，WDS 版保留主客切换
    js = root / 'www/vs010-setup.js'
    t = js.read_text('utf8')
    assert "var VARIANT64" not in t
    t = t.replace('(function(){\n',
        "(function(){\n  /* 编译期注入：模式由固件固化，界面不再切 AP/WDS；WDS 主客切换保留 */\n"
        "  var VARIANT64='" + v + "';\n", 1)
    old_nav = "h+='<div class=\"nav\"><a href=\"/bridge/\">网桥状态</a><a href=\"/ap/\">AP 状态</a>'"
    assert old_nav in t, 'setup nav 条不匹配'
    t = t.replace(old_nav, "h+='<div class=\"nav\"><a href=\"" + HERE + "\">" + LABEL + "</a>'", 1)
    # r29.65c：LuCI 内嵌设置页的「高级后台」也整页跳出，不再留在同一壳里
    t = t.replace("+'<a href=\"/cgi-bin/luci/\">⚙ 高级设置后台</a></div>';",
                  "+'<a href=\"/cgi-bin/luci/\" target=\"_top\">⚙ 高级设置后台</a></div>';", 1)
    old_sw = "sw('mode','AP 模式 · .241','WDS 桥接 · 主 .241 / 客 .242',w==='wds')"
    assert old_sw in t, 'mode 开关不匹配'
    t = t.replace(old_sw,
        "(VARIANT64?'<div class=\"hint\">🔒 本固件已固化为 '+VARIANT64.toUpperCase()"
        "+' 模式；AP / WDS 请刷对应固件，不再提供模式切换</div>'"
        ":" + old_sw + ")", 1)
    assert "fd.append('mode',m);fd.append('role',r);" in t
    t = t.replace("fd.append('mode',m);fd.append('role',r);",
                  "if(!VARIANT64)fd.append('mode',m);fd.append('role',r);", 1)
    t = t.replace("location.href=(j.mode==='ap')?'/ap/':'/bridge/';",
                  "location.href=VARIANT64==='ap'?'/ap/':'/bridge/';")
    # ① 分组整块换成单模式静态说明（连「切换会 reload uhttpd / 2 秒后跳转」残留一起清掉）
    pat = re.compile(r"    h\+=sec\('① 工作模式'.*?,''\);\n", re.S)
    assert pat.search(t), '① 分组定位失败'
    sec1 = ("    h+=sec('① 工作模式','模式由固件固化，无需切换',\n"
            "      '<div class=\"hint\">🔒 本固件是 <b>" + MODE + "</b>：模式由固件决定，"
            "本界面不提供模式切换；需要另一种模式请刷对应固件。</div>','');\n")
    t = pat.sub(lambda m: sec1, t, count=1)
    # AP 版把「② WDS 主/客户端」整组折叠成提示（控件保留但隐藏，save 不崩）
    if v == 'ap':
        t = t.replace("h+=sec('② WDS 主 / 客户端','左主右客 · 客户端可填桥接目标',",
                      "h+=sec('② 工作模式说明','本固件只做 AP，不提供桥接角色',", 1)
        assert '<div id="sec_wds">' in t
        t = t.replace('<div id="sec_wds">',
            '<div id="sec_wds"><div class="hint">🔒 本固件是 <b>AP 模式</b>：'
            '不涉及桥接主 / 客户端，以下桥接参数不生效；需要桥接请刷 WDS 网桥固件。</div>'
            '<div style="display:none">', 1)
        assert "+scanHtml+'</div>');" in t
        t = t.replace("+scanHtml+'</div>');", "+scanHtml+'</div></div>');", 1)
    t = t.replace('🔴 WDS 网桥主 / 客户端两端硬禁止 DHCP 服务端；切到 AP 模式后可在此开启，内网始终只允许一台 DHCP。',
                  BR['dhcp'])
    t = t.replace('🔴 WDS 网桥主 / 客户端两端硬禁止 DHCP 服务端；AP 模式可在「⑥ DHCP 服务」开启，内网始终只允许一台 DHCP',
                  BR['warn'])
    # ★ r29.64f：r29.64d 把 mode 开关换成静态提示后，f_mode 元素不再存在；
    #   vis() / save() 仍直接读 .checked → 页面初始化就抛 TypeError、点保存白改。
    #   用 VARIANT64 兜底，且保留旧版单包路径（控件在时照旧）。
    _old_m = "var m=document.getElementById('f_mode').checked?'wds':'ap';"
    _new_m = "var m=VARIANT64||((document.getElementById('f_mode')||{}).checked?'wds':'ap');"
    assert t.count(_old_m) == 2, 'f_mode 引用数异常'
    t = t.replace(_old_m, _new_m)
    js.write_text(t, 'utf8')
    inject_guard()
    navigation_pass()

def brandpass():
    # ④ 全装配树清掉「AP/WDS 并列品牌」，刷哪个包只显示哪个模式
    for p in root.rglob('*'):
        if not p.is_file():
            continue
        if p.suffix.lower() in ('.png','.jpg','.jpeg','.webp','.gif','.bin','.zip','.pyc','.gz','.ubi'):
            continue
        try:
            t = p.read_text('utf8')
        except (UnicodeDecodeError, OSError):
            continue
        nt = other_clean(apply_brand(t))
        if nt != t:
            p.write_text(nt, 'utf8')

def loginpass():
    # ⑤ 登录页按模式分开（图标字母 / 主色 / 品牌 / 标题 / 模式徽标）
    au = root / 'usr/lib/lua/luci/view/sysauth.htm'
    t = au.read_text('utf8')
    assert 'vsMark' in t
    t = t.replace('<div class="vsMark">U</div>', '<div class="vsMark">' + BR['mark'] + '</div>')
    if v == 'wds':
        t = t.replace('#00a6c0,#0064a8', BR['btn']).replace('#00a6c0,#0069b4', BR['btn'])
        t = t.replace('rgba(0,150,190,.28)', 'rgba(47,123,255,.30)')
        t = t.replace('rgba(0,120,170,.28)', 'rgba(47,123,255,.30)')
        t = t.replace('border-color:#00a6c0', 'border-color:#2f7bff')
        t = t.replace('rgba(0,166,192,.16)', 'rgba(47,123,255,.18)')
        t = t.replace('rgba(0,166,192,.09)', 'rgba(47,123,255,.11)')
        t = t.replace('#9fd7e4', '#a9c8ff')
        t = t.replace('rgba(0,151,167,.22)', 'rgba(47,123,255,.20)')
    if 'class="vsMode"' not in t:
        t = t.replace('<h1>登录设备管理</h1>',
                      '<h1>登录设备管理</h1><div class="vsMode">' + MODE + ' · 专用固件</div>')
        t = t.replace('.vsCard h1{font-size:18px;font-weight:600;margin-bottom:6px}',
            '.vsCard h1{font-size:18px;font-weight:600;margin-bottom:6px}\n'
            '.vsMode{display:inline-block;font-size:11px;font-weight:700;letter-spacing:.4px;'
            'margin-bottom:14px;padding:3px 11px;border-radius:999px;color:' +
            ('#00a6c0' if v == 'ap' else '#2f7bff') + ';'
            'background:rgba(255,255,255,.05);border:1px solid ' +
            ('#00a6c0' if v == 'ap' else '#2f7bff') + '55}')
    au.write_text(t, 'utf8')

def theme_login_embed():
    # ★ r29.64e：把单模式 UBNT 登录卡片内嵌进 vs010-ubnt 主题，
    #   并删掉 view/ 根目录的独立覆盖页 —— 固件里不再有「单独登录界面」。
    #   LuCI 登录 render("sysauth") 会解析到主题目录下的模板（纯 HTML，零 Lua 标签），
    #   登录系统后台后就是 UBNT 主题界面；不新增任何页面、不新增入口、不新增守护。
    src = root / 'usr/lib/lua/luci/view/sysauth.htm'
    dst = root / 'usr/lib/lua/luci/view/themes/vs010-ubnt/sysauth.htm'
    if src.is_file():
        t = src.read_text('utf8')
        assert 'luci_username' in t and 'luci_password' in t, '登录页表单字段缺失'
        assert '<%' not in t, '登录页混入 Lua 模板标签（会有 upvalue nil 500 风险）'
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_text(t, 'utf8')
        src.unlink()
        act = '内嵌完成（源已删）'
    else:
        assert dst.is_file(), '独立登录页与主题内嵌登录页都不存在'
        assert 'vsMark' in dst.read_text('utf8'), '主题登录模板不是 UBNT 卡片'
        act = '已内嵌（幂等跳过）'
    # 装配树里绝不允许再出现「单独登录界面」
    assert not src.exists(), '单独登录界面仍在：' + str(src)
    print('[variant-tune] %s theme-login：登录卡片已进 vs010-ubnt 主题 / 单独登录界面已移除（%s）' % (v, act))

if BRAND_ONLY:
    brandpass()
    theme_login_embed()
    theme_backlink()        # ★ R158：主题 footer 在 PYREWRITE 之后才存在
    navigation_pass()       # ★ R158：模板生成后再清一次残留的另一模式链接
    inject_guard()          # 主题 footer 在 PYREWRITE 之后才存在，这里补齐 LuCI 后台
    print('[variant-tune] %s brand-only：主题模板/后台页脚品牌已按 %s 归一 / 登录页已内嵌主题' % (v, FULL))
else:
    structural()
    brandpass()
    loginpass()
    print('[variant-tune] %s：品牌=%s / 登录页图标=%s / 普通界面=%s / 高级后台=UBNT 界面；'
          '另一模式页面+CGI+链接全清；模式切换隐藏 / 未保存守卫已注入 / WDS 主客%s' %
          (v, FULL, BR['mark'], HERE, '保留' if v == 'wds' else '折叠为提示'))
