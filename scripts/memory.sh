#!/usr/bin/env bash
# Caps the cluster's memory, so running out affects only the cluster and never
# the other containers on this Mac. Terraform runs this after creating it.
#   scripts/memory.sh [megabytes]
set -euo pipefail
mb=${1:-3500}
docker update --memory "${mb}m" --memory-swap "${mb}m" aurora-control-plane >/dev/null
echo "The cluster can use up to $mb MB."
