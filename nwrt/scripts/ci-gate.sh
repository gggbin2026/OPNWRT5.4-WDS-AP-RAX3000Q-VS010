#!/bin/sh
# ═══════════════════════════════════════════════════════════════════
# R78.5 · 编译前秒级门禁（一个文件 / 一条命令 / 一行输出）
#
#   sh nwrt/scripts/ci-gate.sh     →   [ci-gate] ✅ N/N PASS
#
# 只查「会让 GitHub 拒跑 / make 挂掉 / 出半残固件」的硬条件。
# 其余文档审计（老仓 1307 行 verify.sh）已归档到 nwrt/archive/legacy/，不进 CI。
# R79：新增 ⑯ 校验 workflow 真身与 nwrt/ 内快照副本 SHA256 一致（防两份不同步）。
#
# ★ #26/#28 的根因：GitHub 对「含 ${{ }} 的 run 块」按
#   「run 字节数 + 每行 10 空格缩进」算表达式长度，上限 21000；
#   报错版 = 20847 + 299×10 = 23837 → 解析阶段直接拒，jobs=0。
#   这条限制发生在 job 启动【之前】，只能在 push 前本地查，CI 里查不到。
# ═══════════════════════════════════════════════════════════════════
set -eu
cd "$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)" || exit 1
python3 - "$@" <<'PY'
import yaml, pathlib, re, subprocess, shutil, tempfile, os, sys, time, hashlib

ROOT = pathlib.Path.cwd()
WF = ROOT/'.github/workflows/build.yml'
INJ = ROOT/'scripts/ci/inject-rootfs.sh'
F = []
TOT = [0]
def ck(name, cond, detail=''):
    TOT[0] += 1
    if cond:
        if VERBOSE: print('  PASS ', name)
    else:
        print('  FAIL ', name, '|', str(detail)[:260].replace('\n',' ')); F.append(name)

VERBOSE = '-v' in sys.argv
t0=time.time()
try:
    src = WF.read_text(); d = yaml.safe_load(src); ck('① build.yml YAML 可解析', bool(d))
except Exception as e:
    print('  FAIL  ① build.yml YAML 可解析 |', e); print('[ci-gate] ❌ 解析失败'); sys.exit(1)

# ── ② 平台隐藏限制 + 每个 run 块语法 ──────────────────────────────
runs=[]; badn=[]; over=[]; big=[]
for jn,j in d['jobs'].items():
    for i,st in enumerate(j.get('steps',[]),1):
        r=st.get('run')
        if not isinstance(r,str): continue
        n=len(r.splitlines()); L=len(r.encode())+10*n       # GitHub 口径：含缩进
        has='${{' in r
        runs.append((L,has,jn,str(st.get('name',''))[:26]))
        if has and L>20000: over.append((L,jn,st.get('name')))
        if L>26000: big.append((L,jn,st.get('name')))
        t=re.sub(r'\$\{\{[^}]*\}\}','X',r)
        if subprocess.run(['bash','-n'],input=t,capture_output=True,text=True).returncode:
            badn.append((jn,i,st.get('name')))
ck('② 全部 run 块 bash -n', not badn, badn)
ck('③ ★ 含 ${{ 的 run 块 < 20000（GitHub 21000 红线）', not over, over)
ck('④ ★ 单 run 块 < 26000（防巨型块回归）', not big, big)
mx=max(runs) if runs else (0,False,'','')
if VERBOSE: print('       最大 run 块 %d B %s %s'%(mx[0],'★' if mx[1] else ' ',mx[3]))
ck('⑤ 外置注入脚本存在且 bash -n', INJ.is_file() and
   subprocess.run(['bash','-n'],input=INJ.read_text(),capture_output=True,text=True).returncode==0)

# ── ⑥ 注入门禁真跑：6 组合 mock（3 机型 × 2 用途），证明配置确实进 rootfs ──
M = pathlib.Path(tempfile.mkdtemp(prefix='nwrt-gate-'))
try:
    # R79：定制层在 nwrt/，mock 目录必须同构（注入脚本读 nwrt/files*）
    (M/'nwrt').mkdir(parents=True, exist_ok=True)
    for n in ['files','files.wds','files.ap','files.vs010','files.rax3000q','files.mr3000d-ci','files.manifest','scripts']:
        s=ROOT/n
        if s.is_dir(): shutil.copytree(s,M/'nwrt'/n)
        elif s.is_file(): (M/'nwrt'/n).parent.mkdir(parents=True,exist_ok=True); shutil.copy2(s,M/'nwrt'/n)
    sh=M/'openwrt/package/base-files/files/etc/shadow'
    sh.parent.mkdir(parents=True,exist_ok=True)
    sh.write_text('root:x:0:0:root:/root:/bin/ash\ndaemon:*:1:1:daemon:/var:/bin/false\n')
    subprocess.run(['git','init','-q'],cwd=M/'openwrt',check=True,capture_output=True)
    subprocess.run(['git','-c','user.email=a@b','-c','user.name=a','commit','-q',
                    '--allow-empty','-m','mock'],cwd=M/'openwrt',check=True,capture_output=True)
    # 34 项镜像回读清单（从 workflow 的「固件内容回读」step 现抓，不另抄一份）
    rr=[x for x in d['jobs']['build']['steps'] if '固件内容回读' in str(x.get('name',''))][0]['run']
    items=re.findall(r"chkg\s+(\S+)\s+'([^']*)'",rr)
    for dev,prof in [('vs010','wds'),('vs010','ap'),('rax3000q','wds'),('rax3000q','ap'),('mr3000d-ci','wds'),('mr3000d-ci','ap')]:
        e=os.environ.copy(); e.update(GITHUB_WORKSPACE=str(M),GITHUB_STEP_SUMMARY=str(M/'sum.md'),
            NWRT_DEVICE=dev,NWRT_PROFILE=prof,NWRT_BUILD_STAMP='20261203')
        r=subprocess.run(['bash',str(M/'nwrt/scripts/ci/inject-rootfs.sh')],cwd=M,env=e,
                         capture_output=True,text=True,timeout=60)
        ck('⑥ 注入门禁真跑 %s/%s'%(dev,prof),r.returncode==0,(r.stdout+r.stderr)[-300:])
        bad=[]
        for rel,needle in items:
            if needle in ('ssid5=WDS-Z','ssid2=AP-WIFI') and (needle=='ssid5=WDS-Z')!=(prof=='wds'): continue
            q=M/'openwrt/files'/rel
            if not q.exists(): bad.append('缺 '+rel)
            elif needle and needle not in q.read_text(errors='ignore'): bad.append(rel+' 缺 '+needle)
        ck('⑦ 镜像回读 %s/%s（workflow chkg %d 项）'%(dev,prof,len(items)),not bad,bad[:5])
finally:
    shutil.rmtree(M,ignore_errors=True)

# ── ⑧ 运行时红线（决定「不卡顿 / 不死机 / 配置在」）─────────────────
def rd(p): return (ROOT/p).read_text(errors='ignore') if (ROOT/p).exists() else ''
frag=rd('config/wds-ap.fragment'); seed=rd('config/common.seed')
seed618=rd('config/flyfish-6.18-nss.seed')
ck('⑧ NSS 12.2-156 + LOW 红线（防长跑 OOM 杀 hostapd）',
   'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' in seed618 and 'CONFIG_NSS_MEM_PROFILE_LOW=y' in seed618
   and 'CONFIG_NSS_FIRMWARE_VERSION_12_2=y' in src)
ck('⑨ 出厂 R109 自动信道 / HE160 / HE40 / 28（三份 user.cfg 一致）',
   all(rd(f).count('ch5g=auto')==1 and rd(f).count('htmode=HE160')==1 and rd(f).count('ch24g=auto')==1 and rd(f).count('ht24=HE40')==1 and rd(f).count('txpower=28')==1
       for f in ['files/etc/nwrt/user.cfg','files.wds/etc/nwrt/user.cfg','files.ap/etc/nwrt/user.cfg']))
inits=' '.join(p.read_text(errors='ignore') for p in (ROOT/'files/etc/init.d').glob('*') if p.is_file())
ck('⑩ 零 procd 常驻（12 个 init.d 全一次性）',
   'USE_PROCD=1' not in inits and 'procd_open_instance' not in inits)
# R78.6：OK/INFO 类裸 logger 必须全走 nwrt_qlog（quiet 下不写），只剩 WARN/FAILED
_bad=[]
for p in (ROOT/'files').rglob('*'):
    if p.is_file() and p.stat().st_size<200000 and p.name!='log.sh':
        for i,l in enumerate(p.read_text(errors='ignore').splitlines(),1):
            if 'logger -t' in l and not any(k in l for k in ('FAILED','WARN','ERROR','CRIT')):
                _bad.append(str(p.relative_to(ROOT))+':'+str(i))
ck('⑪ logd 64KB 环形 + quiet + OK/INFO 日志全收敛（logread 只剩异常）',
   "log_size='64'" in inits and "log_type='circular'" in inits
   and (ROOT/'files/etc/nwrt/log-level').read_text().strip()=='quiet'
   and 'etc/nwrt/log.sh' in rd('files.manifest') and not _bad, _bad[:4])
ck('⑫ 状态页 4 秒轮询 + WDS 2.4G 彻底关总闸 + R78.3 功率真下发',
   'setInterval(tick,4000)' in rd('files/www/luci-static/ubnt/nwrt-traffic.js')
   and 'R78.2 WDS 2.4G' in rd('files/usr/sbin/nwrt-apply-mode')
   and 'R78.3 发射功率' in rd('files/usr/sbin/nwrt-apply-config'))
# ★ R78.12：R78.4 日志分级批量替换把 log.sh 引入行插到首行，shebang 被挤到第 3 行
#   → execve ENOEXEC / shell fallback 后 start() 只定义不调用 → S21 没建 br-lan、S23 没补 phy，
#   实机表现「有线无线都不通」。首行必须是合法 rc.common shebang，否则开机脚本集体静默。
_badsb=[str(p.name) for p in (ROOT/'files/etc/init.d').glob('*') if p.is_file()
        and p.read_text(errors='ignore').splitlines()[0].strip() != '#!/bin/sh /etc/rc.common']
ck('⑬ 全部 init.d 首行 = #!/bin/sh /etc/rc.common（防开机脚本集体静默）',
   not _badsb, _badsb)
# ★ R78.13：对照 5.4 老仓「配置注入两次 → 多个 br-lan」，本地真跑 49 checks
#   （manifest 全覆盖 / 无追加式写 UCI / 出厂段唯一 / 4 组合模拟注入 / 界面精简）
_r = subprocess.run([sys.executable, str(ROOT/'scripts/verify-inject-once.py')],
                    capture_output=True, text=True)
ck('⑭ 注入唯一性回归 49 checks（防多个 br-lan / 漏注入）',
   _r.returncode==0, (_r.stdout+_r.stderr)[-300:])
# ★ R78.14：配置注入链路【真跑】——mock uci/wifi + 真实 /bin/sh 跑 nwrt-apply-mode，
#   8 场景（4 组合首启 / 升级保持 / 旧 overlay 污染名 / phy 晚到 / WDS 客户端）
#   逐项回读 UCI 最终值，证明 user.cfg 的 auto/HE160/HE40/WDS-Z 真的进了无线配置，
#   且 .configured 只写一次。静态 grep 抓不到「首启根本没调 apply-config」这类时序 bug。
_r2 = subprocess.run([sys.executable, str(ROOT/'scripts/verify-bootchain.py')],
                     capture_output=True, text=True)
ck('⑮ 配置注入链路真跑 70 checks（首启/升级/污染名/phy晚到/客户端）',
   _r2.returncode==0, (_r2.stdout+_r2.stderr)[-300:])

# ── ⑯ R79 · workflow 真身（GitHub 执行）与 nwrt/ 快照副本（校验脚本读）必须一致 ──
REPO = ROOT.parent
real = REPO/'.github/workflows/build.yml'
snap = ROOT/'.github/workflows/build.yml'
ck('⑯ workflow 真身与 nwrt/ 快照副本逐字节一致（防两份不同步）',
   real.is_file() and snap.is_file() and
   hashlib.sha256(real.read_bytes()).digest() == hashlib.sha256(snap.read_bytes()).digest(),
   '缺文件' if not (real.is_file() and snap.is_file()) else 'SHA256 不一致')
# ── ⑰ R79 · 定制层与上游源码树零路径冲突 ──
conflicts = []
for p in ROOT.rglob('*'):
    if p.is_file():
        rel = p.relative_to(REPO).as_posix()
        if not rel.startswith('nwrt/'): conflicts.append(rel)
ck('⑰ 定制层全在 nwrt/ 命名空间（merge upstream 零冲突）', not conflicts, conflicts[:4])

# ── ⑱ R80 · 大原则落地（ping 提示标红 / 日志唯一 / 配置不重复注入）──
_r3 = subprocess.run([sys.executable, str(ROOT/"scripts/check-principles.py")],
                     capture_output=True, text=True)
ck('⑱ 大原则落地 6 checks（ping 标红/日志合并/首启生效/无重复注入）',
   _r3.returncode==0, (_r3.stdout+_r3.stderr)[-300:])

# ── ⑲ R83/R87 · 上游修复保住 + 三机型一次出 + BDF 已补齐 ──
_up = ROOT/'scripts/check-upstream-fixes.py'
ck('⑲ 上游修复体检脚本存在', _up.is_file())
_y = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('⑲ workflow 编译前真调用 check-upstream-fixes.py', 'check-upstream-fixes.py' in _y)
ck('⑲ both 已放开三机型（6 行 matrix / 无 both 限定）',
   _y.count('device: mr3000d-ci') >= 2 and 'vs010|rax3000q) ;; *) GO=false' not in _y)
_f = (ROOT/'config/wds-ap.fragment').read_text(encoding='utf-8')
ck('⑲ 三机型 DEVICE_PACKAGES 齐（含各自 BDF）',
   all(('DEVICE_'+d+'=') in _f and 'ipq-wifi-'+d in _f
       for d in ('cucc_vs010','cmcc_rax3000q','cmcc_mr3000d-ci')))
_fl87 = (ROOT/'docs/刷机与验收.md').read_text(encoding='utf-8')
ck('⑲ 刷机文档写明 R87 已补齐 BDF 且仍标红 caldata -110 风险',
   'R87 · MR3000D-CI 专用 BDF 已补齐' in _fl87 and
   'board-fallback.sh' in _fl87 and 'ath11k_patch_mac' in _fl87)

# ── ⑳ R84 · 精简 / 上游自动同步 / 首页 README ──
_home = ROOT/'README.home.md'
_readme = REPO/'README.md'
ck('⑳ 根 README 是本仓实际（不是上游 H3C 介绍）',
   _readme.is_file() and 'VS010-6.18' in _readme.read_text(encoding='utf-8')
   and 'H3C Magic NSS：OpenWrt 主线' not in _readme.read_text(encoding='utf-8'))
ck('⑳ README.home.md 副本与根 README 逐字节一致',
   _home.is_file() and _home.read_bytes() == _readme.read_bytes())
ck('⑳ 精简/同步/预检/本地同步 4 脚本齐',
   all((ROOT/'scripts'/n).is_file() for n in
       ('prune-unrelated.sh','sync-files.py','upstream-preflight.sh','sync-upstream.sh')))
_y84 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('⑳ workflow 编译前真调用 upstream-preflight.sh',
   'upstream-preflight.sh' in _y84 and _y84.find('上游比对与吸收') < _y84.find('- name: Feeds'))
_prune = (ROOT/'scripts/prune-unrelated.sh').read_text(encoding='utf-8')
ck('⑳ 精简脚本保护 qualcommax / generic / 3 个 .config / nwrt',
   all(x in _prune for x in ('qualcommax','generic','common.config','kmods-extra.config','h3c.config','nwrt/')))
_sync = (ROOT/'scripts/sync-files.py').read_text(encoding='utf-8')
ck('⑳ 同步器黑名单含 nwrt/ 与 README.md（不覆盖定制）',
   "'nwrt/'" in _sync and "'README.md'" in _sync and '绝不删' in _sync)
ck('⑳ 大原则文档固化「编译前比对上游」',
   '编译前比对上游' in (ROOT/'docs/VS010-6.18-修改大原则.md').read_text(encoding='utf-8'))

# ── ㉑ R85 · 真瘦身（历史压缩 + 增强精简） ──
_c = ROOT/'scripts/compact-repo.sh'
ck('㉑ 历史压缩脚本存在', _c.is_file())
_cs = _c.read_text(encoding='utf-8') if _c.is_file() else ''
ck('㉑ 压缩脚本默认 dry-run 且需 --yes-i-understand 才动',
   'MODE=dry' in _cs and '--yes-i-understand' in _cs and 'force-with-lease' in _cs)
ck('㉑ 压缩脚本带本地备份 tag', 'backup-pre-compact-' in _cs)
_ps = (ROOT/'scripts/prune-unrelated.sh').read_text(encoding='utf-8')
ck('㉑ 精简脚本有 --deep 资料档且默认不删',
   '--deep' in _ps and 'DEEP=0' in _ps and "nwrt/最新UBOOT-RAX3000Q-VS010X64" in _ps)
ck('㉑ 精简脚本写明「GitHub size 含历史」并指向压缩脚本',
   'GitHub' in _ps and 'compact-repo.sh' in _ps)
_sy = (REPO/'UPSTREAM-SYNC.md').read_text(encoding='utf-8')
ck('㉑ 同步文档写明 296.8MB / 73,488 历史才是大头',
   '296.8' in _sy and '73,488' in _sy and 'compact-repo.sh' in _sy)
ck('㉑ 首页 README 给出瘦身命令',
   'compact-repo.sh' in (REPO/'README.md').read_text(encoding='utf-8'))

# ── ㉒ R86 · 编译树来自上游 checkout，本仓无源码树也能编 ──
_y86 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('㉒ 第二次 checkout 指向上游 FlyFish-go/H3C-Magic-NSS',
   'repository: FlyFish-go/H3C-Magic-NSS' in _y86 and
   _y86.find('repository: FlyFish-go/H3C-Magic-NSS') > _y86.find('- name: Checkout 本仓'))
ck('㉒ checkout 到 openwrt/ 且 ref 默认 h3c-magic',
   'path: openwrt' in _y86 and "'h3c-magic'" in _y86 and 'fetch-depth: 1' in _y86)
ck('㉒ Assemble .config 三片段存在性早停 + 来自 $CI_DIR',
   _y86.count('$CI_DIR/common.config') >= 1 and
   '上游树缺 $CI_DIR/$f' in _y86)
ck('㉒ PIN 不再写死 1ccf836（改为 40hex 格式校验）',
   "grep -qxF 'PIN_FLYFISH_6_18_NSS=1ccf836" not in _y86 and
   '^[0-9a-f]{40}$' in _y86)
_pf = (ROOT/'scripts/upstream-preflight.sh').read_text(encoding='utf-8')
ck('㉒ preflight 读编译树 HEAD 且不再无条件下载整树',
   'git -C "$TREE" rev-parse HEAD' in _pf and '编译树就是上游最新' in _pf)
_su = (ROOT/'scripts/sync-upstream.sh').read_text(encoding='utf-8')
ck('㉒ sync-upstream 不再把源码写回本仓（无 --tree .）',
   '--tree .' not in _su and '只更新 PIN' in _su)
_sl = ROOT/'scripts/slim-to-custom-layer.sh'
ck('㉒ 纯定制层精简脚本存在且带 workflow 防呆',
   _sl.is_file() and 'repository: FlyFish-go/H3C-Magic-NSS' in _sl.read_text(encoding='utf-8')
   and 'MODE=dry' in _sl.read_text(encoding='utf-8'))
ck('㉒ 文档写明本仓无源码树 / 编译树来自上游',
   '纯定制层' in (REPO/'README.md').read_text(encoding='utf-8') and
   'checkout 上游' in (REPO/'UPSTREAM-SYNC.md').read_text(encoding='utf-8'))

# ── ㉓ R87 · 三机型板级资料：齐全 / 哈希自洽 / BDF 魔数 / 兜底脚本接线 ──
_bd = ROOT/'board'
_ck = (_bd/'CHECKSUMS.sha256').read_text(encoding='utf-8').splitlines() if (_bd/'CHECKSUMS.sha256').is_file() else []
_bad = []
for _line in _ck:
    _h,_rel = _line.split(None,1)
    _f = _bd/_rel.strip()
    if not _f.is_file() or hashlib.sha256(_f.read_bytes()).hexdigest() != _h: _bad.append(_rel.strip())
ck('㉓ board/CHECKSUMS 全自洽', len(_ck)>=16 and not _bad, _bad[:3])
_allbdf = list(_bd.glob('*/bdf/board-*'))
ck('㉓ 三机型 6 份 BDF 齐且魔数正确', len(_allbdf)==6 and
   all(x.read_bytes()[:16]==b'QCA-ATH11K-BOARD' for x in _allbdf), len(_allbdf))
_alldts = list(_bd.glob('*/dts/*.dts'))
ck('㉓ 三机型 3 份 DTS 齐', len(_alldts)==3, len(_alldts))
ck('㉓ MR3000D-CI 两份 BDF = 131188 B 且来源注明官方',
   all((_bd/'cmcc_mr3000d-ci/bdf'/('board-cmcc_mr3000d-ci.'+e)).stat().st_size==131188
       for e in ('ipq5018','qcn6122')) and
   'firmware_qca-wireless' in (_bd/'README.md').read_text(encoding='utf-8'))
_fb = (ROOT/'scripts/board-fallback.sh').read_text(encoding='utf-8')
ck('㉓ 兜底脚本：上游已有不覆盖 / 缺失才 cp / 先自检哈希',
   'sha256sum -c CHECKSUMS.sha256' in _fb and '不覆盖' in _fb and 'cp "$_src" "$_dst"' in _fb)
_pf87 = (ROOT/'scripts/upstream-preflight.sh').read_text(encoding='utf-8')
ck('㉓ preflight 在红线体检之前调用兜底脚本',
   _pf87.find('board-fallback.sh') >= 0 and
   _pf87.find('board-fallback.sh') < _pf87.find('check-upstream-fixes.py'))
ck('㉓ 板级说明写明 BDF≠ART / QCN6122 不改名 / 上游优先',
   all(k in (_bd/'README.md').read_text(encoding='utf-8') for k in ('BDF 补不了','QCN6102','不覆盖')))

# ── ㉔ R88 · 根 CHECKSUMS 防漂移（布局变了必须重算，中间文件不得入库）──
_cs = (REPO/'CHECKSUMS.sha256').read_text(encoding='utf-8').splitlines()
_badcs, _listed = [], set()
for _line in _cs:
    _h, _rel = _line.split(None, 1)
    _rel = _rel.strip(); _listed.add(_rel)
    _f = REPO/_rel
    if not _f.is_file() or hashlib.sha256(_f.read_bytes()).hexdigest() != _h:
        _badcs.append(_rel)
ck('㉔ 根 CHECKSUMS 全自洽（每条路径存在且哈希对）', not _badcs, _badcs[:3])
_allf = {q.relative_to(REPO).as_posix() for q in REPO.rglob('*')
         if q.is_file() and q != (REPO/'CHECKSUMS.sha256') and '.git' not in q.relative_to(REPO).parts
         and not q.relative_to(REPO).as_posix().startswith(('.r98-backup-','.r99-backup-','.VS010-6.18-R99-backup-'))}
_orphan = sorted(_allf - _listed)
ck('㉔ 仓内无未登记文件（防中间产物/布局漂移）', not _orphan, _orphan[:3])

# ── ㉕ R89 · 实机回读倒逼：无线硬拦 / 开机兜底 / IPv6 委派 / 自检脚本 ──
_y89 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('㉕ build.yml 把 ath11k 产物从软诊断升级为硬条件 C',
   'R89 编译产物缺 ath11k.ko' in _y89 and 'err "R89' in _y89)
ck('㉕ 镜像回读硬查 ath11k/mac80211/BDF×2/rc.d×14',
   all(k in _y89 for k in ('KO89=', 'MAC89=', 'IPQ5018/hw1.0', 'S28nwrt-ap-fallback',
                           'S97nwrt-led', 'S98nwrt-led-color', 'S99nwrt-entry-guard', 'etc/uci-defaults/99-nwrt-firstboot')))
_fb = (ROOT/'files/etc/uci-defaults/99-nwrt-firstboot').read_text(encoding='utf-8')
ck('㉕ uci-defaults 兜底含 enable 全服务 / 补无线 / 关委派 / 防重复',
   all(k in _fb for k in ('enable', 'nwrt-wifi-bringup', 'nwrt-apply-mode boot',
                          'dhcp.lan.dhcpv6', '.firstboot-r89', 'exit 0')))
_fc = (ROOT/'files/usr/sbin/nwrt-factory-check').read_text(encoding='utf-8')
ck('㉕ 实机自检覆盖 6 层且给修复建议',
   all(k in _fc for k in ('ath11k.ko', 'board-2.bin', 'S24nwrt-mode', 'mediaurlbase',
                          'delegate', 'RESULT: PASS')))
_mf = (ROOT/'files.manifest').read_text(encoding='utf-8')
ck('㉕ manifest 登记了兜底与自检两个新文件',
   'etc/uci-defaults/99-nwrt-firstboot' in _mf and 'usr/sbin/nwrt-factory-check' in _mf)
_d89 = (ROOT/'files/etc/config/dhcp').read_text(encoding='utf-8')
_n89 = (ROOT/'files/etc/config/network').read_text(encoding='utf-8')
ck('㉕ IPv6 前缀委派静态就关（dhcpv6/ra disabled + delegate 0）',
   "option dhcpv6 'disabled'" in _d89 and "option ra 'disabled'" in _d89
   and _n89.count("option delegate '0'") == 1)
ck('㉕ 两份 workflow 逐字节一致',
   hashlib.sha256((REPO/'.github/workflows/build.yml').read_bytes()).digest()
   == hashlib.sha256((ROOT/'.github/workflows/build.yml').read_bytes()).digest())

# ── ㉖ R90 · 迁移完整性（配置 / 界面 / 主题 / 用途机型层，防「加了文件忘登记」）──
_f = ROOT/'files'
_mf = [l.strip() for l in (ROOT/'files.manifest').read_text(encoding='utf-8').splitlines()
       if l.strip() and not l.startswith('#')]
_all = {q.relative_to(_f).as_posix() for q in _f.rglob('*') if q.is_file()}
_orphan = sorted(_all - set(_mf))          # 实体有、清单没 → 不会进固件
_miss = sorted(set(_mf) - _all)            # 清单有、实体没 → 注入会 exit 1
ck('㉖ nwrt/files/ 零孤儿（所有实体都被 manifest 登记，才会进固件）', not _orphan, _orphan[:3])
ck('㉖ files.manifest 零缺件', not _miss, _miss[:3])
ck('㉖ manifest 登记了 R90 静态 uhttpd 入口', 'etc/config/uhttpd' in _mf)
for _p in ('wds', 'ap'):
    _d = ROOT/f'files.{_p}'
    ck(f'㉖ files.{_p} 界面四件套齐（setup.htm / user.cfg / profile / product）',
       all((_d/x).is_file() for x in (
           'usr/lib/lua/luci/view/admin_nwrt/setup.htm',
           'etc/nwrt/user.cfg', 'etc/nwrt/profile', 'etc/nwrt/product')))
    _u = (_d/'etc/nwrt/user.cfg').read_text(encoding='utf-8')
    ck(f'㉖ files.{_p}/user.cfg 出厂 auto/HE160/HE40/28 + 本模式 SSID',
       all(k in _u for k in ('ch5g=auto', 'htmode=HE160', 'ht24=HE40', 'txpower=28',
                             'WDS-Z' if _p == 'wds' else 'AP-WIFI')))
for _d in ('vs010', 'rax3000q', 'mr3000d-ci'):
    ck(f'㉖ files.{_d} 有机型级 etc/config/system',
       (ROOT/f'files.{_d}/etc/config/system').is_file())
_css = (_f/'www/luci-static/ubnt/cascade.css').read_text(encoding='utf-8')
ck('㉖ 主题 CSS 完整（@import bootstrap + UBNT 变量 + 主区选择器）',
   all(k in _css for k in ('@import url("/luci-static/bootstrap/cascade.css")',
                           '--ubnt-nav', '#maincontent')))
_ctl = (_f/'usr/lib/lua/luci/controller/admin/nwrt.lua').read_text(encoding='utf-8')
ck('㉖ 控制器注册 admin/nwrt + status/setup/traffic 节点',
   all(k in _ctl for k in ('entry({"admin","nwrt"}', 'action_status_page',
                           'action_setup_page', 'action_traffic')))
ck('㉖ 本模式界面在用途层（公共层不放 setup.htm，避免混模式）',
   not (_f/'usr/lib/lua/luci/view/admin_nwrt/setup.htm').exists()
   and (_f/'usr/lib/lua/luci/view/admin_nwrt/status.htm').is_file())
_u89 = (_f/'etc/config/uhttpd').read_text(encoding='utf-8')
ck('㉖ 静态 uhttpd 根入口（named main + index_page，不依赖 S18）',
   "config uhttpd 'main'" in _u89
   and re.search(r"option index_page\s+'index.html'", _u89) is not None
   and 'cgi_prefix' in _u89 and 'lua_prefix' in _u89)
# UCI 卫生：行内 # 注释会被引擎当成值的一部分
_uci_bad = []
for _cfg in list(_f.glob('etc/config/*')) + list(ROOT.glob('files.*/etc/config/*')):
    if not _cfg.is_file(): continue
    # 逐行扫：\s 含换行会跨行把「合法行首注释」误判成行内注释
    for _ln in _cfg.read_text(encoding='utf-8').splitlines():
        _t = _ln.lstrip()
        if not _t or _t.startswith('#'): continue   # 纯注释行里的井号不算
        if re.search(r'\S[ \t]+#', _ln):
            _uci_bad.append(str(_cfg.relative_to(ROOT))); break
ck('㉖ 所有 UCI 配置无行内 # 注释（解析零歧义）', not _uci_bad, _uci_bad[:3])
# 三层合并模拟：关键件最终必须都在
_merge = set(_all)
for _p in ('wds', 'ap'):
    for _q in (ROOT/f'files.{_p}').rglob('*'):
        if _q.is_file(): _merge.add(_q.relative_to(ROOT/f'files.{_p}').as_posix())
ck('㉖ 三层并集含 setup.htm / status.htm / cascade.css / traffic.js / uhttpd',
   all(k in _merge for k in ('usr/lib/lua/luci/view/admin_nwrt/setup.htm',
                             'usr/lib/lua/luci/view/admin_nwrt/status.htm',
                             'www/luci-static/ubnt/cascade.css',
                             'www/luci-static/ubnt/nwrt-traffic.js',
                             'etc/config/uhttpd')))
ck('㉖ 本地核验脚本存在且可执行',
   (ROOT/'scripts/verify-rootfs-map.sh').is_file()
   and 'verify-rootfs-map' in (ROOT/'scripts/verify-rootfs-map.sh').read_text(encoding='utf-8'))
ck('㉖ 两份 workflow 逐字节一致（R90 加了 uhttpd 回读）',
   hashlib.sha256((REPO/'.github/workflows/build.yml').read_bytes()).digest()
   == hashlib.sha256((ROOT/'.github/workflows/build.yml').read_bytes()).digest()
   and 'chk  etc/config/uhttpd' in (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8'))

# ── ㉗ R91 · 概览页回归 + 三页统一导航条（不动分固件 / 不碰 6 包）──
_v = ROOT/'files/usr/lib/lua/luci/view/admin_nwrt'
_ctl91 = (_f/'usr/lib/lua/luci/controller/admin/nwrt.lua').read_text(encoding='utf-8')
ck('㉗ 控制器注册 overview 节点 + 渲染函数',
   'entry({"admin","nwrt","overview"}' in _ctl91 and 'action_overview_page' in _ctl91)
ck('㉗ manifest 登记概览视图',
   'usr/lib/lua/luci/view/admin_nwrt/overview.htm' in _mf)
ck('㉗ 概览视图实体在公共层（两固件共用，不带模式专属标记）',
   (_v/'overview.htm').is_file()
   and 'data-profile=' not in (_v/'overview.htm').read_text(encoding='utf-8'))
_ov = (_v/'overview.htm').read_text(encoding='utf-8')
ck('㉗ 概览页含 KPI / 射频 / 拓扑 / 网口 / 流量卡 / ping 标红',
   all(k in _ov for k in ('nw-kpis', 'nw-rf', 'nw-topo', 'nw-ports',
                          'data-nwrt-traffic', 'ping 不通', 'nwrt-status-snapshot')))
ck('㉗ 概览页只读零写入（不调 save / uci set / 不新增常驻）',
   all(k not in _ov for k in ('/save', 'uci set', 'os.execute', 'nwrt-tick')))
_nav = []
for _q, _r in (('setup_wds', ROOT/'files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm'),
               ('setup_ap',  ROOT/'files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm'),
               ('status',    _v/'status.htm'),
               ('overview',  _v/'overview.htm')):
    _t = _r.read_text(encoding='utf-8')
    _nav.append((_q, all(k in _t for k in ('class="nw-nav"', "'nwrt','overview'",
                                           "'nwrt','status'", 'nwdsp.build_url'))))
ck('㉗ 四份视图全部带统一导航条（WDS/AP setup + status + overview）',
   all(ok for _, ok in _nav), [q for q, ok in _nav if not ok])
_css91 = (_f/'www/luci-static/ubnt/cascade.css').read_text(encoding='utf-8')
ck('㉗ 主题含导航条样式（桌面 pill + 竖屏横滚 + active 态）',
   all(k in _css91 for k in ('.nw-nav{', '.nw-nav-a.active', '@media(max-width:600px)',
                             'nw-nav-brand')))
_y91 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('㉗ build.yml 镜像回读硬查概览与三页导航',
   'chk  usr/lib/lua/luci/view/admin_nwrt/overview.htm' in _y91
   and 'action_overview_page' in _y91 and '.nw-nav-a.active' in _y91)
ck('㉗ 两份 workflow 逐字节一致（R91）',
   hashlib.sha256((REPO/'.github/workflows/build.yml').read_bytes()).digest()
   == hashlib.sha256((ROOT/'.github/workflows/build.yml').read_bytes()).digest())
_inj91 = (ROOT/'scripts/ci/inject-rootfs.sh').read_text(encoding='utf-8')
ck('㉗ 注入回读含 R91 四视图导航断言',
   'R91 控制器没注册概览节点' in _inj91 and '三页互访断链' in _inj91)
_ver91 = (ROOT/'scripts/verify-rootfs-map.sh').read_text(encoding='utf-8')
ck('㉗ 本地核验脚本含 R91 概览断言',
   'R91 迁移完整性 PASS' in _ver91 and 'overview.htm' in _ver91)
_fc91 = (_f/'usr/sbin/nwrt-factory-check').read_text(encoding='utf-8')
ck('㉗ 实机自检含概览与导航条检查',
   'R91 概览视图在' in _fc91 and '三页统一导航条齐' in _fc91)
# 分固件口径不动：setup.htm 仍只在用途层，门禁反向断言仍在
ck('㉗ 分固件口径不变（公共层无 setup.htm，WDS/AP 各一份）',
   not (_v/'setup.htm').exists()
   and (ROOT/'files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm').is_file()
   and (ROOT/'files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm').is_file())
ck('㉗ R91 未改编译链顺序 / 6 包产物口径',
   all(k in _y91 for k in ('- name: Build\n', '- name: Check the output',
                           '- name: Collect + 改名 + 校验和',
                           '- name: Upload firmware', 'workflow_dispatch')))

# ── ㉘ R92 · BDF 静态注入（修 R89 回读误报，不放宽任何硬校验）──
_bdf = ROOT/'scripts/ci/inject-bdf.sh'
_bdft = _bdf.read_text(encoding='utf-8') if _bdf.is_file() else ''
ck('㉘ inject-bdf.sh 存在且 sh -n 通过',
   _bdf.is_file() and subprocess.run(['sh','-n',str(_bdf)],capture_output=True).returncode==0)
_y92 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
_mer = _y92[_y92.find('name: 合并 rootfs'):_y92.find('name: Download sources')]
ck('㉘ 合并 rootfs 在 inject-rootfs.sh 之后调用 inject-bdf.sh',
   'inject-rootfs.sh' in _mer and 'inject-bdf.sh' in _mer
   and _mer.find('inject-rootfs.sh') < _mer.find('inject-bdf.sh'))
ck('㉘ BDF 取源为 ipq-wifi 包 files（与 install-overlay 同源，不分叉）',
   'package/firmware/ipq-wifi/files' in _bdft and 'nwrt/board' not in _bdft)
ck('㉘ 三机型 BD 映射齐（vs010 / rax3000q / mr3000d-ci）',
   all(k in _bdft for k in ('vs010)        BD=cucc_vs010','rax3000q)     BD=cmcc_rax3000q',
                            'mr3000d-ci)   BD=cmcc_mr3000d-ci')))
ck('㉘ 两条 bus 都注入且带 QCA-ATH11K-BOARD 魔数校验',
   'IPQ5018/hw1.0' in _bdft and 'QCN6122/hw1.0' in _bdft
   and 'QCA-ATH11K-BOARD' in _bdft)
ck('㉘ R89 硬校验未被删除/放宽（仍逐 bus 查 board-2.bin）',
   'for bd in IPQ5018/hw1.0 QCN6122/hw1.0; do' in _y92
   and 'R89 镜像缺 /lib/firmware/ath11k/$bd/board-2.bin' in _y92
   and '[ "$BAD" = 0 ] ||' in _y92)
ck('㉘ 两份 workflow 逐字节一致（R92）',
   hashlib.sha256((REPO/'.github/workflows/build.yml').read_bytes()).digest()
   == hashlib.sha256((ROOT/'.github/workflows/build.yml').read_bytes()).digest())
ck('㉘ 编译链顺序 / 6 包产物口径不变',
   all(k in _y92 for k in ('- name: Build\n','- name: Check the output',
                           '- name: Collect + 改名 + 校验和','- name: Upload firmware')))
# 真跑：mock 编译树里放三机型 6 份源，跑 6 组合，验两份 board-2.bin 与源逐字节一致
_M92 = pathlib.Path(tempfile.mkdtemp(prefix='nwrt-bdf92-'))
try:
    _s92 = _M92/'openwrt/package/firmware/ipq-wifi/files'; _s92.mkdir(parents=True)
    (_M92/'openwrt/files').mkdir(parents=True)
    (_M92/'nwrt/scripts/ci').mkdir(parents=True)
    shutil.copy(_bdf, _M92/'nwrt/scripts/ci/inject-bdf.sh')
    for _bd in ('cucc_vs010','cmcc_rax3000q','cmcc_mr3000d-ci'):
        for _ex in ('ipq5018','qcn6122'):
            (_s92/f'board-{_bd}.{_ex}').write_bytes(
                b'QCA-ATH11K-BOARD' + _bd.encode() + _ex.encode() + b'\x00'*32)
    _ok92 = []
    for _dev, _bd in (('vs010','cucc_vs010'),('rax3000q','cmcc_rax3000q'),
                      ('mr3000d-ci','cmcc_mr3000d-ci')):
        for _pf in ('wds','ap'):
            _fw = _M92/'openwrt/files/lib/firmware/ath11k'
            if _fw.exists(): shutil.rmtree(_fw)
            _e = os.environ.copy(); _e.update(GITHUB_WORKSPACE=str(_M92), NWRT_DEVICE=_dev)
            _r = subprocess.run(['bash',str(_M92/'nwrt/scripts/ci/inject-bdf.sh')],
                                env=_e,capture_output=True,text=True,timeout=30)
            _a = _fw/'IPQ5018/hw1.0/board-2.bin'; _b = _fw/'QCN6122/hw1.0/board-2.bin'
            _ok92.append(_r.returncode==0 and _a.is_file() and _b.is_file()
                         and _a.read_bytes()==(_s92/f'board-{_bd}.ipq5018').read_bytes()
                         and _b.read_bytes()==(_s92/f'board-{_bd}.qcn6122').read_bytes())
    ck('㉘ inject-bdf.sh 真跑 6 组合 RC=0 且两份 board-2.bin 与源逐字节一致',
       all(_ok92), [i for i,v in enumerate(_ok92) if not v])
    _e = os.environ.copy(); _e.update(GITHUB_WORKSPACE=str(_M92), NWRT_DEVICE='bogus')
    ck('㉘ 未知机型必须拒绝（防串机型 BDF）',
       subprocess.run(['bash',str(_M92/'nwrt/scripts/ci/inject-bdf.sh')],
                      env=_e,capture_output=True,timeout=30).returncode!=0)
    (_s92/'board-cucc_vs010.qcn6122').unlink()
    _e.update(NWRT_DEVICE='vs010')
    ck('㉘ BDF 源缺失必须拒绝（不拿半残固件放行）',
       subprocess.run(['bash',str(_M92/'nwrt/scripts/ci/inject-bdf.sh')],
                      env=_e,capture_output=True,timeout=30).returncode!=0)
finally:
    shutil.rmtree(_M92, ignore_errors=True)

# ── ㉘ R99 · IP 直达 + 仿UBNT主题硬校验 ─────────────────────────────
_u99 = (_f/'etc/config/uhttpd').read_text(encoding='utf-8')
_i99 = (_f/'www/index.html').read_text(encoding='utf-8')
_d99 = (_f/'www/luci-static/ubnt/ubnt-dark.css').read_text(encoding='utf-8')
ck('㉘ uhttpd.index_page 值是 index.html（IP 直达自研界面）',
   re.search(r"option index_page\s+'index.html'", _u99) is not None)
ck('㉘ 自研界面左侧竖排菜单 + 24h + 28 默认',
   'class="side"' in _i99 and 'r97tick' in _i99 and '<option selected>28</option>' in _i99)
ck('㉘ 统一 UBNT 深色主题 CSS 在固件且被 cascade.css 吃到',
   'R99-UBNT' in _d99 and 'R99-UBNT' in _css)
ck('㉘ S99 入口守卫 / 验收命令 / aurora sidebar 配置齐',
   all((_f/x).is_file() for x in ('etc/init.d/nwrt-entry-guard',
        'usr/sbin/nwrt-entry-check','etc/config/aurora')))
ck('㉘ manifest 登记 6 个 R99 新件',
   all(x in _mf for x in ('etc/init.d/nwrt-entry-guard','usr/sbin/nwrt-entry-check',
       'etc/config/aurora','www/luci-static/ubnt/ubnt-dark.css',
       'www/luci-static/ubnt/main.css','www/luci-static/ubnt/login.css')) and
   'etc/init.d/nwrt-entry-guard' in rd('files.manifest'))

# ── ㉙ R100 · LED 红灯根因修复硬校验 ─────────────────────────────
_s98 = (_f/'etc/init.d/nwrt-led-color').read_text(encoding='utf-8')
_fb = (_f/'etc/uci-defaults/99-nwrt-firstboot').read_text(encoding='utf-8')
_s99 = (_f/'etc/init.d/nwrt-entry-guard').read_text(encoding='utf-8')
_ec = (_f/'usr/sbin/nwrt-entry-check').read_text(encoding='utf-8')
ck('㉙ S98 先清残留 + 找灯兜底 + 认色轮播 + combo 固定',
   all(x in _s98 for x in ('clear_all','pick_leds','cycle','combo','set_raw')))
ck('㉙ 首启 LED 接管提前到等 phy 之前（不再等 120s）',
   _fb.find('LED 接管') < _fb.find('等待双 phy') and 'LED 接管' in _fb)
ck('㉙ S99 开机最后兜底 LED',
   'nwrt-led-color start' in _s99 and 'LED最后兜底' in _s99
   and 'NO_UCODE_TEMPLATE_INJECT' in _s99
   and 'NO_UCODE_TEMPLATE_INJECT' in rd('files/etc/init.d/luci-fix')
   and "grep -v '\\.ut$'" in _s99
   and "grep -v '\\.ut$'" in rd('files/etc/init.d/luci-fix'))
ck('㉙ 验收命令带版本识别 + LED 实况 + cycle 指引',
   '固件版本识别' in _ec and 'LED 实况' in _ec and 'nwrt-led-set cycle' in _ec)

print()
# ── ㉛ VS010-6.18-R104 · 静态无线 / 2.4G 频宽 / 黄绿交替 / 链接断言 ──
_html = (ROOT/'files/www/index.html').read_text(encoding='utf-8')
ck('㉛ 界面分 5G / 2.4G / 管理三组',
   all(x in _html for x in ('grp-5g','grp-2g','grp-mgmt'))
   and 'btn-scan' in _html and 'pickWds' in _html and 'peer_bssid' in _html
   and 'WANT_C' in rd('files/etc/hotplug.d/ieee80211/20-nss-wifi-netifd')
   and 'nwScanBtn' in rd('files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm'))
ck('㉛ AP 界面有 2.4G 频宽 HE20/HE40',
   'id="f-ht24"' in _html and 'HE20' in _html and 'HE40' in _html)
ck('㉛ 2.4G 标签乱码已修（无 倚频 / &#x5032;）',
   '倚频' not in _html and '&#x5032;' not in _html)
_wap = (ROOT/'files.ap/etc/config/wireless').read_text(encoding='utf-8')
_wwds = (ROOT/'files.wds/etc/config/wireless').read_text(encoding='utf-8')
ck('㉛ 静态无线 AP 版 auto/HE160/HE40/28 且 2.4G 开',
   "option htmode 'HE160'" in _wap and "option channel 'auto'" in _wap and "option txpower '28'" in _wap
   and "option htmode 'HE40'" in _wap and "option disabled '0'" in _wap)
ck('㉛ 静态无线 WDS 版 2.4G 彻底关 + WDS-Z',
   "option ssid 'WDS-Z'" in _wwds and "option disabled '1'" in _wwds)
ck('㉛ 静态无线已登记 manifest', 'etc/config/wireless' in rd('files.manifest'))
_ld = (ROOT/'files/etc/nwrt/led.conf').read_text(encoding='utf-8')
ck('㉛ LED 默认黄绿交替 alternate + 无线优先',
   'LED_TRAFFIC_MODE=alternate' in _ld and 'LED_TRAFFIC_DEV=auto' in _ld)
_s98b = (ROOT/'files/etc/init.d/nwrt-led-color').read_text(encoding='utf-8')
ck('㉛ S98 支持 alternate 守护档且 WiFi 优先',
   '"$MODE" = alternate' in _s98b and 'phy*-ap*' in _s98b)
_yb = (ROOT/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('㉛ 产物回读含静态无线 / rc.d>=14 / LED 事件断言',
   '产物缺静态无线基线' in _yb and 'rc.d 链接只有' in _yb and 'config led' in _yb)

# ── ㉜ VS010-6.18-R104 · 编译链 / 产物回读 / 默认界面 / AP 241 / DHCP 服务端 ──
_y = rd('.github/workflows/build.yml')
ck('㉜ 必然失败的 grep -qF 正则已修',
   "chkg etc/config/uhttpd \"option index_page\\s*'index.html'\"" not in _y
   and "chkg etc/config/uhttpd \"'index.html'\"" in _y)
ck('㉜ feeds 三次重试', 'feeds attempt $attempt failed' in _y and 'attempt in 1 2 3' in _y)
ck('㉜ 硬断言失败带诊断', '[diag]' in _y)
ck('㉜ zoneinfo 探测放宽到 6 层', 'maxdepth 6' in _y)
ck('㉜ feeds.conf 一致时降级/PASS 而非停编（R104-hotfix1 pinned 后口径）',
   '[config] PASS：feeds.conf.default 已由 R104-hotfix1 pinned 注入' in _y
   and '::warning::R103 上游 feeds.conf.default' not in _y)
ck('㉜ 产物回读脚本在且 src+image 双跑',
   (ROOT/'scripts/ci/verify-rootfs.py').is_file()
   and _y.count('verify-rootfs.py') >= 2)   # 本份 workflow 内 src + image 各一次
_v = (ROOT/'scripts/ci/verify-rootfs.py').read_text(encoding='utf-8')
ck('㉜ 回读清单含版本/身份/界面/无线/有线/241/LED/rc.d',
   all(k in _v for k in ("eq('etc/nwrt/patch-rev'","eq('etc/nwrt/profile'","f-ht24",
                         "config led 'nwrt_green'","FBIP=172.10.10.241","S28nwrt-ap-fallback",
                         "option proto 'dhcp'","option ignore '1'")))
_i = (ROOT/'files/www/index.html').read_text(encoding='utf-8')
ck('㉜ 界面有 profile meta 占位 + 管理地址 KPI',
   'name="nwrt-profile" content="auto"' in _i and 'id="k-ip"' in _i)
_j = (ROOT/'scripts/ci/inject-rootfs.sh').read_text(encoding='utf-8')
ck('㉜ 编译期烤死 profile meta 且有硬断言',
   'nwrt-profile' in _j and '界面 profile meta 没烤成' in _j)
_c = (ROOT/'files/www/cgi-bin/nwrt-state').read_text(encoding='utf-8')
ck('㉜ CGI 读运行态管理地址 + 来源可诊断',
   'lan_ip_src' in _c and 'LISRC=runtime' in _c and 'profile_src' in _c)
_fb = (ROOT/'files/usr/sbin/nwrt-ap-fallback').read_text(encoding='utf-8')
ck('㉜ AP 即时回落 .241 + 真实租约判定',
   'R103 开机即时回落' in _fb and 'has_real_ipv4' in _fb and 'FBIP=172.10.10.241' in _fb)
_u = (ROOT/'files/etc/uci-defaults/99-nwrt-firstboot').read_text(encoding='utf-8')
_e = (ROOT/'files/etc/init.d/nwrt-entry-guard').read_text(encoding='utf-8')
ck('㉜ DHCP 服务端首启 + 每次开机都 stop+disable',
   all(k in _u for k in ('dnsmasq','odhcpd','disable'))
   and all(k in _e for k in ('dnsmasq','odhcpd','disable')))
ck('㉜ AP 静态 network 仍是 dhcp 且无 ipaddr',
   "option proto 'dhcp'" in rd('files.ap/etc/config/network')
   and "option ipaddr '172.10.10.241'" not in rd('files.ap/etc/config/network'))
ck('㉜ WiFi 有数据就 LED 闪烁（多源聚合 + 无线 VAP 晚到自动重扫 + 默认连闪）',
   all(k in rd('files/usr/sbin/nwrt-led-traffic') for k in
       ('rescan','THROTTLE','rx_packets','tx_packets','NWRT_LED_HOLD','NWRT_LED_SCAN_EVERY'))
   and all(k in rd('files/etc/nwrt/led.conf') for k in
       ('LED_TRAFFIC_MODE=alternate','LED_TRAFFIC_HOLD=3','LED_TRAFFIC_SCAN_EVERY=5'))
   and 'NWRT_LED_SCAN_EVERY' in rd('files/etc/init.d/nwrt-led-color'))
ck('㉜ 运行态验收补 241 / DHCP 服务端 / 默认界面',
   all(k in rd('files/usr/sbin/nwrt-entry-check') for k in
       ('profile meta','dnsmasq 已 disable','AP 未写死固定 IP','S28 即时回落')))


# ── ㉚ R103 · 版本可查 / DTS 真进编译树 / 实机认色 / 产物级断言 ──
_r101 = REPO/'nwrt/files/etc/nwrt/patch-rev'
ck('㉚ patch-rev 是 VS010-6.18-R104', _r101.is_file() and
   _r101.read_text(encoding='utf-8').strip() == 'VS010-6.18-R104')
_dts = (REPO/'nwrt/board/cucc_vs010/dts/ipq5018-cucc-vs010.dts').read_text(encoding='utf-8')
ck('㉚ VS010 DTS led-running 改指绿灯', 'led-running = &led_status' in _dts)
ck('㉚ VS010 DTS 补 color / default-state',
   'LED_COLOR_ID_GREEN' in _dts and 'LED_COLOR_ID_RED' in _dts and
   'default-state = "on"' in _dts and 'default-state = "off"' in _dts)
_idts = REPO/'nwrt/scripts/ci/inject-dts.sh'
_y101 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('㉚ inject-dts.sh 已接进编译链', _idts.is_file() and 'inject-dts.sh' in _y101)
ck('㉚ 产物回读含 R103 硬断言', '产物不含 VS010-6.18-R104' in _y101)
_led = (REPO/'nwrt/files/etc/nwrt/led.conf').read_text(encoding='utf-8')
ck('㉚ 实机认色真值固化', 'LED_GREEN_PS=0,1' in _led and 'LED_AMBER_PS=1,1' in _led
   and 'LED_COLORS_VERIFIED' in _led)
_s98 = (REPO/'nwrt/files/etc/init.d/nwrt-led-color').read_text(encoding='utf-8')
ck('㉚ 收发闪红黄 netdev/守护双路径 + 不静默',
   'has_netdev' in _s98 and 'nwrt-led-traffic' in _s98 and '::warning::' in _s98)
ck('㉚ 三份 user.cfg 全 28dBm', all(
   'txpower=28' in (REPO/p).read_text(encoding='utf-8')
   for p in ('nwrt/files/etc/nwrt/user.cfg','nwrt/files.wds/etc/nwrt/user.cfg','nwrt/files.ap/etc/nwrt/user.cfg')))
ck('㉚ nwrt-entry-check 首行验 patch-rev',
   '产物含 R103 版本标记' in (REPO/'nwrt/files/usr/sbin/nwrt-entry-check').read_text(encoding='utf-8'))



# ── ㉝ R104 · 离线资产 / 上游锁 commit / pinned 强制注入 / dl 兜底 ──
_wf = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
_pin = (ROOT/'scripts/ci/inject-pinned-upstream.sh')
_stage = (ROOT/'scripts/ci/stage-vendor-dl.sh')
ck('㉝ 上游 checkout 锁到已验证 PIN（40 hex，不再跟分支 HEAD 漂移）',
   "github.event.inputs.source_ref || '1ccf836b4a649ea1170a9b492a5170d3b3cd4561'" in _wf
   and "repository: FlyFish-go/H3C-Magic-NSS" in _wf)
ck('㉝ workflow 在 Feeds / Assemble 之前调用 pinned 注入',
   _wf.find('Pinned 上游关键文件') > 0
   and _wf.find('Pinned 上游关键文件') < _wf.find('name: Feeds')
   and _wf.find('Pinned 上游关键文件') < _wf.find('name: Assemble .config'))
ck('㉝ pinned 脚本存在且覆盖 CRITICAL 七件套 + BDF 六份 + 红线复检',
   _pin.is_file() and all(k in _pin.read_text(encoding='utf-8') for k in
     ('feeds.conf.default','common.config','kmods-extra.config','h3c.config',
      'config-6.18','ipq-wifi/Makefile','image/ipq50xx.mk','nwrt/board/$dev/bdf',
      'check-upstream-fixes.py','pinned-drift.txt','critical','optional')))
ck('㉝ vendor/dl 离线框架在（stage + 一键登记 + 清单 + README）',
   _stage.is_file()
   and all(k in _stage.read_text(encoding='utf-8') for k in
     ('MANIFEST.sha256','sha256sum','*.dl','cp "$src" "$DL/$fn"','-delete'))
   and (ROOT/'scripts/ci/make-vendor-dl-manifest.sh').is_file()
   and (ROOT/'vendor/dl/MANIFEST.sha256').is_file()
   and (ROOT/'vendor/dl/README.md').is_file())
ck('㉝ feeds 离线快照兜底 + 精确诊断接入',
   'nwrt/vendor/feeds/snapshot' in _wf and '[diag] feeds.conf.default:' in _wf
   and (ROOT/'vendor/feeds/README.md').is_file()
   and (ROOT/'vendor/feeds/feeds.conf.pinned').is_file())
ck('㉝ download 四次重试 + 清 .dl 残留 + vendor 兜底 + hotfix1 真实失败诊断',
   'dl_once 4' in _wf and "-name '*.dl' -delete" in _wf
   and _wf.count('stage-vendor-dl.sh') >= 2
   and 'report-$D-$P.txt' in _wf and 'MANIFEST-draft-$D-$P.txt' in _wf
   and '[diag] MANIFEST 草稿' in _wf)
ck('㉝ 两份 workflow 仍逐字节一致',
   (REPO/'.github/workflows/build.yml').read_bytes()
   == (REPO/'nwrt/.github/workflows/build.yml').read_bytes())

# ── ㉞ R104-hotfix1 · 下载诊断做实 / 降并发 / 诊断 artifact / R103 文案清零 ──
_wf2 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
ck('㉞ download 用 V=s 全量日志 + grep 真实失败行（不再只报「下载不全」）',
   'make download V=s -j4' in _wf2
   and "grep -inE 'error|fail|404|403|hash|checksum" in _wf2
   and 'make-download-$D-$P.log' in _wf2)
ck('㉞ 降并发 -j4（避免 runner 高 nproc 触发源站连接重置）',
   'make download -j"$(nproc)"' not in _wf2 and _wf2.count('make download V=s -j4') == 1)
ck('㉞ 失败导出已下好包清单 + MANIFEST 草稿 + 上传诊断 artifact',
   'MANIFEST-draft-$D-$P.txt' in _wf2 and 'actions/upload-artifact@v7' in _wf2
   and 'name: download-diag-${{ matrix.device }}-${{ matrix.profile }}' in _wf2
   and "if: failure()" in _wf2)
ck('㉞ allow_partial_download 开关在（默认 false 严格停编）',
   "allow_partial_download:" in _wf2 and "default: 'false'" in _wf2
   and "inputs.allow_partial_download" in _wf2)
ck('㉞ R103 残留文案已清零（run #6 截图里那条 netdev warning）',
   '::warning::R103 ' not in _wf2 and '::error::R103 ' not in _wf2
   and 'R103 .config 未见' not in _wf2)
ck('㉞ board-fallback 差异不再刷 annotation，且写清后续强制覆盖',
   '::warning::[board] 上游已有' not in (ROOT/'scripts/board-fallback.sh').read_text(encoding='utf-8')
   and 'pinned / inject-dts 强制覆盖' in (ROOT/'scripts/board-fallback.sh').read_text(encoding='utf-8'))
ck('㉞ vendor 补包失败不抢在诊断生成前挂 step（有容错分支）',
   'vendor 补包自检未过（坏包？）' in _wf2 and '缺 stage-vendor-dl.sh' in _wf2)
ck('㉞ 两份 workflow 仍逐字节一致（hotfix1）',
   (REPO/'.github/workflows/build.yml').read_bytes()
   == (REPO/'nwrt/.github/workflows/build.yml').read_bytes())

# ── ㉟ hotfix2 · 编译成功后的免责声明（5 处落地，全部只在成功路径）──
_wf3 = (REPO/'.github/workflows/build.yml').read_text(encoding='utf-8')
_dc = (ROOT/'docs/免责声明与使用说明.txt')
_dcf = (ROOT/'files/etc/nwrt/DISCLAIMER.txt')
_gen = (ROOT/'scripts/make-download-page.py').read_text(encoding='utf-8')
ck('㉟ 声明唯一真值文件在，逐字含用户要求的四句',
   _dc.is_file() and _dcf.is_file()
   and '本文件都来源于网络，编译固件为了自用和娱乐，没有用于商业行为，没有侵权的意思表示。' in _dc.read_text(encoding='utf-8')
   and _dc.read_bytes() == _dcf.read_bytes())
ck('㉟ 声明登记 files.manifest + verify-rootfs src/image 双回读',
   'etc/nwrt/DISCLAIMER.txt' in rd('files.manifest')
   and "f('etc/nwrt/DISCLAIMER.txt'" in (ROOT/'scripts/ci/verify-rootfs.py').read_text(encoding='utf-8')
   and "t('etc/nwrt/DISCLAIMER.txt', '没有用于商业行为')" in (ROOT/'scripts/ci/verify-rootfs.py').read_text(encoding='utf-8'))
ck('㉟ 生成器产出独立 免责声明.txt + HTML ⑤ 区块 + Release 正文 + Step Summary',
   all(k in _gen for k in ("(rel / '免责声明.txt').write_text", '<h2>⑤ 免责声明</h2>',
                           '### 📄 免责声明（编译成功后随本次固件发布）',
                           '### 📄 免责声明（编译成功后）', 'DISCLAIMER_FALLBACK = ')))
ck('㉟ workflow 传 --disclaimer 且成功路径写 Run 摘要（失败 run 不假声明）',
   '--disclaimer "$GITHUB_WORKSPACE/nwrt/docs/免责声明与使用说明.txt"' in _wf3
   and 'name: 编译成功声明（写入本次 Run 摘要）' in _wf3
   and 'if: success()' in _wf3
   and 'cat release/免责声明.txt' in _wf3
   and "needs.build.result == 'success'" in _wf3)
ck('㉟ Release files 含 *.txt（声明自动随固件一起发）', 'release/*.txt' in _wf3)
ck('㉟ 两份 workflow 仍逐字节一致（hotfix2）',
   (REPO/'.github/workflows/build.yml').read_bytes()
   == (ROOT/'.github/workflows/build.yml').read_bytes())
# ── ㊱ R104-hotfix5 · 默认 admin 密码提示链（日志 / banner / 日志汇总 / 两个界面）──
_5m = rd('files.manifest')
_5p = ROOT/'files/usr/sbin/nwrt-passwd-notice'
ck('㊱ 默认密码提示链齐（日志 / banner / CGI / 主界面 / LuCI / nwrt-logs）',
   'usr/sbin/nwrt-passwd-notice' in _5m and _5p.is_file()
   and all(k in _5p.read_text(encoding='utf-8') for k in
           ('DEFHASH=', '--check', 'WARN 当前仍是出厂默认密码', '/etc/nwrt/passwd-notice'))
   and 'nwrt-passwd-notice' in rd('files/etc/init.d/nwrt-passwd')
   and '请立即修改' in rd('files/etc/banner')
   and 'passwd_default' in rd('files/www/cgi-bin/nwrt-state')
   and 'passwd-warn' in rd('files/www/index.html')
   and 'nwrt-passwd-notice' in rd('files/usr/lib/lua/luci/view/admin_nwrt/overview.htm')
   and 'nwrt-passwd-notice' in rd('files/usr/sbin/nwrt-logs')
   and "t('etc/init.d/nwrt-passwd', 'nwrt-passwd-notice'" in
       (ROOT/'scripts/ci/verify-rootfs.py').read_text(encoding='utf-8'))
if F:
    print('[ci-gate] ❌ %d 项未过：%s'%(len(F),', '.join(F[:6]))); sys.exit(1)
print('[ci-gate] ✅ %d/%d PASS（%.1fs）— 可安全 push + Run workflow'%(TOT[0]-len(F),TOT[0],time.time()-t0))
PY
