#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
. "$ROOT/module/lib/core/log.sh"

T=$(mktemp -d)
sm_init "$T"
assert_dir "$T/state/ledger"
assert_dir "$T/state/runtime"

sm_lock acquire
rc=0; sm_lock acquire || rc=$?
assert_eq "$rc" "1" "second acquire fails"
sm_lock release
sm_lock acquire
assert_ok 0 "re-acquire after release"
sm_lock release

log_line "$T/e.log" "hello"
assert_file "$T/e.log"
out=$(sm_errno_of "ksu_susfs: exit with errno=13 permission")
assert_eq "$out" "13" "errno extracted"
out=$(sm_errno_of "ksu_susfs: Errno 2 No such file")
assert_eq "$out" "2" "errno alt form"
out=$(sm_errno_of "no errno here")
assert_eq "$out" "" "no errno -> empty"
rm -rf "$T"
finish
