#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Wire FinaSU into the kernel tree with the upstream setup script.
set -euo pipefail

ref=${1:-${FINASU_REF:-}}
repo=${FINASU_REPO:-https://github.com/LyraVoid/FinaSU.git}
[[ -n $ref ]] || { printf 'FinaSU: a CI-resolved commit hash is required\n' >&2; exit 2; }

cd "$(dirname "$0")/.."
repo_root=$PWD
[[ -d drivers ]] || { printf 'FinaSU: drivers/ not found, run at the kernel tree root\n' >&2; exit 1; }
dir=${FINASU_DIR:-$PWD/FinaSU}
state_file="$repo_root/.finasu-prepare-state"
state_id="$ref chopin-4.14-v1"

prepared_commit=$(git -C drivers/kernelsu rev-parse HEAD 2>/dev/null || true)
if [[ -f $state_file && -f drivers/kernelsu/Kconfig ]] &&
    [[ $(<"$state_file") == "$state_id" ]] &&
    [[ $prepared_commit == "$ref"* ]]; then
    printf 'FinaSU %s already prepared (%s)\n' "$ref" "${prepared_commit:0:12}"
    exit 0
fi

if [[ ! -d "$dir/.git" ]]; then
    rm -rf -- "$dir"
    git init --quiet "$dir"
    git -C "$dir" remote add origin "$repo"
fi
git -C "$dir" fetch --depth=1 origin "$ref"
git -C "$dir" checkout --quiet --detach FETCH_HEAD

# FinaSU's Linux 4.14 support still misses two details on this vendor tree.
# Keep these fixes conditional and idempotent so they disappear once upstream
# handles the same cases.
apply_chopin_4_14_fixes()
{
    local umount=$dir/kernel/feature/kernel_umount.c
    local patch_memory=$dir/kernel/hook/arm64/patch_memory.c

    # This 4.14 printk.h does not include ratelimit.h, which the
    # pr_*_ratelimited() helpers in kernel_umount.c rely on.
    if [[ -f $umount ]] && ! grep -Fxq '#include <linux/ratelimit.h>' "$umount"; then
        grep -Fxq '#include <linux/printk.h>' "$umount" ||
            { printf 'FinaSU: kernel_umount.c no longer has the expected printk include\n' >&2; exit 1; }
        sed -i '/^#include <linux\/printk\.h>$/a #include <linux/ratelimit.h>' "$umount"
        printf 'FinaSU: added ratelimit.h include for Linux 4.14\n'
    fi

    # arm64 4.14 translates leaf page-table entries through PFN_PHYS(*_pfn())
    # instead of the __pud_to_phys()/__pmd_to_phys() helpers.
    if [[ -f $patch_memory ]] &&
        { grep -Fq '__pud_to_phys(*pud)' "$patch_memory" ||
            grep -Fq '__pmd_to_phys(*pmd)' "$patch_memory"; }; then
        sed -i -e 's/__pud_to_phys(\*pud)/PFN_PHYS(pud_pfn(*pud))/g' \
               -e 's/__pmd_to_phys(\*pmd)/PFN_PHYS(pmd_pfn(*pmd))/g' "$patch_memory"
        printf 'FinaSU: switched legacy arm64 leaf translation to PFN_PHYS\n'
    fi
}

apply_chopin_4_14_fixes

# The pinned kernel vendors a real drivers/kernelsu directory. FinaSU's setup
# script uses `ln -sf`, which would create a link inside that directory instead
# of replacing it, so remove the vendored driver before linking this checkout.
if [[ -e drivers/kernelsu || -L drivers/kernelsu ]]; then
    rm -rf -- drivers/kernelsu
fi

FINASU_DIR="$dir" FINASU_KEEP_SOURCE=1 bash "$dir/kernel/setup.sh" --dir "$dir"

[[ -f drivers/kernelsu/Kconfig ]] ||
    { printf 'FinaSU: drivers/kernelsu/Kconfig missing after setup\n' >&2; exit 1; }
grep -q 'kernelsu' drivers/Makefile ||
    { printf 'FinaSU: drivers/Makefile is not wired\n' >&2; exit 1; }
grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig ||
    { printf 'FinaSU: drivers/Kconfig is not wired\n' >&2; exit 1; }

prepared_commit=$(git -C drivers/kernelsu rev-parse HEAD)
if [[ $prepared_commit != "$ref"* ]]; then
    printf 'FinaSU: expected %s, found %s\n' "$ref" "$prepared_commit" >&2
    exit 1
fi

printf '%s\n' "$state_id" > "$state_file"
printf 'FinaSU %s ready (%s)\n' "$ref" "${prepared_commit:0:9}"
