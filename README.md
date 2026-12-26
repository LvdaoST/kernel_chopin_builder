# Chopin FinaSU 4.14 内核构建分支

本分支只构建小米 Chopin（MT6891）的 FinaSU 内核，不再提供管理器选择框。

- 内核固定为 [`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
  的 `2e4661646a635ef03ad6786ac892c6aa3eff168e`，源码版本是 Linux 4.14.357。
- 工作流仍可通过 `kernel_ref` 显式覆盖源码分支、标签或提交，默认使用上述固定提交。
- FinaSU 默认固定为 `v2.0.6`，与随仓库提供的 4.14 legacy SELinux 兼容补丁配套。
- 4.14 上必须启用 SUSFS，内核使用 SUSFS Inline hooks；工作流默认已启用。
- 仅通过 `workflow_dispatch` 手动触发，不轮询上游 CI。

## 工作流

| 工作流 | 用途 |
| --- | --- |
| `.github/workflows/chopin-kernel.yml` | 构建基础 `Image.gz-dtb`、配置、构建信息和日志 |
| `.github/workflows/build-kernel-features.yml` | 额外集成 Re:Kernel、KPatch-Next/KPM，并打包 AnyKernel3 |

## 内核与补丁

运行时会浅克隆上述 4.14 源码，再把本仓库的构建脚本、配置片段和补丁覆盖到源码树。
4.14 树使用旧版 SELinux policy API，因此 `scripts/prepare-finasu.sh` 会检测内核并为
FinaSU `v2.0.6` 应用：

```text
patches/finasu-v2.0.6-4.14-legacy-selinux.patch
```

该补丁覆盖 pre-4.17 syscall ABI、旧 fsnotify、页表/缓存刷新、seccomp、task work、
nofault 用户拷贝和预初始化 runner UAPI 等兼容点，并把 FinaSU 后端切换到
SUSFS Inline hooks。

当前适配的限制：

| 功能 | 状态 |
| --- | --- |
| SELinux Hide | 4.14 兼容补丁不启用该功能 |
| Preinit | 驱动可编译，但目标 4.14 `fs/exec.c` 没有调用点 |
| Netisolate | pre-4.17 syscall ABI 下不可用 |
| FinaSU + 关闭 SUSFS | 不支持，配置阶段会直接失败 |
| Tracepoint hook | 4.14 上关闭，改用 SUSFS Inline hook |

`finasu_ref` 可以覆盖 FinaSU 版本，但兼容补丁只对应 `v2.0.6`；升级管理器时需要同步
更新补丁，否则准备阶段会失败。

## 其余功能

- **NoMount**：按非 GKI built-in 方式集成，默认 `v2.3.1`。
- **NETFILTER**：默认合入 nftables、ipset、ebtables、桥接 netfilter、IPv6 NAT 和常用
  xtables 扩展配置。
- **Droidspaces-OSS**：可选配置片段，默认关闭。
- **Re:Kernel / KPatch-Next**：仅在完整构建工作流中启用，可生成并发布 AnyKernel3。
- **管理器证书**：默认从 FinaSU `v2.0.6` Release APK 解析，也可成对提供
  `manager_sign_size` 和 `manager_sign_hash`。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b
- 交叉 GCC：预编译 GCC 4.9（arm64 / arm）
- KPatch-Next 额外使用 arm64 bare-metal GCC 12.2

4.14 适配只说明构建脚本与源码兼容，不代表对任何特定设备或已安装管理器的实机验证。
