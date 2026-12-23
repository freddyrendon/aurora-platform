#!/usr/bin/env bash
# Installs the Gateway API types and Traefik.
set -euo pipefail
cd "$(dirname "$0")/.."
kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.7.1/standard-install.yaml >/dev/null
helm upgrade --install traefik traefik --repo https://traefik.github.io/charts --version 43.3.1 \
  -n traefik --create-namespace -f platform/traefik.yaml --wait --timeout 180s
