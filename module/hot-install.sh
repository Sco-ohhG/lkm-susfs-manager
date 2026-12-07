#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 热安装脚本：由 customize.sh 声明，ksud 安装完成后立即执行（免重启生效）。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
SM_LIB="$MODDIR/lib"
. "$SM_LIB/core/env.sh"
sm_init
LOG=$MODDIR/hot-install.log
{
    echo "=== hot install $(date '+%F %T') ==="
    sh "$MODDIR/load.sh" manual
    AUTOLOAD=1 /system/bin/sh "$MODDIR/apply.sh"
    echo "=== hot install rc=$? ==="
} >>"$LOG" 2>&1
exit 0
