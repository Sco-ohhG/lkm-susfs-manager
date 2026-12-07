#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 顶层加载流程。用法: load.sh [manual]
# shellcheck shell=sh disable=SC1091
MODDIR=${MODDIR:-/data/adb/modules/susfs_manager}
SM_LIB=${SM_LIB:-$MODDIR/lib}
. "$SM_LIB/core/env.sh"
sm_init "$MODDIR"
. "$SM_LIB/core/log.sh"
. "$SM_LIB/core/state.sh"
. "$SM_LIB/core/cfg.sh"
. "$SM_LIB/kernel/iface.sh"
. "$SM_LIB/kernel/kmi.sh"
. "$SM_LIB/kernel/load.sh"

LOAD_LOG=$MODDIR/load.log

load_integrity_gate() {
    _lg_m=$STATE/manifest.sha256
    if [ ! -f "$_lg_m" ]; then
        (cd "$MODDIR" && find lib/ko bin -type f 2>/dev/null | sort | xargs sha256sum >"$_lg_m") 2>/dev/null
        return 0
    fi
    # 空 manifest（无二进制环境）视为通过
    [ -s "$_lg_m" ] || return 0
    (cd "$MODDIR" && sha256sum -c "$_lg_m" >/dev/null 2>&1) || return 1
}

case "$1" in
manual) load_integrity_gate || die "文件被修改，拒绝加载" ;;
*) load_integrity_gate || { log_line "$LOAD_LOG" "integrity gate failed"; exit 3; } ;;
esac

if ! load_needed; then
    if [ -d /data/adb/modules/susfs_guard_lkm ]; then
        printf 'upstream-present\n' >"$STATE/load.status"
        log_line "$LOAD_LOG" "上游加载器模块已装，本模块不加载 .ko"
        exit 0
    fi
    printf 'already-loaded\n' >"$STATE/load.status"
    exit 0
fi

_kmi=$(load_lkm); _rc=$?
printf 'kmi=%s rc=%s\n' "${_kmi:-none}" "$_rc" >"$STATE/load.status"
if [ "$_rc" = 0 ]; then log_line "$LOAD_LOG" "loaded $_kmi"; else log_errno "$LOAD_LOG" "load_lkm" "$_rc" "$_kmi"; fi
exit "$_rc"
