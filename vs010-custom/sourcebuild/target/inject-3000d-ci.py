#!/usr/bin/env python3
"""r29.65n：把 fork 仓库里的 define Device/cmcc_mr3000d-ci 注入 kkstone 5.4 树。

来源：vs010-custom/reference/upstream/flyfish-h3c-nss-6.18/ipq50xx.mk:139-153
      define Device/cmcc_mr3000d-ci / DEVICE_MODEL := MR3000D-CI
      DEVICE_PACKAGES := ... ipq-wifi-cmcc_mr3000d-ci
同 inject-vs010.py 范式：只改主树 target/ 与 package/，不碰 feeds/。
幂等：每步先查存在性；找不到锚点直接报错（不等 1 小时编译才炸）。
"""
import pathlib,sys,shutil
W=pathlib.Path(sys.argv[1]); root=pathlib.Path('.')

def put(dst,src):
    p=root/dst; p.parent.mkdir(parents=True,exist_ok=True)
    p.write_bytes((W/src).read_bytes()); print('  [3000d] 落位',dst)

# 1. DTS（复用 VS010 5.4 板级，改 model / compatible；内存档由 .config 驱动）
put('target/linux/ipq50xx/dts/ipq5000-mr3000d-ci.dts','target/ipq50xx/ipq5000-mr3000d-ci.dts')

# 2. image/Makefile：Device/cmcc_mr3000d-ci
im=root/'target/linux/ipq50xx/image/Makefile'; s=im.read_text()
if 'Device/cmcc_mr3000d-ci' not in s:
    inc=(W/'target/ipq50xx/device-3000d-ci.inc').read_text()
    anchor='$(eval $(call BuildImage))'
    assert anchor in s,'image/Makefile 缺 BuildImage 锚点'
    im.write_text(s.replace(anchor,inc+'\n'+anchor,1))
print('  [3000d] Device ->',im)

# 3. board.d/02_network：cmcc,mr3000d-ci
b=root/'target/linux/ipq50xx/base-files/etc/board.d/02_network'; s=b.read_text()
if 'cmcc,mr3000d-ci)' not in s:
    inc=(W/'target/ipq50xx/board-3000d-ci.inc').read_text()
    anchor='\tcmcc,rax3000q)'
    assert anchor in s,'02_network 缺 cmcc,rax3000q 锚点'
    b.write_text(s.replace(anchor,inc+anchor,1))
print('  [3000d] board.d ->',b)

# 4. 两个 BDF：与 3000Q 逐字节一致（硬件一致，fork 6.18 的 ART 偏移也一致）
fw=root/'package/firmware/ipq-wifi'
for ext in ['ipq5018','qcn6122']:
    src=fw/('board-cmcc_rax3000q.'+ext)
    assert src.is_file(),'上游 3000Q BDF 缺失: '+str(src)
    dst=fw/('board-cmcc_mr3000d-ci.'+ext)
    if not dst.is_file() or dst.read_bytes()!=src.read_bytes():
        shutil.copyfile(src,dst)
    print('  [3000d] BDF',dst.name,'=',src.stat().st_size,'B')

# 5. ipq-wifi Makefile 注册新包
mk=fw/'Makefile'; s=mk.read_text()
if 'cmcc_mr3000d-ci' not in s:
    assert '\tcmcc_rax3000q \\\n' in s,'ALLWIFIBOARDS 缺锚点'
    s=s.replace('\tcmcc_rax3000q \\\n','\tcmcc_rax3000q \\\n\tcmcc_mr3000d-ci \\\n',1)
    gen='$(eval $(call generate-ipq-wifi-package,cmcc_rax3000q,CMCC RAX3000Q))'
    assert gen in s,'generate 列表缺锚点'
    s=s.replace(gen,gen+'\n$(eval $(call generate-ipq-wifi-package,cmcc_mr3000d-ci,CMCC MR3000D-CI))',1)
    mk.write_text(s)
print('  [3000d] ipq-wifi/Makefile 注册 cmcc_mr3000d-ci')

# 6. 硬断言
assert 'Device/cmcc_mr3000d-ci' in im.read_text()
assert 'cmcc,mr3000d-ci)' in b.read_text()
assert 'cmcc_mr3000d-ci' in mk.read_text()
dts=(root/'target/linux/ipq50xx/dts/ipq5000-mr3000d-ci.dts').read_text()
assert 'model = "CMCC MR3000D-CI"' in dts and 'compatible = "cmcc,mr3000d-ci"' in dts
for ext in ['ipq5018','qcn6122']:
    assert (fw/('board-cmcc_mr3000d-ci.'+ext)).read_bytes()==(fw/('board-cmcc_rax3000q.'+ext)).read_bytes()
print('  [3000d] ✅ DTS / Device / board.d / 2 BDF / 包注册 全部落位（5.4 原生档）')
