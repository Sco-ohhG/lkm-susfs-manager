#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
T=$(mktemp -d); sm_init "$T"
export MODDIR="$T"
. "$ROOT/module/lib/web/rollback.sh"
assert_eq "$(rb_decide 0 0 0 v1)" "skip" "no prev -> skip"
rb_track_fail; rb_track_fail; rb_track_fail
assert_eq "$(rb_decide 1 0 3 100)" "rollback" "3 fails + prev -> rollback"
rb_track_ok
assert_eq "$(rb_decide 1 1 0 100)" "skip" "ok resets counter"
assert_eq "$(rb_decide 1 0 3 999)" "skip" "version mismatch -> skip"
rm -rf "$T"; finish
