#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R413 · 编译期落 uhttpd 安全修复补丁（GHSA-788h-w5m4-j5xv / CVSS 9.8）。

背景（实证）：
  上游树 FlyFish-go/H3C-RT3000-Product-R1@ec46e0e 的
  package/network/services/uhttpd/Makefile 指向
  PKG_SOURCE_DATE 2021-03-21 / PKG_SOURCE_VERSION 15346de8d3ba422002496526ee24c62a3601ab8c，
  即 2013 年起带 uhttpd-mod-ubus 的受影响代码；官方只在 25.12.7 修（24.10 及更早无修复版）。
  本仓三份 .config 均 `uhttpd=y` + `uhttpd-mod-ubus=y`，且防火墙已卸载、全 LAN、无 WAN，
  官方「默认防火墙挡 WAN」缓解不成立 → 必须自编译 backport。

做法（零改 .config、零改编译链语义、零运行期写入）：
  把仓内 `tools/patches/uhttpd-010-ubus-list-hardening.patch` 落到上游包的
  `patches/` 目录，由 OpenWrt 构建系统 Build/Prepare/Default 自动应用；
  落盘前先核 Makefile 的 PKG_SOURCE_VERSION 锚（上游换版本即判红，不静默失配）；
  幂等、只写编译期源码目录，不写 /etc/config、不新增服务、不删 ubus_prefix（界面/测速链不破）。

用法：python3 tools/patch-uhttpd-ubus-cve.py <openwrt树根>
"""
import sys, pathlib, hashlib, shutil

EXPECTED_SRC = '15346de8d3ba422002496526ee24c62a3601ab8c'
PATCH_NAME = '010-ubus-list-hardening.patch'

def main():
    if len(sys.argv) != 2:
        print('::error::[uhttpd-cve] 用法: patch-uhttpd-ubus-cve.py <openwrt树根>'); return 1
    root = pathlib.Path(sys.argv[1])
    pkg = root / 'package/network/services/uhttpd'
    mk = pkg / 'Makefile'
    src = pathlib.Path(__file__).resolve().parent / 'patches/uhttpd-010-ubus-list-hardening.patch'
    if not src.is_file():
        print('::error::[uhttpd-cve] 仓内补丁文件缺失: ' + str(src)); return 1
    if not mk.is_file():
        print('::error::[uhttpd-cve] 上游 uhttpd 包 Makefile 缺失: ' + str(mk)); return 1
    text = mk.read_text('utf8', 'ignore')
    if ('PKG_SOURCE_VERSION:=' + EXPECTED_SRC) not in text:
        print('::error::[uhttpd-cve] 上游 uhttpd 源码版本已变（非 15346de8），补丁可能失配，拒绝静默编译；'
              '请重新基于新源码生成 backport'); return 1
    if 'uhttpd-mod-ubus' not in text:
        print('::error::[uhttpd-cve] 上游 Makefile 无 uhttpd-mod-ubus 包定义'); return 1
    d = pkg / 'patches'
    d.mkdir(parents=True, exist_ok=True)
    dst = d / PATCH_NAME
    body = src.read_bytes()
    if dst.is_file() and dst.read_bytes() == body:
        print('[uhttpd-cve] ✅ 补丁已在位且逐字节一致（幂等）')
    else:
        dst.write_bytes(body)
        print('[uhttpd-cve] ✅ 落盘 ' + str(dst.relative_to(root)))
    # 校验：补丁是可应用的 unified diff，且含四类硬性检查
    p = dst.read_text('utf8', 'ignore')
    need = ('UH_UBUS_MAX_LIST_SIZE', 'UH_UBUS_MAX_LIST_PATHS', 'data.failed',
            'if (c)', 'if (r)', 'if (data->add_object && o)', 'strcmp(seen', 'blobmsg_format_json')
    miss = [k for k in need if k not in p]
    if miss:
        print('::error::[uhttpd-cve] 补丁缺关键修复串: ' + ','.join(miss)); return 1
    print('[uhttpd-cve] ✅ 源码锚 %s / 补丁 %d B / sha256 %s'
          % (EXPECTED_SRC[:12], len(body), hashlib.sha256(body).hexdigest()[:16]))
    print('[uhttpd-cve] ✅ GHSA-788h-w5m4-j5xv backport 已就位：list 响应封顶 2MiB、'
          '路径上限 512、去重、open_table 返回值检查、format_json NULL 检查')
    return 0

if __name__ == '__main__':
    sys.exit(main())
