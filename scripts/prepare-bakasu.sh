#!/bin/sh
# SPDX-License-Identifier: GPL-2.0
set -eu

cd "$(dirname "$0")/.."
# Always use the commit selected by manager CI so the driver matches the
# downloaded manager APK instead of the older vendored submodule checkout.
state="$PWD/.bakasu"
cache="$state/upstream.git"
patch="$PWD/patches/bakasu-susfs-v2.4.0.patch"
ref=${BAKASU_REF:-main}
upstream=https://github.com/Baka-SU/BakaSU.git

# BakaSU Kbuild derives its version from Git history and tags.
if [ ! -d "$cache/objects" ]; then
	git init --bare --quiet "$cache"
fi
if ! git --git-dir="$cache" fetch --force --tags -- "$upstream" \
	refs/heads/main:refs/remotes/upstream/main; then
	echo "Failed to fetch BakaSU main history" >&2
	exit 1
fi
case "$ref" in
	main|refs/heads/main|refs/remotes/upstream/main)
		commit=$(git --git-dir="$cache" rev-parse --verify 'refs/remotes/upstream/main^{commit}')
		;;
	*)
		commit=$(git --git-dir="$cache" rev-parse --verify "$ref^{commit}")
		;;
esac
if ! git --git-dir="$cache" merge-base --is-ancestor "$commit" refs/remotes/upstream/main; then
	echo "BakaSU commit $commit is not on main" >&2
	exit 1
fi
printf 'BakaSU %s resolved to %s\n' "$ref" "$commit"

candidate=$(mktemp -d "$state/source.XXXXXXXX")
cleanup()
{
	if [ "$(readlink "$state/KernelSU" || true)" != "${candidate##*/}" ]; then
		git --git-dir="$cache" worktree remove --force "$candidate" 2>/dev/null || rmdir "$candidate"
	fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

git --git-dir="$cache" worktree add --quiet --detach "$candidate" "$commit"
if git -C "$candidate" apply --reverse --check "$patch" 2>/dev/null; then
	echo "BakaSU already contains the SUSFS compatibility patch"
elif git -C "$candidate" apply --check "$patch"; then
	git -C "$candidate" apply "$patch"
else
	echo "BakaSU $commit is incompatible with the SUSFS patch. Update the patch or set BAKASU_REF to a compatible commit." >&2
	exit 1
fi

# Publish only a checkout that passed the compatibility check.
previous=$(readlink "$state/KernelSU" || true)
ln -s "${candidate##*/}" "$candidate/checkout-link"
mv -Tf "$candidate/checkout-link" "$state/KernelSU"
case "$previous" in
	source.*) git --git-dir="$cache" worktree remove --force "$state/$previous" ;;
esac

# Point drivers/kernelsu at the verified BakaSU kernel module.
if [ -e drivers/kernelsu ] && [ ! -L drivers/kernelsu ]; then
	rm -rf -- drivers/kernelsu
fi
rm -f drivers/kernelsu
ln -s ../.bakasu/KernelSU/kernel drivers/kernelsu

if ! grep -q 'kernelsu' drivers/Makefile; then
	printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> drivers/Makefile
fi
if ! grep -q 'source "drivers/kernelsu/Kconfig"' drivers/Kconfig; then
	sed -i '0,/^endmenu/s//source "drivers\/kernelsu\/Kconfig"\nendmenu/' drivers/Kconfig
fi
