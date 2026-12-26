#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Wire FinaSU into the kernel tree with the upstream setup script.
set -euo pipefail

ref=${1:-${FINASU_REF:-}}
repo=${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}
legacy_patch=${FINASU_LEGACY_SELINUX_PATCH:-patches/finasu-4.14-legacy-selinux.patch}
hide_patch=${FINASU_BAKASU_HIDE_PATCH:-patches/finasu-bakasu-selinux-hide-4.14.patch}
hide_allowlist=${FINASU_BAKASU_HIDE_ALLOWLIST:-patches/finasu-bakasu-selinux-hide-4.14.allowlist}
patch_memory_patch=${FINASU_PATCH_MEMORY:-patches/finasu-pre-5.10-patch-memory.patch}
susfs_compat_patch=${FINASU_SUSFS_COMPAT_PATCH:-patches/finasu-pre-5.10-susfs-compat.patch}
path_hide_patch=${FINASU_PATH_HIDE_PATCH:-patches/finasu-pre-5.6-path-hide.patch}
initial_hide_commit=4a9b5d6a775c29c727e282f2fea658879f93d964
[[ -n $ref ]] || { printf 'FinaSU: a CI-resolved commit hash is required\n' >&2; exit 2; }

cd "$(dirname "$0")/.."
repo_root=$PWD
[[ -d drivers ]] || { printf 'FinaSU: drivers/ not found, run at the kernel tree root\n' >&2; exit 1; }
dir=${FINASU_DIR:-$PWD/FinaSU}

resolve_repo_file()
{
    local path=$1
    case "$path" in
        /*) printf '%s\n' "$path" ;;
        *) printf '%s\n' "$repo_root/$path" ;;
    esac
}

file_hash()
{
    local path=$1
    if [[ -f $path ]]; then
        sha256sum "$path" | awk '{print $1}'
    else
        printf 'missing\n'
    fi
}

hide_commit_allowed()
{
    local commit=$1 entry
    commit=${commit,,}
    case "$commit" in
        "$initial_hide_commit"*) return 0 ;;
    esac

    [[ -f $hide_allowlist_file ]] || return 1
    while IFS= read -r entry || [[ -n $entry ]]; do
        entry=${entry%%#*}
        entry=$(printf '%s' "$entry" | tr -d '[:space:]')
        [[ -n $entry ]] || continue
        entry=${entry,,}
        if [[ ! $entry =~ ^[0-9a-f]{7,40}$ ]]; then
            printf 'FinaSU: ignoring invalid SELinux Hide allowlist entry: %s\n' \
                "$entry" >&2
            continue
        fi
        case "$commit" in
            "$entry"*) return 0 ;;
        esac
    done < "$hide_allowlist_file"
    return 1
}

patch_file=$(resolve_repo_file "$legacy_patch")
hide_file=$(resolve_repo_file "$hide_patch")
hide_allowlist_file=$(resolve_repo_file "$hide_allowlist")
patch_memory_file=$(resolve_repo_file "$patch_memory_patch")
susfs_compat_file=$(resolve_repo_file "$susfs_compat_patch")
path_hide_file=$(resolve_repo_file "$path_hide_patch")
state_file="$repo_root/.finasu-prepare-state"
state_key=$(
    {
        printf '%s\n' "$ref"
        file_hash "$patch_file"
        file_hash "$patch_memory_file"
        file_hash "$hide_file"
        file_hash "$hide_allowlist_file"
        file_hash "$susfs_compat_file"
        file_hash "$path_hide_file"
    } | sha256sum | awk '{print $1}'
)

prepared_commit=$(git -C drivers/kernelsu rev-parse HEAD 2>/dev/null || true)
if [[ -f $state_file && -f .selinux-hide-status && -f drivers/kernelsu/Kconfig ]] &&
    [[ $(<"$state_file") == "$state_key" ]] &&
    [[ $prepared_commit == "$ref"* ]]; then
    selinux_hide_status=$(<.selinux-hide-status)
    printf 'FinaSU %s already prepared (%s), selinux_hide=%s\n' \
        "$ref" "$(git -C "$dir" rev-parse --short HEAD 2>/dev/null || echo unknown)" \
        "$selinux_hide_status"
    exit 0
fi

if [[ ! -d "$dir/.git" ]]; then
    rm -rf "$dir"
    git init --quiet "$dir"
    git -C "$dir" remote add origin "$repo"
fi
git -C "$dir" fetch --depth=1 origin "$ref"
git -C "$dir" checkout --quiet --detach FETCH_HEAD

# FinaSU's upstream SELinux integration targets the Linux 5.7+ policy API
# (struct selinux_policy). This 4.14 vendor tree still uses the older
# selinux_ss layout, so apply the compatibility patch that adds legacy
# sepolicy paths and leaves the 5.7+-only SELinux hide runtime unavailable.
selinux_hide_status=native
if ! grep -q 'struct selinux_policy' security/selinux/include/security.h 2>/dev/null; then
    selinux_hide_status=unavailable
    [[ -f "$patch_file" ]] ||
        { printf 'FinaSU: legacy SELinux patch not found: %s\n' "$patch_file" >&2; exit 1; }
    legacy_applied=false
    if git -C "$dir" apply --reverse --check "$patch_file" 2>/dev/null ||
        { [[ -f $hide_file ]] &&
            git -C "$dir" apply --reverse --check "$hide_file" 2>/dev/null; }; then
        legacy_applied=true
    fi
    if [[ $legacy_applied != true ]]; then
        if ! git -C "$dir" apply "$patch_file"; then
            printf 'FinaSU %s is not compatible with the pinned legacy SELinux patch.\n' "$ref" >&2
            printf 'Update %s for this upstream revision.\n' "$legacy_patch" >&2
            exit 1
        fi
    fi
    printf 'FinaSU: applied legacy SELinux compatibility patch for pre-5.7 kernel\n'

    if [[ -f "$patch_memory_file" ]]; then
        if git -C "$dir" apply --reverse --check "$patch_memory_file" 2>/dev/null; then
            printf 'FinaSU: old-kernel patch_memory compatibility is already applied\n'
        elif git -C "$dir" apply --check "$patch_memory_file" 2>/dev/null; then
            git -C "$dir" apply "$patch_memory_file"
            printf 'FinaSU: applied old-kernel patch_memory compatibility patch\n'
        else
            printf 'FinaSU: old-kernel patch_memory patch does not apply to %s\n' "$ref" >&2
            exit 1
        fi
    fi

    resolved_commit=$(git -C "$dir" rev-parse HEAD)
    if [[ -f "$hide_file" ]] && hide_commit_allowed "$resolved_commit"; then
        if git -C "$dir" apply --reverse --check "$hide_file" 2>/dev/null; then
            selinux_hide_status=bakasu-legacy
            printf 'FinaSU: experimental BakaSU SELinux Hide port is already applied\n'
        elif git -C "$dir" apply --check "$hide_file" 2>/dev/null; then
            git -C "$dir" apply "$hide_file"
            selinux_hide_status=bakasu-legacy
            printf 'FinaSU: applied experimental BakaSU SELinux Hide port\n'
        else
            printf 'FinaSU: BakaSU SELinux Hide patch does not apply to %s; continuing without it\n' \
                "$resolved_commit"
        fi
    else
        if [[ -f "$hide_file" ]] &&
            git -C "$dir" apply --reverse --check "$hide_file" 2>/dev/null; then
            git -C "$dir" apply --reverse "$hide_file"
        fi
        printf 'FinaSU: BakaSU SELinux Hide port is not enabled for %s; continuing without it\n' \
            "$resolved_commit"
    fi

    if [[ -f "$susfs_compat_file" ]]; then
        if git -C "$dir" apply --reverse --check "$susfs_compat_file" 2>/dev/null; then
            printf 'FinaSU: old-kernel SUSFS compatibility patch is already applied\n'
        elif git -C "$dir" apply --check "$susfs_compat_file" 2>/dev/null; then
            git -C "$dir" apply "$susfs_compat_file"
            printf 'FinaSU: applied old-kernel SUSFS compatibility patch\n'
        else
            printf 'FinaSU: old-kernel SUSFS compatibility patch does not apply to %s\n' "$ref" >&2
            exit 1
        fi
    fi

    if [[ -f "$dir/kernel/feature/path_hide.c" && -f "$path_hide_file" ]]; then
        if git -C "$dir" apply --reverse --check "$path_hide_file" 2>/dev/null; then
            printf 'FinaSU: path_hide compatibility patch is already applied\n'
        elif git -C "$dir" apply --check "$path_hide_file" 2>/dev/null; then
            git -C "$dir" apply "$path_hide_file"
            printf 'FinaSU: disabled path_hide on pre-5.6 kernels\n'
        else
            printf 'FinaSU: path_hide compatibility patch does not apply to %s\n' "$ref" >&2
            exit 1
        fi
    fi
fi
printf '%s\n' "$selinux_hide_status" > "$repo_root/.selinux-hide-status"

# FinaSU targets newer kernels. This 4.14 tree lacks two types/macros the
# driver assumes the kernel provides, so add them only when missing.
if ! grep -q 'syscall_fn_t' arch/arm64/include/asm/syscall.h 2>/dev/null; then
    hook="$dir/kernel/hook/syscall_hook.h"
    if ! grep -q 'defined(__aarch64__)' "$hook"; then
        sed -i '/#include <asm\/syscall.h>/a\
#if defined(__aarch64__)\ntypedef long (*syscall_fn_t)(const struct pt_regs *);\n#endif' "$hook"
    fi
fi
if ! grep -q 'define MODULE_IMPORT_NS' "$dir/kernel/core/init.c"; then
    sed -i '1i #ifndef MODULE_IMPORT_NS\n#define MODULE_IMPORT_NS(ns)\n#endif\n' \
        "$dir/kernel/core/init.c"
fi

# The pinned kernel vendors a real drivers/kernelsu directory. FinaSU's setup
# uses `ln -sf`, which would create a link inside that directory instead of
# replacing it, so remove the vendored driver before linking this checkout.
if [[ -e drivers/kernelsu && ! -L drivers/kernelsu ]]; then
    rm -rf -- drivers/kernelsu
fi
if [[ -L drivers/kernelsu ]]; then
    rm -f drivers/kernelsu
fi

FINASU_DIR="$dir" FINASU_KEEP_SOURCE=1 bash "$dir/kernel/setup.sh" --dir "$dir"
printf '%s\n' "$state_key" > "$state_file"

printf 'FinaSU %s ready (%s), selinux_hide=%s\n' \
    "$ref" "$(git -C "$dir" rev-parse --short HEAD)" "$selinux_hide_status"
