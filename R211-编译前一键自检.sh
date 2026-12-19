#!/bin/sh
# VS010-5.4 · R210 优化后「能编译 / 无线满格 / 低占用」一键自检
# 用法: 在仓库根目录 sh R211-编译前一键自检.sh
# 全程只读: 不改仓库、不联网、不编译; 任一项不符则 exit 1 并列出明细。
set -u
R="${GITHUB_WORKSPACE:-$(pwd)}"; BAD=0
ok(){ echo "  ✅ $1"; }
no(){ echo "  ❌ $1"; BAD=$((BAD+1)); }
ck(){ [ "$1" = "$2" ] && ok "$3 ($2)" || no "$3 (期望 $2, 实得 $1)"; }
echo "========== R210 编译前一键自检 =========="
echo "  仓根: $R"

# ── 一、workflow 结构(编译链未被优化动过) ──
echo "--- ① workflow 结构 ---"
W="$R/.github/workflows/build.yml"
[ -f "$W" ] || { no "缺 .github/workflows/build.yml"; echo "RESULT: FAIL"; exit 1; }
python3 - "$W" <<'PY' || BAD=1
import sys,yaml,re,pathlib
p=pathlib.Path(sys.argv[1]); d=yaml.safe_load(p.read_text()); bad=[]
def ck(c,m):
    if c: print('  ✅ '+m)
    else: print('  ❌ '+m); bad.append(m)
ck(list(d['jobs'].keys())==['meta','build','publish','cleanup'],'4 个 job 齐全')
ck(len(d['jobs']['build']['steps'])==24,'build 24 步')
runs=[s for j in d['jobs'].values() for s in j.get('steps',[]) if isinstance(s,dict) and s.get('run')]
ck(len(runs)==27,'27 个 run 块(与线上 0527ab5 同数)')
ck('make' in d['jobs']['build']['steps'][19]['run'],'编译步含 make')
ck('vs010-bdf-guard.sh check' in d['jobs']['build']['steps'][3]['run'],'满格BDF守护判红链在')
names=[]
for j in d['jobs'].values():
    names.append(j.get('name') or '')
    for s in j.get('steps',[]):
        if isinstance(s,dict) and (s.get('name') or s.get('run')): names.append(s.get('name','') or '')
cn=sum(1 for n in names if re.search(r'[\u4e00-\u9fff]',n))
ck(cn==len(names),'Actions 中文名覆盖 %d/%d'%(cn,len(names)))
sys.exit(1 if bad else 0)
PY
[ "$BAD" -gt 0 ] || :

# ── 二、满格无线真值(实机满格档) ──
echo "--- ② 无线满格真值 ---"
for b in IPQ5018 QCN6122; do
  want=d5e813cd0e52; [ "$b" = QCN6122 ] && want=b6cbcddc3395
  f=$(find "$R/nwrt/reference" -path "*/$b/hw1.0/board-2.bin" -type f | head -1)
  got=$(sha256sum "$f" 2>/dev/null | cut -c1-12)
  ck "$got" "$want" "$b 满格真值锁"
done
ck "$(find "$R/nwrt/bdf-verified" -type f|wc -l)" "8" "bdf-verified 守护小包文件数"
ck "$(find "$R/ATR文件" -type f|wc -l)" "8" "ATR/ART 备份文件数"
ck "$(find "$R/ATR文件/wifi_fw" -type f|wc -l)" "3" "wifi_fw 三份"
ck "$(find "$R/5.4系统备份文件" -type f|wc -l)" "1" "5.4 系统备份"
sh "$R/nwrt/tools/vs010-bdf-guard.sh" check "$R" > /tmp/r211-self-bdf.log 2>&1 \
  && ok "bdf-guard check: $(tail -1 /tmp/r211-self-bdf.log)" \
  || { no "bdf-guard check 掉档(拒编)"; tail -5 /tmp/r211-self-bdf.log; }

# ── 三、低占用 / 长稳 ──
echo "--- ③ 资源占用低 ---"
for f in "$R"/nwrt/.config.*; do
  ck "$(grep -c '^CONFIG_PACKAGE_.*=y' "$f")" "238" "$(basename "$f") 包数(零新增)"
done
ck "$(grep -rlE 'USE_PROCD=1|procd_set_param respawn' "$R/nwrt/files" 2>/dev/null|wc -l)" "0" "无 procd 常驻守护"
ck "$(grep -c '常驻守护：仅 vs010-tick' "$R/nwrt/diy-part2.sh")" "1" "diy-part2 常驻唯一断言"
T="$R/nwrt/files/usr/sbin/vs010-tick"
[ -f "$T" ] && { grep -q 'tail -n 512' "$T" && ok "tick: logread 限 512 行" || no "tick: 缺 512 行有界扫描";
                  grep -q '60' "$T" && ok "tick: 60s 基础轮询/分频" || no "tick: 缺分频"; } || no "缺 vs010-tick"
for k in '238 包零新增' '常驻仅 `vs010-tick`' '30s 轮询且后台标签暂停' '升级暂存 32 MiB' '内核 console 只留 INFO 以上'; do
  grep -qF "$k" "$W" && ok "长稳声明: $k" || no "长稳声明缺: $k"
done

# ── 四、编译链完整性 ──
echo "--- ④ 编译链 ---"
ck "$(find "$R/nwrt/tools" -type f|wc -l)" "71" "nwrt/tools 脚本数"
ck "$(find "$R/nwrt/scripts" -type f 2>/dev/null|wc -l)" "0" "重复镜像已删(0)"
ck "$(grep -c 'scripts/ci' "$W")" "0" "workflow 无失效 ci fallback"
NSH=$(find "$R" -type f -name '*.sh' | wc -l); NBAD=0
for f in $(find "$R" -type f -name '*.sh'); do sh -n "$f" 2>/dev/null || NBAD=$((NBAD+1)); done
ck "$NBAD" "0" "$NSH 个 .sh 语法全过"
(cd "$R" && sha256sum -c CHECKSUMS.sha256 > /tmp/r211-self-sum.log 2>&1) \
  && ok "CHECKSUMS.sha256 全过" || { no "CHECKSUMS 校验失败"; grep -v ': OK' /tmp/r211-self-sum.log|head -5; }

echo "========== 自检结果 =========="
if [ "$BAD" = 0 ]; then echo "  RESULT: PASS — 编译链 / 满格真值 / 低占用 全部在位"; exit 0
else echo "  RESULT: FAIL — 共 $BAD 项不符, 请勿直接 Run workflow"; exit 1; fi
