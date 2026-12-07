# SPDX-License-Identifier: GPL-3.0-only
# 统一规则引擎：校验→下发→回读确认→记账。域需提供 rd_<dom>_push/confirm/delete/delete_all。
# shellcheck shell=sh
RE_LOG=$STATE/apply.log

re_validate_path() {
    case "$1" in ''|*[!A-Za-z0-9/._-]*) return 1 ;; esac
    case "$1" in /*) return 0 ;; *) return 1 ;; esac
}

re_validate_module() {
    case "$1" in ''|*[!A-Za-z0-9._-]*) return 1 ;; esac
    return 0
}

re_apply() {
    _ra_dom=$1; shift
    _ra_ok=0; _ra_fail=0; _ra_skip=0
    for _ra_e in "$@"; do
        [ -z "$_ra_e" ] && continue
        case "$_ra_dom" in
        hide_modules) re_validate_module "$_ra_e" || { _ra_skip=$((_ra_skip+1)); continue; } ;;
        *) re_validate_path "$_ra_e" || { _ra_skip=$((_ra_skip+1)); log_line "$RE_LOG" "SKIP invalid: $_ra_e"; continue; } ;;
        esac
        if st_ledger_has "$_ra_dom" "$_ra_e" && "rd_${_ra_dom}_confirm" "$_ra_e"; then
            continue
        fi
        if "rd_${_ra_dom}_push" "$_ra_e"; then
            if "rd_${_ra_dom}_confirm" "$_ra_e"; then
                st_ledger_add "$_ra_dom" "$_ra_e"
                _ra_ok=$((_ra_ok+1))
            else
                log_line "$RE_LOG" "FAILED $_ra_dom confirm: $_ra_e"
                _ra_fail=$((_ra_fail+1))
            fi
        else
            log_line "$RE_LOG" "FAILED $_ra_dom push: $_ra_e"
            _ra_fail=$((_ra_fail+1))
        fi
    done
    printf 'OK %d FAIL %d SKIP %d\n' "$_ra_ok" "$_ra_fail" "$_ra_skip"
    [ "$_ra_fail" = 0 ]
}

re_clear_owned() {
    _rc_dom=$1
    for _rc_e in $(st_ledger_list "$_rc_dom"); do
        "rd_${_rc_dom}_delete" "$_rc_e" 2>/dev/null
    done
    st_ledger_clear "$_rc_dom"
}

re_clear_all() { "rd_${1}_delete_all"; st_ledger_clear "$1"; }
