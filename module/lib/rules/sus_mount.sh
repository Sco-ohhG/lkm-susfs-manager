# SPDX-License-Identifier: GPL-3.0-only
# sus_mount 域：/proc/susfs_hide_mounts 前缀表（新内核），回退 add_sus_mount。
# shellcheck shell=sh
rd_sus_mount_push() {
    if_node_write susfs_hide_mounts "add $1" 2>/dev/null && return 0
    if if_cli add_sus_mount "$1" 2>/dev/null; then return 0; fi
    return 1
}

rd_sus_mount_confirm() {
    if [ -e "$(if_root)/proc/susfs_hide_mounts" ]; then
        if_node_read susfs_hide_mounts | awk -v p="$1" '$1==p{f=1} END{exit !f}' && return 0
    fi
    if_cli show sus_mount 2>/dev/null | grep -qF "$1"
}

rd_sus_mount_delete() { if_node_write susfs_hide_mounts "del $1"; }

rd_sus_mount_delete_all() {
    if [ -e "$(if_root)/proc/susfs_hide_mounts" ]; then
        if_node_read susfs_hide_mounts | grep -v '^#' \
            | while IFS= read -r _m; do rd_sus_mount_delete "$_m"; done
    fi
}
