-- VS010 / RAX3000Q 5.4.164 融合固件：在 Argon 主题里加「网口状态」页。
-- r29.65bw：固定显示 4 个实际 RJ45 口（含未连接），不列桥 / 无线虚拟口。
-- 只读，不写配置、不碰驱动。官方 netdev 不上报速率时由 portstat 去交换芯片
-- 读 PHY 实测值；本页只是把结果读出来显示，绝不假装 1000M。
module("luci.controller.admin.vs010_ports", package.seeall)

function index()
    entry({"admin", "status", "vs010_ports"}, call("show"), _("网口状态"), 90)
end

local function cur_mode()
    local f = io.open("/etc/vs010/mode", "r")
    if not f then return "wds" end
    local m = f:read("*l") or "wds"; f:close()
    return (tostring(m):gsub("%s+", "") == "ap") and "ap" or "wds"
end

function show()
    local sys = require "luci.sys"
    local tpl = require "luci.template"
    local rows = {}
    local ok, raw = pcall(function()
        return sys.exec("/usr/sbin/portstat --rows-all 2>/dev/null")
    end)
    if ok and raw then
        for line in tostring(raw):gmatch("[^\r\n]+") do
            local p = {}
            for seg in line:gmatch("[^|]+") do p[#p + 1] = seg end
            if #p >= 6 then rows[#rows + 1] = p end
        end
    end
    tpl.render("vs010_ports", { rows = rows, mode = cur_mode() })
end
