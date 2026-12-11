#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
T=$(mktemp -d); sm_init "$T"; export MODDIR="$T"
. "$ROOT/module/lib/rules/timing.sh"

# timing_prune：低延迟模式下只保留必要路径
out=$(timing_prune sus_path "/data/adb" "/data/local/tmp/bin" "/system/xbin/su" "/sbin/magisk" "/data/magisk")
assert_eq "$(printf '%s\n' "$out" | grep -c .)" "4" "keeps adb core + su/magisk targets"
assert_contains "$out" "/data/adb"
assert_contains "$out" "/system/xbin/su"
# su/magisk 后缀的探测目标必须保留（不隐藏 = 直接检测到 root）
assert_contains "$out" "/sbin/magisk"
# 非 su 的杂项目录被剪掉
assert_eq "$(printf '%s\n' "$out" | grep -c 'data/local/tmp' || true)" "0" "tmp dir pruned"
# timing_safe=0 时原样通过
TIMING_SAFE=0
out2=$(timing_prune sus_path "/data/local/tmp/bin")
assert_contains "$out2" "/data/local/tmp/bin" "off mode keeps all"
# 严格档：仅保留 /data/adb 系，其余域全剪
TIMING_SAFE=2
out3=$(timing_prune sus_path "/data/adb" "/system/xbin/su")
assert_eq "$(printf '%s\n' "$out3" | grep -c .)" "1" "strict keeps only /data/adb"
out4=$(timing_prune sus_mount "/data/mnt" "/data/adb")
assert_eq "$out4" "" "strict prunes mount domain entirely"
TIMING_SAFE=1
rm -rf "$T"; finish
