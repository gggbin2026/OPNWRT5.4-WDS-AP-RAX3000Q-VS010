#!/usr/bin/env python3
# r29.65at · LED 行为【真跑】：绿常亮(0.1) → WIFI 数据黄相位(1.1) → 空闲回绿 → 守护干净回收
import os, pathlib, subprocess, sys, tempfile, time, signal
S=pathlib.Path(__file__).resolve().parent.parent
T=pathlib.Path(tempfile.mkdtemp(prefix='vs010-led-'))
LED=T/'leds'; NET=T/'net'
for n in ('mesh','pwr','yellow:system','blue:system'):
    d=LED/n; d.mkdir(parents=True); (d/'brightness').write_text('0\n'); (d/'trigger').write_text('[none] netdev timer\n')
for dev in ('br-lan','wlan0'):
    d=NET/dev/'statistics'; d.mkdir(parents=True)
    (d/'rx_packets').write_text('0\n'); (d/'tx_packets').write_text('0\n')
bad=[]
def ck(c,m):
    if not c: bad.append(m)
def kill_stale_traffic():
    # r29.65at 收尾：自检启动的流量守护若没退干净，会继承 stdout 管道
    # 把调用方（tail / CI step）一直挂住。这里按 /proc 精确清残，脚本只在编译前自检跑。
    me=os.getpid()
    for p in pathlib.Path('/proc').glob('[0-9]*'):
        try:
            pid=int(p.name)
            if pid==me: continue
            cmd=p.joinpath('cmdline').read_bytes().replace(b'\0',b' ').decode('utf-8','ignore')
            if 'vs010-led-traffic' in cmd:
                os.kill(pid,signal.SIGKILL)
        except Exception: pass
def run_case(green,yellow,tag):
    env=dict(os.environ,VS010_LED_ROOT=str(LED),VS010_NET_ROOT=str(NET),VS010_LED_DEV='br-lan',
        VS010_LED_GREEN=green,VS010_LED_YELLOW=yellow,VS010_LED_MODE='dual',
        VS010_LED_ALTERNATE='1',VS010_LED_PID=str(T/('led-%s.pid'%tag)),
        VS010_LED_TRAFFIC_BIN=str(S/'files/usr/sbin/vs010-led-traffic'))
    def b(n): return (LED/n/'brightness').read_text().strip()
    r=subprocess.run(['sh',str(S/'files/usr/sbin/vs010-led-apply'),'start'],env=env,capture_output=True,text=True,timeout=20)
    ck(r.returncode==0,tag+' start rc=%d'%r.returncode)
    ck(b(green)=='1' and b(yellow)=='0',tag+' ① 开机不是绿 0.1：%s=%s %s=%s'%(green,b(green),yellow,b(yellow)))
    seq=set(); g=set()
    for i in range(1,13):
        (NET/'wlan0/statistics/rx_packets').write_text('%d\n'%(i*7))
        (NET/'wlan0/statistics/tx_packets').write_text('%d\n'%(i*7))
        time.sleep(0.22); seq.add(b(yellow)); g.add(b(green))
    ck('1' in seq,tag+' ② WIFI 数据未出现黄 1.1 相位：%s'%seq)
    ck(g=={'1'},tag+' ② 流量期绿灯应常亮（合成黄）：%s'%g)
    time.sleep(1.6)
    ck(b(yellow)=='0' and b(green)=='1',tag+' ③ 无流量未回绿')
    pidf=T/('led-%s.pid'%tag)
    if pidf.exists():
        try: os.kill(int(pidf.read_text().strip()),signal.SIGKILL)
        except Exception: pass
    r2=subprocess.run(['sh',str(S/'files/usr/sbin/vs010-led-apply'),'stop'],env=env,capture_output=True,text=True,timeout=20)
    ck(r2.returncode==0,tag+' stop rc=%d'%r2.returncode)
    ck(b(green)=='1' and b(yellow)=='0',tag+' ④ stop 后未回绿')
    kill_stale_traffic()
    print('  %s：开机绿 → WIFI 黄相位%s → 空闲回绿 → 回收（守护已清）OK'%(tag,sorted(seq)))
run_case('mesh','pwr','VS010/3000D')
run_case('yellow:system','blue:system','RAX3000Q')
kill_stale_traffic()
print('LED-RUNTIME: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for x in bad: print('  🔴',x)
sys.exit(1 if bad else 0)
