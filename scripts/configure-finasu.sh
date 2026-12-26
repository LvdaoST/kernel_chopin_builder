#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Apply FinaSU options on top of the merged kernel configuration.
set -euo pipefail

config=$1
susfs=$2
shift 2

case "$susfs" in
    true|false) ;;
    *) printf 'SUSFS must be true or false\n' >&2; exit 2 ;;
esac

if [[ "$susfs" == true ]] &&
    { [[ ! -f fs/susfs.c ]] || [[ ! -f include/linux/susfs.h ]]; }; then
    printf 'SUSFS was requested, but this kernel tree does not contain SUSFS.\n' >&2
    exit 1
fi

options=(-e MODULES -e KSU -e KALLSYMS -e KALLSYMS_ALL -e DEBUG_KERNEL
         -e FTRACE -e KPROBES -e KRETPROBES -e KPROBE_EVENTS -e EXT4_FS
         -e SECURITY -e SECURITY_NETWORK -e SECURITY_SELINUX)
required=(CONFIG_MODULES=y CONFIG_KSU=y CONFIG_KALLSYMS=y CONFIG_KALLSYMS_ALL=y
          CONFIG_DEBUG_KERNEL=y CONFIG_KPROBES=y CONFIG_KRETPROBES=y
          CONFIG_EXT4_FS=y CONFIG_SECURITY_SELINUX=y)

if [[ "$susfs" == true ]]; then
    options+=(-e KSU_SUSFS -e THREAD_INFO_IN_TASK
              -d KSU_HOOK_TRACEPOINT -e KSU_HOOK_SUSFS_INLINE
              -e KSU_SUSFS_SUS_PATH -e KSU_SUSFS_SUS_MOUNT
              -e KSU_SUSFS_SUS_KSTAT -e KSU_SUSFS_SPOOF_UNAME
              -e KSU_SUSFS_ENABLE_LOG -e KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS
              -e KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG
              -e KSU_SUSFS_OPEN_REDIRECT -e KSU_SUSFS_SUS_MAP
              -e KSU_SUSFS_PRIORITY_UID_FILTER)
    required+=(CONFIG_KSU_SUSFS=y CONFIG_THREAD_INFO_IN_TASK=y
               CONFIG_KSU_HOOK_SUSFS_INLINE=y
               CONFIG_KSU_SUSFS_SUS_PATH=y CONFIG_KSU_SUSFS_SUS_MOUNT=y
               CONFIG_KSU_SUSFS_SUS_KSTAT=y CONFIG_KSU_SUSFS_SPOOF_UNAME=y
               CONFIG_KSU_SUSFS_ENABLE_LOG=y
               CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS=y
               CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG=y
               CONFIG_KSU_SUSFS_OPEN_REDIRECT=y CONFIG_KSU_SUSFS_SUS_MAP=y
               CONFIG_KSU_SUSFS_PRIORITY_UID_FILTER=y)
else
    options+=(-d KSU_SUSFS -e KSU_HOOK_TRACEPOINT -d KSU_HOOK_SUSFS_INLINE)
fi

required+=(CONFIG_FTRACE=y CONFIG_KPROBE_EVENTS=y CONFIG_TRACING=y
           CONFIG_TRACEPOINTS=y CONFIG_HAVE_SYSCALL_TRACEPOINTS=y)

scripts/config --file "$config" "${options[@]}"
requested_susfs_state=$(scripts/config --file "$config" -s KSU_SUSFS)
requested_thread_info_state=$(scripts/config --file "$config" -s THREAD_INFO_IN_TASK)
"$@" olddefconfig

for setting in "${required[@]}"; do
    if ! grep -Fxq -- "$setting" "$config"; then
        printf 'Missing FinaSU configuration: %s\n' "$setting" >&2
        printf 'Before olddefconfig: KSU_SUSFS=%s THREAD_INFO_IN_TASK=%s\n' \
            "$requested_susfs_state" "$requested_thread_info_state" >&2
        grep -E '^(# )?CONFIG_(KSU|FTRACE|TRACING|TRACEPOINTS|KPROBES|KRETPROBES|KPROBE_EVENTS|HAVE_SYSCALL_TRACEPOINTS)' \
            "$config" >&2 || true
        exit 1
    fi
done
