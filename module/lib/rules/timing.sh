# SPDX-License-Identifier: GPL-3.0-only
# 低延迟模式（timing_safe）：压剪规则集，降低 SUSFS lookup 分支的时延侧信道暴露面。
# 原理：侧信道检测靠 stat/faccessat 计时找出"响应异常"的路径；规则越少，
# 非目标路径的时延分布越干净。剪枝原则：只留 (a) root 管理核心目录，
# (b) su/magisk/deny 等探测目标本体（不隐藏它们等于直接暴露 root）。
# shellcheck shell=sh
TIMING_SAFE=${TIMING_SAFE:-1}

# 档位：0=全量；1=均衡（默认，保 su/magisk 等探测目标）；2=严格（仅 /data/adb，其余域全剪）
timing_prune() {
    _tp_dom=$1; shift
    if [ "$TIMING_SAFE" = 2 ]; then
        case "$_tp_dom" in
        sus_path) for _tp_e in "$@"; do case "$_tp_e" in /data/adb|/data/adb/*) printf '%s\n' "$_tp_e" ;; esac; done ;;
        esac
        return 0
    fi
    if [ "$TIMING_SAFE" != 1 ]; then
        for _tp_e in "$@"; do printf '%s\n' "$_tp_e"; done
        return 0
    fi
    for _tp_e in "$@"; do
        case "$_tp_e" in
        /data/adb|/data/adb/*) printf '%s\n' "$_tp_e" ;;
        */su|*/su/*|*/magisk|*/magisk/*|*/ksu|*/ksu/*|*/deny|*/deny/*) printf '%s\n' "$_tp_e" ;;
        */busybox|*/lsposed|*/lsposed/*|*/riru|*/riru/*|*/zygisk|*/zygisk/*) printf '%s\n' "$_tp_e" ;;
        *) ;;  # 杂项痕迹目录剪除
        esac
    done
}
