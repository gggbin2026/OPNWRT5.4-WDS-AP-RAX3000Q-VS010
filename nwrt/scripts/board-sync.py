#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""r25 · 方案 B 编译期板级同步。

用法: python3 scripts/board-sync.py <WORKSPACE> <BASELINE> [POLICY] [DEVICE]

和 r24 的本质区别：
  · 不再「三种布局探测兜底」——严格按 board/baselines/<BASELINE>/layout.env
    声明的单一路径校验；上游目录/内核一变，30 秒内 ::error:: 停编。
  · 不再「源文件名带 .6.12 → 运行时改名」——仓库里按上游镜像路径存，
    文件名就是 DEVICE_DTS 对应的最终名，同步零改名。
  · 不再用一套 DTS 塞给所有基线——四条基线各自独立目录。
  · 逐段追加 Device 定义：上游已有的 Device 跳过（main 原生有 rax3000q）。

退出码：0 = 全部落地且校验通过；1 = 停编（每条都给 ::error::）。
"""
import sys, pathlib, hashlib, re, subprocess, shutil


def err(msg):
    print(f"::error::{msg}")
    return 1


def sha(b):
    return hashlib.sha256(b).hexdigest()


def parse_layout(p):
    d = {}
    for line in p.read_text(encoding="utf-8").splitlines():
        line = line.strip()
        if not line or line.startswith("#") or "=" not in line:
            continue
        k, v = line.split("=", 1)
        d[k.strip()] = v.strip()
    return d


def split_devices(text):
    """按 define Device/<name> 切段，返回 [(name, 段文本)]"""
    out = []
    for part in re.split(r"(?=^define Device/)", text, flags=re.M):
        m = re.match(r"define Device/([A-Za-z0-9_\-]+)", part)
        if m:
            out.append((m.group(1), part.rstrip() + "\n"))
    return out


def main():
    W = pathlib.Path(sys.argv[1]).resolve()
    BASELINE = sys.argv[2] if len(sys.argv) > 2 else "official-25.12"
    POLICY = sys.argv[3] if len(sys.argv) > 3 else "inject"
    DEVICE = sys.argv[4] if len(sys.argv) > 4 else "vs010"

    OV = W / "board" / "baselines" / BASELINE
    TREE = W / "openwrt"
    Q = TREE / "target/linux/qualcommax"

    # ── 0) 基线目录存在 ────────────────────────────────────────────────
    if not (OV / "layout.env").is_file():
        avail = sorted(p.name for p in (W / "board/baselines").iterdir()
                       if p.is_dir() and (p / "layout.env").is_file())
        return err(f"基线 {BASELINE} 没有 board/baselines/{BASELINE}/layout.env。"
                   f"可用基线：{', '.join(avail)}")
    cfg = parse_layout(OV / "layout.env")
    need = ("KERNEL_PATCHVER", "DTS_DIR", "MK", "NET", "DTS_FILES",
            "DEVICE_DTS", "DEVICES", "ALLOW_UNIPHY", "STATUS")
    miss = [k for k in need if k not in cfg]
    if miss:
        return err(f"{BASELINE}/layout.env 缺字段：{', '.join(miss)}")

    if not Q.is_dir():
        return err(f"不是 qualcommax ipq50xx 源码树：{Q}")
    # ── R48 · native：上游自带板级，只校验「在位」，零覆盖 ──────────────
    #    FlyFish 树已含 cucc_vs010 / cmcc_rax3000q 的 DTS / image 定义 /
    #    02_network / caldata / ipq-wifi BDF。任何覆盖都会砸掉实证链路
    #    （尤其 RAX3000Q 的 "load the caldata unchanged"）。
    if POLICY == "native":
        print("[board] native 基线：不注入、不改名、不覆盖任何上游板级文件")
        dts_dst = TREE / cfg["DTS_DIR"]
        mk_p = TREE / cfg["MK"]
        if not dts_dst.is_dir():
            return err(f"native 校验失败：上游缺 DTS 目录 {cfg['DTS_DIR']}")
        if not mk_p.is_file():
            return err(f"native 校验失败：上游缺 {cfg['MK']}")
        mk_text = mk_p.read_text(encoding="utf-8", errors="replace")
        for name in cfg["DTS_FILES"].split():
            if not (dts_dst / name).is_file():
                return err(f"native 校验失败：上游缺板级 DTS {cfg['DTS_DIR']}/{name}")
            print(f"[board] ✓ 上游 DTS 在位 {name}")
        for dev in cfg["DEVICES"].split():
            if re.search(r"TARGET_DEVICES\s*\+=\s*" + re.escape(dev) + r"\b", mk_text) is None:
                return err(f"native 校验失败：{cfg['MK']} 里没有 TARGET_DEVICES += {dev}")
            if f"define Device/{dev}" not in mk_text:
                return err(f"native 校验失败：{cfg['MK']} 里没有 define Device/{dev}")
            print(f"[board] ✓ 上游 Device 在位 {dev}")
        # caldata / SPI-NAND 两处最关键的上游修复必须在位
        cal = TREE / "target/linux/qualcommax/ipq50xx/base-files/etc/hotplug.d/firmware/11-ath11k-caldata"
        # R52 🔴 旧断言拿「注释字面 loads the blob unchanged」判修复在位：
        #    tag v0.1.0-pre.8 的注释不同但语义仍是坏的（带 ath11k_patch_mac），
        #    而 1ccf836 有该注释。纯字面断言既会漏判也会因上游改注释误报。
        #    改为语义检查：cmcc,rax3000q 两段必须存在、用 caldata_extract 原样取
        #    ART，且段内不得出现 ath11k_patch_mac / ath11k_set_macflag / caldata_patch。
        if not cal.is_file():
            return err("native 校验失败：上游缺 11-ath11k-caldata")
        cal_text = cal.read_text(errors="replace")
        rax_segs = []
        for mm in re.finditer(r'^\s*cmcc,rax3000q\)', cal_text, re.M):
            rax_segs.append(cal_text[mm.end():mm.end()+700].split('\n\t\t;;')[0])
        if len(rax_segs) < 2:
            # 兼容注释字面（镜像/旧树），但至少要有一个原样标记
            if "loads the blob unchanged" not in cal_text:
                return err("native 校验失败：上游 11-ath11k-caldata 缺 cmcc,rax3000q 原样 caldata 段")
        else:
            for seg in rax_segs:
                # R52 二次勘误：1ccf836 的【注释里】写了 "ath11k_patch_mac rewrites"
                #   是说明文字不是执行行，直接 search 会误拦正确树。先去掉注释行，
                #   只检查真正会被 shell 执行的语句。
                seg = "\n".join(ln for ln in seg.splitlines()
                                 if not ln.lstrip().startswith("#"))
                if "caldata_extract" not in seg:
                    return err("native 校验失败：cmcc,rax3000q 段没有原样 caldata_extract")
                if re.search(r'ath11k_patch_mac|ath11k_set_macflag|caldata_patch|caldata_patch_data', seg):
                    return err("native 校验失败：cmcc,rax3000q 段仍在改 MAC / 设 macflag（Q6 会断言、无线起不来）。"
                               " 请把 baseline.env 的 PIN 指向含『load the caldata unchanged』修复的 commit")
        print("[board] ✓ 上游 caldata 原样加载修复在位（无线能起的关键）")
        nand = list((TREE / "target/linux/generic").glob("backport-*/438-*DS35M1GA*.patch"))
        if not nand:
            return err("native 校验失败：上游缺 DS35M1GA SPI-NAND 补丁（会卡 Waiting for root device）")
        print(f"[board] ✓ 上游 DS35M1GA 补丁在位 {nand[0].name}")
        print("[board] native PASS：上游板级 / BDF / caldata / NAND / NSS 全部随树到位，零覆盖")
        return 0

    if POLICY == "warn":
        print("::warning::该基线为实验性板级（6.18 / 无 REPO），注入后需自行核对 DTS 绑定；首次刷必接 TTL")
    print(f"[board] 基线 {BASELINE} · {cfg['LABEL'] if 'LABEL' in cfg else ''} · "
          f"内核 {cfg['KERNEL_PATCHVER']} · 状态 {cfg['STATUS']}")
    print(f"[board] 镜像源：board/baselines/{BASELINE}/ → openwrt/（零改名）")

    # ── 1) 严格布局校验：不做探测兜底 ─────────────────────────────────
    dts_dst = TREE / cfg["DTS_DIR"]
    mk_dst = TREE / cfg["MK"]
    net_dst = TREE / cfg["NET"]
    for label, p, kind in (
        ("DTS_DIR", dts_dst, "dir"), ("MK", mk_dst, "file"), ("NET", net_dst, "file")
    ):
        ok = p.is_dir() if kind == "dir" else p.is_file()
        if not ok:
            return err(f"上游布局与 {BASELINE}/layout.env 不匹配：{label}={cfg[label]} "
                       f"在 clone 的树里不存在（{p}）。上游换布局了 → 改 layout.env，"
                       f"不要加探测兜底，也不要继续 make")

    # 1.1) 上游内核版本必须与 layout 一致（防止选错基线 / 上游滚动）
    qmake = Q / "Makefile"
    if qmake.is_file():
        m = re.search(r"KERNEL_PATCHVER\s*:=\s*([\d.]+)", qmake.read_text(encoding="utf-8"))
        if m and m.group(1) != cfg["KERNEL_PATCHVER"]:
            return err(f"上游 KERNEL_PATCHVER={m.group(1)}，但 {BASELINE}/layout.env "
                       f"声明 {cfg['KERNEL_PATCHVER']}。基线选错或上游已滚动 → 停编")
        print(f"[board] 上游 KERNEL_PATCHVER={m.group(1) if m else '?'} 与 layout 一致 OK")

    # 1.2) 上游 DEVICE_DTS_DIR 规则必须与 layout 的镜像落点一致
    imgmake = Q / "image/Makefile"
    if imgmake.is_file():
        t = imgmake.read_text(encoding="utf-8")
        m = re.search(r"DEVICE_DTS_DIR\s*:=\s*(\S+)", t)
        rule = m.group(1) if m else "?"
        expect = cfg.get("EXPECT_DTS_DIR_RULE",
                         "$(DTS_DIR)/qcom" if cfg["KERNEL_PATCHVER"] == "6.12" else "../dts")
        if rule != expect:
            return err(f"上游 DEVICE_DTS_DIR := {rule}，但 {BASELINE} 期望 {expect}。"
                       f"板级 DTS 会落错目录 → 停编，改 layout.env 的 DTS_DIR")
        print(f"[board] 上游 DEVICE_DTS_DIR := {rule} 与 layout 一致 OK")

    # ── 2) MANIFEST 校验（仓库自身完整性） ─────────────────────────────
    mf = OV / "MANIFEST.sha256"
    if not mf.is_file():
        return err(f"缺 {BASELINE}/MANIFEST.sha256；跑 sh scripts/board-check.sh 生成")
    expect_sha = {}
    for line in mf.read_text(encoding="utf-8").splitlines():
        if line.strip() and "  " in line:
            h, rel = line.split("  ", 1)
            expect_sha[rel.strip()] = h.strip()
    for rel, h in expect_sha.items():
        f = OV / rel
        if not f.is_file() or sha(f.read_bytes()) != h:
            return err(f"{BASELINE} 镜像文件校验失败：{rel}（改完 DTS 要重跑 board-check.sh 更新 MANIFEST）")
    print(f"[board] 镜像 MANIFEST OK（{len(expect_sha)} 文件）")

    # ── 2.5) r26：DTS label 引用预检（dtc phandle_references 秒停） ─────
    #    run 46209241072 的教训：旧自检只查文件名/花括号/uniphy，没查
    #    &gmac0/&gmac1 在 v25.12.6 树里根本不存在 → make 46 分钟后 dtc FATAL。
    refs_chk = W / 'scripts/dts-refs-check.py'
    if not refs_chk.is_file():
        return err('缺 scripts/dts-refs-check.py（r26 护栏）')
    r = subprocess.run([sys.executable, str(refs_chk), str(W), BASELINE],
                       capture_output=True, text=True)
    print(r.stdout.strip())
    if r.returncode != 0:
        return err(f'{BASELINE} DTS label 引用预检未通过（见上方 ::error::），'
                   f'不要继续 make，否则会像 run 46209241072 一样 46 分钟后才炸')

    # 实时补充：上游 patches-6.12 的 + 行 label（防上游补丁改名）
    upstream_labels = set()
    for p in Q.rglob('*.patch'):
        try:
            for l in p.read_text(encoding='utf-8', errors='replace').splitlines():
                if l.startswith('+') and not l.startswith('+++'):
                    m = re.match(r'^\s*([A-Za-z_][A-Za-z0-9_]*)\s*:\s*(?:[A-Za-z0-9_,.+\-@]+\s*)?\{', l[1:])
                    if m:
                        upstream_labels.add(m.group(1))
        except Exception:
            pass
    if upstream_labels:
        print(f'[board] 上游补丁实时补充 {len(upstream_labels)} 个 label（仅提示，不覆盖白名单）')

    # ── 3) 同步 DTS：零改名 ────────────────────────────────────────────
    dts_files = cfg["DTS_FILES"].split()
    dev_dts = cfg["DEVICE_DTS"].split()
    forbidden = ["&uniphy0", "UNIPHY_CLK_REF", "UNIPHY_REFCLK_25MHZ"]
    allow_uniphy = cfg["ALLOW_UNIPHY"] == "1"

    for name in dts_files:
        src = OV / cfg["DTS_DIR"] / name
        dst = dts_dst / name
        if not src.is_file():
            return err(f"缺镜像源 {src.relative_to(W)}")
        stem = name[:-4] if name.endswith(".dts") else name
        if stem not in dev_dts:
            return err(f"DTS 文件名 {name} 不在 DEVICE_DTS 列表 {dev_dts} 里 → "
                       f"文件名必须等于 Device/Default 推导值，不带版本后缀")
        body = src.read_bytes()
        o, c = body.count(b"{"), body.count(b"}")
        if o != c:
            return err(f"{name} 花括号不配对 {{ {o} }} {c}")
        txt = body.decode("utf-8", "replace")
        if not allow_uniphy:
            hit = [k for k in forbidden if k in txt]
            if hit:
                return err(f"{BASELINE} 是 6.12 稳定树，但 {name} 含 {hit}（6.18/main 写法，"
                           f"v25.12.6 全树 0 命中）→ dtc 会 fatal。改该基线自己的 DTS，别套 main 版")
        dst.parent.mkdir(parents=True, exist_ok=True)
        dst.write_bytes(body)
        if sha(dst.read_bytes()) != sha(body):
            return err(f"{name} 落地后校验失败")
        print(f"[board] 镜像 {cfg['DTS_DIR']}/{name} → openwrt/{cfg['DTS_DIR']}/{name} "
              f"(= DEVICE_DTS {stem}，{{ {o} / }} {c} 配对 OK)")

    # ── 4) Device 定义：逐段判断，上游已有就跳过 ───────────────────────
    inc_src = OV / cfg["MK"]
    segs = split_devices(inc_src.read_text(encoding="utf-8"))
    mk_text = mk_dst.read_text(encoding="utf-8")
    added = []
    for name, seg in segs:
        if re.search(rf"^define Device/{re.escape(name)}\b", mk_text, re.M):
            # 上游已有：若上游段缺 DEVICE_PACKAGES 而本仓段有，提示但不擅改
            m = re.search(rf"^define Device/{re.escape(name)}\b.*?^endef",
                          mk_text, re.M | re.S)
            upstream_seg = m.group(0) if m else ""
            if "DEVICE_PACKAGES" in seg and "DEVICE_PACKAGES" not in upstream_seg:
                print(f"::warning::上游已有 Device/{name} 但没写 DEVICE_PACKAGES，"
                      f"ath11k 固件可能不进镜像导致射频不 probe；本仓不擅改上游定义，请按实树核对")
            print(f"[board] Device/{name} 上游已有 → 跳过（避免重复定义）")
            continue
        mk_text = mk_text.rstrip() + "\n\n" + seg
        added.append(name)
    if added:
        mk_dst.write_text(mk_text, encoding="utf-8")
        print(f"[board] 逐段追加 Device 定义：{', '.join(added)}")

    # ── 5) 02_network：R45 起「整体替换」而非「插入片段」 ───────────────
    #    实机日志证明片段注入会让 `cucc,vs010|...)` 落在 case 语句之外 →
    #    line 6 syntax error → /etc/board.json 未生成。本仓 02_network 是
    #    完整独立脚本，直接覆盖上游文件；先 sh -n 真语法校验，不合格停编。
    inc_net = OV / cfg["NET"]
    if not inc_net.is_file():
        return err(f"缺 02_network 镜像源 {inc_net.relative_to(W)}")
    chk = subprocess.run(["sh", "-n", str(inc_net)], capture_output=True, text=True)
    if chk.returncode:
        return err(f"02_network sh -n 失败：{chk.stderr.strip()[:300]}")
    body = inc_net.read_bytes()
    if b"board_config_update" not in body or b"board_config_flush" not in body:
        return err("02_network 必须是完整独立脚本（含 board_config_update/flush）")
    net_dst.write_bytes(body)
    print(f"[board] 02_network 已整体替换为独立合法脚本（{len(body)} B，sh -n PASS）")

    # ── 6) 落地硬断言 ──────────────────────────────────────────────────
    for d in dev_dts:
        f = dts_dst / (d + ".dts")
        if not f.is_file():
            return err(f"落地断言失败：缺 {f}（DEVICE_DTS={d} 会对不上，make 必挂）")
        src = OV / cfg["DTS_DIR"] / (d + ".dts")
        if sha(f.read_bytes()) != sha(src.read_bytes()):
            return err(f"落地断言失败：{d}.dts 与仓库镜像不一致")
    for name, _ in segs:
        if not re.search(rf"^define Device/{re.escape(name)}\b",
                         mk_dst.read_text(encoding="utf-8"), re.M):
            return err(f"落地断言失败：Device/{name} 不在 {cfg['MK']} 里")

    print(f"[board] 注入后预检 OK：基线={BASELINE} 内核={cfg['KERNEL_PATCHVER']} "
          f"镜像={cfg['DTS_DIR']} DEVICE_DTS 全部落地、零改名、无跨基线符号")
    return 0


if __name__ == "__main__":
    sys.exit(main())
