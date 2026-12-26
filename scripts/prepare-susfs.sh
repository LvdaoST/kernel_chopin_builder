#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Apply the SUSFS v2.4.0 4.19 kernel patch (BakaSU three-argument read hook ABI).
set -euo pipefail

patch_file=${SUSFS_KERNEL_PATCH:-patches/susfs-4.19-v2.4.0-bakasu.patch}

cd "$(dirname "$0")/.."

[[ -f "$patch_file" ]] ||
    { printf 'SUSFS kernel patch not found: %s\n' "$patch_file" >&2; exit 1; }

if [[ -f fs/susfs.c && -f include/linux/susfs.h ]] &&
    grep -q '^#define SUSFS_VERSION "v2.4.0"' include/linux/susfs.h &&
    git apply --reverse --check "$patch_file" 2>/dev/null; then
    printf 'SUSFS kernel patch is already applied: v2.4.0\n'
    exit 0
fi

if ! git apply --check "$patch_file"; then
    printf 'SUSFS kernel patch does not apply to this kernel revision\n' >&2
    exit 1
fi

git apply --whitespace=nowarn "$patch_file"

[[ -f fs/susfs.c && -f include/linux/susfs.h ]] ||
    { printf 'SUSFS kernel files are missing after applying the patch\n' >&2; exit 1; }

for symbol in susfs_add_sus_type susfs_set_sus_path_uid_filter susfs_parse_sus_path_app_strings; do
    grep -Fq "$symbol" fs/susfs.c ||
        { printf 'SUSFS patch is missing expected symbol: %s\n' "$symbol" >&2; exit 1; }
done

grep -Fq 'ksu_handle_sys_read(unsigned int fd, char __user **buf_ptr, size_t *count_ptr);' fs/read_write.c ||
    { printf 'SUSFS read hook does not match this manager ABI\n' >&2; exit 1; }

version=$(sed -n 's/^#define SUSFS_VERSION "\(.*\)"/\1/p' include/linux/susfs.h)
printf 'SUSFS kernel patch applied: %s\n' "${version:-unknown}"
