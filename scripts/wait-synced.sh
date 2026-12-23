#!/usr/bin/env bash
# Waits until Argo CD says the named apps match Git and are healthy.
#   scripts/wait-synced.sh <seconds> <app...>
set -euo pipefail
limit=$1; shift
end=$((SECONDS + limit))
for app in "$@"; do
  until [ "$(kubectl -n argocd get app "$app" -o jsonpath='{.status.sync.status}/{.status.health.status}' 2>/dev/null)" = Synced/Healthy ]; do
    if [ $SECONDS -ge $end ]; then
      echo "$app is not ready:"
      kubectl -n argocd get app "$app" -o jsonpath='{.status.conditions}{"\n"}{.status.operationState.message}{"\n"}' || true
      exit 1
    fi
    sleep 3
  done
  echo "ok    $app matches Git and is healthy"
done
