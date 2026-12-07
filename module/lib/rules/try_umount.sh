# SPDX-License-Identifier: GPL-3.0-only
# try_umount 域：add_try_umount CLI，回退 /proc 节点。
# shellcheck shell=sh
rd_try_umount_push() {
    if if_cli add_try_umount "$1" 2>/dev/null; then return 0; fi
    if_node_write susfs_try_umount "add $1" 2>/dev/null && return 0
    return 1
}

rd_try_umount_confirm() {
    if [ -e "$(if_root)/proc/susfs_try_umount" ]; then
        if_node_read susfs_try_umount | grep -qF "$1" && return 0
    fi
    if_cli show try_umount 2>/dev/null | grep -qF "$1"
}

rd_try_umount_delete() { if_node_write susfs_try_umount "del $1" 2>/dev/null; }
rd_try_umount_delete_all() {
    if [ -e "$(if_root)/proc/susfs_try_umount" ]; then : >"$(if_root)/proc/susfs_try_umount"; fi
}
