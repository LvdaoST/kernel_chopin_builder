# Chopin BakaSU 4.14 内核构建分支

本分支只构建小米 Chopin（MT6891）的 BakaSU 内核，不再提供管理器选择框。

- 内核固定为 [`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
  的 `2e4661646a635ef03ad6786ac892c6aa3eff168e`，源码版本是 Linux 4.14.357。
- 工作流仍可通过 `kernel_ref` 显式覆盖源码分支、标签或提交，默认使用上述固定提交。
- 优先使用 4.14 源码树内置的 BakaSU 驱动及其 defconfig；`bakasu_ref` 只在源码树
  没有内置 BakaSU 时作为回退来源。
- 开启 SUSFS 时使用 `CONFIG_KSU_SUSFS=y`；关闭时使用 BakaSU manual hooks。
- 仅通过 `workflow_dispatch` 手动触发，不轮询上游 CI。

## 工作流

| 工作流 | 用途 |
| --- | --- |
| `.github/workflows/chopin-kernel.yml` | 构建基础 `Image.gz-dtb`、配置、构建信息和日志 |
| `.github/workflows/build-kernel-features.yml` | 额外集成 Re:Kernel、KPatch-Next/KPM，并打包 AnyKernel3 |

## 构建方式

1. 浅克隆上面固定的 4.14 源码并初始化子模块。
2. 将本仓库的 `scripts/`、`patches/` 和 `arch/arm64/configs/*.config` 覆盖到源码树。
3. 复用源码中内置的 BakaSU；只有缺失内置驱动时才回退到上游 `bakasu_ref`。
4. 按输入合并 SUSFS、NoMount、NETFILTER、Droidspaces 以及可选的 Re:Kernel 和
   KPatch-Next 配置，然后统一编译。

`scripts/configure-bakasu.sh` 会显式选择 SUSFS 或 manual-hook 模式，并在编译前校验
对应的 Kconfig 项。NoMount 按非 GKI built-in 方式集成，默认版本为 `v2.3.1`。

## 输入

| 输入 | 默认值 | 说明 |
| --- | --- | --- |
| `susfs` | `true` | 开启 SUSFS；关闭时使用 BakaSU manual hooks |
| `kernel_ref` | 固定 4.14.357 提交 | 可显式覆盖源码分支、标签或提交 |
| `bakasu_ref` | 空 | 仅在源码不含内置 BakaSU 时使用的回退 ref |
| `nomount` | `true` | 是否以 built-in 方式集成 NoMount |
| `nomount_ref` | `v2.3.1` | NoMount 分支或标签 |
| `netfilter` | `true` | 是否合并扩展 NETFILTER 配置 |
| `droidspaces` | `false` | 是否合并 Droidspaces-OSS 配置 |
| `integrations` | `rekernel+kpatch` | 仅完整构建：`rekernel`、`kpatch` 或两者 |
| `strict_warnings` | `false` | 是否把编译警告当作错误 |
| `localversion` | 空 | 完整构建使用的内核名称后缀 |

完整构建使用的 Re:Kernel 默认版本为 `11.7`，KPatch-Next 默认跟随 `main`，最终镜像
可打包为 AnyKernel3 并发布到 `latest-ak3`。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b
- 交叉 GCC：预编译 GCC 4.9（arm64 / arm）
- KPatch-Next 额外使用 arm64 bare-metal GCC 12.2

4.14 适配只说明构建脚本与源码兼容，不代表对任何特定设备或已安装管理器的实机验证。
