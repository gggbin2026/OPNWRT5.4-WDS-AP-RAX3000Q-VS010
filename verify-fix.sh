#!/bin/sh
# R106-final 内容核验：在【仓库根】运行，只读 + 跑门禁
set -eu
R=${1:-.}; cd "$R"
python3 - <<'PYEOF'
import pathlib, hashlib, sys
R=pathlib.Path('.'); ok=[]
def ck(n,c,e=''): ok.append((n,bool(c),e))
# A 三机 DTS 开机绿
for d,fn in [('cmcc_rax3000q','ipq5018-rax3000q.dts'),('cmcc_mr3000d-ci','ipq5018-mr3000d-ci.dts')]:
    t=(R/'nwrt/board'/d/'dts'/fn).read_text(encoding='utf-8')
    ck(fn+' R106标记','R106-LED-BOOT-GREEN' in t)
    ck(fn+' led-boot指绿','led-boot = &led_status_green' in t)
    g=t.split('led_status_green:')[1].split('};')[0]
    r=t.split('led_status_red:')[1].split('};')[0]
    ck(fn+' 绿灯上电亮','default-state = "on"' in g)
    ck(fn+' 红灯上电灭','default-state = "off"' in r)
v=(R/'nwrt/board/cucc_vs010/dts/ipq5018-cucc-vs010.dts').read_text(encoding='utf-8')
ck('VS010 开机绿（R103 原有）','led-boot = &led_status' in v and 'default-state = "on"' in v)
# B S98 颜色自适应机型分流
s=(R/'nwrt/files/etc/init.d/nwrt-led-color').read_text(encoding='utf-8')
for k in ('find_red','find_green','led_layout','R106-hotfix7','clear_all','pick_leds','cycle',
          'combo','set_raw','has_netdev','nwrt-led-traffic','::warning::','"$MODE" = alternate',
          'phy*-ap*','NWRT_LED_SCAN_EVERY','NWRT_LED_HOLD'):
    ck('S98 保留 '+k,k in s)
dm=(R/'nwrt/files/usr/sbin/nwrt-led-traffic').read_text(encoding='utf-8')
ck('守护 fallback 颜色优先','*green*)' in dm and '*red*|*power*)' in dm)
ck('守护有 idle/amber 双相位','idle()' in dm and 'amber()' in dm)
ld=(R/'nwrt/files/etc/nwrt/led.conf').read_text(encoding='utf-8')
for k in ('LED_GREEN_PS=0,1','LED_RED_PS=1,0','LED_AMBER_PS=1,1',
          'LED_TRAFFIC_MODE=alternate','LED_TRAFFIC_DEV=auto','LED_COLORS_VERIFIED'):
    ck('led.conf '+k,k in ld)
# C 编译期硬断言 / UCI 按机型
idt=(R/'nwrt/scripts/ci/inject-dts.sh').read_text(encoding='utf-8')
ck('inject-dts 开机绿硬断言','R106-LED-BOOT-GREEN' in idt and 'led-boot = &led_status_green' in idt)
irf=(R/'nwrt/scripts/ci/inject-rootfs.sh').read_text(encoding='utf-8')
for k in ("rax3000q)     LED_GREEN_SYSFS='green:wan'","mr3000d-ci)   LED_GREEN_SYSFS='green:status'",
          "config led 'nwrt_green'","config led 'nwrt_traffic'"):
    ck('inject-rootfs '+k[:30],k in irf)
# D 发布段（让整条 run 绿 / Release 能发）
w=(R/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('build.yml 改 gh CLI 发布','gh release create' in w and 'gh release upload' in w and '--clobber' in w)
ck('两份 workflow 一致',w==(R/'nwrt/.github/workflows/build.yml').read_text(encoding='utf-8'))
# E 信号口径
for r in ['nwrt/files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm',
          'nwrt/files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm']:
    t=(R/r).read_text(encoding='utf-8')
    ck(r.split('/')[2]+' LuCI 28 出厂选项',"'28','28 dBm · 出厂'" in t)
    ck(r.split('/')[2]+' 提示 28dBm','信道 149 + HE80 + 28 dBm' in t)
ac=(R/'nwrt/files/usr/sbin/nwrt-apply-config').read_text(encoding='utf-8')
ck('apply-config 兜底 28','TX=28' in ac and 'TX=20' not in ac)
ck('静态无线仍 28',all("option txpower '28'" in (R/r).read_text() for r in
   ['nwrt/files/etc/config/wireless','nwrt/files.ap/etc/config/wireless','nwrt/files.wds/etc/config/wireless']))
ck('三份 user.cfg 仍 28',all('txpower=28' in (R/r).read_text() for r in
   ['nwrt/files/etc/nwrt/user.cfg','nwrt/files.ap/etc/nwrt/user.cfg','nwrt/files.wds/etc/nwrt/user.cfg']))
ck('主界面 28 默认未动','<option selected>28</option>' in (R/'nwrt/files/www/index.html').read_text())
# F 首页口径
for r in ['README.md','nwrt/README.home.md','nwrt/README.md']:
    t=(R/r).read_text(encoding='utf-8')
    ck('首页 28dBm '+r,'28dBm' in t or '28 dBm' in t)
    if r in ('README.md','nwrt/README.home.md'):
        ck('MR3000D-CI 有专用 BDF 口径 '+r,'没有专用 BDF 实体文件' not in t and '有专用 BDF 实体文件' in t)
# G 清单自洽
cs=(R/'CHECKSUMS.sha256').read_text().splitlines()
bad=[l for l in cs if l.strip() and not l.startswith('#') and
     (lambda h,r:(not (R/r.strip()).is_file()) or hashlib.sha256((R/r.strip()).read_bytes()).hexdigest()!=h)(*l.split(None,1))]
listed={l.split(None,1)[1].strip() for l in cs if l.strip() and not l.startswith('#')}
allf={p.relative_to(R).as_posix() for p in R.rglob('*') if p.is_file() and '.git' not in p.parts and p.name!='CHECKSUMS.sha256'}
ck('根 CHECKSUMS 自洽',not bad,str(bad[:3])); ck('无孤儿',not (allf-listed),str(sorted(allf-listed)[:3]))
B=R/'nwrt/board'; bc=(B/'CHECKSUMS.sha256').read_text().splitlines()
badb=[l.split(None,1)[1].strip() for l in bc if l.strip() and
      (not (B/l.split(None,1)[1].strip()).is_file() or
       hashlib.sha256((B/l.split(None,1)[1].strip()).read_bytes()).hexdigest()!=l.split(None,1)[0])]
ck('board/CHECKSUMS 自洽',not badb,str(badb[:3]))
badn=[n for n,c,_ in ok if not c]
for n,c,e in ok: print(('OK   ' if c else 'FAIL ')+n+(('  '+e) if e and not c else ''))
print(f'\n[verify-fix] {len(ok)-len(badn)}/{len(ok)} PASS'); sys.exit(1 if badn else 0)
PYEOF
echo "[verify-fix] 内容断言完成，接着跑仓库门禁："
sh nwrt/scripts/ci-gate.sh
