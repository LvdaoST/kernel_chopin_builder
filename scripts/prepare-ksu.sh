#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Wire SukiSU-Nova into the kernel tree.
#
# Usage: prepare-ksu.sh sukisu
set -euo pipefail

manager=${1:-}
[[ "$manager" == sukisu ]] ||
    { printf 'usage: prepare-ksu.sh sukisu\n' >&2; exit 2; }

cd "$(dirname "$0")/.."

bash scripts/prepare-sukisu.sh \
    "${SUKISU_REF:-5a3ec4145059ed2c4f22c70a16a28a616e104c33}"

[[ -f drivers/kernelsu/Kconfig ]] ||
    { printf 'KSU: drivers/kernelsu/Kconfig missing after %s setup\n' "$manager" >&2; exit 1; }
grep -q 'kernelsu' drivers/Makefile ||
    { printf 'KSU: drivers/Makefile is not wired\n' >&2; exit 1; }
grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig ||
    { printf 'KSU: drivers/Kconfig is not wired\n' >&2; exit 1; }

printf 'KSU manager %s ready: %s\n' "$manager" \
    "$(git -C drivers/kernelsu rev-parse --short HEAD 2>/dev/null || echo unknown)"
