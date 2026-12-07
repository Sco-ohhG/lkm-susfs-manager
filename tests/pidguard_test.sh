#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/cfg.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/config"
printf 'enabled=1\ntarget_uids=1000-10100\ntarget_comms=lsps*,top\n' >"$T/config/pid_guard.conf"
export MODDIR="$T"
. "$ROOT/module/lib/kernel/kmi.sh"
. "$ROOT/module/lib/pidguard/pid_guard.sh"
assert_ok "$(pg_conf_validate; echo $?)" "valid conf"
printf 'target_uids=1000..10100\nenabled=1\n' >"$T/config/pid_guard.conf"
assert_eq "$(pg_conf_validate; echo $?)" "1" "bad uids rejected"
printf 'target_comms=bad cmd\nenabled=1\n' >"$T/config/pid_guard.conf"
assert_eq "$(pg_conf_validate; echo $?)" "1" "space in comm rejected"
h=$(pg_conf_hash); [ -n "$h" ] && assert_ok 0 "hash non-empty" || assert_ok 1 "hash non-empty"
# ko 路径按 major.minor（C3 回归钉）
export KMI_RELEASE_FILE="$T/rel"; printf '6.6.75-android15-8' >"$T/rel"
mkdir -p "$T/lib/ko/pid_guard/6.6"; touch "$T/lib/ko/pid_guard/6.6/generic_pid_guard.ko"
assert_eq "$(pg_ko_of)" "$T/lib/ko/pid_guard/6.6/generic_pid_guard.ko" "ko path major.minor"
# 装载回退链：无 ksud 时走 insmod（I4）
mkdir -p "$T/stub"
printf '#!/bin/sh\nexit 0\n' >"$T/stub/insmod"; chmod +x "$T/stub/insmod"
printf 'enabled=1\ntarget_uids=1000-10100\ntarget_comms=top\n' >"$T/config/pid_guard.conf"
PATH="$T/stub:$PATH" pg_apply >/dev/null 2>&1
assert_contains "$(cat "$T/state/pid_guard.status")" "loaded" "insmod fallback loads"
printf 'enabled=0\ntarget_uids=\ntarget_comms=\n' >"$T/config/pid_guard.conf"
assert_ok "$(pg_apply; echo $?)" "disabled -> clean no-op"
# 校验失败必须写 status（回归：设备上 conf 被污染时 status 不存在无法诊断）
printf 'enabled=garbage\n' >"$T/config/pid_guard.conf"
rm -f "$T/state/pid_guard.status"
pg_apply >/dev/null 2>&1 || true
assert_file "$T/state/pid_guard.status"
assert_contains "$(cat "$T/state/pid_guard.status")" "result=invalid_conf" "invalid conf writes status"
rm -rf "$T"; finish
