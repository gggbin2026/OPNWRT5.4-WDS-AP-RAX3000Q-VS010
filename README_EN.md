# VS010-5.4 · WDS / AP firmware (UBNT-style UI)

**Not** the H3C Magic RT3000 / RW3000 / NX30 firmware. This repository is a fork of
`FlyFish-go/H3C-RT3000-Product-R1` (r14) **only for its Linux 5.4.164 / QSDK 11.5 kernel
and driver sources**; it builds AP and WDS-bridge firmware for three boards:

| Board | Vendor | RAM | Status |
|---|---|---|---|
| CUCC VS010 | China Unicom | 256 MiB | real-hardware FDT custom layer |
| CMCC RAX3000Q / QY | China Mobile | 256 MiB | upstream 5.4 DTS, byte-identical |
| CMCC MR3000D-CI | China Mobile | 512 MiB | 🔴 experimental, TTL serial required |

- 3 boards × 2 modes = **6 independent firmware images**; 12 download files (factory / sysupgrade per image).
- Linux **5.4.164** / QSDK 11.5 / OpenWrt 21.02 / 32-bit arm / Wi-Fi 6 AX out of the box.
- Pure layer-2 `br-lan`, four RJ45 ports, NSS/ECM offload, zram swap, single `vs010-tick` daemon.
- Three UBNT-style interfaces (portal / AP / bridge / system backend), 238 packages, 63 injected files
  applied once at first boot. No third-party app plugins are built.
- 🔴 DHCP server is permanently disabled in all modes: set your PC to static
  `172.10.10.10` / `255.255.252.0` / gateway `172.10.10.241`, then open `http://172.10.10.241/`.
- 🔴 If one RJ45 port cannot ping, try another port, then `echo 0 > /etc/vs010/lan4` to fall back.
- 🔴 Never cross-flash boards; AP and WDS are fixed per image and cannot be switched in the UI.

Full Chinese documentation: [README.md](README.md) · [VS010-定制总日志.md](VS010-定制总日志.md)
Build: Actions → `VS010-5.4 · Build 5.4 firmware` → `device=all` / `variant=both`.
Upstream fixes: only from `FlyFish-go/H3C-RT3000-Product-R1`, compare before every build.

---

## r29.65af · Build failure root-fix and full-repo preflight (Actions run `47589677325` / `f723b8415d`)

Run #6 spent 68 minutes; `meta` succeeded but **all six build jobs stopped at `Download package`** with three broken dependencies (`wget-ssl`→`libpcre`, `curl`→`libcurl`, `kmod-qca-nss-ecm-standard`→`kmod-br-netfilter`). Root cause: after switching to the direct upstream `FlyFish-go/H3C-RT3000-Product-R1 @ ec46e0e`, `make defconfig` selects dependencies automatically, but `restore-package-baseline.py` (added in 65q) reset every `CONFIG_PACKAGE_*=y` outside the 238-package baseline, deleting those dependencies too.

Fix: `restore-package-baseline.py` now preserves the unconditional `+name` dependency closure from `tmp/.packageinfo` plus `ensure-deps.sh` pins; a new `close-deps.py` only adds missing dependencies (idempotent, never exits non-zero); the root workflow calls it inline (still 23 steps); `MIGRATION-CONTRACT.json` hash synced (still 211 items); `verify.sh` gained an r29.65af section with an offline step-18 replay (rc=0), an old-logic negative case (rc=1) and anti-drift checks.

Full-repo audit against the upstream baseline: 477 blobs byte-identical, 57 sh / 38 py / 3 yml files syntax-clean, all 40 workflow `sourcebuild/...` references resolvable, manifest 63/63, 3×238 packages, contract 211, board backups 30, ART 6, zero `_交付`. Upstream confirmed `KERNEL_PATCHVER:=5.4`, `LINUX_VERSION-5.4:=-qsdk-11.5.0.5`, official luci feed.

Honest limit: file-level audit only; no real `make`, no device flash. Compile success is judged by the Actions run; long-term stability / no OOM / throughput require a 7-day soak test on hardware.

