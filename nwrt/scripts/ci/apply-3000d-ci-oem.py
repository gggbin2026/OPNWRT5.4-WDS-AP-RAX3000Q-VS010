#!/usr/bin/env python3
"""r29.65p · 3000D-CI 可选 OEM 真值档开关（默认绝不改动已验证的实验档）。

用法（在 openwrt/ 源码根执行）：
  python3 apply-3000d-ci-oem.py --dts target/linux/ipq50xx/dts/ipq5000-mr3000d-ci.dts
只有显式传入 --dts 才替换；不传只打印差异清单并 exit 0。
"""
import argparse,pathlib,sys,difflib
p=argparse.ArgumentParser(); p.add_argument('--dts'); a=p.parse_args()
src=pathlib.Path(__file__).resolve().parent.parent/'target/ipq50xx/ipq5000-mr3000d-ci-oem.dts'
if not a.dts:
    cur=pathlib.Path(__file__).resolve().parent.parent/'target/ipq50xx/ipq5000-mr3000d-ci.dts'
    d=list(difflib.unified_diff(cur.read_text().splitlines(),src.read_text().splitlines(),
                                '实验档(默认)','OEM真值档(可选)',lineterm='',n=0))
    print('\n'.join(d[:40])); print(f'共 {len(d)} 行差异；未指定 --dts，保持默认档'); sys.exit(0)
t=pathlib.Path(a.dts); assert t.is_file(),'DTS 不存在: '+str(t)
t.write_bytes(src.read_bytes()); print('[3000d-oem] ⚠ 已切真值档，刷前 TTL 在手边')
