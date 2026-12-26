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
| `workflow/bakasu` | BakaSU | BakaSU `main` 最新可用 `Manager CI`；驱动使用同一次 CI 提交 |
| `workflow/sukisu-nova` | SukiSU Nova | Codeberg `manager-ci` 最新滚动发布；SUSFS 驱动使用最新 `builtin-new` |
| `workflow/finasu` | FinaSU | FinaSU `master` 最新可用 `Build Manager` CI；APK、证书和驱动同源 |

每个分支包含自己的完整工作流、脚本、配置和补丁，只构建对应管理器，不再把三个管理器
放在同一个入口里选择。工作流均为手动 `workflow_dispatch`。

`main` 上的同名工作流只是 GitHub 的手动触发注册占位，不执行构建；运行时必须选择上述
三个管理器分支之一。

## 4.14 兼容规则

- 回切只更换内核源码基线和必要的旧内核兼容补丁，不把管理器 CI 跟随逻辑降级成固定
  版本。三个分支默认都选择当前最新的可用管理器构建。
- BakaSU 用 Manager CI 返回的 `main` 提交替换旧内置子模块，保证驱动与 APK 同源。
- FinaSU 的 4.14 legacy 补丁处理旧 SELinux policy、pre-4.17 syscall ABI、旧
  fsnotify、页表/内存刷新、seccomp、task work、nofault 用户拷贝和旧 SUSFS 调用点等
  差异。FinaSU 在 4.14 上必须启用 SUSFS，并使用 SUSFS Inline hook。
- SukiSU Nova 启用 SUSFS 时锁定最新 `builtin-new` 并使用 SUSFS Inline hook；关闭
  SUSFS 时使用 Manager CI 的 main 提交和 `KSU_TAMPER_SYSCALL_TABLE`。其内置 KPM
  需要 Linux 5.10+，在 4.14 上会关闭。

## FinaSU 的 4.14 限制

| 功能 | 状态 |
| --- | --- |
| SELinux Hide | 仅对 allowlist 中列出的 FinaSU 提交尝试 BakaSU legacy 移植 |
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
- 构建产物记录实际内核提交、管理器 CI 构建号/提交/链接和配置，便于确认源码与管理器
  来源。
