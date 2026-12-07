#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# Magisk 无 boot-completed：在此应用规则；KernelSU 系跳过防重复。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh"
. "$MODDIR/lib/core/state.sh"
sm_init
. "$MODDIR/lib/core/log.sh"
command -v ksud >/dev/null 2>&1 && exit 0
AUTOLOAD=1 /system/bin/sh "$MODDIR/apply.sh"; rc=$?
case "$rc" in 0|1|5) bg_clear ;; esac
# LKM 掉线看护：watchdog_minutes=0 关闭
. "$MODDIR/lib/core/cfg.sh"
cfg_file "$CONFIG/config.ini"
WD=$(cfg_get watchdog_minutes 0)
case "$WD" in ''|*[!0-9]*) WD=0 ;; esac
if [ "$WD" -gt 0 ]; then
    (
        while :; do
            sleep $((WD * 60)) 2>/dev/null || exit 0
            if [ ! -d /sys/module/susfs_guard_lkm ] && [ ! -e /proc/susfs_path ]; then
                /system/bin/sh "$MODDIR/load.sh" >/dev/null 2>&1
                /system/bin/sh "$MODDIR/apply.sh" >/dev/null 2>&1
            fi
        done
    ) &
fi
exit "$rc"
