# Chopin SukiSU Nova 4.14 内核构建分支

本分支只构建小米 Chopin（MT6891）的 SukiSU Nova 内核，不再提供管理器选择框。

- 内核固定为 [`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
  的 `2e4661646a635ef03ad6786ac892c6aa3eff168e`，源码版本是 Linux 4.14.357。
- 工作流默认使用 SukiSU Nova `builtin-new` 的固定提交
  `5a3ec4145059ed2c4f22c70a16a28a616e104c33`，可通过 `sukisu_ref` 覆盖。
- 仅通过 `workflow_dispatch` 手动触发，不轮询上游 CI。

## 工作流

| 工作流 | 用途 |
| --- | --- |
| `.github/workflows/chopin-kernel.yml` | 构建基础 `Image.gz-dtb`、配置、构建信息和日志 |
| `.github/workflows/build-kernel-features.yml` | 额外集成 Re:Kernel、KPatch-Next/KPM，并打包 AnyKernel3 |

## 4.14 配置

| 功能 | 状态 |
| --- | --- |
| SukiSU Nova dynamic manager | 默认启用 |
| 开启 SUSFS | 使用 `CONFIG_KSU_SUSFS=y` 和 `CONFIG_KSU_SUSFS_INLINE_HOOK=y` |
| 关闭 SUSFS | 自动改用 `CONFIG_KSU_TAMPER_SYSCALL_TABLE=y` |
| SukiSU 内置 KPM | 4.14 下强制关闭；需要 KPM 时走完整工作流中的 KPatch-Next |
| NoMount | 按非 GKI built-in 方式集成，默认 `v2.3.1` |
| NETFILTER | 补齐 nftables、ipset、ebtables、桥接 netfilter、IPv6 NAT 和常用 xtables 扩展 |
| Droidspaces-OSS | 可选配置片段，默认关闭 |
| Re:Kernel / KPatch-Next | 仅在完整构建工作流中启用，可生成并发布 AnyKernel3 |

`sukisu_ref` 默认锁定在上述已验证版本的提交。更换驱动提交时，需要重新确认它是否仍兼容
4.14 的 hook、配置符号和内核 API。

SukiSU Nova 官方管理器 APK 默认与驱动证书匹配，因此通常不需要额外指定证书。确有需要时，
可成对提供 `manager_sign_size` 和 `manager_sign_hash`。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b
- 交叉 GCC：预编译 GCC 4.9（arm64 / arm）
- KPatch-Next 额外使用 arm64 bare-metal GCC 12.2

4.14 适配只说明源码与构建脚本兼容，不代表对任何特定设备或已安装管理器的实机验证。
