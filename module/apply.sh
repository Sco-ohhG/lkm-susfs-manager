#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 规则应用总流程。AUTOLOAD=1 时来自开机路径。
# shellcheck shell=sh disable=SC1091
MODDIR=${MODDIR:-/data/adb/modules/susfs_manager}
SM_LIB=${SM_LIB:-$MODDIR/lib}
. "$SM_LIB/core/env.sh"
sm_init "$MODDIR"
. "$SM_LIB/core/log.sh"
. "$SM_LIB/core/state.sh"
. "$SM_LIB/core/cfg.sh"
. "$SM_LIB/kernel/iface.sh"
. "$SM_LIB/kernel/kmi.sh"
. "$SM_LIB/rules/engine.sh"
. "$SM_LIB/rules/sus_path.sh"
. "$SM_LIB/rules/sus_mount.sh"
. "$SM_LIB/rules/sus_map.sh"
. "$SM_LIB/rules/try_umount.sh"
. "$SM_LIB/rules/hide_modules.sh"
. "$SM_LIB/rules/presets.sh"
. "$SM_LIB/rules/timing.sh"
. "$SM_LIB/spoof/avc.sh"
. "$SM_LIB/spoof/uname_cmdline.sh"
. "$SM_LIB/pidguard/pid_guard.sh"

APPLY_LOG=$STATE/apply.log
set -f   # 规则条目按字面处理，防止 /* 之类被 shell 展开
APPLY_RC=0

sm_busy_wait || { echo "[!] apply 忙，跳过"; exit 3; }

cfg_file "$CONFIG/config.ini"
cfg_validate || log_line "$APPLY_LOG" "config 校验失败（见 state/cfg_errors），沿用合法键"

# 低延迟模式开关（timing_safe=0 关闭剪枝）
TIMING_SAFE=$(cfg_get timing_safe 1)
case "$TIMING_SAFE" in ''|*[!0-9]*) TIMING_SAFE=1 ;; esac
export TIMING_SAFE

# LKM 未就绪时自动加载（手动 apply 场景）
if ! if_ready && [ "${AUTOLOAD:-0}" != 1 ]; then
    sh "$MODDIR/load.sh" manual || true
fi

if ! if_ready; then
    log_line "$APPLY_LOG" "LKM 未就绪，跳过规则下发"
    sm_lock release; exit 3
fi

# 1) 特性开关
[ "$(cfg_get hide_sus_mnts 1)" = 1 ] && if_cli hide_sus_mnts_for_non_su_procs 1 >/dev/null 2>&1
[ "$(cfg_get avc_spoof 0)" = 1 ] && sp_avc_apply 1

# 2) 清理粒度
_rr=$(cfg_get replace_rules 0)
case "$_rr" in
1) re_clear_owned sus_path; re_clear_owned sus_mount; re_clear_owned sus_map; re_clear_owned try_umount ;;
2) re_clear_all sus_path; re_clear_all sus_mount; re_clear_all sus_map; re_clear_all try_umount ;;
esac

# 3) 五域下发（config 文件每行一条，# 注释，空行跳过）
_fails_total=0
_apply_domain() {
    _ad_f=$CONFIG/$1.txt
    [ -f "$_ad_f" ] || return 0
    _ad_entries=$(grep -v '^#' "$_ad_f" 2>/dev/null | grep -v '^[[:space:]]*$' | tr -d '\r')
    # 低延迟模式：压剪规则集（config.ini timing_safe=0 关闭）
    # shellcheck disable=SC2086
    _ad_entries=$(timing_prune "$1" $_ad_entries)
    if [ -z "$_ad_entries" ]; then
        # 剪枝/清空后无条目：收回本模块之前下发的内核规则（账本只记自己下的）
        re_clear_owned "$1"
        printf '[%s] CLEARED（旧规则已收回）\n' "$1"
        return 0
    fi
    # 按空白分词喂引擎，set -f 已禁 glob
    # shellcheck disable=SC2086
    _ad_res=$(re_apply "$1" $_ad_entries)
    _ad_fail=$(printf '%s' "$_ad_res" | sed -n 's/.*FAIL \([0-9]*\).*/\1/p')
    [ -n "$_ad_fail" ] && _fails_total=$((_fails_total + _ad_fail))
    printf '[%s] %s\n' "$1" "$_ad_res"
}
_apply_domain sus_path
_apply_domain sus_mount
_apply_domain sus_map
_apply_domain try_umount
_apply_domain hide_modules

# 4) 伪装
if [ "$(cfg_get spoof_uname 0)" = 1 ]; then
    sp_uname_set "$(cfg_get spoof_uname_release 6.1.0)" "$(cfg_get spoof_uname_version generic)" \
        || log_line "$APPLY_LOG" "uname 伪装未生效"
fi

# 5) PID Guard（失败不阻断）
pg_apply || log_line "$APPLY_LOG" "pid_guard 应用失败（见 state/pid_guard.status）"

# 6) 收紧 proc 节点
for _pf in susfs_path susfs_hide_modules susfs_map susfs_hide_mounts susfs_avc_spoof susfs_enable_log; do
    chmod 600 "/proc/$_pf" 2>/dev/null
done

st_counter apply_fails reset
if [ "$_fails_total" -gt 0 ]; then
    st_counter apply_fails incr
    APPLY_RC=5
fi
for _ld in sus_path sus_mount sus_map try_umount hide_modules; do st_ledger_compact "$_ld"; done
sm_lock release
printf 'OK: apply 完成（FAIL %d）\n' "$_fails_total"
exit $APPLY_RC
