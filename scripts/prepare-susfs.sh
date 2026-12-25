#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Apply the SUSFS v2.4.0 4.19 backport and its Chopin compatibility overlay.
set -euo pipefail

base_patch_url=${SUSFS_KERNEL_PATCH_URL:-https://raw.githubusercontent.com/sakray93/NonGKI_Kernel_Build_MI10T/fc762760776a3e08e8a417d683acb0cbc9ce862f/Patches/Patch/susfs_patch_to_4.19.patch}
base_patch_sha256=341ff4051c895475e58c7997c703ec9aad3ac6176b2ca43e8055fe0d50df82f4
overlay_patch=${SUSFS_KERNEL_OVERLAY_PATCH:-patches/susfs-4.19-v2.4.0-chopin-overlay.patch}

cd "$(dirname "$0")/.."

[[ -f "$overlay_patch" ]] ||
    { printf 'SUSFS Chopin overlay not found: %s\n' "$overlay_patch" >&2; exit 1; }

if [[ -f fs/susfs.c && -f include/linux/susfs.h ]] &&
    grep -q '^#define SUSFS_VERSION "v2.4.0"' include/linux/susfs.h &&
    git apply --reverse --check "$overlay_patch" 2>/dev/null; then
    printf 'SUSFS kernel patch is already applied: v2.4.0\n'
    exit 0
fi

base_patch=$(mktemp)
trap 'rm -f "$base_patch"' EXIT

curl --fail --location --retry 3 --silent --show-error \
    --output "$base_patch" "$base_patch_url"
printf '%s  %s\n' "$base_patch_sha256" "$base_patch" | sha256sum -c -

set +e
git apply --reject --whitespace=nowarn "$base_patch"
apply_status=$?
set -e
[[ $apply_status -eq 0 || $apply_status -eq 1 ]] || {
    printf 'SUSFS base patch failed with status %s\n' "$apply_status" >&2
    exit 1
}

mapfile -t rejects < <(find . -type f -name '*.rej' -print | LC_ALL=C sort)
expected_rejects=(
    ./fs/Makefile.rej
    ./fs/namespace.c.rej
    ./fs/proc/task_mmu.c.rej
    ./fs/super.c.rej
    ./kernel/sys.c.rej
    ./mm/memory.c.rej
)
if [[ ${rejects[*]} != "${expected_rejects[*]}" ]]; then
    printf 'SUSFS base patch conflicts changed; rejected files:\n' >&2
    printf '  %s\n' "${rejects[@]}" >&2
    exit 1
fi

if ! git apply --check "$overlay_patch"; then
    printf 'SUSFS Chopin overlay does not apply to this kernel revision\n' >&2
    exit 1
fi

git apply --whitespace=nowarn "$overlay_patch"
rm -f "${expected_rejects[@]}"

[[ -f fs/susfs.c && -f include/linux/susfs.h ]] ||
    { printf 'SUSFS kernel files are missing after applying the patch\n' >&2; exit 1; }

version=$(sed -n 's/^#define SUSFS_VERSION "\(.*\)"/\1/p' include/linux/susfs.h)
printf 'SUSFS kernel patch applied: %s\n' "${version:-unknown}"
