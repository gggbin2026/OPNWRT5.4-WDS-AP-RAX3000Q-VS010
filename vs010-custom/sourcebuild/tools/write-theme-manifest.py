#!/usr/bin/env python3
# write-theme-manifest.py —— 拉完主题资源后写 theme-manifest.json
# 用法: write-theme-manifest.py <资源目录> <输出json路径> [来源commit]
import os, sys, json, hashlib, datetime

def sha256(p):
    h = hashlib.sha256()
    with open(p, 'rb') as f:
        for b in iter(lambda: f.read(65536), b''):
            h.update(b)
    return h.hexdigest()

def main():
    if len(sys.argv) < 3:
        print('usage: write-theme-manifest.py <dir> <out.json> [commit]', file=sys.stderr)
        return 2
    d, out = sys.argv[1], sys.argv[2]
    commit = sys.argv[3] if len(sys.argv) > 3 else os.environ.get('THEME_COMMIT', 'unknown')
    files = {}
    for root, _, names in os.walk(d):
        for n in names:
            fp = os.path.join(root, n)
            rel = os.path.relpath(fp, d)
            try:
                files[rel] = {'sha256': sha256(fp), 'size': os.path.getsize(fp)}
            except OSError:
                pass
    manifest = {
        'source_commit': commit,
        'generated_at': datetime.datetime.now(datetime.timezone.utc).astimezone().isoformat(),
        'file_count': len(files),
        'files': files,
    }
    os.makedirs(os.path.dirname(out) or '.', exist_ok=True)
    with open(out, 'w', encoding='utf-8') as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2, sort_keys=True)
    print('[manifest] %d 文件 -> %s (commit=%s)' % (len(files), out, commit))
    return 0

if __name__ == '__main__':
    sys.exit(main())
