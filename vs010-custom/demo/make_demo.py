#!/usr/bin/env python3
# r29.65al · 界面演示生成器（重建）
#
# 旧版致命问题：R=Path('_r28/sourcebuild/files/www') —— 仓库里根本没有 _r28，
# 于是 demo/ap.html / bridge.html 一直是 r28 老快照：defaults txpower='auto'、
# STATE 里没有 ht24、theme 还是 argon、mock 功率 20/23 dBm。用户看 demo/ap.png
# 以为「AP 界面无线设置只有 5G 频宽、没有 2.4G」，其实是预览图没跟上真实页面。
#
# 本版：所有素材从【当前真实编译树】读，路径基于 __file__ 与仓库布局，
# 在任何 cwd 下都能跑；STATE/defaults 与真实 vs010-apply-config 的出厂值一致。
import pathlib, json, shutil

D = pathlib.Path(__file__).resolve().parent
R = D.parent / 'sourcebuild/files/www'
assert R.is_dir(), '找不到真实界面树 %s' % R
JS = (R / 'vs010-setup.js').read_text()
assert "ht24:'HT40'" in JS and "txpower:'28'" in JS, '真实 setup.js 缺 2.4G 频宽/28 dBm，请排查'
assert "'2.4G 频宽'" in JS, '真实 setup.js 缺 2.4G 频宽控件'

LINKS = {"ok":1,"links":[
  {"lan":"内网LAN1","if":"eth0","speed":1000,"duplex":"full","src":"phy"},
  {"lan":"内网LAN2","if":"eth1","speed":1000,"duplex":"full","src":"phy"}],
 "wifi_temp":{"c":46,"has":True,"src":"ath11k phy0 thermal"},
 "net":{"admin_ip":"172.10.10.241","proto":"static","link_local":"169.254.240.1/16",
  "bridge":{"name":"br-lan","members":"eth0 eth1","stp":"0"},"dhcp_server":"off",
  "gateway":"172.10.8.1","dns":"172.10.8.1","firewall":"已彻底关闭",
  "ipv6":"0","mode":"wds","host":"WDS-Z","board":"cucc_vs010","role":"ap",
  "mgmt_entry":"172.10.10.241"}}
SYS = {"cpu_usage_pct":18,"mem_used_pct":42,"temp_has":True,"temp_c":54,
 "cpu_has_freq":True,"cpu_mhz":864,"cpu_mhz_min":216,"cpu_mhz_max":864,"cpu_cores":2,
 "load1":0.12,"load5":0.18,"load15":0.15,"mem_has":True,"mem_avail":"236 MB",
 "mem_avail_kb":241664,"mem_total":"512 MB","mem_used":"276 MB","swap_total_kb":0,
 "wifi_temp_c":"46 °C"}
BRIDGE = {"ok":1,"refresh":10,"host":"WDS-Z","model":"cucc_vs010 / VS010","admin_ip":"172.10.10.241",
 "uptime":"2 天 04:17","time":"2026-12-06 15:42:08","time_synced":True,"sys":SYS,
 "bridge":{"name":"br-lan","members":"eth0 eth1","stp":"0"},
 "wds":{"role":"ap","iface":"ath1","mode":"ap/wds","ssid":"WDS-Z",
  "peer_mac":"aa:bb:cc:dd:ee:ff","peer_ip":"172.10.10.242","peer_ping_ok":True,"associated":True},
 "rf":{"has_signal":True,"signal":-52,"quality_pct":84,"quality":"优","signal_avg":-53,
  "noise":-96,"snr":43,"link_budget_db":21,"dist_text":"约 12 m","dist_note":"信号良好",
  "tx_mbps":866,"rx_mbps":780,"width":"160 MHz","mcs":"11","channel":"36","freq":5180,
  "txpower":28,"tx_packets":12093,"retry_pct":1.2,"retries":145,"failed":2,"inactive_ms":120},
 "stations":[],"diag":{"phy_count":2,"phy_list":"phy0 / phy1","modules":"ath11k / qca-nss-dp",
  "dt_board_id":"0x24 / 0x60","dt_bdf_addr":"0x1000 / 0x26800","role":"ap","role_note":"WDS 主",
  "hint":"BDF 来自本机 ART","dmesg":"ath11k: board-2.bin loaded"},
 "accel":{"state":"未启用","nss_drv":1,"qca_wifi":1,"ath11k":1,"hint":"纯二层桥不做三层转发",
  "modules":"qca-nss-dp","rules":"0","dmesg":"ok"},
 "switch":{"dev":"switch0","type":"QCA8337"},"build":"5.4-r29.65al-20261206",
 "gateway":"172.10.8.1","dns":"172.10.8.1","board":"cucc_vs010",
 "notes":["WDS 主 / 客户端两端都绝不能开 DHCP 服务端","只读状态无需登录；修改配置需登录"]}
AP = {"ok":1,"model":"cucc_vs010 / VS010","admin_ip":"172.10.10.241","uptime":"1 天 09:33",
 "time":"2026-12-06 15:42:08","sys":SYS,"build":"5.4-r29.65al-20261206",
 "radios":[{"band":"2.4G","ssid":"AP-2G","channel":"auto","htmode":"HT40","txpower":28,
   "clients":[{"mac":"aa:bb:cc:11:22:33","signal":-48,"pct":88}]},
  {"band":"5G","ssid":"AP-5G","channel":"36","htmode":"HT160","txpower":28,
   "clients":[{"mac":"aa:bb:cc:44:55:66","signal":-55,"pct":76}]}],
 "guard":{"enabled":True,"mode":"kick","rssi":-70,"timeout":10,"log":"弱信号剔除守护运行中"},
 "bdf":{"board_id":"0x24 / 0x60","file":"board-2.bin","size":"131156 B","hint":"本机 ART 校准"},
 "accel":{"state":"未启用","hint":"哑 AP 不做三层转发"},
 "dhcp_server":"off","gateway":"172.10.8.1","dns":"172.10.8.1","ipv6":"0",
 "firewall":"已彻底关闭","host":"AP","board":"cucc_vs010",
 "proto":"static","link_local":"169.254.240.1/16",
 "bridge":{"name":"br-lan","members":"eth0 eth1","stp":"0"}}

# ★ 与真实 vs010-apply-config 的 defaults 逐项对齐（含 ht24 / 28 dBm / UBNT 主题 / 公网 NTP）
DEFAULTS = {"ap_ssid":"AP","ap_key":"AP123456","wds_ssid":"WDS-Z","wds_key":"WDS123456",
 "ch5g":"auto","ch24g":"auto","htmode":"HT160","ht24":"HT40","txpower":"28","wmm":"1","mumimo":"1",
 "weak_rssi":"-70","weak_timeout":"10","mgmt_ip":"172.10.10.241","mgmt_mask":"255.255.252.0",
 "stp":"0","ntp_server":"172.10.10.254","ntp_interval":"300","theme":"vs010-ubnt"}
STATE = dict(DEFAULTS, ok=1, mode="wds", role="ap", ip="172.10.10.241",
 ap2_ssid="", ap2_key="", ap5_ssid="", ap5_key="", peer_ssid="", peer_key="", peer_bssid="",
 hostname="WDS-Z", defaults=DEFAULTS)

MOCK = """<script>
/* 演示用：把 CGI 请求映射到内置样例数据，页面本身零改动（r29.65al 同步真实出厂值） */
(function(){
  var DATA=__DATA__;
  window.fetch=function(url,opt){
    url=String(url||''); var d;
    if(url.indexOf('/cgi-bin/vs010?')>=0) d=DATA.mode||{ok:1,mode:'wds'};
    else if(url.indexOf('vs010_setup/probe')>=0) d={ok:1};
    else if(url.indexOf('vs010_setup/state')>=0) d=DATA.state;
    else if(url.indexOf('vs010-links')>=0) d=DATA.links;
    else if(url.indexOf('cgi-bin/bridge')>=0) d=DATA.bridge;
    else if(url.indexOf('cgi-bin/apstatus')>=0) d=DATA.ap;
    else if(url.indexOf('cgi-bin/vs010')>=0) d=DATA.mode||{ok:1,mode:'wds'};
    else d={ok:1};
    return Promise.resolve({ok:true,status:200,json:function(){return Promise.resolve(d)},
      text:function(){return Promise.resolve(JSON.stringify(d))}});
  };
})();
</script>"""
BANNER = ('<div style="position:sticky;top:0;z-index:999;background:#7a5cf0;color:#fff;'
          'padding:6px 12px;font-size:12px;text-align:center">'
          '🎬 r29.65al 界面演示 · 内置样例数据（非真实设备）· 与当前编译树逐字同步</div>')

for pg, mode in [('bridge','wds'), ('ap','ap')]:
    s = (R / pg / 'index.html').read_text()
    assert '<script src="../vs010-setup.js"></script>' in s, '%s 缺 setup.js 引用' % pg
    s = s.replace('<script src="../vs010-setup.js"></script>',
                  '<script>\n' + JS + '\n</script>', 1)
    # ★ r29.65al：STATE.mode 必须与该页 CGI 的 mode 一致。旧版共用 wds，
    #    导致 ap.html 里 ① 显示 AP 模式、③ 却被 toggle 隐藏 → 空标题卡片。
    state = dict(STATE, mode=mode, hostname=('AP' if mode=='ap' else 'WDS-Z'),
                 ap_ssid=('AP' if mode=='ap' else 'WDS-Z'))
    links = json.loads(json.dumps(LINKS)); links['net']['mode']=mode
    # 顶部只读射频自检条（sysBar）读 /cgi-bin/vs010? 的同名响应，补齐字段不再全是「—」
    modeinfo = {"ok":1,"mode":mode,"radios":2,"bdf":2,
       "model":"cucc_vs010 / VS010","kernel":"5.4.164",
       "mem_avail":236,"mem_total":512,
       "ssid":("AP" if mode=='ap' else 'WDS-Z')}
    data = {"mode":modeinfo,"state":state,"links":links,
            "bridge":BRIDGE,"ap":AP}
    inj = MOCK.replace('__DATA__', json.dumps(data, ensure_ascii=False))
    s = s.replace('</head>', inj + '</head>', 1).replace('<body>', '<body>\n' + BANNER, 1)
    (D / (pg + '.html')).write_text(s)
    print('  ✅ demo/%s.html %d B' % (pg, len(s)))

# HTTP 演示站点
SITE = D / 'site'
shutil.rmtree(SITE, ignore_errors=True)
(SITE/'bridge').mkdir(parents=True); (SITE/'ap').mkdir(); (SITE/'cgi-bin').mkdir()
shutil.copyfile(R/'index.html', SITE/'index.html')
shutil.copyfile(D/'bridge.html', SITE/'bridge/index.html')
shutil.copyfile(D/'ap.html', SITE/'ap/index.html')
(SITE/'cgi-bin/vs010').write_text('{"ok":1,"mode":"wds"}')
print('  ✅ demo/site/ 就绪（三机型共用同一套界面，按 AP / WDS 两种设备形态分）')
