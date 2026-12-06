#!/usr/bin/env python3
# MR3000D-CI 官方 BDF 槽位自检 · 文件未放入只提示不判红；放入则校验大小/头/variant 并打印 sha256
# 🔴 用户给的两串 SHA 是截断值（完整 64 位待补），这里不伪造完整校验，只如实打印实际值。
import pathlib,hashlib,sys
D=pathlib.Path(__file__).resolve().parent
EXPECT={
 'board-cmcc_mr3000d-ci.ipq5018': 131188,
 'board-cmcc_mr3000d-ci.qcn6122': 131188,
}
TRUNC={
 'board-cmcc_mr3000d-ci.ipq5018': '61d81cce…c4b2360b1a',
 'board-cmcc_mr3000d-ci.qcn6122': '8f810c5e…620b934',
}
missing=[]; ok=0
for name,size in EXPECT.items():
    p=D/name
    if not p.is_file():
        missing.append(name); continue
    b=p.read_bytes(); sha=hashlib.sha256(b).hexdigest()
    print('[bdf] %s  %d B  sha256=%s' % (name,len(b),sha))
    print('      你给的截断值：%s（完整 64 位待补）' % TRUNC[name])
    assert len(b)==size, '%s 大小 %d ≠ %d' % (name,len(b),size)
    assert b[:16]==b'QCA-ATH11K-BOARD', '%s 头部不是 QCA-ATH11K-BOARD' % name
    assert b'CMCC-MR3000D-CI' in b or b'variant=CMCC-MR3000D-CI' in b, '%s 缺 variant' % name
    ok+=1
if missing:
    print('[bdf] 槽位为空（%d/%d 未放入）：%s' % (len(missing),len(EXPECT),', '.join(missing)))
    print('[bdf] 这是只读留档，不参与编译 → 不判红，exit 0')
else:
    print('[bdf] ✅ %d 个文件齐：大小 131188 / 头 QCA-ATH11K-BOARD / variant CMCC-MR3000D-CI' % ok)
    print('[bdf] 🔴 请把上面打印的完整 sha256 补进 README-MR3000D-CI-BDF.md 的截断值栏')
print('[bdf] 🔴 提醒：BDF ≠ ART，前一轮两份实机 ART 备份仍须各自留好')
sys.exit(0)
