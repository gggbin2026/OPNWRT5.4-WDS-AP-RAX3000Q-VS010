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



## r29.65ag · curl 条件依赖根治（上游逐行取证，不砍功能）

Actions run `47600117510`（head `c0f753e0`）的 `cmcc_mr3000d-ci / ap` 在 step20
`Compile the firmware` 跑了 27 分钟后报 `Package libcurl is missing dependencies`。

按直系上游 `feeds.conf.default` 锁定的 `packages@48242ee` 逐行核对：

- `net/curl/Makefile` L94-96：`+LIBCURL_NGHTTP2:libnghttp2`（带冒号的条件依赖）
- `net/curl/Config.in`：`config LIBCURL_NGHTTP2 / default y`

而咱三份 `.config.*` 冻结的是 `# CONFIG_PACKAGE_libnghttp2 is not set`。
`make defconfig` 按上游默认打开 HTTP/2 并把 `libnghttp2` 拉成 `=y`，但
`restore-package-baseline.py` / `close-deps.py` / `check-package-deps.py` 三个工具
当时都有同一行 `':' in t: continue`，把条件依赖整条跳过 → `libnghttp2` 被当成
「上游冗余 1 包」复位 → curl 链接了 `libnghttp2.so.14` 却没编入该包 → pack 阶段拒打包。

**修复**：三个工具统一 `dep_tokens()`，按 `.config` 里 `CONFIG_<COND>` 的实际值展开
`+COND:name` / `+@COND:name` / `+!COND:name`，并兼容 `.packageinfo` 的裸包名写法；
`compile-error-annotation.py` 把 `is missing dependencies` 后面列出的缺失库名带进 annotation。
取证留档：`vs010-custom/reference/upstream/curl-deps/上游curl条件依赖取证.md`。

🔴 **功能一个没砍**：238 包基线、三份 `.config.*`、FROZEN54 12 项、63 项 manifest、
三套仿 UBNT 界面与主题、出厂 AX、默认 `ported-3000d-5.4` 全一字未动；
curl 的 HTTP/2 是**保留**（把 libnghttp2 正确编进去），不是关掉 NGHTTP2 换编译通过。

编译前上游比对：`FlyFish-go/H3C-RT3000-Product-R1/main = ec46e0e179bc… = REPO_REF`，
0 条新提交。沙盒未跑真实 `make`、未实机刷入；编译成功以 Actions run 为准。
刷机照旧：PC 静态 `172.10.10.10` / `255.255.252.0` / 网关 `172.10.10.241`；
某口 ping 不通先换口、再 `echo 0 > /etc/vs010/lan4` 回退。
