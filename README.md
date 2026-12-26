# Chopin FinaSU 4.14 内核构建分支

本分支只构建小米 Chopin（MT6891）的 FinaSU 内核，不再提供管理器选择框。

- 内核固定为 [`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
  的 `2e4661646a635ef03ad6786ac892c6aa3eff168e`，源码版本是 Linux 4.14.357。
- 工作流仍可通过 `kernel_ref` 显式覆盖源码分支、标签或提交，默认使用上述固定提交。
- FinaSU 默认解析 `master` 上最新的可用 `Build Manager` CI，并让内核驱动、APK 和
  证书全部取自同一次 CI 的提交与产物。
- `manager_hash` 可指定 `master` 上的 7–40 位提交哈希；留空即选择最新可用 CI。
- 4.14 上必须启用 SUSFS，内核使用 SUSFS Inline hooks；工作流默认已启用。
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

## 4.14 兼容补丁

当前 FinaSU 上游面向较新的内核。`scripts/prepare-finasu.sh` 会按需为 4.14 应用：

```text
patches/finasu-4.14-legacy-selinux.patch
patches/finasu-pre-5.10-patch-memory.patch
patches/finasu-pre-5.10-susfs-compat.patch
patches/finasu-pre-5.6-path-hide.patch
```

这些补丁处理旧 SELinux policy API、pre-4.17 syscall ABI、旧 fsnotify、页表与内存
刷新、nofault 用户拷贝、旧 SUSFS 调用点等差异；`path_hide` 在缺少 `openat2` 的旧
内核上通过 FinaSU 自带 stub 报告为不支持。可选的 BakaSU SELinux Hide 移植只对
`patches/finasu-bakasu-selinux-hide-4.14.allowlist` 中的提交尝试启用。

SUSFS v2.4 已包含在 Hwhmi 4.14 源码中，因此回切后不再应用 4.19 内核源码的 SUSFS
补丁。若 FinaSU 上游 API 发生变化，兼容补丁需要同步更新；准备脚本会在补丁不适用或
配置不满足时直接失败，不会退回到不匹配的旧管理器版本。

## 其余功能

- **NoMount**：按非 GKI built-in 方式集成，默认 `v2.3.1`。
- **NETFILTER**：默认合入 nftables、ipset、ebtables、桥接 netfilter、IPv6 NAT 和常用
  xtables 扩展配置。
- **Droidspaces-OSS**：可选配置片段，默认关闭。
- **Re:Kernel / KPatch-Next**：仅在完整构建工作流中启用，可生成并发布 AnyKernel3。
- **构建信息**：记录实际内核提交、FinaSU CI 构建号/提交/链接、SUSFS 状态以及
  `selinux_hide` 状态。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b
- 交叉 GCC：预编译 GCC 4.9（arm64 / arm）
- KPatch-Next 额外使用 arm64 bare-metal GCC 12.2

4.14 适配只说明构建脚本与内核源码的兼容范围，不代表对任何特定设备或已安装管理器的
实机验证。
