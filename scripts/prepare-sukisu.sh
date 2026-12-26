#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Wire SukiSU-Nova into the kernel tree as drivers/kernelsu.
#
# The upstream kernel/setup.sh clones into ./SukiSU-Nova but then expects
# ./KernelSU, so clone explicitly and reuse the layout the script documents.
set -euo pipefail

ref=${1:-${SUKISU_REF:-}}
repo=${SUKISU_REPO:-https://github.com/SukiSU-Nova/SukiSU-Nova.git}
[[ -n $ref ]] || { printf 'SukiSU: a CI-resolved commit hash is required\n' >&2; exit 2; }

cd "$(dirname "$0")/.."
[[ -d drivers ]] || { printf 'SukiSU: drivers/ not found, run at the kernel tree root\n' >&2; exit 1; }
dir=${SUKISU_DIR:-$PWD/KernelSU}

if [[ ! -d "$dir/.git" ]]; then
    rm -rf "$dir"
    git init --quiet "$dir"
    git -C "$dir" remote add origin "$repo"
fi
git -C "$dir" fetch --depth=1 origin "$ref"
git -C "$dir" checkout --quiet --detach FETCH_HEAD

# The pinned kernel vendors a real drivers/kernelsu directory (classic
# KernelSU). Replace it so the symlink actually points at SukiSU Nova.
if [[ -e drivers/kernelsu && ! -L drivers/kernelsu ]]; then
    rm -rf -- drivers/kernelsu
fi
if [[ -L drivers/kernelsu ]]; then
    rm -f drivers/kernelsu
fi

ln -sfn "$(realpath --relative-to=drivers "$dir/kernel")" drivers/kernelsu
grep -q 'kernelsu' drivers/Makefile ||
    printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> drivers/Makefile
grep -q 'source "drivers/kernelsu/Kconfig"' drivers/Kconfig ||
    sed -i '0,/^endmenu/s//source "drivers\/kernelsu\/Kconfig"\nendmenu/' drivers/Kconfig

printf 'SukiSU-Nova %s ready (%s)\n' "$ref" "$(git -C "$dir" rev-parse --short HEAD)"
