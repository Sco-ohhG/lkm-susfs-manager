#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"; . "$ROOT/module/lib/core/state.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/procroot/proc"
: >"$T/procroot/proc/fake"
FAKE_PROC=$T/procroot/proc
rd_test_push() { printf '%s\n' "$1" >>"$FAKE_PROC/fake"; }
rd_test_confirm() { grep -qF "$1" "$FAKE_PROC/fake" 2>/dev/null; }
rd_test_delete() { grep -vF "$1" "$FAKE_PROC/fake" >"$FAKE_PROC/fake.tmp"; mv "$FAKE_PROC/fake.tmp" "$FAKE_PROC/fake"; }
rd_test_delete_all() { : >"$FAKE_PROC/fake"; }
export MODDIR="$T"
. "$ROOT/module/lib/rules/engine.sh"

out=$(re_apply test "/data/adb/x" "/data/adb/y")
assert_contains "$out" "OK 2" "two entries applied"
assert_eq "$(grep -c . "$FAKE_PROC/fake")" "2" "kernel got both"
assert_eq "$(st_ledger_list test | wc -l)" "2" "ledger records both"

out=$(re_apply test "/data/adb/x")
assert_contains "$out" "OK 0" "duplicate skipped"

out=$(re_apply test "/da ta/adb")
assert_contains "$out" "SKIP 1" "invalid path rejected"
out=$(re_apply test "/da|ta")
assert_contains "$out" "SKIP 1" "pipe rejected"
out=$(re_apply test "relative/path")
assert_contains "$out" "SKIP 1" "relative path rejected"

re_clear_owned test
assert_eq "$(grep -c "/data/adb/x" "$FAKE_PROC/fake")" "0" "owned entry deleted"
rd_test_push "/data/adb/x"
re_apply test "/data/adb/x" >/dev/null
re_clear_all test
assert_eq "$(grep -c . "$FAKE_PROC/fake")" "0" "clear_all empties table"
rm -rf "$T"; finish
