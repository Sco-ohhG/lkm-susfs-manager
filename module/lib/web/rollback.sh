# SPDX-License-Identifier: GPL-3.0-only
# WebUI 打不开自动回滚 webroot.prev（决策为纯函数，可测）。
# shellcheck shell=sh
RB_OK=$STATE/ui_ok
RB_FAIL=$STATE/ui_fail

# rb_decide <prev_exists> <ok_count> <fail_count> <version>
rb_decide() {
    [ "$1" = 1 ] || { printf skip; return; }
    [ "$4" = "$(cat "$RB_FAIL.vc" 2>/dev/null)" ] || { printf skip; return; }
    [ "${3:-0}" -ge 3 ] && { printf rollback; return; }
    printf skip
}

rb_track_ok() { printf '0\n' >"$RB_FAIL"; printf '1\n' >"$RB_OK"; }

rb_track_fail() {
    printf '%s' "${VERSIONCODE:-100}" >"$RB_FAIL.vc"
    _rb_n=$(cat "$RB_FAIL" 2>/dev/null); _rb_n=${_rb_n:-0}
    printf '%s\n' "$((_rb_n + 1))" >"$RB_FAIL"
}

rb_maybe_rollback() {
    _rb_vc=$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop" 2>/dev/null | head -n 1)
    _rb_d=$(rb_decide "$([ -d "$MODDIR/webroot.prev" ] && echo 1 || echo 0)" \
        "$(cat "$RB_OK" 2>/dev/null)" "$(cat "$RB_FAIL" 2>/dev/null)" "${_rb_vc:-0}")
    [ "$_rb_d" = rollback ] || return 0
    rm -rf "$MODDIR/webroot"
    mv "$MODDIR/webroot.prev" "$MODDIR/webroot"
    printf '[%s] webroot 回滚到上一版\n' "$(date '+%F %T' 2>/dev/null)" >>"$STATE/rollback.log"
    # description 追加提示（整文件重写，避免 sed -i 平台差异）
    sed 's/^description=.*/&（界面已自动回滚）/' "$MODDIR/module.prop" >"$MODDIR/module.prop.tmp" \
        && mv "$MODDIR/module.prop.tmp" "$MODDIR/module.prop"
    printf '0\n' >"$RB_FAIL"
}
