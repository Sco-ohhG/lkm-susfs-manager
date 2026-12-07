# SPDX-License-Identifier: GPL-3.0-only
# 日志与 errno 提取。
# shellcheck shell=sh
sm_errno_of() {
    printf '%s\n' "$1" | sed -n 's/.*[Ee]rrno[= ]\{1,\}\([0-9][0-9]*\).*/\1/p' | head -n 1
}

log_line() {
    _lg_f=$1; shift
    printf '[%s] %s\n' "$(date '+%F %T' 2>/dev/null)" "$*" >>"$_lg_f" 2>/dev/null
}

log_errno() {
    _lg_f=$1; _lg_op=$2; _lg_rc=$3; _lg_out=$4
    _lg_e=$(sm_errno_of "$_lg_out")
    case "$_lg_e" in
    ''|*[!0-9]*) log_line "$_lg_f" "FAILED $_lg_op rc=$_lg_rc tail: $(printf '%s' "$_lg_out" | tail -n 2 | tr '\n' ' ')" ;;
    *) log_line "$_lg_f" "FAILED $_lg_op rc=$_lg_rc errno=$_lg_e" ;;
    esac
}

die() {
    log_line "${STATE:-/tmp}/die.log" "$*"
    printf '[!] %s\n' "$*" >&2
    exit 2
}
