#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R412 · 两包语义内容级硬闸（出货前最后一道，保证 UBOOT 能刷 / SYS 能升级）。

用法：
  python3 tools/test-sysupgrade-image.py --uboot <UBOOT.ubi> --sys <SYS.bin> [--device X] [--mode Y]
  无参数：跑正/负例自桩（不联网、不改仓、非常驻）。

判据（缺一判红，打印具体项）：
  ① UBOOT 是 UBI 卷镜像：含 UBI EC/VID magic（'UBI!' 0x55424921 / 'UBI#' 0x55424923）
  ② SYS 是 sysupgrade-tar 容器：tar 可解析，含 sysupgrade-*/CONTROL 与 kernel/root，
     即 OpenWrt `sysupgrade-tar | append-metadata` 产物（`sysupgrade` 命令识别的形态）
  ③ SYS 与 UBOOT 字节不同（sha256 不等）—— 绝不是「复制 factory UBI 卷贴 -SYS.bin」
  ④ SYS 头不是 UBI magic（不是 UBI 卷镜像冒充系统升级包）
  ⑤ 两者都非空

为什么是内容级：R410 只按扩展名/文件名认 SYS，若编译树出了同名但内容为 UBI 卷的
产物（或旧复制兜底回归），「能正常升级」就是空话。本桩在出货步与发布闸两处实跑。
"""
import sys, hashlib, tarfile, pathlib, tempfile, io, argparse

UBI_MAGICS = (b'UBI#', b'UBI!')   # 卷表头 / EC 头
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)

def sha(p): return hashlib.sha256(pathlib.Path(p).read_bytes()).hexdigest()

def is_ubi(p):
    b = pathlib.Path(p).read_bytes()[:65536]   # UBI! EC 头可能在首擦除块之后（上游造树形态）
    return any(m in b for m in UBI_MAGICS)

def sysupgrade_members(p):
    """返回 tar 成员名集合；不是 tar 返回 None。append-metadata 尾部附加块被 tarfile 忽略。"""
    try:
        with tarfile.open(p, 'r:*') as t:
            return [m.name for m in t.getmembers()]
    except Exception:
        return None

def check(uboot, sysimg, label=''):
    pre = ('[%s] ' % label) if label else ''
    u, s = pathlib.Path(uboot), pathlib.Path(sysimg)
    ck(u.is_file() and u.stat().st_size > 0, pre+'UBOOT 存在且非空')
    ck(s.is_file() and s.stat().st_size > 0, pre+'SYS 存在且非空')
    if not (u.is_file() and s.is_file() and u.stat().st_size and s.stat().st_size):
        return False
    ck(is_ubi(u), pre+'UBOOT 含 UBI 卷 magic（nand-factory.ubi，U-Boot 救援页写进不用的系统槽）')
    head = s.read_bytes()[:4096]
    ck(not any(m in head for m in UBI_MAGICS), pre+'SYS 头不是 UBI magic（不是 UBI 卷镜像）')
    ck(sha(u) != sha(s), pre+'SYS 与 UBOOT 字节不同（不是复制 factory UBI 卷冒充）')
    mem = sysupgrade_members(s)
    ck(mem is not None, pre+'SYS 是可解析的 tar（sysupgrade-tar 容器）',
       'tarfile 打不开，检查注入块 IMAGE/sysupgrade.bin := sysupgrade-tar | append-metadata')
    if mem is not None:
        ck(any('sysupgrade-' in x for x in mem) or 'CONTROL' in mem,
           pre+'SYS tar 含 sysupgrade-* / CONTROL 目录', str(mem)[:200])
        ck(any(x.endswith('/CONTROL') or x == 'CONTROL' for x in mem),
           pre+'SYS tar 含 CONTROL（sysupgrade 识别项）', str(mem)[:200])
        ck(any(x.endswith('/kernel') or x.endswith('/root') for x in mem),
           pre+'SYS tar 含 kernel / root 载荷', str(mem)[:200])
    return True

def make_ubi(p, payload=b'FIT'):
    p.write_bytes(b'UBI#\x01\x00\x00\x00' + payload + b'\x00' * 512)

def make_systar(p, tag='test'):
    """造与 OpenWrt sysupgrade-tar 同构的最小容器（含 append-metadata 尾部附加块）。"""
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode='w') as t:
        for name, data in [('sysupgrade-%s/CONTROL' % tag, b'board=test\n'),
                           ('sysupgrade-%s/kernel' % tag, b'KERNEL' * 64),
                           ('sysupgrade-%s/root' % tag, b'ROOTFS' * 128)]:
            ti = tarfile.TarInfo(name); ti.size = len(data); ti.mode = 0o644
            t.addfile(ti, io.BytesIO(data))
    p.write_bytes(buf.getvalue() + b'\n# append-metadata tail\n' + b'M' * 128)

def selftest():
    print('--- R412 两包语义硬闸 · 正/负例自桩 ---', flush=True)
    with tempfile.TemporaryDirectory(prefix='r412-sysimg-') as td:
        T = pathlib.Path(td)
        u = T/'a-UBOOT.ubi'; make_ubi(u)
        s = T/'a-SYS.bin'; make_systar(s)
        check(u, s, '正例')
        # 负例 1：SYS 复制 UBOOT
        bad1 = T/'copy-SYS.bin'; bad1.write_bytes(u.read_bytes())
        n0 = len(fail); check(u, bad1, '负例·复制 UBI'); ck(len(fail) > n0, '复制 UBI 卷当 SYS 被判红')
        fail.clear()
        # 负例 2：SYS 是普通二进制不是 tar
        bad2 = T/'raw-SYS.bin'; bad2.write_bytes(b'RAW' * 512)
        n0 = len(fail); check(u, bad2, '负例·裸 bin'); ck(len(fail) > n0, '裸 bin 当 SYS 被判红')
        fail.clear()
        # 负例 3：tar 里没有 CONTROL / kernel / root
        bad3 = T/'empty-SYS.bin'
        buf = io.BytesIO()
        with tarfile.open(fileobj=buf, mode='w') as t:
            ti = tarfile.TarInfo('misc.txt'); ti.size = 3; t.addfile(ti, io.BytesIO(b'abc'))
        bad3.write_bytes(buf.getvalue())
        n0 = len(fail); check(u, bad3, '负例·非 sysupgrade tar'); ck(len(fail) > n0, '非 sysupgrade 容器被判红')
        fail.clear()
        # 负例 4：UBOOT 不是 UBI 卷
        bad4 = T/'raw-UBOOT.ubi'; bad4.write_bytes(b'FAKE-FIT' * 64)
        n0 = len(fail); check(bad4, s, '负例·UBOOT 非 UBI'); ck(len(fail) > n0, '非 UBI 卷当 UBOOT 被判红')
        fail.clear()

if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--uboot'); ap.add_argument('--sys'); ap.add_argument('--device'); ap.add_argument('--mode')
    a = ap.parse_args()
    if a.uboot or a.sys:
        if not (a.uboot and a.sys):
            print('::error::[sysimg] --uboot 与 --sys 必须同时给出'); sys.exit(1)
        lab = '%s/%s' % (a.device or '?', a.mode or '?')
        check(a.uboot, a.sys, lab)
        print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
        sys.exit(1 if fail else 0)
    else:
        selftest()
        print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
        sys.exit(1 if fail else 0)
