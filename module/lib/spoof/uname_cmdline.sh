# SPDX-License-Identifier: GPL-3.0-only
# uname/cmdline 伪装：CLI 优先回退节点；fork 参数节点缺失时明示 unsupported。
# shellcheck shell=sh
sp_uname_set() {
    if if_cli set_uname "$1" "$2" 2>/dev/null; then return 0; fi
    if_node_write susfs_uname "set $1 $2" || return 1
    if_node_read susfs_uname | grep -qF "$1"
}
sp_uname_clear() {
    if if_cli set_uname clear 2>/dev/null; then return 0; fi
    if_node_write susfs_uname "clear"
}
sp_cmdline_set() {
    _sc_p="$(if_root)/sys/module/susfs_guard_lkm/parameters/kernel_bl_hide"
    [ -e "$_sc_p" ] || { echo "unsupported"; return 2; }
    printf '%s\n' "$1" >"$_sc_p" 2>/dev/null
}
sp_cmdline_clear() { sp_cmdline_set 0; }
