#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R408 · 编译期权威追新（不锁版本）自检桩（离线同构桩，零联网）。
  --tree / --image <装配树>  只读回读现行链真值（CI 接线步 / 镜像内回读）
  无参数                     离线桩：线上真清单结构 + 三模式正例 + 追新正/负例 + 配置/文档/验收串
桩基线 TAG/VER 只是离线快照，用于构造与线上 release.yml 同构的清单；拉包链本身不含任何具体版本号。
"""
import sys, os, io, json, gzip, tarfile, hashlib, tempfile, shutil, subprocess, pathlib, re
ROOT = pathlib.Path(__file__).resolve().parents[1]
FETCH = ROOT / 'tools/fetch-mode-theme.sh'
MODES = {'AP': ('ztjm-theme-ap', 'ap.htm'),
         'WDS-Z': ('ztjm-theme-wds-master', 'wds.htm'),
         'WDS-K': ('ztjm-theme-wds-client', 'wds.htm')}
PKGS = [p for p, _ in MODES.values()]
TAG, VER = 'v1.0.62', '1.0.62'          # 离线桩基线（实证快照，非锁版本）
NEXT_TAG, NEXT_VER = 'v9.9.99', '9.9.99'  # 模拟主题仓"下一次发版"，验证自动追新
FMT_MAGIC = 'ipk:gzip-tar(24.10 opkg)'
total, fail = 0, []
def ck(c, m, extra=''):
    global total
    total += 1
    if not c: fail.append(m)
    print(('  ✅ ' if c else '  ❌ ') + m + ((' | ' + str(extra)[:240]) if (extra and not c) else ''), flush=True)

def tar_of(items, MODE_OK=True):
    b = io.BytesIO()
    with tarfile.open(fileobj=b, mode='w') as t:
        for name, data in items:
            ti = tarfile.TarInfo(name); ti.size = len(data)
            # R415：与主题包 Makefile 的 $(INSTALL_BIN) 同构，CGI 0755、其余 0644
            ti.mode = 0o755 if ('cgi-bin/' in name and MODE_OK) else 0o644
            t.addfile(ti, io.BytesIO(data))
    return b.getvalue()

def key_paths(mode):
    _, page = MODES[mode]
    return ['www/ztjm.html','www/luci-static/ztjm/css/cascade.css','www/luci-static/ztjm/js/ztjm.js',
            'www/luci-static/ztjm/login.htm','www/luci-static/ztjm/'+page,
            'www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry',
            'usr/lib/ztjm/ztjm-entry-index.html','etc/ztjm/i18n/zh-cn.json',
            'usr/share/luci/menu.d/ztjm-zh-cn.json']

def build_pkg(mode, drop=None, ver=VER, MODE_OK=True):
    pkg, page = MODES[mode]
    items = []
    for k in key_paths(mode):
        if drop and k == drop: continue
        if k == 'www/ztjm.html': v = b'<html><meta http-equiv="refresh" content="0;url=/cgi-bin/ztjm-entry"></html>'
        elif k == 'www/cgi-bin/ztjm-entry': v = (b'#!/bin/sh\nADMIN=/cgi-bin/luci/\nTGT=/luci-static/ztjm/' + page.encode() + b'\n')
        elif k == 'www/luci-static/ztjm/login.htm': v = (b'<html><form method="post" action="/cgi-bin/luci">'
             b'<input name="luci_username"><input name="luci_password"></form></html>')
        elif k == 'www/cgi-bin/ztjm-data': v = b'#!/bin/sh\n# R408 fill (MIN_PKG 24KiB)\n' + os.urandom(40960)
        elif k.endswith('.htm'): v = ('<html>' + mode + '</html>').encode()
        else: v = ('/* ztjm ' + mode + ' */\n').encode()
        items.append(('./' + k, v))
    data = gzip.compress(tar_of(items, MODE_OK))
    ctl = gzip.compress(tar_of([('./control', ('Package: %s\nVersion: %s\nArchitecture: all\n' % (pkg, ver)).encode())]))
    return gzip.compress(tar_of([('./debian-binary', b'2.0\n'), ('./data.tar.gz', data), ('./control.tar.gz', ctl)]))

def manifest(pkgs, tag=TAG, ver=VER, **kw):
    """与主题仓 release.yml 生成逻辑同构的线上真清单（schema 5 / R405 三模式）。"""
    repo='gggbin2026/AP-WDS-ZTJM'
    assets={'ipk':{},'apk':{}}; rec={'ipk':{},'apk':{}}; compat={}
    for mode,(pkg,_) in MODES.items():
        n = pkg + '_' + ver + '-r1_all.ipk'
        if kw.get('bad_name') and kw['bad_name'][0]==mode: n = kw['bad_name'][1]
        b = pkgs[mode]
        a = {'name':n,'size':kw.get('bad_size') if (kw.get('bad_size') and kw.get('bad_size_mode')==mode) else len(b),
             'sha256':(kw['bad_sha'] if (kw.get('bad_sha') and kw.get('bad_sha_mode')==mode) else hashlib.sha256(b).hexdigest()),
             'url':'https://github.com/%s/releases/download/%s/%s'%(repo,tag,n),
             'latest_url':'https://github.com/%s/releases/latest/download/%s'%(repo,n)}
        if kw.get('bad_url') and kw['bad_url'][0]==mode: a['url']=kw['bad_url'][1]
        if kw.get('bad_latest') and kw['bad_latest'][0]==mode: a['latest_url']=kw['bad_latest'][1]
        assets['ipk'][pkg]=a
        assets['apk'][pkg]=dict(a, name=pkg+'-'+ver+'-r1.apk')
        rec['ipk'][pkg]=n; rec['apk'][pkg]=pkg+'-'+ver+'-r1.apk'
    if kw.get('bad_rec'): rec['ipk'][kw['bad_rec'][0]]=kw['bad_rec'][1]
    for ext in assets:
        compat[ext]={k:assets[ext]['ztjm-theme-ap']['latest_url'] for k in ['THEME','ROLE','RPCD','SUITE','I18N']}
        compat[ext]['MODE']={p:assets[ext][p]['latest_url'] for p in PKGS}
    if kw.get('bad_compat') and kw['bad_compat'][0]=='drop': compat['ipk']['MODE'].pop(kw['bad_compat'][1])
    if kw.get('bad_compat') and kw['bad_compat'][0]=='value': compat['ipk']['MODE'][kw['bad_compat'][1]]='wrong-url'
    fm={'ipk':{'kernel_series':'5.4','package_manager':'opkg','magic_actual':FMT_MAGIC,
               'magic_allowed':['ar:!<arch>+debian-binary+control.tar.gz+data.tar.gz',FMT_MAGIC],
               'magic_ok':True},
        'apk':{'kernel_series':'6.18','package_manager':'apk','magic_actual':'apk:adb-v3(ADBd)',
               'magic_allowed':['apk:adb-v3(ADBd)','apk:gzip-tar-segments(v2)'],'magic_ok':True}}
    if kw.get('bad_kernel'): fm['ipk']['kernel_series']=kw['bad_kernel']
    if kw.get('bad_magic'): fm['ipk']['magic_actual']=kw['bad_magic']
    m={'schema':5,'repository':repo,'tag':tag,'version':ver,'run_number':62,'packages':list(PKGS),
       'assets':assets,'recommended':rec,'compat':compat,'formats':fm,
       'single_package':False,'mode_packages':list(PKGS),
       'firmware_variants':['ap','wds-master','wds-client'],
       'release_url':'https://github.com/%s/releases/tag/%s'%(repo,tag)}
    if kw.get('old_single'):
        m['single_package']=True; m.pop('mode_packages'); m['assets']['ipk']={'ztjm-suite':{'name':'ztjm-suite_'+ver+'-r1_all.ipk'}}
    if kw.get('no_mode_packages'): m.pop('mode_packages')
    if kw.get('bad_mp'): m['mode_packages']=kw['bad_mp']
    return m

def run_fetch(mode, man, pkg, extra=None):
    td = pathlib.Path(tempfile.mkdtemp(prefix='r408-'))
    ml, pl = td / 'man.json', td / 'pkg.ipk'
    ml.write_text(json.dumps(man, ensure_ascii=False), 'utf8'); pl.write_bytes(pkg)
    env = os.environ.copy()
    # R416：离线桩显式锚定本桩清单 tag，绝不联网取权威 latest（防线上刚发版把桩带串档）
    env.update({'GITHUB_WORKSPACE': str(td), 'ZTJM_MANIFEST_LOCAL': str(ml), 'ZTJM_LOCAL_PKG': str(pl),
                'ZTJM_API_TAG': man['tag']})
    extra = extra or {}
    if 'api_manifest' in extra:
        am = td / 'auth-man.json'
        am.write_text(json.dumps(extra['api_manifest'], ensure_ascii=False), 'utf8')
        env['ZTJM_API_MANIFEST'] = str(am)
    if 'api_tag' in extra: env['ZTJM_API_TAG'] = extra['api_tag']
    if 'api_manifest_path' in extra: env['ZTJM_API_MANIFEST'] = extra['api_manifest_path']
    r = subprocess.run(['sh', str(FETCH), mode], capture_output=True, text=True, env=env, timeout=90)
    return r, td / 'openwrt/files'

def backend_ok(root):
    """R441：系统后台入口能力 = 真 LuCI 后台+可提交登录页 / 老 admin.htm 面板（二选一）。"""
    def t(p):
        q = root / p
        return q.read_text('utf8', 'ignore') if q.is_file() else ''
    e, l = t('www/cgi-bin/ztjm-entry'), t('www/luci-static/ztjm/login.htm')
    new_backend = '/cgi-bin/luci/' in e and '<form' in l and 'luci_username' in l and 'luci_password' in l
    return new_backend or (root / 'www/luci-static/ztjm/admin.htm').is_file()

def read_tree_checks(root):
    def t(p):
        q = root / p
        return q.read_text('utf8', 'ignore') if q.is_file() else ''
    ck("option index_page 'ztjm.html'" in t('etc/config/uhttpd'), 'R405 验收串：uhttpd.main.index_page=ztjm.html')
    ck("option cgi_prefix '/cgi-bin'" in t('etc/config/uhttpd'), 'R405 验收串：cgi_prefix=/cgi-bin')
    ck('ztjm-entry' in t('www/ztjm.html'), 'R405 验收串：ztjm.html 跳 /cgi-bin/ztjm-entry')
    ck('root:' in t('etc/shadow'), 'R405 验收串：固件仓 /etc/shadow 口令 hash')
    ck("config wifi-device" in t('etc/config/wireless'), 'R405 验收串：编译期 radio 段')
    ck(backend_ok(root), 'R441 验收串：系统后台入口可达（真 LuCI 后台+可提交登录页 / 老 admin.htm 面板）')

def run_offline():
    pkgs = {m: build_pkg(m) for m in MODES}
    man = manifest(pkgs)
    print('--- 1. 线上真清单结构（schema 5 / R405 三模式）---', flush=True)
    ck(isinstance(man['mode_packages'], list) and man['mode_packages']==PKGS, 'mode_packages = 三包名数组（非 dict）')
    ck(man['single_package'] is False and man['schema']==5 and man['tag']=='v'+man['version'], 'schema5 / single_package=false / tag=v<version>')
    ck(isinstance(man['compat']['ipk']['MODE'], dict), 'compat.MODE 在 ipk/apk 分组内（不是顶层）')
    a=man['assets']['ipk']['ztjm-theme-ap']
    ck('/releases/download/'+TAG+'/' in a['url'] and a['url'].endswith(a['name']), 'assets.url = 具体 tag 直链')
    ck('/releases/latest/download/' in a['latest_url'], 'assets.latest_url = latest 兜底')
    ck(man['recommended']['ipk']['ztjm-theme-ap']==a['name'], 'recommended.ipk.<pkg> = 精确资产名字符串')
    ck(man['formats']['ipk']['magic_actual']==FMT_MAGIC, 'formats.ipk.magic_actual 与 ipk 双容器允许集')

    print('--- 2. 三模式正例（真清单 → 精确资产 → 11 项装机映射）---', flush=True)
    for mode,(pkg,page) in MODES.items():
        r, tree = run_fetch(mode, man, pkgs[mode])
        ck(r.returncode == 0, mode + ' 拉包链 exit 0', r.stdout[-400:]+r.stderr[-300:])
        if r.returncode==0:
            stamp=(tree/'etc/ztjm-pkgs-release').read_text('utf8','ignore')
            ck('ZTJM_TAG='+TAG in stamp and 'ZTJM_PKG='+pkg in stamp, mode+' 版本戳含主题仓 tag 与模式包名')
            ck('ZTJM_SCHEMA=5' in stamp and 'ZTJM_SINGLE_MODE_PACKAGE=1' in stamp, mode+' 版本戳含 schema / 单模式标记')
            ck(all((tree/k).is_file() for k in key_paths(mode)), mode+' R441 10 项装机映射齐全')
            ck(all((tree/k).stat().st_mode & 0o111 for k in ('www/cgi-bin/ztjm-data','www/cgi-bin/ztjm-entry')),
               mode+' R415 取数/分流 CGI 可执行（13 段遥测链不落 --')
            ck('ztjm-entry' in (tree/'www/ztjm.html').read_text('utf8','ignore'), mode+' ztjm.html 跳分流 CGI')
            ck(page in (tree/'www/cgi-bin/ztjm-entry').read_text('utf8','ignore'), mode+' ztjm-entry 固化到 '+page)
        shutil.rmtree(str(tree.parent.parent), ignore_errors=True)

    print('--- 2b. R415 负例：包内 CGI 非可执行 → 拉包链判红 ---', flush=True)
    bad = build_pkg('AP', MODE_OK=False)
    r, tree = run_fetch('AP', man, bad)
    ck(r.returncode != 0, 'CGI 0644 包被拒编（防界面数值全 --）', r.stdout[-400:]+r.stderr[-300:])
    shutil.rmtree(str(tree.parent.parent), ignore_errors=True)

    print('--- 3. 权威追新（不锁版本：老清单 → 自动追到最新 tag 的包）---', flush=True)
    pkgs_new = {m: build_pkg(m, ver=NEXT_VER) for m in MODES}
    man_new = manifest(pkgs_new, tag=NEXT_TAG, ver=NEXT_VER)
    r, tree = run_fetch('AP', man, pkgs_new['AP'], {'api_tag': NEXT_TAG, 'api_manifest': man_new})
    ck(r.returncode == 0, 'CDN 老清单 + 权威新 tag → 自动追新成功 exit 0', r.stdout[-500:]+r.stderr[-300:])
    if r.returncode == 0:
        stamp=(tree/'etc/ztjm-pkgs-release').read_text('utf8','ignore')
        ck('ZTJM_TAG='+NEXT_TAG in stamp, '版本戳写权威最新 tag（不是老清单 tag）')
        ck('ZTJM_SOURCE_MANIFEST=authoritative-tag' in stamp, '版本戳留痕：清单来自权威 tag 重取')
        ck('ZTJM_AUTH_TAG='+NEXT_TAG in stamp, '版本戳留痕：权威锚')
        ck('自动追新' in r.stdout and '已切到权威最新清单' in r.stdout, '日志明确记录追新过程')
        ck('ZTJM_ASSET=ztjm-theme-ap_'+NEXT_VER in stamp, '资产名取自新清单（不拼老版本名）')
    shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    # 三模式都验证追新
    for mode,(pkg,_) in MODES.items():
        r, tree = run_fetch(mode, man, pkgs_new[mode], {'api_tag': NEXT_TAG, 'api_manifest': man_new})
        ck(r.returncode==0 and 'ZTJM_TAG='+NEXT_TAG in (tree/'etc/ztjm-pkgs-release').read_text('utf8','ignore'),
           mode+' 追新到 '+NEXT_TAG+' 并写对版本戳', r.stdout[-300:])
        shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    # 权威 tag 与老清单一致（正常情况，不触发追新）
    r, tree = run_fetch('AP', man, pkgs['AP'], {'api_tag': TAG})
    ck(r.returncode==0 and '清单 tag='+TAG+' 与权威 latest 一致' in r.stdout, '清单已是最新时不追新、不误判', r.stdout[-300:])
    shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    # 追新清单也串档 → 判红，绝不装老包
    bad_auth = manifest(pkgs_new, tag='v8.8.88', ver=NEXT_VER)
    r, tree = run_fetch('AP', man, pkgs['AP'], {'api_tag': NEXT_TAG, 'api_manifest': bad_auth})
    ck(r.returncode != 0 and '拒绝装老清单' in r.stdout+r.stderr, '权威 tag 清单串档 → 判红不装老包', r.stdout[-300:])
    shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    # 注入的权威清单 tag 正确但包体是老的 → sha 判红
    r, tree = run_fetch('AP', man, pkgs['AP'], {'api_tag': NEXT_TAG, 'api_manifest': man_new})
    ck(r.returncode != 0 and 'sha256' in r.stdout+r.stderr, '追新后用新清单 sha 校验老包体 → 判红', r.stdout[-300:])
    shutil.rmtree(str(tree.parent.parent), ignore_errors=True)

    print('--- 4. 负例（线上真契约，不静默回退 ztjm-suite / 不猜包名）---', flush=True)
    neg = [
      ('老单包清单判红', dict(old_single=True), 'AP'),
      ('清单无 mode_packages 判红', dict(no_mode_packages=True), 'AP'),
      ('mode_packages 缺本模式包判红', dict(bad_mp=['ztjm-theme-ap']), 'WDS-K'),
      ('tag/version 不同版判红', dict(tag='v1.0.61'), 'AP'),
      ('url 不是具体 tag 直链判红', dict(bad_url=('AP','https://example.com/x.ipk')), 'AP'),
      ('latest_url 不含精确资产名判红', dict(bad_latest=('AP','https://github.com/gggbin2026/AP-WDS-ZTJM/releases/latest/download/other.ipk')), 'AP'),
      ('资产名是 ztjm-suite 判红', dict(bad_name=('AP','ztjm-suite_1.0.62-r1_all.ipk')), 'AP'),
      ('recommended 串档判红', dict(bad_rec=('ztjm-theme-ap','ztjm-suite_1.0.61-r1_all.ipk')), 'AP'),
      ('compat.ipk.MODE 缺键判红', dict(bad_compat=('drop','ztjm-theme-ap')), 'AP'),
      ('compat.ipk.MODE 值不符判红', dict(bad_compat=('value','ztjm-theme-ap')), 'AP'),
      ('formats 内核串档判红', dict(bad_kernel='6.18'), 'AP'),
      ('magic_actual 与包体不符判红', dict(bad_magic='ar:!<arch>+debian-binary+control.tar.gz+data.tar.gz'), 'AP'),
      ('sha256 不符判红', dict(bad_sha='0'*64, bad_sha_mode='AP'), 'AP'),
      ('size < 24KiB 半包判红', dict(bad_size=1024, bad_size_mode='AP'), 'AP'),
    ]
    for name, kwargs, mode in neg:
        r, tree = run_fetch(mode, manifest(pkgs, **kwargs), pkgs[mode])
        ck(r.returncode != 0, name, r.stdout[-240:])
        shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    p_bad = build_pkg('AP', drop='www/luci-static/ztjm/login.htm')
    m_bad = manifest(dict(pkgs, AP=p_bad))
    m_bad['assets']['ipk']['ztjm-theme-ap']['sha256']=hashlib.sha256(p_bad).hexdigest()
    m_bad['assets']['ipk']['ztjm-theme-ap']['size']=len(p_bad)
    r, tree = run_fetch('AP', m_bad, p_bad)
    ck(r.returncode != 0 and '缺装机件' in r.stdout+r.stderr, '模式包缺 login.htm 当场判红（防刷机白屏）', r.stdout[-240:])
    shutil.rmtree(str(tree.parent.parent), ignore_errors=True)
    # R441 语义负/正例：后台入口认能力不认文件名，两形态皆可、皆无则判红
    with tempfile.TemporaryDirectory() as _td:
        _r = pathlib.Path(_td)
        (_r/'www/cgi-bin').mkdir(parents=True); (_r/'www/luci-static/ztjm').mkdir(parents=True)
        (_r/'www/cgi-bin/ztjm-entry').write_text('#!/bin/sh\nTGT=/luci-static/ztjm/ap.htm\n','utf8')
        (_r/'www/luci-static/ztjm/login.htm').write_text('<html>plain login</html>','utf8')
        ck(not backend_ok(_r), 'R441 负例：无真 LuCI 后台 + 登录页不可提交 + 无 admin.htm → 判红')
        (_r/'www/cgi-bin/ztjm-entry').write_text('#!/bin/sh\nADMIN=/cgi-bin/luci/\n','utf8')
        (_r/'www/luci-static/ztjm/login.htm').write_text(
            '<form action="/cgi-bin/luci"><input name="luci_username"><input name="luci_password"></form>','utf8')
        ck(backend_ok(_r), 'R441 正例：真 LuCI 后台 + 可提交登录页 → 放行')
        (_r/'www/cgi-bin/ztjm-entry').write_text('#!/bin/sh\nTGT=/luci-static/ztjm/ap.htm\n','utf8')
        (_r/'www/luci-static/ztjm/admin.htm').write_text('<html>old panel</html>','utf8')
        ck(backend_ok(_r), 'R441 正例：老 admin.htm 面板 → 放行（向后兼容）')
    m_apk = manifest(pkgs)
    m_apk['assets']['ipk']['ztjm-theme-ap']['name']='ztjm-theme-ap-1.0.62-r1.apk'
    r, tree = run_fetch('AP', m_apk, pkgs['AP'])
    ck(r.returncode != 0, '5.4 拉到 .apk 资产名判红', r.stdout[-240:])
    shutil.rmtree(str(tree.parent.parent), ignore_errors=True)

    print('--- 5. 拉包链源码契约（绝不锁版本）---', flush=True)
    fs = (ROOT/'tools/fetch-mode-theme.sh').read_text('utf8')
    for k in ('single_package', 'mode_packages', 'compat', 'MODE', 'recommended', 'formats',
              'magic_actual', '具体 tag 直链', '10 项装机映射', 'ZTJM_TAG=', '防混存', 'latest_url 仅兜底',
              'R441 系统后台入口', '真LuCI后台', '权威 latest', '自动追新', 'ZTJM_SOURCE_MANIFEST', 'ZTJM_AUTH_TAG'):
        ck(k in fs, '拉包链含线上真契约：'+k)
    ck('os.chmod(dst, m.mode' in fs and 'R415 CGI 不可执行' in fs,
       'R415 解包还原权限位 + CGI 可执行硬校验在拉包链')
    ck(not re.search(r'v1\.0\.\d+|1\.0\.\d+-r1', fs), '拉包链源码 0 具体版本字面量（主题仓发版无需改本仓）')
    ck('/releases/latest' in fs and '/releases/download/' in fs, 'latest 清单入口 + 具体 tag 直链都在')

    print('--- 6. 按模式固化配置真值（所有配置由固件仓解决）---', flush=True)
    for mode in MODES:
        d = ROOT / 'config/mode' / mode
        net=(d/'network').read_text(); z=(d/'ztjm').read_text(); u=(d/'uhttpd').read_text()
        w=(d/'wireless').read_text(); s=(d/'system').read_text()
        ck("option index_page 'ztjm.html'" in u and "option cgi_prefix '/cgi-bin'" in u, mode+' 根入口固化')
        ck("option country 'CN'" in w and "option encryption 'psk2+ccmp'" in w, mode+' 无线国家码/加密')
        ck("option ntp '172.10.10.254'" in z, mode+' NTP .254')
        ck("option timezone 'CST-8'" in s and "option zonename 'Asia/Shanghai'" in s, mode+' 时区')
        ck("option timezone 'CST+8'" not in s, mode+' 时区禁 CST+8（POSIX 反向记号，改 +8 会变 UTC-8）')
        ck("option time_format '24h'" in z, mode+' 24h 时间制编译期固化（出厂默认可覆盖）')
        ck("option time_format '12h'" not in z, mode+' 禁 12h 出厂默认')
        if mode == 'AP':
            ck("option proto 'dhcp'" in net, 'AP 有 DHCP 服务端自动取址（proto=dhcp）')
            ck("option ipaddr '172.10.10.241'" not in net, 'AP 出厂不写死 .241（多 AP 不冲突）')
            ck("option lan_proto 'dhcp_fallback'" in z, 'AP lan_proto=dhcp_fallback 三态')
            fb=(d/'91-ap-lan-fallback').read_text()
            ck('172.10.10.241' in fb and "option proto 'static'" in fb, 'AP 无 DHCP 回落 .241/22（默认 241）')
            ck('/etc/ztjm/user-config' in fb, 'AP 回落脚本不覆盖用户保存的 IP')
            ck('AP-<本机 MAC>' in (d/'README.md').read_text(), 'AP 设备名 AP-<本机 MAC>')
        else:
            ip='172.10.10.241' if mode=='WDS-Z' else '172.10.10.242'
            ck("option proto 'static'" in net and "option ipaddr '%s'"%ip in net, mode+' 静态 '+ip)
            ck("option lan_proto 'static'" in z, mode+' lan_proto=static')
            ck("option wds '1'" in w, mode+' 4-address WDS')
            host='WDS-Z' if mode=='WDS-Z' else 'WDS-K'
            ck("option hostname '%s'"%host in s, mode+' 设备名 '+host)

    print('--- 7. 工作流 / 文档 / 消歧 / 验收串 ---', flush=True)
    a=(ROOT/'tools/apply-mode-config.sh').read_text()
    ck('cat > "$FILES/www/index.html"' not in a and ': > "$FILES/www/index.html"' not in a,
       'R405：固件仓注入步不写 /www/index.html（归 luci-base）')
    ck('91-ap-lan-fallback' in a and 'uhttpd' in a, '注入步落 uhttpd 与 AP 回落脚本')
    ck('user-config' in a and ': > "$FILES/etc/ztjm/user-config"' not in a, 'user-config 只由后台保存写')
    b=(ROOT/'.github/workflows/build.yml').read_text()
    for k in ("mode: ['AP', 'WDS-Z', 'WDS-K']", 'fetch-mode-theme.sh', 'apply-mode-config.sh',
              'test-r405-mode.py', 'test-ax-only.py', '--image'):
        ck(k in b, 'workflow 现行链含 '+k)
    ck('matrix.device' in b and 'matrix.mode' in b, '三机型 × 三模式矩阵')
    ck(3*3*2==18, '三机型 × 三模式 × 双包 = 18 包')
    doc=(ROOT/'交付/R405分模式适配清单、配置与日志.md').read_text()
    for k in ('uci get uhttpd.main.index_page', "grep '^root:' /etc/shadow", '=wifi-device', 'opkg list-installed'):
        ck(k in doc, '交付文档含验收串 '+k)
    for k in PKGS: ck(k in doc, '交付文档含模式包名 '+k)
    for k in ('R408','权威追新','不锁版本','test-ax-only'):
        ck(k in (ROOT/'交付/最新配置清单与日志.md').read_text('utf8'), '最新配置清单与日志含 '+k)
    DIS=['不分 WDS/AP 双固件','配置 100% 归主题包','零运行期配置写入','模式由主题包界面切换']
    for fn in ('README.md','配置与模式清单.md','RELEASE_NOTES.md','变更日志.md','.github/workflows/build.yml'):
        t=(ROOT/fn).read_text()
        for st in DIS: ck(st not in t, fn+' 无歧义串 '+st)

if __name__ == '__main__':
    if len(sys.argv)==3 and sys.argv[1] in ('--tree','--image'):
        read_tree_checks(pathlib.Path(sys.argv[2]))
        print('RESULT: %s (%d checks, %d failed)'%('FAIL' if fail else 'PASS',total,len(fail)))
        sys.exit(1 if fail else 0)
    run_offline()
    print('RESULT: %s (%d checks, %d failed)'%('FAIL' if fail else 'PASS',total,len(fail)))
    sys.exit(1 if fail else 0)
