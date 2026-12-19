-- ZTJM 界面入口：把静态页挂到 LuCI 菜单（只读展示，不冲突原页面）
module("luci.controller.ztjm", package.seeall)
function index()
	local page = node("ztjm")
	page.target = firstchild(); page.title = "ZTJM"; page.order = 90
	entry({"ztjm", "ap"}, template("ztjm/ap"),    "AP 接入点", 10)
	entry({"ztjm", "wds"}, template("ztjm/wds"),  "WDS 网桥",  20)
	entry({"ztjm", "admin"}, template("ztjm/admin"), "高级后台", 30)
end
