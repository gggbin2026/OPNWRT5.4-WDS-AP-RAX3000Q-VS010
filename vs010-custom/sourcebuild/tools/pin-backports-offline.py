#!/usr/bin/env python3
# r29.65ak · 让 ipq50xx 的 mac80211 只用仓库固化的最终 backports 包（零外网）
#
# 直系上游 R1@ec46e0e / package/kernel/mac80211/Makefile（ipq50xx 分支）：
#   L506-514  define Download/backports-source + $(eval $(call Download,backports-source))
#   L520-528  define Download/ath-kernel      + $(eval $(call Download,ath-kernel))
#   L530-531  $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(BACKPORTS_SOURCE_SOURCE)
#             $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(ATH_KERNEL_SOURCE)
# 后两行是【致命依赖声明】：即使 dl/ 里已有最终产物 PKG_SOURCE，GNU make
# 仍会先去构建两个 prerequisite → Download 规则触发外网 git clone / curl。
# run 47646448614 就是 backports-source-v5.12.19-1.tar.xz 返回 404 → Error 128。
#
# 本脚本：仅当【仓库固化槽的最终包已就位 dl/】时，把上述 2 个 eval + 2 行依赖
# 声明注释掉（Makefile 行注释），保留全部变量定义与 generate-backports 方法体。
# 于是 make 直接采用 dl/ 里那份 2813 条目、顶层目录正确的最终包，彻底不联网。
#
# 护栏：4 个锚点必须全部命中才整体修改；缺任一 → notice 跳过、原文一字不动、
#       永远 exit 0。已 pin 过 → 幂等直接返回。原始文件留 .vs010-orig 备份可审计。
import sys, pathlib, shutil

FINAL = 'backports-20210222-5.4-qsdk-11.5.0.5.tar.xz'
ANCHORS = [
    '  $(eval $(call Download,backports-source))',
    '  $(eval $(call Download,ath-kernel))',
    '  $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(BACKPORTS_SOURCE_SOURCE)',
    '  $(DL_DIR)/$(PKG_SOURCE): $(DL_DIR)/$(ATH_KERNEL_SOURCE)',
]
MARK = '# r29.65ak pinned offline: '

def notice(m): print('::notice::[pin-backports] ' + m)
def warn(m):   print('::warning::[pin-backports] ' + m)

def main():
    root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '.')
    mk = root / 'package/kernel/mac80211/Makefile'
    if not mk.is_file():
        warn('未找到 %s（非 ipq50xx 源码树？）跳过' % mk); return 0
    # ★ 守卫：仓库固化包没进 dl/ 就绝不改上游 Makefile，避免把编译链弄坏
    if not (root / 'dl' / FINAL).is_file():
        notice('dl/ 里没有仓库固化的最终包 %s，保持上游原链不变（由 stage-dl / prefetch 兜底）' % FINAL)
        return 0
    t = mk.read_text(errors='replace')
    if MARK in t:
        notice('已 pin 过，幂等跳过'); return 0
    missing = [a for a in ANCHORS if t.count(a) != 1]
    if missing:
        warn('上游 Makefile 上下文与 ec46e0e 不符（缺 %d 个锚点），整体跳过、原文不动' % len(missing))
        return 0
    orig = mk.with_suffix(mk.suffix + '.vs010-orig')
    if not orig.is_file():
        shutil.copy2(mk, orig)
    for a in ANCHORS:
        t = t.replace(a, '  ' + MARK + a.strip(), 1)
    mk.write_text(t)
    notice('✅ 已切断 2 个 Download eval + 2 行依赖声明；make 直接使用 dl/%s（零外网）' % FINAL)
    return 0

if __name__ == '__main__':
    try:
        sys.exit(main())
    except Exception as e:
        warn('异常已吞掉，保持上游原样：%s' % str(e)[:160]); sys.exit(0)
