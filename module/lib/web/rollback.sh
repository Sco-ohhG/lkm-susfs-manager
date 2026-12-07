# SPDX-License-Identifier: GPL-3.0-only
# WebUI 自动回滚：新版本连续 3 个 boot 未被打开则回滚 webroot.prev（决策为纯函数，可测）。
# shellcheck shell=sh
RB_OK=$STATE/ui_ok
RB_FAIL=$STATE/ui_fail

# rb_decide <prev_exists> <ok_opened> <fail_count> <version>
rb_decide() {
    [ "$1" = 1 ] || { printf skip; return; }
    [ "${2:-0}" = 1 ] && { printf skip; return; }
    [ "${3:-0}" -ge 3 ] && { printf rollback; return; }
    printf skip
}

# 前端打开成功时经 ctl.sh rb_ok 调用
rb_track_ok() {
    printf '1\n' >"$RB_OK"
    printf '0\n' >"$RB_FAIL"
}

# 每次 post-fs-data 调用：版本变化重置；本 boot 前端未打开则计数
rb_boot_tick() {
    _rb_vc=$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop" 2>/dev/null | head -n 1)
    _rb_vc=${_rb_vc:-0}
    if [ "$(cat "$RB_FAIL.vc" 2>/dev/null)" != "$_rb_vc" ]; then
        printf '%s' "$_rb_vc" >"$RB_FAIL.vc"
        rm -f "$RB_OK"
        printf '0\n' >"$RB_FAIL"
    fi
    [ -f "$RB_OK" ] && return 0
    _rb_n=$(cat "$RB_FAIL" 2>/dev/null); _rb_n=${_rb_n:-0}
    printf '%s\n' "$((_rb_n + 1))" >"$RB_FAIL"
}

rb_maybe_rollback() {
    rb_boot_tick
    _rb_vc=$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop" 2>/dev/null | head -n 1)
    _rb_d=$(rb_decide "$([ -d "$MODDIR/webroot.prev" ] && echo 1 || echo 0)" \
        "$(cat "$RB_OK" 2>/dev/null)" "$(cat "$RB_FAIL" 2>/dev/null)" "${_rb_vc:-0}")
    [ "$_rb_d" = rollback ] || return 0
    rm -rf "$MODDIR/webroot"
    mv "$MODDIR/webroot.prev" "$MODDIR/webroot"
    printf '[%s] webroot 回滚到上一版\n' "$(date '+%F %T' 2>/dev/null)" >>"$STATE/rollback.log"
    sed 's/^description=.*/&（界面已自动回滚）/' "$MODDIR/module.prop" >"$MODDIR/module.prop.tmp" \
        && mv "$MODDIR/module.prop.tmp" "$MODDIR/module.prop"
    printf '1\n' >"$RB_OK"
}
