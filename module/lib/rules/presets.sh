# SPDX-License-Identifier: GPL-3.0-only
# 预设路径库：常见 root 痕迹目录。
# shellcheck shell=sh
presets_paths() {
    cat <<'PSEOF'
/data/adb
/data/local/tmp/bin
/system/bin/su
/system/xbin/su
/system/bin/magisk
/sbin/magisk
/system/app/Magisk
/data/magisk
PSEOF
}
presets_list() { printf '%s\n' "默认 root 痕迹目录（8 条）"; }
