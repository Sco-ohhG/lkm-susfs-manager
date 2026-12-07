#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
. "$ROOT/module/lib/kernel/kmi.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/lib/ko"
for k in android12-5.10 android13-5.10 android13-5.15 android14-5.15 android14-6.1 android15-6.6 android16-6.12 android17-6.18; do
  touch "$T/lib/ko/susfs_guard_lkm-$k.ko"
done
MODDIR=$T; export MODDIR
rel() { printf '%s' "$1" >"$T/rel"; KMI_RELEASE_FILE="$T/rel"; }

rel "6.6.75-android15-8"; assert_eq "$(kmi_select)" "android15-6.6" "android15"
rel "5.15.94-android13-8"; assert_eq "$(kmi_select)" "android13-5.15" "android13 shared minor"
rel "5.15.94-android14-8"; assert_eq "$(kmi_select)" "android14-5.15" "android14 shared minor"
rel "6.1.99-android14-9"; assert_eq "$(kmi_select)" "android14-6.1" "6.1"
rel "6.12.30-android16-6"; assert_eq "$(kmi_select)" "android16-6.12" "6.12"
rel "5.10.157-android12-9"; assert_eq "$(kmi_select)" "android12-5.10" "android12"
rel "6.6.30-custom-foo"
rc=0; kmi_select >/dev/null || rc=$?
assert_eq "$rc" "1" "tagless kernel -> no match"
rel "6.6.75-android18-8"
rc=0; kmi_select >/dev/null || rc=$?
assert_eq "$rc" "1" "unknown android tag -> no match"
rel "6.6.75-android15-8"
FORCE_KMI=android14-5.15; export FORCE_KMI
assert_eq "$(kmi_select)" "android14-5.15" "force"
FORCE_KMI=../../../etc; assert_eq "$(kmi_select)" "android15-6.6" "traversal rejected"
unset FORCE_KMI
assert_eq "$(kmi_ko_of android15-6.6)" "$T/lib/ko/susfs_guard_lkm-android15-6.6.ko" "ko path"
rm -rf "$T"; finish
