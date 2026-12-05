#!/usr/bin/env python3
# VS010-5.4 r29.65u · 三机型板级资产「一键刷新 / 离线校验」
# 🔴 文件已经备份在仓库里，平时【不用跑、不用下载】。
#    只有想跟进上游新版本时才跑 --refresh；--check 完全离线、不联网。
# 🔴 本脚本只写 vs010-custom/reference/boards/ 下的只读备份，
#    绝不改 .config / DTS / BDF 编译链 / files.manifest / workflow。
import argparse,hashlib,json,pathlib,sys,urllib.request,time,concurrent.futures
D=pathlib.Path(__file__).resolve().parent
GH='https://raw.githubusercontent.com'
REFS={
 'openwrt':'60c7bca644dd0c7b74f3667f628f5598ee99c617',
 'fqca'   :'4b7ccdeadfc0eb65c5459234a6d17432052f47f2',
 'magic'  :'1ccf836b4a649ea1170a9b492a5170d3b3cd4561',
 'r1'     :'ec46e0e179bc1f8577c77cf311365f46aabe810f',
}
# (包内路径, 源, 上游路径, 最小字节)
ITEMS=[
 ('mr3000d-ci/official-6.x/ipq5018-mr3000d-ci.dts','openwrt','target/linux/qualcommax/dts/ipq5018-mr3000d-ci.dts',1000),
 ('mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.ipq5018','fqca','board-cmcc_mr3000d-ci.ipq5018',131188),
 ('mr3000d-ci/official-6.x/board-cmcc_mr3000d-ci.qcn6122','fqca','board-cmcc_mr3000d-ci.qcn6122',131188),
 ('rax3000q/5.4-line/ipq5000-rax3000q.dts','r1','target/linux/ipq50xx/dts/ipq5000-rax3000q.dts',10000),
 ('rax3000q/5.4-line/image-Makefile','r1','target/linux/ipq50xx/image/Makefile',1000),
 ('rax3000q/official-6.x/ipq5018-rax3000q.openwrt.dts','openwrt','target/linux/qualcommax/dts/ipq5018-rax3000q.dts',1000),
 ('rax3000q/official-6.x/ipq5018-rax3000q.magic-nss.dts','magic','target/linux/qualcommax/dts/ipq5018-rax3000q.dts',1000),
 ('rax3000q/official-6.x/board-cmcc_rax3000q.ipq5018','magic','package/firmware/ipq-wifi/files/board-cmcc_rax3000q.ipq5018',1000),
 ('rax3000q/official-6.x/board-cmcc_rax3000q.qcn6122','magic','package/firmware/ipq-wifi/files/board-cmcc_rax3000q.qcn6122',1000),
 ('vs010/official-6.x/ipq5018-cucc-vs010.dts','magic','target/linux/qualcommax/dts/ipq5018-cucc-vs010.dts',1000),
 ('vs010/official-6.x/board-cucc_vs010.ipq5018','magic','package/firmware/ipq-wifi/files/board-cucc_vs010.ipq5018',1000),
 ('vs010/official-6.x/board-cucc_vs010.qcn6122','magic','package/firmware/ipq-wifi/files/board-cucc_vs010.qcn6122',1000),
 ('common/ipq-wifi.Makefile.openwrt','openwrt','package/firmware/ipq-wifi/Makefile',1000),
 ('common/ipq50xx.mk.magic-nss','magic','target/linux/qualcommax/image/ipq50xx.mk',1000),
]

def check():
    mf=(D/'MANIFEST.sha256').read_text(encoding='utf-8').splitlines()
    rows=[l for l in mf if l and not l.startswith('#') and '  ' in l]
    bad=[]; n=0
    for l in rows:
        parts=l.split(None,3)
        if len(parts)<3: continue
        sha,sz,rel=parts[0],parts[1],parts[2]
        p=D/rel; n+=1
        if not p.is_file(): bad.append((rel,'缺失')); continue
        b=p.read_bytes()
        if len(b)!=int(sz): bad.append((rel,'大小 %d≠%s'%(len(b),sz))); continue
        if hashlib.sha256(b).hexdigest()!=sha: bad.append((rel,'sha256 不符'))
    print('[boards] --check：%d 项资产，%d 项异常'%(n,len(bad)))
    for r,e in bad: print('  ✗',r,e)
    if bad: return 1
    print('[boards] ✅ 全部一致（离线，无需联网下载）')
    return 0

def fetch_one(it):
    dst,src,path,minsz=it
    repo={'openwrt':'openwrt/openwrt','fqca':'openwrt/firmware_qca-wireless',
          'magic':'FlyFish-go/H3C-Magic-NSS','r1':'FlyFish-go/H3C-RT3000-Product-R1'}[src]
    url='%s/%s/%s/%s'%(GH,repo,REFS[src],path)
    last=''
    for i in range(5):
        try:
            req=urllib.request.Request(url,headers={'User-Agent':'vs010-board-backup/1.0'})
            with urllib.request.urlopen(req,timeout=35) as r: data=r.read()
            if len(data)>=minsz: return (dst,data,None)
            last='size %d<%d'%(len(data),minsz)
        except Exception as e: last=type(e).__name__+':'+str(e)[:60]
        time.sleep(1.2+i*0.8)
    return (dst,b'',last)

def refresh():
    print('[boards] --refresh：%d 项，commit 锁定（见 REFS）'%len(ITEMS))
    with concurrent.futures.ThreadPoolExecutor(max_workers=5) as ex:
        res=list(ex.map(fetch_one,ITEMS))
    changed=[]; fail=[]
    for dst,data,err in res:
        if err: fail.append((dst,err)); continue
        sha=hashlib.sha256(data).hexdigest()
        p=D/dst; old=hashlib.sha256(p.read_bytes()).hexdigest() if p.is_file() else ''
        if sha!=old:
            p.parent.mkdir(parents=True,exist_ok=True); p.write_bytes(data)
            changed.append((dst,len(data),sha))
        print('  %-4s %8d %s %s'%('CHG' if sha!=old else 'SAME',len(data),sha[:16],dst))
    for d,e in fail: print('  FAIL',d,e)
    print('[boards] 变更 %d / 失败 %d；🔴 若上游有新版本，请人工核对后再改 MANIFEST 与 README'%(len(changed),len(fail)))
    print('[boards] 🔴 本脚本绝不改编译链；升级板级文件须单独一轮走 FROZEN54 核验')
    return 0

def main():
    ap=argparse.ArgumentParser()
    ap.add_argument('--check',action='store_true',help='离线校验现有备份（默认）')
    ap.add_argument('--refresh',action='store_true',help='按锁定 commit 重新拉取上游（将来跟进新版才用）')
    a=ap.parse_args()
    if a.refresh: return refresh()
    return check()

if __name__=='__main__': sys.exit(main())
