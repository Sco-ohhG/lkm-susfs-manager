# SPDX-License-Identifier: GPL-3.0-only
# KEY=VALUE 解析：唯一实现，绝不 source。剥 CR、剥行内注释、取首条。
# shellcheck shell=sh
CFG_FILE=

cfg_file() { CFG_FILE=${1:-$CONFIG/config.ini}; }

cfg_get() {
    _cg_key=$1; _cg_def=${2:-}
    [ -n "$CFG_FILE" ] || CFG_FILE=$CONFIG/config.ini
    # 设备端 toybox sed 对 BRE 组量词（\{0,1\}）兼容性差，统一用 grep+cut 原语
    _cg_v=$(grep -E "^${_cg_key}=" "$CFG_FILE" 2>/dev/null | head -n 1 \
        | cut -d= -f2- | sed 's/[[:space:]]*#.*$//;s/[[:space:]]*$//;s/\r$//')
    case "$_cg_v" in
    '') printf '%s' "$_cg_def" ;;
    *) printf '%s' "$_cg_v" ;;
    esac
}

cfg_set() {
    _cs_key=$1; _cs_val=$2
    [ -n "$CFG_FILE" ] || CFG_FILE=$CONFIG/config.ini
    _cs_tmp=$CFG_FILE.tmp.$$
    touch "$CFG_FILE" 2>/dev/null || return 1
    if grep -q "^${_cs_key}=" "$CFG_FILE"; then
        sed "s/^${_cs_key}=.*/${_cs_key}=${_cs_val}/" "$CFG_FILE" >"$_cs_tmp"
    else
        cp "$CFG_FILE" "$_cs_tmp" && printf '%s=%s\n' "$_cs_key" "$_cs_val" >>"$_cs_tmp"
    fi
    mv "$_cs_tmp" "$CFG_FILE"
}

cfg_validate() {
    [ -n "$CFG_FILE" ] || CFG_FILE=$CONFIG/config.ini
    _cv_rc=0
    _cv_errf=$STATE/cfg_errors
    : >"$_cv_errf" 2>/dev/null
    _cv_check_int() {
        _cv_v=$(cfg_get "$1" "$2")
        case "$_cv_v" in ''|*[!0-9]*) printf '%s must be int, got [%s]\n' "$1" "$_cv_v" >>"$_cv_errf"; return 1 ;; esac
    }
    _cv_check_int auto_load 1 || _cv_rc=1
    _cv_check_int watchdog_minutes 0 || _cv_rc=1
    _cv_check_int replace_rules 0 || _cv_rc=1
    _cv_check_int hide_sus_mnts 1 || _cv_rc=1
    _cv_check_int avc_spoof 0 || _cv_rc=1
    _cv_check_int spoof_uname 0 || _cv_rc=1
    _fk=$(cfg_get force_kmi "")
    if [ -n "$_fk" ]; then
        case "$_fk" in *[!A-Za-z0-9._-]*) printf 'force_kmi invalid: %s\n' "$_fk" >>"$_cv_errf"; _cv_rc=1 ;; esac
    fi
    return $_cv_rc
}

# base64 回退链（设备端 toybox/base64/openssl）
cfg_b64enc() {
    if command -v base64 >/dev/null 2>&1; then base64 "$1" 2>/dev/null
    elif command -v openssl >/dev/null 2>&1; then openssl base64 <"$1" 2>/dev/null
    else return 1; fi
}
cfg_b64dec() {
    # 探测必须用合法 base64 输入（非法输入在任何实现下都失败）
    if printf 'eA==\n' | base64 -d >/dev/null 2>&1; then base64 -d "$1"
    elif command -v openssl >/dev/null 2>&1; then openssl base64 -d <"$1" 2>/dev/null
    else return 1; fi
}
