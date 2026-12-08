#!/usr/bin/env python3
# r29.65at · CMCC RAX3000Q 专用注入（diy-part1 的 cmcc_rax3000q 分支调用）
# 与 inject-vs010.py / inject-3000d-ci.py 同范式，但【只落 RAX3000Q 自己的 DTS + 2 个 BDF】，
# 绝不写 cucc_vs010 / mr3000d-ci 的文件 → 三机型互不串用。
import pathlib, sys, hashlib
W = pathlib.Path(sys.argv[1])                      # sourcebuild
BR = pathlib.Path(sys.argv[2]) if len(sys.argv) > 2 else pathlib.Path('../vs010-custom/reference/boards')
root = pathlib.Path('.')                          # openwrt 源码树

def put(dst, src):
    p = root/dst; p.parent.mkdir(parents=True, exist_ok=True)
    b = src.read_bytes(); p.write_bytes(b)
    print('  [rax3000q] %-62s %7d B' % (dst, len(b)))

# ① 专用 DTS（LED 0.1 开机绿；板级其余参数保持 5.4 上游 RAX3000Q 原档）
put('target/linux/ipq50xx/dts/ipq5000-rax3000q.dts', W/'target/ipq50xx/ipq5000-rax3000q.dts')

# ② 专属 BDF（按机型包名落位，不覆盖 cucc_vs010 / mr3000d-ci）
for n in ['board-cmcc_rax3000q.ipq5018','board-cmcc_rax3000q.qcn6122']:
    src = BR/'rax3000q/5.4-line'/n
    if not src.is_file():
        print('::warning::[rax3000q] 缺 %s，沿用源码树原生 BDF' % src); continue
    put('package/firmware/ipq-wifi/'+n, src)

# ③ 硬校验：RAX3000Q 的 DTS 绝不混进别的机型定义
d = (root/'target/linux/ipq50xx/dts/ipq5000-rax3000q.dts').read_text()
assert 'model = "CMCC RAX3000Q"' in d, 'DTS 机型串错'
assert 'default-state = "on";           /* 0.1' in d, 'LED 开机绿档未落位'
assert 'cucc_vs010' not in d and 'mr3000d-ci' not in d, 'DTS 串了别的机型'
for n in ['board-cmcc_rax3000q.ipq5018','board-cmcc_rax3000q.qcn6122']:
    p = root/'package/firmware/ipq-wifi'/n
    if p.is_file():
        b = p.read_bytes()
        assert len(b) == 131156 and b[:17] == b'QCA-ATH11K-BOARD\0', n+' 容器格式错'
        assert b'qmi-board-id=' in b[36:80], n+' 缺 5.4 匹配键'
print('  [rax3000q] ✅ 专用 DTS + 2 BDF 落位 / 未触碰 VS010 与 3000D-CI')
