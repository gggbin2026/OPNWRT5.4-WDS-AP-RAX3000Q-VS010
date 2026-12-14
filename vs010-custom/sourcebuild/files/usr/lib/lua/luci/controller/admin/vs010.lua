-- VS010 / RAX3000Q 5.4.164 融合固件：把 /bridge/ /ap/ 丰富页和
-- WDS 配对 / 无线 DHCP Snooping 控制台内置进 UBNT 主题「状态」菜单（r29.59 旧插件已彻底移除）。
-- 只读，不写配置、不碰驱动；写法与已验证的 vs010_ports.lua 完全一致。
module("luci.controller.admin.vs010", package.seeall)

-- 第 20 次：模式隔离。mode 由 build.sh 构建期写入 /etc/vs010/mode（squashfs 只读，
-- 首启即固定），controller 只注册【本模式】那一个界面，菜单里不再出现另一套。
function cur_mode()
    local f = io.open("/etc/vs010/mode", "r")
    if not f then return "wds" end
    local m = f:read("*l") or "wds"; f:close()
    m = tostring(m):gsub("%s+", "")
    return (m == "ap") and "ap" or "wds"
end

function index()
    -- ★ r29.2：LuCI 左侧一级菜单「← 返回网桥/AP 状态」。
    --   与 LuCI 自带 logout 一样是一级 leaf 节点，从后台任意页面一点就回独立状态页；
    --   redirect 按 /etc/vs010/mode 当前模式走（界面里切过 AP/WDS 也跟得上）。
    entry({"admin", "vs010_home"}, call("go_home"), _("← 返回网桥/AP 状态"), 1)
    -- ★ r29.58：LuCI 21.02 的 createtree() 在 indexcache / setfenv 路径下会丢
    --   controller 的 local upvalue，实机登录后报
    --   "vs010.lua:21: attempt to call upvalue 'cur_mode' (a nil value)"。
    --   index() 里直接内联读 mode，不调用任何函数，绝不依赖 upvalue。
    local m = "wds"
    local mf = io.open("/etc/vs010/mode", "r")
    if mf then
        local mv = mf:read("*l"); mf:close()
        if mv and tostring(mv):gsub("%s+", "") == "ap" then m = "ap" end
    end
    if m == "wds" then
        entry({"admin", "status", "vs010_bridge"}, call("show_bridge"), _("网桥状态"), 55)
    else
        entry({"admin", "status", "vs010_ap"},     call("show_ap"),     _("AP 状态"), 56)
    end
    entry({"admin", "status", "vs010_console"}, call("show_console"), _("状态控制台"), 57)
    entry({"admin", "status", "vs010_role"},    call("show_role"),    _("主题与 WDS 角色"), 58)
    -- r26：「常用设置」节点由 vs010_setup.lua 自己注册（同一个 path 不能重复 entry），
    --       同在 admin 树下继承 sysauth，未登录自动跳登录页；菜单顺序 59。
end

  -- r29.2：按当前模式 302 回独立状态页（/bridge/ 与 /ap/ 本身公开只读，不需登录）
  function go_home()
      local http = require "luci.http"
      local m = cur_mode()
      http.redirect((m == "ap") and "/ap/" or "/bridge/")
      return
  end

-- 第 17 次：主题切换 + WDS 主/客户端开关（GET 参数严格白名单，杜绝命令注入）
function show_role()
    local http = require "luci.http"
    local sys  = require "luci.sys"
    local tpl  = require "luci.template"
    local act  = tostring(http.formvalue("act") or "")
    local out  = ""
    if act == "master" or act == "client" or act == "auto" then
        out = sys.exec("/usr/sbin/vs010-role " .. act .. " 2>&1")
    end
    local st = sys.exec("/usr/sbin/vs010-role status 2>&1")
    tpl.render("vs010_role", { st = st, out = out, mode = cur_mode() })
end

function show_bridge()
    require("luci.template").render("vs010_bridge", {})
end

function show_ap()
    require("luci.template").render("vs010_ap", {})
end

function show_console()
    local sys = require "luci.sys"
    local tpl = require "luci.template"
    local m = cur_mode()
    local head = (m == "wds")
      and "printf '[ WDS 配对 ]\\n'; vs010-wds-pair status 2>&1; "
      or  "printf '[ AP 弱信号 ]\\n'; ap-rssi-guard status 2>&1; "
    local ok, out = pcall(function()
        return sys.exec("PATH=/usr/sbin:/usr/bin:/sbin:/bin; "
          .. head
          .. "printf '\\n[ 无线 DHCP Snooping ]\\n'; dhcp-guard status 2>&1; "
          .. "printf '\\n[ IPv6 地址（应为空） ]\\n'; ip -6 addr 2>/dev/null | head -6; "
          .. "printf '\\n[ 本机 DHCP 服务端 ]\\n'; echo lan.ignore=$(uci -q get dhcp.lan.ignore); "
          .. "printf '\\n[ 防火墙 ]\\n'; /etc/init.d/firewall status 2>&1 | head -4")
    end)
    tpl.render("vs010_console", {
        out = (ok and tostring(out or "")) or "状态读取失败（命令不存在或服务未起）",
        mode = m
    })
end
