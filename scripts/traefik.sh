#!/usr/bin/env bash
# Installs the Gateway API types and Traefik, for CI. On the Mac, Terraform does it.
set -euo pipefail
cd "$(dirname "$0")/.."
version() { jq -er ".$1" platform/versions.json; }
kubectl apply --server-side -f https://github.com/kubernetes-sigs/gateway-api/releases/download/v$(version gateway_api)/standard-install.yaml >/dev/null
helm upgrade --install traefik traefik --repo https://traefik.github.io/charts --version "$(version traefik)" \
  -n traefik --create-namespace -f platform/traefik.yaml --wait --timeout 180s
