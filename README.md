# SUSFS Manager

SUSFS Guard LKM 全自载管理模块：自带 8 个 KMI 的 `susfs_guard_lkm.ko`（来自 [inforcqb/susfs4ksu-for-lkm](https://github.com/inforcqb/susfs4ksu-for-lkm) v2.4.0-r7），安装即用，无需另装上游加载器模块。

## 功能

- 开机自动匹配 KMI（android12-5.10 ~ android17-6.18）并加载 LKM；无 android 标签内核拒绝加载（fail closed）
- 五类规则原子下发：sus_path / sus_mount / sus_map / try_umount / hide_modules——每条"下发→内核回读确认→记账"
- 三级通道回退：ksu_susfs CLI → /proc/susfs_* 节点 → node-only 降级
- 伪装套件：AVC 日志伪装、uname 伪装（fork LKM 参数，官方 LKM 自动跳过）
- PID Guard：按 UID/comm 隐藏探测进程（可选，按内核 minor 加载）
- WebUI：状态双计数对账、规则编辑、预设路径、日志诊断（原生 JS，无构建）
- 可靠性：boot-guard 三态自护、账本（boot_id 失效）、完整性门、WebUI 自动回滚、上游加载器让位
- 不含任何网络上报

## 安装

KernelSU / SukiSU / ReSukiSU / KernelSU Next / APatch / Magisk，刷入 Release 里的 zip。WebUI 在管理器模块页打开。

## 生命周期

post-fs-data 加载 LKM → boot-completed（Magisk 走 service）应用规则 → action.sh 手动触发。

## 与其他模块

- 已装上游 `susfs_guard_lkm` 加载器模块时，本模块自动让位、只管规则
- 从 DawnyFY/lkm-susfs-manager (allinone) 升级时自动迁移五类规则文件

## 当前版本边界（v1.0.0 未实现，规划中）

- fork 版 LKM 优先加载与回退（当前只载官方 v2.4.0 .ko）
- pstore/dmesg 崩溃捕获自动暂停
- WebUI 内 PID Guard 配置编辑页、日志一键导出、replace_rules 选择
- 双计数核对当前仅覆盖 sus_path 域

## 许可

模块脚本 GPL-3.0-only。捆绑二进制：LKM 与 susfs_insmod 为 GPL-2.0（inforcqb），ksu_susfs_good 为 AGPL-3.0（sidex15 & simonpunk）。详见 NOTICE 与 provenance.json。

## 开发

```sh
make lint   # shellcheck（CI 同）
make test   # sh tests/*_test.sh
make pack   # 打包 dist/susfs_manager-vX.zip
```
