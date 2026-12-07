# SPDX-License-Identifier: GPL-3.0-only
# sus_path 域：/proc/susfs_path（读 path=…；写 add/del/add_loop）。
# shellcheck shell=sh
rd_sus_path_push() {
    if if_cli add_sus_path "$1" 2>/dev/null; then return 0; fi
    if if_cli add_sus_path_loop "$1" 2>/dev/null; then return 0; fi
    if_node_write susfs_path "add $1" && return 0
    return 1
}

rd_sus_path_confirm() {
    if_node_read susfs_path | grep -qF "path=$1"
}

rd_sus_path_delete() { if_node_write susfs_path "del $1"; }

rd_sus_path_delete_all() {
    if_node_read susfs_path | grep '^path=' | cut -d' ' -f1 | sed 's/^path=//' \
        | while IFS= read -r _p; do rd_sus_path_delete "$_p"; done
}
