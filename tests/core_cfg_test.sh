#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/cfg.sh"
T=$(mktemp -d); sm_init "$T"
CFG="$T/config/config.ini"
printf 'auto_load=1\r\nhide_sus_mnts=1   # inline note\n# full comment\nwatchdog_minutes=5\nauto_load=0\n' >"$CFG"

assert_eq "$(cfg_get auto_load X)" "1" "CR stripped and first key wins"
assert_eq "$(cfg_get hide_sus_mnts X)" "1" "inline comment stripped"
assert_eq "$(cfg_get missing X)" "X" "default when absent"

cfg_set auto_load 0
assert_eq "$(cfg_get auto_load X)" "0" "set rewrites first occurrence"
assert_eq "$(grep -c 'watchdog_minutes=5' "$CFG")" "1" "other lines untouched"

printf 'watchdog_minutes=abc\nauto_load=1\n' >"$CFG"
rc=0; cfg_validate || rc=$?
assert_eq "$rc" "1" "validate rejects bad int"
assert_file "$T/state/cfg_errors"
rm -rf "$T"; finish
