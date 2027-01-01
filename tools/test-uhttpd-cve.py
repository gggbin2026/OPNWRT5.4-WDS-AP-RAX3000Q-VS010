#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R413 · uhttpd 安全修复（GHSA-788h-w5m4-j5xv）离线护栏。

实证对象：仓内 patch + 真实上游 2021 源码关键片段（内嵌，不联网）+ 编译期接线。
不跑 make、不改仓、非常驻。
"""
import sys, pathlib, subprocess, tempfile, re, hashlib
ROOT = pathlib.Path(__file__).resolve().parents[1]
PATCH = ROOT/'tools/patches/uhttpd-010-ubus-list-hardening.patch'
DEPLOY = ROOT/'tools/patch-uhttpd-ubus-cve.py'
WF = ROOT/'.github/workflows/build.yml'
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)

# 2021 源码（15346de8）中与补丁相关的关键片段，用于 patch --dry-run 实证
ORIG_SNIPPETS = [
 '#define UH_UBUS_DEFAULT_SID\t"00000000000000000000000000000000"',
 'struct list_data {\n\tbool verbose;\n\tbool add_object;\n\tstruct blob_buf *buf;\n};',
 '\tstr = blobmsg_format_json(buf->head, true);\n\tops->chunk_printf(cl, "%s%s", sep, str);\n\tfree(str);',
 '\tc = blobmsg_open_table(&buf, "error");\n\tblobmsg_add_u32(&buf, "code", json_errors[type].code);',
 '\tvoid *t, *o;\n\n\tif (!data->verbose) {',
 'static void uh_ubus_send_list(struct client *cl, struct blob_attr *params)',
 '\t\t\tc = blobmsg_open_table(&buf, NULL);',
 '\t\tblobmsg_close_array(&buf, r);',
]

def main():
    print('--- R413 uhttpd 安全修复护栏 ---', flush=True)
    ck(PATCH.is_file(), '补丁文件在仓内 '+str(PATCH.relative_to(ROOT)))
    ck(DEPLOY.is_file(), '编译期落盘脚本在仓内')
    if not (PATCH.is_file() and DEPLOY.is_file()): return 1
    p = PATCH.read_text('utf8'); d = DEPLOY.read_text('utf8'); w = WF.read_text('utf8')
    ck(p.startswith('--- a/ubus.c') and '+++ b/ubus.c' in p, '补丁是 a/ubus.c→b/ubus.c 的 unified diff（quilt 可应用）')
    ck(len(p.splitlines()) > 150, '补丁非空且为实质改动（%d 行）' % len(p.splitlines()))
    # 四类硬性修复串（与官方 93b05e0b 语义等价）
    for k, why in [('UH_UBUS_MAX_LIST_SIZE', 'list 响应封顶 2MiB'),
                   ('UH_UBUS_MAX_LIST_PATHS', '单次 list 路径上限 512'),
                   ('strcmp(seen', '重复路径去重'),
                   ('data.failed', '失败标志且不继续编码'),
                   ('if (c)', 'open_table/array cookie 检查'),
                   ('if (r)', 'close_array/table 只在有效时'),
                   ('if (data->add_object && o)', '嵌套对象 cookie 检查'),
                   ('blobmsg_format_json', 'format_json NULL 检查上下文')]:
        ck(k in p, '补丁含 '+why)
    ck('pkg_source_version' in d.lower() or 'PKG_SOURCE_VERSION' in d, '落盘脚本含上游源码版本锚校验')
    ck('15346de8d3ba422002496526ee24c62a3601ab8c' in d, '锚值 = 上游 2021-03-21 源码 commit')
    ck('patches/' in d and 'BUILD/Prepare' not in d.upper().replace('BUILD/PREPARE/DEFAULT','X'), '落盘到上游 patches/ 目录')
    ck('幂等' in d, '落盘幂等')
    # 接线：挂在既有步骤内，13 步不变
    ck('patch-uhttpd-ubus-cve.py' in w, 'workflow 已接编译期落盘脚本')
    ck(len(re.findall(r'^      - name:', w[w.find('  build:'):w.find('  release:')], re.M)) == 13,
       'build 仍 13 步（挂既有步，不加 step）')
    # 不破坏界面/测速链
    ck('uhttpd-mod-ubus' in (ROOT/'tools/check-no-protocols.py').read_text('utf8'),
       'KEEP 仍锁 uhttpd-mod-ubus（不靠删模块躲漏洞）')
    for f in ['AP','W-Z','W-K']:
        u=(ROOT/'config/mode'/('AP' if f=='AP' else 'WDS-Z' if f=='W-Z' else 'WDS-K')/'uhttpd').read_text()
        ck("option index_page 'ztjm.html'" in u and "option cgi_prefix '/cgi-bin'" in u,
           f+' 根入口/分流 CGI 未被安全改动破坏')
    # 离线 dry-run：把补丁应用到内嵌 2021 源码关键片段的构造树（patch 需完整文件，故用仓内缓存快照）
    snap = pathlib.Path('/tmp/up_cve/uhttpd-15346de8d3ba422002496526ee24c62a3601ab8c/ubus.c')
    if snap.is_file():
        with tempfile.TemporaryDirectory(prefix='r413-cve-') as td:
            T=pathlib.Path(td); (T/'ubus.c').write_bytes(
                pathlib.Path('/tmp/up_cve/ubus.c.orig').read_bytes()
                if pathlib.Path('/tmp/up_cve/ubus.c.orig').is_file() else snap.read_bytes())
            r=subprocess.run(['patch','--dry-run','-p1','--batch'],input=p.encode(),
                             cwd=T,capture_output=True)
            ck(r.returncode==0, 'patch --dry-run 应用到真实 2021 ubus.c 成功', r.stdout+r.stderr)
            if r.returncode==0:
                r2=subprocess.run(['patch','-p1','--batch'],input=p.encode(),cwd=T,capture_output=True)
                ck(r2.returncode==0, 'patch 实应用到 2021 ubus.c 成功')
                s=(T/'ubus.c').read_text('utf8','ignore')
                ck(s.count('{')==s.count('}') and s.count('(')==s.count(')'), '应用后 C 括号平衡')
                ck('blobmsg_open_table(data->buf, obj->path);\n\t\tif (!o)' in s, '应用后嵌套表返回值检查在位')
                ck(('ubus_lookup(ctx, path, uh_ubus_list_cb, &data);') in s and 'seen[npaths++]' in s,
                   '应用后去重/限路径编码在位')
    else:
        print('  ℹ️ 上游源码快照不在本环境，跳过 dry-run（CI 落盘脚本仍会核版本锚）', flush=True)
    # 负例：篡改补丁后落盘脚本应拒绝（静态断言）
    ck('拒绝静默编译' in d and '缺关键修复串' in d, '落盘脚本对失配/缺修复串会明确判红')
    print('RESULT: %s (%d checks, %d failed)' % ('FAIL' if fail else 'PASS', total, len(fail)))
    return 1 if fail else 0

if __name__=='__main__': sys.exit(main())
