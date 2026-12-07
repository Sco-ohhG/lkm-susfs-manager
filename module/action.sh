#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 手动加载+应用+摘要。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
SM_LIB="$MODDIR/lib"
. "$SM_LIB/core/env.sh"
sm_init
echo "==== SUSFS Manager ===="
sh "$MODDIR/load.sh" manual; load_rc=$?
AUTOLOAD=0 /system/bin/sh "$MODDIR/apply.sh"; rc=$?
if [ "$rc" = 0 ] || [ "$rc" = 1 ]; then
    echo "[OK] SUSFS 就绪"
    BIN=$(. "$MODDIR/lib/kernel/iface.sh"; if_bin)
    [ -n "$BIN" ] && "$BIN" show version
    echo "[i] sus_path 内核条数: $(grep -c '^path=' /proc/susfs_path 2>/dev/null)"
    echo "[i] 日志: $MODDIR/state/apply.log"
else
    echo "[!] 应用未完成 rc=$rc（load_rc=$load_rc）"
    tail -n 20 "$MODDIR/state/apply.log" 2>/dev/null
fi
exit "$rc"
