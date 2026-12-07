#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 开机早期：只加载 LKM，规则留到 boot-completed。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh"
. "$MODDIR/lib/core/state.sh"
. "$MODDIR/lib/core/cfg.sh"
sm_init
. "$MODDIR/lib/web/rollback.sh"

cfg_file "$CONFIG/config.ini"
[ "$(cfg_get auto_load 1)" = 1 ] || exit 0

rb_maybe_rollback

[ "$(getprop persist.sys.safemode 2>/dev/null)" = 1 ] && { bg_keep_pause; exit 0; }
bg_should_pause || { bg_keep_pause; exit 0; }
bg_mark

if command -v timeout >/dev/null 2>&1; then
    timeout 30 /system/bin/sh "$MODDIR/load.sh"
else
    /system/bin/sh "$MODDIR/load.sh"
fi
