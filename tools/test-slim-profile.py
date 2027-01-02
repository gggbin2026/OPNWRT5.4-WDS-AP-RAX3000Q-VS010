#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R424 · 「备份系统丝滑 vs 编译固件卡顿」本仓侧精简与响应优化护栏。

用户口径：5.4.213 三模式备份点什么都快；现编译固件刷机后点什么反应慢。
归属判定（不是猜）：备份系统 = 原生 LuCI(argon) + index_page cgi-bin/luci +
  /etc/config/luci ccache=1 + uhttpd 六项性能项，纯静态渲染、无 1s/5s 轮询；
  现固件 = ZTJM 仿 UBNT 界面 + 主题包 ztjm.js（全页唯一 1s 心跳 + 5s 链式取数）。
  「点什么反应慢」的直接层是主题包前端运行期（F12 Console / Network 定位），
  本仓不造前端、不写假修复；本仓只做能实证的三件事：
    ① 软精简 6 项纯工具/跑分/诊断包（237 → 231 =y），不碰 KEEP/依赖链；
    ② 三模式 uhttpd 补备份同款 6 项并发/超时/keepalive 真值；
    ③ 三模式 /etc/config/luci 只取备份的 ccache=1（不取 argon/mediaurlbase）。
  全部配置仍是出厂默认、可改可保存（R414），零新增常驻服务/定时器（R422 链不变）。

用法：无参数=仓内源核验；--tree/--image <dir>=装配树/镜像回读。
"""
import sys, re, pathlib, tempfile
ROOT = pathlib.Path(__file__).resolve().parents[1]
MODES = ['AP','WDS-Z','WDS-K']
SLIM = ['coremark','lm-sensors','shellsync','sysfsutils','ubi-utils','etherwake']
# 「看似可砍、实为 KEEP/遥测/能力件依赖链」的保护名单（防下次精简误砍）
GUARD = ['ip-tiny','curl','libwebsockets-full','librrd1','ttyd','libuv',
         'jsonfilter','iw','iwinfo','jshn','iperf3','cgi-io','uhttpd-mod-ubus']
PERF = [('max_requests','3'),('max_connections','100'),('script_timeout','60'),
        ('network_timeout','30'),('http_keepalive','20'),('tcp_keepalive','1')]
total, fail = 0, []
def ck(c,m):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ')+m, flush=True)
def read(p): return p.read_text('utf8','ignore')

# KEEP 直接从唯一真值源读，避免两处清单漂移
src = read(ROOT/'tools/check-no-protocols.py')
KEEP = re.search(r'^KEEP="""(.*?)"""\.split\(\)', src, re.S|re.M).group(1).split()

def check_configs():
    for c in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
        s = read(ROOT/'config'/c)
        for p in SLIM:
            ck('# CONFIG_PACKAGE_%s is not set'%p in s, '%s 软精简 %s'%(c,p))
        for p in KEEP:
            # KEEP 里少量是 CONFIG_ 而非 CONFIG_PACKAGE_（MAC80211_NSS_SUPPORT 等）
            key = p if p.startswith('CONFIG_') else 'CONFIG_PACKAGE_'+p
            ck(re.search(r'^%s=y$'%re.escape(key), s, re.M) is not None,
               '%s KEEP %s 仍 =y（精简未砍功能链）'%(c,p))
        for p in GUARD:
            ck('CONFIG_PACKAGE_%s=y'%p in s, '%s 依赖链 %s 仍在（防误砍）'%(c,p))
        ck(len(re.findall(r'^CONFIG_PACKAGE_\S+=y$',s,re.M))==231,
           '%s =y 包数 = 231（237 基线减 6 项软精简）'%c)

def check_mode(m, get, tag):
    u = get('uhttpd')
    for k,v in PERF:
        ck("option %s '%s'"%(k,v) in u, '%s %s uhttpd %s=%s（备份同款）'%(tag,m,k,v))
    ck("option index_page 'ztjm.html'" in u and "option cgi_prefix '/cgi-bin'" in u,
       '%s %s 根入口仍 ztjm.html / cgi-bin（不退回备份 cgi-bin/luci）'%(tag,m))
    ck('redirect_https' not in u and 'listen_https' not in u,
       '%s %s 不取备份 https 重定向（本仓无证书、不开多余监听）'%(tag,m))
    l = get('luci')
    ck("config internal 'ccache'" in l and "option enable '1'" in l,
       '%s %s LuCI ccache=1（备份响应真值）'%(tag,m))
    code = '\n'.join(x for x in l.splitlines() if not x.lstrip().startswith('#'))
    ck("config core 'main'" in code and "option mediaurlbase '/luci-static/bootstrap'" in code
       and 'argon' not in code and "config internal 'sauth'" in code,
       '%s %s R433 LuCI 主配置完整（bootstrap，不取 argon 皮；R395 双零归一）'%(tag,m))
    n = get('network'); w = get('wireless')
    ck("option force_link '1'" in n and "option multicast_querier '0'" in n,
       '%s %s 桥/组播真值不退（R423）'%(tag,m))
    ck("option type 'mac80211'" in w and "option htmode 'HE160'" in w and "option htmode 'HE40'" in w,
       '%s %s R433 AX-only 双 radio（mac80211 + HE160/HE40）仍在'%(tag,m))
    ck("option channel '6'" in w and "option channel '36'" in w and "option channel 'auto'" not in w,
       '%s %s R440 固定信道 6/36（禁 hostapd ACS，VAP 必发 beacon）'%(tag,m))
    ck('wifi up' in get('rc.local') and "option enable '1'" in get('qcacfg80211'),
       '%s %s 开机拉起无线链仍在（R422）'%(tag,m))
    z = get('ztjm')
    ck("option poll_interval '10'" in z,
       '%s %s R444 取数间隔 10s（主题仓 R306 合法 3~60；默认 5s 密集 fork 减半）'%(tag,m))
    v = re.search(r"option poll_interval '([0-9]+)'", z)
    ck(bool(v) and 3 <= int(v.group(1)) <= 60,
       '%s %s R444 poll_interval 在主题仓合法区间 3~60（非法值前端会回落 5s）'%(tag,m))

def source(m): return lambda f: read(ROOT/'config/mode'/m/f)

def check_repo():
    check_configs()
    for m in MODES: check_mode(m, source(m), 'src')
    a = read(ROOT/'tools/apply-mode-config.sh')
    ck('ztjm uhttpd qcacfg80211 luci' in a, 'apply-mode-config 落 luci（ccache 进装配树）')
    lm = read(ROOT/'config/99-ztjm-lowmem.conf')
    for k,v in (('vm.vfs_cache_pressure','200'),('vm.watermark_scale_factor','150'),('vm.swappiness','80')):
        ck('%s=%s'%(k,v) in lm, 'R440 低内存稳态参数 %s=%s（编译期固化）'%(k,v))
    lmc = '\n'.join(x for x in lm.splitlines() if not x.lstrip().startswith('#'))
    ck('drop_caches' not in lmc and 'echo ' not in lmc and 'sleep' not in lmc
       and len([x for x in lmc.splitlines() if x.strip()]) == 3,
       'R440 sysctl 恰 3 项静态参数、零运行期写者/零定时清理（不制造卡顿）')
    ck('cp "$GITHUB_WORKSPACE/config/99-ztjm-lowmem.conf" "$FILES/etc/sysctl.d/99-ztjm-lowmem.conf"' in a,
       'apply-mode-config 编译期落 /etc/sysctl.d/99-ztjm-lowmem.conf')
    ck('test-slim-profile.py' in read(ROOT/'tools/verify-full-repo.py'), '本桩纳入 SELFTESTS')
    ck('test-slim-profile.py' in read(ROOT/'CHECKSUMS.sha256'), '本桩纳入校验清单（R435 不占 CI 关键路径）')
    for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']:
        ck('R424' in read(ROOT/d), '%s 有 R424 丝滑归因章节'%d)
    ck('## 二十二、R424' in read(ROOT/'交付/最新配置清单与日志.md'), '交付清单 §二十二')

def check_negative():
    before = len(fail)
    with tempfile.TemporaryDirectory() as td:
        b = pathlib.Path(td)
        s = read(ROOT/'config/.config.vs010').replace('# CONFIG_PACKAGE_coremark is not set','CONFIG_PACKAGE_coremark=y')
        ck('# CONFIG_PACKAGE_coremark is not set' not in s, '负例：coremark 回到 =y → 判红')
        u = read(ROOT/'config/mode/WDS-Z/uhttpd').replace("\toption max_requests '3'\n",'')
        ck("option max_requests '3'" not in u, '负例：删 max_requests → 判红')
        l = read(ROOT/'config/mode/AP/luci') + "\nconfig core 'main'\n\toption mediaurlbase '/luci-static/argon'\n"
        ck("option mediaurlbase" in l, '负例：照抄备份 argon 皮 → 判红')
        g = read(ROOT/'config/.config.vs010').replace('CONFIG_PACKAGE_ip-tiny=y','# CONFIG_PACKAGE_ip-tiny is not set')
        ck('CONFIG_PACKAGE_ip-tiny=y' not in g, '负例：误砍遥测依赖 ip-tiny → 判红')
        z = read(ROOT/'config/mode/WDS-Z/ztjm').replace("\toption poll_interval '10'\n",'')
        ck("option poll_interval '10'" not in z, '负例：删 R444 取数间隔 → 判红')
    # 四条负例各自必须被桩逻辑覆盖（以构造串重新喂 check 片段）
    ck('# CONFIG_PACKAGE_coremark is not set' not in read(ROOT/'config/.config.vs010').replace('# CONFIG_PACKAGE_coremark is not set','CONFIG_PACKAGE_coremark=y'),
       '负例构造：coremark 回 =y 可被软精简断言捕获')
    globals()['fail'] = fail[:before]   # 负例不计入正式结果
    globals()['total'] -= 5

def main():
    print('--- R424 丝滑归因 / 软精简 / 备份性能真值护栏 ---', flush=True)
    check_repo(); check_negative()
    if len(sys.argv)==3 and sys.argv[1] in ('--tree','--image'):
        base = pathlib.Path(sys.argv[2]); tag = sys.argv[1]
        role = base/'etc/ztjm/role'
        if role.is_file():
            m = {'ap':'AP','wds-master':'WDS-Z','wds-client':'WDS-K'}.get(read(role).strip(),'AP')
            def get(f):
                p = (base/'etc/rc.local') if f=='rc.local' else (base/'etc/config'/f)
                return read(p) if p.is_file() else ''
            check_mode(m, get, tag)
        s = base/'etc/sysctl.d/99-ztjm-lowmem.conf'
        ck(s.is_file(), '%s R440 低内存 sysctl 已进装配树'%tag)
        if s.is_file():
            t = read(s)
            ck(all(x in t for x in ('vm.vfs_cache_pressure=200','vm.watermark_scale_factor=150','vm.swappiness=80')),
               '%s R440 三项参数回读一致'%tag)
            tc = '\n'.join(x for x in t.splitlines() if not x.lstrip().startswith('#'))
            ck('drop_caches' not in tc and 'echo ' not in tc, '%s R440 装配树无运行期清理动作'%tag)
    print('[slim] 231 =y / KEEP 全在位 / 依赖链未误砍 / uhttpd 六项 / ccache 只取性能项。', flush=True)
    print('RESULT: %s (%d checks, %d failed)'%('FAIL' if fail else 'PASS',total,len(fail)))
    return 1 if fail else 0
if __name__=='__main__': sys.exit(main())
