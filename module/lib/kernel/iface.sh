# SPDX-License-Identifier: GPL-3.0-only
# 内核接口：ksu_susfs CLI → /proc 节点 双通道；IF_FAKE_ROOT 支持测试沙盒。
# shellcheck shell=sh
# IF_LAST_ERR 供调用方（lib/rules、log_errno）读取，跨文件契约
# shellcheck disable=SC2034
IF_LAST_ERR=
IF_FAKE_ROOT=${IF_FAKE_ROOT:-}
IF_BIN_OVERRIDE=${IF_BIN_OVERRIDE:-}

if_root() { printf '%s' "$IF_FAKE_ROOT"; }
if_proc_file() { printf '%s/proc/%s' "$(if_root)" "$1"; }
if_sys_mod() { printf '%s/sys/module/susfs_guard_lkm' "$(if_root)"; }

if_bin() {
    if [ -n "$IF_BIN_OVERRIDE" ]; then printf '%s' "$IF_BIN_OVERRIDE"; return 0; fi
    for _ib_c in \
        "$MODDIR/bin/ksu_susfs_good" \
        /data/adb/ksu/bin/ksu_susfs /data/adb/ap/bin/ksu_susfs \
        /data/adb/ksu/bin/susfs /data/adb/ap/bin/susfs \
        /system/bin/ksu_susfs /system/xbin/ksu_susfs; do
        [ -x "$_ib_c" ] && { printf '%s' "$_ib_c"; return 0; }
    done
    for _ib_g in /data/adb/modules/*/bin/ksu_susfs; do
        [ -x "$_ib_g" ] && { printf '%s' "$_ib_g"; return 0; }
    done
    command -v ksu_susfs 2>/dev/null
}

# 可通信性：show version 成功才算可用（区分"架构不符"与"通信失败"）
if_bin_ok() {
    _io_bin=$(if_bin)
    [ -n "$_io_bin" ] || return 1
    "$_io_bin" show version >/dev/null 2>&1
}

if_cli() {
    IF_LAST_ERR=
    _ic_bin=$(if_bin)
    [ -n "$_ic_bin" ] || { IF_LAST_ERR="no ksu_susfs binary"; return 127; }
    _ic_out=$("$_ic_bin" "$@" 2>&1); _ic_rc=$?
    # shellcheck disable=SC2034
    IF_LAST_ERR=$_ic_out
    return $_ic_rc
}

if_proc_ready() { [ -e "$(if_proc_file susfs_path)" ]; }
if_ready() { [ -d "$(if_sys_mod)" ] || if_proc_ready; }

if_kind() {
    if [ -d "$(if_sys_mod)" ]; then printf lkm
    elif if_proc_ready; then printf builtin
    else printf none; fi
}

if_node_read() { cat "$(if_proc_file "$1")" 2>/dev/null; }

if_node_write() {
    _in_f=$1; shift
    printf '%s\n' "$*" >"$(if_proc_file "$_in_f")" 2>/dev/null
}

if_caps() {
    _icaps=""
    if if_cli show enabled_features >/dev/null 2>&1; then _icaps="cli=1"; fi
    for _ic_f in susfs_path susfs_hide_modules susfs_map susfs_hide_mounts susfs_avc_spoof susfs_enable_log; do
        [ -e "$(if_proc_file $_ic_f)" ] && _icaps="$_icaps $_ic_f=1"
    done
    printf '%s' "$_icaps"
}
