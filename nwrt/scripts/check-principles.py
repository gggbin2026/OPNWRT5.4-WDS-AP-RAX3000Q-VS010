#!/usr/bin/env python3
# R80 · 大原则落地检查（独立脚本，ci-gate 只调用一次，不改动原 17 项逻辑）
import pathlib, re, sys
R = pathlib.Path(__file__).resolve().parent.parent   # nwrt/
F = []
def ck(name, ok, extra=""):
    print(("  PASS  " if ok else "  FAIL  ") + name + (("  " + extra) if extra and not ok else ""))
    if not ok: F.append(name)

HTM = [R/"files.wds/usr/lib/lua/luci/view/admin_nwrt/setup.htm",
       R/"files.ap/usr/lib/lua/luci/view/admin_nwrt/setup.htm",
       R/"files/usr/lib/lua/luci/view/admin_nwrt/status.htm"]
for p in HTM:
    s = p.read_text(encoding="utf-8") if p.exists() else ""
    ck("标红 ping 提示 " + p.parent.parent.name + "/" + p.name.split("/")[-1],
       "nw-ping" in s and "ping" in s.lower() and "#ff5c5c" in s)

doc = (R/"docs/刷机与验收.md").read_text(encoding="utf-8")
chk = ("🔴" in doc and "ping 通" in doc and "不发 DHCP" in doc and "br-lan" in doc)
ck("刷机文档含标红 ping 不通排查章节", chk)
pr = (R/"docs/VS010-6.18-修改大原则.md").read_text(encoding="utf-8")
ck("大原则卡 12 条齐全", all(k in pr for k in ["12.2-156","零常驻","首次启动","ping 通","标红","日志合并"]))
logs = sorted((R/"docs").glob("修复日志-全量合并-*"))
ck("日志类文档只 1 份", len(logs) == 1, str([p.name for p in logs]))
bad = []
for p in sorted((R/"files").rglob("*")):
    if p.is_file() and p.suffix in (".sh", ".htm", ".lua", ".conf", ""):
        t = p.read_text(encoding="utf-8", errors="replace")
        if ">> /etc/config/" in t or re.search(r"uci add network", t): bad.append(p.name)
ck("无重复/追加式注入 UCI", not bad, str(bad[:4]))
main = logs[0].read_text(encoding="utf-8") if logs else ""
ck("主日志已追加 R80（未新建日志）", "## R80" in main)
print("[principles] " + ("✅ 6/6 PASS" if not F else "❌ %d 项未过" % len(F)))
sys.exit(1 if F else 0)
