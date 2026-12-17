#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
# Write SHA-256 and MD5 checksums for the given files into one file.
set -euo pipefail

out=${1:-}
[[ -n "$out" ]] || { printf 'usage: %s OUTPUT FILE...\n' "$0" >&2; exit 2; }
shift
(($# > 0)) || { printf 'usage: %s OUTPUT FILE...\n' "$0" >&2; exit 2; }

tmp="$out.tmp"
: > "$tmp"
trap 'rm -f "$tmp"' EXIT

for file in "$@"; do
    [[ -f "$file" ]] || { printf 'missing file: %s\n' "$file" >&2; exit 1; }
    sha256=$(sha256sum -- "$file")
    md5=$(md5sum -- "$file")
    {
        printf '[%s]\n' "${file##*/}"
        printf 'SHA256: %s\n' "${sha256%% *}"
        printf 'MD5: %s\n' "${md5%% *}"
    } >> "$tmp"
done

mv -f "$tmp" "$out"
trap - EXIT
cat "$out"
