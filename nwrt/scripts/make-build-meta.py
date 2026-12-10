#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R74 · 为一个「机型 + 用途」包写构建元数据（随固件 artifact 上传）。

用法: make-build-meta.py <out-dir> <device> <profile> <kver> <baseline> <commit> [stamp]
输出: <out-dir>/meta-<device>-<profile>.json  ← 带 profile，6 个包不撞名
"""
import sys, pathlib, json, hashlib, datetime

def main():
    if len(sys.argv) < 7:
        print('用法: make-build-meta.py <out-dir> <device> <profile> <kver> <baseline> <commit> [stamp]', file=sys.stderr)
        return 2
    out = pathlib.Path(sys.argv[1]); out.mkdir(parents=True, exist_ok=True)
    dev, profile, kver, baseline, commit = sys.argv[2:7]
    stamp = sys.argv[7] if len(sys.argv) > 7 else ''
    case = {'wds': 'WDS 网桥', 'ap': 'AP'}.get(profile, profile)
    fw = []
    for f in sorted(out.glob('Nwrt-*')):
        if f.is_file() and f.suffix in ('.ubi', '.bin'):
            b = f.read_bytes()
            fw.append({'name': f.name, 'size': len(b), 'sha256': hashlib.sha256(b).hexdigest()})
    meta = {
        'device': dev, 'profile': profile, 'profile_label': case,
        'kver': kver, 'baseline': baseline, 'source_commit': commit,
        'mode': profile, 'default_mode': profile, 'stamp': stamp, 'build_stamp': stamp,
        'generated_at': datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S'),
        'firmware_count': len(fw), 'firmware': fw,
    }
    p = out / f'meta-{dev}-{profile}.json'
    p.write_text(json.dumps(meta, ensure_ascii=False, indent=2) + '\n', encoding='utf-8')
    print(f'[meta] {p.name}: device={dev} profile={profile} kver={kver} stamp={stamp} files={len(fw)}')
    return 0

if __name__ == '__main__':
    sys.exit(main())
