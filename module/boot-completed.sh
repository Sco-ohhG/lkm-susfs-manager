#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# KSU 系主路径：应用规则并清除守卫。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh"
. "$MODDIR/lib/core/state.sh"
sm_init
. "$MODDIR/lib/core/log.sh"
[ "$(getprop persist.sys.safemode 2>/dev/null)" = 1 ] && exit 0
AUTOLOAD=1 /system/bin/sh "$MODDIR/apply.sh"
rc=$?
case "$rc" in
0) bg_clear ;;
1|5) bg_clear ;;
3) log_line "$MODDIR/state/apply.log" "apply skipped (rc=3)，保留守卫" ;;
esac
exit "$rc"
