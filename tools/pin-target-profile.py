#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R231 · make defconfig 之后把 CONFIG_TARGET_PROFILE 钉死到本仓机型（防回落）。

上游 R1 树 device 定义由 stage-local-devices.py 注入后，profile 本应正确命中；
本脚本是第二道护栏：defconfig 若仍把 profile 改掉（上游结构漂移/缓存旧
tmp/.targetinfo），直接修回，并在之后不再跑 defconfig（与 --repair 同口径）。
"""
import argparse, pathlib, re, sys

ALL = ['cmcc_rax3000q', 'cucc_vs010', 'cmcc_mr3000d-ci']

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--device', required=True)
    ap.add_argument('config')
    a = ap.parse_args()
    if a.device not in ALL:
        print('::error::[pin-profile] 未知机型 ' + a.device); return 1
    p = pathlib.Path(a.config)
    if not p.is_file():
        print('::error::[pin-profile] 缺 .config'); return 1
    lines = p.read_text('utf8').splitlines()
    want = 'CONFIG_TARGET_PROFILE="DEVICE_%s"' % a.device
    got = next((l for l in lines if l.startswith('CONFIG_TARGET_PROFILE=')), '')
    out, seen = [], set()
    for l in lines:
        if l.startswith('CONFIG_TARGET_PROFILE='):
            out.append(want); seen.add('profile'); continue
        m = re.match(r'^(?:# )?CONFIG_TARGET_ipq50xx_arm_DEVICE_([\w.-]+)(?: is not set)?=?', l)
        if m and m.group(1) in ALL:
            out.append('CONFIG_TARGET_ipq50xx_arm_DEVICE_%s=y' % a.device if m.group(1) == a.device
                       else '# CONFIG_TARGET_ipq50xx_arm_DEVICE_%s is not set' % m.group(1))
            seen.add('dev:' + m.group(1)); continue
        out.append(l)
    if 'profile' not in seen:
        out.append(want); print('::notice::[pin-profile] defconfig 后缺 CONFIG_TARGET_PROFILE，补写 ' + want)
    for d in ALL:
        if 'dev:' + d not in seen:
            out.append('CONFIG_TARGET_ipq50xx_arm_DEVICE_%s=y' % d if d == a.device
                       else '# CONFIG_TARGET_ipq50xx_arm_DEVICE_%s is not set' % d)
    if got and got != want:
        print('::notice::[pin-profile] defconfig 曾把 profile 回落到 %s → 已钉回 %s（之后不再 defconfig）' % (got, want))
    p.write_text('\n'.join(out) + '\n', 'utf8')
    final = p.read_text('utf8')
    if want not in final:
        print('::error::[pin-profile] 钉死失败'); return 1
    on = [d for d in ALL if ('CONFIG_TARGET_ipq50xx_arm_DEVICE_%s=y' % d) in final]
    if on != [a.device]:
        print('::error::[pin-profile] DEVICE 多选: %s' % on); return 1
    print('[pin-profile] ✅ %s / 仅 %s 一个 DEVICE=y / 修完不再 defconfig' % (want, a.device))
    return 0

if __name__ == '__main__':
    sys.exit(main())
