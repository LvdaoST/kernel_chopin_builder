# Chopin 内核构建工作流（Linux 4.14）

`main` 只保存说明和公共基线，不提供可执行的三合一构建入口。

## 内核基线

三个管理器分支统一使用公开的
[`Hwhmi/kernel_xiaomi_mt6891chopin`](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
源码，默认固定提交：

```text
2e4661646a635ef03ad6786ac892c6aa3eff168e
```

该提交的 `Makefile` 为 Linux **4.14.357**，并提供 Chopin 的
`arch/arm64/configs/chopin_defconfig`。工作流仍保留 `kernel_ref` 覆盖入口，但默认不会
跟随分支头移动。

## 管理器分支

| 分支 | 管理器 | 4.14 驱动与管理器策略 |
| --- | --- | --- |
| `workflow/bakasu` | BakaSU | 使用 Hwhmi 4.14 源码树内置的 BakaSU 驱动子模块及与它配套的稳定管理器能力 |
| `workflow/sukisu-nova` | SukiSU Nova | 使用 4.14 基线锁定的 `builtin-new` 驱动提交及与其证书默认值配套的官方管理器 |
| `workflow/finasu` | FinaSU | 固定 `v2.0.6`，并与 `patches/finasu-v2.0.6-4.14-legacy-selinux.patch` 配套 |

每个分支包含自己的完整工作流、脚本、配置和补丁，只构建对应管理器，不再把三个管理器
放在同一个入口里选择。工作流均为手动 `workflow_dispatch`。

`main` 上的同名工作流只是 GitHub 的手动触发注册占位，不执行构建；运行时必须选择上述
三个管理器分支之一。

## 4.14 兼容规则

- 回切恢复了原先针对 4.14 锁定的管理器版本策略，不再让这些分支跟随面向 4.19 的最新
  管理器 CI，也不使用 4.19.325 源码或 SUSFS v2.4 补丁。
- BakaSU 直接复用 4.14 源码树内置的驱动与接线；只有源码没有内置 BakaSU 时才回退到
  上游准备脚本。
- SukiSU Nova 在 4.14 上默认固定
  `5a3ec4145059ed2c4f22c70a16a28a616e104c33`。启用 SUSFS 时使用 SUSFS Inline hook；
  关闭 SUSFS 时使用 `KSU_TAMPER_SYSCALL_TABLE`。其内置 KPM 需要 Linux 5.10+，在
  4.14 上会关闭；需要 KPatch-Next/KPM 时使用完整构建工作流。
- FinaSU 的 4.14 legacy 补丁处理旧 SELinux policy、pre-4.17 syscall ABI、旧
  fsnotify、seccomp、task work、nofault 用户拷贝和预初始化 runner UAPI 等差异。
  FinaSU 在 4.14 上必须启用 SUSFS，并使用 SUSFS Inline hook。

## FinaSU 的 4.14 限制

| 功能 | 状态 |
| --- | --- |
| SELinux Hide | 4.14 legacy 兼容补丁不启用该功能 |
| Preinit | 驱动可编译，但目标 4.14 `fs/exec.c` 没有调用点，不会触发 |
| Netisolate | pre-4.17 syscall ABI 下不可用 |
| FinaSU + 关闭 SUSFS | 不支持，配置阶段会失败 |
| Tracepoint hook | 4.14 上关闭，改用 SUSFS Inline hook |

这些结论描述源码与构建脚本的兼容范围，不是对任何手机、已安装管理器或内核签名的实机
验证。

## 共同功能

- NoMount 以非 GKI built-in 方式集成。
- 可选扩展 NETFILTER、Droidspaces-OSS 和自定义内核名称后缀。
- 完整构建可集成 Re:Kernel、KPatch-Next/KPM，并生成 AnyKernel3。
- 构建产物记录实际内核提交、管理器提交和配置，便于确认内核确实来自 4.14 基线。
