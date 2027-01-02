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

if [[ -n $requested && ! $requested =~ ^[0-9a-f]{7,40}$ ]]; then
    printf 'Manager hash must contain 7 to 40 hexadecimal characters: %s\n' \
        "$requested" >&2
    exit 2
fi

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

api_get() {
    local url=$1 output=$2
    if [[ -n "${GH_API_TOKEN:-}" ]]; then
        if curl "${curl_common[@]}" -H "Authorization: Bearer $GH_API_TOKEN" \
            -o "$output" "$url"; then
            return 0
        fi
    fi
    curl "${curl_common[@]}" -o "$output" "$url"
}

runs_base='https://api.github.com/repos/LyraVoid/FinaSU/actions/workflows/build-manager.yml/runs?branch=master&per_page=100'
: > "$tmp/candidates"
for page in $(seq 1 10); do
    api_get "${runs_base}&page=${page}" "$tmp/runs.json"
    page_count=$(python3 - "$tmp/runs.json" "$requested" "$tmp/candidates" <<'PY'
import json
import sys

data = json.load(open(sys.argv[1], encoding="utf-8"))
requested = sys.argv[2]
runs = data.get("workflow_runs", [])
with open(sys.argv[3], "a", encoding="utf-8") as out:
    for run in runs:
        if run.get("event") != "push" or run.get("status") != "completed":
            continue
        sha = run.get("head_sha", "")
        if requested and not sha.startswith(requested):
            continue
        print(
            run["id"],
            run.get("run_number", ""),
            sha,
            run.get("html_url", ""),
            run.get("conclusion", ""),
            file=out,
        )
print(len(runs))
PY
)
    (( page_count < 100 )) && break
done

run_id=""
while read -r candidate_id run_number commit candidate_url conclusion; do
    api_get \
        "https://api.github.com/repos/LyraVoid/FinaSU/actions/runs/$candidate_id/jobs?per_page=100" \
        "$tmp/jobs.json"
    # A run can fail because of an unrelated matrix job after both manager
    # jobs and their artifact have completed successfully.
    if ! python3 - "$tmp/jobs.json" <<'PY'
import json
import sys

jobs = json.load(open(sys.argv[1], encoding="utf-8")).get("jobs", [])
conclusions = {job.get("name"): job.get("conclusion") for job in jobs}
required = ("build-manager", "repack-manager")
raise SystemExit(0 if all(conclusions.get(name) == "success" for name in required) else 1)
PY
    then
        continue
    fi

    api_get \
        "https://api.github.com/repos/LyraVoid/FinaSU/actions/runs/$candidate_id/artifacts?per_page=100" \
        "$tmp/artifacts.json"
    candidate_artifact=$(python3 - "$tmp/artifacts.json" <<'PY' | tr -d '\r'
import json
import sys

for artifact in json.load(open(sys.argv[1], encoding="utf-8")).get("artifacts", []):
    if artifact.get("name") == "manager" and not artifact.get("expired"):
        print(artifact["id"])
        break
PY
)
    [[ -n $candidate_artifact ]] || continue

    run_id=$candidate_id
    run_url=$candidate_url
    artifact_id=$candidate_artifact
    if [[ $conclusion != success ]]; then
        printf 'Accepting FinaSU run %s: workflow=%s, build-manager and repack-manager succeeded\n' \
            "$run_id" "${conclusion:-unknown}"
    fi
    break
done < <(tr -d '\r' < "$tmp/candidates")

[[ -n $run_id ]] || {
    printf 'No usable FinaSU master CI was found%s\n' \
        "${requested:+ for $requested}" >&2
    exit 1
}

if [[ -n "${GH_API_TOKEN:-}" ]]; then
    curl "${curl_common[@]}" -H "Authorization: Bearer $GH_API_TOKEN" \
        -o "$tmp/manager.zip" \
        "https://api.github.com/repos/LyraVoid/FinaSU/actions/artifacts/$artifact_id/zip"
else
    printf '%s\n' \
        'FinaSU manager signature requires its CI APK artifact.' \
        'Configure repository secret MANAGER_GITHUB_TOKEN with Actions read access' \
        'to LyraVoid/FinaSU.' >&2
    exit 1
fi

mkdir -p "$tmp/apk"
unzip -q -o "$tmp/manager.zip" -d "$tmp/apk"
apk=$(find "$tmp/apk" -type f -name '*-release.apk' | sort | head -n 1)
[[ -n $apk ]] || {
    printf 'FinaSU CI artifact does not contain a release APK\n' >&2
    exit 1
}

build=$(python3 - "$(basename "$apk")" <<'PY' | tr -d '\r'
import re
import sys

match = re.search(r"_([0-9]{5,})(?=[-_.])", sys.argv[1])
if not match:
    raise SystemExit(f"APK filename has no build number: {sys.argv[1]}")
print(match.group(1))
PY
)

mkdir -p "$apk_dir/finasu"
destination="$apk_dir/finasu/$(basename "$apk")"
cp "$apk" "$destination"
sha256=$(sha256sum "$destination" | awk '{print $1}')

cat > "$env_file" <<EOF
MANAGER_CI_PROVIDER=github
MANAGER_CI_REPO=LyraVoid/FinaSU
MANAGER_CI_BRANCH=master
MANAGER_CI_WORKFLOW=Build Manager
MANAGER_CI_RUN_ID=$run_id
MANAGER_CI_RUN_NUMBER=$run_number
MANAGER_CI_BUILD_NUMBER=$build
MANAGER_CI_COMMIT=$commit
MANAGER_CI_APK=$destination
MANAGER_CI_APK_SHA256=$sha256
MANAGER_CI_URL=$run_url
EOF

printf 'Resolved finasu CI: build=%s commit=%s run=%s\n' \
    "$build" "$commit" "$run_id"
