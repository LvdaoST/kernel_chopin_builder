#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Wire FinaSU into the kernel tree.
#
# Usage: prepare-ksu.sh finasu
set -euo pipefail

manager=${1:-}
[[ "$manager" == finasu ]] ||
    { printf 'usage: prepare-ksu.sh finasu\n' >&2; exit 2; }

cd "$(dirname "$0")/.."

bash scripts/prepare-finasu.sh "${FINASU_REF:-}"

[[ -f drivers/kernelsu/Kconfig ]] ||
    { printf 'KSU: drivers/kernelsu/Kconfig missing after %s setup\n' "$manager" >&2; exit 1; }
grep -q 'kernelsu' drivers/Makefile ||
    { printf 'KSU: drivers/Makefile is not wired\n' >&2; exit 1; }
grep -q 'drivers/kernelsu/Kconfig' drivers/Kconfig ||
    { printf 'KSU: drivers/Kconfig is not wired\n' >&2; exit 1; }

prepared_commit=$(git -C drivers/kernelsu rev-parse HEAD 2>/dev/null || true)
[[ -n $prepared_commit ]] ||
    { printf 'KSU: cannot resolve the prepared %s commit\n' "$manager" >&2; exit 1; }
if [[ -n ${FINASU_REF:-} && $prepared_commit != "$FINASU_REF"* ]]; then
    printf 'KSU: expected %s at %s, found %s\n' \
        "$manager" "$FINASU_REF" "$prepared_commit" >&2
    exit 1
fi

printf 'KSU manager %s ready: %s\n' "$manager" "${prepared_commit:0:9}"
