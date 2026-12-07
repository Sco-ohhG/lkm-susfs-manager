#!/bin/sh
# 极简 POSIX 断言 harness；ROOT 指向仓库根
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAILS=0; CASES=0
assert_eq() { CASES=$((CASES+1)); [ "$1" = "$2" ] && return 0
  echo "FAIL: [$1] != [$2] ($3)"; FAILS=$((FAILS+1)); }
assert_ok() { CASES=$((CASES+1)); [ "$1" = "0" ] && return 0
  echo "FAIL: expected rc=0 ($2)"; FAILS=$((FAILS+1)); }
assert_dir() { CASES=$((CASES+1)); [ -d "$1" ] && return 0
  echo "FAIL: no dir $1"; FAILS=$((FAILS+1)); }
assert_file() { CASES=$((CASES+1)); [ -f "$1" ] && return 0
  echo "FAIL: no file $1"; FAILS=$((FAILS+1)); }
assert_contains() { CASES=$((CASES+1)); case "$1" in *"$2"*) return 0 ;; esac
  echo "FAIL: [$1] lacks [$2] ($3)"; FAILS=$((FAILS+1)); }
finish() { echo "cases=$CASES fails=$FAILS"; [ "$FAILS" = 0 ] && exit 0 || exit 1; }
