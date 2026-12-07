#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/state.sh"
T=$(mktemp -d); sm_init "$T"
BOOTID=$(st_boot_id)
[ -n "$BOOTID" ] && assert_ok 0 "boot_id non-empty" || assert_ok 1 "boot_id non-empty"

st_ledger_add path "/data/adb/xxx"
st_ledger_add path "/data/adb/yyy"
assert_eq "$(st_ledger_has path /data/adb/xxx; echo $?)" "0" "ledger has"
assert_eq "$(st_ledger_list path | wc -l)" "2" "ledger two rows current boot"
printf '%s %s\n' "old-boot-id" "/data/adb/zzz" >>"$T/state/ledger/path.txt"
assert_eq "$(st_ledger_list path | wc -l)" "2" "stale boot rows filtered"
st_ledger_clear path
assert_eq "$(st_ledger_list path | wc -l)" "0" "ledger cleared"

bg_mark
assert_eq "$(bg_should_pause; echo $?)" "0" "marked this boot, no pause"
bg_clear
assert_eq "$(bg_should_pause; echo $?)" "0" "cleared, no pause"
printf '%s\n' "stale-boot" >"$T/state/boot_guard.pending"
assert_eq "$(bg_should_pause; echo $?)" "1" "stale pending -> pause"
bg_clear; st_counter fails reset
st_counter fails incr; st_counter fails incr; st_counter fails incr
assert_eq "$(st_counter fails get)" "3" "counter counts"
printf '%s\n' "stale-boot" >"$T/state/boot_guard.pending"
assert_eq "$(bg_should_pause; echo $?)" "1" "3 fails -> pause"
st_counter fails reset
assert_eq "$(st_counter fails get)" "0" "counter reset"
: >"$T/state/cnt_empty"; assert_eq "$(st_counter empty get)" "0" "empty counter file -> 0"
# 账本压缩：只保留当前 boot 行
st_ledger_add path "/data/adb/keep"
printf '%s %s\n' "old-boot" "/data/adb/stale" >>"$T/state/ledger/path.txt"
st_ledger_compact path
assert_eq "$(wc -l <"$T/state/ledger/path.txt" | tr -d ' ')" "1" "compact keeps current boot only"
rm -rf "$T"; finish
