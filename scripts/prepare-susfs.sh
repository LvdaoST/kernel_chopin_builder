#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Apply the adapted SUSFS kernel patch to the pinned 4.19 tree.
set -euo pipefail

patch_file=${SUSFS_KERNEL_PATCH:-patches/susfs-4.19-v1.5.5.patch}

cd "$(dirname "$0")/.."

if [[ -f fs/susfs.c && -f include/linux/susfs.h ]] &&
    grep -q 'SUSFS_VERSION' include/linux/susfs.h; then
    printf 'SUSFS kernel patch is already applied\n'
    exit 0
fi

[[ -f "$patch_file" ]] ||
    { printf 'SUSFS kernel patch not found: %s\n' "$patch_file" >&2; exit 1; }

git apply --reverse --check "$patch_file" 2>/dev/null && {
    printf 'SUSFS kernel patch is already applied\n'
    exit 0
}

if ! git apply --check "$patch_file"; then
    printf 'SUSFS kernel patch does not apply to this kernel revision\n' >&2
    exit 1
fi

git apply "$patch_file"
[[ -f fs/susfs.c && -f include/linux/susfs.h ]] ||
    { printf 'SUSFS kernel files are missing after applying the patch\n' >&2; exit 1; }

version=$(sed -n 's/^#define SUSFS_VERSION "\(.*\)"/\1/p' include/linux/susfs.h)
printf 'SUSFS kernel patch applied: %s\n' "${version:-unknown}"
