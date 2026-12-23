#!/usr/bin/env bash
# Puts an Aurora image into the kind cluster: pulls it if it is public,
# otherwise builds it from the team's public repo at that exact commit.
#   scripts/load-image.sh <full commit SHA> [cluster name]
set -euo pipefail
sha=${1:?usage: scripts/load-image.sh <full commit SHA> [cluster name]}
cluster=${2:-aurora}
image=ghcr.io/team-8-hackathon/aurora-app:$sha

if docker exec "$cluster-control-plane" crictl inspecti "$image" >/dev/null 2>&1; then
  echo "$image is already in the cluster"
  exit 0
fi
if docker exec "$cluster-control-plane" crictl pull "$image" >/dev/null 2>&1; then
  echo "pulled $image"
  exit 0
fi
if ! docker image inspect "$image" >/dev/null 2>&1; then
  echo "could not pull $image, building it from source"
  docker build --provenance=false -t "$image" \
    "https://github.com/team-8-hackathon/Aurora-App.git#$sha"
fi
kind load docker-image "$image" --name "$cluster"
