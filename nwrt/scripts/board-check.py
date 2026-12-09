#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r25 · 纯仓库内板级镜像预检（不依赖 clone 下来的上游树，秒级）。

用法: python3 scripts/board-check.py [WORKSPACE_OR_BASELINE] [--fix]
  sh scripts/board-check.sh                       # 全四条基线
  sh scripts/board-check.sh official-main        # 只查一条
  python3 scripts/board-check.py --fix           # 重算所有 MANIFEST.sha256

这一步在 workflow 的「本地自检」里跑，clone 之前就能抓到：
基线目录缺失 / 文件名带版本后缀 / 镜像路径与 layout 不符 /
MANIFEST 过期 / 花括号不配对 / 6.12 树混进 6.18 符号 / 旧 board 文件被误改。
"""
import sys, pathlib, hashlib, re

W = pathlib.Path(__file__).resolve().parent.parent
FIX = "--fix" in sys.argv
args = [a for a in sys.argv[1:] if not a.startswith("--")]
ONLY = args[0] if args and (W / "board/baselines" / args[0]).is_dir() else None

EXPECTED = ["official-25.12", "official-main", "qosmio-25.12-nss", "kuncy7-6.18-nss"]
FORBIDDEN = ["&uniphy0", "UNIPHY_CLK_REF", "UNIPHY_REFCLK_25MHZ"]
errors, warns, rows = [], [], []


def sha(b):
    return hashlib.sha256(b).hexdigest()


def layout(p):
    d = {}
    for l in p.read_text(encoding="utf-8").splitlines():
        l = l.strip()
        if l and not l.startswith("#") and "=" in l:
            k, v = l.split("=", 1)
            d[k.strip()] = v.strip()
    return d


def manifest(d):
    lines = []
    for f in sorted(d.rglob("*")):
        if f.is_file() and f.name != "MANIFEST.sha256":
            lines.append(f"{sha(f.read_bytes())}  {f.relative_to(d)}")
    (d / "MANIFEST.sha256").write_text("\n".join(lines) + "\n", encoding="utf-8")
    return lines


# 0) 四条基线目录齐全（与 workflow choice / resolve-baseline.sh 一致）
root = W / "board/baselines"
present = sorted(p.name for p in root.iterdir() if p.is_dir() and (p / "layout.env").is_file())
missing = set(EXPECTED) - set(present)
if missing:
    errors.append(f"缺基线镜像目录：{', '.join(sorted(missing))}")
if not (root / "README.md").is_file():
    errors.append("缺 board/baselines/README.md")

targets = [ONLY] if ONLY else EXPECTED
for bid in targets:
    # R48：native 基线用上游自带板级，本仓只有离线镜像，不参与「本仓 DTS 镜像」校验
    _d = root / bid
    if (_d / "layout.env").is_file() and "STATUS=native" in (_d / "layout.env").read_text(encoding="utf-8"):
        print(f"  {bid}: native（上游自带板级，跳过本仓镜像校验）")
        continue
    d = root / bid
    if not (d / "layout.env").is_file():
        errors.append(f"{bid}: 缺 layout.env")
        continue
    c = layout(d / "layout.env")
    need = ("KERNEL_PATCHVER", "DTS_DIR", "MK", "NET", "DTS_FILES",
            "DEVICE_DTS", "DEVICES", "ALLOW_UNIPHY", "STATUS", "EXPECT_DTS_DIR_RULE",
            "REFS_ALLOW", "FORBIDDEN_REFS")
    for k in need:
        if k not in c:
            errors.append(f"{bid}/layout.env 缺 {k}")

    # 1) 内核 / 落点结构性对应（实证结论，防止把 6.12 的 DTS 放进 6.18 目录）
    kv, dtsdir = c.get("KERNEL_PATCHVER", ""), c.get("DTS_DIR", "")
    if kv == "6.12" and dtsdir != "target/linux/qualcommax/files/arch/arm64/boot/dts/qcom":
        errors.append(f"{bid}: 6.12 组 DTS_DIR 必须是 files/.../dts/qcom/，当前 {dtsdir}")
    if kv == "6.18" and dtsdir != "target/linux/qualcommax/dts":
        errors.append(f"{bid}: 6.18 组 DTS_DIR 必须是 target/linux/qualcommax/dts/，当前 {dtsdir}")
    if kv == "6.12" and c.get("ALLOW_UNIPHY") != "0":
        errors.append(f"{bid}: 6.12 稳定树必须 ALLOW_UNIPHY=0")
    if kv == "6.18" and c.get("ALLOW_UNIPHY") != "1":
        errors.append(f"{bid}: 6.18 组必须 ALLOW_UNIPHY=1（main 原文含 uniphy 写法）")

    # 2) DTS 文件名严格 = DEVICE_DTS（不带 .6.12 之类版本后缀）
    dts_files = c.get("DTS_FILES", "").split()
    dev_dts = c.get("DEVICE_DTS", "").split()
    for name in dts_files:
        if not name.endswith(".dts") or name[:-4] not in dev_dts:
            errors.append(f"{bid}: {name} 不在 DEVICE_DTS {dev_dts} 里 / 带了版本后缀")
        p = d / dtsdir / name
        if not p.is_file():
            errors.append(f"{bid}: 缺镜像文件 {dtsdir}/{name}")
            continue
        b = p.read_bytes()
        o, cc = b.count(b"{"), b.count(b"}")
        if o != cc:
            errors.append(f"{bid}: {name} 花括号不配对 {{ {o} }} {cc}")
        txt = b.decode("utf-8", "replace")
        if c.get("ALLOW_UNIPHY") == "0":
            hit = [k for k in FORBIDDEN if k in txt]
            if hit:
                errors.append(f"{bid}: {name} 含 6.18/main 符号 {hit}（v25.12.6 全树 0 命中）")
    # 3) 镜像路径唯一：同一基线里不能出现两份同名 DTS 落在别的目录
    found = list(d.rglob("ipq5018-vs010.dts")) + list(d.rglob("ipq5018-rax3000q.dts"))
    for p in found:
        if p.relative_to(d).as_posix() not in {f"{dtsdir}/ipq5018-vs010.dts",
                                                f"{dtsdir}/ipq5018-rax3000q.dts"}:
            errors.append(f"{bid}: DTS 落在非声明镜像路径 {p.relative_to(d)}")

    # 4) Device 片段与 DEVICES 一致
    inc = d / c.get("MK", "")
    if inc.is_file():
        segs = re.findall(r"^define Device/([A-Za-z0-9_\-]+)", inc.read_text(encoding="utf-8"), re.M)
        if set(segs) != set(c.get("DEVICES", "").split()):
            errors.append(f"{bid}: Device 片段 {segs} ≠ DEVICES {c.get('DEVICES')}")
    else:
        errors.append(f"{bid}: 缺 {c.get('MK')}")

    # 5) 02_network 片段存在
    if not (d / c.get("NET", "")).is_file():
        errors.append(f"{bid}: 缺 {c.get('NET')}")

    # 5.5) r26：refs.allow 白名单 + 跨基线禁用写法
    ra = d / 'refs.allow'
    if not ra.is_file():
        errors.append(f"{bid}: 缺 refs.allow（r26 DTS label 白名单）")
    lay = c
    forbidden = [x.strip() for x in lay.get('FORBIDDEN_REFS', '').split('|') if x.strip()]
    for name in dts_files:
        p = d / dtsdir / name
        if not p.is_file():
            continue
        body = re.sub(r'/\*.*?\*/', '', p.read_text(encoding='utf-8'), flags=re.S)
        body = re.sub(r'//[^\n]*', '', body)
        refs = set(re.findall(r'&([A-Za-z_][A-Za-z0-9_]*)', body))
        own = set(re.findall(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(?:[A-Za-z0-9_,.+\-@]+\s*)?\{', body, re.M))
        allow = {l.strip() for l in ra.read_text(encoding='utf-8').splitlines()
                 if l.strip() and not l.startswith('#')} if ra.is_file() else set()
        miss = sorted(refs - allow - own)
        if miss:
            errors.append(f"{bid}/{name}: 引用本树不存在的 label {miss}（dtc phandle_references FATAL）")
        hit = [k for k in forbidden if k in body]
        if hit:
            errors.append(f"{bid}/{name}: 正文含本基线禁用写法 {hit}（跨内核版本混用）")

    # 6) MANIFEST
    mf = d / "MANIFEST.sha256"
    if FIX:
        manifest(d)
    if not mf.is_file():
        errors.append(f"{bid}: 缺 MANIFEST.sha256（跑 sh scripts/board-check.sh --fix）")
    else:
        exp = {}
        for l in mf.read_text(encoding="utf-8").splitlines():
            if "  " in l:
                h, rel = l.split("  ", 1)
                exp[rel.strip()] = h.strip()
        for rel, h in exp.items():
            f = d / rel
            if not f.is_file() or sha(f.read_bytes()) != h:
                errors.append(f"{bid}: MANIFEST 过期/不符 → {rel}（跑 --fix）")

    rows.append((bid, kv, c.get("STATUS", "?"), len(dts_files),
                 "允许" if c.get("ALLOW_UNIPHY") == "1" else "禁止",
                 "files/.../qcom" if kv == "6.12" else "qualcommax/dts"))

# 7) 旧 board/*.6.12.dts 已退役，防止有人改错文件
for f in ("ipq5018-vs010.6.12.dts", "ipq5018-rax3000q.6.12.dts"):
    p = W / "board" / f
    if p.is_file() and "r25：已退役" not in p.read_text(encoding="utf-8"):
        warns.append(f"board/{f} 未标注退役；编译期已不读它，改板级请改 board/baselines/")

print("=== r25 板级镜像预检（方案 B）===")
print(f"{'基线':24s} {'内核':6s} {'状态':13s} {'DTS':4s} {'uniphy':6s} 镜像落点")
for r in rows:
    print(f"{r[0]:24s} {r[1]:6s} {r[2]:13s} {r[3]:<4d} {r[4]:6s} {r[5]}")
print(f"\n目录齐全: {'OK' if not missing else '缺 '+str(missing)} | "
      f"检查基线 {len(rows)} 条 | 阻断 {len(errors)} | 警告 {len(warns)}")
for w in warns:
    print(f"  ::warning::{w}")
for e in errors:
    print(f"  ::error::{e}")
if errors:
    print("RESULT: FAIL")
    sys.exit(1)
print("RESULT: PASS（镜像路径/文件名/符号/MANIFEST 全部对齐，可直接 Run workflow）")
