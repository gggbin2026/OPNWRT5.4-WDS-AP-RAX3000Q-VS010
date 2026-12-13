# 上游 curl 条件依赖逐行取证（r29.65ag）

## 来源（直系上游 R1 的 feeds.conf.default 锁定值）

```
src-git-full packages https://git.openwrt.org/feed/packages.git^48242ee7a190db7740f7b9b3ef1debfa4d5857f6
```

文件：`net/curl/Makefile`（6047 B）· `net/curl/Config.in`（3187 B）

## Makefile L94-96 原文

```
DEPENDS:= +LIBCURL_WOLFSSL:libwolfssl +LIBCURL_OPENSSL:libopenssl +LIBCURL_GNUTLS:libgnutls +LIBCURL_MBEDTLS:libmbedtls
DEPENDS += +LIBCURL_ZLIB:zlib +LIBCURL_ZSTD:libzstd +LIBCURL_THREADED_RESOLVER:libpthread +LIBCURL_LDAP:libopenldap
DEPENDS += +LIBCURL_LIBIDN2:libidn2 +LIBCURL_SSH2:libssh2 +LIBCURL_NGHTTP2:libnghttp2 +ca-bundle
```

## Config.in 原文

```
config LIBCURL_NGHTTP2
    default y
```

即：**上游默认开 HTTP/2**，curl 会用 `--with-nghttp2` 编译并链接 `libnghttp2.so`。

## 咱三份 .config.* 的状态（kkstone 时代冻结）

```
# CONFIG_PACKAGE_libnghttp2 is not set
CONFIG_PACKAGE_curl=y
```

没有显式写 `CONFIG_LIBCURL_NGHTTP2` —— `make defconfig` 按上游 `default y`
把它写成 `=y`，同时按 `+LIBCURL_NGHTTP2:libnghttp2` 把 `libnghttp2` 拉成 `=y`。

## run #7（47600117510 / head c0f753e0）的失败现场

```
step20 Compile the firmware  failure
Package libcurl is missing dependencies for the following libraries:
make[3]: *** [Makefile:192: .../libcurl4_7.83.1-4.1_...ipk] Error 1
make[2]: *** [package/Makefile:116: package/feeds/packages/curl/compile] Error 1
```

`restore-package-baseline.py` / `close-deps.py` / `check-package-deps.py` 三个工具
当时都有同一行 `if not t.startswith('+') or '@' in t or ':' in t: continue`，
把带冒号的条件依赖整条跳过 → `libnghttp2` 不在依赖闭包里 → 被当「上游 DEFAULT_PACKAGES
冗余 1 包」复位成 not set → curl 链接了 libnghttp2 但包没编入 staging → pack 阶段拒打包。

`libnghttp2` 在编译日志尾部只出现 `Entering directory .../libs/nghttp2` 后立刻
`Leaving`（仅 download，未 install），与此完全吻合。

## r29.65ag 修复（不砍任何功能）

1. 三个工具统一 `dep_tokens()`：按 `.config` 里 `CONFIG_<COND>` 实际值展开
   `+COND:name` / `+@COND:name` / `+!COND:name`，并兼容 `.packageinfo` 的裸包名写法。
2. `restore-package-baseline.py`：libnghttp2 进入依赖闭包 → **不再被复位**。
3. `close-deps.py`：只补不删兜底（两种 packageinfo 格式都覆盖）。
4. `check-package-deps.py`：编译前就能发现条件依赖缺失，不再等 27 分钟。
5. `compile-error-annotation.py`：把 `is missing dependencies` 后面的库名带进 annotation。

**238 包基线 / 三份 .config.* / FROZEN54 / manifest 63 / 三套界面 / 主题 / 出厂 AX
全部一字未动；curl 的 HTTP/2 功能保留（不是关掉 NGHTTP2 换编译通过）。**

## 边界

- 上游 main HEAD = `ec46e0e179bc…` = REPO_REF，0 条新提交（2026-12-06 核查）
- 沙盒未跑真实 `make`、未实机刷入；编译成功以 Actions run 为准
- BDF 不等于 ART，逐机校准仍从本机 `0:art` 取
