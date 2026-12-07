#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"; . "$ROOT/module/lib/core/state.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/bin" "$T/lib/ko"
cat >"$T/bin/susfs_insmod" <<'FAKE'
#!/bin/sh
echo "args: $*" >>"$LOAD_LOG"
exit 0
FAKE
chmod +x "$T/bin/susfs_insmod"
LOAD_LOG="$T/loadlog"
export LOAD_LOG
touch "$T/lib/ko/susfs_guard_lkm-android15-6.6.ko"
printf '6.6.75-android15-8' >"$T/rel"
export KMI_RELEASE_FILE="$T/rel" MODDIR="$T" LOAD_INSMOD_OVERRIDE="$T/bin/susfs_insmod"
IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE=""
export IF_FAKE_ROOT IF_BIN_OVERRIDE
. "$ROOT/module/lib/kernel/kmi.sh"
. "$ROOT/module/lib/kernel/iface.sh"
. "$ROOT/module/lib/kernel/load.sh"
assert_ok "$(load_needed; echo $?)" "load needed when no lkm"
mkdir -p "$T/procroot/sys/module/susfs_guard_lkm"
assert_eq "$(load_needed; echo $?)" "1" "not needed when lkm present"
rm -rf "$T/procroot/sys"
rc=0; load_lkm >/dev/null || rc=$?
assert_eq "$rc" "0" "load succeeds"
assert_contains "$(cat "$LOAD_LOG")" "expose_proc=1" "insmod params"
assert_contains "$(cat "$LOAD_LOG")" "android15-6.6" "correct ko chosen"
# 上游加载器让位（依赖 /data/adb 环境路径，设备端验证）
rm -rf "$T"; finish
