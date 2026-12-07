#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 清理：账本规则卸除、pid_guard 卸载、LKM 卸载、状态目录删除。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
SM_LIB="$MODDIR/lib"
. "$SM_LIB/core/env.sh" 2>/dev/null
. "$SM_LIB/core/state.sh" 2>/dev/null
. "$SM_LIB/kernel/iface.sh" 2>/dev/null
. "$SM_LIB/rules/engine.sh" 2>/dev/null
. "$SM_LIB/rules/sus_path.sh" 2>/dev/null
. "$SM_LIB/rules/sus_mount.sh" 2>/dev/null
. "$SM_LIB/rules/sus_map.sh" 2>/dev/null
. "$SM_LIB/rules/try_umount.sh" 2>/dev/null
. "$SM_LIB/rules/hide_modules.sh" 2>/dev/null
for d in sus_path sus_mount sus_map try_umount; do re_clear_owned "$d" 2>/dev/null; done
re_clear_owned hide_modules 2>/dev/null
command -v ksud >/dev/null 2>&1 && ksud rmmod generic_pid_guard >/dev/null 2>&1
rmmod generic_pid_guard 2>/dev/null
rmmod susfs_guard_lkm 2>/dev/null
rm -rf /data/adb/modules/susfs_manager/state
exit 0
