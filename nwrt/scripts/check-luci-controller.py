#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""R55 · 防「进高级后台输密码就 500」复发。

根因（老仓 5.4 实机报错）：
    /usr/lib/lua/luci/controller/admin/vs010.lua:21:
        attempt to call upvalue 'cur_mode' (a nil value)
    dispatcher.lua:1219: in function 'createtree'

LuCI 的 createtree() 会把各 controller 的 index() 序列化进
/tmp/luci-indexcache 再反序列化执行；反序列化后的函数**不保留
模块级 local upvalue**。老仓 index() 第 21 行调了文件前面
`local function cur_mode()` → 缓存恢复后 upvalue 为 nil →
登录后台构建菜单树时直接 500。

规则：controller 的 index() 函数体内**不得引用任何模块级
local 函数 / local 变量**；只用 entry()/call()/_() 这类由
package.seeall / LuCI 全局提供的标识符。

用法（只读，不写任何文件，不进编译链）：
    python3 scripts/check-luci-controller.py <controller.lua> [...]
    python3 scripts/check-luci-controller.py --self-test
"""
import re, sys, pathlib

BUILTIN = {
    'entry', 'call', '_', 'alias', 'cbi', 'form', 'template', 'arcombine',
    'post', 'node', 'firstchild', 'ipairs', 'pairs', 'tostring', 'tonumber',
    'require', 'type', 'table', 'string', 'math', 'io', 'os', 'print',
    'error', 'pcall', 'xpcall', 'unpack', 'select', 'setmetatable',
}


def extract_fn(text, name):
    """抽出 `function name()` 到与之配对的 `end`（按 function/end 词法粗配平）。"""
    m = re.search(r'^\s*function\s+' + re.escape(name) + r'\s*\(', text, re.M)
    if not m:
        return None
    start = m.end()
    depth = 1
    pos = start
    tok = re.compile(r'\b(function|end|if|for|while|do|then|repeat|until)\b')
    # 简化：只数 function / end，配合 if-for-while 块的 end 由词法配平处理
    for mm in tok.finditer(text, start):
        w = mm.group()
        if w in ('function',):
            depth += 1
        elif w == 'end':
            depth -= 1
            if depth == 0:
                return text[start:mm.start()]
        # 注意：if/for/while 的 end 也会让 depth-1，但 function 内的 if
        # 必然同时有 end，净效果为 0，不影响外层 function 边界。
    return text[start:]


def locals_defined(text):
    """只收**模块级**（顶格）local 定义名；函数体内的 local 不是 upvalue 风险源。
    Lua controller 惯例中模块级 local 一律顶格书写，函数内的 local 有缩进。
    """
    names = set()
    for line in text.splitlines():
        if line[:1].isspace():
            continue                      # 函数体内，跳过
        m = re.match(r'^local\s+function\s+([A-Za-z_][A-Za-z0-9_]*)', line)
        if m:
            names.add(m.group(1)); continue
        m = re.match(r'^local\s+([A-Za-z_][A-Za-z0-9_]*)\s*=', line)
        if m:
            names.add(m.group(1)); continue
        m = re.match(r'^local\s+([A-Za-z_][A-Za-z0-9_]*)\s*$', line)
        if m:
            names.add(m.group(1))
    return names


def check(path):
    text = pathlib.Path(path).read_text(encoding='utf-8')
    body = extract_fn(text, 'index')
    if body is None:
        return ['index() 未找到（controller 不会被注册）']
    # 去掉注释与字符串，避免误报
    clean = re.sub(r'--\[\[.*?\]\]', '', body, flags=re.S)
    clean = re.sub(r'--[^\n]*', '', clean)
    clean = re.sub(r'"(?:[^"\\]|\\.)*"|\'(?:[^\'\\]|\\.)*\'', '""', clean)
    loc = locals_defined(text)
    ids = set(re.findall(r'\b([A-Za-z_][A-Za-z0-9_]*)\b', clean))
    risky = sorted((loc & ids) - BUILTIN)
    problems = []
    for n in risky:
        problems.append(f'index() 引用了模块级 local `{n}`：'
                        f'LuCI indexcache 反序列化后该 upvalue 为 nil（参见 vs010.lua:21）')
    return problems


SELF_BAD = '''module("luci.controller.admin.demo", package.seeall)
local function cur_mode()
    return "wds"
end
function index()
    local m = cur_mode()
    entry({"admin","demo"}, call("x"), _("Demo"), 1)
end
'''
SELF_GOOD = '''module("luci.controller.admin.demo", package.seeall)
local function helper()
    return 1
end
function index()
    entry({"admin","demo"}, call("action_x"), _("Demo"), 1)
end
function action_x()
    helper()
end
'''


def self_test():
    import tempfile
    ok = True
    with tempfile.TemporaryDirectory() as td:
        bad = pathlib.Path(td) / 'bad.lua'
        good = pathlib.Path(td) / 'good.lua'
        bad.write_text(SELF_BAD, encoding='utf-8')
        good.write_text(SELF_GOOD, encoding='utf-8')
        b = check(bad); g = check(good)
        c1 = any('cur_mode' in x for x in b)
        c2 = not g
        print(f'  {"OK  " if c1 else "FAIL"} 反例（index 调 local cur_mode）应检出：{b}')
        print(f'  {"OK  " if c2 else "FAIL"} 正例（local 只在 action 用）应放行：{g}')
        ok = c1 and c2
    return ok


def main():
    args = sys.argv[1:]
    if not args or args[0] == '--self-test':
        print('[luci-controller] 自检：')
        return 0 if self_test() else 1
    bad = 0
    for p in args:
        probs = check(p)
        if probs:
            bad += 1
            print(f'  FAIL {p}')
            for x in probs: print('       ', x)
        else:
            print(f'  OK   {p} — index() 零模块级 local upvalue 引用')
    print(f'[luci-controller] 扫描 {len(args)} 个 controller，风险 {bad} 个')
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main())
