#!/usr/bin/env python3
# r29.65aw · LED 行为【真跑】：绿常亮(0.1) → WIFI 数据黄相位(1.1) → 空闲回绿 → 守护干净回收
import os, pathlib, subprocess, sys, tempfile, time, signal, re
S=pathlib.Path(__file__).resolve().parent.parent
T=pathlib.Path(tempfile.mkdtemp(prefix='vs010-led-'))
bad=[]; OWN_PIDS=[]
def ck(c,m):
    if not c: bad.append(m)
def kill_stale_traffic():
    # r29.65aw：只回收【本脚本自己启动】的守护（按各 case 的 pid 文件登记）。
    # 🔴 不再全局扫 /proc —— 那会误杀并行跑的其它自检的守护，导致偶发
    #    「开机不是绿」假红；同时也能防守护继承 stdout 管道把调用方挂住。
    for pid in set(OWN_PIDS):
        try: os.kill(pid,signal.SIGKILL)
        except Exception: pass
def remember_pid(pidf):
    if pidf.exists():
        try: OWN_PIDS.append(int(pidf.read_text().strip()))
        except Exception: pass
def run_case(green,yellow,tag):
    # 🔴 每个 case 用完全独立的 leds / net 目录：上一个 case 写过的 rx/tx 计数
    #    若被下一个 case 的守护一启动就读到，会误判「有流量」立刻点亮黄灯 →
    #    「① 开机不是绿」偶发假红。目录隔离 + 计数从 0 起，彻底消除串扰。
    key=tag.replace('/','-')
    LED=T/('leds-'+key); NET=T/('net-'+key)
    LED.mkdir(parents=True); NET.mkdir(parents=True)
    for n in ('mesh','pwr','yellow:system','blue:system'):
        d=LED/n; d.mkdir(parents=True); (d/'brightness').write_text('0\n'); (d/'trigger').write_text('[none] netdev timer\n')
    for dev in ('br-lan','wlan0'):
        d=NET/dev/'statistics'; d.mkdir(parents=True)
        (d/'rx_packets').write_text('0\n'); (d/'tx_packets').write_text('0\n')
    pidf=T/('led-%s.pid'%key)
    env=dict(os.environ,VS010_LED_ROOT=str(LED),VS010_NET_ROOT=str(NET),VS010_LED_DEV='br-lan',
        VS010_LED_GREEN=green,VS010_LED_YELLOW=yellow,VS010_LED_MODE='dual',
        VS010_LED_ALTERNATE='1',VS010_LED_PID=str(pidf),
        VS010_LED_TRAFFIC_BIN=str(S/'files/usr/sbin/vs010-led-traffic'))
    def b(n): return (LED/n/'brightness').read_text().strip()
    # 🔴 ①「开机绿」必须在【守护启动之前】验：否则守护第一次采样与读亮度
    #    撞在同一毫秒，会出现「条件读到黄、消息再读又变绿」的偶发假红。
    #    用一个不存在的 BIN 跑 start → alternate_mode 只写静态亮度、不拉守护，
    #    验的正是 DTS/应用器写入的「开机默认绿」这一真实语义。
    env0=dict(env, VS010_LED_TRAFFIC_BIN=str(T/'__no_traffic_daemon__'))
    r0=subprocess.run(['sh',str(S/'files/usr/sbin/vs010-led-apply'),'start'],env=env0,capture_output=True,text=True,timeout=20)
    ck(r0.returncode==0,tag+' 静态 start rc=%d'%r0.returncode)
    ck(b(green)=='1' and b(yellow)=='0',tag+' ① 开机不是绿 0.1：%s=%s %s=%s'%(green,b(green),yellow,b(yellow)))
    # 再正常拉起守护，验 ②③④ 流量相位
    r=subprocess.run(['sh',str(S/'files/usr/sbin/vs010-led-apply'),'start'],env=env,capture_output=True,text=True,timeout=20)
    ck(r.returncode==0,tag+' start rc=%d'%r.returncode)
    seq=set(); g=set()
    for i in range(1,13):
        (NET/'wlan0/statistics/rx_packets').write_text('%d\n'%(i*7))
        (NET/'wlan0/statistics/tx_packets').write_text('%d\n'%(i*7))
        time.sleep(0.22); seq.add(b(yellow)); g.add(b(green))
    ck('1' in seq,tag+' ② WIFI 数据未出现黄 1.1 相位：%s'%seq)
    ck(g=={'1'},tag+' ② 流量期绿灯应常亮（合成黄）：%s'%g)
    time.sleep(1.6)
    ck(b(yellow)=='0' and b(green)=='1',tag+' ③ 无流量未回绿')
    remember_pid(pidf)
    if pidf.exists():
        try: os.kill(int(pidf.read_text().strip()),signal.SIGKILL)
        except Exception: pass
    r2=subprocess.run(['sh',str(S/'files/usr/sbin/vs010-led-apply'),'stop'],env=env,capture_output=True,text=True,timeout=20)
    ck(r2.returncode==0,tag+' stop rc=%d'%r2.returncode)
    ck(b(green)=='1' and b(yellow)=='0',tag+' ④ stop 后未回绿')
    kill_stale_traffic()
    print('  %s：开机绿 → WIFI 黄相位%s → 空闲回绿 → 回收（守护已清）OK'%(tag,sorted(seq)))
# 🔴 r29.65aw：三台【各跑一次】，不再把 VS010 与 3000D 合并成一组
run_case('mesh','pwr','VS010')
run_case('mesh','pwr','MR3000D-CI')
run_case('yellow:system','blue:system','RAX3000Q')
# 🔴 开机绿硬保证：四份专用 DTS（含 3000D-OEM 实验档）静态核验
#    led-boot / led-running 必须指绿灯；绿灯 default-state=on、红灯=off。
for _f,_g,_r in [('ipq5000-vs010.dts','led_mesh','led_pwr'),
                 ('ipq5000-mr3000d-ci.dts','led_mesh','led_pwr'),
                 ('ipq5000-mr3000d-ci-oem.dts','led_mesh','led_pwr'),
                 ('ipq5000-rax3000q.dts','led_status_green','led_status_red')]:
    _t=(S/'target/ipq50xx'/_f).read_text(encoding='utf-8')
    ck('led-boot = &'+_g+';' in _t,_f+' led-boot 未指绿灯')
    ck('led-running = &'+_g+';' in _t,_f+' led-running 未指绿灯')
    _m=re.search(_g+r':\s*'+_g+r'\s*\{(.*?)\n\s*\};',_t,re.S)
    ck(bool(_m) and 'default-state = "on"' in _m.group(1),_f+' 绿灯未 on')
    _m2=re.search(_r+r':\s*'+_r+r'\s*\{(.*?)\n\s*\};',_t,re.S)
    ck(bool(_m2) and 'default-state = "off"' in _m2.group(1),_f+' 红灯未 off')
    print('  %-36s 开机绿 DTS ✅ (boot+running=%s, 绿 on / 红 off)'%(_f,_g))
kill_stale_traffic()
print('LED-RUNTIME: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for x in bad: print('  🔴',x)
sys.exit(1 if bad else 0)
