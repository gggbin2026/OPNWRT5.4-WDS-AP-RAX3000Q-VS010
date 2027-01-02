#!/bin/sh
# R215/R225/R228/R229 · 满速/满格底线硬链（精简包不许掉性能）
# R229: 修 R228 后 3000D-CI 又被「上游 ipq-wifi 包符号」误判 ——
#   R228 把「机型专属 ipq-wifi 包」放进 512M 档真值链，但 make defconfig 会丢弃
#   【上游源码树无定义】的 CONFIG_PACKAGE_*（本仓 check-no-protocols.py 注释 r29.65ae
#   早已写明「这不是漏选」）。上游 R1 树没有 ipq-wifi-cmcc_mr3000d-ci 包定义，
#   .config.3000d-ci 里那行 defconfig 后必消失 → 又把合法机型误杀了，且违背
#   「BDF 注入只认本仓 assets/boards、不去上游取任何 BDF」的既有口径。
#   R229 把该符号降为软诊断，512M 档真值链改用不受 defconfig 漂移的实物锚点：
#   本仓 DTS #ifndef 256M 分支 + 0x3b00000 + ①已注入的专属 BDF 逐字节实物。
# R228: 修 #14「3000D-CI 缺满速件 CONFIG_ATH11K_MEM_PROFILE_256M=y」误判 ——
#   该符号是 kkstone 专有，直系上游 R1 的 mac80211/Config.in 没有，make defconfig 会丢弃；
#   3000D-CI 是 512 MiB DDR3L，内存档由 DTS reserved-memory 0x3b00000 分支 + 运行期
#   vs010-mem-check 承担，不该强求 256M 档符号（.config.3000d-ci 注释 r29.65p 已写明）。
#   改为机型分档：3000D-CI 验 512M 等价真值链且禁止误带 256M 档；另两机型仍硬要 256M 档。
#   12 项公共满速件全机型 =y 强校验不变，不放水。
# 只做三件硬校验 + 一份逐字节真值注入; 不加插件、不加配置层、不加常驻、不 reload。
#  ① 机型专属 BDF 真值 → 注入固件 files/lib/firmware/ath11k/...
#  R225: 三机型各自读本仓 assets/boards/<机型>/5.4-line/ 下专属 BDF，
#        cmcc_mr3000d-ci 用 5.4 移植专属档(76194d62/56ef3da4)，
#        VS010 / RAX3000Q 用逐字节相同的实机满格档(d5e813cd/b6cbcddc)但各自落位；
#        护栏强制 3000D-CI 专属 sha ≠ 共用档 sha，防「共用」悄悄回来。
#  ② .config 有线/无线满速件(NSS/ECM/SSDK/ath11k/NSS固件/zram) 全在
#     + 机型内存档分口径(3000D-CI=512M 档 DTS 真值 / 其余=256M 档符号)
#  ③ IPv6 编译项仍全关(精简没误伤全速件)
# 任一不满足 → ::error:: + exit 1（拒编，不放水、不回退 stable）。
set -eu
WS="${GITHUB_WORKSPACE:-$(pwd)}"
FILES="$WS/openwrt/files"
BOARDS="$WS/assets/boards"
CFG="$WS/openwrt/.config"
DEV="${1:-${ZTJM_DEVICE:-cucc_vs010}}"
say(){ echo "[fullspeed] $*"; }
die(){ echo "::error::[fullspeed] $*"; exit 1; }
sha(){ sha256sum "$1" 2>/dev/null | awk '{print $1}'; }

# 机型 → 专属 BDF 目录 + 两份完整 sha256 真值
case "$DEV" in
  cucc_vs010)
    BASE="cucc_vs010/5.4-line/cucc_vs010-VS010实机满格档-5.4.164专用"
    WANT_IPQ=d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b
    WANT_QCN=b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090 ;;
  cmcc_rax3000q)
    BASE="cmcc_rax3000q/5.4-line"
    WANT_IPQ=d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b
    WANT_QCN=b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090 ;;
  cmcc_mr3000d-ci)
    BASE="cmcc_mr3000d-ci/5.4-line"
    WANT_IPQ=76194d62979742c20e4addcbcd0e90b51092e6a2ae0986f59ccb1e316e2cd240
    WANT_QCN=56ef3da4f28f94a6d77b5a037e09827c876a152f27ef14edbfd97abb9367ed6b ;;
  *) die "未知机型 '$DEV'（拒绝用共用档兜底）" ;;
esac
# 🔴 3000D-CI 必须与共用档不同（用户口径：不要 3000Q 和 3000D-CI 共用）
if [ "$DEV" = cmcc_mr3000d-ci ]; then
  COMMON=d5e813cd0e523fffbe69246f8f8a4db6a7af8b379ad60d49de762fdb4ebba68b
  [ "$WANT_IPQ" != "$COMMON" ] && [ "$WANT_QCN" != b6cbcddc3395d0f5f199da3919e50d2d5a932d0f8c3baf9a588ea68b1eecb090 ] \
    || die "3000D-CI 专属 BDF 真值与共用档相同，禁止共用"
fi

# ---------- ① 无线满格：机型专属 BDF 逐字节注入 ----------
# 决定射频功率表/board-id/@493 档位，是"无线满格"的唯一硬依据；
# 源码树原生 BDF 是共用档，旧链 apply-official-bdf.py 预检失败会回退 stable → 不保证满格。
ASSETS="$BOARDS/$BASE"
[ -d "$ASSETS" ] || die "缺机型专属 BDF 真源目录 $ASSETS（不去上游取任何 BDF）"
say "机型 $DEV → 本仓专属真源 assets/boards/$BASE"
for pair in "IPQ5018:$WANT_IPQ" "QCN6122:$WANT_QCN"; do
  B=${pair%%:*}; WANT=${pair#*:}
  SRC="$ASSETS/$B/hw1.0/board-2.bin"
  [ -f "$SRC" ] || die "缺 $DEV 专属真值 $B/hw1.0/board-2.bin"
  GOT=$(sha "$SRC")
  [ "$GOT" = "$WANT" ] || die "$DEV $B 专属真值不匹配: 期望 $(printf '%.8s' "$WANT")… 实得 $GOT"
  SZ=$(wc -c < "$SRC" | tr -d ' ')
  [ "$SZ" = 131156 ] || die "$DEV $B 尺寸异常 $SZ (应 131156)"
  [ "$(head -c16 "$SRC")" = "QCA-ATH11K-BOARD" ] || die "$DEV $B 缺 QCA-ATH11K-BOARD 魔数"
  DST="$FILES/lib/firmware/ath11k/$B/hw1.0"
  mkdir -p "$DST"
  cp -f "$SRC" "$DST/board-2.bin"
  [ "$(sha "$DST/board-2.bin")" = "$WANT" ] || die "$DEV $B 注入后掉档"
  say "✅ $DEV 专属 BDF $B 注入 files/lib/firmware/ath11k/$B/hw1.0/board-2.bin (sha=$(printf '%.8s' "$GOT")… $SZ B)"
  # 🔴 R245 修订（TTL 逐字实证）：ath11k 5.4 QSDK 对第二颗芯片按【小写 qcn6122/hw1.0】
  #   查找固件 —— 实机日志 `ath11k soc:wifi1@c000000: qcn6122` 后紧跟
  #   `failed to fetch board-2.bin or board.bin from qcn6122/hw1.0` → `qmi failed to fetch bdf`
  #   → `qmi failed to load board data file:-12`（ENOMEM），5G 射频拿不到 BDF 就起不来。
  #   Linux 文件系统大小写敏感，大写 QCN6122/ 它看不见。同一真值再落一份小写别名，
  #   不是新档、不是跨机型串用；两份 sha 必须相同，掉档判红。
  if [ "$B" = QCN6122 ]; then
    DST2="$FILES/lib/firmware/ath11k/qcn6122/hw1.0"
    mkdir -p "$DST2"
    cp -f "$SRC" "$DST2/board-2.bin"
    [ "$(sha "$DST2/board-2.bin")" = "$WANT" ] || die "$DEV qcn6122 小写别名掉档"
    [ "$(sha "$DST2/board-2.bin")" = "$(sha "$DST/board-2.bin")" ] || die "$DEV QCN6122 大写/小写两份真值不一致（禁止串档）"
    say "✅ $DEV 同真值小写别名 qcn6122/hw1.0/board-2.bin（ath11k 5.4 实际查找路径；sha 与大写档一致）"
  fi
done
if [ "$DEV" = cmcc_mr3000d-ci ]; then
  say "✅ 3000D-CI 与 3000Q/VS010 分档：专属 payload 独立 FEM/功率表，5.4 容器头(qmi-board-id=36/96)不依赖 DTS variant"
else
  say "ℹ $DEV 与 VS010 满格档逐字节相同属历史实证（官方 6.x RAX3000Q payload 亦相同），非与 3000D-CI 共用"
fi

# ---------- ② 有线/无线满速：编译项硬校验 ----------
# NSS 数据面 / ECM 转发加速 / SSDK 交换 / wifi-meshmgr / ath11k 双固件 / NSS 固件 /
# ATH11K_NSS_SUPPORT + 256M 内存档 = 满速链；少一件就降速或无线起不来。
[ -s "$CFG" ] || die "缺 .config，无法核验满速件"
NEED='CONFIG_PACKAGE_kmod-qca-nss-drv
CONFIG_PACKAGE_kmod-qca-nss-dp
CONFIG_PACKAGE_kmod-qca-nss-ecm-standard
CONFIG_PACKAGE_kmod-qca-nss-drv-wifi-meshmgr
CONFIG_PACKAGE_kmod-qca-ssdk-nohnat
CONFIG_PACKAGE_kmod-ath11k
CONFIG_PACKAGE_ath11k-firmware-ipq5018
CONFIG_PACKAGE_ath11k-firmware-qcn6122
CONFIG_PACKAGE_qca-nss-fw-ipq50xx-retail
CONFIG_ATH11K_NSS_SUPPORT
CONFIG_PACKAGE_kmod-zram
CONFIG_PACKAGE_zram-swap'
N=0; BAD=0
for k in $NEED; do
  if grep -qxF "$k=y" "$CFG"; then N=$((N+1));
  else say "❌ 缺满速件 $k=y"; BAD=$((BAD+1)); fi
done
# ---------- ②b R228 机型内存档分口径（不放水：用等价真值替代，不是删断言） ----------
if [ "$DEV" = cmcc_mr3000d-ci ]; then
  # 上游 R1 mac80211/Config.in 无 ATH11K_MEM_PROFILE 符号(kkstone 专有)，defconfig 会丢弃；
  # 3000D-CI 512M 档真值链 = DTS #ifndef 256M 分支 + reg 0x3b00000 + 机型专属 ipq-wifi 包。
  if grep -qxF 'CONFIG_ATH11K_MEM_PROFILE_256M=y' "$CFG"; then
    die "3000D-CI 误带 256M 档符号（应走 512M 档 DTS reserved-memory 0x3b00000）"
  fi
  DTS="$WS/assets/dts/ipq5000-mr3000d-ci.dts"
  [ -s "$DTS" ] || die "缺 3000D-CI 512M 档 DTS 真源 $DTS"
  grep -q '#ifndef CONFIG_ATH11K_MEM_PROFILE_256M' "$DTS" || die "3000D-CI DTS 缺 512M 档 #ifndef 256M 分支"
  grep -q '0x3b00000' "$DTS" || die "3000D-CI DTS 缺 0x3b00000 reserved-memory 真值"
  # R229 实物锚点：① 已注入的专属 BDF 必须仍是 3000D-CI 真值（不受 defconfig 漂移）
  BDF="$FILES/lib/firmware/ath11k/IPQ5018/hw1.0/board-2.bin"
  [ "$(sha "$BDF")" = "$WANT_IPQ" ] || die "3000D-CI 512M 档实物锚点丢失：专属 BDF 未注入/被覆盖"
  # R229 软诊断：上游源码树无该包定义时 defconfig 必丢弃，不是掉档、不判红；
  #   专属板级数据由本仓 assets/boards 注入 files/，不依赖上游 ipq-wifi 包。
  if grep -qxF 'CONFIG_PACKAGE_ipq-wifi-cmcc_mr3000d-ci=y' "$CFG"; then
    say "ℹ 上游树恰有 ipq-wifi-cmcc_mr3000d-ci 包定义（defconfig 保留）；专属 BDF 仍由本仓注入"
  else
    say "ℹ 上游树无 ipq-wifi-cmcc_mr3000d-ci 包定义（defconfig 按设计丢弃），专属 BDF 已由本仓 assets/boards 注入 files/，不依赖上游 ipq-wifi 包"
  fi
  say "✅ 3000D-CI 512M 档：DTS #ifndef 256M 分支 + 0x3b00000 + 专属 BDF 实物 76194d62…（上游无 MEM_PROFILE 符号，跳过 256M 档断言）"
else
  if grep -qxF 'CONFIG_ATH11K_MEM_PROFILE_256M=y' "$CFG"; then :;
  else say "❌ 缺满速件 CONFIG_ATH11K_MEM_PROFILE_256M=y"; BAD=$((BAD+1)); fi
  say "✅ $DEV 256M 档：CONFIG_ATH11K_MEM_PROFILE_256M=y 硬链在"
fi
# ---------- ②c R265 ECM 编译期依赖链（防"关了依赖还硬查 ECM"的隐形拒编） ----------
# 上游 qca-nss-ecm/Makefile:38-40: +kmod-ipt-conntrack +iptables-mod-extra +kmod-qca-nss-drv
#   +kmod-br-netfilter +kmod-pppoe；iptables-mod-extra 又依赖 iptables +kmod-ipt-extra。
# R261 类精简把 iptables / iptables-mod-extra 关掉后，defconfig 会静默丢弃 ECM，
# 上面 13 件只剩 12 件 → "缺 1 个满速件"但看不出根因。这里把依赖链钉死并给出可修提示。
ECM_DEPS='kmod-ipt-conntrack iptables-mod-extra iptables kmod-ipt-extra kmod-br-netfilter'
for k in $ECM_DEPS; do
  grep -qxF "CONFIG_PACKAGE_$k=y" "$CFG" || \
    die "ECM 编译期依赖 $k 缺失 → defconfig 会丢弃 kmod-qca-nss-ecm-standard；上游 qca-nss-ecm/Makefile 的 +iptables-mod-extra 链不可关（R265，仅编译期依赖，不启用防火墙服务）"
done
say "✅ ECM 编译期依赖链 5/5 在位（iptables / iptables-mod-extra / kmod-br-netfilter 仅编译期，firewall 服务仍全关）"

# ---------- ②d R266 满速依赖闭包：从【编译现场上游 Makefile】动态反查 .config（不放水） ----------
# ②c 是固定 5 项清单；②d 直接读上游 qca-nss-ecm/Makefile 的 DEPENDS:= / DEPENDS+= ，
# 把每个 +dep 与条件依赖 +PACKAGE_x:y 反查成 CONFIG_PACKAGE_*=y 要求。上游哪天多一条
# 依赖、或改名/挪目录，CI 当场指出具体包名，绝不再出现「静默丢 ECM、只报缺 1 个满速件」。
# 找不到 Makefile 也不跳过：退回内置最小闭包硬校验，照样逐项 =y 判定。
ECMMK="$WS/openwrt/package/kernel/qca/qca-nss-ecm/Makefile"
python3 - "$CFG" "$ECMMK" <<'PY' || exit 1
import sys,re,pathlib
cfg=pathlib.Path(sys.argv[1]); mk=pathlib.Path(sys.argv[2])
on=set()
for l in cfg.read_text('utf8').splitlines():
    m=re.match(r'^CONFIG_(?:PACKAGE_)?(.+)=y$',l)
    if m: on.add(m.group(1))
# 内置最小闭包（上游 qca-nss-ecm/Makefile:37-41 + 官方 iptables-mod-extra 的 iptables +kmod-ipt-extra 链）
BUILTIN={'kmod-ipt-conntrack','iptables-mod-extra','kmod-qca-nss-drv','kmod-br-netfilter','kmod-pppoe',
         'iptables','kmod-ipt-extra','kmod-ipt-core','libip4tc','libxtables'}
strong=set(BUILTIN); cond=[]; found=False
if mk.is_file():
    txt=mk.read_text('utf8','replace'); lines=[]; buf=''
    for l in txt.splitlines():
        s=l.rstrip()
        if s.endswith('\\'): buf+=s[:-1]+' '
        else: lines.append(buf+s); buf=''
    if buf: lines.append(buf)
    inside=False
    for l in lines:
        st=l.strip()
        if re.match(r'define KernelPackage/qca-nss-ecm/(?:Default|standard)\b',st): inside=True; continue
        if st=='endef': inside=False; continue
        if inside and re.search(r'\bDEPENDS(?::=|\+=)',l):
            found=True
            raw=re.sub(r'^[:+]=','',l.split('DEPENDS',1)[1]).strip()
            for tok in raw.split():
                if tok.startswith('@'):
                    # @(TARGET_ipq50xx||...) 目标条件：括号内任一 CONFIG_<token>=y 即满足
                    alts=re.findall(r'[A-Za-z0-9_]+',tok)
                    if alts and not any(a in on for a in alts):
                        print('::error::[fullspeed] ECM 目标条件 '+tok+' 未满足（.config 无对应 CONFIG_*=y）→ defconfig 会丢弃 ECM，拒绝编出降速固件（R266）')
                        sys.exit(1)
                if not tok.startswith('+'): continue
                b=tok[1:]
                if b.startswith('PACKAGE_') and ':' in b:
                    pre,post=b.split(':',1); cond.append((pre[len('PACKAGE_'):],post))
                elif ':' not in b: strong.add(b)
    if not found: print('::warning::[fullspeed] ECM Makefile 在位但未解析到 DEPENDS，退回内置闭包硬校验（不放水）')
else:
    print('::warning::[fullspeed] 编译现场未找到 qca-nss-ecm/Makefile，退回内置闭包硬校验（不放水）')
need=set(strong); need.add('kmod-qca-nss-ecm-standard')
for pre,post in cond:
    if pre in on: need.add(post)
missing=sorted(k for k in need if k not in on)
if missing:
    print('::error::[fullspeed] 满速依赖闭包缺口：'+', '.join(missing)+' 未 =y → make defconfig 会丢弃 kmod-qca-nss-ecm-standard，拒绝编出降速固件（R266）')
    sys.exit(1)
print('[fullspeed] ✅ 满速依赖闭包闭合：ECM standard 强依赖 %d/%d + 条件依赖 %d/%d + iptables 链 =y（%s）'%
      (len(strong),len(strong),len([1 for p,q in cond if p in on]),len(cond),
       '上游 Makefile 动态解析' if found else '内置闭包兜底'))
PY
# 恢复的 3 项只作编译期依赖：firewall 服务一旦被选中立即判红（防止「顺手开了防火墙」跑偏）
if grep -qxF 'CONFIG_PACKAGE_firewall=y' "$CFG"; then
  die "firewall 服务被选中：R265 恢复 iptables 只作 ECM 编译期依赖，不得启用防火墙服务（R266 满速闭包）"
fi
say "✅ 满速闭包零放水：13 满速件 + ECM 依赖链 + 上游 DEPENDS 动态反查 + firewall 服务仍全关"

N=$((N+1))
[ "$BAD" = 0 ] || die "缺 $BAD 个满速件，拒绝编出降速固件"
say "✅ 满速编译件 $N/$N 全在(NSS数据面/ECM/SSDK/wifi-meshmgr/ath11k双固件/NSS固件/内存档/zram)"

# ---------- ③ 精简没误伤：IPv6 仍全关 ----------
V=$(grep -cE '^[A-Z_0-9]*(IPV6|ipv6)[A-Z_0-9]*=y' "$CFG" || true)
[ "$V" = 0 ] || die "IPv6 编译项仍有 $V 项 =y（精简底线破了）"
say "✅ IPv6 =y 残留 0；=y 包数 $(grep -c '^CONFIG_PACKAGE_.*=y' "$CFG")（精简只砍无用插件）"
say "✅ 满速/满格底线已锁：零常驻、零 wifi reload、零地址 flush、零新插件"
