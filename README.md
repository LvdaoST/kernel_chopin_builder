# Chopin FinaSU 内核构建分支

本分支只构建小米 Chopin（MT6891）的 FinaSU 内核，不再提供管理器选择框。

- 内核固定为 `LvdaoST/android_kernel_xiaomi_chopin-4.19` 的
  `afdd1c16ad56462eea06bf944eeb8c63f77cb116`。
- `manager_hash` 留空时解析 FinaSU `master` 上最近一次可用的 `Build Manager`：
  `build-manager` 与 `repack-manager` 均成功，且 `manager` artifact 未过期。
- 指定哈希时必须对应 `master` 上一次可用 CI；APK 和证书从同一次 CI 获取。
- 新旧判断使用 APK 文件名中的 Android 构建号，不比较语义版本。
- 工作流仅手动触发；不轮询上游 CI。
- SELinux Hide 已移植 BakaSU 的 legacy 实现，但只对通过编译验证并列入
  `patches/finasu-bakasu-selinux-hide-4.14.allowlist` 的 FinaSU 提交启用。
  当前允许的是 `4a9b5d6a775c29c727e282f2fea658879f93d964` 和
  `708bf72d7864dbcb3c20ff79f09b756e5ce587eb`；其它提交会继续完成普通构建并标记
  `selinux_hide=unavailable`。
- 固定内核不含 SUSFS，因此 FinaSU 工作流的 `susfs` 默认值改为 `false`，
  使用 tracepoint hook 后端。

## 上游 APK 下载

请为构建仓库配置 `MANAGER_GITHUB_TOKEN` secret，并授予它对
`LyraVoid/FinaSU` 的 Actions 读取权限。FinaSU 内核管理器证书必须从对应 CI 的 APK
中提取，不能退回其他版本的 APK。

## 工作流

- `chopin-kernel.yml`：基础内核、配置和日志。
- `build-kernel-features.yml`：Re:Kernel、KPatch-Next/KPM 和 AnyKernel3 完整构建。

## 输入

| 输入 | 默认 | 说明 |
| --- | --- | --- |
| `manager_hash` | 空 | FinaSU `master` CI 的 7–40 位提交哈希；空表示最新可用 CI |
| `susfs` | `false` | 固定内核没有 SUSFS；开启会明确失败 |

所有构建信息都写入 `build-info.txt`，包括管理器提交、构建号、CI 地址和
`selinux_hide` 状态。
