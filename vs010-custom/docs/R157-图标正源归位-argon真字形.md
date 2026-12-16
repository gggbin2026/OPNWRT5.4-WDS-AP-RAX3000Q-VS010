# R157 · 图标正源归位：本来就是 5.4 仓自己的

## 方向纠偏

用户指出「6.18 借鉴的你的啊」—— 对，之前我把方向做反了。

6.18 仓 R149 图标字形移植说明里写明：
> 5.4 系统图那套彩色图标，现在用真字体码位落到 6.18 左栏
> **只借**：4804 B 图标字体 + 6 个唯一码位 + 逐菜单彩色映射
> **不借**：WDS Z / UBNT STYLE 等具体文字、白色图标白底白勾、Argon CSS/Lua 模板

也就是说，**这套图标的正源在 5.4 本仓**，6.18 是借的一方。

## 本仓的正源资产（一项没丢）

| 资产 | 位置 | 值 |
|---|---|---|
| 图标字体 | `vendor/argon-2.4.3/htdocs/luci-static/argon/fonts/argon.woff2` | **4804 B**，sha256 `a2b317e0113b0e5e…` |
| woff 备份 | 同目录 `argon.woff` | 8808 B |
| 字体声明 | 同目录 `css/cascade.css` | `@font-face{font-family:'argon';src:url('../fonts/argon.woff2')}` |
| 码位表 | 同文件 | `.icon-*` 全表 + 逐菜单 `data-title` 映射 |

**6 个唯一码位与彩色映射**（就是实机图47 那六枚）：

| 码位 | 类名 | 菜单 | 本仓原色 |
|---|---|---|---|
| `\e906` | `icon-dashboard` | 状态 | `#5e72e4` → R157 归一 `#2f7bff` |
| `\e90a` | `icon-system` | 系统 | `#fb6340` 橙 |
| `\e909` | `icon-services` | 服务 | `#11cdef` 青 |
| `\e908` | `icon-Network` | 网络 | `#8965e0` 紫 |
| `\e915` | `icon-app` | 返回 / 退出（蓝色立方体） | `var(--primary)` → `#2f7bff` |
| `\e90f` | `icon-angle-right` | 右箭头 | `#ced4da` → `#8fa3bd` |

## 我之前错在哪

R153/R155 为了「补齐 6.18 同款图标」，另画了 6 枚自绘 SVG 放进
`files/www/luci-static/ubnt/icons/`，并写了一条
`content:'' !important` + `background-image:url(...)` 规则。
**这条规则把本仓 Argon base 里本来就有的真字形码位盖掉了** ——
等于守着 4804 B 正源不用，去描了一套近似图。

## R157 修法

在两模式共用的后台主题覆盖层
`files/www/luci-static/vs010-ubnt/css/cascade.css`（manifest 第 49 项）
与 `variant/ubnt-dark.css` 末尾追加「图标正源归位」段（同特异性、更靠后，覆盖 R155 段）：

- `font-family:'argon','nw-icon',monospace !important`；
  workflow 把 vendor argon 整目录复制到 `/luci-static/vs010-ubnt/`，
  Argon base 的 `@font-face` 相对 `css/cascade.css` 解析为 `../fonts/argon.woff2`，零 404；
  额外声明 `nw-icon` 别名双保险。
- `content` 取真实码位，`background-image:none !important` 清掉自绘 SVG；
- 逐菜单彩色映射用本仓原色，主色归一 UBNT `#2f7bff`（与图47 同款）；
- 中文 / 英文 `data-title` 双命中；
- 只改 `::before` 的 content / 字体 / 颜色 / 背景，不碰盒模型与响应式。

**两个模式后台都生效**：`vs010-luci-fix` / `vs010-mode` 开机把
`luci.main.mediaurlbase` 强制成 `/luci-static/vs010-ubnt`，
ap / wds 两个 variant 走同一条 `Assemble files` → `Load UBNT theme assets` →
追加 `variant/ubnt-dark.css` 链，同一份覆盖层。

6 枚自绘 SVG **保留但不加载**，降级为预览兜底，不再宣称是「6.18 移植」。

## 核验

双模式完整装配模拟（真实跑 `variant-tune.py`）：ap / wds 各 **17/17 通过** ——
`argon.woff2` 4804 B 落位、`@font-face` 相对路径、6 个码位、彩色映射、
清掉 SVG 背景、中文 data-title、R156 色板与丝滑仍在。

界面图 `侧栏-WDS模式后台-argon真字形.png` / `侧栏-AP模式后台-argon真字形.png`
是用本仓**真实 argon.woff2 字体 + 码位**渲染的（不是自绘），与实机图47 逐项同款。

## 验收（两模式各一次）

```sh
ls -l /www/luci-static/vs010-ubnt/fonts/argon.woff2   # 4804 B
uci -q get luci.main.mediaurlbase                      # /luci-static/vs010-ubnt
grep -c 'R157 · 图标正源归位' /www/luci-static/vs010-ubnt/css/cascade.css
```

DevTools 看侧栏 `<a class="menu" data-title="Status">` 的 `::before`：
`font-family: argon`、`content: "\e906"`、`color: rgb(47,123,255)`，
且 **Network 面板不应有 6 个 svg 请求**。

🔴 自检闸门仍是 `RESULT: FAIL`（历史冻结 62 项 manifest / 契约 210 项 /
`vs010-apply-config` 回归），本轮只改图标字形，编译前仍需把基线更新到真值。
