#!/bin/sh
# 设备全新安装场景：无 state/ 目录时所有入口必须自建（回归：set_bundle 报 No such file）
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
T=$(mktemp -d)
# 模拟装完的模块目录：只有 config 与 module.prop，没有 state/
mkdir -p "$T/config" "$T/procroot/proc" "$T/lib/ko"
cp "$ROOT/module/module.prop" "$T/module.prop"
printf 'auto_load=1\n' >"$T/config/config.ini"
printf '/data/adb/x\n' >"$T/config/sus_path.txt"
touch "$T/lib/ko/susfs_guard_lkm-android15-6.6.ko" "$T/procroot/proc/susfs_path" "$T/procroot/proc/susfs_hide_modules"
printf '6.6.75-android15-8' >"$T/rel"
export MODDIR="$T" SM_LIB="$ROOT/module/lib"
export IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE="" KMI_RELEASE_FILE="$T/rel"
[ ! -d "$T/state" ] && assert_ok 0 "fresh install has no state dir" || assert_ok 1 "fresh install has no state dir"

# ctl.sh get/set bundle 全程自建
sh "$ROOT/module/lib/web/ctl.sh" get_bundle >"$T/b1" 2>"$T/err1"
[ -s "$T/err1" ] && assert_ok 1 "get_bundle stderr empty: $(cat "$T/err1")" || assert_ok 0 "get_bundle no stderr"
assert_dir "$T/state" "state created by ctl.sh"
sh "$ROOT/module/lib/web/ctl.sh" set_bundle "$(cat "$T/b1")"
assert_contains "$(cat "$T/config/config.ini")" "auto_load=1" "set_bundle wrote config back"
assert_contains "$(cat "$T/config/sus_path.txt")" "/data/adb/x" "set_bundle wrote sus_path back"

# load.sh / apply.sh 在无 state 下也能跑
sh "$ROOT/module/load.sh" >/dev/null 2>&1; rc=$?
assert_ok "$rc" "load.sh works without pre-existing state"
AUTOLOAD=0 sh "$ROOT/module/apply.sh" >/dev/null 2>&1; rc=$?
case "$rc" in 0|1|5) assert_ok 0 "apply.sh works (rc=$rc)" ;; *) assert_ok 1 "apply.sh rc=$rc" ;; esac
rm -rf "$T"; finish
