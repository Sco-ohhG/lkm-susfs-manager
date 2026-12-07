#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
T=$(mktemp -d); sm_init "$T"
export MODDIR="$T"
. "$ROOT/module/lib/web/rollback.sh"
assert_eq "$(rb_decide 0 0 0 v1)" "skip" "no prev -> skip"
assert_eq "$(rb_decide 1 1 3 100)" "skip" "opened -> skip"
assert_eq "$(rb_decide 1 0 3 100)" "rollback" "3 boots unopened + prev -> rollback"
assert_eq "$(rb_decide 1 0 2 100)" "skip" "2 boots -> skip"
# boot tick 语义：未打开累计，打开清零
rb_boot_tick; rb_boot_tick
assert_eq "$(cat "$RB_FAIL")" "2" "ticks accumulate"
rb_track_ok
rb_boot_tick
assert_eq "$(cat "$RB_FAIL")" "0" "opened resets ticks"
rm -rf "$T"; finish
