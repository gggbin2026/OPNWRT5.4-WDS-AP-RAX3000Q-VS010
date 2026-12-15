#!/usr/bin/env python3
"""r29.51 · 编译期把 VS010 本机 caldata 注入 openwrt/files/（默认空槽 = 零影响）。

在 workflow 的 `Assemble files` 之后、第一次 make 之前调用：
    python3 sourcebuild/tools/inject-vs010-caldata.py <openwrt-dir>

槽目录 sourcebuild/reference/caldata/ 里没有 .bin 时打印 NOTE 并 exit 0，
不写任何文件 → 编译产物与 r29.50 逐字节相同。

命名 / 路径映射见同目录 README.md。
"""
import hashlib, pathlib, sys

SLOT = pathlib.Path(__file__).resolve().parent.parent / 'reference' / 'caldata'
SRC24 = SLOT / 'IPQ5018-caldata.bin'
SRC5 = SLOT / 'qcn6122-caldata_1.bin'

# 同一份数据写 4 个候选路径：ath11k 标准 + QSDK 扁平。
# 这版 QSDK ath11k 到底查哪个路径，串口只给了文件名没给目录，全写最稳。
DEFAULT_TARGETS = {
    SRC24: [
        'lib/firmware/ath11k/IPQ5018/hw1.0/caldata.bin',
        'lib/firmware/IPQ5018/caldata.bin',
    ],
    SRC5: [
        'lib/firmware/ath11k/qcn6122/hw1.0/caldata_1.bin',
        'lib/firmware/qcn6122/caldata_1.bin',
    ],
}
MAX = 256 * 1024

# r29.52：用户 6.12 仓库 calfix/ 里的两个 cal-ahb-*.wifi.bin 实测是
# 「通用版 PZ-L8 board-2.bin」偏移 220 处的 131072 B BDF body（sha 如下）。
# 它们是 6.12 开源 ath11k 的 caldata 占位数据，既不是本机 ART 校准，
# 命名也不是 5.4 QSDK 请求的 caldata.bin / caldata_1.bin。
# 若被改名塞进本槽，会把一整份 BDF body 当 caldata 灌进 Q6 的 bdf_addr+128K，
# 可能重新触发 phyrf_bdf.c:6245 崩溃 → 重启循环。直接拒绝。
FORBIDDEN_BDF_BODY_SHA256 = {
    '6e9e5d51d43db79be0958673283d9f1b84da6ab8653fd6c857c2859502070656',
    '2a4ba067f2e096202be60443a01431d34139fc8f1bf51436497e7bd7400a5722',
}


def fail(msg):
    print('::error::[caldata] ' + msg)
    sys.exit(1)


def main():
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else 'openwrt')
    files = root / 'files'
    if not root.is_dir():
        fail('源码树不存在：' + str(root))

    present = [p for p in (SRC24, SRC5) if p.is_file()]
    if not present:
        print('[caldata] 槽为空（reference/caldata/ 无 .bin）→ 不注入，产物与 r29.50 逐字节相同')
        return 0
    if len(present) != 2:
        fail('只找到一份 caldata；需要 IPQ5018-caldata.bin + qcn6122-caldata_1.bin 成对')

    for p in present:
        d = p.read_bytes()
        if not d:
            fail(p.name + ' 是空文件')
        if len(d) > MAX:
            fail('%s 太大（%d > %d B），caldata 通常几 KB～几十 KB' % (p.name, len(d), MAX))
        digest = hashlib.sha256(d).hexdigest()
        if digest in FORBIDDEN_BDF_BODY_SHA256:
            fail(p.name + ' 是 6.12 仓库 calfix 的 PZ-L8 BDF body（cal-ahb-*.wifi.bin），'
                 '不是 5.4 QSDK 的 caldata；请删掉槽里的文件，'
                 'r29.52 起 12-vs010-caldata 会在开机时自动从本机 ART 生成')
        print('[caldata] %s %d B sha256=%s' % (p.name, len(d), digest[:16]))

    # paths.txt 优先：用户从 find 得到实际路径（一行一个，相对 rootfs 根）
    custom = SLOT / 'paths.txt'
    targets = {}
    if custom.is_file():
        lines = [l.strip() for l in custom.read_text().splitlines()
                 if l.strip() and not l.startswith('#')]
        if len(lines) < 2:
            fail('paths.txt 至少要两行（2.4G / 5G 各一个路径）')
        # 🔴 绝对路径 / .. 必须直接拒绝，不能静默 lstrip 成相对路径 ——
        #   否则用户手误写 /etc/passwd 会把 caldata 写进源码树外或系统路径。
        for raw in lines:
            if raw.startswith('/') or '..' in raw.split('/'):
                fail('非法目标路径：' + raw)
        targets[present[0]] = [lines[0]]
        targets[present[1]] = [lines[1]]
        print('[caldata] 按 paths.txt 指定路径注入')
    else:
        targets = DEFAULT_TARGETS

    written = 0
    for src, dsts in targets.items():
        d = src.read_bytes()
        for rel in dsts:
            if rel.startswith('/') or '..' in rel.split('/'):
                fail('非法目标路径：' + rel)
            out = files / rel
            out.parent.mkdir(parents=True, exist_ok=True)
            out.write_bytes(d)
            print('  → openwrt/files/' + rel)
            written += 1
    print('[caldata] ✅ 注入 %d 个路径（%d 份数据）' % (written, len(present)))
    print('[caldata] ⚠ 刷后验 dmesg | grep -i caldata；若出现 invalid / Q6 fatal，删槽里两个 .bin 重编即回退')
    return 0


if __name__ == '__main__':
    sys.exit(main())
