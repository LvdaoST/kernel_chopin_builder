#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Wire FinaSU into the kernel tree with the upstream setup script.
set -euo pipefail

ref=${1:-${FINASU_REF:-}}
repo=${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}
legacy_patch=${FINASU_LEGACY_SELINUX_PATCH:-patches/finasu-4.14-legacy-selinux.patch}
hide_patch=${FINASU_BAKASU_HIDE_PATCH:-patches/finasu-bakasu-selinux-hide-4.14.patch}
[[ -n $ref ]] || { printf 'FinaSU: a CI-resolved commit hash is required\n' >&2; exit 2; }

cd "$(dirname "$0")/.."
repo_root=$PWD
[[ -d drivers ]] || { printf 'FinaSU: drivers/ not found, run at the kernel tree root\n' >&2; exit 1; }
dir=${FINASU_DIR:-$PWD/FinaSU}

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
    patch_file=$legacy_patch
    case "$patch_file" in
        /*) ;;
        *) patch_file="$repo_root/$patch_file" ;;
    esac
    [[ -f "$patch_file" ]] ||
        { printf 'FinaSU: legacy SELinux patch not found: %s\n' "$patch_file" >&2; exit 1; }
    if ! git -C "$dir" apply --reverse --check "$patch_file" 2>/dev/null; then
        if ! git -C "$dir" apply "$patch_file"; then
            printf 'FinaSU %s is not compatible with the pinned legacy SELinux patch.\n' "$ref" >&2
            printf 'Update %s for this upstream revision.\n' "$legacy_patch" >&2
            exit 1
        fi
    fi
    printf 'FinaSU: applied legacy SELinux compatibility patch for pre-5.7 kernel\n'

    hide_file=$hide_patch
    case "$hide_file" in
        /*) ;;
        *) hide_file="$repo_root/$hide_file" ;;
    esac
    if [[ -f "$hide_file" ]] && git -C "$dir" apply --check "$hide_file" 2>/dev/null; then
        git -C "$dir" apply "$hide_file"
        selinux_hide_status=bakasu-legacy
        printf 'FinaSU: applied experimental BakaSU SELinux Hide port\n'
    else
        printf 'FinaSU: BakaSU SELinux Hide port is unavailable for %s; continuing without it\n' \
            "$ref"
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

# FinaSU's setup uses `ln -sf`, which follows an existing symlink instead of
# replacing it. Drop the previous manager link first so drivers/kernelsu
# really points at this checkout.
if [[ -L drivers/kernelsu ]]; then
    rm -f drivers/kernelsu
fi

FINASU_DIR="$dir" FINASU_KEEP_SOURCE=1 bash "$dir/kernel/setup.sh" --dir "$dir"

printf 'FinaSU %s ready (%s), selinux_hide=%s\n' \
    "$ref" "$(git -C "$dir" rev-parse --short HEAD)" "$selinux_hide_status"
