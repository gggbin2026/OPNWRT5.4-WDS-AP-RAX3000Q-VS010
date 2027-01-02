#!/usr/bin/env python3
"""R246 · 修复前历史实证基线核验桩（先核验、再动手）。

用途：以后任何修复/优化之前先跑本桩，确认「VS010 实机绿灯 / 2.4G 满格 /
有线 NSS-ECM 满速」那一版的历史实证基线没被漂移，然后再改代码，避免反复试错。

历史真源（逐字取自本仓留存的实证文档，不臆造）：
  · 变更日志.md：R215 满速/满格底线硬链、R216 开机绿灯固化进编译期 DTS、
    R217 删 br-lan 回退改「只等无线 VAP 注册，开机纯绿不闪」；
  · assets/boards/cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用/：
    README.md + 两份 board-2.bin.meta，实机日志 ① = size 131156 /
    sha=d5e813cd… / variant（空）/ 2.4G 信号满格 / 两个 phy 注册 /
    两次 qmi caldata downloaded；日志 ⑤ = 缺 QCN6122 BDF 时 5G 靠
    caldata_1.bin / ART 也能起；
  · assets/dts/ipq5000-vs010.dts 头部第 23 次：骨架 kkstone rax3000q，
    GPIO/LED/pinctrl/bootargs/分区按实机 vs010.dtb 反编译（311 节点）+
    VS010文件.txt 实机 SSH 日志修正；r23 按实机改回 mesh GPIO33 / pwr GPIO31 /
    唯一 wps GPIO34（恩山互刷变砖案例正是复位键 GPIO 不一致）；
  · assets/dl/README.md：完整串口日志实证 nss core 0 booted successfully /
    ECM init complete / 有线 NSS-ECM 加速早已在跑；且如实标注无线 NSS 模块
    虽编入加载、当时 ath11k 因 Q6 解析 BDF 崩溃（phyrf_bdf.c:6245 →
    WMI ready -110）没起来，换通用 BDF 后仍「待实机刷入验证」。

🔴 如实边界：历史实证覆盖「开机绿灯 + 有线满速 + 2.4G 满格」，
「5G 无线满速 / 无线 NSS 加速生效」历史上没有实机结论，本桩不冒充。
"""
import pathlib, hashlib, re, sys

R = pathlib.Path('.')

# R443 · 历轮章节已去重合并到 归档/历轮完整记录.md；文档读取视图 = 现行段 + 归档全文。
CURRENT_DOCS = {'README.md', 'RELEASE_NOTES.md', '变更日志.md', '配置与模式清单.md'}
_ARCH_VIEW = R / '归档' / '历轮完整记录.md'
_CUR_ABS = {(R / d).resolve() for d in CURRENT_DOCS}
def docview(p):
    p = pathlib.Path(p)
    q = p if p.is_absolute() else R / p
    s = q.read_text('utf8', 'ignore') if q.is_file() else ''
    if q.resolve() in _CUR_ABS and _ARCH_VIEW.is_file():
        s += '\n' + _ARCH_VIEW.read_text('utf8', 'ignore')
    return s

fail = []
total = 0

def ck(cond, desc, got=''):
    global total
    total += 1
    if not cond:
        fail.append('%s%s' % (desc, (' → ' + str(got)[:160]) if got else ''))
        print('  FAIL ' + desc, flush=True)
    else:
        print('  OK   ' + desc, flush=True)

def txt(p):
    return docview(p)

def sha(p):
    return hashlib.sha256((R / p).read_bytes()).hexdigest()

BDF = ('assets/boards/cucc_vs010/5.4-line/'
       'cucc_vs010-VS010实机满格档-5.4.164专用')
DL = 'assets/dl/README.md'
DTS = 'assets/dts/ipq5000-vs010.dts'
LOG = '变更日志.md'

COMMON = [
    'CONFIG_PACKAGE_kmod-qca-nss-drv=y',
    'CONFIG_PACKAGE_kmod-qca-nss-dp=y',
    'CONFIG_PACKAGE_kmod-qca-nss-ecm-standard=y',
    'CONFIG_PACKAGE_kmod-qca-nss-drv-wifi-meshmgr=y',
    'CONFIG_PACKAGE_kmod-qca-ssdk-nohnat=y',
    'CONFIG_PACKAGE_kmod-ath11k=y',
    'CONFIG_PACKAGE_ath11k-firmware-ipq5018=y',
    'CONFIG_PACKAGE_ath11k-firmware-qcn6122=y',
    'CONFIG_PACKAGE_qca-nss-fw-ipq50xx-retail=y',
    'CONFIG_ATH11K_NSS_SUPPORT=y',
    'CONFIG_PACKAGE_kmod-zram=y',
    'CONFIG_PACKAGE_zram-swap=y',
]

# 机型 → (目录, IPQ5018 sha16, QCN6122 sha16)
PROFILES = {
    'cucc_vs010': (BDF, 'd5e813cd0e523fff', 'b6cbcddc3395d0f5'),
    'cmcc_rax3000q': ('assets/boards/cmcc_rax3000q/5.4-line',
                      'd5e813cd0e523fff', 'b6cbcddc3395d0f5'),
    'cmcc_mr3000d-ci': ('assets/boards/cmcc_mr3000d-ci/5.4-line',
                        '76194d62979742c2', '56ef3da4f28f94a6'),
}

print('--- 1. 历史实证文档在位（修复前必读） ---', flush=True)
for p in [LOG, BDF + '/README.md', BDF + '/IPQ5018/hw1.0/board-2.bin.meta',
          BDF + '/QCN6122/hw1.0/board-2.bin.meta', DL, DTS,
          '配置与模式清单.md', 'README.md', 'RELEASE_NOTES.md']:
    ck((R / p).is_file(), '历史实证文档在位：' + p)

print('--- 2. 实机满格档 README 关键锚点未漂移 ---', flush=True)
b = txt(BDF + '/README.md')
for s in ['实机信号满格的那份 BDF 为唯一真源',
          'vs010-custom/reference/boards/vs010/5.4-line/',
          'd5e813cd0e523fff', 'b6cbcddc3395d0f5',
          'qmi-board-id=96', 'board_id 0x60',
          '日志 ①', 'phyrf_bdf.c', '日志 ⑤ 已证明缺它时 5G 靠',
          'BDF 补不了 ART']:
    ck(s in b, '实机满格档 README 锚点：' + s[:46])
ck('131133 B' in b and '不建议刷' in b,
   'R150 的 131133B 移植实验档仅作格式对照、不建议刷（防误换基线）')

print('--- 3. 两份 .meta 逐行回算实物 ---', flush=True)
for chip, bid, a493, h16 in [('IPQ5018', '36', '5', 'd5e813cd0e523fff'),
                             ('QCN6122', '96', '3', 'b6cbcddc3395d0f5')]:
    p = '%s/%s/hw1.0/board-2.bin' % (BDF, chip)
    mt = txt(p + '.meta')
    raw = (R / p).read_bytes()
    ck(len(raw) == 131156 and raw[:16] == b'QCA-ATH11K-BOARD',
       '%s 实物 131156B + QCA-ATH11K-BOARD 魔数' % chip)
    ck(re.search(r'sha256=([0-9a-f]{64})', mt).group(1) == sha(p),
       '%s .meta 整文件 sha 与实物一致' % chip)
    ck(re.search(r'payload=131072 B @84，sha=([0-9a-f]{64})', mt).group(1)
       == hashlib.sha256(raw[84:84 + 131072]).hexdigest(),
       '%s .meta payload@84 sha 与实物一致' % chip)
    ck('qmi-board-id=' + bid in mt and '@493=' + a493 in mt,
       '%s 容器匹配键 board-id=%s / @493=%s（5.4 Q6 合法值）' % (chip, bid, a493))
    ck('实机' in mt and '来源=本仓 vs010-custom/reference/boards/vs010/5.4-line/' in mt,
       '%s .meta 实机实证与真源口径留档' % chip)
    ck(sha(p).startswith(h16), '%s 与历史实机满格档 sha 一致' % chip)

print('--- 4. 6 份机型专属 BDF 与历史基线对齐（不串用） ---', flush=True)
seen = {}
for dev, (base, h1, h2) in PROFILES.items():
    for chip, h in [('IPQ5018', h1), ('QCN6122', h2)]:
        p = '%s/%s/hw1.0/board-2.bin' % (base, chip)
        ck((R / p).is_file() and sha(p).startswith(h),
           '%s %s = 历史基线 %s…' % (dev, chip, h), sha(p)[:16] if (R / p).is_file() else '缺')
        seen[(dev, chip)] = sha(p)
ck(seen[('cmcc_mr3000d-ci', 'IPQ5018')] != seen[('cucc_vs010', 'IPQ5018')]
   and seen[('cmcc_mr3000d-ci', 'QCN6122')] != seen[('cucc_vs010', 'QCN6122')],
   '3000D-CI 5.4 移植专属档 ≠ VS010/3000Q 实机满格档（禁止共用）')

print('--- 5. 三份 DTS 互异 + VS010 实机 GPIO / 绿灯 / bootargs ---', flush=True)
ds = {n: txt('assets/dts/ipq5000-%s.dts' % n).encode('utf8')
      for n in ('vs010', 'rax3000q', 'mr3000d-ci')}
ck(len({hashlib.sha256(v).hexdigest() for v in ds.values()}) == 3,
   '三机型 DTS 互异 3/3（各自独立真源）')
d = txt(DTS)
for s in ['第 23 次：VS010 源码编译线 DTS', 'vs010.dtb（运行态 FDT 反编译，311 节点）',
          '实机 FDT 只有【一个】wps 键 GPIO34', 'mesh GPIO33 / pwr GPIO31',
          'bootargs-append 也按实机 /proc/cmdline 补回',
          'led-boot = &led_mesh;', 'led-running = &led_mesh;',
          'led-failsafe = &led_mesh;', 'gpios = <&tlmm 33 GPIO_ACTIVE_LOW>',
          'gpios = <&tlmm 31 GPIO_ACTIVE_LOW>', 'default-state = "on"',
          'default-state = "off"', 'ubi.block=0,1']:
    ck(s in d, 'R255 恒绿 DTS 锚点：' + s[:50])

print('--- 6. 13 满速件三份 .config 逐行 =y ---', flush=True)
for f in ('config/.config.vs010', 'config/.config.rax3000q', 'config/.config.3000d-ci'):
    lines = set(txt(f).splitlines())
    miss = [x for x in COMMON if x not in lines]
    ck(not miss, '%s 12 项公共满速件全 =y' % f, miss)
    ck(not any(l.startswith('CONFIG_IPV6=y') for l in lines),
       '%s 编译期 IPv6 残留 0' % f)
    ck('CONFIG_PACKAGE_iperf3=y' in lines, '%s R244 主题包测速二进制在位' % f)

print('--- 7. 有线 NSS/ECM 串口实证留档 + 无线未实证如实标注 ---', flush=True)
dl = txt(DL)
for s in ['nss core 0 booted successfully', 'ECM init complete',
          '**有线 NSS/ECM 加速：早已在跑**', 'nss_wifi_meshmgr_init_module',
          'phyrf_bdf.c:6245', 'WMI ready -110', '待实机刷入验证']:
    ck(s in dl, 'assets/dl/README 实证锚点：' + s[:46])

print('--- 8. 主日志历史决策与「不再保留的旧结论」 ---', flush=True)
lg = txt(LOG)
for s in ['R215 | 满速/满格底线硬链', 'R216 | 开机绿灯 + 黄闪模式固化进编译期 DTS',
          'R217 | 删 `br-lan` 回退', '**不再保留的旧结论**（防下次改错）',
          '**不变量**']:
    ck(s in lg, '变更日志历史基线锚点：' + s[:46])

print('--- 9. 推倒后已知差异登记（防把推倒口径当 bug 修回去） ---', flush=True)
four = [txt(x) for x in ('README.md', 'RELEASE_NOTES.md', '配置与模式清单.md', LOG)]
for s in ['S96ztjm-role', '配置 100% 由固件仓按模式固化', 'stage-local-devices.py',
          'pin-target-profile.py', 'panic=0', 'qcn6122/hw1.0',
          '99_vs010-minimal']:
    ck(any(s in x for x in four), '现行文档登记推倒后口径：' + s[:46])
fs = txt('tools/ensure-fullspeed.sh')
ck('ath11k/qcn6122/hw1.0' in fs and '小写别名' in fs,
   'R245 小写 BDF 别名双落位未退化（ath11k 5.4 实际按小写查找）')

print('--- 修复前核验结论 ---', flush=True)
print('  基线：开机绿灯（0.1 = mesh on / pwr off）+ 2.4G 信号满格'
      '（IPQ5018 d5e813cd…）+ 有线 NSS/ECM 满速（13 件硬链）。', flush=True)
print('  R259 回正：r23/r29.63 曾把「GPIO33=绿 / GPIO31=红」当物理灯色，实机亮度实验'
      '证明相反（GPIO31=绿 / GPIO33=红）；VS010 已交换 gpios 绑定，0.1 语义不变。', flush=True)
print('  推倒后 5 项已知差异：① 99_vs010-minimal 运行期 uci-defaults 已删、'
      '配置全归主题包 S96ztjm-role；② device 注入 + profile 钉死；'
      '③ DTS bootargs 加 root=/dev/ubiblock0_1 / panic=0；'
      '④ BDF 需大写 QCN6122 与小写 qcn6122 双落位；'
      '⑤ 主题包 ipk 为 24.10 gzip-tar 双容器（v1.0.38 属历史归档；现行 Release 走 /releases/latest，现行 v1.0.54 / R384 见 R263 节）。', flush=True)
print('  🔴 历史无实机结论：5G 无线满速 / 无线 NSS 加速生效 / 长稳。', flush=True)
print('RESULT: %s (%d checks, %d failed)' % ('PASS' if not fail else 'FAIL', total, len(fail)), flush=True)
sys.exit(1 if fail else 0)
