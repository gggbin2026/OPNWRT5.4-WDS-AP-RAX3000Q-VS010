#!/usr/bin/env python3
# r29.65aw · 编译期【副本】增强：ART caldata / LED 名 / 三机型标识
# 在 openwrt/ 下由 diy-part2.sh 调用；只改 openwrt/files/ 与源码树副本，
# 仓库 files.manifest 63 项、FROZEN54 冻结文件、verify.sh 断言链全部零改动。
import pathlib, sys, re, os
root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
F = root/'files'
cfg = (root/'.config').read_text(encoding='utf-8') if (root/'.config').is_file() else ''
m = re.search(r'^CONFIG_TARGET_PROFILE="?([\w.\-]+)"?\s*$', cfg, re.M)
prof = m.group(1) if m else 'unknown'
if 'cucc_vs010' in prof: dev='cucc_vs010'
elif 'mr3000d' in prof: dev='cmcc_mr3000d-ci'
elif 'rax3000q' in prof: dev='cmcc_rax3000q'
else: dev='cmcc_rax3000q'   # 3000Q 是上游默认 profile，兜底不判红
LED = {
 'cucc_vs010':        ('mesh','pwr'),
 'cmcc_mr3000d-ci':   ('mesh','pwr'),
 'cmcc_rax3000q':     ('yellow:system','blue:system'),
}
GREEN, YELLOW = LED[dev]
print('[per-board] device=%s  LED green=%s / yellow=%s' % (dev, GREEN, YELLOW))

def patch(rel, pairs, required=True, strict=True):
    # ★ R161 · strict=False：新版运行时脚本形态升级时不再 raise 判红。
    #   #47 六个 build 全挂在 step 17：diy-part2.sh(set -e) 调本脚本，
    #   旧锚点 GREEN=${VS010_LED_GREEN:-mesh} 在 R149 之后已被
    #   /etc/vs010/led.conf 口径取代，本脚本抛 RuntimeError → 编译前红灯。
    p = F/rel
    if not p.is_file():
        if required: raise RuntimeError('缺 files/'+rel)
        return
    s = p.read_text(encoding='utf-8')
    o = s
    for old, new in pairs:
        if old in s: s = s.replace(old, new, 1)
        elif new not in s:
            if strict: raise RuntimeError('锚点缺且未幂等: '+rel+' :: '+old[:70])
            print('  [per-board] ⚠ 锚点已升级，跳过 '+rel+' :: '+old[:60])
    if s != o:
        p.write_text(s, encoding='utf-8')
        print('  [per-board] patched '+rel)

# ① ART caldata：三机型分派 + 开机主动 prime + 成功/失败双通道日志
HOT = F/'etc/hotplug.d/firmware/12-vs010-caldata'
if HOT.is_file():
    s = HOT.read_text(encoding='utf-8')
    # 1a 三机型 board case（workflow 的 3000D patch 可能已加，幂等跳过）
    if 'cmcc,mr3000d-ci' not in s:
        s = s.replace('cucc,vs010|cmcc,rax3000q|cmcc,rax3000qy) ;;',
                      'cucc,vs010|cmcc,rax3000q|cmcc,rax3000qy|cmcc,mr3000d-ci) ;;', 1)
    # 1b FIRMWARE 为空 = 开机 prime 模式（S97 一次性脚本调用，零常驻）
    if '[prime]' not in s:
        s = s.replace('[ -n "$FIRMWARE" ] || exit 1', """# r29.65aw · 开机主动 prime（S97 vs010-caldata-prime 调用，零常驻）
if [ -z "${FIRMWARE:-}" ]; then
  for _fw in caldata.bin caldata_1.bin; do
    FIRMWARE="$_fw" sh "$0" >/dev/null 2>&1 || true
  done
  logger -t vs010-caldata '[prime] 本机 ART caldata 预生成完成（r29.65aw）' 2>/dev/null || true
  printf '%s\\n' '[VS010] caldata prime ok' > /dev/console 2>/dev/null || true
  exit 0
fi

[ -n "$FIRMWARE" ] || exit 1""", 1)
    # 1c 失败/成功日志都写 syslog + 串口，用户能一眼判断「ART 有没有加载」
    s = s.replace('logger -t vs010-caldata "ART $art @$OFF 读取失败（$FIRMWARE）" 2>/dev/null || true; exit 1; }',
                  'logger -t vs010-caldata "🔴 ART 未加载：$art @$OFF 读取失败（$FIRMWARE）→ 无线会走 minimal performance，信号差" 2>/dev/null || true; printf "%s\\n" "[VS010] ART missing: check logread" > /dev/console 2>/dev/null || true; exit 1; }', 1)
    s = s.replace('logger -t vs010-caldata "r29.58: 本机 ART $art @$OFF → $OUT（raw，无 MAC patch）" 2>/dev/null || true',
                  'logger -t vs010-caldata "r29.65aw [per-board] ✅ 本机 ART $art @$OFF → $OUT（$FIRMWARE / $(wc -c < "$OUT") B / raw 无 MAC patch）" 2>/dev/null || true\nprintf "%s\\n" "[VS010] ART ok: $FIRMWARE" > /dev/console 2>/dev/null || true', 1)
    HOT.write_text(s, encoding='utf-8')
    assert s.count('caldata_extract "$art"') == 1, 'ART 提取调用被破坏'
    assert '"caldata.bin"|"ath11k/IPQ5018/hw1.0/caldata.bin"' in s, 'FIRMWARE 匹配被破坏'
    print('  [per-board] ART 三机型 / prime / 双通道日志 OK')

# ② LED 名按机型映射（RAX3000Q 的 sysfs 名与 VS010/3000D 不同）
# ★ R161 · 新旧双口径（修 Actions #47 step 17 六 build 全红）：
#   旧版 vs010-led-apply 用 GREEN=${VS010_LED_GREEN:-mesh} 字面锚点，直接 patch；
#   R149 之后的新版读 /etc/vs010/led.conf 的 LED_GREEN / LED_RED / LED_YELLOW，
#   冻结脚本若还按旧锚点硬 patch 会 RuntimeError → diy-part2.sh(set -e) 退出 1
#   → 「Load custom configuration + DIY part 2」判红、且没有 ::error 注解。
#   新口径改为在【编译期副本】上更新 files/etc/vs010/led.conf 的机型灯名，
#   脚本 source 后即等价拿到原来的 GREEN / YELLOW 映射，不改脚本文本、绝不判红。
LA = F/'usr/sbin/vs010-led-apply'
if LA.is_file() and 'GREEN=${VS010_LED_GREEN:-mesh}' in LA.read_text(encoding='utf-8'):
    patch('usr/sbin/vs010-led-apply', [
        ('GREEN=${VS010_LED_GREEN:-mesh}',   "GREEN=${VS010_LED_GREEN:-'%s'}" % GREEN),
        ('YELLOW=${VS010_LED_YELLOW:-pwr}', "YELLOW=${VS010_LED_YELLOW:-'%s'}" % YELLOW),
    ], strict=False)
elif LA.is_file() and 'LED_GREEN' in LA.read_text(encoding='utf-8') and 'led.conf' in LA.read_text(encoding='utf-8'):
    CONF = F/'etc/vs010/led.conf'
    if CONF.is_file():
        c = o = CONF.read_text(encoding='utf-8')
        for key, val in (('LED_GREEN', GREEN), ('LED_RED', YELLOW)):
            c = re.sub(r'^%s=.*$' % key, '%s=%s' % (key, val), c, count=1, flags=re.M)
            if ('%s=%s' % (key, val)) not in c: c += '\n%s=%s\n' % (key, val)
        if c != o:
            CONF.write_text(c, encoding='utf-8')
            print('  [per-board] led.conf 已按机型校正 LED_GREEN=%s / LED_RED=%s' % (GREEN, YELLOW))
        else:
            print('  [per-board] led.conf 已是本机型口径（幂等）')
    else:
        CONF.parent.mkdir(parents=True, exist_ok=True)
        CONF.write_text('LED_GREEN=%s\nLED_RED=%s\nLED_YELLOW=yellow:system\n' % (GREEN, YELLOW), encoding='utf-8')
        os.chmod(CONF, 0o644)
        print('  [per-board] led.conf 缺，已按机型补建（编译期副本）')
else:
    print('  [per-board] ⚠ vs010-led-apply 形态未知，LED 映射跳过（不判红）')
# tick 仍用 ${VS010_LED_YELLOW:-pwr} 口径；若将来升级同样只跳过、不判红
patch('usr/sbin/vs010-tick', [
    ('${VS010_LED_YELLOW:-pwr}', "${VS010_LED_YELLOW:-'%s'}" % YELLOW),
], strict=False)

# ④ r29.65cf · 出厂无线基线（参考 6.18 仓「出厂即 CN / AX / 160 / 28」口径）
#    6.18 仓把完整 /etc/config/wireless 静态烤进 squashfs；5.4 这条线由
#    diy-part2 安全网禁止 files/etc/config/wireless（QSDK wifi-detect 要按机型
#    生成 type/path），所以这里只把【数值口径】按 variant 固化成一份基线，
#    运行期 factory_ensure() 只补已存在段的 option，绝不重建 radio / iface。
VFILE = F/'etc/vs010/variant'
variant = VFILE.read_text(encoding='utf-8').strip() if VFILE.is_file() else 'wds'
if variant not in ('ap','wds'): variant='wds'
WF = F/'etc/vs010/wireless.factory'
WF.parent.mkdir(parents=True, exist_ok=True)
WF.write_text("""# VS010-5.4 r29.65cf · 出厂无线基线（编译期按 variant 固化，运行期只补 uci option）
# 口径对齐 6.18 仓出厂 wireless（files.ap / files.wds）：CN / 28 dBm / 5G 160MHz / 2.4G 40MHz
# ★ r29.65cg：只保留【数值口径】。SSID / 密码 / 2.4G 开关 / 信道由 set_ap_ssid、
#   wds-pair converge、auto_channel 各自单一真源负责；旧基线里还塞了 WDS 密码、
#   SSID 与 2.4G 开关等 0 消费字段（AP 版甚至读到一串 WDS 密码），属配置重复，已删。
variant={v}
device={d}
hw5=11axa
ht5=HT160
hw2=11axg
ht2=HT40
country=CN
txpower=28
board_profile={prof}
""".format(v=variant, d=dev, prof=('mr3000d-ci-512M' if dev=='cmcc_mr3000d-ci' else
                                   'rax3000q-256M' if dev=='cmcc_rax3000q' else 'cucc-vs010-256M')),
          encoding='utf-8')
os.chmod(WF, 0o644)
print('  [per-board] 出厂无线基线 variant=%s / device=%s（机型独立口径 / 零重复配置）'%(variant,dev))

# ③ 一次性 prime 脚本 + S97 自启链接（执行完即退出，不常驻、不占 CPU/内存）
init = F/'etc/init.d/vs010-caldata-prime'
init.parent.mkdir(parents=True, exist_ok=True)
init.write_text("""#!/bin/sh /etc/rc.common
# r29.65aw · 开机一次性从【本机 ART】预生成 caldata（零常驻）
START=97
start() {
  H=/etc/hotplug.d/firmware/12-vs010-caldata
  [ -f "$H" ] || return 0
  FIRMWARE= sh "$H" >/dev/null 2>&1 || true
  logger -t vs010-caldata '[prime] S97 已执行（本机 ART → /lib/firmware/caldata*.bin）' 2>/dev/null || true
}
""", encoding='utf-8')
os.chmod(init, 0o755)
rcd = F/'etc/rc.d'; rcd.mkdir(parents=True, exist_ok=True)
link = rcd/'S97vs010-caldata-prime'
if link.is_symlink() or link.exists(): link.unlink()
link.symlink_to('../init.d/vs010-caldata-prime')
print('  [per-board] S97 一次性 prime 已装（非驻留）')

# ④ 机型资产标识（刷后 SSH 可读，三台各自专用可核验）
idp = F/'etc/vs010/board_assets'; idp.parent.mkdir(parents=True, exist_ok=True)
idp.write_text('device=%s\nkernel=Linux5.4.164-QSDK11.5\nled_green=%s\nled_yellow=%s\nart=本机 0:ART @0x1000 / @0x26800（raw，无 MAC patch）\n' %
               (dev, GREEN, YELLOW), encoding='utf-8')
print('[per-board] ✅ 完成（仓库冻结文件零改动）')
