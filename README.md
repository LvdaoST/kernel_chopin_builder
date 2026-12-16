# Chopin 内核构建器

保留 [weak-sudo/kernel_mt6893](https://github.com/weak-sudo/kernel_mt6893) 的 GitHub Actions 构建能力，用于构建小米 Chopin（MT6891）内核。

内核源码不在本仓库维护：每次运行工作流时，都会临时拉取
[Hwhmi/kernel_xiaomi_mt6891chopin](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin)
的指定 ref（默认 `chopin_16`），再把本仓库的构建脚本、补丁和配置片段覆盖到源码树中。内核代码、defconfig 和驱动始终以该 fork 为准。

## 主要特性

- **四种管理器路线**：`stock`（无 root）、`bakasu`、`sukisu`、`finasu`，一次构建选择其一
- **独立 SUSFS 开关**：按管理器自动选择对应的 SUSFS hook 配置
- **多管理器支持**：使用各管理器自带的白名单/动态管理器机制
- **NoMount**：按官方非 GKI 方式以 built-in 集成到 `fs/nomount`
- **扩展 NETFILTER**：nftables、ipset、ebtables、桥接 netfilter、IPv6 NAT 等
- **Droidspaces-OSS**：可选内核配置片段
- **完整构建**：Re:Kernel、KPatch-Next/KPM 嵌入、AnyKernel3 打包并发布到 `latest-ak3`
- **FinaSU 4.14 适配**：自动应用固定版本兼容补丁，支持目标 4.14 内核树

## 工作流

| 工作流 | 文件 | 用途 |
| --- | --- | --- |
| Build Chopin or Ares kernel | `.github/workflows/chopin-ares-kernel.yml` | 基础构建，生成可直接提取的 `Image.gz-dtb`，适合快速验证管理器与功能组合 |
| 完整构建 | `.github/workflows/build-kernel-features.yml` | 集成 Re:Kernel / KPatch-Next / KPM，支持自定义内核后缀，生成 AnyKernel3 并发布到 `latest-ak3` |

两个工作流都通过 `workflow_dispatch` 手动触发。

## 源码如何进入工作区

1. 检出本仓库（只包含工作流、构建脚本、补丁和配置片段）。
2. 将内核 fork 的指定 ref 浅克隆到 `$GITHUB_WORKSPACE/kernel`，并初始化子模块（包含 BakaSU）。
3. 把本仓库的构建工具覆盖到源码树：
   - `scripts/*.sh` → `kernel/scripts/`
   - `patches/` → `kernel/patches/`
   - `arch/arm64/configs/*.config` → `kernel/arch/arm64/configs/`
4. 按输入准备管理器、NoMount、可选的 Re:Kernel/KPatch-Next。
5. 合并所有配置片段后统一执行一次编译，输出 `Image.gz-dtb`。

## 常用组合

| 目标 | 推荐输入 |
| --- | --- |
| BakaSU + SUSFS + NoMount + NETFILTER | 基础工作流默认值：`manager=bakasu`、`susfs=true`、`nomount=true`、`netfilter=true` |
| SukiSU-Nova + SUSFS | `manager=sukisu`、`susfs=true` |
| SukiSU-Nova 无 SUSFS | `manager=sukisu`、`susfs=false`（4.14 自动使用 `KSU_TAMPER_SYSCALL_TABLE`） |
| FinaSU（当前 4.14 内核） | `manager=finasu`、`susfs=true`（必选） |
| 无 root 基线 | `manager=stock`（SUSFS 开关会被忽略） |
| 完整 AK3 + KPM | 完整工作流，`integrations=rekernel+kpatch`，`kpms=hello,inlinehook,syscallhook` |

## 输入参数

| 输入 | 可用工作流 | 默认值 | 说明 |
| --- | --- | --- | --- |
| `device` | 两者 | `chopin` | `chopin`（MT6891）。`ares` 选项保留，但当前 fork 默认分支没有 `ares_defconfig`，选择后会提前报错 |
| `manager` | 两者 | `bakasu` | `stock` / `bakasu` / `sukisu` / `finasu`，一次构建只选一个 |
| `susfs` | 两者 | `true` | 是否启用 SUSFS；`stock` 强制忽略；4.14 上的 `finasu` 必须为 `true` |
| `kernel_ref` | 两者 | `chopin_16` | 内核源码分支、标签或提交 |
| `nomount` | 两者 | `true` | 是否以 built-in 方式集成 NoMount |
| `nomount_ref` | 两者 | `v2.3.1` | NoMount 分支或标签 |
| `netfilter` | 两者 | `true` | 是否合并扩展 NETFILTER 配置片段 |
| `droidspaces` | 两者 | `false` | 是否合并 `droidspaces.config` |
| `sukisu_ref` | 两者 | `5a3ec4145059ed2c4f22c70a16a28a616e104c33` | SukiSU-Nova `builtin-new` 锁定提交 |
| `finasu_ref` | 两者 | `v2.0.6` | FinaSU 分支或标签；兼容补丁按 `v2.0.6` 固定 |
| `bakasu_ref` | 仅基础 | 空 | 仅当源码没有内置 BakaSU 时作为回退 ref；当前 fork 内置 BakaSU 时无效 |
| `manager_sign_size` | 两者 | 空 | 管理器证书大小覆盖（如 `0x2cc`） |
| `manager_sign_hash` | 两者 | 空 | 管理器证书 SHA-256 覆盖；必须与 `manager_sign_size` 同时设置 |
| `integrations` | 仅完整 | `rekernel+kpatch` | `rekernel` / `kpatch` / `rekernel+kpatch` |
| `rekernel_ref` | 仅完整 | `11.7` | Re:Kernel 版本 |
| `kpatch_ref` | 仅完整 | `main` | KPatch-Next 版本 |
| `kpms` | 仅完整 | 空 | 要嵌入的 KPM 模块名，逗号分隔（可选 `hello,inlinehook,syscallhook`） |
| `strict_warnings` | 仅完整 | `false` | 是否把编译警告当作错误；首次运行建议保持关闭 |
| `localversion` | 仅完整 | 空 | 内核名称后缀，如 `MyKernel`；会清理 `EXTRAVERSION` 并关闭 `LOCALVERSION_AUTO` |

## 管理器路线

| `manager` | 驱动来源 | SUSFS 配置 | 多管理器机制 |
| --- | --- | --- | --- |
| `stock` | 不接入 KSU 驱动 | 强制关闭，并剥离 `CONFIG_KSU` | 不适用 |
| `bakasu` | fork 内置 BakaSU 子模块（回退时拉取上游 BakaSU） | 开启：`CONFIG_KSU_SUSFS=y`；关闭：`CONFIG_KSU_MANUAL_HOOK=y` | `KSU_MULTI_MANAGER_SUPPORT`（默认开启） |
| `sukisu` | `SukiSU-Nova/SukiSU-Nova` `builtin-new` | 开启：`CONFIG_KSU_SUSFS=y` + `KSU_SUSFS_INLINE_HOOK=y`；关闭：`KSU_TAMPER_SYSCALL_TABLE=y` | dynamic manager（默认开启） |
| `finasu` | `LyraVoid/FinaSU` `v2.0.6` | 5.7+ 默认 Tracepoint；4.14 使用 `KSU_SUSFS=y` + `KSU_HOOK_SUSFS_INLINE=y`（要求 `susfs=true`） | `KSU_DYNAMIC_MANAGER`（默认开启） |

- 三个 KSU 管理器共用 `drivers/kernelsu` 和 `CONFIG_KSU` 命名空间，因此一次构建只能选择一个管理器。
- 多管理器不是把多个驱动同时编译进内核，而是启用所选管理器自身的多管理器/动态管理器能力。
- **4.14 上的 KPM**：SukiSU-Nova 内置 KPM 需要 Linux 5.10+，在本树上会强制关闭 `CONFIG_KPM`。需要使用 KPM 时，请在完整工作流中启用 `kpatch`（KPatch-Next）；未启用 `kpatch` 时 SukiSU 构建仅打印告警。
- **FinaSU 证书**：构建时从对应 `finasu_ref` 的 GitHub Release APK 自动解析管理器证书，写入 `KSU_EXPECTED_SIZE/HASH`；也可以手动提供 `manager_sign_size` 和 `manager_sign_hash`。两者只提供一个、或既无 Release 又无覆盖值时会直接失败。

## FinaSU 与 4.14 内核

目标 fork 使用旧 4.14 内核树，与 FinaSU v2.0.6 默认面向的 5.7+ 内核存在 API 差异。构建时如果检测到内核没有 `struct selinux_policy`，会自动应用固定补丁：

```text
patches/finasu-v2.0.6-4.14-legacy-selinux.patch
```

该补丁处理了 legacy SELinux policy、pre-4.17 syscall ABI、旧 fsnotify、页表/缓存刷新、seccomp、task work、nofault 用户拷贝、预初始化 runner UAPI 等兼容问题，并在 4.14 上把 FinaSU 的后端切换为目标树已有的 SUSFS Inline 调用点。

当前 4.14 适配的已知限制：

| 功能 | 状态 | 说明 |
| --- | --- | --- |
| SELinux Hide | 关闭 | 4.14 为旧 `selinux_ss` API；`selinux_hide` 走空实现，`my_write_context` / `my_write_access` 返回 `-EOPNOTSUPP`，5.7+ 的 `backup_sepolicy` 路径不参与编译 |
| Preinit | 不触发 | runner 已做 4.14 UAPI 兼容并可编译嵌入，但目标树 `fs/exec.c` 没有 `ksu_setup_preinit_file` / `ksu_preinit_handle_post_execveat` 调用点 |
| Netisolate | 不可用 | 4.14 属于 pre-4.17 syscall ABI，初始化时返回 `-ENODEV` |
| FinaSU + 关闭 SUSFS | 不支持 | 4.14 只能使用 SUSFS Inline hooks；`susfs=false` 会在配置阶段被拒绝 |
| Tracepoint hook 后端 | 关闭 | `CONFIG_KSU_HOOK_TRACEPOINT` 被禁用，改用 `CONFIG_KSU_HOOK_SUSFS_INLINE` |

基础 KSU sepolicy 规则注入仍通过 legacy 路径实现；`avc_spoof` 是独立功能，不随 SELinux Hide 一起关闭。

> 补丁固定对应 FinaSU `v2.0.6`。升级 `finasu_ref` 时，需要同步更新 `patches/finasu-v2.0.6-4.14-legacy-selinux.patch`，否则可能无法应用或产生编译/运行时问题。当前仅完成编译与打包验证，未进行真机测试。

## 扩展 NETFILTER

`netfilter=true` 时合并 `arch/arm64/configs/netfilter.config`，在原有 iptables/conntrack/NAT/TPROXY 基础上补齐：

- nf_tables（`CONFIG_NF_TABLES` 及 IPv4/IPv6/inet/netdev/bridge 表）
- ipset（全部 bitmap/hash/list 集合类型及 `NETFILTER_XT_SET`）
- ebtables（`BRIDGE_NF_EBTABLES` 及 broute/filter/nat 表、常用匹配与目标）
- 桥接 netfilter（`BRIDGE_NETFILTER`，用于热点/桥接防火墙）
- IPv6 NAT / masquerade / NPT
- 常用 xtables 扩展：addrtype、connbytes、connlabel、recent、sctp、dccp、cpu、devgroup、dscp、ipcomp、nfacct、osf、rateest、realm、physdev，以及 audit/checksum/log/notrack/tee/tcpoptstrip 等 target

## NoMount

NoMount 是 VFS 路径重定向框架。本项目面向 4.14 非 GKI 内核，因此按照官方
[kernel/README.md](https://github.com/maxsteeel/nomount/blob/master/kernel/README.md)
的 **Automatic Built-in Integration** 方式集成，而不是加载预编译 GKI LKM：

1. `scripts/prepare-nomount.sh` 下载并执行上游 `kernel/setup.sh`，克隆 NoMount 源码到内核树并建立 `fs/nomount` 符号链接。
2. 自动写入 `fs/Makefile` 和 `fs/Kconfig` 的引用。
3. 构建配置启用 `CONFIG_NOMOUNT=y`（`select KEYS`），NoMount 作为内核内置代码参与编译。
4. 用户态仍使用 NoMount 官方 Metamodule 和 `nm` 命令管理规则；内核只提供 VFS 支持。

默认版本为 `v2.3.1`，可通过 `nomount_ref` 覆盖。

## Re:Kernel、KPatch-Next 与 AnyKernel3

以下内容仅在完整构建工作流中提供：

- **Re:Kernel**：使用 `Sakion-Team/Re-Kernel`，默认 `11.7`。`scripts/prepare-rekernel.sh` 负责应用、校验，并处理 4.14 Binder 兼容差异。
- **KPatch-Next**：使用 `KernelSU-Next/KPatch-Next`，默认 `main`。构建时会下载 arm64 bare-metal GCC 工具链，生成 `kpimg`、`kptools`、`kpatch` 及示例 KPM（`hello.kpm`、`inlinehook.kpm`、`syscallhook.kpm`）。
- **KPM 嵌入**：通过 `kpms` 指定要嵌入的 KPM 名称（逗号分隔，仅在 `integrations` 包含 `kpatch` 时生效）；`kptools` 会把 KPM 嵌入内核镜像，生成 `Image.kpatch.gz-dtb`。
- **AnyKernel3**：使用 `osm0sis/AnyKernel3`（默认 `master`）模板，把最终内核镜像（若启用 kpatch 则使用注入后的镜像）打包为
  `<device>-AnyKernel3-<integrations>.zip`。

每次完整构建成功后，AK3 zip 会附加到仓库的 `latest-ak3` Release；同名标签会被新构建更新。

## 产物与日志

| 工作流 | 产物 / Artifact | 内容 |
| --- | --- | --- |
| 基础构建 | `<device>-<manager>[-susfs][-droidspaces]-<sha>` | `Image.gz-dtb`、`.config`、`build-info.txt`、`kernel-build.log` |
| 基础构建（失败） | `<device>-<manager>-failed-build-log` | 编译失败日志 |
| 完整构建 | `<device>-AnyKernel3-<integrations>-<sha>` | AnyKernel3 zip，保留 30 天 |
| 完整构建 | `<device>-<integrations>-logs-<sha>` | 构建日志、`.config`、`build-info.txt`、`SUMMARY.md`，保留 14 天 |
| 完整构建（失败） | `<device>-<manager>-<integrations>-failure-diagnostics` | 失败摘要、日志、配置和工具链信息，保留 14 天 |
| 完整构建（发布） | Release `latest-ak3` | 最新的 AnyKernel3 zip |

`build-info.txt` 记录本次构建的设备、管理器、SUSFS、集成项、内核/驱动提交、NoMount、NETFILTER、内核版本和自定义后缀等关键信息。

## 构建环境

- Runner：`ubuntu-24.04`
- Android Clang：r416183b（下载时校验 SHA-256）
- 交叉 GCC：预编译的 GCC 4.9（arm64 / arm）
- KPatch-Next：额外使用 arm64 bare-metal GCC 12.2 编译 `kpimg`/KPM
- 完整工作流中 `strict_warnings=false` 时会追加 `-Wno-error`，避免把 4.14 旧代码中的警告当作构建失败
- FinaSU 构建会先执行 `headers_install`，并启用 `KSU_REQUIRE_PREINIT=1`

## 注意事项

- `ares` 仍保留在设备选项中，但当前 fork 默认分支没有 `ares_defconfig`，选择后会在构建前直接报错。
- `bakasu_ref` 仅在源码树没有内置 BakaSU 时生效；当前 fork 已内置 BakaSU，使用 fork 锁定的子模块提交。
- `manager_sign_size` 和 `manager_sign_hash` 必须成对设置。
- `stock` 会剥离 `CONFIG_KSU`，并忽略 `susfs` 开关。
- NoMount 在 4.14 上是 built-in 集成，不是可加载的 GKI LKM。
- 4.14 上的 `finasu` 必须使用 `susfs=true`；SELinux Hide、Preinit 和 Netisolate 的当前限制见上文。

## 相关项目

- [weak-sudo/kernel_mt6893](https://github.com/weak-sudo/kernel_mt6893) — 原始工作流思路
- [Hwhmi/kernel_xiaomi_mt6891chopin](https://github.com/Hwhmi/kernel_xiaomi_mt6891chopin) — 内核源码 fork
- [Baka-SU/BakaSU](https://github.com/Baka-SU/BakaSU)
- [SukiSU-Nova/SukiSU-Nova](https://github.com/SukiSU-Nova/SukiSU-Nova)
- [LyraVoid/FinaSU](https://github.com/LyraVoid/FinaSU)
- [maxsteeel/nomount](https://github.com/maxsteeel/nomount)
- [Sakion-Team/Re-Kernel](https://github.com/Sakion-Team/Re-Kernel)
- [KernelSU-Next/KPatch-Next](https://github.com/KernelSU-Next/KPatch-Next)
- [osm0sis/AnyKernel3](https://github.com/osm0sis/AnyKernel3)
