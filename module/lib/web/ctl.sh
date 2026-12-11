#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# WebUI 唯一后端入口。子命令白名单分发。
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
. "$SM_LIB/rules/engine.sh"
. "$SM_LIB/rules/sus_path.sh"
. "$SM_LIB/rules/sus_mount.sh"
. "$SM_LIB/rules/sus_map.sh"
. "$SM_LIB/rules/try_umount.sh"
. "$SM_LIB/rules/hide_modules.sh"
. "$SM_LIB/rules/presets.sh"
. "$SM_LIB/pidguard/pid_guard.sh"
. "$SM_LIB/web/rollback.sh"

# 七域文件固定顺序（bundle 协议）：config.ini sus_path sus_mount sus_map try_umount hide_modules pid_guard

cmd_status() {
    cfg_file "$CONFIG/config.ini"
    printf 'kmi=%s\n' "$(kmi_select 2>/dev/null)"
    printf 'lkm_kind=%s\n' "$(if_kind)"
    printf 'bin_ok=%s\n' "$(if_bin_ok && echo 1 || echo 0)"
    printf 'sus_path_local=%s\n' "$(grep -cvE '^(#|[[:space:]]*$)' "$CONFIG/sus_path.txt" 2>/dev/null)"
    printf 'sus_path_kernel=%s\n' "$(if_node_read susfs_path 2>/dev/null | grep -c '^path=')"
    printf 'apply_fails=%s\n' "$(st_counter apply_fails get)"
    if [ -f "$STATE/boot_guard.pending" ]; then printf 'boot_guard=pending\n'; else printf 'boot_guard=clear\n'; fi
    if [ -f "$STATE/pid_guard.status" ]; then
        grep '^result=' "$STATE/pid_guard.status" 2>/dev/null | head -n 1 | sed 's/^/pid_guard_/'
    fi
    return 0
}

# bundle：每段 "len:b64"，以 | 连接，外层 base64
wb_b64enc() { cfg_b64enc /dev/stdin; }
wb_b64dec() { cfg_b64dec /dev/stdin; }

cmd_get_bundle() {
    _gb_segs=""
    _gb_sep=""
    for _gb_f in config.ini sus_path.txt sus_mount.txt sus_map.txt try_umount.txt hide_modules.txt pid_guard.conf; do
        _gb_content=$(cat "$CONFIG/$_gb_f" 2>/dev/null)
        _gb_enc=$(printf '%s' "$_gb_content" | wb_b64enc | tr -d '\n')
        _gb_len=$(printf '%s' "$_gb_enc" | wc -c)
        _gb_segs="$_gb_segs$_gb_sep${_gb_len}:${_gb_enc}"
        _gb_sep="|"
    done
    printf '%s' "$_gb_segs" | wb_b64enc | tr -d '\n'
}

cmd_set_bundle() {
    _sb_data=$1
    [ -n "$_sb_data" ] || return 2
    _sb_segs=$(printf '%s' "$_sb_data" | wb_b64dec 2>/dev/null) || return 2
    # 先清残留（I9）
    rm -f "$STATE"/bundle.* 2>/dev/null
    _sb_n=$(printf '%s' "$_sb_segs" | tr '|' '\n' | grep -c .)
    [ "$_sb_n" = 7 ] || return 2
    _sb_i=0
    echo "$_sb_segs" | tr '|' '\n' | grep . | while IFS= read -r _sb_seg; do
        _sb_i=$((_sb_i + 1))
        _sb_len=${_sb_seg%%:*}
        _sb_enc=${_sb_seg#*:}
        case "$_sb_len" in ''|*[!0-9]*) exit 2 ;; esac
        [ "$(printf '%s' "$_sb_enc" | wc -c)" = "$_sb_len" ] || exit 2
        printf '%s' "$_sb_enc" | wb_b64dec >"$STATE/bundle.$_sb_i" 2>/dev/null || exit 2
    done || { rm -f "$STATE"/bundle.* 2>/dev/null; return 2; }
    _sb_i=0
    for _sb_f in config.ini sus_path.txt sus_mount.txt sus_map.txt try_umount.txt hide_modules.txt pid_guard.conf; do
        _sb_i=$((_sb_i + 1))
        [ -f "$STATE/bundle.$_sb_i" ] && mv "$STATE/bundle.$_sb_i" "$CONFIG/$_sb_f"
    done
    rm -f "$STATE"/bundle.* 2>/dev/null
    return 0
}

cmd_doctor() {
    printf 'bin=%s\n' "$(if_bin)"
    printf 'bin_ok=%s\n' "$(if_bin_ok && echo 1 || echo 0)"
    printf 'proc_ready=%s\n' "$(if_proc_ready && echo 1 || echo 0)"
    printf 'kmi_release=%s\n' "$(kmi_real_release)"
    printf 'kmi_selected=%s\n' "$(kmi_select 2>/dev/null)"
    printf 'caps=%s\n' "$(if_caps)"
    printf 'timing_safe=%s\n' "$(cfg_get timing_safe 1)"
}

case "$1" in
status) cmd_status ;;
get_bundle) cmd_get_bundle ;;
set_bundle) cmd_set_bundle "$2" ;;
apply) AUTOLOAD=0 sh "$MODDIR/apply.sh" ;;
load) sh "$MODDIR/load.sh" manual ;;
doctor) cmd_doctor ;;
list_kmis) kmi_list ;;
preset_paths) presets_paths ;;
resume_autoload) rm -f "$STATE/boot_guard.pause"; st_counter fails reset ;;
reset_defaults) [ -f "$CONFIG/config.ini.default" ] && cp "$CONFIG/config.ini.default" "$CONFIG/config.ini" ;;
logs) case "$2" in apply) tail -n "${3:-50}" "$STATE/apply.log" 2>/dev/null ;; load) tail -n "${3:-50}" "$MODDIR/load.log" 2>/dev/null ;; esac ;;
purge_rules)
    # 清空五域内核规则表（整表，含其它来源的历史规则）
    re_clear_all sus_path; re_clear_all sus_mount; re_clear_all sus_map; re_clear_all try_umount; re_clear_all hide_modules
    printf 'PURGED\n' ;;
pid_guard_status) cat "$STATE/pid_guard.status" 2>/dev/null ;;
rb_ok) rb_track_ok ;;
*) echo "unknown cmd: $1"; exit 2 ;;
esac
