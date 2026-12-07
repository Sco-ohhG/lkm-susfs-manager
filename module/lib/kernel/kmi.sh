# SPDX-License-Identifier: GPL-3.0-only
# KMI 匹配：按 osrelease 的 android 标签 + 内核版本（major.minor）选中打包 .ko。
# 无 android 标签的内核直接拒绝（fail closed）——打包 .ko 全部面向 android 标签内核。
# shellcheck shell=sh
KMI_LIB_DIR=
FORCE_KMI=${FORCE_KMI:-}

kmi_real_release() {
    _kr_f=${KMI_RELEASE_FILE:-/proc/sys/kernel/osrelease}
    tr -d '\r\n' <"$_kr_f" 2>/dev/null
}

kmi_list() {
    for _kl_f in "${KMI_LIB_DIR:-$MODDIR/lib/ko}"/susfs_guard_lkm-*.ko; do
        [ -f "$_kl_f" ] || return 0
        basename "$_kl_f" | sed 's/^susfs_guard_lkm-//;s/\.ko$//'
    done
}

kmi_ko_of() { printf "%s/susfs_guard_lkm-%s.ko" "${KMI_LIB_DIR:-$MODDIR/lib/ko}" "$1"; }

kmi_select() {
    _ks_rel=$(kmi_real_release)
    case "$_ks_rel" in *android1[0-9]*) ;; *) return 1 ;; esac
    _ks_android=$(printf '%s' "$_ks_rel" | grep -oE 'android1[0-9]' | head -n 1)
    _ks_ver=$(printf '%s' "$_ks_rel" | cut -d- -f1)
    _ks_mm=$(printf '%s' "$_ks_ver" | cut -d. -f1,2)
    # force_kmi：白名单 + 必须在打包清单内（防路径穿越）
    case "$FORCE_KMI" in *[!A-Za-z0-9._-]*|'') ;; *) if [ -f "$(kmi_ko_of "$FORCE_KMI")" ]; then printf '%s' "$FORCE_KMI"; return 0; fi ;; esac
    for _ks_c in $(kmi_list); do
        case "$_ks_c" in
        "$_ks_android"-*)
            _ks_c_ver=${_ks_c#*-}
            [ "$_ks_c_ver" = "$_ks_mm" ] && { printf '%s' "$_ks_c"; return 0; }
            ;;
        esac
    done
    return 1
}
