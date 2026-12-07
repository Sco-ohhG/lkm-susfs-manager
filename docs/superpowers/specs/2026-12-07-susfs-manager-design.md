# SUSFS Manager 模块设计规格（2026-12-07）

> 目标仓库：`https://github.com/Sco-ohhG/lkm-susfs-manager`
> 本地路径：`/home/sco/Desktop/magisk/lkm-susfs-manager`
> 上游内核模块：`susfs_guard_lkm v2.4.0-r7`（inforcqb/susfs4ksu-for-lkm，8 个 KMI：android12-5.10 ~ android17-6.18）
> 参考实现：`susfs_allinone v1.3.3`（DawnyFY/lkm-susfs-manager，GPL-3.0）、`SUSFS_UI v4.4.5`（无仓库）

## 1. 定位与成功标准

**定位**：自带 `.ko` 全自载的 SUSFS 管理模块——一个 zip 解决"加载 LKM + 下发规则 + 伪装 + WebUI"，不依赖用户另装上游加载器模块。上游加载器已存在时防叠加检测会让位。

**成功标准**：
1. 模块 zip 可在 KernelSU 官方版及 SukiSU / ReSukiSU / KernelSU Next / APatch / Magisk 安装使用；
2. WebUI 可完整完成五类规则的增删改查、应用、诊断；
3. 对接上游 v2.4.0 的 8 个 KMI，加载失败有明确诊断与兜底；
4. 代码分层清晰（单文件 <400 行，shellcheck 清零），`.ko` 二进制直接进 git；
5. 发布到 Sco-ohhG/lkm-susfs-manager 并出 Release。

**明确不做**：匿名安装统计、失败日志上传（零网络依赖）；云端规则订阅。

## 2. 总体架构

### 2.1 生命周期

| 阶段 | 职责 |
|---|---|
| `post-fs-data.sh` | 完整性门 → boot-guard 判定 → `timeout 30` 加载 LKM（不应用规则） |
| `boot-completed.sh` | KSU 系主路径：应用全部规则（`apply.sh`） |
| `service.sh` | 仅 Magisk：应用规则 + 启动掉线看护；KSU/APatch 直接退出防重复 |
| `action.sh` | 手动加载 + 应用 + 状态摘要（不依赖重启） |
| `customize.sh` | 安装期：ABI 校验、迁移旧模块配置、设热安装钩子 |
| `uninstall.sh` | 清理账本、看护进程、pid_guard、early hook |

### 2.2 内核交互双通道（`lib/kernel/iface.sh`）

优先级固定：`ksu_susfs` CLI → `/proc/susfs_*` 节点直写 → node-only 降级（WebUI 明示能力缺失）。

接口清单（继承上游 v2.4.0 + allinone 验证面）：
- CLI：`show version/enabled_features`、`add_sus_path`、`add_sus_path_loop`、`add_sus_mount`、`add_try_umount`、`hide_sus_mnts_for_non_su_procs`、`enable_avc_log_spoofing`、`set_uname`、`set_cmdline_or_bootconfig`、`set_sdcard_root_path`、`set_android_data_root_path`
- /proc 节点：`/proc/susfs_path`（读规则/写 add·del·add_loop）、`/proc/susfs_hide_modules`、`/proc/susfs_hide_mounts`、`/proc/susfs_map`、`/proc/susfs_avc_spoof`、`/proc/susfs_enable_log`
- sysfs：`/sys/module/susfs_guard_lkm`（存在性）、`parameters/enable_log`、fork 参数（`kernel_bl_hide`、`prop_spoof`）按能力探测
- 加载工具：`bin/susfs_insmod <ko> expose_proc=1`；`/proc/kallsyms` 不可读时回退 `ksud insmod`；kallsyms 可读时先做符号预检（对照打包 symbol 表）

### 2.3 KMI 匹配（`lib/kernel/kmi.sh`）

- 读 `real_kernel_release`（防自身 uname 伪装污染）：`/proc/sys/kernel/osrelease`，异常时用 `/proc/version` 或 `boot_id` 兜底源
- 按 `kmis` 清单做 `6.6.*-android15-*` 模式匹配；无 android 标签内核按版本号 + 唯一补丁级匹配
- 共享 minor（5.10/5.15 双 Android）用 `ro.build.version.sdk` 消歧
- `force_kmi`（config.ini）仅允许 `[A-Za-z0-9._-]` 且必须属于打包清单（防路径穿越）
- 匹配失败：唯一命中才采用；不唯一/不匹配则拒绝加载并写诊断

## 3. 目录结构与分层

```
module/                      # 模块本体（= 打包根）
├── module.prop              # id=susfs_manager
├── post-fs-data.sh service.sh boot-completed.sh action.sh customize.sh uninstall.sh
├── apply.sh load.sh         # 生命周期复用的两个主流程
├── lib/core/
│   ├── env.sh               # MODDIR/CONFIG/STATE 常量、锁、信号清理
│   ├── cfg.sh               # 唯一 KEY=VALUE 解析（剥 CR、行内注释、取首键）、白名单校验、绝不 source
│   ├── state.sh             # 状态目录、账本读写（boot_id 失效）、boot-guard 三态
│   └── log.sh               # apply.log/load.log 分文件、errno 提取
├── lib/kernel/
│   ├── kmi.sh load.sh iface.sh   # 见 2.2/2.3
├── lib/rules/
│   ├── engine.sh            # 统一下发循环（见 4）
│   ├── sus_path.sh sus_mount.sh sus_map.sh try_umount.sh hide_modules.sh
│   └── presets.sh           # 预设路径库（安装器/Magisk 常见痕迹目录）
├── lib/spoof/ avc.sh uname_cmdline.sh
├── lib/pidguard/ pid_guard.sh
├── lib/web/ ctl.sh          # WebUI 唯一入口
├── webroot/ index.html assets/*.js   # 原生 JS，无构建
├── config/                  # 五类规则文件 + config.ini.default + pid_guard.conf 默认模板
├── bin/  susfs_insmod ksu_susfs_good
├── lib/ko/  susfs_guard_lkm-<kmi>.ko ×8 + pid_guard/<内核 minor>/generic_pid_guard.ko
├── lib/symbols/ <kmi>.symbols       # 符号预检表
└── NOTICE  provenance.json  skip_mount
tools/                       # make pack / shellcheck / 打包脚本
.github/workflows/ci.yml     # lint + pack + release
update.json
docs/
```

约束：每个脚本 <400 行；入口脚本只做 `source + 分发`；`shellcheck` 清零；所有路径拼接经过白名单校验。

## 4. 规则引擎（核心改进：原子下发）

五类规则共用一个引擎循环，域差异仅是"接口名 + 回读格式"：

1. **校验**：路径白名单 `[A-Za-z0-9/._-]`（无空格/竖线/控制字符）；模块名 `[a-z0-9_.-]+`；
2. **下发**：CLI 优先，失败回退 /proc 节点写 `add`；
3. **确认**：回读内核规则表（如 `grep '^path=' /proc/susfs_path`），确认命中才算成功——命令成功 ≠ 生效；
4. **记账**：写入 `state/ledger/<domain>.txt`（`boot_id + 条目`），跨启动失效重建；
5. **失败**：apply.log 记录接口/errno/条目，继续处理其余条目。

inode 陈旧处理：`/proc/susfs_path` 回读发现 dev/ino 变化则重加（fork LKM 用 `add_loop` 兜底）。检测类应用目录（`skip_detection_paths=1`）与 skip_hide.txt 名单主动跳过。

`replace_rules` 语义：`0` 只追加 / `1` 只清理账本记录的本模块规则 / `2` 整表清空（警告确认）。清理只动账本内条目。

退出码：`0` 全成功 / `5` 部分失败 / `3` 跳过（完整性门或 LKM 未就绪）。`action.sh` 与 WebUI 展示 `state/apply_fails` 计数。

## 5. WebUI

原生 JS（无 node 工具链），`window.ksu.exec` 调 `lib/web/ctl.sh`，与 allinone 相同的 `len:b64|` 打包协议（`get_bundle`/`set_bundle` 一次事务写全部配置），90s 超时。

子命令白名单：`status`（KEY=VALUE）、`get_bundle` / `set_bundle`、`apply`、`load`、`loadstatus`、`doctor`、`list_kmis`、`preset_paths`、`logs`（tail/export/clear）、`pid_guard_*`、`resume_autoload`、`reset_defaults`。

页面（中文界面）：
- **状态总览**：KMI / LKM 来源（official/fork/builtin）/ 五域规则计数双核对（内核回读数 vs 本地配置数）/ boot-guard / 诊断摘要；
- **规则编辑**：五域 + 预设路径向导 + `replace_rules` 选择 + 保存即应用；
- **伪装与 PID Guard**：avc/uname/cmdline 开关、pid_guard 配置（UID 区间 + comm 名单）；
- **日志与诊断**：apply/load 日志、doctor 输出、一键导出。

WebUI 自动回滚（借鉴 UI 模块）：`post-fs-data` 用纯函数决策（`boot_id + versionCode` 维度计数），新版 WebUI 连续 3 次未打开则回滚 `webroot.prev`。

## 6. 可靠性套件（移植清单）

- boot-guard 三态自护：post-fs-data 落标记 → apply 成功才清 → 连续失败 ≥3 暂停自动加载（`resume_autoload` 恢复）；
- pstore/dmesg 崩溃捕获：panic 且涉及 susfs_guard_lkm 时暂停自动加载并留证；
- own-paths 账本（state/ledger）与 boot_id 失效；
- ksu_susfs 三级回退与"可执行性 vs 可通信"区分（架构不符 vs 通信失败）；
- fork LKM 优先尝试、失败自动回退官方 `.ko`；
- LKM 掉线看护：`watchdog_minutes>0` 时周期检查 `/sys/module/susfs_guard_lkm` 与 `/proc/susfs_path`，消失则重跑 apply；
- `/proc/susfs_*` 节点统一收紧 `0600`；
- 上游加载器共存：检测 `/data/adb/modules/susfs_guard_lkm` 已装时，本模块跳过自带加载、只管规则（防双加载）。

## 7. 许可与溯源

- 模块脚本：GPL-3.0（allinone 血统），`LICENSE` 全文 + `NOTICE` 注明：LKM 为 GPL-2.0（inforcqb）、ksu_susfs 为 AGPL-3.0（sidex15 & simonpunk）、参考 DawnyFY/lkm-susfs-manager；
- `provenance.json`：记录 `.ko` 来源 release URL、逐文件 SHA-256；
- `.ko` 二进制直接进 git（用户决定）；`make fetch-ko` 仍保留为更新手段，代理 `http://192.168.1.13:10808`。

## 8. 工程与发布

- `make pack`：本地一键打 zip（module/ → susfs-manager-vX.zip，含 module.prop 版本号注入）；
- GitHub Actions：`shellcheck + pack + Release`，`update.json` 指向 Release 资产（KernelSU 在线更新）；
- 推送：`gh repo` 已登录 Sco-ohhG；首次 push 建远程跟踪，打 tag 出 Release。

## 9. 测试策略

- **本机**：`shellcheck` 全绿；`bats` 单元测试覆盖 cfg 解析（CR/注释/重复键）、路径校验、KMI 匹配（含共享 minor 与 force_kmi）、账本失效、引擎循环（mock `ksu_susfs` + `/proc` 存根树）；`make pack` 产物完整性校验；
- **设备**（用户 arm64 机）：安装 → 重启 → WebUI 双计数对账 → 规则增删改 → `action.sh` 手动流程 → 卸载清理无残留。

## 10. 已知取舍

- 纯 shell WebUI：每操作 spawn 进程，复杂交互响应慢于 daemon 方案——接受，换取零守护进程/零端口/零 token 攻击面；
- `.ko` 进 git：仓库体积 ~20MB——接受，换取 clone 即用；
- 伪装套件依赖 fork LKM 参数节点：官方 LKM 上部分开关无效，UI 明示"当前内核不支持"。
