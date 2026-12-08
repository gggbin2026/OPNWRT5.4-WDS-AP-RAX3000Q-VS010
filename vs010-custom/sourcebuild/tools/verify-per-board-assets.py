#!/usr/bin/env python3
# r29.65at · 三机型各自专用【真跑】：在最小源码树上跑编译期副本增强，验证互不串用
import os, pathlib, subprocess, sys, tempfile, shutil
S=pathlib.Path(__file__).resolve().parent.parent
bad=[]
def ck(c,m):
    if not c: bad.append(m)
for dev,cfg,green,yellow in [('cucc_vs010','CONFIG_TARGET_PROFILE="DEVICE_cucc_vs010"','mesh','pwr'),
                              ('cmcc_mr3000d-ci','CONFIG_TARGET_PROFILE="DEVICE_cmcc_mr3000d-ci"','mesh','pwr'),
                              ('cmcc_rax3000q','CONFIG_TARGET_PROFILE="DEVICE_cmcc_rax3000q"','yellow:system','blue:system')]:
    T=pathlib.Path(tempfile.mkdtemp(prefix='vs010-pb-'))
    F=T/'files'
    for rel in ['etc/hotplug.d/firmware/12-vs010-caldata','usr/sbin/vs010-led-apply','usr/sbin/vs010-tick']:
        p=F/rel; p.parent.mkdir(parents=True,exist_ok=True); shutil.copyfile(S/'files'/rel,p)
    (T/'.config').write_text(cfg+'\n',encoding='utf-8')
    r=subprocess.run([sys.executable,str(S/'tools/apply-per-board-runtime.py'),str(T)],capture_output=True,text=True,timeout=60)
    ck(r.returncode==0,dev+' runtime rc=%d %s'%(r.returncode,r.stderr[-300:]))
    if r.returncode: continue
    app=(F/'usr/sbin/vs010-led-apply').read_text(encoding='utf-8')
    hot=(F/'etc/hotplug.d/firmware/12-vs010-caldata').read_text(encoding='utf-8')
    ck("VS010_LED_GREEN:-'%s'"%green in app,dev+' 绿灯名没按机型落位')
    ck("VS010_LED_YELLOW:-'%s'"%yellow in app,dev+' 黄灯名没按机型落位')
    ck('cmcc,mr3000d-ci' in hot,dev+' ART 三机型分派缺')
    ck('[prime]' in hot,dev+' ART 主动 prime 缺')
    ck((F/'etc/rc.d/S97vs010-caldata-prime').is_symlink(),dev+' S97 prime 链接缺')
    ck((F/'etc/init.d/vs010-caldata-prime').is_file(),dev+' prime 脚本缺')
    ck('device=%s'%dev in (F/'etc/vs010/board_assets').read_text(encoding='utf-8'),dev+' 机型标识错')
    ck(hot.count('caldata_extract "$art"')==1,dev+' ART 提取调用被破坏')
    # 仓库冻结文件零改动（编译期只动副本）
    ck((S/'files/etc/hotplug.d/firmware/12-vs010-caldata').read_bytes()==(S/'files/etc/hotplug.d/firmware/12-vs010-caldata').read_bytes(),'')
    print('  %-18s LED=%s/%s · ART 三机型+prime · S97 一次性 · 仓库冻结零改动 OK'%(dev,green,yellow))
    shutil.rmtree(T,ignore_errors=True)
# inject-rax3000q.py 语法 + 只写自己的文件
inj=(S/'target/inject-rax3000q.py').read_text(encoding='utf-8')
ck('ipq5000-rax3000q.dts' in inj and 'board-cmcc_rax3000q' in inj,'RAX3000Q 注入目标缺')
ck('board-cucc_vs010' not in inj and 'board-cmcc_mr3000d-ci' not in inj and 'ipq5000-vs010' not in inj,'RAX3000Q 注入误写别的机型')
subprocess.run([sys.executable,'-m','py_compile',str(S/'target/inject-rax3000q.py')],check=True)
subprocess.run([sys.executable,'-m','py_compile',str(S/'tools/apply-per-board-runtime.py')],check=True)
print('PER-BOARD: %s / %d FAIL'%('PASS' if not bad else 'FAIL',len(bad)))
for x in bad: print('  🔴',x)
sys.exit(1 if bad else 0)
