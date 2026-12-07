#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/bin"
cat >"$T/bin/fake_ksu" <<'FAKE'
#!/bin/sh
case "$1" in
show) echo "susfs version 1.5.3" ; exit 0 ;;
add_sus_path) echo "errno=0"; exit 0 ;;
*) echo "errno=22"; exit 22 ;;
esac
FAKE
chmod +x "$T/bin/fake_ksu"
export IF_BIN_OVERRIDE="$T/bin/fake_ksu" IF_FAKE_ROOT="$T/procroot"
. "$ROOT/module/lib/kernel/iface.sh"

assert_eq "$(if_bin)" "$T/bin/fake_ksu" "override wins"
assert_ok "$(if_cli show version; echo $?)" "cli ok"
if_cli badcmd 2>/dev/null; assert_eq "$(sm_errno_of "$IF_LAST_ERR")" "22" "errno captured"

mkdir -p "$T/procroot/proc"
: >"$T/procroot/proc/susfs_path"
if_node_write susfs_path "add /data/adb/x"
assert_contains "$(if_node_read susfs_path)" "add /data/adb/x" "node write/read via fake root"
assert_eq "$(if_kind)" "builtin" "fake proc only -> builtin"
mkdir -p "$T/procroot/sys/module/susfs_guard_lkm"
assert_eq "$(if_kind)" "lkm" "sysfs dir -> lkm"
assert_ok "$(if_ready; echo $?)" "ready when lkm"
rm -rf "$T"; finish
