#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# KSU 安装脚本：ABI 校验、旧模块配置迁移。
# shellcheck shell=sh
# SKIPUNZIP 由安装器读取（禁用会跳过默认解压）
# SKIPUNZIP 由安装器读取
# shellcheck disable=SC2034
SKIPUNZIP=0
abi=$(getprop ro.product.cpu.abi 2>/dev/null)
case "$abi" in
arm64-v8a) ;;
*) abort "仅支持 arm64（当前 abi=$abi）" ;;
esac
# 从旧模块迁移规则文件（allinone 兼容）
for f in sus_path sus_mount sus_map try_umount hide_modules; do
    for old in /data/adb/modules/susfs_allinone/config/$f.txt; do
        if [ -f "$old" ] && [ ! -f "$MODDIR/config/$f.txt" ]; then
            cp "$old" "$MODDIR/config/$f.txt"
            ui_print "迁移规则: $f"
        fi
    done
done
# 官方热安装：装完立即加载+应用，免重启（ksud .ksu_hot_install）
# shellcheck disable=SC2034
MODULE_HOT_INSTALL_REQUEST=true
# shellcheck disable=SC2034
MODULE_HOT_RUN_SCRIPT="$MODDIR/hot-install.sh"
# 安装器解压不保证保留执行位，显式归一并提权（参照 allinone）
set_perm_recursive "$MODDIR" 0 0 0755 0644
set_perm "$MODPATH/bin/susfs_insmod" 0 0 0755
set_perm "$MODPATH/bin/ksu_susfs_good" 0 0 0755
chmod 700 "$MODDIR/state" 2>/dev/null
# 备份旧版 WebUI，供运行期自动回滚（rollback.sh）
if [ -d "$MODDIR/webroot" ] && [ ! -d "$MODDIR/webroot.prev" ]; then
    cp -a "$MODDIR/webroot" "$MODDIR/webroot.prev"
fi
ui_print "SUSFS Manager 安装完成，重启后生效"
