# SPDX-License-Identifier: GPL-3.0-only
# sus_map 域：/proc/susfs_map（mmap 隐藏，内核上限 64）。
# shellcheck shell=sh
rd_sus_map_push() { if_node_write susfs_map "add $1"; }
rd_sus_map_confirm() { if_node_read susfs_map | awk -v p="$1" '$1==p{f=1} END{exit !f}'; }
rd_sus_map_delete() { if_node_write susfs_map "del $1"; }
rd_sus_map_delete_all() {
    if_node_read susfs_map | grep -v '^#' \
        | while IFS= read -r _m; do rd_sus_map_delete "$_m"; done
}
