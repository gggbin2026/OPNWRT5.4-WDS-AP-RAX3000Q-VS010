#!/usr/bin/env python3
# VS010-5.4 r29.65z · 根目录 ATR文件/ 散件归位（dry-run 默认；--apply 才真删）
# 🔴 逐份核对归档副本 sha 全部一致才允许删；绝不碰编译链、绝不碰 ART 归档库本身。
import argparse,pathlib,sys,hashlib
MAP={
 'ATR文件/3000D-CI(IPQ5000)_ART.bin':'vs010-custom/reference/art-backups/3000D-CI_ART.bin',
 'ATR文件/d83dcc685b5a-VS010-smem_0-ART.bin':'vs010-custom/reference/art-backups/VS010-smem_0-ART-d83dcc685b5a.bin',
 'ATR文件/VS010文件.txt':'vs010-custom/reference/art-backups/notes/VS010文件.txt',
 'ATR文件/cmcc,rax3000qy刷机教程.txt':'vs010-custom/reference/art-backups/notes/cmcc,rax3000qy刷机教程.txt',
 'ATR文件/RAX3000Q-mtd13-0ART':'vs010-custom/reference/rax3000q-6.4-baseline/art/RAX3000Q-mtd13-0ART.bin',
 'ATR文件/VS010-smem_0-ART.bin':'vs010-custom/reference/vs010-6.4-baseline/art/VS010-smem_0-ART.bin',
}
def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()
def main():
    a=argparse.ArgumentParser(); a.add_argument('--root',default='.'); a.add_argument('--apply',action='store_true')
    x=a.parse_args(); R=pathlib.Path(x.root)
    todo=[]
    for rel,canon in MAP.items():
        p,c=R/rel,R/canon
        if not p.is_file(): continue
        if not c.is_file(): print('[clean] 拒绝：缺归档副本 '+canon); return 2
        if sha(p)!=sha(c): print('[clean] 拒绝：sha 不一致 '+rel); return 2
        todo.append(p)
    if not x.apply:
        print('[clean] dry-run：可归位 %d 文件 / %.2f MiB（sha 已逐份核对）'%(
              len(todo),sum(p.stat().st_size for p in todo)/1048576))
        for p in todo: print('  -',p.relative_to(R))
        return 0
    for p in todo: p.unlink()
    d=R/'ATR文件'
    if d.is_dir() and not any(d.iterdir()): d.rmdir()
    print('[clean] --apply：已归位 %d 文件；二次运行应报 0 项（幂等）'%len(todo)); return 0
if __name__=='__main__': sys.exit(main())
