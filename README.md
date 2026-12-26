# Chopin SukiSU Nova 内核构建分支

本分支只构建小米 Chopin（MT6891）的 SukiSU Nova 内核，不再提供管理器选择框。

- 内核固定为 `LvdaoST/android_kernel_xiaomi_chopin-4.19` 的
  `afdd1c16ad56462eea06bf944eeb8c63f77cb116`。
- 默认解析 Codeberg `manager-ci` 滚动发布，它对应 `Manager CI` 的 `main` 构建。
- 使用发布元数据和 APK 文件名中的 Android 构建号，不比较语义版本。
- `manager_hash` 只能填写当前 `manager-ci` 对应的提交；Codeberg 的公开滚动发布
  没有提供旧提交到历史 artifact 的完整映射，因此旧哈希会明确失败而不是猜测。
- 工作流仅手动触发；不轮询上游 CI。
- 保留 SukiSU Nova 原生 SELinux Hide，构建信息标记 `selinux_hide=native`。

## 工作流

- `chopin-kernel.yml`：基础内核、配置和日志。
- `build-kernel-features.yml`：Re:Kernel、KPatch-Next/KPM 和 AnyKernel3 完整构建。

## 输入

| 输入 | 默认 | 说明 |
| --- | --- | --- |
| `manager_hash` | 空 | 当前 Manager CI `main` 提交的 7–40 位哈希；空表示当前最新滚动构建 |

所有构建信息都写入 `build-info.txt`，包括管理器提交、构建号、CI 地址和内核提交。
