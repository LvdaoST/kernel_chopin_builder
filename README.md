# Chopin 内核构建工作流

`main` 只保存说明和公共基线，不再提供三合一构建入口。

## 管理器分支

| 分支 | 管理器 | 稳定 CI 来源 |
| --- | --- | --- |
| `workflow/bakasu` | BakaSU | BakaSU `main` 的 `Manager CI` |
| `workflow/finasu` | FinaSU | FinaSU `master` 的 `Build Manager` |
| `workflow/sukisu-nova` | SukiSU Nova | Codeberg `manager-ci`（Manager CI `main`） |

每个分支都包含自己的完整工作流、脚本和补丁，只提供手动 `workflow_dispatch`。
`main` 上的同名工作流只是 GitHub 手动触发的注册占位，不执行构建；启动时必须选择
三个管理器分支之一。

## 共同规则

- 内核固定为 `LvdaoST/android_kernel_xiaomi_chopin-4.19` 的
  `afdd1c16ad56462eea06bf944eeb8c63f77cb116`。
- 管理器默认跟随稳定分支最新成功 CI；`manager_hash` 可指定对应 CI 的提交。
- 新旧只使用 Android 构建号，不比较语义版本。
- BakaSU 和 SukiSU Nova 使用原生 SELinux Hide；FinaSU 的 BakaSU legacy 移植已通过
  Chopin 4.19 编译验证，并在产物中报告 `selinux_hide=bakasu-legacy`。
