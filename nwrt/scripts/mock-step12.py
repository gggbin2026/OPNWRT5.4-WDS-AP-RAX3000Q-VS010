#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R72 · #12「无线驱动产物体检」逐行 mock 实跑（纯标准库）

从 build.yml 抽出 #12 的 run 正文，替换 GitHub 表达式，构造
openwrt/files/（按 files.manifest 注入 + 模拟 #9 的 profile/shadow/用途覆盖）
与最小 .config，然后 bash -e -o pipefail 真跑：
  修复前 → `P: unbound variable` RC=1（复现 #22）
  修复后 → `[wifi] PASS` RC=0
退出 0 = 修复后版本 PASS；1 = 没过 / 复现不出。
"""
import pathlib,re,subprocess,tempfile,shutil,os,sys
ROOT=pathlib.Path(__file__).resolve().parent.parent
Y=ROOT/'.github/workflows/build.yml'
s=Y.read_text(encoding='utf-8')
i=s.find('无线驱动产物体检'); j=s.find('\n      - name:',i+50)
assert i>0,'找不到 #12'
blk=s[i:j]; run=re.search(r'^\s*run:\s*\|\s*$',blk,re.M)
assert run
code='\n'.join((l[10:] if l.startswith('          ') else l) for l in blk[run.end():].splitlines())
def make(dev,prof):
    return code.replace('${{ matrix.device }}',dev).replace('${{ matrix.profile }}',prof)
def harness(src,dev,prof,expect):
    T=pathlib.Path(tempfile.mkdtemp(prefix='r72step12'))
    ow=T/'openwrt'; ow.mkdir(); INJ=ow/'files'
    mf=[l.strip() for l in (ROOT/'files.manifest').read_text().splitlines()
        if l.strip() and not l.startswith('#')]
    for rel in mf:
        q=ROOT/'files'/rel
        if q.is_file():
            d=INJ/rel; d.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(q,d)
    (INJ/'etc/nwrt').mkdir(parents=True,exist_ok=True)
    (INJ/'etc/nwrt/profile').write_text(prof+'\n')
    (INJ/'etc/shadow').write_text(
        "root:$1$nwrt2026$yJQ9zGnXogHBr0F0UY/db.:0:0:99999:7:::\ndaemon:*:0:0:99999:7:::\n")
    q=ROOT/('files.'+prof)/'usr/lib/lua/luci/view/admin_nwrt/setup.htm'
    d=INJ/'usr/lib/lua/luci/view/admin_nwrt/setup.htm'
    d.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(q,d)
    BD='cucc_vs010' if dev=='vs010' else 'cmcc_rax3000q'
    (ow/'.config').write_text('\n'.join([
        'CONFIG_PACKAGE_nss-tools-dwmac=y','CONFIG_PACKAGE_luci-compat=y',
        'CONFIG_PACKAGE_kmod-leds-gpio=y','CONFIG_PACKAGE_ttyd=y',
        'CONFIG_PACKAGE_luci-theme-bootstrap=y',
        f'CONFIG_TARGET_DEVICE_PACKAGES_qualcommax_ipq50xx_DEVICE_{BD}='
        '"kmod-ath11k-ahb ath11k-firmware-ipq5018-qcn6122 ipq-wifi-%s"'%BD])+'\n')
    summ=T/'summary.md'; summ.write_text('')
    env=dict(os.environ); env['GITHUB_STEP_SUMMARY']=str(summ)
    (T/'run.sh').write_text(src)
    r=subprocess.run(['bash','--noprofile','--norc','-e','-o','pipefail',str(T/'run.sh')],
                     cwd=str(T),env=env,capture_output=True,text=True,timeout=90)
    shutil.rmtree(T)
    return r
# ① 修复后（当前仓库）4 个矩阵组合都要过
for dev in ['vs010','rax3000q']:
    for prof in ['wds','ap']:
        r=harness(make(dev,prof),dev,prof,0)
        if r.returncode!=0 or '[wifi] PASS' not in r.stdout:
            print(f'  FAIL {dev}/{prof}: RC={r.returncode} {r.stderr[-200:]}')
            sys.exit(1)
print('  mock #12：vs010/wds, vs010/ap, rax3000q/wds, rax3000q/ap 全部 RC=0 → [wifi] PASS')
# ② 反例：把 P 定义删掉，必须复现 unbound（证明这个检查真能防 #22）
broken=make('vs010','wds').replace(
    "P='wds'   # 🔴 R72：下面 case \"$P\" 要用；R67~R71 漏定义，set -u 直接终止整个 step\n",'')
r=harness(broken,'vs010','wds',1)
if 'unbound variable' not in r.stderr:
    print('  FAIL 反例没复现 unbound:',r.stderr[-200:]); sys.exit(1)
print('  mock 反例：删掉 P 定义 → P: unbound variable（与 #22 完全同源）')
print('[mock-step12] PASS')
sys.exit(0)
