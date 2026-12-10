# 上游同步（迁仓后最核心的新能力）

> 新仓 = `FlyFish-go/H3C-Magic-NSS` 的完整源码树 fork，**不是**补丁仓库。
> 定制全部收在 `nwrt/` 命名空间，与上游 11,340 个文件路径零交集 →
> `git merge upstream/h3c-magic` 基本不会冲突，内核、驱动、DTS、BDF、NSS 修复直接跟进。

## 一次性配置（只做一次）

```sh
git remote add upstream https://github.com/FlyFish-go/H3C-Magic-NSS.git
git remote -v        # 应看到 origin(你的新仓) + upstream(FlyFish)
```

或直接用本仓脚本：`sh nwrt/scripts/sync-upstream.sh --init`

## 每次跟进上游

```sh
sh nwrt/scripts/check-upstream.sh     # ① 看上游是否有新 commit、动了哪些关键文件
git fetch upstream h3c-magic
git merge upstream/h3c-magic         # ② 合进来
sh nwrt/scripts/ci-gate.sh           # ③ 本地秒检（15 项，约 4s）
git add -A && git commit && git push
# ④ Actions → Build WDS / AP 分固件 → Run workflow（device=both / profile=both）
```

**为什么编译会自动用上新内核/驱动**：`build.yml` 的第二个 checkout 从「拉 FlyFish 固定
PIN」改成「拉本仓自己到 `openwrt/`」。你 merge 完，checkout 拿到的就是 merge 后的 HEAD。
所有 `openwrt/...` 相对路径一个没改，板级/BDF/caldata/NSS 全由这棵树自带。

## 冲突可能性（很低）

| 路径 | 上游有吗 | 我们会改吗 |
|---|---|---|
| `nwrt/**` | ❌ 没有 | ✅ 全在这里，零冲突 |
| `.github/workflows/build.yml` | ❌（上游叫 build-h3c.yml / github-release.yml / nss-tools.yml） | ✅ 我们新增，零冲突 |
| `.github/ci/ipq50xx/*.config` | ✅ | ⚠ 上游若改这些片段，merge 不冲突但我们拼 `.config` 会用到新版 → 正好是要的效果 |
| `config/**`（Kconfig）、`scripts/**`、`package/**`、`target/**` | ✅ | ❌ 我们不碰 |
| `README.md` / `feeds.conf.default` / `.gitignore` | ✅ | ❌ **不覆盖**；我们的说明在 `README.wds-ap.md` 与 `nwrt/README.md` |
| 根 `files/` | 上游 `.gitignore` 忽略 | 仅 CI 临时生成，不提交 |

上游若新增了与 `nwrt/` 同名的目录（几乎不可能），merge 会提示，按需改名即可。

## `baseline.env` 的 PIN 现在是什么意思

`PIN_FLYFISH_6_18_NSS=1ccf836...` 从「编译锁死」降级为**溯源记录**：记的是本仓 fork
时的上游 commit。真正决定源码的是**本仓 HEAD**。Assemble 里仍校验这两行，是为了防止
有人误把 5.4/6.12 基线写回来，不是阻止你跟进上游。

## 拉上游后要复核什么

```sh
sh nwrt/scripts/ci-gate.sh                    # 15 项硬门禁
grep -E 'CONFIG_NSS_FIRMWARE_VERSION|CONFIG_NSS_MEM_PROFILE' \
  .github/ci/ipq50xx/*.config                 # 12.2 + LOW 红线不能被上游改掉
git diff upstream/h3c-magic -- \
  target/linux/qualcommax/ipq50xx \
  package/firmware/ath11k-firmware \
  package/kernel/qca-nss-drv | head -80       # 看内核/无线/NSS 改了什么
```

⚠ 若上游把 NSS 固件版本推到 12.5，或改了 `256m.config` 的 LOW 档，**不要直接编**：
12.5 在这批 256MB 板子上会漏 host buffer → 有线断流 + hostapd 被 OOM 杀。
先在 `nwrt/config/wds-ap.fragment` 里显式写回 12.2+LOW（last wins）再跑 ci-gate。

## 老仓

`gggbin2026/gggbin2026-vs010-rax3000q-6.18` **归档停用**，不再出包、不再修复。
所有资产（含 U-Boot / BDF / board / demo / patches / tests）已逐字节搬进 `nwrt/`。
