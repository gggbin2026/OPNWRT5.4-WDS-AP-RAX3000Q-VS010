#!/usr/bin/env python3
"""r29.23：补抓 opkg 文件冲突。run 46208402675 的 package/install Error 255
   真正原因是 Collected errors / check_data_file_clashes / opkg_install_cmd，
   这些行不含 make 的 "*** Error"，旧 FATAL 正则全漏了，annotation 只剩 4 行
   make 递归报错。现在单独给 [compile opkg 冲突]，并并入 [compile 错误行] 优先段。
r29.22：编译失败诊断升级（过滤上游噪声 + 致命错误优先 + 日志尾部直出）。

r29.21 初版把 'has a dependency'/'depends on' 塞进错误正则，结果
run 46158686724 的 annotation 前 23 行全是上游 QSDK Makefile 的
  WARNING: Makefile 'package/kernel/qca/...' has a dependency on 'kmod-xxx',
  which does not exist
（非致命、每轮 make 都会重复刷），把真正的编译错误挤到末尾、还被 6000 字符
截断成半行。r29.22 改为：

  ① FATAL 正则只收真正致命行；NOISE 单独识别上游依赖警告并剔除；
  ② 连续重复行去重（同一个 error 常被多个 .c 重复打印），40 条配额留给不同错误；
  ③ 无论有没有 FATAL，额外输出 [compile 日志尾部] annotation（最后 60 行原文），
     即使失败行不匹配任何正则，也能直接看到 make 停在什么地方；
  ④ 噪声计数单独给 warning，不再冒充 error。

完整日志仍由 "Upload compile log on failure" step 留成 artifact。
注意：匿名下载 artifact 会 401 Requires authentication（仓库 owner 登录后可下）；
Annotations 是公开可读的，所以把关键现场直接放进 annotation 最稳。
"""
import pathlib
import re
import sys

FATAL = (
    r'make(\[[0-9]+\])?: \*\*\*|\bError [0-9]+|\berror:|fatal error|No rule to make'
    r'|undefined reference|collect2|missing separator|No space left on device'
    r'|Killed|Cannot allocate memory|Segmentation fault'
    r'|Package .* is missing|unsatisfied dependency|not found'
    r'|Collected errors|check_data_file_clashes|opkg_install_cmd|Cannot install package'
    r'|already provided by|wants to install file|satisfy_dependencies_for'
    r'|verify_pkg_installable|pkg_hash_fetch_best_installation_candidate'
    r'|incompatible with the architectures configured'
)
# opkg 解包阶段的冲突/依赖报错（package/install Error 255 的真正现场）
OPKG = re.compile(
    r'Collected errors|check_data_file_clashes|opkg_install_cmd|Cannot install package'
    r'|already provided by|wants to install file|satisfy_dependencies_for'
    r'|incompatible with the architectures configured'
)
# 上游 QSDK 包元数据自带的非致命警告（qca-nss-ecm / clients / drv / ssdk 的
# 条件依赖包在 ipq50xx 下不存在，每轮 make 都会刷一遍）。
NOISE = re.compile(r"^WARNING: Makefile '.*' has a dependency on '.*', which does not exist$")
# ★ r29.65ag："Package X is missing dependencies for the following libraries:"
#   的库名在紧随其后的若干行，旧版只抓到标题行 → 看不到到底缺哪个 .so。
MISSING_DEPS = re.compile(r'is missing dependencies')


def esc(s):
    return s.replace('%', '%25')


def emit(title, lines, limit=6000):
    msg = '%0A'.join(esc(l) for l in lines)[:limit]
    print(f'::error::[{title}] ' + msg)


def main():
    log = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else '/tmp/vs010-build.log')
    if not log.exists():
        print('::warning::[compile] 未找到日志 ' + str(log))
        return 0
    lines = log.read_text(errors='replace').splitlines()
    noise = [l for l in lines if NOISE.match(l)]
    fatal = [l for l in lines if re.search(FATAL, l) and not NOISE.match(l)]
    # 连续重复去重（保留不同错误）
    ded = []
    for l in fatal:
        if not ded or ded[-1] != l:
            ded.append(l)
    opkg = [l for l in lines if OPKG.search(l)]
    # 把 opkg 冲突行排在前面，别被 40 条 make 递归错误挤掉
    hits = (opkg[-12:] + ded[-28:]) if opkg else ded[-40:]
    # ★ r29.65ag：把 missing dependencies 后面列出的缺失 .so 库名带进 annotation
    ctx=[]
    for i,l in enumerate(lines):
        if MISSING_DEPS.search(l):
            for j in range(i+1,min(len(lines),i+14)):
                if not lines[j].strip(): break
                ctx.append(lines[j])
    if ctx: hits = ctx[-12:] + hits[:40]
    if not hits:
        hits = ['[未捕获到致命错误行] 以下为日志最后 60 行原文：'] + lines[-60:]
    emit('compile 错误行', hits)
    if opkg:
        emit('compile opkg 冲突', opkg[-20:])
    emit('compile 日志尾部', lines[-60:])
    if noise:
        print(f'::warning::[compile] 过滤 {len(noise)} 条上游 Makefile 依赖警告（非致命，QSDK 包元数据自带）')
    return 0


if __name__ == '__main__':
    sys.exit(main())
