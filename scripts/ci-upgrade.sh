#!/usr/bin/env bash
# Installs what is on main in an empty cluster, upgrades it to what is in this
# folder, and checks that nothing was lost and no request failed.
#   scripts/ci-upgrade.sh [Aurora SHA to upgrade to]
# Expects a kind cluster named "aurora" with Traefik in it.
set -euo pipefail
cd "$(dirname "$0")/.."
url=http://aurora.localhost:8080
tag() { sed -n 's/^  tag: *\([0-9a-f]\{40\}\).*/\1/p' "$1/chart/values/production.yaml"; }

before=$(mktemp -d)
git archive "${BASE_REF:-origin/main}" chart | tar x -C "$before"
from=$(tag "$before")
to=${1:-$(tag .)}
echo "Aurora $from -> $to"
scripts/load-image.sh "$from"
scripts/load-image.sh "$to"

kubectl get namespace aurora >/dev/null 2>&1 || kubectl create namespace aurora
scripts/raw-secrets.sh aurora
release() { # chart folder, image tag
  helm upgrade --install aurora "$1/chart" -n aurora -f "$1/chart/values/ci.yaml" \
    --set image.tag="$2" --wait --wait-for-jobs --timeout 180s
}
release "$before" "$from"
kept=$(KEEP=1 scripts/check.sh $url aurora)
export -f release
scripts/traffic.sh $url bash -euc "release . $to"
scripts/check.sh $url aurora "$kept"
