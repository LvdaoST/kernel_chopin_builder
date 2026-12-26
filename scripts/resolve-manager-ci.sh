#!/bin/bash
# SPDX-License-Identifier: GPL-2.0
set -euo pipefail

if [[ $# != 3 ]]; then
    printf 'Usage: %s {bakasu|finasu|sukisu} ENV_FILE APK_DIR\n' "$0" >&2
    exit 2
fi

manager=$1
env_file=$2
apk_dir=$3
requested_hash=${MANAGER_HASH:-}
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

github_api() {
    local url=$1 output=$2
    if [[ -n "${GH_API_TOKEN:-}" ]]; then
        if curl "${curl_common[@]}" -H "Authorization: Bearer $GH_API_TOKEN" \
            -o "$output" "$url"; then
            return 0
        fi
    fi
    curl "${curl_common[@]}" -o "$output" "$url"
}

download_github_artifact() {
    local url=$1 output=$2
    if [[ -n "${GH_API_TOKEN:-}" ]] &&
        curl "${curl_common[@]}" -H "Authorization: Bearer $GH_API_TOKEN" \
            -o "$output" "$url"; then
        return 0
    fi
    printf '%s\n' \
        'Unable to download the upstream CI artifact.' \
        'Configure repository secret MANAGER_GITHUB_TOKEN with Actions read access' \
        'to Baka-SU/BakaSU and LyraVoid/FinaSU.' >&2
    return 1
}

artifact_apk() {
    local archive=$1 destination=$2
    mkdir -p "$destination"
    unzip -q -o "$archive" -d "$destination"
    local apk
    apk=$(find "$destination" -type f -name '*-release.apk' | sort | head -n 1)
    if [[ -z $apk ]]; then
        apk=$(find "$destination" -type f -name '*.apk' | sort | head -n 1)
    fi
    [[ -n $apk ]] || {
        printf 'Upstream CI artifact does not contain an APK\n' >&2
        exit 1
    }
    printf '%s\n' "$apk"
}

apk_build_number() {
    local name
    name=$(basename "$1")
    python3 - "$name" <<'PY'
import re
import sys

match = re.search(r"_([0-9]{5,})(?=[-_.])", sys.argv[1])
if not match:
    raise SystemExit(f"APK filename has no build number: {sys.argv[1]}")
print(match.group(1))
PY
}

write_env() {
    local provider=$1 repo=$2 branch=$3 workflow=$4 run_id=$5 run_number=$6
    local build_number=$7 commit=$8 apk=$9 url=${10}
    local sha256
    sha256=$(sha256sum "$apk" | awk '{print $1}')
    cat > "$env_file" <<EOF
MANAGER_CI_PROVIDER=$provider
MANAGER_CI_REPO=$repo
MANAGER_CI_BRANCH=$branch
MANAGER_CI_WORKFLOW=$workflow
MANAGER_CI_RUN_ID=$run_id
MANAGER_CI_RUN_NUMBER=$run_number
MANAGER_CI_BUILD_NUMBER=$build_number
MANAGER_CI_COMMIT=$commit
MANAGER_CI_APK=$apk
MANAGER_CI_APK_SHA256=$sha256
MANAGER_CI_URL=$url
EOF
    printf 'Resolved %s CI: build=%s commit=%s run=%s\n' \
        "$manager" "$build_number" "$commit" "$run_id"
}

resolve_github() {
    local repo_url=$1 api_repo=$2 branch=$3 workflow_file=$4 workflow_name=$5
    local artifact_name=$6 required_job=${7:-} runs="$tmp/runs.json"
    local page url
    local run_id="" run_number="" commit="" url_html="" artifact_id=""
    local requested=${requested_hash,,}
    if [[ -n $requested && ! $requested =~ ^[0-9a-f]{7,40}$ ]]; then
        printf 'Manager hash must contain 7 to 40 hexadecimal characters: %s\n' \
            "$requested_hash" >&2
        exit 2
    fi

    : > "$tmp/candidates"
    for page in 1 2 3 4 5 6 7 8 9 10; do
        url="https://api.github.com/repos/$api_repo/actions/workflows/$workflow_file/runs?branch=$branch&per_page=100&page=$page"
        github_api "$url" "$runs"
        page_count=$(python3 - "$runs" "$requested" "$tmp/candidates" <<'PY'
import json
import sys

runs_path, requested, candidates_path = sys.argv[1:]
data = json.load(open(runs_path, encoding="utf-8"))
runs = data.get("workflow_runs", [])
with open(candidates_path, "a", encoding="utf-8") as out:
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
    while read -r candidate_id run_number commit url_html conclusion; do
        if [[ -n $required_job ]]; then
            github_api \
                "https://api.github.com/repos/$api_repo/actions/runs/$candidate_id/jobs?per_page=100" \
                "$tmp/jobs.json"
            if ! python3 - "$tmp/jobs.json" "$required_job" <<'PY'
import json
import sys

jobs = json.load(open(sys.argv[1], encoding="utf-8")).get("jobs", [])
required = sys.argv[2]
raise SystemExit(0 if any(job.get("name") == required and job.get("conclusion") == "success" for job in jobs) else 1)
PY
            then
                continue
            fi
        fi

        github_api \
            "https://api.github.com/repos/$api_repo/actions/runs/$candidate_id/artifacts?per_page=100" \
            "$tmp/artifacts.json"
        candidate_artifact=$(python3 - "$tmp/artifacts.json" "$artifact_name" <<'PY' | tr -d '\r'
import json
import sys

for artifact in json.load(open(sys.argv[1], encoding="utf-8")).get("artifacts", []):
    if artifact.get("name") == sys.argv[2] and not artifact.get("expired"):
        print(artifact["id"])
        break
PY
)
        [[ -n $candidate_artifact ]] || continue

        run_id=$candidate_id
        artifact_id=$candidate_artifact
        if [[ $conclusion != success ]]; then
            printf 'Accepting %s run %s: workflow=%s, %s succeeded\n' \
                "$workflow_name" "$run_id" "${conclusion:-unknown}" \
                "${required_job:-required artifact producer}"
        fi
        break
    done < <(tr -d '\r' < "$tmp/candidates")

    [[ -n $run_id ]] || {
        printf 'No usable %s CI on %s%s was found\n' \
            "$workflow_name" "$branch" \
            "${requested_hash:+ for $requested_hash}" >&2
        exit 1
    }

    local archive="$tmp/$artifact_name.zip"
    download_github_artifact \
        "https://api.github.com/repos/$api_repo/actions/artifacts/$artifact_id/zip" \
        "$archive"
    local apk
    apk=$(artifact_apk "$archive" "$apk_dir/$manager")
    local build
    build=$(apk_build_number "$apk")
    build=${build%$'\r'}
    write_env github "$api_repo" "$branch" "$workflow_name" "$run_id" \
        "$run_number" "$build" "$commit" "$apk" "$url_html"
}

resolve_sukisu() {
    local release="$tmp/sukisu-release.json"
    local api='https://codeberg.org/api/v1/repos/zako_nya/SukiSU/releases/tags/manager-ci'
    curl "${curl_common[@]}" -H 'Accept: application/json' -o "$release" "$api"

    local commit build asset_url asset_name
    read -r commit build < <(python3 - "$release" <<'PY'
import json
import re
import sys

release = json.load(open(sys.argv[1], encoding="utf-8"))
if release.get("target_commitish") != "main" or "Branch: `main`" not in release.get("body", ""):
    raise SystemExit("Codeberg manager-ci release is not from main")
match = re.search(r"Commit: `([0-9a-f]{40})`", release.get("body", ""))
if not match:
    raise SystemExit("Codeberg manager-ci release has no commit")
name = release.get("name", "")
number = re.search(r"\(([0-9]+)\)", name)
if not number:
    raise SystemExit("Codeberg manager-ci release has no build number")
print(match.group(1), number.group(1))
PY
)

    commit=${commit%$'\r'}
    build=${build%$'\r'}
    if [[ -n $requested_hash ]]; then
        local full_requested
        full_requested=$(python3 - "$requested_hash" "$commit" <<'PY'
import sys

value = sys.argv[1].lower()
if not (7 <= len(value) <= 40) or any(c not in "0123456789abcdef" for c in value):
    raise SystemExit("Manager hash must contain 7 to 40 hexadecimal characters")
if not sys.argv[2].startswith(value):
    raise SystemExit(
        "The requested hash is not the current manager-ci build. "
        "The public rolling release does not expose an older commit-to-artifact map."
    )
print(sys.argv[2])
PY
)
        commit=${full_requested%$'\r'}
    fi

    read -r asset_name asset_url < <(python3 - "$release" <<'PY'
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
    asset_url=${asset_url%$'\r'}
    local apk="$apk_dir/$manager/$asset_name"
    mkdir -p "$(dirname "$apk")"
    curl "${curl_common[@]}" -o "$apk" "$asset_url"
    local actual
    actual=$(apk_build_number "$apk")
    actual=${actual%$'\r'}
    if [[ $actual != "$build" ]]; then
        printf 'Codeberg build number %s does not match APK %s\n' "$build" "$actual" >&2
        exit 1
    fi
    write_env codeberg zako_nya/SukiSU main 'Manager CI' \
        "${build}" "${build}" "$build" "$commit" "$apk" \
        'https://codeberg.org/zako_nya/SukiSU/releases/tag/manager-ci'
}

case "$manager" in
    bakasu)
        resolve_github \
            https://github.com/Baka-SU/BakaSU.git Baka-SU/BakaSU main \
            build-manager.yml 'Manager CI' Manager-release 'repack-manager (release, mobile)'
        ;;
    finasu)
        resolve_github \
            https://github.com/LyraVoid/FinaSU.git LyraVoid/FinaSU master \
            build-manager.yml 'Build Manager' manager 30000
        ;;
    sukisu)
        resolve_sukisu
        ;;
    *)
        printf 'Unsupported manager: %s\n' "$manager" >&2
        exit 2
        ;;
esac
