#!/usr/bin/env bash
# Checks the chart with each environment's values, without needing a cluster.
set -euo pipefail
cd "$(dirname "$0")/.."
# Stands in for what CI and Argo CD fill in
extra=(--set image.tag=0123456789abcdef0123456789abcdef01234567)
for env in ci preview production; do
  args=(-f "chart/values/$env.yaml")
  [ "$env" = production ] || args+=("${extra[@]}")
  [ "$env" != preview ] || args+=(--set hostname=pr-1.aurora.localhost)
  helm lint chart --strict --quiet "${args[@]}"
  helm template aurora chart "${args[@]}" |
    kubeconform -strict -summary -kubernetes-version 1.37.0 \
      -schema-location default \
      -schema-location 'https://raw.githubusercontent.com/datreeio/CRDs-catalog/main/{{.Group}}/{{.ResourceKind}}_{{.ResourceAPIVersion}}.json'
  echo "ok    $env"
done
