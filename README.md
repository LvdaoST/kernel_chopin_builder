# Chopin BakaSU 4.14 内核构建分支

本分支只构建小米 Chopin（MT6891）的 BakaSU 内核，不再提供管理器选择框。

- 内核固定为 [`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
  的 `2e4661646a635ef03ad6786ac892c6aa3eff168e`，源码版本是 Linux 4.14.357。
- 工作流仍可通过 `kernel_ref` 显式覆盖源码分支、标签或提交，默认使用上述固定提交。
- BakaSU 默认解析 `main` 上最新的可用 `Manager CI`，并使用同一次 CI 的提交构建驱动、
  下载管理器 APK。
- `manager_hash` 可指定 `main` 上的 7–40 位提交哈希；留空即选择最新可用 CI。
- 仅通过 `workflow_dispatch` 手动触发，不轮询上游 CI。

## 工作流

| 工作流 | 用途 |
| --- | --- |
| `.github/workflows/chopin-kernel.yml` | 构建基础 `Image.gz-dtb`、配置、构建信息和日志 |
| `.github/workflows/build-kernel-features.yml` | 额外集成 Re:Kernel、KPatch-Next/KPM，并打包 AnyKernel3 |

## 管理器 CI 选择

`scripts/resolve-manager-ci.sh` 检查 BakaSU `main` 已完成的 push 运行，要求
`repack-manager (release, mobile)` 成功且 `Manager-release` artifact 未过期。上游整个
工作流中的无关任务失败时，只要管理器任务和产物有效，仍可作为候选。

工作流把 CI 返回的提交写入 `BAKASU_REF`。`scripts/prepare-bakasu.sh` 不再优先复用
Hwhmi 4.14 源码内置的旧 BakaSU 子模块，而是拉取该 CI 提交并替换
`drivers/kernelsu`，确保驱动与下载的 APK 来源一致。构建前还会应用
`patches/bakasu-susfs-v2.4.0.patch` 中的旧内核兼容修改；补丁不能干净应用时会直接
失败。

请为构建仓库配置对 `Baka-SU/BakaSU` Actions artifact 有读取权限的
`MANAGER_GITHUB_TOKEN` secret；未配置时无法下载私有 artifact。

## 4.14 功能

- SUSFS 默认开启，使用 `CONFIG_KSU_SUSFS=y`；关闭时使用 BakaSU manual hooks。
- Hwhmi 4.14 源码已包含 SUSFS v2.4，因此不应用 4.19 内核源码的 SUSFS 补丁。
- NoMount 按非 GKI built-in 方式集成，默认 `v2.3.1`。
- 可选扩展 NETFILTER、Droidspaces-OSS、Re:Kernel、KPatch-Next/KPM 和 AnyKernel3。
- 构建信息记录实际内核提交、管理器 CI 构建号/提交/链接、驱动提交及 SUSFS 状态。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b
- 交叉 GCC：预编译 GCC 4.9（arm64 / arm）
- KPatch-Next 额外使用 arm64 bare-metal GCC 12.2

4.14 适配只说明构建脚本与内核源码的兼容范围，不代表对任何特定设备或已安装管理器的
实机验证。
