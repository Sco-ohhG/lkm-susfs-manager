# SPDX-License-Identifier: GPL-3.0-only
# LKM 加载：防叠加、上游加载器让位、符号预检、insmod→ksud 兜底。
# shellcheck shell=sh
LOAD_INSMOD=${LOAD_INSMOD_OVERRIDE:-$MODDIR/bin/susfs_insmod}
LOAD_TIMEOUT=${LOAD_TIMEOUT:-60}

load_needed() {
    # 上游加载器模块已装：让位，不双加载
    [ -d /data/adb/modules/susfs_guard_lkm ] && return 1
    if_ready && return 1
    return 0
}

# 符号预检：kallsyms 可读且打包 symbol 表存在时，逐个符号比对
load_symbols_check() {
    _ls_kmi=$1
    _ls_sym=$MODDIR/lib/symbols/$_ls_kmi.symbols
    [ -f "$_ls_sym" ] || return 0
    [ -r /proc/kallsyms ] || return 0
    while IFS= read -r _ls_s; do
        [ -z "$_ls_s" ] && continue
        grep -qw "$_ls_s" /proc/kallsyms 2>/dev/null || { echo "missing symbol: $_ls_s"; return 1; }
    done <"$_ls_sym"
    return 0
}

load_lkm() {
    # force_kmi 配置键 → FORCE_KMI（cfg.sh 已 source）
    if [ -z "${FORCE_KMI:-}" ] && [ -n "${CFG_FILE:-}" ]; then
        _ll_fk=$(cfg_get force_kmi "")
        [ -n "$_ll_fk" ] && FORCE_KMI=$_ll_fk
    fi
    _ll_kmi=${1:-$(kmi_select)}
    if [ -z "$_ll_kmi" ]; then echo "kmi select failed"; return 3; fi
    _ll_ko=$(kmi_ko_of "$_ll_kmi")
    if [ ! -f "$_ll_ko" ]; then echo "ko missing: $_ll_ko"; return 3; fi
    load_symbols_check "$_ll_kmi" || { echo "symbol check failed"; return 4; }
    if command -v timeout >/dev/null 2>&1; then
        _ll_out=$(timeout "$LOAD_TIMEOUT" "$LOAD_INSMOD" "$_ll_ko" expose_proc=1 2>&1); _ll_rc=$?
    else
        _ll_out=$("$LOAD_INSMOD" "$_ll_ko" expose_proc=1 2>&1); _ll_rc=$?
    fi
    if [ "$_ll_rc" = 0 ]; then printf '%s' "$_ll_kmi"; return 0; fi
    # 兜底：ksud（内核侧符号解析）
    if command -v ksud >/dev/null 2>&1; then
        _ll_out=$(ksud insmod "$_ll_ko" 2>&1) && { printf '%s' "$_ll_kmi"; return 0; }
    fi
    echo "$_ll_out"
    return $_ll_rc
}

load_unload() {
    rmmod susfs_guard_lkm 2>/dev/null || ksud rmmod susfs_guard_lkm 2>/dev/null
    return 0
}
