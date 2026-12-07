#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/cfg.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/config"
printf 'enabled=1\ntarget_uids=1000-10100\ntarget_comms=lsps*,top\n' >"$T/config/pid_guard.conf"
export MODDIR="$T"
. "$ROOT/module/lib/pidguard/pid_guard.sh"
assert_ok "$(pg_conf_validate; echo $?)" "valid conf"
printf 'target_uids=1000..10100\nenabled=1\n' >"$T/config/pid_guard.conf"
assert_eq "$(pg_conf_validate; echo $?)" "1" "bad uids rejected"
printf 'target_comms=bad cmd\nenabled=1\n' >"$T/config/pid_guard.conf"
assert_eq "$(pg_conf_validate; echo $?)" "1" "space in comm rejected"
h=$(pg_conf_hash); [ -n "$h" ] && assert_ok 0 "hash non-empty" || assert_ok 1 "hash non-empty"
printf 'enabled=0\ntarget_uids=\ntarget_comms=\n' >"$T/config/pid_guard.conf"
assert_ok "$(pg_apply; echo $?)" "disabled -> clean no-op"
rm -rf "$T"; finish
