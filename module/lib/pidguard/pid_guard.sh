# SPDX-License-Identifier: GPL-3.0-only
# PID Guard：可选内核组件，按 UID/comm 隐藏探测进程。配置校验→幂等应用。
# shellcheck shell=sh
PG_CONF=$CONFIG/pid_guard.conf

pg_conf_get() {
    grep -E "^$1=" "$PG_CONF" 2>/dev/null | head -n 1 \
        | cut -d= -f2- | sed 's/[[:space:]]*#.*$//;s/[[:space:]]*$//;s/\r$//'
}

pg_conf_validate() {
    _pg_err=$STATE/pg_errors
    : >"$_pg_err" 2>/dev/null
    _pg_e=$(pg_conf_get enabled 0)
    case "$_pg_e" in ''|*[!0-9]*) echo "enabled must be int" >>"$_pg_err"; return 1 ;; esac
    # dash 对 [!...] 含 -/空格的括号解析有兼容性问题，统一用 grep 字符类校验
    _pg_u=$(pg_conf_get target_uids "")
    if [ -n "$_pg_u" ] && printf '%s' "$_pg_u" | grep -q '[^0-9 -]'; then
        echo "target_uids invalid: $_pg_u" >>"$_pg_err"; return 1
    fi
    _pg_c=$(pg_conf_get target_comms "")
    if [ -n "$_pg_c" ] && printf '%s' "$_pg_c" | grep -q '[^A-Za-z0-9_,*]'; then
        echo "target_comms invalid" >>"$_pg_err"; return 1
    fi
    return 0
}

pg_conf_hash() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$PG_CONF" 2>/dev/null | cut -d' ' -f1
    elif command -v md5sum >/dev/null 2>&1; then md5sum "$PG_CONF" 2>/dev/null | cut -d' ' -f1
    else wc -c <"$PG_CONF" 2>/dev/null; fi
}

pg_ko_of() {
    _pg_rel=$(kmi_real_release)
    # 目录按 major.minor 命名（6.6/6.12/…），与 kmi.sh 同法提取
    _pg_mm=$(printf '%s' "$_pg_rel" | cut -d- -f1 | cut -d. -f1,2)
    printf '%s/lib/ko/pid_guard/%s/generic_pid_guard.ko' "$MODDIR" "$_pg_mm"
}

pg_rmmod() {
    command -v ksud >/dev/null 2>&1 && ksud rmmod generic_pid_guard >/dev/null 2>&1
    command -v rmmod >/dev/null 2>&1 && rmmod generic_pid_guard >/dev/null 2>&1
    return 0
}

# 装载：ksud 优先（参数由内核侧解析），回退系统 insmod
pg_load() {
    _pgl_ko=$1; shift
    if command -v ksud >/dev/null 2>&1 && ksud insmod "$_pgl_ko" "$@"; then return 0; fi
    command -v insmod >/dev/null 2>&1 && insmod "$_pgl_ko" "$@"
}

pg_apply() {
    if ! pg_conf_validate; then
        # 校验失败留档；enabled 行非法时自愈重写为 0（保留其他字段）
        {
            printf 'result=invalid_conf\n'
            cat "$STATE/pg_errors" 2>/dev/null
        } >"$STATE/pid_guard.status"
        _pg_e=$(pg_conf_get enabled "")
        case "$_pg_e" in
        ''|*[!0-9]*)
            if grep -qE '^enabled=' "$PG_CONF" 2>/dev/null; then
                sed 's/^enabled=.*/enabled=0/' "$PG_CONF" >"$PG_CONF.tmp" \
                    && mv "$PG_CONF.tmp" "$PG_CONF"
            else
                printf 'enabled=0\n' >>"$PG_CONF"
            fi
            {
                printf 'result=recovered\n'
                printf 'note=enabled reset to 0, re-enable after fixing config\n'
            } >"$STATE/pid_guard.status"
            return 0
            ;;
        esac
        return 2
    fi
    if [ "$(pg_conf_get enabled 0)" != 1 ]; then
        pg_rmmod
        rm -f "$STATE/pid_guard.hash" "$STATE/pid_guard.status"
        return 0
    fi
    _pg_ko=$(pg_ko_of)
    if [ ! -f "$_pg_ko" ]; then printf 'result=ko_missing\n' >"$STATE/pid_guard.status"; return 3; fi
    _pg_h=$(pg_conf_hash)
    if [ "$_pg_h" = "$(cat "$STATE/pid_guard.hash" 2>/dev/null)" ] && [ -f "$STATE/pid_guard.status" ]; then
        return 0
    fi
    pg_rmmod
    if pg_load "$_pg_ko" "uids=$(pg_conf_get target_uids)" "comms=$(pg_conf_get target_comms)" \
        >"$STATE/pid_guard.status" 2>&1; then
        printf 'result=loaded\nkmi=%s\nhash=%s\n' "$(kmi_real_release)" "$_pg_h" >>"$STATE/pid_guard.status"
        printf '%s' "$_pg_h" >"$STATE/pid_guard.hash"
        return 0
    fi
    printf 'result=failed\n' >>"$STATE/pid_guard.status"
    return 1
}
