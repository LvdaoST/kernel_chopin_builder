# Chopin BakaSU 内核构建分支

本分支只构建小米 Chopin（MT6891）的 BakaSU 内核，不再提供管理器选择框。

- 内核固定为 `LvdaoST/android_kernel_xiaomi_chopin-4.19` 的
  `afdd1c16ad56462eea06bf944eeb8c63f77cb116`。
- `manager_hash` 留空时解析 BakaSU `main` 上最近一次成功的 `Manager CI`。
- `manager_hash` 留空时解析 `main` 上最近一次可用 CI：`repack-manager (release, mobile)`
  成功且 `Manager-release` artifact 未过期；指定哈希时也必须对应可用 CI。
- 新旧判断使用 APK 文件名中的 Android 构建号，不比较语义版本。
- 工作流仅手动触发；不轮询上游 CI。
- BakaSU 使用原生 SELinux Hide，构建信息标记 `selinux_hide=native`。

## 工作流

- `chopin-kernel.yml`：基础内核、配置和日志。
- `build-kernel-features.yml`：Re:Kernel、KPatch-Next/KPM 和 AnyKernel3 完整构建。

## 上游 APK 下载

GitHub 的跨仓库 Actions artifact 下载通常需要额外权限。请为构建仓库配置
`MANAGER_GITHUB_TOKEN` secret，并授予它对 `Baka-SU/BakaSU` 的 Actions 读取权限。
未配置时脚本会尝试当前工作流令牌，但 GitHub 可能拒绝跨仓库下载。

## 输入

除原有的 SUSFS、Droidspaces、NoMount、NETFILTER、集成功能和 ref 输入外：

| 输入 | 默认 | 说明 |
| --- | --- | --- |
| `manager_hash` | 空 | BakaSU `main` CI 的 7–40 位提交哈希；空表示最新可用 CI |

所有构建信息都写入 `build-info.txt`，包括管理器提交、构建号、CI 地址和内核提交。
