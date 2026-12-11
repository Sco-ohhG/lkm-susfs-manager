#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/config" "$T/procroot/proc" "$T/lib/ko"
touch "$T/lib/ko/susfs_guard_lkm-android15-6.6.ko"
touch "$T/procroot/proc/susfs_path" "$T/procroot/proc/susfs_hide_modules"
printf 'auto_load=1\n' >"$T/config/config.ini"
printf '/data/adb/x\n' >"$T/config/sus_path.txt"
export MODDIR="$T" SM_LIB="$ROOT/module/lib"
export IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE=""
printf '6.6.75-android15-8' >"$T/rel"; export KMI_RELEASE_FILE="$T/rel"
sh "$ROOT/module/lib/web/ctl.sh" status >"$T/st"
assert_contains "$(cat "$T/st")" "kmi=android15-6.6" "status reports kmi"
assert_contains "$(cat "$T/st")" "sus_path_local=1" "local rule count"
sh "$ROOT/module/lib/web/ctl.sh" get_bundle >"$T/b1"
# 7 段：config.ini + 六域；首段解码即 config.ini 内容
printf 'eHl6\n' | base64 >/dev/null  # noop
plain=$(printf '%s' "$(cat "$T/b1")" | base64 -d)
assert_eq "$(printf '%s' "$plain" | tr '|' '\n' | grep -c .)" "7" "bundle has 7 segments"
first_seg=$(printf '%s' "$plain" | tr '|' '\n' | head -n 1)
first_b64=${first_seg#*:}
assert_contains "$(printf '%s' "$first_b64" | base64 -d)" "auto_load=1" "first segment is config.ini"
sh "$ROOT/module/lib/web/ctl.sh" set_bundle "$(cat "$T/b1")"
assert_contains "$(cat "$T/config/config.ini")" "auto_load=1" "config.ini written back"
assert_contains "$(cat "$T/config/sus_path.txt")" "/data/adb/x" "sus_path written back"
sh "$ROOT/module/lib/web/ctl.sh" get_bundle >"$T/b2"
assert_eq "$(cat "$T/b1")" "$(cat "$T/b2")" "bundle roundtrip stable"
# purge_rules：全表清空
mkdir -p "$T/procroot/proc"
for f in susfs_path susfs_hide_modules susfs_map susfs_hide_mounts susfs_try_umount; do printf 'path=/x\nadd /y\n' >"$T/procroot/proc/$f" 2>/dev/null; done
out=$(sh "$ROOT/module/lib/web/ctl.sh" purge_rules)
assert_contains "$out" "PURGED" "purge runs"
assert_eq "$(grep -c '^path=' "$T/procroot/proc/susfs_path")" "0" "sus_path table emptied"
rc=0; sh "$ROOT/module/lib/web/ctl.sh" set_bundle "AAAA|BBBB" >/dev/null 2>&1 || rc=$?
assert_eq "$rc" "2" "wrong segment count rejected"
rm -rf "$T"; finish
