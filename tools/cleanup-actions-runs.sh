#!/bin/sh
# R232 · 编译页面（Actions）run 记录清理：保留最新 5 条，其余删除。
#
# 线上快照（2026-12-21 实读 API）：仓库共 18 条 run
#   · 我们的编译条目 = 5.4 干净版（wf 446473666 / .github/workflows/build.yml, active）
#   · 其他条目 = 旧名 run #6~#10（同 wf 早期 frozen name）+ 旧 workflow
#     vs010-build.yml（wf 440801097, state=deleted）的 #48~#52
#   → 默认 --scope all --keep 5：全页面按创建时间保留最新 5 条（#18~#14），其余 13 条删除。
#     删完 Actions 页面只剩「我们的编译条目」5 条 + 1 个 active workflow。
#
# 🔴 删 run 会连带删掉它的 artifacts！#7 / #10 的 6 份 ~32MB 固件是旧线救援退路
#    （Releases 里只有 3 个新 fw release，没有旧线固件）。执行 --apply 前务必先
#    --download-rescue 把 fw-5.4-cucc_vs010-wds/ap-50311012903 存到本地或传进 Release。
#
# 用法（需仓库 admin 权限的 token；默认 dry-run 只列清单、0 删除）：
#   sh tools/cleanup-actions-runs.sh                                  # 预览：保留5 / 删13
#   sh tools/cleanup-actions-runs.sh --download-rescue                # 先存救援固件
#   sh tools/cleanup-actions-runs.sh --apply                          # 真删（要手输 YES）
#   sh tools/cleanup-actions-runs.sh --scope others --keep 5 --apply  # 备选：只清旧条目最老5条，保留#7证据
#   GITHUB_TOKEN=ghp_xxx sh tools/cleanup-actions-runs.sh --apply     # 或 gh auth login 后用 gh auth token
set -eu
REPO="${REPO:-gggbin2026/OPNWRT5.4-WDS-AP-RAX3000Q-VS010}"
KEEP=5; SCOPE=all; APPLY=0; RESCUE=0
while [ $# -gt 0 ]; do
  case "$1" in
    --keep) KEEP="$2"; shift 2 ;;
    --scope) SCOPE="$2"; shift 2 ;;
    --apply) APPLY=1; shift ;;
    --download-rescue) RESCUE=1; shift ;;
    --help|-h) sed -n '2,26p' "$0"; exit 0 ;;
    *) echo "未知参数 $1"; exit 2 ;;
  esac
done
case "$SCOPE" in all|others) ;; *) echo "::error:: --scope 只能是 all / others"; exit 2 ;; esac
case "$KEEP" in ''|*[!0-9]*) echo "::error:: --keep 必须是数字"; exit 2 ;; esac

# 线上快照：id #序号 分类 创建时间（分类 ours=我们的编译条目 / other=其他条目）
SNAP='50801560503 #18 ours 2026-12-21T12:33:35Z
50745918723 #17 ours 2026-12-21T06:48:32Z
50641910754 #16 ours 2026-12-20T15:09:53Z
50638982296 #15 ours 2026-12-20T14:42:21Z
50636507187 #14 ours 2026-12-20T14:19:06Z
50634494321 #13 ours 2026-12-20T14:00:05Z
50604870125 #12 ours 2026-12-20T09:00:10Z
50585400400 #11 ours 2026-12-20T05:20:28Z
50488366419 #10 other 2026-12-19T12:38:33Z
50484591388 #9 other 2026-12-19T11:59:15Z
50452712538 #8 other 2026-12-19T06:09:31Z
50311012903 #7 other 2026-12-18T14:03:09Z
50286063687 #6 other 2026-12-18T11:29:52Z
49730136517 #52 other 2026-12-16T05:53:34Z
49729350155 #51 other 2026-12-16T05:47:45Z
49728273916 #50 other 2026-12-16T04:39:51Z
49719563000 #49 other 2026-12-16T04:36:09Z
49473298778 #48 other 2026-12-15T05:43:32Z'

# token：环境变量优先，否则 gh auth token
TOKEN="${GITHUB_TOKEN:-${GH_TOKEN:-}}"
[ -n "$TOKEN" ] || TOKEN="$(gh auth token 2>/dev/null || true)"
if [ "$APPLY" = 1 ] || [ "$RESCUE" = 1 ]; then
  [ -n "$TOKEN" ] || { echo "::error:: 需要 token：GITHUB_TOKEN=<repo admin token> 或先 gh auth login"; exit 1; }
fi
api(){ # $1=方法 $2=路径 $3=输出文件(可空)
  m="$1"; p="$2"; o="${3:-}"
  if [ -n "$o" ]; then
    curl -sS -L --max-time 120 -X "$m" -H 'Accept: application/vnd.github+json' \
      -H "Authorization: Bearer $TOKEN" -H 'X-GitHub-Api-Version: 2022-11-28' \
      -H 'User-Agent: r232-cleanup' "https://api.github.com/repos/$REPO/$p" -o "$o" -w '%{http_code}'
  else
    curl -sS -L --max-time 120 -X "$m" -H 'Accept: application/vnd.github+json' \
      -H "Authorization: Bearer $TOKEN" -H 'X-GitHub-Api-Version: 2022-11-28' \
      -H 'User-Agent: r232-cleanup' "https://api.github.com/repos/$REPO/$p" -w '%{http_code}' -o /dev/null
  fi
}

# ---- 救援固件先行（#7 的 VS010 WDS/AP 两份，~32MB 各，删 run 就没了）----
if [ "$RESCUE" = 1 ]; then
  mkdir -p rescue-50311012903
  for aid in 17236603522 17236614308; do
    code="$(api GET "actions/artifacts/$aid/zip" "rescue-50311012903/$aid.zip")"
    [ "$code" = 200 ] || { echo "::error:: 下载救援 artifact $aid 失败 http=$code"; exit 1; }
    echo "[rescue] ✅ 已存 rescue-50311012903/$aid.zip ($(wc -c < "rescue-50311012903/$aid.zip") B)"
  done
  echo "[rescue] ✅ 旧线 VS010 WDS/AP 救援固件已落地，再执行 --apply 才安全"
fi

# ---- 计算保留/删除清单 ----
if [ "$SCOPE" = all ]; then
  POOL="$(printf '%s\n' "$SNAP")"
  KEEPN=$KEEP
else
  POOL="$(printf '%s\n' "$SNAP" | awk '$3=="other"')"
  KEEPN=$KEEP
fi
KEEPLIST="$(printf '%s\n' "$POOL" | head -n "$KEEPN")"
# POSIX sh 无进程替换 → 用临时文件
TMP="$(mktemp -d /tmp/r232-clean.XXXXXX)"; trap 'rm -rf "$TMP"' EXIT
printf '%s\n' "$KEEPLIST" > "$TMP/keep"
printf '%s\n' "$POOL" | grep -vFxf "$TMP/keep" > "$TMP/del" || true  # others 只清「其他条目」，我们的编译条目一律不动
DELLIST="$(cat "$TMP/del")"
NK=$(wc -l < "$TMP/keep" | tr -d ' '); ND=$(wc -l < "$TMP/del" | tr -d ' ')

echo "== R232 编译页面清理 (scope=$SCOPE keep=$KEEPN apply=$APPLY) =="
echo "-- 保留 $NK 条（最新）--"; sed 's/^/   /' "$TMP/keep"
echo "-- 删除 $ND 条 --"; sed 's/^/   /' "$TMP/del"
if [ "$APPLY" = 0 ]; then
  echo "[dry-run] 0 删除。确认无误后加 --apply（会要求手输 YES）"
  echo "[dry-run] 🔴 先 --download-rescue 保存 #7 旧线救援固件，删 run 会连带删 artifacts"
  exit 0
fi
echo "🔴 将永久删除以上 $ND 条 run 及其 artifacts（含 #7/#10 旧线固件，若未下载则不可恢复）"
printf '输入 YES 继续: '; read -r ans || true
[ "$ans" = YES ] || { echo "已取消"; exit 0; }
ok=0; bad=0
while read -r id num cls ts; do
  [ -n "$id" ] || continue
  code="$(api DELETE "actions/runs/$id")"
  case "$code" in 204|404) ok=$((ok+1)); echo "[del] ✅ $num ($id) http=$code" ;;
  *) bad=$((bad+1)); echo "[del] ❌ $num ($id) http=$code（需 repo admin 权限）" ;;
  esac
done < "$TMP/del"
echo "[done] 删除成功 $ok / 失败 $bad；保留 $NK 条（页面应只剩我们干净版的最新记录）"
[ "$bad" = 0 ] || exit 1
