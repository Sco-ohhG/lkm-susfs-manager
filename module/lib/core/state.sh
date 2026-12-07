# SPDX-License-Identifier: GPL-3.0-only
# 状态目录：账本（boot_id 失效）与 boot-guard 三态。
# shellcheck shell=sh
st_boot_id() {
    _sb_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
    if [ -n "$_sb_id" ]; then printf '%s' "$_sb_id"; return 0; fi
    printf '%s-%s' "$(cat /proc/sys/kernel/osrelease 2>/dev/null)" \
        "$(cut -d' ' -f1 /proc/uptime 2>/dev/null)"
}

st_ledger_file() { printf '%s/%s.txt' "$LEDGER" "$1"; }

st_ledger_add() {
    _sl_b=$(st_boot_id)
    printf '%s %s\n' "$_sl_b" "$2" >>"$(st_ledger_file "$1")" 2>/dev/null
}

st_ledger_has() {
    _sl_b=$(st_boot_id)
    grep -q "^$_sl_b $2\$" "$(st_ledger_file "$1")" 2>/dev/null
}

st_ledger_list() {
    _sl_b=$(st_boot_id)
    grep "^$_sl_b " "$(st_ledger_file "$1")" 2>/dev/null | cut -d' ' -f2-
}

st_ledger_clear() { : >"$(st_ledger_file "$1")" 2>/dev/null; }

st_counter() {
    _sc_f=$STATE/cnt_$1
    case "$2" in
    get)
        _sc_v=$(cat "$_sc_f" 2>/dev/null)
        [ -n "$_sc_v" ] || _sc_v=0
        printf '%s' "$_sc_v" ;;
    incr) _sc_v=$(st_counter "$1" get); printf '%s\n' "$((_sc_v + 1))" >"$_sc_f" ;;
    reset) printf '0\n' >"$_sc_f" ;;
    esac
}

# 压缩账本：只保留当前 boot 的行（防无限增长）
st_ledger_compact() {
    _slc_f=$(st_ledger_file "$1")
    [ -f "$_slc_f" ] || return 0
    _slc_b=$(st_boot_id)
    if grep "^$_slc_b " "$_slc_f" 2>/dev/null >"$_slc_f.tmp"; then
        mv "$_slc_f.tmp" "$_slc_f"
    else
        rm -f "$_slc_f"
    fi
}

bg_mark() { st_boot_id >"$STATE/boot_guard.pending" 2>/dev/null; }
bg_keep_pause() { : >"$STATE/boot_guard.pause" 2>/dev/null; }
bg_clear() { rm -f "$STATE/boot_guard.pending" "$STATE/boot_guard.pause" 2>/dev/null; }

# pending 的 boot_id 与当前不同 → 上次启动未完成：计数并暂停；累计失败≥3 持续暂停
bg_should_pause() {
    [ -f "$STATE/boot_guard.pause" ] && return 1
    if [ -f "$STATE/boot_guard.pending" ]; then
        _sb_p=$(cat "$STATE/boot_guard.pending" 2>/dev/null)
        if [ "$_sb_p" != "$(st_boot_id)" ]; then
            _sb_f=$(st_counter fails get)
            if [ "$_sb_f" -ge 3 ]; then return 1; fi
            st_counter fails incr
            return 1
        fi
        return 0
    fi
    return 0
}
