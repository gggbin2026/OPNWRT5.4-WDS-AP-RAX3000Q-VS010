#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R78.8 · #29 回归：抽 workflow 的「固件内容回读」run 块真跑（6 场景）。
沙盒有 mksquashfs / unsquashfs，场景 B 是真造真解 squashfs。"""
import pathlib, yaml, re, subprocess, tempfile, shutil, os, sys

ROOT = pathlib.Path(__file__).resolve().parents[1]
WF = yaml.safe_load((ROOT/'.github/workflows/build.yml').read_text())
def run_of(d):
    return [x for x in d['jobs']['build']['steps'] if '固件内容回读' in str(x.get('name',''))][0]['run']
NEW = run_of(WF)

# 39 项清单：从 workflow 现抓（与 ci-gate ⑦ 同源）
chk = re.findall(r'^\s*chk\s+(\S+)\s*$', NEW, re.M)
chkg = [(m.group(1),m.group(3)) for m in re.finditer(r"chkg\s+(\S+)\s+(['\"])(.*?)\2", NEW)]
print('chk %d 项 / chkg %d 项' % (len(chk), len(chkg)))

P=[];F=[]
def ok(n,c,d=''):
    if c: P.append(n); print('  PASS ',n)
    else: F.append(n); print('  FAIL ',n,'|',str(d)[:220].replace('\n',' '))

def make_rootfs(base, prof):
    """按 chk/chkg 清单造完整 rootfs（needle 全部写进对应文件）"""
    need = {}
    for k in chk: need.setdefault(k, [])
    for k,v in chkg: need.setdefault(k, []).append(v)
    for rel, needles in need.items():
        p = base/rel; p.parent.mkdir(parents=True, exist_ok=True)
        if rel == 'etc/nwrt/profile':
            p.write_text(prof)
        elif rel == 'etc/nwrt/cfg-rev':
            p.write_text('4\n')
        elif rel == 'etc/nwrt/user.cfg':
            # wds 与 ap 的出厂 SSID 都要在（两分支都会抓到）
            p.write_text('\n'.join(['ch5g=auto','htmode=HE160','txpower=20',
                                    'ssid5=WDS-Z','ssid2=AP-WIFI']))
        else:
            p.write_text('\n'.join(needles) if needles else 'ok')
    # chk 里可能有被 chkg 覆盖的同名，确保存在
    for k in chk:
        p = base/k
        if not p.exists(): p.parent.mkdir(parents=True,exist_ok=True); p.write_text('ok')

def make_ubi(path, with_hsqs=True):
    """模拟上游 sysupgrade-tar + append-ubi 容器：hsqs 后面掺 UBI EC/VID 头 + metadata 尾"""
    data = bytearray()
    data += b'\0'*512                       # tar header
    data += b'CONTROL\x00'*8
    if with_hsqs:
        data += b'hsqs' + b'\x00'*92        # squashfs superblock 开头
        data += b'\x00'*4096
        for _ in range(3):                 # 后续 LEB 掺 UBI 头 → 不连续
            data += b'UBI#' + b'\x00'*60 + b'UBI!' + b'\x00'*60 + b'\x00'*2000
    data += b'\0'*1024                     # tar end
    data += b'{"metadata_version":"1.1"}'  # append-metadata
    path.parent.mkdir(parents=True,exist_ok=True); path.write_bytes(bytes(data))

def run_case(name, script, ws, prof, extra_env=None, expect_rc=0, expect_out=None):
    env = os.environ.copy()
    env.update(GITHUB_WORKSPACE=str(ws), GITHUB_STEP_SUMMARY=str(ws/'summary.md'),
               NWRT_DEVICE='vs010', NWRT_PROFILE=prof)
    if extra_env: env.update(extra_env)
    s = script.replace('${{ matrix.profile }}', prof)
    r = subprocess.run(['bash','-c',s], cwd=ws/'openwrt', env=env,
                       capture_output=True, text=True, timeout=120)
    out = r.stdout + r.stderr
    good = (r.returncode == expect_rc) and (not expect_out or expect_out in out)
    ok(name, good, 'rc=%d expect=%d | %s' % (r.returncode, expect_rc, out[-220:]))
    return out

print('\n=== R78.8 #29 回归（抽 workflow 真 run 块）===')
for prof in ['wds','ap']:
    M = pathlib.Path(tempfile.mkdtemp(prefix='nwrt-r788-'))
    try:
        ws = M; ow = M/'openwrt'; ow.mkdir()
        binp = ow/'bin/targets/qualcommax/ipq50xx/openwrt-qualcommax-ipq50xx-cucc_vs010-squashfs-sysupgrade.bin'
        make_ubi(binp)
        rootdir = ow/'build_dir/target-aarch64_cortex-a53_musl/root-qualcommax'
        make_rootfs(rootdir, prof)

        # ① 新逻辑：无纯 squashfs → 回退 rootfs 源目录，39 项全在 → PASS 1 行
        o = run_case(f'[{prof}] ① 新逻辑回退 rootfs 源目录（应 PASS）', NEW, ws, prof,
                     expect_rc=0, expect_out='[squash] PASS：39 项配置全在')
        ok(f'[{prof}] ② 输出精简（≤6 行，无 34 行 ✅）',
           len([x for x in o.splitlines() if x.strip()])<=6 and '✅' not in o, o[:200])

        # ③ 有纯 root.squashfs → 真 mksquashfs + 真 unsquashfs 解包
        sqdir = M/'sqsrc'; make_rootfs(sqdir, prof)
        sq = ow/'build_dir/linux-qualcommax_ipq50xx/root.squashfs'
        sq.parent.mkdir(parents=True,exist_ok=True)
        mk = subprocess.run(['mksquashfs',str(sqdir),str(sq),'-noappend','-comp','gzip',
                             '-no-progress','-quiet'],capture_output=True,text=True)
        if mk.returncode == 0:
            o = run_case(f'[{prof}] ③ 真 root.squashfs 解包（应 PASS）', NEW, ws, prof,
                         expect_rc=0, expect_out='纯 root.squashfs 解包')
        else:
            ok(f'[{prof}] ③ 真 root.squashfs 解包', False, mk.stderr[:150])

        # ④ 删一项配置 → 必须停编
        (rootdir/'etc/nwrt/cfg-rev').write_text('9\n')
        sq.unlink(missing_ok=True)
        o = run_case(f'[{prof}] ④ 缺配置必须停编（应 exit 1）', NEW, ws, prof,
                     expect_rc=1, expect_out='固件内容回读未通过')
        (rootdir/'etc/nwrt/cfg-rev').write_text('4\n')

        # ⑤ 镜像无 hsqs → 必须停编
        make_ubi(binp, with_hsqs=False)
        run_case(f'[{prof}] ⑤ 镜像无 hsqs 必须停编（应 exit 1）', NEW, ws, prof,
                 expect_rc=1, expect_out='未检出 squashfs 魔数')
        make_ubi(binp)

        # ⑥ 连 rootfs 目录都没 → 明确报错，不静默放过
        shutil.rmtree(ow/'build_dir')
        (ow/'build_dir').mkdir()
        run_case(f'[{prof}] ⑥ 无回读源必须停编（应 exit 1）', NEW, ws, prof,
                 expect_rc=1, expect_out='找不到 rootfs 源目录')
    finally:
        shutil.rmtree(M, ignore_errors=True)

print('\n=== 汇总 ===')
print('  '+('✅ ALL PASS (%d 条)'%len(P) if not F else '❌ FAIL: '+', '.join(F)))
sys.exit(0 if not F else 1)
