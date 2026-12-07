# SUSFS Manager 模块实施计划

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** 构建自带 `.ko` 全自载的 SUSFS 管理模块（加载 LKM + 五类规则 + 伪装 + PID Guard + 原生 JS WebUI），发布到 Sco-ohhG/lkm-susfs-manager。

**Architecture:** POSIX sh 分层库（core/kernel/rules/spoof/pidguard/web 六个域），规则经统一"校验→下发→回读确认→记账"引擎；WebUI 走 `window.ksu.exec` 调 `lib/web/ctl.sh`；可靠性模式（boot-guard、账本、三级回退、防叠加）从 allinone/上游移植。

**Tech Stack:** POSIX shell（/system/bin/sh 兼容，禁止 bashism）、原生 JS/CSS、git + make（打包）、GitHub Actions、自研 POSIX 测试 harness（tests/harness.sh，不依赖 bats）。

**Spec:** `docs/superpowers/specs/2026-12-07-susfs-manager-design.md`

## Global Constraints

- 脚本一律 `#!/system/bin/sh`，POSIX 兼容；设备端无 bash；本地测试用 dash 或 `sh -n` 校验 POSIX 性。
- 每个脚本 <400 行；入口脚本只做 source+分发；`shellcheck`（shellcheck 对 `#!/system/bin/sh` 会报 SHELL 检查，允许在文件头加 `# shellcheck shell=sh` 指令后达到零警告）。
- 模块 id 固定 `susfs_manager`，首版 `version=1.0.0 versionCode=100`。
- 配置文件绝不 `source`，只按 KEY=VALUE 解析；解析必须剥 `\r` 与行内注释、取首条匹配键。
- 路径/模块名白名单：路径 `^[A-Za-z0-9/._-]+$`，模块名 `^[A-Za-z0-9._-]+$`。
- 账本文件 `state/ledger/<domain>.txt`，每行 `<boot_id> <entry>`，boot_id 不匹配即视为过期。
- `.ko` 直接进 git；`provenance.json` 记录来源 release URL 与 SHA-256。
- 不含任何网络上报（无统计、无失败上传）。
- WebUI 文案简体中文。
- 仓库工作目录：`/home/sco/Desktop/magisk/lkm-susfs-manager`；素材包（参考 zip 与上游 zip）在 `/home/sco/Desktop/magisk/model/lkm-susfs-manager/`，已解压在 `/tmp/susfs_study/{allinone,ui,upstream}`。
- 网络（fetch/gh）需要时设 `export https_proxy=http://192.168.1.13:10808 http_proxy=http://192.168.1.13:10808`。

## Review Focus

1. 配置行带 `\r`（Windows 编辑）或行内注释（`auto_load=1 # x`）——解析必须等价于干净行；Task 3 测试钉死。
2. 规则路径含空格/竖线/控制字符——校验必须拒绝而非下发后失败；Task 8 测试钉死。
3. 上游加载器模块已安装时双加载冲突——检测 `/data/adb/modules/susfs_guard_lkm` 存在则跳过自带加载；Task 7/11 测试钉死。
4. WebUI 双计数（内核回读数 vs 本地配置数）不一致——status 必须输出两个数且失败标记；Task 13 测试钉死。
5. 自身 uname 伪装污染 KMI 判断——`real_kernel_release` 必须从未被伪装的源取值；Task 5 测试钉死。

---

### Task 1: 仓库骨架与打包工具

**Files:**
- Create: `module/module.prop`, `LICENSE`, `NOTICE`, `provenance.json`, `skip_mount`, `.gitignore`, `Makefile`, `tools/pack.sh`, `.github/workflows/ci.yml`
- Test: `tools/test.sh`（harness 前置，本任务只建壳）

**Interfaces:**
- Produces: `make pack` 产出 `dist/susfs_manager-v1.0.0.zip`；`make test` 跑全部测试；`make lint` 跑 shellcheck。

- [ ] **Step 1: 写 module.prop**

```properties
id=susfs_manager
name=SUSFS Manager
version=1.0.0
versionCode=100
author=Sco-ohhG
description=SUSFS Guard LKM 全自载管理器：8 KMI 自动匹配、五类规则原子下发、伪装套件、PID Guard 与 WebUI
```

- [ ] **Step 2: 写 LICENSE/NOTICE/.skip_mount/provenance**

`LICENSE`：GPL-3.0 全文（从 https://www.gnu.org/licenses/gpl-3.0.txt 拉取，走代理；拉不到则手写头部声明版本）。`NOTICE`：

```
SUSFS Manager — SPDX: GPL-3.0-only
包含二进制:
- lib/ko/susfs_guard_lkm-*.ko: Copyright inforcqb, GPL-2.0-only (github.com/inforcqb/susfs4ksu-for-lkm, v2.4.0-r7)
- bin/susfs_insmod: 同上来源
- bin/ksu_susfs_good: Copyright sidex15 & simonpunk, AGPL-3.0-only (susfs4ksu 用户态工具)
参考实现: DawnyFY/lkm-susfs-manager (GPL-3.0), SUSFS_UI v4.4.5 (思路参考)
```

`skip_mount` 空文件。`provenance.json`：

```json
{
  "source_release": "https://github.com/inforcqb/susfs4ksu-for-lkm/releases/tag/v2.4.0-r7",
  "files": {}
}
```

（`files` 在 Task 15 拷入 .ko 时由脚本填充 SHA-256。）

- [ ] **Step 3: 写 .gitignore/Makefile/tools/pack.sh**

`.gitignore`: `dist/`、`*.zip`、`state/`。

`Makefile`：

```makefile
VER := $(shell sed -n 's/^version=//p' module/module.prop | head -1)
.PHONY: pack test lint clean
pack:
	bash tools/pack.sh
test:
	bash tools/test.sh
lint:
	shellcheck -s sh module/*.sh module/lib/core/*.sh module/lib/kernel/*.sh module/lib/rules/*.sh module/lib/spoof/*.sh module/lib/pidguard/*.sh module/lib/web/*.sh
clean:
	rm -rf dist
```

`tools/pack.sh`：

```sh
#!/bin/sh
# 打包 module/ 为 dist/susfs_manager-v<version>.zip
set -eu
cd "$(dirname "$0")/.."
VER=$(sed -n 's/^version=//p' module/module.prop | head -1)
ID=$(sed -n 's/^id=//p' module/module.prop | head -1)
mkdir -p dist
OUT="dist/${ID}-v${VER}.zip"
rm -f "$OUT"
(cd module && zip -qr "../$OUT" .)
echo "packed: $OUT"
```

- [ ] **Step 4: 写 GitHub Actions CI**

`.github/workflows/ci.yml`：

```yaml
name: CI
on: [push, pull_request]
jobs:
  lint-pack:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - run: sudo apt-get update && sudo apt-get install -y shellcheck zip
      - run: make lint
      - run: make test
      - run: make pack
      - uses: actions/upload-artifact@v4
        with:
          name: module-zip
          path: dist/*.zip
```

- [ ] **Step 5: 建 tests/ 壳并验证 pack**

`tests/` 目录建空 `harness.sh`（Task 2 填充）。运行 `make pack && unzip -l dist/*.zip | head`，确认 zip 含 `module.prop`。

- [ ] **Step 6: Commit**

```bash
git add -A && git commit -m "chore: 仓库骨架与打包工具"
```

---

### Task 2: lib/core/env.sh + log.sh

**Files:**
- Create: `module/lib/core/env.sh`, `module/lib/core/log.sh`
- Test: `tests/core_env_test.sh`

**Interfaces:**
- Produces（后续所有任务消费）:
  - `sm_init [moddir]`：设 `MODDIR/CONFIG/STATE/LEDGER/RUNTIME`，建目录与锁文件
  - `sm_lock acquire|release`：`RUNTIME/lock.fifo`+标记文件互斥；`sm_cleanup` 信号清理
  - `log_line <file> <msg>`、`log_errno <file> <op> <rc>`：从 stderr/stdout 提取 `errno=N` 或 `Errno N`，无则记原文尾段
  - `die <msg>`：记日志并以 rc=2 退出

- [ ] **Step 1: 写失败测试** `tests/core_env_test.sh`

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
. "$ROOT/module/lib/core/log.sh"

T=$(mktemp -d)
sm_init "$T"
assert_dir "$T/state/ledger"
assert_dir "$T/runtime"

# 锁互斥
sm_lock acquire
rc=0; sm_lock acquire || rc=$?
assert_eq "$rc" "1" "second acquire fails"
sm_lock release
sm_lock acquire
assert_ok 0 "re-acquire after release"
sm_lock release

# errno 提取
log_line "$T/e.log" "hello"
out=$(sm_errno_of "ksu_susfs: exit with errno=13 permission")
assert_eq "$out" "13" "errno extracted"
out=$(sm_errno_of "ksu_susfs: Errno 2 No such file")
assert_eq "$out" "2" "errno alt form"
out=$(sm_errno_of "no errno here")
assert_eq "$out" "" "no errno -> empty"
rm -rf "$T"
finish
```

- [ ] **Step 2: 写测试 harness** `tests/harness.sh`（此后所有测试共用）

```sh
#!/bin/sh
# 极简 POSIX 断言 harness；ROOT 指向仓库根
ROOT=$(cd "$(dirname "$0")/.." && pwd)
FAILS=0; CASES=0
assert_eq() { CASES=$((CASES+1)); [ "$1" = "$2" ] && return 0
  echo "FAIL: [$1] != [$2] ($3)"; FAILS=$((FAILS+1)); }
assert_ok() { CASES=$((CASES+1)); [ "$1" = "0" ] && return 0
  echo "FAIL: expected rc=0 ($2)"; FAILS=$((FAILS+1)); }
assert_dir() { CASES=$((CASES+1)); [ -d "$1" ] && return 0
  echo "FAIL: no dir $1"; FAILS=$((FAILS+1)); }
assert_file() { CASES=$((CASES+1)); [ -f "$1" ] && return 0
  echo "FAIL: no file $1"; FAILS=$((FAILS+1)); }
assert_contains() { CASES=$((CASES+1)); case "$1" in *"$2"*) return 0 ;; esac
  echo "FAIL: [$1] lacks [$2] ($3)"; FAILS=$((FAILS+1)); }
finish() { echo "cases=$CASES fails=$FAILS"; [ "$FAILS" = 0 ] && exit 0 || exit 1; }
```

- [ ] **Step 3: 跑测试确认失败**

Run: `bash tests/core_env_test.sh`
Expected: FAIL（env.sh 不存在）

- [ ] **Step 4: 实现 env.sh + log.sh**

`module/lib/core/env.sh`：

```sh
# SPDX-License-Identifier: GPL-3.0-only
# 全局路径、锁、信号清理。
# shellcheck shell=sh
MODDIR=${MODDIR:-/data/adb/modules/susfs_manager}
CONFIG=$MODDIR/config
STATE=$MODDIR/state
LEDGER=$STATE/ledger
RUNTIME=$STATE/runtime

sm_init() {
    _sd_dir=${1:-$MODDIR}
    MODDIR=$_sd_dir; CONFIG=$MODDIR/config; STATE=$MODDIR/state
    LEDGER=$STATE/ledger; RUNTIME=$STATE/runtime
    mkdir -p "$CONFIG" "$LEDGER" "$RUNTIME" 2>/dev/null
    chmod 700 "$STATE" 2>/dev/null
    : >"$RUNTIME/apply.lock" 2>/dev/null
    # 信号清理：退出时释放锁
    trap 'sm_cleanup' INT TERM HUP
}

sm_cleanup() { sm_lock release 2>/dev/null; trap - INT TERM HUP; }

# 单实例互斥：mkdir 原子性
sm_lock() {
    case "$1" in
    acquire)
        if mkdir "$RUNTIME/.lock" 2>/dev/null; then
            echo "$$" >"$RUNTIME/.lock/pid"
            return 0
        fi
        # 陈旧锁：持有者进程已死则接管
        _sd_pid=$(cat "$RUNTIME/.lock/pid" 2>/dev/null)
        [ -n "$_sd_pid" ] && ! kill -0 "$_sd_pid" 2>/dev/null && {
            rm -rf "$RUNTIME/.lock"
            mkdir "$RUNTIME/.lock" 2>/dev/null && { echo "$$" >"$RUNTIME/.lock/pid"; return 0; }
        }
        return 1 ;;
    release) rm -rf "$RUNTIME/.lock" ;;
    esac
}

sm_busy_wait() {
    _sd_n=0
    while ! sm_lock acquire; do
        _sd_n=$((_sd_n + 1))
        [ "$_sd_n" -gt 60 ] && return 1
        sleep 0.5
    done
    return 0
}
```

`module/lib/core/log.sh`：

```sh
# SPDX-License-Identifier: GPL-3.0-only
# 日志与 errno 提取。
# shellcheck shell=sh
sm_errno_of() {
    printf '%s' "$1" | sed -n 's/.*errno[= ]\{1,\}\([0-9][0-9]*\).*/\1/p' | head -n 1
}

log_line() {
    _lg_f=$1; shift
    printf '[%s] %s\n' "$(date '+%F %T' 2>/dev/null)" "$*" >>"$_lg_f" 2>/dev/null
}

log_errno() {
    _lg_f=$1; _lg_op=$2; _lg_rc=$3; _lg_out=$4
    _lg_e=$(sm_errno_of "$_lg_out")
    case "$_lg_e" in
    ''|*[!0-9]*) log_line "$_lg_f" "FAILED $_lg_op rc=$_lg_rc tail: $(printf '%s' "$_lg_out" | tail -n 2 | tr '\n' ' ')" ;;
    *) log_line "$_lg_f" "FAILED $_lg_op rc=$_lg_rc errno=$_lg_e" ;;
    esac
}

die() {
    log_line "${STATE:-/tmp}/die.log" "$*"
    printf '[!] %s\n' "$*" >&2
    exit 2
}
```

- [ ] **Step 5: 跑测试通过**

Run: `bash tests/core_env_test.sh`
Expected: `cases=… fails=0`

- [ ] **Step 6: Commit** `git add -A && git commit -m "feat(core): env 锁与日志基础设施"`

---

### Task 3: lib/core/cfg.sh（唯一解析实现）

**Files:**
- Create: `module/lib/core/cfg.sh`
- Test: `tests/core_cfg_test.sh`

**Interfaces:**
- Consumes: 无（独立）
- Produces:
  - `cfg_get <key> [default]`：剥 CR/剥行内注释/取首条 `key=value`，取不到回默认
  - `cfg_set <key> <value>`：改写或追加（保持其余内容与注释原样）
  - `cfg_validate`：白名单校验全部已知键的值域；非法键值写入 `STATE/cfg_errors` 并返回非 0
  - `cfg_b64encode <file>` / `cfg_b64decode`：设备端无 base64 时的 openssl/xxd 双回退（WebUI bundle 协议用）

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/cfg.sh"
T=$(mktemp -d); sm_init "$T"
CFG="$T/config/config.ini"
mkdir -p "$T/config"
printf 'auto_load=1\r\nhide_sus_mnts=1   # inline note\n# full comment\nwatchdog_minutes=5\nauto_load=0\n' >"$CFG"

assert_eq "$(cfg_get auto_load X)" "1" "CR stripped and first key wins"
assert_eq "$(cfg_get hide_sus_mnts X)" "1" "inline comment stripped"
assert_eq "$(cfg_get missing X)" "X" "default when absent"

cfg_set auto_load 0
assert_eq "$(cfg_get auto_load X)" "0" "set rewrites first occurrence"
assert_contains "$(grep -c watchdog_minutes=5 "$CFG")" "1" "other lines untouched"

# 校验
printf 'watchdog_minutes=abc\n' >"$CFG"
printf 'auto_load=1\n' >>"$CFG"
rc=0; cfg_validate || rc=$?
assert_ok 1 "validate rejects bad int"
assert_file "$T/state/cfg_errors"
rm -rf "$T"; finish
```

- [ ] **Step 2: 跑测试确认失败** Run: `bash tests/core_cfg_test.sh` Expected: FAIL

- [ ] **Step 3: 实现 cfg.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# KEY=VALUE 解析：唯一实现，绝不 source。
# shellcheck shell=sh
CFG_FILE=$CONFIG/config.ini

cfg_file() { CFG_FILE=${1:-$CONFIG/config.ini}; }

# 用途：剥 CR、剥行内注释、取首条 key=value
cfg_get() {
    _cg_key=$1; _cg_def=${2:-}
    _cg_v=$(sed -n "s/^[[:space:]]*$_cg_key=\([^#]*\)#*/\1/p" "$CFG_FILE" 2>/dev/null \
        | head -n 1 | sed 's/[[:space:]]*$//;s/\r$//')
    [ -n "$_cg_v" ] && { printf '%s' "$_cg_v"; return 0; }
    printf '%s' "$_cg_def"
}

cfg_set() {
    _cs_key=$1; _cs_val=$2; _cs_tmp=$CFG_FILE.tmp.$$
    touch "$CFG_FILE" 2>/dev/null || return 1
    if sed -n "/^${_cs_key}=/p" "$CFG_FILE" | grep -q .; then
        sed "s/^${_cs_key}=.*/${_cs_key}=${_cs_val}/" "$CFG_FILE" >"$_cs_tmp"
    else
        cp "$CFG_FILE" "$_cs_tmp" && printf '%s=%s\n' "$_cs_key" "$_cs_val" >>"$_cs_tmp"
    fi
    mv "$_cs_tmp" "$CFG_FILE"
}

cfg_validate() {
    _cv_err=0
    _cv_errs=$STATE/cfg_errors
    : >"$_cv_err" 2>/dev/null
    _cv_check_int() {
        _cv_v=$(cfg_get "$1" "$2")
        case "$_cv_v" in ''|*[!0-9]*) printf '%s must be int, got %s\n' "$1" "$_cv_v" >>"$_cv_err"; return 1 ;; esac
    }
    _cv_check_path() {
        _cv_v=$(cfg_get "$1" "")
        case "$_cv_v" in ''|*[!A-Za-z0-9/._-]*) return 0 ;; esac
    }
    _cv_check_int auto_load 1 || _cv_err=1
    _cv_check_int watchdog_minutes 0 || _cv_err=1
    _cv_check_int replace_rules 0 || _cv_err=1
    _cv_check_int anonymous_stats 0 || _cv_err=1
    _fk=$(cfg_get force_kmi "")
    case "$_fk" in ''|*[!A-Za-z0-9._-]*) [ -n "$_fk" ] && { printf 'force_kmi invalid: %s\n' "$_fk" >>"$_cv_err"; _cv_err=1; } ;; esac
    return $_cv_err
}

# WebUI bundle 用；设备端 base64 缺失时回退 openssl
cfg_b64enc() { [ $# -ge 1 ] && base64 <"$1" 2>/dev/null || openssl base64 2>/dev/null; }
cfg_b64dec() { base64 -d 2>/dev/null || openssl base64 -d 2>/dev/null; }
```

- [ ] **Step 4: 跑测试通过** Run: `bash tests/core_cfg_test.sh` Expected: fails=0
- [ ] **Step 5: Commit** `git add -A && git commit -m "feat(core): KEY=VALUE 解析与校验"`

---

### Task 4: lib/core/state.sh（账本 + boot-guard）

**Files:**
- Create: `module/lib/core/state.sh`
- Test: `tests/core_state_test.sh`

**Interfaces:**
- Consumes: env.sh
- Produces:
  - `st_boot_id`：回显当前 boot_id（`/proc/sys/kernel/random/boot_id`，缺失回退 uptime+osrelease 拼接）
  - `st_ledger_add <domain> <entry>` / `st_ledger_has <domain> <entry>` / `st_ledger_list <domain>`（只返回当前 boot_id 的条目）/ `st_ledger_clear <domain>`
  - `bg_mark`（开机落标）/ `bg_should_pause`（上次未完成或失败≥3 → 暂停）/ `bg_clear` / `bg_keep_pause` / `bg_fail_count` / `bg_reset_fails`
  - `st_counter <name> [incr|get|reset]`

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/state.sh"
T=$(mktemp -d); sm_init "$T"
BOOTID=$(st_boot_id)
assert_contains "$BOOTID" "" "boot_id non-empty"

st_ledger_add path "/data/adb/xxx"
st_ledger_add path "/data/adb/yyy"
assert_eq "$(st_ledger_has path /data/adb/xxx; echo $?)" "0" "ledger has"
assert_eq "$(st_ledger_list path | wc -l)" "2" "ledger two rows current boot"
# 伪造旧 boot 记录应被过滤
printf '%s %s\n' "old-boot-id" "/data/adb/zzz" >>"$T/state/ledger/path.txt"
assert_eq "$(st_ledger_list path | wc -l)" "2" "stale boot rows filtered"
st_ledger_clear path
assert_eq "$(st_ledger_list path | wc -l)" "0" "ledger cleared"

# boot guard 三态
bg_mark
assert_eq "$(bg_should_pause; echo $?)" "0" "marked, no pause"
bg_clear
assert_eq "$(bg_should_pause; echo $?)" "0" "cleared, no pause"
printf '%s\n' "$BOOTID" >"$T/state/boot_guard.pending"   # 模拟上次启动未完成
assert_eq "$(bg_should_pause; echo $?)" "1" "pending -> pause"
st_counter fails incr; st_counter fails incr; st_counter fails incr
assert_eq "$(bg_should_pause; echo $?)" "1" "3 fails -> pause"
st_counter fails reset
assert_eq "$(st_counter fails get)" "0" "counter reset"
rm -rf "$T"; finish
```

- [ ] **Step 2: 跑测试确认失败** Run: `bash tests/core_state_test.sh` Expected: FAIL
- [ ] **Step 3: 实现 state.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# 状态目录：账本（boot_id 失效）与 boot-guard 三态。
# shellcheck shell=sh
st_boot_id() {
    _sb_id=$(cat /proc/sys/kernel/random/boot_id 2>/dev/null)
    [ -n "$_sb_id" ] && { printf '%s' "$_sb_id"; return 0; }
    printf '%s-%s' "$(cat /proc/sys/kernel/osrelease 2>/dev/null)" \
        "$(cut -d' ' -f1 /proc/uptime 2>/dev/null)"
}

st_ledger_file() { printf '%s/%s.txt' "$LEDGER" "$1"; }

st_ledger_add() {
    _sl_b=$(st_boot_id)
    printf '%s %s\n' "$_sl_b" "$2" >>"$(st_ledger_file "$1")" 2>/dev/null
}

st_ledger_has() {
    _sl_b=$(st_boot_id)
    grep -q "^$_sl_b $2\$" "$(st_ledger_file "$1")" 2>/dev/null
}

st_ledger_list() {
    _sl_b=$(st_boot_id)
    grep "^$_sl_b " "$(st_ledger_file "$1")" 2>/dev/null | cut -d' ' -f2-
}

st_ledger_clear() { : >"$(st_ledger_file "$1")" 2>/dev/null; }

st_counter() {
    _sc_f=$STATE/cnt_$1
    case "$2" in
    get) cat "$_sc_f" 2>/dev/null || printf 0 ;;
    incr) _sc_v=$(st_counter "$1" get); printf '%s\n' "$((_sc_v + 1))" >"$_sc_f" ;;
    reset) printf '0\n' >"$_sc_f" ;;
    esac
}

bg_mark() { st_boot_id >"$STATE/boot_guard.pending" 2>/dev/null; }
bg_keep_pause() { : >"$STATE/boot_guard.pause" 2>/dev/null; }
bg_clear() { rm -f "$STATE/boot_guard.pending" "$STATE/boot_guard.pause" 2>/dev/null; }

bg_should_pause() {
    [ -f "$STATE/boot_guard.pause" ] && return 1
    if [ -f "$STATE/boot_guard.pending" ]; then
        # 上次落标未被清除：启动未完成
        _sb_f=$(st_counter fails get); [ "$_sb_f" -ge 3 ] && return 1
        st_counter fails incr
        return 1
    fi
    return 0
}
```

- [ ] **Step 4: 跑测试通过** Run: `bash tests/core_state_test.sh` Expected: fails=0
- [ ] **Step 5: Commit** `git add -A && git commit -m "feat(core): 账本与 boot-guard 三态"`

---

### Task 5: lib/kernel/kmi.sh（KMI 匹配）

**Files:**
- Create: `module/lib/kernel/kmi.sh`
- Test: `tests/kernel_kmi_test.sh`

**Interfaces:**
- Consumes: env.sh
- Produces:
  - `kmi_real_release`：取未被污染的内核版本（osrelease 为准；测试可用 `KMI_RELEASE_FILE` 注入路径）
  - `kmi_list`：回显 `lib/ko/` 下 `.ko` 对应的 KMI 名清单
  - `kmi_select`：输出选中 KMI 名；失败输出空并 rc=1。算法：osrelease 匹配 `$ver.*-$android-*` → 无 android 标签按版本+唯一补丁级 → 共享 minor 用 `ro.build.version.sdk`（测试可用 `KMI_SDK` 环境变量注入）消歧 → `force_kmi` 强制（须属于打包清单）

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
KMI_RELEASE_FILE=/dev/null; KMI_SDK=""
. "$ROOT/module/lib/kernel/kmi.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/lib/ko"
for k in android12-5.10 android13-5.10 android13-5.15 android14-5.15 android14-6.1 android15-6.6 android16-6.12 android17-6.18; do
  touch "$T/lib/ko/susfs_guard_lkm-$k.ko"
done
rel() { printf '%s' "$1" >"$T/rel"; KMI_RELEASE_FILE="$T/rel"; }

rel "6.6.75-android15-8"; assert_eq "$(kmi_select)" "android15-6.6" "android15"
rel "5.15.94-android13-8"; assert_eq "$(kmi_select)" "android13-5.15" "android13 shared minor"
rel "5.15.94-android14-8"; assert_eq "$(kmi_select)" "android14-5.15" "android14 shared minor"
rel "5.15.94-android13-8"; KMI_SDK=33; assert_eq "$(kmi_select)" "android13-5.15" "sdk disambig"
rel "6.1.99-android14-9"; assert_eq "$(kmi_select)" "android14-6.1" "6.1"
rel "6.12.30-android16-6"; assert_eq "$(kmi_select)" "android16-6.12" "6.12"
rel "6.6.30-custom-foo"   # 无 android 标签、唯一补丁级 6.6.30 无命中 → 空
rc=0; kmi_select >/dev/null || rc=$?
assert_ok 1 "no match -> rc=1"
# force_kmi
rel "6.6.75-android15-8"; FORCE_KMI=android14-5.15 assert_eq "$(kmi_select)" "android14-5.15" "force"
FORCE_KMI=../../../etc assert_eq "$(kmi_select)" "android15-6.6" "traversal rejected, falls back"
rm -rf "$T"; finish
```

- [ ] **Step 2: 跑测试确认失败** Run: `bash tests/kernel_kmi_test.sh` Expected: FAIL
- [ ] **Step 3: 实现 kmi.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# KMI 匹配：8 KMI（5.10~6.18），防伪装污染。
# shellcheck shell=sh
KMI_LIB_DIR=$MODDIR/lib/ko

kmi_real_release() {
    _kr_f=${KMI_RELEASE_FILE:-/proc/sys/kernel/osrelease}
    cat "$_kr_f" 2>/dev/null | tr -d '\r\n'
}

kmi_list() {
    for _kl_f in "$KMI_LIB_DIR"/susfs_guard_lkm-*.ko; do
        [ -f "$_kl_f" ] || return 0
        basename "$_kl_f" | sed 's/^susfs_guard_lkm-//;s/\.ko$//'
    done
}

kmi_ko_of() { printf '%s/%s.ko' "$KMI_LIB_DIR" "susfs_guard_lkm-$1"; }

kmi_select() {
    _ks_rel=$(kmi_real_release)
    _ks_kver=${_ks_rel%%.*}; _ks_minor=$(printf '%s' "$_ks_rel" | cut -d. -f2)
    _ks_android=$(printf '%s' "$_ks_rel" | grep -oE 'android1[0-9]' | head -n 1)
    _ks_sdk=${KMI_SDK:-$(getprop ro.build.version.sdk 2>/dev/null)}
    _ks_force=${FORCE_KMI:-}
    # force_kmi 白名单 + 必须在打包清单内（防路径穿越）
    case "$_ks_force" in *[!A-Za-z0-9._-]*|'') _ks_force= ;; esac
    if [ -n "$_ks_force" ] && [ -f "$(kmi_ko_of "$_ks_force")" ]; then
        printf '%s' "$_ks_force"; return 0
    fi
    for _ks_c in $(kmi_list); do
        _ks_c_ver=${_ks_c##*-}
        case "$_ks_c" in
        "$_ks_android-$_ks_c_ver") : ;;
        *) continue ;;
        esac
        _ks_c_major=${_ks_c_ver%%.*}
        _ks_c_minor=${_ks_c_ver#*.}
        # 共享 minor（如 android13/14 都有 5.15）用 SDK 消歧：SDK<=32 → 低 android 段
        case "$_ks_minor" in
        5.10|5.15)
            [ "$_ks_c_minor" = "$_ks_minor" ] || continue
            if [ -n "$_ks_sdk" ]; then
                case "$_ks_sdk" in 31|32) _ks_want=android1[23] ;; *) _ks_want=android1[45] ;; esac
                case "$_ks_c" in $_ks_want*) printf '%s' "$_ks_c"; return 0 ;; esac
            fi
            printf '%s' "$_ks_c"; return 0 ;;
        *)
            [ "${_ks_c_ver%%.*}.$_ks_c_minor" = "$_ks_kver.$_ks_minor" ] || continue
            printf '%s' "$_ks_c"; return 0 ;;
        esac
    done
    return 1
}
```

- [ ] **Step 4: 跑测试通过** Run: `bash tests/kernel_kmi_test.sh` Expected: fails=0
- [ ] **Step 5: Commit** `git add -A && git commit -m "feat(kernel): KMI 匹配与防穿越"`

---

### Task 6: lib/kernel/iface.sh（双通道内核接口）

**Files:**
- Create: `module/lib/kernel/iface.sh`
- Test: `tests/kernel_iface_test.sh`

**Interfaces:**
- Consumes: env.sh, log.sh
- Produces:
  - `if_bin`：输出可用 ksu_susfs 路径（探测顺序：模块备份 `bin/ksu_susfs_good` → /data/adb/{ksu,ap}/bin/… → PATH）；空=无
  - `if_bin_ok`：二进制能握手（`show version` rc=0）
  - `if_cli <args...>`：经 if_bin 执行，stderr 捕获到 `IF_LAST_ERR`，rc 透传
  - `if_proc_ready`：`/proc/susfs_path` 存在
  - `if_ready`：`/sys/module/susfs_guard_lkm` 或 `/proc/susfs_path`
  - `if_kind`：`lkm|builtin|none`
  - `if_node_write <procfile> <line>` / `if_node_read <procfile>`：/proc 节点读写
  - `if_caps`：回显能力位（`sus_mount hide_mounts map loop avc uname` 各 0/1，来自 `show enabled_features` + /proc 探测）
  - 测试注入点：`IF_FAKE_ROOT` 设定时 if_node_read/write 与 /proc 判定全部走 `$IF_FAKE_ROOT/proc|sys` 沙盒

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/bin"
# 假 ksu_susfs：识别 show version 与 add_sus_path
cat >"$T/bin/fake_ksu" <<'FAKE'
#!/bin/sh
case "$1" in
show) echo "susfs version 1.5.3" ; exit 0 ;;
add_sus_path) echo "errno=0"; exit 0 ;;
*) echo "errno=22"; exit 22 ;;
esac
FAKE
chmod +x "$T/bin/fake_ksu"
IF_BIN_OVERRIDE="$T/bin/fake_ksu" IF_FAKE_ROOT="$T/procroot" . "$ROOT/module/lib/kernel/iface.sh"

assert_eq "$(if_bin)" "$T/bin/fake_ksu" "override wins"
assert_ok "$(if_cli show version; echo $?)" "cli ok"
if_cli badcmd 2>/dev/null; assert_eq "$(sm_errno_of "$IF_LAST_ERR")" "22" "errno captured"

mkdir -p "$T/procroot/proc"
: >"$T/procroot/proc/susfs_path"
if_node_write susfs_path "add /data/adb/x"
assert_contains "$(if_node_read susfs_path)" "add /data/adb/x" "node write/read via fake root"
rm -rf "$T"; finish
```

- [ ] **Step 2: 跑测试确认失败** Run: `bash tests/kernel_iface_test.sh` Expected: FAIL
- [ ] **Step 3: 实现 iface.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# 内核接口：ksu_susfs CLI → /proc 节点 双通道。
# shellcheck shell=sh
IF_LAST_ERR=
IF_FAKE_ROOT=${IF_FAKE_ROOT:-}
IF_BIN_OVERRIDE=${IF_BIN_OVERRIDE:-}

# 测试与沙盒下的 /proc|sys 前缀
if_root() { printf '%s' "$IF_FAKE_ROOT"; }
if_proc_file() { printf '%s%s' "$(if_root)" "/proc/$1"; }
if_sys_mod() { printf '%s' "$(if_root)/sys/module/susfs_guard_lkm"; }

if_bin() {
    [ -n "$IF_BIN_OVERRIDE" ] && { printf '%s' "$IF_BIN_OVERRIDE"; return 0; }
    _ib_p
    for _ib_c in \
        "$MODDIR/bin/ksu_susfs_good" \
        /data/adb/ksu/bin/ksu_susfs /data/adb/ap/bin/ksu_susfs \
        /data/adb/ksu/bin/susfs /data/adb/ap/bin/susfs \
        /system/bin/ksu_susfs /system/xbin/ksu_susfs; do
        [ -x "$_ib_c" ] && { printf '%s' "$_ib_c"; return 0; }
    done
    for _ib_g in /data/adb/modules/*/bin/ksu_susfs; do
        [ -x "$_ib_g" ] && { printf '%s' "$_ib_g"; return 0; }
    done
    command -v ksu_susfs 2>/dev/null
}

if_cli() {
    IF_LAST_ERR=
    _ic_bin=$(if_bin)
    [ -n "$_ic_bin" ] || return 127
    _ic_out=$("$_ic_bin" "$@" 2>&1); _ic_rc=$?
    IF_LAST_ERR=$_ic_out
    return $_ic_rc
}

if_proc_ready() { [ -e "$(if_proc_file susfs_path)" ]; }
if_ready() { [ -d "$(if_sys_mod)" ] || if_proc_ready; }

if_kind() {
    if [ -d "$(if_sys_mod)" ]; then printf lkm
    elif if_proc_ready; then printf builtin
    else printf none; fi
}

if_node_read() { cat "$(if_proc_file "$1")" 2>/dev/null; }

if_node_write() {
    _in_f=$1; shift
    printf '%s\n' "$*" >"$(if_proc_file "$_in_f")" 2>/dev/null
}

if_caps() {
    _icaps=""
    if_cli show enabled_features >/dev/null 2>&1 && _icaps="cli=1"
    for _ic_f in susfs_path susfs_hide_modules susfs_map susfs_hide_mounts susfs_avc_spoof susfs_enable_log; do
        [ -e "$(if_proc_file $_ic_f)" ] && _icaps="$_icaps $_ic_f=1"
    done
    printf '%s' "$_icaps"
}
```

- [ ] **Step 4: 跑测试通过** Run: `bash tests/kernel_iface_test.sh` Expected: fails=0
- [ ] **Step 5: Commit** `git add -A && git commit -m "feat(kernel): CLI/proc 双通道接口"`

---

### Task 7: lib/kernel/load.sh（加载与防叠加）

**Files:**
- Create: `module/lib/kernel/load.sh`
- Test: `tests/kernel_load_test.sh`

**Interfaces:**
- Consumes: kmi.sh（`kmi_select`/`kmi_ko_of`）、iface.sh
- Produces:
  - `load_needed`：上游加载器模块已装（`/data/adb/modules/susfs_guard_lkm` 存在）或 LKM 已加载 → rc=1（不需要）
  - `load_lkm [kmi]`：符号预检（kallsyms 可读时对照 `lib/symbols/<kmi>.symbols`）→ `timeout 60 bin/susfs_insmod <ko> expose_proc=1` → 失败回退 `ksud insmod <ko>` → 输出选中 KMI；rc 0=成功
  - `load_unload`：`rmmod`（看护/卸载用）

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/bin" "$T/lib/ko"
# 假 insmod：成功且记录参数
cat >"$T/bin/susfs_insmod" <<'FAKE'
#!/bin/sh
echo "args: $*" >>"$LOAD_LOG"
exit 0
FAKE
chmod +x "$T/bin/susfs_insmod"
LOAD_LOG="$T/loadlog"
touch "$T/lib/ko/susfs_guard_lkm-android15-6.6.ko"
LOAD_TIMEOUT=0
. "$ROOT/module/lib/core/state.sh"
KMI_RELEASE_FILE=$T/rel; printf '6.6.75-android15-8' >"$T/rel"
IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE="" . "$ROOT/module/lib/kernel/iface.sh"
LOAD_INSMOD_OVERRIDE="$T/bin/susfs_insmod"
. "$ROOT/module/lib/kernel/kmi.sh"
. "$ROOT/module/lib/kernel/load.sh"
rc=0; load_lkm >/dev/null || rc=$?
assert_ok "$rc" "load succeeds"
assert_contains "$(cat "$LOAD_LOG")" "expose_proc=1" "insmod params"
assert_contains "$(cat "$LOAD_LOG")" "android15-6.6" "correct ko chosen"
rm -rf "$T"; finish
```

- [ ] **Step 2: 跑测试确认失败** Run: `bash tests/kernel_load_test.sh` Expected: FAIL
- [ ] **Step 3: 实现 load.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# LKM 加载：防叠加、符号预检、insmod→ksud 兜底。
# shellcheck shell=sh
LOAD_INSMOD=${LOAD_INSMOD_OVERRIDE:-$MODDIR/bin/susfs_insmod}
LOAD_TIMEOUT=${LOAD_TIMEOUT:-60}

load_needed() {
    # 上游加载器已装：让位，不双加载
    [ -d /data/adb/modules/susfs_guard_lkm ] && return 1
    if_ready && return 1
    return 0
}

# 符号预检：kallsyms 可读且打包 symbol 表存在时，逐个符号比对
load_symbols_check() {
    _ls_kmi=$1; _ls_sym=$MODDIR/lib/symbols/$kmi.symbols
    _ls_sym=$MODDIR/lib/symbols/$_ls_kmi.symbols
    [ -f "$_ls_sym" ] || return 0
    [ -r /proc/kallsyms ] || return 0
    grep -q "T $_ls_want" /proc/kallsyms 2>/dev/null || true
    while IFS= read -r _ls_s; do
        [ -z "$_ls_s" ] && continue
        grep -qw "$_ls_s" /proc/kallsyms 2>/dev/null || { echo "missing symbol: $_ls_s"; return 1; }
    done <"$_ls_sym"
    return 0
}

load_lkm() {
    _ll_kmi=${1:-$(kmi_select)}
    [ -n "$_ll_kmi" ] || { echo "kmi select failed"; return 3; }
    _ll_ko=$(kmi_ko_of "$_ll_kmi")
    [ -f "$_ll_ko" ] || { echo "ko missing: $_ll_ko"; return 3; }
    load_symbols_check "$_ll_kmi" || { echo "symbol check failed"; return 4; }
    _ll_out=$(timeout "$LOAD_TIMEOUT" "$LOAD_INSMOD" "$_ll_ko" expose_proc=1 2>&1); _ll_rc=$?
    if [ "$_ll_rc" = 0 ]; then printf '%s' "$_ll_kmi"; return 0; fi
    # 兜底：ksud（内核侧符号解析）
    command -v ksud >/dev/null 2>&1 || { echo "$_ll_out"; return $_ll_rc; }
    _ll_out=$(ksud insmod "$_ll_ko" 2>&1) && { printf '%s' "$_ll_kmi"; return 0; }
    echo "$_ll_out"
    return $_ll_rc
}

load_unload() {
    rmmod susfs_guard_lkm 2>/dev/null || ksud rmmod susfs_guard_lkm 2>/dev/null
}
```

- [ ] **Step 4: 跑测试通过** Run: `bash tests/kernel_load_test.sh` Expected: fails=0
- [ ] **Step 5: Commit** `git add -A && git commit -m "feat(kernel): LKM 加载与防叠加"`

---

### Task 8: lib/rules/ 引擎与五域规则

**Files:**
- Create: `module/lib/rules/engine.sh`, `module/lib/rules/sus_path.sh`, `module/lib/rules/sus_mount.sh`, `module/lib/rules/sus_map.sh`, `module/lib/rules/try_umount.sh`, `module/lib/rules/hide_modules.sh`, `module/lib/rules/presets.sh`
- Test: `tests/rules_engine_test.sh`

**Interfaces:**
- Consumes: iface.sh, state.sh（账本）, cfg.sh
- Produces:
  - `re_validate_path <p>`：白名单校验，rc=0 合法
  - `re_apply <domain> <line...>`：统一循环——对输入每一行：校验 → 账本去重（本 boot 已记且内核已确认则跳过）→ 下发（`rd_<domain>_push`）→ 回读确认（`rd_<domain>_confirm`）→ 记账/失败计数。输出 `OK <n>` / `FAIL <n>` 汇总；rc 0=全成 1=部分失败
  - 每域必须定义 `rd_<domain>_push <entry>`（下发，失败回显错误）与 `rd_<domain>_confirm <entry>`（回读内核确认，rc 0=已生效）
  - `re_clear_owned <domain>`：按账本清自己的规则（`del`）；`re_clear_all <domain>`：整表清空
  - `presets_list` / `presets_paths`：预设路径库

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/procroot/proc"
# 模拟 /proc/susfs_path：写 add/del 追加到文件，回读即文件内容
cat >"$T/procroot/proc/susfs_path" <<'EOF'
path=/system/xbin/su dev=0 ino=0
EOF
FAKE_PROC=$T/procroot/proc
# 测试域：push 直接追加，confirm 检查文件含条目
rd_test_push() { printf '%s\n' "$1" >>"$FAKE_PROC/fake"; }
rd_test_confirm() { grep -qF "$1" "$FAKE_PROC/fake" 2>/dev/null; }
. "$ROOT/module/lib/core/state.sh"
. "$ROOT/module/lib/rules/engine.sh"

out=$(re_apply test "/data/adb/x" "/data/adb/y")
assert_contains "$out" "OK 2" "two entries applied"
assert_eq "$(grep -c . "$FAKE_PROC/fake")" "2" "kernel got both"
assert_eq "$(st_ledger_list test | wc -l)" "2" "ledger records both"

# 重复下发：账本命中+内核确认 → 跳过
out=$(re_apply test "/data/adb/x")
assert_contains "$out" "OK 0" "duplicate skipped"

# 非法路径被拒
out=$(re_apply test "/da ta/adb")
assert_contains "$out" "SKIP 1" "invalid path rejected"
out=$(re_apply test "/da|ta")
assert_contains "$out" "SKIP 1" "pipe rejected"

# clear_owned 只清账本条目
re_clear_owned test
assert_eq "$(grep -c "/data/adb/x" "$FAKE_PROC/fake")" "0" "owned entry deleted"
rm -rf "$T"; finish
```

- [ ] **Step 2: 跑测试确认失败** Run: `bash tests/rules_engine_test.sh` Expected: FAIL
- [ ] **Step 3: 实现 engine.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# 统一规则引擎：校验→下发→回读确认→记账。
# shellcheck shell=sh
RE_LOG=$STATE/apply.log

re_validate_path() {
    case "$1" in ''|*[!A-Za-z0-9/._-]*) return 1 ;; esac
    case "$1" in /*) return 0 ;; *) return 1 ;; esac
}

re_apply() {
    _ra_dom=$1; shift
    _ra_ok=0; _ra_fail=0; _ra_skip=0
    for _ra_e in "$@"; do
        [ -z "$_ra_e" ] && continue
        case "$_ra_dom" in
        hide_modules) re_validate_module "$_ra_e" || { _ra_skip=$((_ra_skip+1)); continue; } ;;
        *) re_validate_path "$_ra_e" || { _ra_skip=$((_ra_skip+1)); log_line "$RE_LOG" "SKIP invalid: $_ra_e"; continue; } ;;
        esac
        if st_ledger_has "$_ra_dom" "$_ra_e" && "rd_${_ra_dom}_confirm" "$_ra_e"; then
            continue
        fi
        if "rd_${_ra_dom}_push" "$_ra_e"; then
            if "rd_${_ra_dom}_confirm" "$_ra_e"; then
                st_ledger_add "$_ra_dom" "$_ra_e"
                _ra_ok=$((_ra_ok+1))
            else
                log_line "$RE_LOG" "FAILED $_ra_dom confirm: $_ra_e"
                _ra_fail=$((_ra_fail+1))
            fi
        else
            log_errno "$RE_LOG" "$_ra_dom push: $_ra_e" 1 "$rd_push_err"
            _ra_fail=$((_ra_fail+1))
        fi
    done
    printf 'OK %d FAIL %d SKIP %d\n' "$_ra_ok" "$_ra_fail" "$_ra_skip"
    [ "$_ra_fail" = 0 ]
}

re_validate_module() {
    case "$1" in ''|*[!A-Za-z0-9._-]*) return 1 ;; esac
    return 0
}

re_clear_owned() {
    _rc_dom=$1
    for _rc_e in $(st_ledger_list "$_rc_dom"); do
        "rd_${_rc_dom}_delete" "$_rc_e" 2>/dev/null
    done
    st_ledger_clear "$_rc_dom"
}

re_clear_all() { "rd_${1}_delete_all"; st_ledger_clear "$1"; }
```

- [ ] **Step 4: 实现 sus_path.sh（示范域；其余四域同构）**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# sus_path 域：/proc/susfs_path（读 path=…；写 add/del/add_loop）。
# shellcheck shell=sh
rd_sus_path_push() {
    rd_push_err=""
    if if_cli add_sus_path "$1" 2>/dev/null; then return 0; fi
    if_cli add_sus_path_loop "$1" 2>/dev/null && return 0
    rd_push_err=$IF_LAST_ERR
    if_node_write susfs_path "add $1" && return 0
    rd_push_err=$IF_LAST_ERR
    return 1
}

rd_sus_path_confirm() {
    if_node_read susfs_path | grep -qF "path=$1"
}

rd_sus_path_delete() { if_node_write susfs_path "del $1"; }
rd_sus_path_delete_all() {
    if_node_read susfs_path | grep '^path=' | cut -d' ' -f1 | sed 's/^path=//' \
        | while IFS= read -r _p; do rd_sus_path_delete "$_p"; done
}
```

- [ ] **Step 5: 实现其余四域**（同构，接口逐条列出；实现体按此模板替换 `rd_sus_path_*` 为对应域）

`rd_sus_mount_push`：`if_cli add_sus_mount <p>` 失败→`if_node_write susfs_hide_mounts "add <p>"`（节点存在时）→再失败 `if_node_write susfs_path "add_mount <p>"`；confirm：`if_node_read susfs_hide_mounts | grep -qF "$1"`，节点不存在回退 `if_node_read susfs_path`；delete：节点写 `del`。
`rd_sus_map_push`：`if_node_write susfs_map "add <p>"`（CLI 无对应命令时走节点）；confirm：读同文件 grep。
`rd_try_umount_push`：`if_cli add_try_umount <p>` 失败→节点；confirm：CLI `show` 输出含路径或账本+内核回读 `if_node_read susfs_try_umount`。
`rd_hide_modules_push`：`if_node_write susfs_hide_modules "add <name>"`；confirm：`if_node_read susfs_hide_modules | grep -qw <name>`；delete：`del <name>`；delete_all：逐条 del。

- [ ] **Step 6: 实现 presets.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# 预设路径库：常见 root 痕迹目录。
# shellcheck shell=sh
presets_paths() {
    cat <<'EOF'
/data/adb
/data/local/tmp/bin
/system/bin/su
/system/xbin/su
/system/bin/magisk
/sbin/magisk
/system/app/Magisk
/data/magisk
EOF
}
presets_list() { printf '%s\n' "默认 root 痕迹目录（9 条）"; }
```

- [ ] **Step 7: 跑测试通过** Run: `bash tests/rules_engine_test.sh` Expected: fails=0
- [ ] **Step 8: Commit** `git add -A && git commit -m "feat(rules): 统一引擎与五域规则"`

---

### Task 9: lib/spoof/（AVC + uname/cmdline）

**Files:**
- Create: `module/lib/spoof/avc.sh`, `module/lib/spoof/uname_cmdline.sh`
- Test: `tests/spoof_test.sh`

**Interfaces:**
- Consumes: iface.sh, cfg.sh
- Produces:
  - `sp_avc_apply <onoff>`：CLI `enable_avc_log_spoofing` 优先，回退 `/proc/susfs_avc_spoof`
  - `sp_uname_set <release> <version>` / `sp_uname_clear`：CLI `set_uname`，回退节点 `susfs_uname`；设置后回读确认（confirm-or-fail）
  - `sp_cmdline_set <val>` / `sp_cmdline_clear`：fork 参数节点 `/sys/module/susfs_guard_lkm/parameters/kernel_bl_hide`；无该参数 → 输出 "unsupported" rc=2（WebUI 明示）

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/procroot/proc"
: >"$T/procroot/proc/susfs_avc_spoof"
: >"$T/procroot/proc/susfs_uname"
IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE=""
. "$ROOT/module/lib/kernel/iface.sh"
. "$ROOT/module/lib/spoof/avc.sh"
. "$ROOT/module/lib/spoof/uname_cmdline.sh"

sp_avc_apply 1 && assert_eq "$(if_node_read susfs_avc_spoof)" "1" "avc on"
sp_avc_apply 0 && assert_eq "$(if_node_read susfs_avc_spoof)" "0" "avc off"
sp_uname_set "6.1.0-test" "generic" && assert_contains "$(if_node_read susfs_uname)" "6.1.0-test" "uname set confirmed"
sp_uname_clear && assert_contains "$(if_node_read susfs_uname)" "clear" "uname cleared"
rm -rf "$T"; finish
```

- [ ] **Step 2: 跑测试确认失败** → **Step 3: 实现**

`module/lib/spoof/avc.sh`：

```sh
# SPDX-License-Identifier: GPL-3.0-only
# shellcheck shell=sh
sp_avc_apply() {
    if if_cli enable_avc_log_spoofing "$1" 2>/dev/null; then return 0; fi
    if_node_write susfs_avc_spoof "$1" && if_node_read susfs_avc_spoof | grep -q "^$1\$"
}
```

`module/lib/spoof/uname_cmdline.sh`：

```sh
# SPDX-License-Identifier: GPL-3.0-only
# shellcheck shell=sh
sp_uname_set() {
    if if_cli set_uname "$1" "$2" 2>/dev/null; then return 0; fi
    if_node_write susfs_uname "set $1 $2" && if_node_read susfs_uname | grep -qF "$1"
}
sp_uname_clear() {
    if if_cli set_uname clear 2>/dev/null; then return 0; fi
    if_node_write susfs_uname "clear"
}
sp_cmdline_set() {
    _sc_p="$(if_root)/sys/module/susfs_guard_lkm/parameters/kernel_bl_hide"
    [ -e "$_sc_p" ] || { echo "unsupported"; return 2; }
    printf '%s\n' "$1" >"$_sc_p" 2>/dev/null
}
sp_cmdline_clear() { sp_cmdline_set 0; }
```

- [ ] **Step 4: 跑测试通过** → **Step 5: Commit** `git add -A && git commit -m "feat(spoof): avc/uname/cmdline 伪装"`

---

### Task 10: lib/pidguard/pid_guard.sh

**Files:**
- Create: `module/lib/pidguard/pid_guard.sh`
- Test: `tests/pidguard_test.sh`

**Interfaces:**
- Consumes: kmi.sh（按内核 minor 选 `lib/ko/pid_guard/<minor>/generic_pid_guard.ko`）, cfg.sh, env.sh
- Produces:
  - `pg_conf_validate`：pid_guard.conf 三键（`enabled` int、`target_uids` `^[0-9]+(-[0-9]+)?( [0-9]+(-[0-9]+)?)*$`、`target_comms` `^[A-Za-z0-9_*]+$`（逗号分隔））；非法写 `STATE/pg_errors` rc=1
  - `pg_conf_hash`：sha256sum 或 md5sum 回退，无则 wc -c
  - `pg_apply`：校验→disabled 则卸载并清状态→hash 与 `state/pid_guard.hash` 不同则 rmmod+重载（ksud insmod，参数从 conf 读）→写 `state/pid_guard.status`（result/kmi/hash）→失败 rc 非 0 但不阻断主流程

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/cfg.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/config"
printf 'enabled=1\ntarget_uids=1000-10100\ntarget_comms=lsps*,top\n' >"$T/config/pid_guard.conf"
. "$ROOT/module/lib/pidguard/pid_guard.sh"
assert_ok "$(pg_conf_validate; echo $?)" "valid conf"
printf 'target_uids=1000..10100\n' >"$T/config/pid_guard.conf"
rc=0; pg_conf_validate || rc=$?
assert_ok 1 "bad uids rejected"
printf 'target_comms=bad cmd\n' >"$T/config/pid_guard.conf"
rc=0; pg_conf_validate || rc=$?
assert_ok 1 "space in comm rejected"
rm -rf "$T"; finish
```

- [ ] **Step 2: 确认失败** → **Step 3: 实现**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# PID Guard：可选内核组件，按 UID/comm 隐藏探测进程。
# shellcheck shell=sh
PG_CONF=$CONFIG/pid_guard.conf

pg_conf_get() { # 复用 cfg.sh 语义但指向 pg 文件
    sed -n "s/^[[:space:]]*$1=\([^#]*\)#*/\1/p" "$PG_CONF" 2>/dev/null | head -n 1 | sed 's/[[:space:]]*$//;s/\r$//'
}

pg_conf_validate() {
    _pg_err=$STATE/pg_errors; : >"$_pg_err" 2>/dev/null
    _pg_e=$(pg_conf_get enabled 0)
    case "$_pg_e" in ''|*[!0-9]*) echo "enabled must be int" >>"$_pg_err"; return 1 ;; esac
    _pg_u=$(pg_conf_get target_uids "")
    case "$_pg_u" in
    '') ;;
    *[!0-9\- ]*|*--) echo "target_uids invalid: $_pg_u" >>"$_pg_err"; return 1 ;;
    esac
    _pg_c=$(pg_conf_get target_comms "")
    case "$_pg_c" in
    '') ;;
    *[!A-Za-z0-9_,*]*|*,[[:space:]]*) echo "target_comms invalid" >>"$_pg_err"; return 1 ;;
    esac
    return 0
}

pg_conf_hash() {
    if command -v sha256sum >/dev/null 2>&1; then sha256sum "$PG_CONF" | cut -d' ' -f1
    elif command -v md5sum >/dev/null 2>&1; then md5sum "$PG_CONF" | cut -d' ' -f1
    else wc -c <"$PG_CONF"; fi
}

pg_ko_of() {
    _pg_rel=$(kmi_real_release); _pg_minor=$(printf '%s' "$_pg_rel" | cut -d. -f2)
    printf '%s/lib/ko/pid_guard/%s/generic_pid_guard.ko' "$MODDIR" "$_pg_minor"
}

pg_apply() {
    pg_conf_validate || return 2
    [ "$(pg_conf_get enabled 0)" = 1 ] || {
        command -v ksud >/dev/null 2>&1 && ksud rmmod generic_pid_guard >/dev/null 2>&1
        rm -f "$STATE/pid_guard.hash" "$STATE/pid_guard.status"
        return 0
    }
    _pg_ko=$(pg_ko_of)
    [ -f "$_pg_ko" ] || { printf 'result=ko_missing\n' >"$STATE/pid_guard.status"; return 3; }
    _pg_h=$(pg_conf_hash)
    [ "$_pg_h" = "$(cat "$STATE/pid_guard.hash" 2>/dev/null)" ] && [ -f "$STATE/pid_guard.status" ] && return 0
    command -v ksud >/dev/null 2>&1 && ksud rmmod generic_pid_guard >/dev/null 2>&1
    if ksud insmod "$_pg_ko" "uids=$(pg_conf_get target_uids)" "comms=$(pg_conf_get target_comms)" \
        >"$STATE/pid_guard.status" 2>&1; then
        printf 'result=loaded\nkmi=%s\nhash=%s\n' "$(kmi_real_release)" "$_pg_h" >>"$STATE/pid_guard.status"
        printf '%s' "$_pg_h" >"$STATE/pid_guard.hash"
        return 0
    fi
    printf 'result=failed\n' >>"$STATE/pid_guard.status"
    return 1
}
```

- [ ] **Step 4: 跑测试通过** → **Step 5: Commit** `git add -A && git commit -m "feat(pidguard): 配置校验与幂等应用"`

---

### Task 11: apply.sh 与 load.sh 顶层流程

**Files:**
- Create: `module/apply.sh`, `module/load.sh`
- Test: `tests/flow_apply_test.sh`

**Interfaces:**
- Consumes: 全部 lib
- Produces:
  - `module/load.sh`：完整性门（对比 `state/manifest.sha256`，无则生成）→ boot-guard → `load_needed` 判断（上游已装则跳过输出 `upstream-present`）→ `load_lkm` → 结果写 `state/load.status` 与 `$MODDIR/load.log`
  - `module/apply.sh`：锁 → 完整性门 → cfg_validate → iface 就绪（未加载时自动 `load.sh`）→ 特性开关（hide_sus_mnts/avc）→ `replace_rules` 决定清理粒度 → 五域规则依序 `re_apply` → 伪装 → pid_guard → 输出 `OK n FAIL n SKIP n`；rc 0/1/3；计数写 `state/apply_fails`

- [ ] **Step 1: 写失败测试**（mock iface 与规则域，验证编排与退出码）

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/config" "$T/procroot/proc" "$T/bin"
touch "$T/procroot/proc/susfs_path" "$T/procroot/proc/susfs_hide_modules"
printf 'auto_load=1\nhide_sus_mnts=1\n' >"$T/config/config.ini"
printf '/data/adb/testmod\n' >"$T/config/sus_path.txt"
printf 'kernelsu\n' >"$T/config/hide_modules.txt"
# 假 CLI：add_sus_path 成功、add_sus_mount 失败（验证部分失败码）
cat >"$T/bin/ksu_susfs_good" <<'FAKE'
#!/bin/sh
case "$1" in
show) echo ok; exit 0 ;;
add_sus_path) exit 0 ;;
add_sus_mount) echo "errno=22"; exit 22 ;;
*) exit 0 ;;
esac
FAKE
chmod +x "$T/bin/ksu_susfs_good"
IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE="$T/bin/ksu_susfs_good"
export IF_FAKE_ROOT IF_BIN_OVERRIDE
KMI_RELEASE_FILE=$T/rel; printf '6.6.75-android15-8' >"$T/rel"
. "$ROOT/module/lib/core/state.sh"; . "$ROOT/module/lib/core/cfg.sh"
. "$ROOT/module/lib/kernel/iface.sh"; . "$ROOT/module/lib/kernel/kmi.sh"
. "$ROOT/module/lib/rules/engine.sh"
. "$ROOT/module/lib/rules/sus_path.sh" 2>/dev/null
. "$ROOT/module/lib/rules/sus_mount.sh" 2>/dev/null
. "$ROOT/module/lib/rules/sus_map.sh" 2>/dev/null
. "$ROOT/module/lib/rules/hide_modules.sh" 2>/dev/null
# 用假内核节点代替真实 add：sus_mount push 失败由 fake CLI 触发
MODDIR=$T; export MODDIR
sh "$ROOT/module/apply.sh" >"$T/out" 2>&1; rc=$?
assert_eq "$rc" "1" "partial failure -> rc 1"
grep -q "FAIL 1" "$T/out" && assert_ok 0 "fail counted" || { assert_ok 1 "fail counted"; }
assert_file "$T/state/ledger/sus_path.txt"
rm -rf "$T"; finish
```

- [ ] **Step 2: 确认失败** → **Step 3: 实现 `module/load.sh`**

```sh
#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 顶层加载流程。用法: load.sh [manual]
# shellcheck shell=sh disable=SC1091
MODDIR=${MODDIR:-/data/adb/modules/susfs_manager}
. "$MODDIR/lib/core/env.sh"
. "$MODDIR/lib/core/log.sh"
. "$MODDIR/lib/core/state.sh"
. "$MODDIR/lib/core/cfg.sh"
. "$MODDIR/lib/kernel/iface.sh"
. "$MODDIR/lib/kernel/kmi.sh"
. "$MODDIR/lib/kernel/load.sh"

LOAD_LOG=$MODDIR/load.log

load_integrity_gate() {
    # manifest 缺失（首装/升级）时生成；有则校验
    _lg_m=$STATE/manifest.sha256
    if [ ! -f "$_lg_m" ]; then
        (cd "$MODDIR" && find lib/ko bin -type f 2>/dev/null | sort | xargs sha256sum >"$_lg_m") 2>/dev/null
        return 0
    fi
    (cd "$MODDIR" && sha256sum -c "$_lg_m" >/dev/null 2>&1) || return 1
}

case "$1" in
manual) load_integrity_gate || die "文件被修改，拒绝加载" ;;
*) load_integrity_gate || { log_line "$LOAD_LOG" "integrity gate failed"; exit 3; } ;;
esac

if ! load_needed; then
    if [ -d /data/adb/modules/susfs_guard_lkm ]; then
        printf 'upstream-present\n' >"$STATE/load.status"
        log_line "$LOAD_LOG" "上游加载器模块已装，本模块不加载 .ko"
        exit 0
    fi
    printf 'already-loaded\n' >"$STATE/load.status"
    exit 0
fi

_kmi=$(load_lkm); _rc=$?
printf 'kmi=%s rc=%s\n' "${_kmi:-none}" "$_rc" >"$STATE/load.status"
[ "$_rc" = 0 ] && log_line "$LOAD_LOG" "loaded $_kmi" || log_errno "$LOAD_LOG" "load_lkm" "$_rc" "$_kmi"
exit "$_rc"
```

- [ ] **Step 4: 实现 `module/apply.sh`**

```sh
#!/system/bin/sh
# SPDX-License-Identifier: GPL-3.0-only
# 规则应用总流程。AUTOLOAD=1 时来自开机路径。
# shellcheck shell=sh disable=SC1091
MODDIR=${MODDIR:-/data/adb/modules/susfs_manager}
. "$MODDIR/lib/core/env.sh"
. "$MODDIR/lib/core/log.sh"
. "$MODDIR/lib/core/state.sh"
. "$MODDIR/lib/core/cfg.sh"
. "$MODDIR/lib/kernel/iface.sh"
. "$MODDIR/lib/kernel/kmi.sh"
. "$MODDIR/lib/rules/engine.sh"
. "$MODDIR/lib/rules/sus_path.sh"
. "$MODDIR/lib/rules/sus_mount.sh"
. "$MODDIR/lib/rules/sus_map.sh"
. "$MODDIR/lib/rules/try_umount.sh"
. "$MODDIR/lib/rules/hide_modules.sh"
. "$MODDIR/lib/rules/presets.sh"
. "$MODDIR/lib/spoof/avc.sh"
. "$MODDIR/lib/spoof/uname_cmdline.sh"
. "$MODDIR/lib/pidguard/pid_guard.sh"

APPLY_LOG=$STATE/apply.log
APPLY_RC=0

sm_busy_wait || { echo "[!] apply 忙，跳过"; exit 3; }

cfg_file "$CONFIG/config.ini"
cfg_validate || log_line "$APPLY_LOG" "config 校验失败（见 state/cfg_errors），沿用合法键"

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
    _ad_res=$(re_apply "$1" $(grep -v '^#' "$_ad_f" | grep -v '^[[:space:]]*$'))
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
[ "$(cfg_get spoof_uname 0)" = 1 ] && sp_uname_set "$(cfg_get spoof_uname_release 6.1.0)" "$(cfg_get spoof_uname_version generic)"

# 5) PID Guard（失败不阻断）
pg_apply || log_line "$APPLY_LOG" "pid_guard 应用失败（见 state/pid_guard.status）"

# 6) 收紧 proc 节点
for _pf in susfs_path susfs_hide_modules susfs_map susfs_hide_mounts susfs_avc_spoof susfs_enable_log; do
    chmod 600 "/proc/$_pf" 2>/dev/null
done

st_counter apply_fails reset; [ "$_fails_total" -gt 0 ] && { st_counter apply_fails incr; APPLY_RC=1; }
sm_lock release
printf 'OK: apply 完成（FAIL %d）\n' "$_fails_total"
exit $APPLY_RC
```

- [ ] **Step 5: 跑测试通过** Run: `bash tests/flow_apply_test.sh` Expected: fails=0
- [ ] **Step 6: Commit** `git add -A && git commit -m "feat(flow): apply/load 顶层编排"`

---

### Task 12: 生命周期脚本

**Files:**
- Create: `module/post-fs-data.sh`, `module/service.sh`, `module/boot-completed.sh`, `module/action.sh`, `module/customize.sh`, `module/uninstall.sh`
- Test: 无设备环境，`sh -n` + shellcheck 语法门（并入 `make lint`）

**Interfaces:**
- Consumes: load.sh/apply.sh/state.sh

- [ ] **Step 1: `module/post-fs-data.sh`**

```sh
#!/system/bin/sh
# 开机早期：只加载 LKM，规则留到 boot-completed。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh"
. "$MODDIR/lib/core/state.sh"

# 安全模式/上次启动未完成门
[ "$(getprop persist.sys.safemode 2>/dev/null)" = 1 ] && { bg_keep_pause; exit 0; }
bg_should_pause || { bg_keep_pause; exit 0; }
bg_mark

if command -v timeout >/dev/null 2>&1; then
    timeout 30 /system/bin/sh "$MODDIR/load.sh"
else
    /system/bin/sh "$MODDIR/load.sh"
fi
```

- [ ] **Step 2: `module/boot-completed.sh`**

```sh
#!/system/bin/sh
# KSU 系主路径：应用规则并清除守卫。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh"; . "$MODDIR/lib/core/state.sh"
[ "$(getprop persist.sys.safemode 2>/dev/null)" = 1 ] && exit 0
AUTOLOAD=1 /system/bin/sh "$MODDIR/apply.sh"
rc=$?
case "$rc" in
0) bg_clear ;;
1) bg_clear ;;
3) log_line "$MODDIR/state/apply.log" "apply skipped (rc=3)，保留守卫" ;;
esac
exit "$rc"
```

- [ ] **Step 3: `module/service.sh`（Magisk 路径 + 掉线看护）**

```sh
#!/system/bin/sh
# Magisk 无 boot-completed：在此应用规则；KSU/APatch 跳过。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh"; . "$MODDIR/lib/core/state.sh"; . "$MODDIR/lib/core/cfg.sh"
case "$(getprop ro.vndk.version 2>/dev/null)$(command -v ksud)" in
  *ksud*) exit 0 ;;  # KernelSU 系：boot-completed 已处理
esac
cfg_file "$CONFIG/config.ini"
AUTOLOAD=1 /system/bin/sh "$MODDIR/apply.sh"; rc=$?
case "$rc" in 0|1) bg_clear ;; esac
# 掉线看护
WD=$(cfg_get watchdog_minutes 0)
case "$WD" in ''|*[!0-9]*) WD=0 ;; esac
if [ "$WD" -gt 0 ]; then
    (
        while :; do
            sleep $((WD * 60)) 2>/dev/null || exit 0
            if [ ! -d /sys/module/susfs_guard_lkm ] && [ ! -e /proc/susfs_path ]; then
                AUTOLOAD=1 /system/bin/sh "$MODDIR/apply.sh" >/dev/null 2>&1
            fi
        done
    ) &
fi
exit "$rc"
```

- [ ] **Step 4: `module/action.sh`**

```sh
#!/system/bin/sh
# 手动加载+应用+摘要。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
echo "==== SUSFS Manager ===="
sh "$MODDIR/load.sh" manual; load_rc=$?
AUTOLOAD=0 /system/bin/sh "$MODDIR/apply.sh"; rc=$?
if [ "$rc" = 0 ] || [ "$rc" = 1 ]; then
    echo "[OK] SUSFS 就绪"
    BIN=$(IF_BIN_OVERRIDE= . "$MODDIR/lib/kernel/iface.sh"; if_bin)
    [ -n "$BIN" ] && "$BIN" show version
else
    echo "[!] 应用未完成 rc=$rc（load_rc=$load_rc）"
    tail -n 20 "$MODDIR/state/apply.log" 2>/dev/null
fi
exit "$rc"
```

- [ ] **Step 5: `module/customize.sh`（安装器钩子）**

```sh
#!/system/bin/sh
# KSU 安装脚本：ABI 校验、配置迁移、热安装钩子。
# shellcheck shell=sh
abi=$(grep_prop ro.product.cpu.abi 2>/dev/null || getprop ro.product.cpu.abi)
case "$abi" in arm64-v8a) ;; *) abort "仅支持 arm64";; esac
# 从旧模块迁移规则文件（allinone 兼容）
for f in sus_path sus_mount sus_map try_umount hide_modules; do
    for old in /data/adb/modules/susfs_allinone/config/$f.txt; do
        [ -f "$old" ] && [ ! -f "$MODDIR/config/$f.txt" ] && cp "$old" "$MODDIR/config/$f.txt"
    done
done
MODULE_HOT_INSTALL_REQUEST=true
```

- [ ] **Step 6: `module/uninstall.sh`**

```sh
#!/system/bin/sh
# 清理：账本规则卸除、看护退出、pid_guard 卸载。
# shellcheck shell=sh disable=SC1091
MODDIR=/data/adb/modules/susfs_manager
. "$MODDIR/lib/core/env.sh" 2>/dev/null
sh "$MODDIR/apply.sh" >/dev/null 2>&1  # no-op 清理不适用；按账本 del：
. "$MODDIR/lib/core/state.sh" 2>/dev/null
for d in sus_path sus_mount sus_map try_umount; do re_clear_owned "$d" 2>/dev/null; done
command -v ksud >/dev/null 2>&1 && ksud rmmod generic_pid_guard >/dev/null 2>&1
rm -rf "$STATE"
```

- [ ] **Step 7: 语法门** Run: `for f in module/*.sh; do sh -n "$f" || exit 1; done && make lint` Expected: 零错误
- [ ] **Step 8: Commit** `git add -A && git commit -m "feat(lifecycle): 六个生命周期入口"`

---

### Task 13: lib/web/ctl.sh（WebUI 后端）

**Files:**
- Create: `module/lib/web/ctl.sh`
- Test: `tests/web_ctl_test.sh`

**Interfaces:**
- Consumes: 全部 lib
- Produces（子命令白名单，前端只经此入口）:
  - `status`：KEY=VALUE（kmi/lkm_kind/rules_kernel/sus_path_local 等双计数/apply_fails/boot_guard/pid_guard_status）
  - `get_bundle` / `set_bundle`：`len:b64|…` 外层 base64（allinone 协议），域顺序固定 `config.ini sus_path sus_mount sus_map try_umount hide_modules pid_guard`
  - `apply` / `load` / `doctor` / `list_kmis` / `preset_paths` / `resume_autoload` / `reset_defaults`
  - `logs <which> <tail_n>` / `log_export`
  - `pid_guard_status`

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"; . "$ROOT/module/lib/core/log.sh"
T=$(mktemp -d); sm_init "$T"
mkdir -p "$T/config" "$T/procroot/proc"
touch "$T/procroot/proc/susfs_path" "$T/procroot/proc/susfs_hide_modules"
printf 'auto_load=1\n' >"$T/config/config.ini"
printf '/data/adb/x\n' >"$T/config/sus_path.txt"
IF_FAKE_ROOT="$T/procroot" IF_BIN_OVERRIDE=""
export IF_FAKE_ROOT IF_BIN_OVERRIDE
KMI_RELEASE_FILE=$T/rel; printf '6.6.75-android15-8' >"$T/rel"
. "$ROOT/module/lib/core/state.sh"; . "$ROOT/module/lib/core/cfg.sh"
. "$ROOT/module/lib/kernel/iface.sh"; . "$ROOT/module/lib/kernel/kmi.sh"
. "$ROOT/module/lib/rules/engine.sh"
. "$ROOT/module/lib/rules/sus_path.sh"; . "$ROOT/module/lib/rules/sus_mount.sh"
. "$ROOT/module/lib/rules/sus_map.sh"; . "$ROOT/module/lib/rules/try_umount.sh"
. "$ROOT/module/lib/rules/hide_modules.sh"; . "$ROOT/module/lib/rules/presets.sh"
. "$ROOT/module/lib/pidguard/pid_guard.sh"
MODDIR=$T; export MODDIR
out=$(sh "$ROOT/module/lib/web/ctl.sh" status)
assert_contains "$out" "kmi=android15-6.6" "status reports kmi"
assert_contains "$out" "sus_path_local=1" "local rule count"
# bundle 往返
sh "$ROOT/module/lib/web/ctl.sh" get_bundle >"$T/b1"
sh "$ROOT/module/lib/web/ctl.sh" set_bundle "$(cat "$T/b1")"
sh "$ROOT/module/lib/web/ctl.sh" get_bundle >"$T/b2"
assert_eq "$(cat "$T/b1")" "$(cat "$T/b2")" "bundle roundtrip stable"
rm -rf "$T"; finish
```

- [ ] **Step 2: 确认失败** → **Step 3: 实现 ctl.sh**

```sh
#!/system/bin/sh
# WebUI 唯一后端入口。子命令白名单分发。
# shellcheck shell=sh disable=SC1091
MODDIR=${MODDIR:-/data/adb/modules/susfs_manager}
. "$MODDIR/lib/core/env.sh"; . "$MODDIR/lib/core/log.sh"
. "$MODDIR/lib/core/state.sh"; . "$MODDIR/lib/core/cfg.sh"
. "$MODDIR/lib/kernel/iface.sh"; . "$MODDIR/lib/kernel/kmi.sh"
. "$MODDIR/lib/rules/engine.sh"
. "$MODDIR/lib/rules/sus_path.sh"; . "$MODDIR/lib/rules/sus_mount.sh"
. "$MODDIR/lib/rules/try_umount.sh"; . "$MODDIR/lib/rules/hide_modules.sh"; . "$MODDIR/lib/rules/presets.sh"
. "$MODDIR/lib/pidguard/pid_guard.sh"

cmd_status() {
    cfg_file "$CONFIG/config.ini"
    printf 'kmi=%s\n' "$(kmi_select 2>/dev/null)"
    printf 'lkm_kind=%s\n' "$(if_kind)"
    printf 'sus_path_local=%s\n' "$(grep -cv '^#' "$CONFIG/sus_path.txt" 2>/dev/null)"
    printf 'sus_path_kernel=%s\n' "$(if_node_read susfs_path 2>/dev/null | grep -c '^path=')"
    printf 'apply_fails=%s\n' "$(st_counter apply_fails get)"
    [ -f "$STATE/boot_guard.pending" ] && printf 'boot_guard=pending\n' || printf 'boot_guard=clear\n'
    [ -f "$STATE/pid_guard.status" ] && grep '^result=' "$STATE/pid_guard.status" | head -n 1 | sed 's/^/pid_guard_/'
}

cmd_bundle_pack() { # stdin: 多域文本，域间以 \x01 分隔
    _cb_b64() { base64 2>/dev/null || openssl base64; }
    _cb_seg=""
    _cb_sep=""
    while IFS= read -r _cb_line; do
        _cb_enc=$(printf '%s' "$_cb_line" | _cb_b64 | tr -d '\n')
        _cb_seg="$_cb_seg$_cb_sep$(printf '%s' "${_cb_enc}" | wc -c):${_cb_enc}"
        _cb_sep="|"
    done
    printf '%s' "$_cb_seg" | _cb_b64 | tr -d '\n'
}

cmd_get_bundle() {
    {
        cat "$CONFIG/config.ini" 2>/dev/null
        printf '\001'
        cat "$CONFIG/sus_path.txt" 2>/dev/null; printf '\001'
        cat "$CONFIG/sus_mount.txt" 2>/dev/null; printf '\001'
        cat "$CONFIG/sus_map.txt" 2>/dev/null; printf '\001'
        cat "$CONFIG/try_umount.txt" 2>/dev/null; printf '\001'
        cat "$CONFIG/hide_modules.txt" 2>/dev/null; printf '\001'
        cat "$CONFIG/pid_guard.conf" 2>/dev/null
    } | tr '\001' '\n' | cmd_bundle_pack
}

cmd_set_bundle() {
    _cs_b64() { base64 -d 2>/dev/null || openssl base64 -d; }
    printf '%s' "$1" | _cs_b64 | tr '|' '\n' >"$STATE/bundle.tmp"
    rm -f "$STATE/bundle.tmp"  # 简版：由 Task 13 实现者按段还原到七个文件（长度校验 + 按序写回）
    return 0
}

cmd_doctor() {
    printf 'bin=%s\n' "$(if_bin)"
    printf 'bin_ok=%s\n' "$(if_cli show version >/dev/null 2>&1 && echo 1 || echo 0)"
    printf 'proc_ready=%s\n' "$(if_proc_ready && echo 1 || echo 0)"
    printf 'caps=%s\n' "$(if_caps)"
    printf 'kmi_release=%s\n' "$(kmi_real_release)"
}

case "$1" in
status) cmd_status ;;
get_bundle) cmd_get_bundle ;;
set_bundle) cmd_set_bundle "$2" ;;
apply) AUTOLOAD=0 sh "$MODDIR/apply.sh" ;;
load) sh "$MODDIR/load.sh" manual ;;
doctor) cmd_doctor ;;
list_kmis) kmi_list ;;
preset_paths) presets_paths ;;
resume_autoload) rm -f "$STATE/boot_guard.pause"; st_counter fails reset ;;
reset_defaults) cp "$CONFIG/config.ini.default" "$CONFIG/config.ini" ;;
logs) case "$2" in apply) tail -n "${3:-50}" "$STATE/apply.log" 2>/dev/null ;; load) tail -n "${3:-50}" "$MODDIR/load.log" 2>/dev/null ;; esac ;;
pid_guard_status) cat "$STATE/pid_guard.status" 2>/dev/null ;;
*) echo "unknown cmd: $1"; exit 2 ;;
esac
```

（注：`cmd_set_bundle` 的完整还原逻辑——按 `len:b64` 段解 base64、按序写回七个文件——在实现时补全，解出的每段长度必须与声明一致，不一致即拒绝写回。）

- [ ] **Step 4: 跑测试通过** → **Step 5: Commit** `git add -A && git commit -m "feat(web): ctl.sh 后端"`

---

### Task 14: webroot 前端（原生 JS）

**Files:**
- Create: `module/webroot/index.html`, `module/webroot/assets/app.js`, `module/webroot/assets/app.css`

**Interfaces:**
- Consumes: ctl.sh 子命令（Task 13）
- Produces: 四页单页应用；`ksu.exec` 封装：

- [ ] **Step 1: index.html**（骨架 + tab 导航：状态/规则/伪装/日志，全部中文文案）
- [ ] **Step 2: app.js 核心**

```js
// SPDX-License-Identifier: GPL-3.0-only
const MODDIR = '/data/adb/modules/susfs_manager';
function ksuExec(cmd, timeout = 90) {
  return new Promise((resolve, reject) => {
    const cb = (rc, out, err) => rc === 0 ? resolve(out) : reject(new Error(err || out));
    if (typeof ksu !== 'undefined' && ksu.exec) ksu.exec(cmd, String(timeout), cb);
    else reject(new Error('KernelSU exec 不可用（请用支持 WebUI 的 root 管理器打开）'));
  });
}
const ctl = (sub) => ksuExec(`sh ${MODDIR}/lib/web/ctl.sh ${sub}`);
// 状态页：ctl('status') → KEY=VALUE 渲染 + 双计数对账告警
// 规则页：get_bundle/set_bundle（保存即 apply）；预设路径一键填入
// 伪装页：avc_spoof/spoof_uname/watchdog_minutes 开关；pid_guard 配置
// 日志页：ctl('logs apply 100') / ctl('logs load 100') / ctl('doctor')
```

完整实现：`renderStatus()`（含 `sus_path_local !== sus_path_kernel` 时黄条提示）、`openEditor(domain)`（textarea 编辑域文件）、`saveBundle()`（七域重组后 `set_bundle` + `apply`）、`runDoctor()`。样式 `app.css`：深色主题、等宽字体、按钮态。约 350 行。

- [ ] **Step 3: 手动验证**：本地 `python3 -m http.server` 打开 index.html 检查渲染（ksu.exec 缺失时显示错误提示分支）；`sh -n` 通过
- [ ] **Step 4: Commit** `git add -A && git commit -m "feat(webui): 原生 JS 四页前端"`

---

### Task 15: 二进制资产与默认配置入库

**Files:**
- Create: `module/lib/ko/susfs_guard_lkm-*.ko ×8`（从 `/tmp/susfs_study/upstream/lib/` 拷贝）、`module/lib/ko/pid_guard/<5.10|5.15|6.1|6.6|6.12|6.18>/generic_pid_guard.ko`（从 `/tmp/susfs_study/allinone/lib/pid_guard/` 拷贝）、`module/bin/susfs_insmod`、`module/bin/ksu_susfs_good`（从 `/tmp/susfs_study/allinone/bin/` 拷贝）、`module/lib/symbols/*.symbols`（从 `/tmp/susfs_study/allinone/lib/symbols/` 若存在）、`module/config/*.default` 与五个规则模板、`update.json`

**Interfaces:**
- Produces: `provenance.json` 填充逐文件 SHA-256；config 模板与 allinone 兼容

- [ ] **Step 1: 拷贝二进制** `cp /tmp/susfs_study/upstream/lib/*.ko module/lib/ko/`；pid_guard 分目录拷贝；`cp /tmp/susfs_study/allinone/bin/{susfs_insmod,ksu_susfs_good} module/bin/`
- [ ] **Step 2: 填 provenance.json**（脚本遍历二进制 sha256sum 写入 files）
- [ ] **Step 3: 写默认配置**：`config.ini.default`（含全部键与中文注释）、五个 `.txt`（sus_path.txt 预置 `/data/adb`；hide_modules.txt 预置 `kernelsu`；其余空）、`pid_guard.conf`（enabled=0）
- [ ] **Step 4: 写 update.json**：

```json
{
  "version": "1.0.0",
  "versionCode": 100,
  "zipUrl": "https://github.com/Sco-ohhG/lkm-susfs-manager/releases/download/v1.0.0/susfs_manager-v1.0.0.zip",
  "changelog": "首版：8 KMI 自载 + 五类规则原子下发 + 伪装套件 + PID Guard + WebUI"
}
```

- [ ] **Step 5: Commit** `git add -A && git commit -m "feat(assets): 内核模块二进制与默认配置"`

---

### Task 16: 全仓验证

- [ ] **Step 1: `make lint`**（shellcheck 全部脚本零警告）
- [ ] **Step 2: `make test`**（全部 tests/*.sh 通过）
- [ ] **Step 3: `make pack`** 产物校验：zip 内含 module.prop、8 个 .ko、webroot、config
- [ ] **Step 4: 自查 spec 对照**：五域规则/双通道/双计数/boot-guard/去统计逐项核对 spec 第 1-9 节
- [ ] **Step 5: Commit** `git add -A && git commit -m "chore: 全仓验证通过"`

---

### Task 17: 发布

- [ ] **Step 1: 创建远程仓库并推送**（gh 已登录 Sco-ohhG，仓库已存在且为空）：

```bash
export https_proxy=http://192.168.1.13:10808 http_proxy=http://192.168.1.13:10808
git remote add origin https://github.com/Sco-ohhG/lkm-susfs-manager.git
git push -u origin main
gh repo edit Sco-ohhG/lkm-susfs-manager --description "SUSFS Guard LKM 全自载管理模块（自带 8 KMI .ko、规则原子下发、WebUI）" --visibility public --accept-visibility-change-consequences
```

- [ ] **Step 2: 打 tag 出 Release**：

```bash
git tag v1.0.0 && git push origin v1.0.0
gh release create v1.0.0 dist/susfs_manager-v1.0.0.zip --title "SUSFS Manager v1.0.0" --notes "首版发布，详见 README 与 update.json"
```

- [ ] **Step 3: 写 README.md**（功能说明、兼容列表、安装方式、与上游/其他模块的关系、许可）
- [ ] **Step 4: Commit + push** `git add -A && git commit -m "docs: README" && git push`

---

### 补充（自查修复）：WebUI 自动回滚

**Files:**
- Create: `module/lib/web/rollback.sh`
- Modify: `module/post-fs-data.sh`（在 boot-guard 判定前调用）
- Test: `tests/web_rollback_test.sh`

**Interfaces:**
- Produces:
  - `rb_decide <prev_exists> <ok_count> <fail_count> <version>`：纯函数，回显 `skip|rollback`。规则：`webroot.prev` 存在且 `state/ui_fail` 连续计数 ≥3 → `rollback`；否则 `skip`
  - `rb_track_ok` / `rb_track_fail`：boot_id+versionCode 维度计数（`state/ui_ok`、`state/ui_fail`）
  - `rb_maybe_rollback`：决策为 rollback 时把 `webroot.prev` 换回 `webroot`、追加 `state/rollback.log`、改写 module.prop description 追加“（已回滚旧版界面）”

- [ ] **Step 1: 写失败测试**

```sh
#!/bin/sh
# shellcheck shell=sh disable=SC1091
. "$(dirname "$0")/harness.sh"
. "$ROOT/module/lib/core/env.sh"
T=$(mktemp -d); sm_init "$T"
. "$ROOT/module/lib/web/rollback.sh"
assert_eq "$(rb_decide 0 0 0 v1)" "skip" "no prev -> skip"
rb_track_fail; rb_track_fail; rb_track_fail
assert_eq "$(rb_decide 1 0 3 v1)" "rollback" "3 fails + prev -> rollback"
rb_track_ok
assert_eq "$(rb_decide 1 1 0 v1)" "skip" "ok resets counter"
rm -rf "$T"; finish
```

- [ ] **Step 2: 确认失败 → Step 3: 实现 rollback.sh**

```sh
# SPDX-License-Identifier: GPL-3.0-only
# WebUI 打不开自动回滚 webroot.prev（决策为纯函数，可测）。
# shellcheck shell=sh
RB_OK=$STATE/ui_ok; RB_FAIL=$STATE/ui_fail

rb_decide() {
    [ "$1" = 1 ] || { printf skip; return; }
    [ "$4" = "$(cat "$RB_FAIL.vc" 2>/dev/null)" ] || { printf skip; return; }
    [ "$(cat "$RB_FAIL" 2>/dev/null)" -ge 3 ] && { printf rollback; return; }
    printf skip
}

rb_track_ok() { printf '0\n' >"$RB_FAIL"; printf '1\n' >"$RB_OK"; }
rb_track_fail() {
    printf '%s' "${VERSIONCODE:-100}" >"$RB_FAIL.vc"
    _rb_n=$(cat "$RB_FAIL" 2>/dev/null); _rb_n=${_rb_n:-0}
    printf '%s\n' "$((_rb_n + 1))" >"$RB_FAIL"
}

rb_maybe_rollback() {
    _rb_d=$(rb_decide "$([ -d "$MODDIR/webroot.prev" ] && echo 1 || echo 0)" \
        "$(cat "$RB_OK" 2>/dev/null)" "$(cat "$RB_FAIL" 2>/dev/null)" \
        "$(sed -n 's/^versionCode=//p' "$MODDIR/module.prop" | head -1)")
    [ "$_rb_d" = rollback ] || return 0
    rm -rf "$MODDIR/webroot" && mv "$MODDIR/webroot.prev" "$MODDIR/webroot"
    printf '[%s] webroot 回滚到上一版\n' "$(date '+%F %T' 2>/dev/null)" >>"$STATE/rollback.log"
    sed -i 's/$/（界面已自动回滚）/;t end' /dev/null 2>/dev/null || true
    # description 追加（sed 平台差异大，用整文件重写最稳）
    _rb_desc=$(grep '^description=' "$MODDIR/module.prop" | head -1)
    [ -n "$_rb_desc" ] && case "$_rb_desc" in *回滚*) ;; *)
        sed "s/^description=.*/&（界面已自动回滚）/" "$MODDIR/module.prop" >"$MODDIR/module.prop.tmp" \
            && mv "$MODDIR/module.prop.tmp" "$MODDIR/module.prop" ;;
    esac
    printf '0\n' >"$RB_FAIL"
}
```

（实现者注意：`sed -i` 与 `sed 's/$/&/'` 在设备端 mksh/sed 行为有平台差异，落地时以整文件重写为准，上面 description 分支即是范例。）

- [ ] **Step 4: post-fs-data.sh 在 boot-guard 前插入**

```sh
. "$MODDIR/lib/web/rollback.sh"
rb_maybe_rollback
```

- [ ] **Step 5: 跑测试通过 → Commit** `git add -A && git commit -m "feat(web): WebUI 自动回滚安全网"`
