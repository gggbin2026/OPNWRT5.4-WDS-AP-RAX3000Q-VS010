-- R69 · 仿 UBNT 主题内嵌：全站只一个 LuCI 入口，无独立页 / 无单独登录界面
--   界面按 profile 由 files.$P 覆盖（WDS 版 / AP 版零交叉），本控制器与写入端点
--   是共用底座，不是「另一模式的界面」；AP 固件里 action_role 会因只读 profile 拒绝。
-- R67 · 分固件（profile = wds | ap，只读）/ 配置写入 / WDS 主客切换
-- 全部挂在 admin 树下继承 root.sysauth；未登录由 dispatcher 302 到登录页。
-- 🔴 零裸 CGI 写入端点、零 eval、零 shell 参数拼接：
--    save 只做「字段白名单 + 值校验 + 原子写 /etc/vs010/user.cfg」，
--    再调用无参数的 /usr/sbin/vs010-apply-config 应用。
-- 若所选基线已 ucode 化、未编 luci-compat，本控制器不 dispatch（页面 404）：
--    状态页给 TTYD/SSH 的 nwrt-apply-mode / nwrt-apply-config 兜底，不假装能点。
module("luci.controller.admin.vs010", package.seeall)

local WHITELIST = {
    "role","peer_ssid","peer_bssid","peer_key","ssid5","key5","ssid2","key2",
    "ch5g","htmode","ch24g","ht24","txpower","wmm","mu_mimo","rssi_thr","rssi_timeout",
    "ip","mask","lan_proto","hostname","stp","ntp","theme"
}
local LIMITS = {
    role=function(v) return v=="master" or v=="client" end,
    htmode=function(v) return v=="HE160" or v=="HE80" or v=="HE40" or v=="HE20" end,  -- R110 放宽 HE20（扫码跟随）
    ht24=function(v) return v=="HE40" or v=="HE20" end,
    ch5g=function(v) return v=="auto" or (tonumber(v) and tonumber(v)>=36 and tonumber(v)<=165) end,
    ch24g=function(v) return v=="auto" or (tonumber(v) and tonumber(v)>=1 and tonumber(v)<=13) end,
    -- R98: 1..33 dBm range (user asked 28); real EIRP limited by BDF/regulatory
    txpower=function(v) local x=tonumber(v); return v=="auto" or (x and x>=1 and x<=33) end,
    wmm=function(v) return v=="0" or v=="1" end,
    mu_mimo=function(v) return v=="0" or v=="1" end,
    rssi_thr=function(v) local x=tonumber(v); return x~=nil and x>=-100 and x<=-30 end,
    rssi_timeout=function(v) local x=tonumber(v); return x~=nil and x>=1 and x<=60 end,
    stp=function(v) return v=="0" or v=="1" end,
    lan_proto=function(v) return v=="dhcp" or v=="static" end,
    ip=function(v) return v:match("^%d+%.%d+%.%d+%.%d+$")~=nil end,
    mask=function(v) return v:match("^%d+%.%d+%.%d+%.%d+$")~=nil end,
    ntp=function(v) return v:match("^[%d%.]+$")~=nil end,
    hostname=function(v) return #v<=63 and v:match("^[%w%-]+$")~=nil end,
    theme=function(v) return v=="ubnt" or v=="bootstrap" end
}
local ACTS = {
    health="/usr/sbin/health-fix", wifi="/usr/sbin/wifi-fullspeed",
    oem="/usr/sbin/oem-stack-check", l2="/etc/init.d/l2-guard status",
    logs="/usr/sbin/vs010-logs", rf="/usr/sbin/vs010-rf-check"
}

function index()
    -- R91 · 概览回归：老仓 /ubnt/ 概览页搬进 admin 树，与常用设置 / 运行状态互访。
    --   仍是全站唯一入口 /cgi-bin/luci/、一套登录；未登录由 dispatcher 302。
    entry({"admin","nwrt","overview"}, call("action_overview_page"), _("概览"), 81)
    entry({"admin","nwrt"}, call("action_setup_page"), _("常用设置"), 80)
    entry({"admin","nwrt","status"}, call("action_status_page"), _("运行状态"), 79)
    entry({"admin","nwrt","role"}, call("action_role"), nil, nil)
    entry({"admin","nwrt","setup"}, call("action_setup"), nil, nil)
    entry({"admin","nwrt","probe"}, call("action_probe"), nil, nil)
    entry({"admin","nwrt","save"}, call("action_save"), nil, nil)
    entry({"admin","nwrt","scan"}, call("action_scan"), nil, nil)
    entry({"admin","nwrt","act"}, call("action_act"), nil, nil)
    entry({"admin","nwrt","traffic"}, call("action_traffic"), nil, nil)
end

-- R91 · 概览视图（原 5.4 老仓 /ubnt/ 独立概览页 → LuCI 视图，套同一套 UBNT 主题）
--   只读：整页一次 nwrt-status-snapshot + io.open 读 user.cfg / carrier，零写入、零常驻。
function action_overview_page()
    luci.template.render("admin_vs010/overview", {})
end

-- R69：运行状态视图（原独立运行界面的状态卡，搬进 admin 树，自动套 UBNT 主题）
function action_status_page()
    luci.template.render("admin_vs010/status", {})
end

-- R77 · 只读流量采样：只跑一次轻量快照，输出 ts/rx/tx 三行。
--   admin 树继承 root.sysauth；不接收任何参数、不写配置、不新增常驻。
function action_traffic()
    local http = require "luci.http"
    http.prepare_content("text/plain; charset=utf-8")
    local sys = require "luci.sys"
    http.write(sys.exec("/usr/sbin/vs010-status-snapshot --traffic 2>/dev/null"))
end

function action_probe()
    local http = require "luci.http"
    http.prepare_content("application/json")
    http.write('{"ok":1,"msg":"LuCI 会话有效"}')
end

local function current_cfg()
    local t = {}
    local f = io.open("/etc/vs010/user.cfg","r")
    if f then
        for line in f:lines() do
            local k,v = line:match("^([%w_]+)=(.-)$")
            if k then t[k]=v end
        end
        f:close()
    end
    return t
end

function action_save()
    local http = require "luci.http"
    http.prepare_content("text/plain")
    -- admin 树已继承 sysauth；这里再核实一次会话（老仓 r26 口径）。
    -- 不同 LuCI 版本 context.authsession 字段名不一致：只有明确为 false 才拒绝，
    -- 字段不存在时交给 dispatcher 自己的 sysauth，绝不把保存永久锁死。
    local dsp2 = require "luci.dispatcher"
    local ctx = dsp2.context
    if ctx and ctx.authsession == false then
        http.status(403,"Forbidden")
        http.write("FAILED: 未登录（403）")
        return
    end
    local cfg = current_cfg()
    local bad = {}
    for _,k in ipairs(WHITELIST) do
        local v = http.formvalue(k)
        if v ~= nil then
            local fn = LIMITS[k]
            if fn and not fn(v) then
                table.insert(bad, k)
            elseif fn then
                cfg[k] = v
            else
                -- 字符串字段：只允许可打印字符，禁止换行（避免注入 cfg 文件结构）
                if v:find("[\r\n]") then table.insert(bad,k)
                else cfg[k] = v end
            end
        end
    end
    if #bad > 0 then
        http.status(400,"Bad Request")
        http.write("FAILED: 非法字段 " .. table.concat(bad,","))
        return
    end
    -- R77：本机 DHCP 服务端已从界面 / user.cfg / 白名单彻底删除，无开关可开；
    --       R137 起 AP 出厂 lan_proto=static；切 dhcp 是可选 udhcpc 客户端能力。
    local pf = io.open("/etc/vs010/profile","r")
    local profile = "wds"
    if pf then profile = pf:read("*l") or "wds"; pf:close() end
    if profile ~= "ap" then cfg.lan_proto = "static" end
    cfg.mode = nil   -- 绝不允许 HTTP 提交写回 mode
    -- 原子写：先写临时文件再 rename，权限 600
    local tmp = "/etc/vs010/.user.cfg.tmp"
    local f = io.open(tmp,"w")
    if not f then http.write("FAILED: 无法写 /etc/vs010/user.cfg"); return end
    f:write("# R69 · 6.18NSS 用户配置（由 LuCI admin/save 写入，权限 600）\n")
    for _,k in ipairs(WHITELIST) do
        local v = cfg[k] or ""
        f:write(k .. "=" .. v .. "\n")
    end
    f:close()
    os.rename(tmp, "/etc/vs010/user.cfg")
    -- 🔴 r29：role 开关切到 client 时前端会把 ip 输入框联动成 .242 并随表单提交，
    --    这里照常写覆盖文件；nwrt-apply-config 也会在 role 变化时兜底同步。
    --    用户手改成自定义地址（非 .241/.242）时前端不联动，覆盖文件保持原值，
    --    优先级最高，任何 role 切换都不会改回。
    -- 🔴 面板显式改了「管理 IP / 子网掩码」才同步写覆盖文件，用户改过就持久化。
    --    必须用 http.formvalue 判断「本次是否提交」，不能用 cfg["ip"]：
    --    cfg 会合并旧值，若每次保存都写，会把用户串口手写的 .243 悄悄覆盖回 .241。
    --    开机脚本 bridge-netfix / nwrt-apply-config 只读取、绝不删改这两个文件。
    local ip_form   = http.formvalue("ip")
    local mask_form = http.formvalue("mask")
    local function sync_override(path, v)
        if v ~= nil and v ~= "" then
            local o = io.open(path,"w")
            if o then o:write(v .. "\n"); o:close() end
        end
    end
    sync_override("/etc/vs010/ipaddr",  ip_form)
    sync_override("/etc/vs010/netmask", mask_form)
    os.execute("chmod 600 /etc/vs010/user.cfg /etc/vs010/ipaddr /etc/vs010/netmask 2>/dev/null")
    local sys = require "luci.sys"
    local out = sys.exec("/usr/sbin/vs010-apply-config 2>&1")
    http.write(out ~= "" and out or "OK 已保存")
end

function action_scan()
    local http = require "luci.http"
    http.prepare_content("application/json; charset=utf-8")
    local sys = require "luci.sys"
    local out = sys.exec("/usr/sbin/vs010-scan 2>/dev/null")
    -- 只回显只读扫描结果；不接收任何 HTTP 参数、不写配置（密码必须用户手填后 /save）
    http.write(out ~= "" and out or '{"ok":0,"msg":"扫描无输出","aps":[]}')
end

function action_act()
    local http = require "luci.http"
    http.prepare_content("text/plain")
    local a = http.formvalue("act") or ""
    local cmd = ACTS[a]                       -- 固定命令枚举，零参数拼接
    if not cmd then http.status(400,"Bad Request"); http.write("FAILED: 未知动作"); return end
    local sys = require "luci.sys"
    http.write(sys.exec(cmd .. " 2>&1"))
end

local function read_profile()
    local f = io.open("/etc/vs010/profile","r")
    local p = "wds"
    if f then p = f:read("*l") or "wds"; f:close() end
    if p ~= "ap" then p = "wds" end
    return p
end

function action_setup_page()
    local http = require "luci.http"
    local profile = read_profile()
    local cfg = current_cfg()
    luci.template.render("admin_vs010/setup", {
        profile = profile, role = cfg.role or "master",
        cfg = cfg, ok = http.formvalue("ok")
    })
end

-- R67 · 只保留 WDS 主 / 客切换（固定枚举，零参数拼接）
function action_role()
    local http = require "luci.http"
    local dsp  = require "luci.dispatcher"
    local r = http.formvalue("role")
    if r ~= "master" and r ~= "client" then
        http.status(400,"Bad Request"); http.write("FAILED: 非法角色"); return
    end
    if read_profile() ~= "wds" then
        http.status(403,"Forbidden"); http.write("FAILED: AP 固件没有 WDS 主客角色"); return
    end
    local cfg = current_cfg()
    cfg.role = r
    local tmp = "/etc/vs010/.user.cfg.tmp"
    local f = io.open(tmp,"w")
    if not f then http.write("FAILED: 无法写 user.cfg"); return end
    f:write("# R67 · 6.18NSS 用户配置（由运行界面 / 系统界面写入，权限 600）\n")
    for _,k in ipairs(WHITELIST) do
        local v = cfg[k] or ""
        f:write(k .. "=" .. v .. "\n")
    end
    f:close()
    os.rename(tmp, "/etc/vs010/user.cfg")
    os.execute("chmod 600 /etc/vs010/user.cfg 2>/dev/null")
    local sys = require "luci.sys"
    sys.exec("/usr/sbin/vs010-apply-config 2>&1")
    http.redirect(dsp.build_url("admin","nwrt") .. "?ok=1")
end

function action_setup()
    -- R69：旧「返回独立运行界面」残页已废；统一回到 admin 树的常用设置页
    local http = require "luci.http"
    local dsp  = require "luci.dispatcher"
    http.redirect(dsp.build_url("admin","nwrt"))
end
