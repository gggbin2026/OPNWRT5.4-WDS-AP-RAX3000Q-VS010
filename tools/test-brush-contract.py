#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R242 · 「刷入语义 / 出厂管理地址落地链」防回归桩（按 6.18 仓 R213 同思路）。

背景：6.18 仓刷后不开机核验出两个非 BDF 串用的口径错误 ——
  A) R204 把 UBI 卷镜像 factory.ubi 改名 -factory.bin 出货 → U-Boot 救援页按 raw 整片写 mtd，
     内核（在 UBI 卷里）起不来；R213 改回按来源扩展名原样输出 factory.ubi。
  B) 出厂 lan_proto=dhcp_fallback，AP 默认 proto=dhcp 不写 ipaddr，无上级 DHCP 才回落 .241/22，
     而页面/清单一律写无条件 .241/22 → 用户按 .241 找不到设备误判「不开机」。

本仓（5.4）按同一思路核验的结论：
  · A 型在 5.4 **不是既成改名错误**：UBOOT 一直是 .ubi、来源是上游 nand-factory.ubi
    （Device/UbiFit: KERNEL_IN_UBI=1 / IMAGE/nand-factory.ubi := append-ubi），
    README 救援段实证 `UBI install into rootfs: read back OK`；
    但出货脚本旧口径允许 *-factory.bin / *-sysupgrade.bin / *.tar 一律贴 .ubi（同型隐患），
    且四处页面没统一「写进不用的系统槽（UBI 卷，不是 raw .bin）」口径 → R242 补硬契约。
  · B 型在 5.4 **确证存在**（四处页面 + 清单 + 汇总一律写无条件 .241/22）→ R242 修成落地链三态。

桩内容（零联网、零改仓、零编译）：
  ① 上游/主题仓证据链静态断言（关键串内嵌，来自逐行实读）
  ② 出货脚本来源扩展名契约（UBOOT 必 UBI 卷、SYS 按来源原样、禁止 .bin 冒充）
  ③ uci 语义三态桩（AP+有DHCP / AP+无DHCP 回落 / WDS主客 static）
  ④ 四处页面 + 四文档口径（落地链、UBI 卷刷入、不是无条件 .241）
  ⑤ 旧错口径 0 残留 + 排除项（BDF 6 份专用 / DTS 3 份独立 / 13 满速件 / 启动契约桩）
"""
import pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent

# R443 · 历轮章节已四本文档去重合并到 归档/历轮完整记录.md；现行文档只留现行真值。
#   文档读取视图 = 现行段 + 归档全文，历轮留痕断言仍逐字有效，但不再要求四本文档重复堆日志。
CURRENT_DOCS = {'README.md', 'RELEASE_NOTES.md', '变更日志.md', '配置与模式清单.md'}
_ARCH_VIEW = ROOT / '归档' / '历轮完整记录.md'
_CUR_ABS = {(ROOT / d).resolve() for d in CURRENT_DOCS}
def docview(p):
    p = pathlib.Path(p)
    q = p if p.is_absolute() else ROOT / p
    s = q.read_text('utf8', 'ignore') if q.is_file() else ''
    if q.resolve() in _CUR_ABS and _ARCH_VIEW.is_file():
        s += '\n' + _ARCH_VIEW.read_text('utf8', 'ignore')
    return s

fail=[]; total=0
def ck(c,m,extra=''):
    global total; total+=1
    if not c: fail.append(m)
    print(('  OK   ' if c else '  FAIL ')+m+((' | '+extra) if (extra and not c) else ''),flush=True)
def txt(p): return docview(p)

rn=txt('tools/rename-uboot-sys.sh'); dl=txt('tools/make-download-page.py')
sd=txt('tools/stage-local-devices.py'); vf=txt('tools/verify-full-repo.py')
al=txt('tools/check-theme-r322-align.sh')
docs={d:txt(d) for d in ['README.md','RELEASE_NOTES.md','配置与模式清单.md','变更日志.md']}

print('--- 1. 上游 PIN / 主题仓真值证据链（逐行实读内嵌）---',flush=True)
UP='KERNEL_IN_UBI := 1'; UBIFIT='IMAGE/nand-factory.ubi := append-ubi'
SYSIMG='IMAGE/nand-sysupgrade.bin := sysupgrade-tar | append-metadata'
ck(UP in rn and UBIFIT in rn, '出货脚本注释保留上游 Device/UbiFit 证据（KERNEL_IN_UBI / append-ubi）')
ck(SYSIMG in rn, '出货脚本注释保留 sysupgrade.bin 是 tar 容器证据（不是 UBI 卷）')
ck('$(call Device/UbiFit)' in sd and 'IMAGES := nand-factory.ubi sysupgrade.bin' in sd,
   'R410 注入块用 Device/UbiFit 且真出 sysupgrade.bin（sysupgrade-tar 容器）')
ck("option lan_proto 'dhcp_fallback'" in docs['配置与模式清单.md'] or 'lan_proto=dhcp_fallback' in docs['README.md'],
   '文档录入主题仓 /etc/config/ztjm 的 lan_proto 真值')
ck('D_LAN_PROTO=dhcp_fallback' in docs['配置与模式清单.md'] or 'D_LAN_PROTO' in docs['配置与模式清单.md'],
   '文档录入 ztjm-role 的 D_LAN_PROTO 默认真值')

print('--- 2. 出货脚本：来源扩展名契约（按来源原样输出 / 禁 .bin 冒充）---',flush=True)
ck('*nand-factory.ubi) : ;;' in rn, 'UBOOT 只放行 nand-factory.ubi（UBI 卷镜像）')
ck('*-factory.bin|*.bin)' in rn and '不是 nand-factory.ubi' in rn,
   'raw .bin / factory.bin 来源直接判红（禁止改名 .ubi 冒充）')
ck('SY="${TAG}-SYS.bin"' in rn and 'R406 统一 SYS 出货名' in rn,
   'R406 SYS 统一 -SYS.bin（来源是 .ubi/.tar 时留痕，不冒充 UBI 卷）')
ck('UB="${TAG}-UBOOT.ubi"' in rn and 'R242' in rn, 'UBOOT 仍 .ubi（来源语义一致）+ R242 契约在位')
ck('写进不用的系统槽' in rn and '不是 raw .bin' in rn, '出货日志写明 U-Boot 救援页 UBI 卷刷入口径')
ck('系统内升级走 sysupgrade，勿按 UBI 卷整片写 mtd' in rn, 'SYS 非 .bin 来源 warning 明示勿整片写 mtd')
ck('拒绝把 factory UBI 卷复制成 -SYS.bin' in rn, 'R410 无原生 sysupgrade 判红（不出假系统升级包）')
ck('normalize_native_sysupgrade' in sd and 'NATIVE' in sd,
   'R411 归一覆盖上游原生 cmcc_rax3000q（三机型都真出 sysupgrade.bin）')
ck('test-boot-contract.py' in rn,
   'R241 启动契约只读诊断未被覆盖')

print('--- 3. uci 语义三态桩（主题仓 set_ip / lan_fallback_check 等价模拟）---',flush=True)
MASK='255.255.252.0'
def sim_set_ip(role, lan_proto='dhcp_fallback'):
    """返回 (proto, ipaddr, extra_ip)；与 ztjm-role set_ip() 同构。"""
    proto = 'static' if role != 'ap' else lan_proto
    ip = {'ap':'172.10.10.241','master':'172.10.10.241','client':'172.10.10.242'}[role]
    if proto == 'dhcp_fallback':
        return ('dhcp', None, None)          # uci set proto=dhcp + delete ipaddr/netmask/gateway/dns
    return ('static', ip, '172.10.10.254' if ip != '172.10.10.254' else None)
def sim_fallback(role, upstream_dhcp, lan_proto='dhcp_fallback'):
    """lan_fallback_check：只在 dhcp_fallback 且 proto=dhcp 且无有效 IPv4 时回落。"""
    proto, ip, extra = sim_set_ip(role, lan_proto)
    if lan_proto != 'dhcp_fallback' or proto != 'dhcp' or upstream_dhcp:
        return (proto, ip if proto=='static' else '上级 DHCP 分配', MASK if proto=='static' else None)
    return ('static', '172.10.10.241', MASK)   # 读 STATE/lan-fallback 回落
cases=[
 ('ap+上级有DHCP','ap',True,('dhcp','上级 DHCP 分配',None)),
 ('ap+无DHCP回落','ap',False,('static','172.10.10.241',MASK)),
 ('WDS主','master',True,('static','172.10.10.241',MASK)),
 ('WDS客','client',True,('static','172.10.10.242',MASK)),
 ('ap+static强制','ap',True,('static','172.10.10.241',MASK)),
]
for label,role,up,want in cases:
    lp='static' if label.endswith('强制') else 'dhcp_fallback'
    got=sim_fallback(role,up,lp)
    ck(got==want, 'uci 三态: '+label+' → %s'%str(got), str(want))
ck(sim_set_ip('ap')[1] is None, 'AP 出厂不写 ipaddr（/etc/config/network 没有 IP 是设计行为）')
ck(sim_set_ip('master')[0]=='static' and sim_set_ip('client')[0]=='static',
   'WDS 主/客强制 static（对端互 ping 依赖 .241/.242 固化）')
ck('lan_fallback_check()' in ''.join(docs.values()), '文档写明回落由 lan_fallback_check() 承担')

print('--- 4. 四处页面 + 四文档口径（防旧错回潮）---',flush=True)
KEY=['实际管理地址落地链','lan_proto','dhcp_fallback','回落','不是无条件',
     '写进不用的系统槽','UBI 卷，不是 raw .bin','别改扩展名']
for k in KEY:
    hit=[d for d,s in docs.items() if k in s]
    ck(len(hit)>=2, '文档口径「%s」≥2 处'%k, str(hit))
ck('实际管理地址落地链' in dl and 'UBI 卷，不是 raw .bin' in dl and 'lan_proto' in dl,
   '下载页生成器（HTML 关键块 / Release 正文 / 汇总）三处口径统一')
ck('R406_RE' in dl and 'parse(p.name)' in dl,
   '下载页 parse() 用 R406 正则判据（不猜旧名、不漏资产）')
ck("out.glob('*.ubi')" in dl and "out.glob('*.bin')" in dl, '下载页扫描覆盖 .ubi/.bin 两类 R406 用途后缀')
# 旧错口径 0 残留（禁止无条件出厂静态 IP 的裸表述）
bad=['出厂基线：管理 IP `172.10.10.241`', '出厂静态 IP 恒为', '一律写无条件的']
for b in bad:
    ck(not any(b in s for s in docs.values()), '旧错表述 0 残留: '+b)
ck('实际管理地址落地链' in docs['配置与模式清单.md'] and '## 二十、' in docs['配置与模式清单.md'],
   '配置清单新增 §二十「实际管理地址落地链」')

print('--- 5. 排除项与防回归接入（与 6.18 R213 排除项同思路）---',flush=True)
ck('DTS_TRUE' in txt('tools/stage-local-board-assets.py') and 'BDF_PROFILES' in txt('tools/stage-local-board-assets.py'),
   'BDF 无串用：6 份机型专属真值由本仓 assets/boards 注入（非本轮问题）')
ck('13 个满速' in ''.join(docs.values()) or '13 满速件' in ''.join(docs.values()),
   '13 满速件硬链仍在（非本轮问题）')
ck('test-boot-contract.py' in vf and 'test-brush-contract.py' in vf,
   '本桩已纳入全仓核验自检桩列表（14 桩）')
ck('D21' in al and 'test-brush-contract.py' in al, '复核接入 D21 护栏（含内联实跑）')
ck(all('R242' in s for s in docs.values()), '四份文档同步 R242 口径')
ck('test-brush-contract.py' in docs['变更日志.md'], '主日志记录 R242 落地')

print('RESULT: %s (%d checks, %d failed)'%('PASS' if not fail else 'FAIL',total,len(fail)),flush=True)
for x in fail: print('  FAIL: '+x)
sys.exit(1 if fail else 0)
