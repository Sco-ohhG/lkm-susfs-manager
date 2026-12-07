# SPDX-License-Identifier: GPL-3.0-only
# hide_modules 域：/proc/susfs_hide_modules（add/del <name>）。
# shellcheck shell=sh
rd_hide_modules_push() { if_node_write susfs_hide_modules "add $1"; }
rd_hide_modules_confirm() { if_node_read susfs_hide_modules | grep -qw -- "$1"; }
rd_hide_modules_delete() { if_node_write susfs_hide_modules "del $1"; }
rd_hide_modules_delete_all() {
    if_node_read susfs_hide_modules | grep -v '^#' \
        | while IFS= read -r _m; do rd_hide_modules_delete "$_m"; done
}
