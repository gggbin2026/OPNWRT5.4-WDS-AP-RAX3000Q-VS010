#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
r29.65bv · VS010 编译期 LED DTS 归一（开机绿灯的根因修复）

背景
----
仓库 sourcebuild/target/ipq50xx/ipq5000-vs010.dts 里 LED 已经改对：
  · aliases: led-boot / led-running 指向 &led_mesh（GPIO33 绿灯）
  · mesh default-state = "on" / pwr default-state = "off"
  · 两颗灯 linux,default-trigger = "none"
但 workflow 从直系上游 clone openwrt 后【从未把这份 DTS 复制进编译树】，
编译用的是上游那份：led-boot / led-running = &led_pwr（GPIO31 红灯），
OpenWrt diag.sh 在 preinit 点 led-boot、set_state done 点 led-running
→ 从内核 LED probe 起就是红灯，S99 运行期脚本再怎么修也晚了。

本脚本只做【LED 相关行】的幂等归一，不整份替换 DTS（switch_bmp / 分区 /
内存档 / 校准节点等一律不碰，避免编译期回归）：
  ① aliases 的 led-boot / led-failsafe / led-running / led-upgrade 全部指向绿灯 phandle
  ② 绿灯节点 default-state="on"、linux,default-trigger="none"
  ③ 红灯节点 default-state="off"、linux,default-trigger="none"

绿灯/红灯 phandle 从参考 DTS（仓库那份）按 label 自动识别，兼容上游不同命名。
重复执行结果逐字节一致。命中不足时只 warning、不阻断编译（运行期三层兜底仍在）。

用法：
  python3 vs010-led-dts-normalize.py --dts openwrt/target/linux/ipq50xx/dts/ipq5000-vs010.dts \
      --ref sourcebuild/target/ipq50xx/ipq5000-vs010.dts
"""
import argparse
import re
import sys
from pathlib import Path

ALIASES = ("led-boot", "led-failsafe", "led-running", "led-upgrade")


def find_phandles(text):
    """从 DTS 文本里找出绿/红两颗 LED 的 phandle 名。

    绿 = label "mesh" / 名字含 status|green / GPIO33；
    红 = label "pwr"  / 名字含 power|red   / GPIO31。
    返回 (green, red)，找不到时回落到 5.4 实机口径 led_mesh / led_pwr。
    """
    blocks = re.findall(r"(\w+)\s*:\s*(\w+)\s*\{([^{}]*)\}", text)
    green = red = ""
    for _label, name, body in blocks:
        low = (name + " " + body).lower()
        if "gpio-led" in low:
            continue
        is_green = ('label = "mesh"' in body or "33" in body and "gpio" in low
                    or "green" in name.lower() or "status" in name.lower())
        is_red = ('label = "pwr"' in body or "31" in body and "gpio" in low
                  or "power" in name.lower() or "red" in name.lower())
        # label 优先于名字猜测
        if 'label = "mesh"' in body:
            is_green, is_red = True, False
        if 'label = "pwr"' in body:
            is_green, is_red = False, True
        if is_green and not green:
            green = _label
        elif is_red and not red:
            red = _label
    return green or "led_mesh", red or "led_pwr"


def normalize_aliases(text, green):
    n = 0
    for a in ALIASES:
        pat = re.compile(r"^(\s*)" + re.escape(a) + r"\s*=\s*&[\w-]+\s*;",
                         re.M)
        text, k = pat.subn(lambda m: "%s%s = &%s;" % (m.group(1), a, green),
                           text)
        n += k
    return text, n


def normalize_nodes(text, green, red):
    """逐节点改 default-state / linux,default-trigger，不动 GPIO / label / pinctrl。"""
    n = 0
    for ph, state in ((green, "on"), (red, "off")):
        # 匹配 "<ph>: <name> { ... }" 块（内容无嵌套大括号）
        pat = re.compile(r"(" + re.escape(ph) + r"\s*:\s*\w+\s*\{)([^{}]*)(\})",
                         re.S)
        m = pat.search(text)
        if not m:
            continue
        body = m.group(2)
        # 已有则替换，没有则补一行（放在块内最前）
        body, k1 = re.subn(r'default-state\s*=\s*"[^"]*"\s*;',
                           'default-state = "%s";' % state, body, count=1)
        if not k1:
            body = '\n\t\t\tdefault-state = "%s";' % state + body
        body, k2 = re.subn(r'linux,default-trigger\s*=\s*"[^"]*"\s*;',
                           'linux,default-trigger = "none";', body, count=1)
        if not k2:
            body = '\n\t\t\tlinux,default-trigger = "none";' + body
        text = text[:m.start()] + m.group(1) + body + m.group(3) + text[m.end():]
        n += 1 if (k1 or k2) else 1
    return text, n


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--dts", required=True, help="编译树里待归一的 DTS")
    ap.add_argument("--ref", default="", help="参考 DTS（仓库实机档），用于识别绿/红 phandle")
    ap.add_argument("--check", action="store_true", help="只检查不写入")
    a = ap.parse_args()

    p = Path(a.dts)
    if not p.is_file():
        print("[led] DTS 不存在：%s（跳过，运行期三层兜底仍在）" % p)
        return 0
    src = p.read_text("utf-8")

    ref = src
    if a.ref and Path(a.ref).is_file():
        ref = Path(a.ref).read_text("utf-8")
    green, red = find_phandles(ref)

    out, na = normalize_aliases(src, green)
    out, nn = normalize_nodes(out, green, red)

    # 幂等：二次归一必须逐字节一致
    again, _ = normalize_aliases(out, green)
    again, _ = normalize_nodes(again, green, red)
    assert again == out, "LED DTS 归一不幂等"

    ok = (na == 4 and nn == 2)
    print("[led] VS010 开机绿灯 DTS 归一：绿 phandle=&%s / 红 phandle=&%s / "
          "aliases %d 行 / LED 节点 %d 个 / 改 %d 字符"
          % (green, red, na, nn, abs(len(out) - len(src))))
    if not ok:
        print("[led] ⚠ 命中不足（aliases=%d 节点=%d），DTS 结构与预期不同："
              "只按已命中部分归一，运行期 S18/S99/tick 三层兜底仍在" % (na, nn))
    else:
        print("[led] ✅ 上电 → 内核 leds-gpio probe → diag.sh set_state done 全程绿灯")
    if not a.check:
        p.write_text(out, "utf-8")
    print("[led] 归一后关键行：")
    for line in out.splitlines():
        if any(k in line for k in ALIASES) or "default-state" in line \
                or "linux,default-trigger" in line:
            print("   " + line.strip())
    return 0


if __name__ == "__main__":
    sys.exit(main())
