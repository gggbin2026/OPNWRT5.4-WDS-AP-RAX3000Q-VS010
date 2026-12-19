#!/usr/bin/env python3
"""VS010-5.4 r29.65p · 每次编译记录直系上游最新修复（只读报告，绝不判红）。

用 `git ls-remote` 看 R1/main 的 HEAD 是否比锁定的 REPO_REF 新；能联网就
把最近提交列进报告，不能联网就只写锁定版本说明。永远 exit 0。
"""
import subprocess, pathlib, sys, datetime
REF='ec46e0e179bc1f8577c77cf311365f46aabe810f'
URL='https://github.com/FlyFish-go/H3C-RT3000-Product-R1'
out=pathlib.Path(sys.argv[1] if len(sys.argv)>1 else 'VS010-5.4-上游修复清单.md')
lines=['# VS010-5.4 · 直系上游修复跟踪','',
 f'> 唯一来源：`{URL}` · **Linux 5.4.164 / QSDK 11.5 / 32-bit arm**',
 f'> 本轮编译锁定 commit：`{REF}`（r14）','',
 '## 规矩（r29.65p 起）','',
 '- 编译源码、内核/驱动修复 **只从该上游拉取**，锁 commit 保证可复现；',
 '- 🔴 不从 6.x / 25.12 / 第三方仓库直接 cp 补丁或板级文件进 `patches/` 根目录；',
 '- VS010 / 3000D-CI 是上游树未覆盖的定制层：DTS 用实机 FDT / 上游系字段字典，',
 '  BDF 用本机 ART 或经核验的同源 BDF，标红为「需实机确证」，不假装上游有；',
 '- 上游树已自带的修复 → `upstream-first.py --dedup` 自动跳过注入，绝不重复落位。','',
 '## 上游 r14 已自带、本轮编译天然进固件的同线修复','',
 '| # | 文件 | 修什么 |','|---|---|---|',
 '|1|717-net-ip_tunnel-check-input-device-before-vxlan-test.patch|UDP 隧道自发包内核 panic|',
 '|2|627-ath11k-nss-skip-deinit-of-torn-down-pdev.patch|Q6 恢复失败后 NSS 拆链整机 panic|',
 '|3|216-ath11k-dont-enable-bss-color-collision...patch|HE BSS color 非发射 BSS 不启用|',
 '|4|431-mtd-h3c-honor-uboot-nand-handoff.patch|U-Boot 识别的 NAND spare/ECC|',
 '|5|430-mtd-hwd-accept-ecc4-spare64-nands.patch|ECC4/spare64 NAND 白名单|',
 '|6|371-ap_sta_update_follow_uplink_width.patch|中继 AP 跟随上行时保住频宽|',
 '|7|100-wireless-do-not-force-ap-isolation.patch|同 AP 客户端互通|',
 '|8|100-nl80211-scan-on-ap-interface.patch|AP 接口可发起扫描|','']
try:
    r=subprocess.run(['git','ls-remote',URL,'refs/heads/main'],capture_output=True,text=True,timeout=25)
    head=r.stdout.split()[0] if r.returncode==0 and r.stdout.strip() else ''
    if head:
        lines += ['## 上游 main 现状','',f'- 远端 main HEAD：`{head}`',
                  ('- ✅ 与锁定 commit 一致，无新增修复' if head==REF else
                   '- 🟡 上游已有新提交 → 下一轮核验后升 `REPO_REF`，不滚动分支编译'),'']
    else: lines += ['## 上游 main 现状','','- ℹ runner 无法联网查询，按锁定 commit 编译（可复现）','']
except Exception as e:
    lines += ['## 上游 main 现状','',f'- ℹ 查询失败（{type(e).__name__}），按锁定 commit 编译','']
lines += ['> 生成时间：'+datetime.datetime.now().strftime('%Y-%m-%d %H:%M:%S')+' · 本报告不参与编译、不进固件','']
out.write_text('\n'.join(lines))
print(f'[upstream] 修复清单已写 {out}')
sys.exit(0)
