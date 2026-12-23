#!/usr/bin/env bash
# Puts an Aurora image into the kind cluster: pulls it if it is public,
# otherwise builds it from the team's public repo at that exact commit.
#   scripts/load-image.sh <full commit SHA> [cluster name]
set -euo pipefail
sha=${1:?usage: scripts/load-image.sh <full commit SHA> [cluster name]}
cluster=${2:-aurora}
image=ghcr.io/team-8-hackathon/aurora-app:$sha

wait_for_cluster() {
  for _ in $(seq 60); do
    docker exec "$cluster-control-plane" kubectl --kubeconfig /etc/kubernetes/admin.conf \
      get --raw /readyz >/dev/null 2>&1 && return 0
    sleep 2
  done
  echo "the cluster did not come back" >&2
  return 1
}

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
  # Building needs about 2 GB. With a small Docker, pause the cluster meanwhile.
  if [ "$(docker info --format '{{.MemTotal}}')" -lt 12000000000 ]; then
    echo "pausing the cluster to make room"
    docker stop "$cluster-control-plane" >/dev/null
    trap 'docker start "$cluster-control-plane" >/dev/null; wait_for_cluster' EXIT
  fi
  docker build --provenance=false -t "$image" \
    "https://github.com/team-8-hackathon/Aurora-App.git#$sha"
  if [ -n "$(trap -p EXIT)" ]; then
    trap - EXIT
    docker start "$cluster-control-plane" >/dev/null
    wait_for_cluster
  fi
fi
kind load docker-image "$image" --name "$cluster"
