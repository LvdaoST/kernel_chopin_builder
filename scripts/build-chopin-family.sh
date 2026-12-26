#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
set -euo pipefail

if [[ $# != 3 ]]; then
    printf 'Usage: %s chopin finasu OUTPUT_DIR\n' "$0" >&2
    exit 2
fi

droidspaces=${DROIDSPACES:-false}
case "$droidspaces" in
    true|false) ;;
    *) printf 'DROIDSPACES must be true or false\n' >&2; exit 2 ;;
esac

nomount=${NOMOUNT:-false}
case "$nomount" in
    true|false) ;;
    *) printf 'NOMOUNT must be true or false\n' >&2; exit 2 ;;
esac

netfilter=${NETFILTER:-true}
case "$netfilter" in
    true|false) ;;
    *) printf 'NETFILTER must be true or false\n' >&2; exit 2 ;;
esac

susfs=${SUSFS:-false}
case "$susfs" in
    true|false) ;;
    *) printf 'SUSFS must be true or false\n' >&2; exit 2 ;;
esac

device=$1
manager=$2
output=$(realpath -m "$3")
case "$device" in
    chopin) ;;
    *) printf 'Unsupported device: %s\n' "$device" >&2; exit 2 ;;
esac
case "$manager" in
    finasu) ;;
    *) printf 'Unsupported KSU manager: %s\n' "$manager" >&2; exit 2 ;;
esac

cd "$(dirname "$0")/.."
# Fail early if the source tree does not provide the Chopin defconfig.
if [[ ! -f "arch/arm64/configs/${device}_defconfig" ]]; then
    printf 'Source tree has no %s_defconfig\n' "$device" >&2
    exit 2
fi
# Opt-in builds share the BakaSU checkout under .bakasu.
exec 9> .build.lock
flock 9

unset KBUILD_KSU
bakasu_commit=none
if [[ "$manager" != stock ]]; then
    finasu_ready=false
    if [[ -n ${FINASU_REF:-} && -f drivers/kernelsu/Kconfig && -f .selinux-hide-status ]]; then
        prepared_commit=$(git -C drivers/kernelsu rev-parse HEAD 2>/dev/null || true)
        case "$prepared_commit" in
            "${FINASU_REF}"*) finasu_ready=true ;;
        esac
    fi
    if [[ $finasu_ready == true ]]; then
        printf 'Using prepared FinaSU checkout (%s)\n' "$prepared_commit"
    else
        bash scripts/prepare-ksu.sh "$manager"
    fi
    export KBUILD_KSU=1
    bakasu_commit=${MANAGER_CI_COMMIT:-$(git -C drivers/kernelsu rev-parse HEAD)}
fi

mkdir -p "$output"
kmake=(make O="$output" ARCH=arm64 CC=clang LD=ld.lld
       CLANG_TRIPLE=aarch64-linux-gnu- CROSS_COMPILE=aarch64-linux-android-
       CROSS_COMPILE_ARM32=arm-linux-androideabi- CROSS_COMPILE_COMPAT=arm-linux-androideabi-)
if [[ "$manager" == finasu ]]; then
    kmake+=(KSU_REQUIRE_PREINIT=1)
fi
if [[ -n "${KSU_EXPECTED_SIZE:-}" ]]; then
    kmake+=("KSU_EXPECTED_SIZE=$KSU_EXPECTED_SIZE")
fi
if [[ -n "${KSU_EXPECTED_HASH:-}" ]]; then
    kmake+=("KSU_EXPECTED_HASH=$KSU_EXPECTED_HASH")
fi
"${kmake[@]}" "${device}_defconfig"
# Merge every requested feature fragment in one pass.
fragments=()
if [[ "$droidspaces" == true ]]; then
    fragments+=(arch/arm64/configs/droidspaces.config)
fi
if [[ "$nomount" == true ]]; then
    fragments+=(arch/arm64/configs/nomount.config)
fi
if [[ "$netfilter" == true ]]; then
    fragments+=(arch/arm64/configs/netfilter.config)
fi
if (( ${#fragments[@]} > 0 )); then
    scripts/kconfig/merge_config.sh -m -O "$output" "$output/.config" "${fragments[@]}"
    "${kmake[@]}" olddefconfig
fi

if [[ "$manager" == stock ]]; then
    # Sources that vendor BakaSU keep CONFIG_KSU=y in their defconfig, so a
    # stock build has to strip it before compiling.
    if grep -Eq '^CONFIG_KSU(_[A-Z0-9_]+)?=[ym]$' "$output/.config"; then
        scripts/config --file "$output/.config" -d KSU
        "${kmake[@]}" olddefconfig
    fi
    if grep -Eq '^CONFIG_KSU(_[A-Z0-9_]+)?=[ym]$' "$output/.config"; then
        printf 'Stock config unexpectedly enables BakaSU\n' >&2
        exit 1
    fi
else
    case "$manager" in
        finasu)
            bash scripts/configure-finasu.sh "$output/.config" "$susfs" "${kmake[@]}"
            ;;
    esac
fi


for fragment in "${fragments[@]}"; do
    while IFS= read -r setting; do
        if ! grep -Fxq -- "$setting" "$output/.config"; then
            printf 'Missing configuration from %s: %s\n' "$fragment" "$setting" >&2
            exit 1
        fi
    done < <(grep '^CONFIG_' "$fragment")
done

jobs=${BUILD_JOBS:-$(nproc)}
"${kmake[@]}" headers_install
# Generate SELinux and init headers before compiling the rest of the tree.
"${kmake[@]}" -j"$jobs" security/selinux/ init/
"${kmake[@]}" -j"$jobs" drivers/kernelsu/
"${kmake[@]}" -j"$jobs" Image.gz-dtb
test -s "$output/arch/arm64/boot/Image.gz-dtb"
selinux_hide=$(cat .selinux-hide-status 2>/dev/null || echo unavailable)
printf 'device=%s\nmanager=%s\nmanager_build=%s\nmanager_commit=%s\nmanager_ci_url=%s\nsusfs=%s\nkernel_commit=%s\nroot_commit=%s\ndroidspaces=%s\nnomount=%s\nnetfilter=%s\nselinux_hide=%s\n' \
    "$device" "$manager" "${MANAGER_CI_BUILD_NUMBER:-unknown}" "${MANAGER_CI_COMMIT:-unknown}" \
    "${MANAGER_CI_URL:-unknown}" "$susfs" "$(git rev-parse HEAD)" "$bakasu_commit" \
    "$droidspaces" "$nomount" "$netfilter" "$selinux_hide" \
    > "$output/build-info.txt"
