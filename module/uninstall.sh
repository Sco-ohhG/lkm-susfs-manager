#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 清理：账本规则卸除、pid_guard 卸载、状态目录删除。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh" 2>/dev/null
if command -v re_clear_owned >/dev/null 2>&1; then
    for d in sus_path sus_mount sus_map try_umount; do re_clear_owned "$d" 2>/dev/null; done
fi
command -v ksud >/dev/null 2>&1 && ksud rmmod generic_pid_guard >/dev/null 2>&1
rmmod susfs_guard_lkm 2>/dev/null
rm -rf /data/adb/modules/susfs_manager/state
exit 0
