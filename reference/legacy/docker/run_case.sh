#!/usr/bin/env bash
set -euo pipefail

usage() {
    printf 'Usage: AMAPSTUDIO_ROOT=/path/to/AMAPSTUDIO-parent %s CASE.toml OUTPUT_ROOT [RUN_COUNT]\n' "$0" >&2
    printf 'AMAPSTUDIO_ROOT must contain AMAPSTUDIO/ and AMAPSTUDIO-source/. RUN_COUNT defaults to 2.\n' >&2
}

if [[ $# -lt 2 || $# -gt 3 ]]; then
    usage
    exit 64
fi

if [[ -z "${AMAPSTUDIO_ROOT:-}" ]]; then
    printf 'AMAPSTUDIO_ROOT is required.\n' >&2
    usage
    exit 64
fi

case_input="$1"
output_input="$2"
run_count="${3:-2}"
image_name="${AMAPSIM_REFERENCE_IMAGE:-amapsim-legacy-reference:bookworm-2026-08-04}"

if [[ ! "$run_count" =~ ^[1-9][0-9]*$ ]]; then
    printf 'RUN_COUNT must be a positive integer, got: %s\n' "$run_count" >&2
    exit 64
fi

absolute_existing_file() {
    local input="$1"
    local parent
    if [[ ! -f "$input" ]]; then
        printf 'File does not exist: %s\n' "$input" >&2
        return 1
    fi
    parent="$(cd "$(dirname "$input")" && pwd -P)"
    printf '%s/%s\n' "$parent" "$(basename "$input")"
}

absolute_existing_dir() {
    local input="$1"
    if [[ ! -d "$input" ]]; then
        printf 'Directory does not exist: %s\n' "$input" >&2
        return 1
    fi
    (cd "$input" && pwd -P)
}

runner_directory="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
producer_path="$(absolute_existing_file "$runner_directory/run_case.py")"
case_path="$(absolute_existing_file "$case_input")"
amapstudio_parent="$(absolute_existing_dir "$AMAPSTUDIO_ROOT")"
install_root="$amapstudio_parent/AMAPSTUDIO"
source_root="$amapstudio_parent/AMAPSTUDIO-source"

if [[ ! -x "$install_root/ext/linux64/gaspp" ]]; then
    printf 'Missing executable: %s\n' "$install_root/ext/linux64/gaspp" >&2
    exit 66
fi
if [[ ! -d "$source_root/jeeb/trunk/samples/amapsim" ]]; then
    printf 'Missing AMAPStudio source samples under: %s\n' "$source_root" >&2
    exit 66
fi

if [[ -e "$output_input" ]]; then
    printf 'Output root already exists; refusing to overwrite it: %s\n' "$output_input" >&2
    exit 73
fi
mkdir -p "$output_input"
output_root="$(absolute_existing_dir "$output_input")"

image_arch="$(docker image inspect --format='{{.Architecture}}' "$image_name")"
if [[ "$image_arch" != "amd64" ]]; then
    printf 'Reference image must be amd64, got: %s\n' "$image_arch" >&2
    exit 69
fi

docker_version_json="$(docker version --format='{{json .}}')"
image_id="$(docker image inspect --format='{{.Id}}' "$image_name")"
image_repo_digests="$(docker image inspect --format='{{json .RepoDigests}}' "$image_name")"
host_platform="$(uname -srm)"
host_uid="$(id -u)"
host_gid="$(id -g)"

run_failed=0
run_number=1
while [[ "$run_number" -le "$run_count" ]]; do
    run_dir="$output_root/run-$run_number"
    mkdir "$run_dir"

    set +e
    docker run --rm \
        --platform=linux/amd64 \
        --network=none \
        --read-only \
        --cap-drop=ALL \
        --security-opt=no-new-privileges \
        --pids-limit=256 \
        --user="$host_uid:$host_gid" \
        --tmpfs /tmp:rw,noexec,nosuid,nodev,size=64m,mode=1777 \
        --tmpfs /work:rw,noexec,nosuid,nodev,size=512m,mode=1777 \
        --mount "type=bind,src=$install_root,dst=/amapstudio,readonly" \
        --mount "type=bind,src=$source_root,dst=/amapstudio-source,readonly" \
        --mount "type=bind,src=$producer_path,dst=/opt/amapsim-reference/run_case.py,readonly" \
        --mount "type=bind,src=$case_path,dst=/case.toml,readonly" \
        --mount "type=bind,src=$run_dir,dst=/outputs" \
        --env LD_LIBRARY_PATH=/amapstudio/ext/linux64 \
        --env "AMAPSIM_DOCKER_VERSION_JSON=$docker_version_json" \
        --env "AMAPSIM_IMAGE_NAME=$image_name" \
        --env "AMAPSIM_IMAGE_ID=$image_id" \
        --env "AMAPSIM_IMAGE_REPO_DIGESTS=$image_repo_digests" \
        --env "AMAPSIM_HOST_PLATFORM=$host_platform" \
        --env AMAPSIM_REQUESTED_PLATFORM=linux/amd64 \
        "$image_name" \
        /case.toml /outputs
    container_status=$?
    set -e

    printf '%s\n' "$container_status" > "$run_dir/harness_exit_status.txt"
    if [[ "$container_status" -ne 0 ]]; then
        run_failed=1
    fi
    run_number=$((run_number + 1))
done

comparison_status=0
if [[ "$run_count" -ge 2 ]]; then
    set +e
    docker run --rm \
        --platform=linux/amd64 \
        --network=none \
        --read-only \
        --cap-drop=ALL \
        --security-opt=no-new-privileges \
        --user="$host_uid:$host_gid" \
        --mount "type=bind,src=$output_root,dst=/results" \
        --entrypoint python3 \
        "$image_name" \
        /opt/amapsim-reference/compare_runs.py \
        /results/run-1 \
        /results/run-2 \
        /results/comparison.json
    comparison_status=$?
    set -e
fi

if [[ "$run_failed" -ne 0 || "$comparison_status" -ne 0 ]]; then
    if [[ "$run_failed" -ne 0 ]]; then
        printf 'At least one run failed validation; preserved results: %s\n' "$output_root" >&2
    fi
    if [[ "$comparison_status" -ne 0 ]]; then
        printf 'Raw repeated outputs differ; preserved comparison: %s/comparison.json\n' "$output_root" >&2
    fi
    exit 1
fi
