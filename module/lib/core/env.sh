# SPDX-License-Identifier: GPL-3.0-only
# 全局路径、锁、信号清理。
# shellcheck shell=sh
MODDIR=${MODDIR:-/data/adb/modules/susfs_manager}
CONFIG=$MODDIR/config
STATE=$MODDIR/state
LEDGER=$STATE/ledger
RUNTIME=$STATE/runtime

sm_init() {
    _sd_dir=${1:-$MODDIR}
    MODDIR=$_sd_dir; CONFIG=$MODDIR/config; STATE=$MODDIR/state
    LEDGER=$STATE/ledger; RUNTIME=$STATE/runtime
    mkdir -p "$CONFIG" "$LEDGER" "$RUNTIME" 2>/dev/null
    chmod 700 "$STATE" 2>/dev/null
    trap 'sm_cleanup' INT TERM HUP
}

sm_cleanup() { sm_lock release 2>/dev/null; trap - INT TERM HUP; }

# 单实例互斥：mkdir 原子性；陈旧锁（持有者已死）可接管
sm_lock() {
    case "$1" in
    acquire)
        if mkdir "$RUNTIME/.lock" 2>/dev/null; then
            echo "$$" >"$RUNTIME/.lock/pid"
            return 0
        fi
        _sd_pid=$(cat "$RUNTIME/.lock/pid" 2>/dev/null)
        if [ -n "$_sd_pid" ] && ! kill -0 "$_sd_pid" 2>/dev/null; then
            rm -rf "$RUNTIME/.lock"
            mkdir "$RUNTIME/.lock" 2>/dev/null && { echo "$$" >"$RUNTIME/.lock/pid"; return 0; }
        fi
        return 1 ;;
    release) rm -rf "$RUNTIME/.lock" ;;
    esac
}

sm_busy_wait() {
    _sd_n=0
    while ! sm_lock acquire; do
        _sd_n=$((_sd_n + 1))
        [ "$_sd_n" -gt 60 ] && return 1
        sleep 0.5
    done
    return 0
}
