#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/procroot/proc"
: >"$T/procroot/proc/susfs_avc_spoof"
: >"$T/procroot/proc/susfs_uname"
export IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE=""
. "$ROOT/module/lib/kernel/iface.sh"
. "$ROOT/module/lib/spoof/avc.sh"
. "$ROOT/module/lib/spoof/uname_cmdline.sh"

sp_avc_apply 1 && assert_eq "$(if_node_read susfs_avc_spoof)" "1" "avc on"
sp_avc_apply 0 && assert_eq "$(if_node_read susfs_avc_spoof)" "0" "avc off"
sp_uname_set "6.1.0-test" "generic" && assert_contains "$(if_node_read susfs_uname)" "6.1.0-test" "uname set confirmed"
sp_uname_clear && assert_contains "$(if_node_read susfs_uname)" "clear" "uname cleared"
rm -rf "$T"; finish
