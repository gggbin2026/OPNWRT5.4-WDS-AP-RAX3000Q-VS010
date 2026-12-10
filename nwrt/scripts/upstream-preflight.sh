#!/bin/sh
# R86 · 编译前上游比对（编译树已由 workflow 直接 checkout 上游仓库）。
#
#   workflow 在「Checkout 上游源码树」之后、Feeds 之前调用：
#     sh "$GITHUB_WORKSPACE/nwrt/scripts/upstream-preflight.sh" openwrt "$GITHUB_WORKSPACE"
#
#   职责：取上游 HEAD → 与 baseline.env 的 PIN 比 → 读编译树真实 HEAD →
#         报告本次对齐的 commit → 板级兜底 → 🔴 红线体检（不过直接停编）。
#   🔴 不再下载整棵上游 tarball 覆盖编译树：checkout 本身就是上游最新。
#      只有「编译树不是 git 仓库」（离线 tarball 兜底）才走 sync-files.py 同步。
#   锁定旧 ref（inputs.source_ref）时只 warning、不擅自覆盖用户的选择。
#   测试钩子：UPSTREAM_HEAD_OVERRIDE=<40hex> 可离线模拟上游 HEAD。
set -eu
TREE=${1:-openwrt}
WS=${2:-$(pwd)}
UPREPO=https://github.com/FlyFish-go/H3C-Magic-NSS.git
BR=h3c-magic
cd "$WS"
[ -d "$TREE" ] || { echo "::error::[upstream] 编译树 $TREE 不存在（checkout 上游失败？）"; exit 1; }
PIN=$(sed -n 's/^PIN_FLYFISH_6_18_NSS=//p' nwrt/baseline.env | head -1)
printf '%s' "$PIN" | grep -qE '^[0-9a-f]{40}$' \
  || { echo "::error::[upstream] baseline.env 的 PIN 不是 40 位 commit sha：$PIN"; exit 1; }

echo "::group::R86 上游比对（编译树 = 上游 checkout）"
echo "[upstream] 记录的 PIN = $PIN"

if [ -n "${UPSTREAM_HEAD_OVERRIDE:-}" ]; then
  UP="$UPSTREAM_HEAD_OVERRIDE"; NETFAIL=0
  echo "[upstream] 使用测试/离线指定的 HEAD：$UP"
else
  UP=$(timeout 40 git ls-remote "$UPREPO" "refs/heads/$BR" 2>/dev/null | awk 'NR==1{print $1}')
  if [ -z "$UP" ]; then
    echo "::warning::[upstream] 取不到上游 HEAD（网络/限流），按编译树实际 HEAD 继续，不阻断"
    UP="$PIN"; NETFAIL=1
  else
    NETFAIL=0
  fi
fi
echo "$UP" > "$WS/upstream-head.txt"
echo "[upstream] 上游 HEAD = $UP"

# 编译树真实 HEAD（actions/checkout 到 openwrt/ 是 git 仓库）
TREE_HEAD=$(git -C "$TREE" rev-parse HEAD 2>/dev/null || echo none)
echo "[upstream] 编译树 HEAD = $TREE_HEAD"

REPORT="[R86 上游比对] PIN=$PIN 上游HEAD=$UP 编译树HEAD=$TREE_HEAD"
if [ "$NETFAIL" = 1 ]; then
  REPORT="$REPORT 结果=取 HEAD 失败，按编译树继续"
elif [ "$TREE_HEAD" = "$UP" ]; then
  echo "[upstream] ✅ 编译树就是上游最新，内核/驱动/DTS/BDF/NSS 修复自动在本次编译里"
  REPORT="$REPORT 结果=对齐上游最新（无需同步）"
elif [ "$TREE_HEAD" = none ]; then
  # 离线/内网：编译树是 tarball 解包而非 git checkout，用文件级同步兜底
  echo "[upstream] 🔴 编译树不是 git 仓库，走文件级同步兜底 ..."
  TMP=$(mktemp -d); GOT=0
  if [ -n "${UPSTREAM_TARBALL:-}" ] && [ -f "$UPSTREAM_TARBALL" ]; then
    cp "$UPSTREAM_TARBALL" "$TMP/up.tgz"; GOT=1
  elif curl -sL --max-time 180 "https://codeload.github.com/FlyFish-go/H3C-Magic-NSS/tar.gz/$UP" -o "$TMP/up.tgz" \
       && [ -s "$TMP/up.tgz" ]; then
    GOT=1
  fi
  if [ "$GOT" = 1 ]; then
    python3 "$WS/nwrt/scripts/sync-files.py" --upstream "$TMP/up.tgz" --tree "$TREE" \
      --report "$WS/upstream-sync-report.txt" || { echo "::error::[upstream] 文件级同步失败"; rm -rf "$TMP"; exit 1; }
    REPORT="$REPORT 结果=离线兜底已同步上游修复"
  else
    echo "::warning::[upstream] 离线兜底下载失败，按现有编译树继续"
    REPORT="$REPORT 结果=离线兜底失败，按现有编译树继续"
  fi
  rm -rf "$TMP"
else
  echo "::warning::[upstream] 编译树锁在 $TREE_HEAD，上游 HEAD 是 $UP（你指定了 source_ref，尊重你的选择）"
  echo "::warning::[upstream] 要跟进上游修复：Run workflow 时把 source_ref 留空"
  REPORT="$REPORT 结果=锁定指定 ref（不自动覆盖）"
fi

# 根 README 永远是本仓版（上游 README 是 H3C 全家桶介绍，不参与固件）
if [ -f "$WS/nwrt/README.home.md" ]; then
  cp "$WS/nwrt/README.home.md" "$WS/README.md"
  cp "$WS/nwrt/README.home.md" "$TREE/README.md"
fi

# R87 · 板级兜底：上游缺的 DTS/dtsi/BDF 从 nwrt/board/ 补齐（上游已有不覆盖）
sh "$WS/nwrt/scripts/board-fallback.sh" "$TREE" "$WS" || {
  echo "::error::[upstream] 板级兜底注入失败"; exit 1; }

# 🔴 红线硬校验：上游修复被回退 / NSS 12.5 / 三机型板级缺失 → 直接停编
python3 "$WS/nwrt/scripts/check-upstream-fixes.py" "$WS/$TREE" || {
  echo "::error::[upstream] 上游红线体检未过，拒绝编译（上游把 NSS/LOW/caldata/板级改坏了）"; exit 1; }

printf '%s\n' "$REPORT" >> "$WS/upstream-sync-report.txt"
echo "::notice::$REPORT"
echo "::endgroup::"
