#!/usr/bin/env python3
# VS010-5.4 r29.65s · 按实际机型生成 Release 三列表（零第三方依赖）
# 后续加机型只改 release/boards.json；本脚本读 Assets 真实文件名，只列本次真产出的包。
import argparse, json, pathlib, re, sys

def main():
    p = argparse.ArgumentParser()
    p.add_argument('--boards', required=True)
    p.add_argument('--assets', required=True)
    p.add_argument('--out', required=True)
    a = p.parse_args()
    cfg = json.loads(pathlib.Path(a.boards).read_text(encoding='utf-8'))
    ids = [b['id'] for b in cfg['boards']]
    vids = [v['id'] for v in cfg['variants']]
    pur = cfg['purposes']
    pat = re.compile(r'^' + re.escape(cfg['prefix']) +
                     r'-(.+?)-5\.4NSS-(AP|WDS)-UBNT-.+?-squashfs-(nand-factory\.ubi|nand-sysupgrade\..+)$')
    found = {}
    for f in sorted(pathlib.Path(a.assets).glob('*')):
        if not f.is_file(): continue
        m = pat.match(f.name)
        if not m: continue
        dev, var, suf = m.group(1), m.group(2), m.group(3)
        if dev not in ids or var not in vids: continue
        pid = 'factory' if suf.startswith('nand-factory') else 'sysupgrade'
        found[(dev, var, pid)] = f.name
    lines = []
    lines.append('### 📋 本次实际产出 · 按「机型 × 模式 × 用途」对号入座')
    lines.append('')
    lines.append('> 下表由 `gen-release-notes.py` 读 `boards.json` + **本次 Assets 真实文件名**生成，')
    lines.append('> 只列本次真编出来的包；后续加机型只改 `boards.json`，下载页自动跟着扩。')
    lines.append('> 🔴 机型不能混刷、AP/WDS 刷完定死；下表每个文件名都对应页面底部 Assets 同名文件。')
    lines.append('')
    lines.append('| 机型 | 用途 | 文件 |')
    lines.append('|---|---|---|')
    n = 0
    for b in cfg['boards']:
        for v in cfg['variants']:
            for q in pur:
                fn = found.get((b['id'], v['id'], q['id']))
                if not fn: continue
                lines.append('| %s · %s | %s | `%s` |' %
                             (b['label'], v['label'], q['label'], fn))
                n += 1
    if n == 0:
        lines.append('| _本次未产出固件_ | — | 见 Artifacts / `sha256sums.txt` |')
    devs = sorted({k[0] for k in found}); vars_ = sorted({k[1] for k in found})
    nfw = len({(k[0], k[1]) for k in found})
    lines += ['', '## %d 套固件共用什么、差什么' % nfw, '',
              '| | 内容 |', '|---|---|',
              '| **共同** | Linux **%s** / QSDK %s / 32-bit arm、%s |' %
              (cfg['kernel'], cfg['qsdk'], cfg['shared']),
              '| **按机型差** | 板级 DTS / BDF / 本机 ART caldata / 内存档（%s） |' %
              '、'.join('%s %s' % (b['id'], b['memory']) for b in cfg['boards'] if b['id'] in devs),
              '| **按模式差** | %s |' %
              '；'.join('%s：%s、SSID `%s`' % (v['label'], v['radio'], v['ssid'])
                       for v in cfg['variants'] if v['id'] in vars_),
              '| **两种用途** | `factory` 首次刷 / 救砖清配置；`sysupgrade` 保配置升级。源码树只产一份 UBI 时两者**逐字节相同** |',
              '',
              '🔴 **%d 个下载文件 ≠ %d 套固件**：真固件只有 **%d 套**（%d 机型 × %d 模式），每套按用途给 2 个文件名。' %
              (n, nfw, nfw, len(devs), len(vars_)),
              '']
    out = '\n'.join(lines) + '\n'
    pathlib.Path(a.out).write_text(out, encoding='utf-8')
    print('[notes] 本次 %d 机型 × %d 模式 = %d 套 / %d 个下载文件' % (len(devs), len(vars_), nfw, n))
    return 0

if __name__ == '__main__':
    sys.exit(main())
