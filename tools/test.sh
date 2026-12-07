#!/bin/sh
# 跑全部 tests/*_test.sh
set -u
cd "$(dirname "$0")/.."
rc=0
for t in tests/*_test.sh; do
  [ -f "$t" ] || { echo "no tests"; exit 0; }
  printf '== %s ==\n' "$t"
  sh "$t" || rc=1
done
exit $rc
