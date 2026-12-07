# SPDX-License-Identifier: GPL-3.0-only
# AVC 日志伪装：CLI 优先，回退 /proc/susfs_avc_spoof 节点，写后确认。
# shellcheck shell=sh
sp_avc_apply() {
    if if_cli enable_avc_log_spoofing "$1" 2>/dev/null; then return 0; fi
    if_node_write susfs_avc_spoof "$1" || return 1
    if_node_read susfs_avc_spoof | grep -q "^$1\$"
}
