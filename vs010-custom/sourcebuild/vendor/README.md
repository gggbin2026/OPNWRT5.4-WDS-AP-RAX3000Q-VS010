# 编译素材离线仓（vendor）

把**每次编译都要重复拉取、且体积小/易失效**的外部素材固化进仓库，CI **只读仓库副本，完全不访问外网**（旧版的上游 clone 回退已删除）。

## ✅ 已 vendor

| 目录 | 来源 | 体积 | 用途 |
|---|---|---|---|
| `argon-2.4.3/` | `jerrykuku/luci-theme-argon @ v2.4.3` | **52 文件 / 1.8 MB** | UBNT 独立主题的 Lua 模板、CSS、图标字体、`menu-argon.js`。**只是素材**，`luci-theme-argon` 包仍不编入固件 |

- `argon-2.4.3/MANIFEST.json` 记录 52 个文件的 size + sha256，自检逐项复核。
- 保持上游原目录结构，所以 `Assemble files` 里的 `find` / `cp -R` / 模板重写逻辑**一个字节没改**，产物与旧流程逐字节一致。
- workflow 的 `Load UBNT theme assets` 改成**纯仓库读取**：`cp -R` 内置素材 → 装配；缺失/损坏直接 `::error::` 停编（CI 第一步自检会先逐文件核对 52 项 sha256），**日志里不会再出现 `git clone` / 「拉取 Argon 主题」**。

## 📦 本来就在仓库、无需 vendor

`sourcebuild/` 下的 `.config.*`、`files.manifest`、`files/`（界面 / CGI / init.d / CSS / product / banner）、`tools/`（全部自检与编译期脚本）、`diy-part*.sh`、`package/ipq-wifi/`（BDF）、`patches/`（用户补丁插槽）、`mode-exclude.*`。这些都随仓库走，不重复放。

## ❌ 不 vendor 的（如实说明）

| 项 | 原因 |
|---|---|
| `kkstone/immortalwrt-ipq50xx @ openwrt-21.02` 源码树 | 数百 MB～GB，含整套 kernel/feeds/工具链，塞进 GitHub 仓库会让每次 clone 与全能包暴涨；仍由 CI `git clone --depth 1` |
| 两个 Dropbox QSDK 包 `linux-5.4-qsdk-11.5.0.5.tar.xz` / `backports-20210222-5.4-qsdk-11.5.0.5.tar.xz` | 直链带临时签名，当前从本环境探测返回 **403**，无法稳定预置；且 workflow 里本来就是「预置失败 → `make download` 兜底」，非硬依赖。若以后有稳定镜像/本地副本，放到 `sourcebuild/vendor/dl/` 即可接入 |
| OpenWrt feeds / `dl/` 全部源码包 | 数量数百、滚动更新、体积大；正确解法是 **GitHub Actions cache 缓存 `dl/`**（之前聊过的 A 档），不是进仓库 |
| OpenWrt「插件」ipk | 插件是**源码包**，随 kkstone 源码树 clone 进来后由 `.config` 选中编译，不是可单独预下载的二进制；真正能离线化的是外部素材与补丁 |

## 加自己的补丁 / 素材

- 板级补丁 → `sourcebuild/patches/`，workflow 会 `git apply --check` 再应用；不匹配的直接停编，不硬打。
- 替换主题素材 → 直接改 `argon-2.4.3/` 并重算 `MANIFEST.json` 的 sha256（自检会核对）。
- 大二进制（>100 MB）不要进仓库，GitHub 单文件有硬限制；走 Release asset 或自托管缓存。
