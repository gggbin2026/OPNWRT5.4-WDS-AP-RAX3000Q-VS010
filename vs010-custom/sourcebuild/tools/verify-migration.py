#!/usr/bin/env python3
# VS010-5.4 r29.65aa · 迁移完整性离线校验（只读、不联网、不改任何文件）
# 用法：python3 vs010-custom/sourcebuild/tools/verify-migration.py --check   （默认）
#       python3 vs010-custom/sourcebuild/tools/verify-migration.py --report  （只列分组统计）
import pathlib,hashlib,json,sys,argparse,re,collections
D=pathlib.Path(__file__).resolve().parent.parent
R=D.parents[1]
C=json.loads((D/'MIGRATION-CONTRACT.json').read_text(encoding='utf-8'))
def sha(b): return hashlib.sha256(b).hexdigest()
def structural():
    SB='vs010-custom/sourcebuild/'
    out=[]
    def ck(cond,msg): out.append((bool(cond),msg))
    # ① manifest 63 ↔ files 实体
    man=[l.strip() for l in (D/'files.manifest').read_text().splitlines() if l.strip() and not l.startswith('#')]
    files=[p for p in (D/'files').rglob('*') if p.is_file()]
    ck(len(man)==62,'files.manifest = 62 项（实际 %d）'%len(man))
    ck(len(files)==62,'files/ 实体 = 62 个（实际 %d）'%len(files))
    ck(all((D/'files'/m).is_file() for m in man),'manifest 62 项全部有实体')
    # ② 三份 .config 238 包 + 7 必备 + autocore 关
    NEED=['dropbear','ttyd','luci-app-ttyd','ethtool','swconfig','kmod-ath11k','kmod-qca-nss-dp']
    for n in ['.config.vs010','.config.rax3000q','.config.3000d-ci']:
        s=(D/n).read_text(errors='replace'); lines=s.splitlines()
        ys=re.findall(r'^CONFIG_PACKAGE_([\w.\-]+)=y$',s,re.M)
        ck(len(ys)==238,n+' = 238 包（实际 %d）'%len(ys))
        ck(all(('CONFIG_PACKAGE_%s=y'%k) in lines for k in NEED),n+' 7 个 diy-part2 必备包齐')
        ck('# CONFIG_PACKAGE_autocore-arm is not set' in lines,n+' autocore-arm 已关')
    # ③ Argon 主题素材
    vm=json.loads((D/'vendor/argon-2.4.3/MANIFEST.json').read_text())
    ck(len(vm['files'])==52,'argon MANIFEST = 52 项（50 必需 + 2 可选展示图）')
    ck(vm['ref']=='v2.4.3','argon 锁定 v2.4.3')
    # ④ 三套界面 + LuCI 视图（r29.65ct：独立仿 UBNT 概览页已删，高级后台=UBNT 界面）
    ck(not (D/'files/www/ubnt').exists(),'独立仿 UBNT 界面已删除（与高级后台合一）')
    for n in ['www/ap/index.html','www/bridge/index.html','www/index.html',
              'www/cgi-bin/vs010','www/cgi-bin/bridge','www/cgi-bin/apstatus','www/cgi-bin/vs010-links',
              'usr/lib/lua/luci/view/sysauth.htm','www/luci-static/vs010-ubnt/css/cascade.css']:
        ck((D/'files'/n).is_file(),'界面/主题实体 '+n)
    # ⑤ 主题启用链
    lf=(D/'files/etc/init.d/vs010-luci-fix').read_text()
    ck('luci.themes.UBNT=/luci-static/vs010-ubnt' in lf and 'mediaurlbase=/luci-static/vs010-ubnt' in lf,'S18 注册并启用 UBNT 主题')
    md=(D/'files/etc/init.d/vs010-mode').read_text()
    ck('/luci-static/vs010-ubnt' in md and 'header.htm' in md,'S99 主题白名单 + 模板检查')
    ac=(D/'files/usr/sbin/vs010-apply-config').read_text()
    ck('theme.chosen' in ac,'面板保存显式主题标记')
    vt=(D/'variant/variant-tune.py').read_text()
    ck('themes/vs010-ubnt/sysauth.htm' in vt,'登录卡片内嵌进 UBNT 主题')
    # ⑥ workflow 结构
    wf=(R/'.github/workflows/vs010-build.yml').read_text()
    ck(wf[wf.index('  build:'):wf.index('  publish:')].count('- name:')==23,'build 23 step')
    for k in ['Load UBNT theme assets','Assemble files','PYREWRITE','variant-tune.py',
              'Bridge vs010-custom to build root','Compare with upstream before build',
              "default: 'ported-3000d-5.4'",'${{ steps.notes.outputs.table }}']:
        ck(k in wf,'workflow 含 '+k)
    # ⑦ 模式裁剪与运行期设置
    for n,k in [('variant/ap.exclude','www/bridge/index.html'),('variant/wds.exclude','www/ap/index.html')]:
        ck(k in (D/n).read_text(),n+' 裁剪规则在位')
    tick=(D/'files/usr/sbin/vs010-tick').read_text()
    ck('ebtables -C FORWARD' in tick and 'wlan_bridge_heal' in tick,'tick 四口自愈 / DHCP 阻断')
    # ⑧ 非文件类提示（只打印，不判红）
    return out
def main():
    a=argparse.ArgumentParser(); a.add_argument('--check',action='store_true'); a.add_argument('--report',action='store_true')
    x=a.parse_args()
    cnt=collections.Counter(i['group'] for i in C['items'])
    print('[迁移契约] %s · 锁定 %d 项业务资产'%(C['version'],len(C['items'])))
    for g in ['config','ui','theme','settings','tools']:
        print('  %-10s %4d 项'%(g,cnt[g]))
    if x.report:
        print('[迁移契约] --report 只列统计，未做逐项校验'); return 0
    bad=[]
    for i in C['items']:
        p=R/i['path']
        if not p.is_file(): bad.append(i['path']+' 缺失'); continue
        b=p.read_bytes()
        if len(b)!=i['bytes']: bad.append('%s 大小 %d≠%d'%(i['path'],len(b),i['bytes'])); continue
        if sha(b)!=i['sha256']: bad.append(i['path']+' sha256 不符')
    for a_ in C['asserts']:
        p=R/a_['path']
        if not p.is_file(): bad.append(a_['path']+' 缺失'); continue
        s=p.read_text(errors='replace')
        for k in a_['contains']:
            if k not in s: bad.append('%s 缺关键开关 %r'%(a_['path'],k))
    for ok,msg in structural():
        if not ok: bad.append('结构：'+msg)
    if bad:
        print('[迁移契约] ❌ %d 项异常：'%len(bad))
        for b in bad[:30]: print('   ✗',b)
        if len(bad)>30: print('   ... 其余 %d 项'%(len(bad)-30))
        return 1
    print('[迁移契约] ✅ %d 项业务资产逐字节一致 / %d 组关键开关 / 8 组结构断言 全通过'%(
          len(C['items']),len(C['asserts'])))
    print('[迁移契约] 🔴 以下非文件类设置不能由仓库文件恢复，清空仓库后须手动核对：')
    for s in C['not_recoverable_by_files']: print('   -',s)
    return 0
if __name__=='__main__': sys.exit(main())
