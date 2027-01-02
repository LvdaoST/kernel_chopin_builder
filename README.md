# Chopin FinaSU 4.14 内核构建分支

本分支只构建小米 Chopin（MT6891）的 FinaSU 内核，不再提供管理器选择框。

- 内核固定为 [`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
  的 `2e4661646a635ef03ad6786ac892c6aa3eff168e`，源码版本是 Linux 4.14.357。
- 工作流仍可通过 `kernel_ref` 显式覆盖源码分支、标签或提交，默认使用上述固定提交。
- FinaSU 默认解析 `master` 上最新的可用 `Build Manager` CI，并让内核驱动、APK 和
  证书全部取自同一次 CI 的提交与产物。
- `manager_hash` 可指定 `master` 上的 7–40 位提交哈希；留空即选择最新可用 CI。
- Linux 4.14 由 FinaSU 上游直接支持（实验性，ARM64 Built-In + Tracepoint）；旧的手动
  移植补丁已全部移除，仅保留两处上游缺失的编译级修补（见下）。
- SUSFS 为可选功能（默认开启），使用 Hwhmi 4.14 源码自带的 SUSFS v2.4.0；syscall
  后端固定为 Tracepoint，不启用 SUSFS Inline。
- 仅通过 `workflow_dispatch` 手动触发，不轮询上游 CI。

## 工作流

| 工作流 | 用途 |
| --- | --- |
| `.github/workflows/chopin-kernel.yml` | 构建基础 `Image.gz-dtb`、配置、构建信息和日志 |
| `.github/workflows/build-kernel-features.yml` | 额外集成 Re:Kernel、KPatch-Next/KPM，并打包 AnyKernel3 |

## 管理器 CI 选择

`scripts/resolve-finasu-ci.sh` 会分页检查 FinaSU `master` 已完成的 push 运行。候选必须
同时满足：

- `build-manager` 和 `repack-manager` 均成功；
- 存在未过期的 `manager` artifact；
- artifact 中有 `*-release.apk`。

上游运行的其它无关任务即使失败，只要上述任务和产物有效，仍会被选中。工作流保存
CI 构建号、提交、运行链接和 APK 校验值到构建信息中。`scripts/resolve-manager-signature.sh`
直接从选中的 APK 提取 `KSU_EXPECTED_SIZE/HASH`，不依赖可能被删除的 GitHub Release。

请为构建仓库配置对 `LyraVoid/FinaSU` 的 Actions 产物有读取权限的
`MANAGER_GITHUB_TOKEN` secret；未配置时无法下载私有 artifact。

## Linux 4.14 支持

- FinaSU 上游把 ARM64 Linux 4.14 的 **Built-In + Tracepoint** 列为实验性支持：内核内建
  `CONFIG_KSU=y`，通过 `CONFIG_KSU_HOOK_TRACEPOINT=y` 进入 syscall 处理，不使用 LKM。
- `scripts/configure-finasu.sh` 负责写入并在 `olddefconfig` 后校验所需配置：
  `CONFIG_KPROBES`、`CONFIG_EXT4_FS`、`CONFIG_TMPFS`、`CONFIG_FTRACE`、
  `CONFIG_FTRACE_SYSCALLS`、`CONFIG_KALLSYMS_ALL`，以及
  `CONFIG_TRACEPOINTS`、`CONFIG_HAVE_SYSCALL_TRACEPOINTS`、`CONFIG_KSU_HOOK_TRACEPOINT`；
  同时强制关闭 `CONFIG_KSU_HOOK_SUSFS_INLINE`。
- 目标内核 UAPI 头由工作流显式执行 `make headers_install` 生成（4.14 没有
  `CONFIG_HEADERS_INSTALL` 符号，只有更新的内核才有）。
- 开启 SUSFS 时还会启用 `CONFIG_KSU_SUSFS=y`、`CONFIG_THREAD_INFO_IN_TASK=y` 和各项
  SUSFS 功能开关。SUSFS 实现来自 Hwhmi 4.14 源码内已有的 v2.4.0，不需要额外内核补丁；
  关闭 SUSFS 时只保留 Tracepoint 驱动功能。
- `scripts/prepare-finasu.sh` 只检出与 CI 相同提交的 FinaSU 源码、替换内核树自带的
  `drivers/kernelsu`，然后运行上游 `kernel/setup.sh`；分支不再携带 `patches/`。
- 当前上游代码（已用 CI 最新提交 `8b39a54837` 验证）在 Chopin 的 4.14 厂商树上仍有
  两处小缺口：`kernel_umount.c` 依赖 `ratelimit.h` 但未包含，以及旧 arm64 页表没有
  `__pud_to_phys` / `__pmd_to_phys`。`prepare-finasu.sh` 会用幂等判断补上这两处（仅
  2 个 hunk）；上游修复后会自动跳过。

上游文档列出的旧内核限制（源码与构建层面，未做真机验证）：

- ARM64 4.14 没有 `pt_regs` 系统调用包装时，Netisolate、path hide 和原厂模块加载过滤
  不可用。
- 走旧版 SELinux policy 接口时仍可修改策略，但 SELinux 状态隐藏不可用。
- 缺少 `path_umount` 时内核卸载不可用，由用户态处理；缺少安全匿名 inode 支持时 TTY
  保留原文件描述符。
- 具体功能取决于目标内核提供的接口；preinit 需要目标内核 UAPI 头
  （工作流会执行 `headers_install`，`CONFIG_TMPFS` 已启用）。

## 其余功能

- **NoMount**：按非 GKI built-in 方式集成，默认 `v2.3.1`。
- **NETFILTER**：默认合入 nftables、ipset、ebtables、桥接 netfilter、IPv6 NAT 和常用
  xtables 扩展配置。
- **Droidspaces-OSS**：可选配置片段，默认关闭。
- **Re:Kernel / KPatch-Next**：仅在完整构建工作流中启用，可生成并发布 AnyKernel3。
- **构建信息**：记录实际内核提交、FinaSU CI 构建号/提交/链接、SUSFS 状态、内核版本和
  关键配置。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b
- 交叉 GCC：预编译 GCC 4.9（arm64 / arm）
- KPatch-Next 额外使用 arm64 bare-metal GCC 12.2

4.14 适配只说明构建脚本与内核源码的兼容范围，不代表对任何特定设备或已安装管理器的
实机验证。
