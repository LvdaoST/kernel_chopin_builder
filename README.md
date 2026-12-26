# Chopin SukiSU Nova 4.14 内核构建分支

本分支只构建小米 Chopin（MT6891）的 SukiSU Nova 内核，不再提供管理器选择框。

- 内核固定为 [`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
  的 `2e4661646a635ef03ad6786ac892c6aa3eff168e`，源码版本是 Linux 4.14.357。
- 工作流仍可通过 `kernel_ref` 显式覆盖源码分支、标签或提交，默认使用上述固定提交。
- 管理器 APK 默认解析 Codeberg 上最新的 `manager-ci` 滚动发布。
- `manager_hash` 可校验当前滚动发布对应的 7–40 位提交哈希；滚动发布不提供旧构建映射。
- 仅通过 `workflow_dispatch` 手动触发，不轮询上游 CI。

## 工作流

| 工作流 | 用途 |
| --- | --- |
| `.github/workflows/chopin-kernel.yml` | 构建基础 `Image.gz-dtb`、配置、构建信息和日志 |
| `.github/workflows/build-kernel-features.yml` | 额外集成 Re:Kernel、KPatch-Next/KPM，并打包 AnyKernel3 |

## 管理器与驱动

`scripts/resolve-sukisu-ci.sh` 从 Codeberg `zako_nya/SukiSU` 的 `manager-ci` 发布读取
当前 main 构建号、提交、运行号和 `arm64-v8a-release.apk`，并校验发布的 branch 元数据。
下载结果及其 SHA-256 会写入构建环境。

驱动选择分两种情况：

- 开启 SUSFS：在构建步骤动态解析并锁定最新的 `builtin-new` 提交，使用 SUSFS Inline
  hooks；解析结果写入 `GITHUB_ENV`，准备和编译不会再次落到不同的分支头。
- 关闭 SUSFS：使用 Manager CI 返回的 main 提交作为驱动来源，并启用
  `KSU_TAMPER_SYSCALL_TABLE`。

SukiSU Nova 内置 KPM 需要 Linux 5.10+，在 4.14 上强制关闭；需要 KPM 时使用完整构建
工作流中的 KPatch-Next。

## 4.14 功能

- Hwhmi 4.14 源码已包含 SUSFS v2.4，因此不应用 4.19 内核源码的 SUSFS 补丁。
- NoMount 按非 GKI built-in 方式集成，默认 `v2.3.1`。
- 可选扩展 NETFILTER、Droidspaces-OSS、Re:Kernel、KPatch-Next/KPM 和 AnyKernel3。
- 构建信息记录内核提交、管理器 CI 构建号/提交/链接、驱动提交和 SUSFS 状态。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b
- 交叉 GCC：预编译 GCC 4.9（arm64 / arm）
- KPatch-Next 额外使用 arm64 bare-metal GCC 12.2

4.14 适配只说明构建脚本与内核源码的兼容范围，不代表对任何特定设备或已安装管理器的
实机验证。
