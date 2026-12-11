#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"; . "$ROOT/module/lib/core/state.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/config" "$T/procroot/proc" "$T/bin" "$T/state"
touch "$T/procroot/proc/susfs_path" "$T/procroot/proc/susfs_hide_modules" "$T/procroot/proc/susfs_hide_mounts"
chmod 000 "$T/procroot/proc/susfs_hide_mounts"   # 模拟 sus_mount 通道不可用
printf 'auto_load=1\nhide_sus_mnts=1\ntiming_safe=0\n' >"$T/config/config.ini"
printf '/data/adb/testmod\n' >"$T/config/sus_path.txt"
printf 'kernelsu\n' >"$T/config/hide_modules.txt"
printf '/data/mnt\n' >"$T/config/sus_mount.txt"
cat >"$T/bin/ksu_susfs_good" <<'FAKE'
#!/bin/sh
case "$1" in
show) echo ok; exit 0 ;;
add_sus_path) printf 'path=%s dev=0 ino=0\n' "$2" >>"$IF_FAKE_ROOT/proc/susfs_path"; exit 0 ;;
add_sus_mount) echo "errno=22"; exit 22 ;;
*) exit 0 ;;
esac
FAKE
chmod +x "$T/bin/ksu_susfs_good"
export MODDIR="$T" SM_LIB="$ROOT/module/lib"
export IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE="$T/bin/ksu_susfs_good"
printf '6.6.75-android15-8' >"$T/rel"; export KMI_RELEASE_FILE="$T/rel"
sh "$ROOT/module/apply.sh" >"$T/out" 2>&1; rc=$?
assert_eq "$rc" "5" "partial failure -> rc 5"
assert_contains "$(cat "$T/out")" "FAIL 1" "fail counted"
assert_file "$T/state/ledger/sus_path.txt"
assert_file "$T/state/ledger/hide_modules.txt"
# glob 防护：字面 /* 不得被展开成多条路径
printf '/*\n' >"$T/config/glob.txt" 2>/dev/null || true
out=$(sh "$ROOT/module/apply.sh" 2>&1 || true)
assert_contains "$out" "OK: apply 完成" "apply completes with glob entry present"
rm -f "$T/config/glob.txt"
# 回归：本地删光配置后，旧下发规则必须收回（sus_path_kernel 回落，用户实机场景）
printf '/data/local/tmp/bin\n' >"$T/config/sus_path.txt"
TIMING_SAFE=1 sh "$ROOT/module/apply.sh" >/dev/null 2>&1 || true
n_before=$(grep -c . "$T/procroot/proc/susfs_path")
: >"$T/config/sus_path.txt"
TIMING_SAFE=2 sh "$ROOT/module/apply.sh" >/dev/null 2>&1 || true
n_after=$(grep -c . "$T/procroot/proc/susfs_path")
[ "$n_after" -lt "$n_before" ] && assert_ok 0 "old rules reclaimed ($n_before->$n_after)" || assert_ok 1 "old rules reclaimed ($n_before->$n_after)"
# 全成功场景
rm "$T/config/sus_mount.txt"
sh "$ROOT/module/apply.sh" >"$T/out2" 2>&1; rc=$?
assert_eq "$rc" "0" "all success -> rc 0"
rm -rf "$T"; finish
