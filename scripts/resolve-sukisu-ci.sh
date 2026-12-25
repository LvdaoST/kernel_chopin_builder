#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
set -euo pipefail

if [[ $# != 2 ]]; then
    printf 'Usage: %s ENV_FILE APK_DIR\n' "$0" >&2
    exit 2
fi

env_file=$1
apk_dir=$2
requested=${MANAGER_HASH:-}
requested=${requested,,}
mkdir -p "$apk_dir"

tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

curl_common=(
    --fail
    --silent
    --show-error
    --location
    --retry 3
    --retry-delay 2
    -H 'User-Agent: chopin-kernel-builder'
)

curl "${curl_common[@]}" -H 'Accept: application/json' \
    -o "$tmp/release.json" \
    'https://codeberg.org/api/v1/repos/zako_nya/SukiSU/releases/tags/manager-ci'

read -r commit build run_number < <(python3 - "$tmp/release.json" <<'PY' | tr -d '\r'
import json
import re
import sys

release = json.load(open(sys.argv[1], encoding="utf-8"))
body = release.get("body", "")
if release.get("target_commitish") != "main" or "Branch: `main`" not in body:
    raise SystemExit("Codeberg manager-ci release is not from main")
commit = re.search(r"Commit: `([0-9a-f]{40})`", body)
number = re.search(r"\(([0-9]+)\)", release.get("name", ""))
run = re.search(r"Run: ([0-9]+)", body)
if not commit or not number or not run:
    raise SystemExit("Codeberg manager-ci metadata is incomplete")
print(commit.group(1), number.group(1), run.group(1))
PY
)

if [[ -n $requested ]]; then
    python3 - "$requested" "$commit" <<'PY'
import sys

value = sys.argv[1].lower()
if not (7 <= len(value) <= 40) or any(c not in "0123456789abcdef" for c in value):
    raise SystemExit("Manager hash must contain 7 to 40 hexadecimal characters")
if not sys.argv[2].startswith(value):
    raise SystemExit(
        "The requested hash is not the current Manager CI main build. "
        "The public rolling release does not expose an older commit-to-artifact map."
    )
PY
fi

read -r asset_name asset_url < <(python3 - "$tmp/release.json" <<'PY' | tr -d '\r'
import json
import sys

release = json.load(open(sys.argv[1], encoding="utf-8"))
for asset in release.get("assets", []):
    name = asset.get("name", "")
    if name.endswith("-arm64-v8a-release.apk"):
        print(name, asset["browser_download_url"])
        break
else:
    raise SystemExit("Codeberg manager-ci release has no arm64-v8a APK")
PY
)

destination="$apk_dir/sukisu/$asset_name"
mkdir -p "$(dirname "$destination")"
curl "${curl_common[@]}" -o "$destination" "$asset_url"
sha256=$(sha256sum "$destination" | awk '{print $1}')

cat > "$env_file" <<EOF
MANAGER_CI_PROVIDER=codeberg
MANAGER_CI_REPO=zako_nya/SukiSU
MANAGER_CI_BRANCH=main
MANAGER_CI_WORKFLOW=Manager CI
MANAGER_CI_RUN_ID=$run_number
MANAGER_CI_RUN_NUMBER=$run_number
MANAGER_CI_BUILD_NUMBER=$build
MANAGER_CI_COMMIT=$commit
MANAGER_CI_APK=$destination
MANAGER_CI_APK_SHA256=$sha256
MANAGER_CI_URL=https://codeberg.org/zako_nya/SukiSU/releases/tag/manager-ci
EOF

printf 'Resolved sukisu CI: build=%s commit=%s run=%s\n' \
    "$build" "$commit" "$run_number"
