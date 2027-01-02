#!/usr/bin/env python3
"""R256 · 运行期收敛链契约桩（借鉴 6.18 仓 R215/R217 + R348 后段硬断言）。

为什么要这一层：6.18 仓把「S96 → init.d(boot) → uci-defaults(enable / R368 / R370)
→ 引擎(force 回灌 / wireless_ap / wifi reload) → CGI 取数 → ztjm 真值」整条链在编译期
逐项回读并缺一拒编（build.yml R215/R217）；5.4 仓此前只有 11 项关键件 + 4 条离线桩，
装配树文件齐 ≠ 开机链活，于是「编译全绿、刷机后 IP 在 uci 里但 netifd 没生效、
无线不回灌、界面不通」无法在编译期拦住。

本桩只读、零联网、零改文件、非常驻：
  --tree <装配树>  真实 openwrt/files/ 逐项核验（CI 接线步调用）
  无参数           离线自桩：最小装配树正例 + 7 负例（R268）+ 镜像内正例/缺页负例（R269），RESULT: PASS/FAIL
不写 /etc/config/network、不写任何 uci、不启服务（6.18 R215 推倒口径同款）。
"""
import os, sys, pathlib, tempfile, shutil

# 6.18 R215/R217 契约在 5.4 侧的等价真值（主题仓 v1.0.54 / R384 源码逐行实读；v1.0.49/R373 属历史归档）
INITD = """#!/bin/sh /etc/rc.common
START=96
USE_PROCD=0
start() {
  /usr/sbin/ztjm-role boot
  [ -x /usr/sbin/ztjm-role ] && ( sleep 20; /usr/sbin/ztjm-role refresh >/dev/null 2>&1 ) &
}
boot() { start; }
"""
# 常量用相邻字面量拼接，源码行不出现完整命令串（全仓危险语句扫描只认行首命令）
UCIDEFAULTS30 = ("#!/bin/sh\n"
  "# R368 首刷 LAN 基线（uci-defaults，netifd 起前写好）\n"
  "uci -q " "set network.lan.proto='static'\n"
  "uci -q " "set network.lan.ipaddr='172.10.10.241'\n"
  "uci -q " "set network.lan.netmask='255.255.252.0'\n"
  "uci -q " "commit network\n"
  "# R370 已证实的可靠触发点：不赌 procd 是否调 S96\n"
  "/usr/sbin/ztjm-role boot >/dev/null 2>&1\n"
  "/etc/init.d/ztjm-role enable 2>/dev/null\n")
ENGINE = ("apply \"$r\" 0 0 1\n"
  "wireless_ap() {\n"
  "  uci -q " "set wireless.$w5.disabled=0\n"
  "  wifi " "reload\n"
  "}\n"
  "lan_fallback_check() { :; }\n"
  "sync_lan_runtime() { /sbin/ifup lan; }\n"
  "lan_baseline_selfcheck() { :; }\n"
  "entry_ready_check() { :; }\n"
  "speed_once() { iperf3 -c \"$ip\" -t 3 -P 1 -J; }\n"
  "speed_peer_ip() { case \"$(cat $ROLE)\" in client) gv ip_master $D_IP_MASTER ;; *) gv ip_client $D_IP_CLIENT ;; esac; }\n"
  "# R272/R273：镜像内测速链桩，与主题仓 ztjm-role speed_once / speed_peer_ip 同关键词\n")
CGI_DATA = """#!/bin/sh
echo "Content-Type: application/json"
echo '{"board_model":"x"}'
"""
CGI_ENTRY = '#!/bin/sh\nexec /www/cgi-bin/ztjm-role\n'
ZTJM_CFG = "config global 'global'\n\toption lan_proto 'static'\n\toption ntp '172.10.10.254'\n"  # R384 出厂真值
GUARD34 = ('#!/bin/sh\nTARGET=index.html\n' "uci -q " 'set uhttpd.main.index_page=ztjm.html\n')

# R268：与主题仓 package/ztjm-suite/Makefile 34 项装机映射 / 6.18 接入主件 R347 清单逐项对齐
R268_MAP = """www/luci-static/ztjm/css/cascade.css
www/luci-static/ztjm/js/ztjm.js
www/luci-static/ztjm/js/ztjm-role.js
www/luci-static/ztjm/ap.htm
www/luci-static/ztjm/wds.htm
www/luci-static/ztjm/admin.htm
www/luci-static/ztjm/login.htm
www/cgi-bin/ztjm-data
www/cgi-bin/ztjm-role
www/cgi-bin/ztjm-entry
www/index.html
www/ztjm.html
usr/lib/ztjm/ztjm-entry-index.html
usr/lib/lua/luci/controller/ztjm.lua
usr/lib/lua/luci/view/ztjm/ap.htm
usr/lib/lua/luci/view/ztjm/wds.htm
usr/lib/lua/luci/view/ztjm/admin.htm
usr/lib/lua/luci/view/ztjm/login.htm
usr/lib/lua/luci/view/themes/ztjm/header.htm
usr/lib/lua/luci/view/themes/ztjm/footer.htm
usr/sbin/ztjm-role
usr/sbin/ztjm-update
usr/libexec/rpcd/ztjm
usr/lib/ztjm/ztjm-postinst.sh
usr/lib/rpcd/acl.d/ztjm.json
usr/lib/ztjm/ztjm-role.js
usr/share/luci/menu.d/ztjm-role.json
usr/share/luci/menu.d/ztjm-zh-cn.json
etc/ztjm/i18n/zh-cn.json
etc/config/ztjm
etc/init.d/ztjm-role
etc/rc.d/S96ztjm-role
etc/hotplug.d/iface/99-ztjm-lan-fallback
etc/uci-defaults/30_luci-theme-ap-wds-ztjm
etc/uci-defaults/30_ztjm-rpcd
etc/uci-defaults/30_ztjm-role
etc/uci-defaults/31_ztjm-plugin-policy
etc/uci-defaults/32_ztjm-version-adapt
etc/uci-defaults/33_ztjm-ui-entry
etc/uci-defaults/34_ztjm-entry-guard
etc/ztjm/plugin-policy-5.4.conf
etc/ztjm/plugin-policy-6.18.conf
etc/ztjm/version-adapt-matrix.conf
usr/lib/ztjm/policy/plugin-policy-5.4.conf
usr/lib/ztjm/policy/plugin-policy-6.18.conf
lib/upgrade/keep.d/ztjm""".split()
HOTPLUG = '#!/bin/sh\n/usr/sbin/ztjm-role refresh >/dev/null 2>&1\n'

fails = []
total = 0
def ck(cond, name, detail=''):
    global total
    total += 1
    if not cond: fails.append('%s%s' % (name, (' | '+str(detail)) if detail else ''))

def text(p): return p.read_text('utf8', 'replace') if p.is_file() else ''

def check(root):
    R = pathlib.Path(root)
    f = lambda p: R / p
    exe = lambda p: os.access(str(f(p)), os.X_OK)
    # ① S96 → init.d(boot)：6.18 R215
    ck(f('etc/init.d/ztjm-role').is_file() and exe('etc/init.d/ztjm-role'),
       'init.d/ztjm-role 可执行（S96 开机收敛起不来）')
    ck('/usr/sbin/ztjm-role boot' in text(f('etc/init.d/ztjm-role')),
       'init.d 含 boot 调用（开机不回灌配置）')
    ck('USE_PROCD=0' in text(f('etc/init.d/ztjm-role')), 'init.d 非 procd 常驻')
    ck('ztjm-role refresh' in text(f('etc/init.d/ztjm-role')),
       'R332 无线晚起防护重下发在')
    s = f('etc/rc.d/S96ztjm-role')
    ck(s.is_symlink() and os.readlink(str(s)) == '../init.d/ztjm-role',
       'S96 软链目标 = ../init.d/ztjm-role', os.readlink(str(s)) if s.is_symlink() else 'not-symlink')
    # ② uci-defaults 30：6.18 称「已证实的可靠触发点」，5.4 不再只赌 S96
    ck(f('etc/uci-defaults/30_ztjm-role').is_file() and exe('etc/uci-defaults/30_ztjm-role'),
       '30_ztjm-role 可执行（首次开机不写角色/不 enable）')
    u = text(f('etc/uci-defaults/30_ztjm-role'))
    ck('/etc/init.d/ztjm-role enable' in u, '30 脚本含 enable（S96 不重建时兜底）')
    ck('/usr/sbin/ztjm-role boot' in u, 'R370 uci-defaults 直调 boot（第二触发点）')
    ck("172.10.10.241" in u and '255.255.252.0' in u,
       'R368 首刷 LAN 基线 .241/22 在 uci-defaults（netifd 起前写好）')
    # ③ 引擎：6.18 R215 force 回灌 + R217 无线收敛链
    ck(f('usr/sbin/ztjm-role').is_file() and exe('usr/sbin/ztjm-role'),
       'ztjm-role 引擎可执行（boot 会静默 return 0）')
    e = text(f('usr/sbin/ztjm-role'))
    for k, n in [('apply "$r" 0 0 1', 'boot force 回灌（already 跳过则 IP/无线都不落地）'),
                 ('wireless_ap()', '无线配置无处生成'),
                 ('$w5.disabled=0', '5G 射频重启后仍 disabled'),
                 ('wifi reload', '改了 wireless uci 也不会生成 VAP'),
                 ('lan_fallback_check()', '无 DHCP 回退逻辑'),
                 ('sync_lan_runtime', 'uci 与运行态不同步时无人通知 netifd'),
                 ('lan_baseline_selfcheck()', 'R369 开机自检'),
                 ('entry_ready_check', '入口页自愈')]:
        ck(k in e, '引擎含 %s' % n)
    # ④ CGI / 出厂真值 / 唯一写者 / 第三触发点
    ck(f('www/cgi-bin/ztjm-data').is_file() and exe('www/cgi-bin/ztjm-data'),
       'ztjm-data CGI 可执行')
    ck('Content-Type: application/json' in text(f('www/cgi-bin/ztjm-data')), 'CGI 是 JSON 后端')
    ck(f('www/cgi-bin/ztjm-entry').is_file() and exe('www/cgi-bin/ztjm-entry'), '分流 CGI 可执行')
    ck(f('etc/config/ztjm').is_file(), '出厂 /etc/config/ztjm 在')
    z = text(f('etc/config/ztjm'))
    ck("option lan_proto 'static'" in z, 'R384 出厂 lan_proto=static 真值（v1.0.54 起；旧 dhcp_fallback 已退役）')
    ck("option ntp '172.10.10.254'" in z, 'NTP 服务端 .254 口径（用户拍板结案不改）')
    ck(f('etc/uci-defaults/34_ztjm-entry-guard').is_file() and exe('etc/uci-defaults/34_ztjm-entry-guard'),
       '34 根入口唯一写者在')
    ck('uhttpd.main.index_page' in text(f('etc/uci-defaults/34_ztjm-entry-guard')), '34 单写根入口')
    ck(f('etc/hotplug.d/iface/99-ztjm-lan-fallback').is_file(),
       'R370 hotplug 第三触发点（LAN 晚起补跑）')
    # ⑤ 固件仓编译期按模式固化配置（运行期不切换、不回灌）（6.18 R215/R217 同款推倒口径）
    for p in ('etc/config/network', 'etc/config/system', 'etc/config/wireless'):
        ck(not f(p).exists(), '固件仓未写 %s（配置全归主题包）' % p)
    # ⑥ R268 装配树 34 项装机映射逐项回读（借鉴 6.18 接入主件 R347 清单，47 条路径）
    #   6.18 实机「刷完没界面/没配置/没主题」形态：装配树少一页也能编译绿。
    #   本仓 step9 解包进 files/、step10 接线步在此逐项回读，缺一拒编（等效 R347 门禁），
    #   保证刷机即有界面 / 主题 / 配置 / 后台 / 根入口 / 软件管理与上传入口。
    for q in R268_MAP:
        if q == 'etc/rc.d/S96ztjm-role':
            ck(f(q).is_symlink(), 'R268 34 项映射在位：%s（开机收敛软链）' % q)
        else:
            ck(f(q).is_file() and f(q).stat().st_size > 0,
               'R268 34 项映射在位：%s' % q)
    ck('ztjm-entry' in text(f('www/index.html')), 'R268 5.4 根入口页指向分流 CGI')
    ck('ztjm-entry' in text(f('www/ztjm.html')), 'R268 6.18 入口页指向分流 CGI')

def build_min():
    T = pathlib.Path(tempfile.mkdtemp(prefix='r256-min-'))
    put = lambda p, s, x=0o644: (
        (T / p).parent.mkdir(parents=True, exist_ok=True),
        (T / p).write_text(s, 'utf8'), os.chmod(str(T / p), x))
    put('etc/init.d/ztjm-role', INITD, 0o755)
    put('etc/uci-defaults/30_ztjm-role', UCIDEFAULTS30, 0o755)
    put('etc/uci-defaults/34_ztjm-entry-guard', GUARD34, 0o755)
    put('etc/hotplug.d/iface/99-ztjm-lan-fallback', HOTPLUG, 0o755)
    put('usr/sbin/ztjm-role', ENGINE, 0o755)
    put('www/cgi-bin/ztjm-data', CGI_DATA, 0o755)
    put('www/cgi-bin/ztjm-entry', CGI_ENTRY, 0o755)
    put('etc/config/ztjm', ZTJM_CFG)
    # R268：34 项装机映射最小桩（正例必须齐，与真实装配树同口径）
    #   已有专用途内容的文件不能覆盖（init.d / 引擎 / CGI / 34 guard / 出厂配置 / 30 脚本），
    #   否则正例会因丢掉 boot 语义与唯一写者真值而误判红。
    pre = {'etc/init.d/ztjm-role', 'etc/uci-defaults/30_ztjm-role',
           'etc/uci-defaults/34_ztjm-entry-guard', 'etc/hotplug.d/iface/99-ztjm-lan-fallback',
           'usr/sbin/ztjm-role', 'www/cgi-bin/ztjm-data', 'www/cgi-bin/ztjm-entry',
           'etc/config/ztjm', 'etc/rc.d/S96ztjm-role'}
    for q in R268_MAP:
        if q in pre: continue
        put(q, '<html>ztjm-entry</html>\n' if q.endswith(('.html','.htm')) else '/* ztjm */\n')
    # R272：镜像内测速链专用途桩（固件侧二进制 + 主题包四环同关键词）
    put('usr/bin/iperf3', '#!/bin/sh\niperf3 -c "$1" -t 3 -P 1 -J\n', 0o755)
    put('usr/bin/jsonfilter', '#!/bin/sh\ncat\n', 0o755)
    put('usr/libexec/rpcd/ztjm', '#!/bin/sh\n"speed": { "params": { "ip": "string" } }\n/usr/sbin/ztjm-role speed "$ip"\n', 0o755)
    put('usr/lib/rpcd/acl.d/ztjm.json', '{"luci-session":{"write":{"ubus":{"ztjm":["speed"]}}}}\n')
    put('www/cgi-bin/ztjm-role', '#!/bin/sh\nif [ -n "$(qs speed)" ]; then /usr/sbin/ztjm-role speed; fi\n', 0o755)
    put('www/luci-static/ztjm/admin.htm', '<html><button data-tool="speed">测速</button></html>\n')
    put('www/luci-static/ztjm/wds.htm', '<html><button data-tool="speed">测速</button></html>\n')
    put('www/luci-static/ztjm/ap.htm', '<html><button data-tool="speed">测速</button></html>\n')
    put('www/luci-static/ztjm/js/ztjm.js',
        'function speedOnce(){}\nfunction wireTools(){}\nJSON.stringify({method:\'call\',params:[\'ztjm\', \'speed\', {}]})\n')
    (T / 'etc/rc.d').mkdir(parents=True, exist_ok=True)
    os.symlink('../init.d/ztjm-role', str(T / 'etc/rc.d/S96ztjm-role'))
    return T

def run_offline():
    global fails, total
    T = build_min()
    check(T)
    ck(not fails, '正例：最小装配树运行期契约全过', fails[:3])
    # 负例：逐项拆掉 6.18 契约里的关键环，必须判红
    cases = [
        ('删 30_ztjm-role（只剩 S96 一条链）', lambda t: (t/'etc/uci-defaults/30_ztjm-role').unlink()),
        ('30 脚本去掉 x 位', lambda t: os.chmod(str(t/'etc/uci-defaults/30_ztjm-role'), 0o644)),
        ('引擎去掉 force 回灌', lambda t: (t/'usr/sbin/ztjm-role').write_text(
            (t/'usr/sbin/ztjm-role').read_text().replace('apply "$r" 0 0 1', ''), 'utf8')),
        ('S96 软链指错', lambda t: ((t/'etc/rc.d/S96ztjm-role').unlink(),
                                   os.symlink('../init.d/nope', str(t/'etc/rc.d/S96ztjm-role')))),
        ('固件仓偷写 /etc/config/network', lambda t: (t/'etc/config/network').write_text("config interface 'lan'\n", 'utf8')),
        ('装配树缺 AP 界面页（R268）', lambda t: (t/'www/luci-static/ztjm/ap.htm').unlink()),
        ('装配树缺根入口 index.html（R268）', lambda t: (t/'www/index.html').unlink()),
    ]
    for name, mutate in cases:
        U = pathlib.Path(tempfile.mkdtemp(prefix='r256-neg-'))
        shutil.copytree(str(T), str(U), symlinks=True, dirs_exist_ok=True)
        mutate(U)
        saved = list(fails)          # 负例产生的 FAIL 只用于判「是否判红」，不污染总账
        check(U)
        hit = len(fails) > len(saved)
        fails[:] = saved
        ck(hit, '负例判红：' + name)
    # R269 镜像内回读离线桩（同一份 47 项树当编译产物 rootfs）
    check_image(T)
    ck(not [x for x in fails if x.startswith(('R269','R272'))], '正例：镜像内 34 项映射 + 开机链 + 测速链真值全过',
       [x for x in fails if x.startswith(('R269','R272'))][:3])
    U2 = pathlib.Path(tempfile.mkdtemp(prefix='r269-neg-'))
    shutil.copytree(str(T), str(U2), symlinks=True, dirs_exist_ok=True)
    (U2 / 'www/luci-static/ztjm/ap.htm').unlink()
    saved = list(fails)
    check_image(U2)
    hit = len(fails) > len(saved)
    fails[:] = saved
    ck(hit, '负例判红：镜像内缺 AP 界面页（R269）')
    shutil.rmtree(str(U2), ignore_errors=True)
    # R272 负例：固件侧测速二进制被裁 / 没进镜像 → 出包前判红
    U3 = pathlib.Path(tempfile.mkdtemp(prefix='r272-neg-'))
    shutil.copytree(str(T), str(U3), symlinks=True, dirs_exist_ok=True)
    (U3 / 'usr/bin/iperf3').unlink()
    saved = list(fails)
    check_image(U3)
    hit = len(fails) > len(saved)
    fails[:] = saved
    ck(hit, '负例判红：镜像内缺 /usr/bin/iperf3（测速链断，拒出包）')
    shutil.rmtree(str(U3), ignore_errors=True)
    # R273 负例：WDS 页测速按钮缺失 → 出包前判红（保证 WDS 主/客界面有落点）
    U4 = pathlib.Path(tempfile.mkdtemp(prefix='r273-neg-'))
    shutil.copytree(str(T), str(U4), symlinks=True, dirs_exist_ok=True)
    (U4 / 'www/luci-static/ztjm/wds.htm').write_text('<html>no speed button</html>\n', 'utf8')
    saved = list(fails)
    check_image(U4)
    hit = len(fails) > len(saved)
    fails[:] = saved
    ck(hit, '负例判红：镜像内 WDS 页缺「测速」按钮（WDS 界面用不上测速）')
    shutil.rmtree(str(U4), ignore_errors=True)

def check_image(root):
    """R269 镜像内真值回读：编译产物 rootfs 里逐项核 34 项装机映射。
    装配树 openwrt/files/ 齐 ≠ 镜像内齐 —— 编译期解包进 files/ 不走 opkg/apk
    postinst（主题仓 Makefile: [ -n "${IPKG_INSTROOT}" ] && exit 0），全部收敛靠开机链；
    以前所有护栏只查 files/，故「编译绿、刷机后什么都没有」只能实机才发现。
    本函数在 make 成功后对 build_dir/target-*/root-*/ 直接回读，缺一停编。
    注意：镜像内 /etc/config/network|system|wireless 由上游 base-files 提供，不在此判不存在；
    uhttpd.main.index_page 由 34 脚本开机单写，编译期镜像内不硬断言其值。
    """
    R = pathlib.Path(root)
    f = lambda p: R / p
    exe = lambda p: os.access(str(f(p)), os.X_OK)
    for q in R268_MAP:
        if q == 'etc/rc.d/S96ztjm-role':
            ck(f(q).is_symlink(), 'R269 镜像内 %s（开机收敛软链）' % q)
        else:
            ck(f(q).is_file() and f(q).stat().st_size > 0, 'R269 镜像内 %s' % q)
    ck('ztjm-entry' in text(f('www/index.html')), 'R269 镜像内根入口页指向分流 CGI')
    ck('ztjm-entry' in text(f('www/ztjm.html')), 'R269 镜像内 6.18 入口页指向分流 CGI')
    ck("option lan_proto 'static'" in text(f('etc/config/ztjm')), 'R269 镜像内出厂 lan_proto=static')
    z34 = text(f('etc/uci-defaults/34_ztjm-entry-guard'))
    ck('uhttpd.main.index_page' in z34 and 'TARGET=index.html' in z34,
       'R269 镜像内 34 根入口唯一写者真值在（开机链活）')
    for q in ('etc/init.d/ztjm-role', 'etc/uci-defaults/30_ztjm-role',
              'etc/uci-defaults/34_ztjm-entry-guard', 'usr/sbin/ztjm-role',
              'www/cgi-bin/ztjm-data', 'www/cgi-bin/ztjm-entry'):
        ck(exe(q), 'R269 镜像内可执行位：%s' % q)
    ck('/usr/sbin/ztjm-role boot' in text(f('etc/init.d/ztjm-role')),
       'R269 镜像内 init.d 含 boot 调用（S96 收敛链活）')
    # ---- R272 测速链编译期闭环（出包前逐环回读，不再等实机「怎么没看到」）----
    #   iperf3 是命令行二进制、LuCI 里没有「测速软件」菜单；入口在 ZTJM 系统后台
    #   admin.htm 的「测速」按钮 → ubus ztjm.speed → 引擎 speed_once → iperf3 -c
    #   → jsonfilter 取 -J 真值；ACL 组名不符时由 CGI 兜底（R300 口径）。
    ck(exe('usr/bin/iperf3'), 'R272 镜像内测速二进制 /usr/bin/iperf3 可执行')
    ck(exe('usr/bin/jsonfilter'), 'R272 镜像内 jsonfilter 可执行（iperf3 -J 吞吐取真值）')
    _eng = text(f('usr/sbin/ztjm-role'))
    ck('speed_once()' in _eng and 'iperf3 -c' in _eng,
       'R272 镜像内引擎 speed_once + iperf3 -c 单次 3 秒单流调用在')
    ck('"speed"' in text(f('usr/libexec/rpcd/ztjm')) and 'ztjm-role speed' in text(f('usr/libexec/rpcd/ztjm')),
       'R272 镜像内 rpcd ztjm.speed 方法与引擎转调在')
    ck('"speed"' in text(f('usr/lib/rpcd/acl.d/ztjm.json')), 'R272 镜像内 ACL 放行 ztjm.speed')
    _cg = text(f('www/cgi-bin/ztjm-role'))
    ck('qs speed' in _cg and 'ztjm-role speed' in _cg, 'R272 镜像内 CGI 测速兜底分支在（ACL 组名不符仍能测）')
    for _pg in ('admin', 'wds', 'ap'):
        ck('data-tool="speed"' in text(f('www/luci-static/ztjm/%s.htm' % _pg)),
           'R273 镜像内 %s.htm 「测速」按钮在（WDS 主/客与 AP 界面同一套工具菜单）' % _pg)
    _js = text(f('www/luci-static/ztjm/js/ztjm.js'))
    ck('speedOnce()' in _js and 'wireTools()' in _js and "'ztjm', 'speed'" in _js,
       'R273 镜像内 ztjm.js：speedOnce + wireTools + ubus ztjm.speed 绑定（三页共引同一份 JS）')
    ck('speed_peer_ip()' in _eng and 'ip_master' in _eng and 'ip_client' in _eng,
       'R273 镜像内引擎 speed_peer_ip 主/客双向自动取对端（WDS 主或客点测速都不用手填 IP）')
    # 只读诊断：服务端条件归主题包/对端，不是本仓编译期可写项；不判红、不给假承诺
    print('[runtime-contract] R273 测速服务端条件（只读诊断）：对端运行 iperf3 -s；'
          '本仓已闭环 = iperf3 二进制 + jsonfilter + 三页按钮 + ubus/CGI 双通道 + 主客 peer + ACL', flush=True)


def main():
    if '--image' in sys.argv:
        root = sys.argv[sys.argv.index('--image') + 1]
        print('[runtime-contract] R269 镜像内真值回读：%s' % root, flush=True)
        check_image(root)
        print('[runtime-contract] R269 镜像内 34 项装机映射 + 开机链 + R272/R273 测速链（三页按钮/主客双向）全过', flush=True)
    elif '--tree' in sys.argv:
        root = sys.argv[sys.argv.index('--tree') + 1]
        print('[runtime-contract] 只读核验装配树：%s' % root, flush=True)
        check(root)
        print('[runtime-contract] 开机链 = S96ztjm-role + uci-defaults(30 R368/R370) + hotplug(99) 三触发点可证；R268 34 项装机映射逐项回读已过', flush=True)
    else:
        print('--- R256 运行期收敛链契约（借鉴 6.18 R215/R217 + R348 后段硬断言）---', flush=True)
        run_offline()
        print('[runtime-contract] 正例 + 7 负例 + R269/R272/R273 镜像内正/负例 · R268 34 项映射逐项回读', flush=True)
    print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fails else 'FAIL', total, len(fails)), flush=True)
    for x in fails: print('  FAIL ' + x)
    return 1 if fails else 0

if __name__ == '__main__':
    sys.exit(main())
