#!/usr/bin/env python3
# R164 · 主题拉取后写清单：记录 vs010-ubnt 下每文件 sha256 + 来源 commit，
#   刷机后 cat /www/luci-static/vs010-ubnt/theme-manifest.json 可核对设备界面版本。
#   用法: write-theme-manifest.py <www目录> <commit> <资源源目录>
import os, sys, hashlib, json, time

def main():
    if len(sys.argv) < 3:
        print("[ztjm] manifest 参数不足，跳过"); return 0
    W = sys.argv[1]; thash = sys.argv[2]
    man = {"source_commit": thash,
           "pulled_at": time.strftime("%Y-%m-%d %H:%M:%S"),
           "kernel": "5.4", "files": {}}
    base = os.path.join(W, "luci-static", "vs010-ubnt")
    if os.path.isdir(base):
        for root, _, fs in os.walk(base):
            for f in fs:
                fp = os.path.join(root, f)
                try:
                    man["files"][os.path.relpath(fp, W)] = \
                        hashlib.sha256(open(fp, 'rb').read()).hexdigest()
                except Exception:
                    pass
    for extra in ("index.html", "portal.html", "cgi-bin/vs010-nwrt-state"):
        fp = os.path.join(W, extra)
        if os.path.isfile(fp):
            try:
                man["files"][extra] = hashlib.sha256(open(fp, 'rb').read()).hexdigest()
            except Exception:
                pass
    out = os.path.join(base, "theme-manifest.json")
    try:
        os.makedirs(base, exist_ok=True)
        with open(out, 'w', encoding='utf-8') as fh:
            json.dump(man, fh, ensure_ascii=False, indent=2)
        print("[ztjm] theme-manifest.json 已写（%d 文件, commit %s）"
              % (len(man["files"]), str(thash)[:8]))
    except Exception as e:
        print("[ztjm] manifest 写入跳过: %s" % e)
    return 0

if __name__ == "__main__":
    sys.exit(main())
