#!/bin/sh
# R78.4 · 日志分级（默认 quiet，logread 不再被开机 OK 刷屏）
#   WARN / FAILED / 异常路径仍照常写 logger；OK / INFO 只在 verbose 时写。
#   开详细诊断：把 /etc/nwrt/log-level 改成 verbose（或 export NWRT_LOG_VERBOSE=1），
#   然后 /etc/init.d/xxx restart；改回 quiet 即恢复。环形缓冲 64KB / circular 不变。
nwrt_qlog(){
  [ "${NWRT_LOG_VERBOSE:-0}" = 1 ] && { logger -t "$1" "$2"; return 0; }
  [ "$(cat /etc/nwrt/log-level 2>/dev/null)" = verbose ] && { logger -t "$1" "$2"; return 0; }
  return 0
}
