#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
image_name="${AMAPSIM_REFERENCE_IMAGE:-amapsim-legacy-reference:bookworm-2026-08-04}"

docker build \
    --platform=linux/amd64 \
    --tag "$image_name" \
    "$script_dir"

docker image inspect \
    --format='image={{index .RepoTags 0}} id={{.Id}} architecture={{.Architecture}} os={{.Os}}' \
    "$image_name"
